extends GdUnitTestSuite
## XP and levels (M57 task 2): the curve and the cap, kills pay every nearby living player and
## every damager in full, dummies pay nothing, the Warden and a lit shrine pay the realm, a death
## puts the progress XP into the grave, the grave gives it back, a second death loses it, levels
## are never lost, and a hand-edited character file cannot buy perks.

const SEED := 1234
const MINE := "me"

var _world: World
var _realm: RealmDef
var _inventories: Inventories
var _leveling: Leveling
var _looting: Looting
var _graves: Graves
var _players := {}
var _levels := Levels.data()


func before_test() -> void:
	_realm = Layout.realms()[0]
	_world = auto_free(World.new(false)) as World
	add_child(_world)
	_world.build(SEED, "test")
	_world.add_spawner()
	_inventories = auto_free(Inventories.new()) as Inventories
	_inventories.net = auto_free(Net.new()) as Net
	_inventories.world = _world
	add_child(_inventories)
	_leveling = auto_free(Leveling.new()) as Leveling
	_leveling.world = _world
	_leveling.inventories = _inventories
	add_child(_leveling)
	_looting = auto_free(Looting.new()) as Looting
	_looting.world = _world
	_looting.inventories = _inventories
	_looting.leveling = _leveling
	add_child(_looting)
	_graves = auto_free(Graves.new()) as Graves
	_graves.world = _world
	_graves.inventories = _inventories
	_graves.looting = _looting
	_graves.leveling = _leveling
	add_child(_graves)
	_players = {}
	var at := Layout.spawn_point(1)
	_world.chunks.ensure_around(at)
	for peer in [1, 2, 3]:
		var player := SimPlayer.new()
		player.peer_id = peer
		player.name = "Player%d" % peer
		_world.players.add_child(player)
		player.place(at)
		_inventories.add_peer(peer, Inventory.starting_kit(), MINE if peer == 1 else "p%d" % peer)
		_leveling.add_peer(peer, {})
		_players[peer] = player


func after_test() -> void:
	Layout.set_world_seed(0)


func _player(peer: int) -> SimPlayer:
	return _players[peer]


## A pool enemy of a kind standing at a point.
func _enemy(kind: StringName, at: Vector3) -> Enemy:
	var enemy := _world.pool_slot(3)
	enemy.become(Combat.enemy_kind(kind), Transform3D(Basis.IDENTITY, at), Enemy.Action.IDLE)
	return enemy


func test_the_curve_and_the_cap() -> void:
	assert_int(_levels.need(2)).is_greater(_levels.need(1))
	assert_int(_levels.cap(0)).is_equal(_levels.base_cap)
	assert_int(_levels.cap(1)).is_equal(_levels.base_cap + _levels.cap_per_flag)
	# Two levels at once, the rest carried.
	var two := _levels.need(1) + _levels.need(2)
	assert_that(_levels.gain(1, 0, two + 5, 10)).is_equal(Vector2i(3, 5))
	# At the cap the XP stops at the need; a level above the cap is kept.
	assert_that(_levels.gain(10, 0, 1000000, 10)).is_equal(Vector2i(10, _levels.need(10)))
	assert_that(_levels.gain(15, 3, 10, 10)).is_equal(Vector2i(15, 13))


func test_the_world_cap_follows_the_flags() -> void:
	_leveling.give(1, 100000000)
	assert_int(_leveling.level(1)).is_equal(_levels.cap(0))
	# The XP waits at the need: the first gain after a boss falls takes the next level.
	_world.encounter.phase = Encounter.Phase.CLEARED
	_leveling.give(1, 1)
	assert_int(_leveling.level(1)).is_equal(_levels.cap(0) + 1)
	_leveling.give(1, 100000000)
	assert_int(_leveling.level(1)).is_equal(_levels.cap(1))


func test_a_kill_pays_near_living_players_and_damagers_in_full() -> void:
	var at := _player(1).global_position
	var enemy := _enemy(&"swordsman", at)
	assert_int(enemy.def.xp).is_greater(0)
	# 2 is far but damaged it; 3 is near but dead.
	_player(2).place(at + _player(2).up.cross(Vector3.RIGHT).normalized() * 200.0)
	enemy.damagers[2] = true
	_player(3).action = SimPlayer.Action.DEAD
	_leveling.on_kill(enemy, false)
	assert_int(_leveling.xp(1)).is_equal(enemy.def.xp)
	assert_int(_leveling.xp(2)).is_equal(enemy.def.xp)
	assert_int(_leveling.xp(3)).is_equal(0)


func test_damagers_are_recorded_and_forgotten_on_reset() -> void:
	var enemy := _enemy(&"swordsman", _player(1).global_position)
	enemy.damagers[1] = true
	enemy.reset(Enemy.Action.IDLE)
	assert_bool(enemy.damagers.is_empty()).is_true()


func test_dummies_pay_nothing() -> void:
	var dummy := _world.get_node("Enemies/Dummy0") as Enemy
	assert_int(dummy.def.xp).is_equal(0)
	_leveling.on_kill(dummy, false)
	assert_int(_leveling.xp(1)).is_equal(0)


func test_the_spawner_pays_a_kill_once() -> void:
	var paid := []
	_world.spawner.killed.connect(func(enemy: Enemy, boss: bool) -> void: paid.append(boss))
	_world.encounter.phase = Encounter.Phase.CLEARED
	_world.spawner.update(Spawner.PERIOD)
	_world.spawner.update(Spawner.PERIOD * 2)
	assert_array(paid).is_equal([true])


func test_a_shrine_and_the_boss_pay_the_realm() -> void:
	var key := ShrineSite.all(_realm, SEED)[1].key()
	_leveling.on_lit(1, key)
	for peer in [1, 2, 3]:
		assert_int(_leveling.xp(peer)).is_equal(_levels.shrine_xp)
	# The Warden pays everyone in the realm, the dead too.
	_player(3).action = SimPlayer.Action.DEAD
	_leveling.on_kill(_world.encounter.boss, true)
	for peer in [1, 2, 3]:
		assert_int(_leveling.level(peer)).is_greater(1)


func _graves_of(owner: String) -> Array[WorldObjects.Entry]:
	var found: Array[WorldObjects.Entry] = []
	for id: int in _looting.objects.entries:
		var entry: WorldObjects.Entry = _looting.objects.at(id)
		if entry.kind == WorldObjects.Kind.GRAVE and entry.owner == owner:
			found.append(entry)
	return found


func _die(respawns: int) -> void:
	_player(1).respawns = respawns
	_player(1).action = SimPlayer.Action.DEAD
	_graves._watch(respawns)
	_player(1).action = SimPlayer.Action.NONE


func test_death_drops_xp_into_the_grave_and_a_second_death_loses_it() -> void:
	_leveling.give(1, _levels.need(1) + 30)
	assert_int(_leveling.level(1)).is_equal(2)
	# An empty bag still makes a grave for the XP.
	for cell in Inventory.BAG_SIZE:
		_inventories.inventory(1).cells[cell] = null
	_die(1)
	assert_int(_leveling.xp(1)).is_equal(0)
	assert_int(_leveling.level(1)).is_equal(2)
	var first := _graves_of(MINE)
	assert_int(first.size()).is_equal(1)
	assert_int(int(first[0].flags["xp"])).is_equal(30)
	# A second death: the new grave holds the new, smaller amount, the old one none.
	_leveling.give(1, 12)
	_die(2)
	var both := _graves_of(MINE)
	assert_int(both.size()).is_equal(2)
	var amounts := both.map(func(entry: WorldObjects.Entry) -> int: return int(entry.flags["xp"]))
	amounts.sort()
	assert_array(amounts).is_equal([0, 12])
	assert_int(_leveling.level(1)).is_equal(2)
	# Opening the newer grave gives its XP back.
	var newest := 0
	for id: int in _looting.objects.entries:
		newest = maxi(newest, id)
	assert_bool(_looting.open(1, newest)).is_true()
	assert_int(_leveling.xp(1)).is_equal(12)
	assert_object(_looting.objects.at(newest)).is_null()


func test_another_player_cannot_take_the_xp() -> void:
	_leveling.give(1, 40)
	_inventories.inventory(1).add(&"bone", 1)
	_die(1)
	var id := 0
	for key: int in _looting.objects.entries:
		id = key
	_looting.world_seconds += Looting.GRAVE_LOCK + 1.0
	assert_bool(_looting.open(2, id)).is_true()
	assert_int(_leveling.xp(2)).is_equal(0)
	# The bag is gone, the XP still waits for its owner.
	assert_int(int(_looting.objects.at(id).flags["xp"])).is_equal(40)
	assert_bool(_looting.open(1, id)).is_true()
	assert_int(_leveling.xp(1)).is_equal(40)


func test_a_hand_edited_file_cannot_buy_perks() -> void:
	var saved := CharacterSave.progress_of(
		{
			"level": 3,
			"xp": -50,
			"perks": ["warrior_edge", "nonsense", "warrior_edge", 5, "barrow_king"]
		}
	)
	assert_int(saved["level"]).is_equal(3)
	assert_int(saved["xp"]).is_equal(0)
	assert_int((saved["perks"] as Array).size()).is_less_equal(2)
	assert_bool((saved["perks"] as Array).has("barrow_king")).is_false()
	assert_bool((saved["perks"] as Array).has("nonsense")).is_false()
	var huge := CharacterSave.progress_of({"level": 1e12, "xp": 1e12, "perks": "x"})
	assert_int(huge["level"]).is_equal(Levels.MAX_LEVEL)
	assert_int(huge["xp"]).is_equal(_levels.need(Levels.MAX_LEVEL))
	assert_array(huge["perks"]).is_empty()
	assert_dict(CharacterSave.progress_of("garbage")).is_equal({"level": 1, "xp": 0, "perks": []})


func test_grave_xp_survives_the_world_file() -> void:
	_leveling.give(1, 25)
	_die(1)
	var text := JSON.stringify(_looting.objects.to_dict())
	var copy := WorldObjects.from_dict(JSON.parse_string(text))
	var found := -1
	for id: int in copy.entries:
		if copy.at(id).kind == WorldObjects.Kind.GRAVE:
			found = Looting._xp(copy.at(id))
	assert_int(found).is_equal(25)


func test_spend_needs_a_point_and_the_prerequisites() -> void:
	assert_bool(_leveling.spend(1, &"warrior_edge")).is_false()
	_leveling.give(1, _levels.need(1) + _levels.need(2))
	assert_int(_leveling.points(1)).is_equal(2)
	assert_bool(_leveling.spend(1, &"warrior_honed")).is_false()
	assert_bool(_leveling.spend(1, &"barrow_king")).is_false()
	assert_bool(_leveling.spend(1, &"warrior_edge")).is_true()
	assert_bool(_leveling.spend(1, &"warrior_edge")).is_false()
	assert_bool(_leveling.spend(1, &"warrior_honed")).is_true()
	assert_int(_leveling.points(1)).is_equal(0)
	assert_bool(_leveling.spend(1, &"ranger_eye")).is_false()
	# The server's stats follow at once.
	assert_float((_inventories._stats[1] as Stats).melee_scale).is_equal_approx(1.1, 0.0001)


## M60: tier 2 perks open only past the first cap, once a boss has raised it.
func test_tier_two_waits_for_its_level() -> void:
	var tier_two := Perks.by_id(&"warrior_sinew")
	assert_int(tier_two.level).is_greater(_levels.cap(0))
	_leveling.give(1, 100000000)
	assert_int(_leveling.points(1)).is_greater(0)
	assert_bool(_leveling.spend(1, tier_two.id)).is_false()
	_world.encounter.phase = Encounter.Phase.CLEARED
	_leveling.give(1, 100000000)
	assert_bool(_leveling.spend(1, tier_two.id)).is_true()


func test_respec_at_the_arrival_shrine_for_xp() -> void:
	_leveling.give(1, _levels.need(1))
	_leveling.spend(1, &"ranger_eye")
	var cost := _leveling.respec_cost(1)
	assert_int(cost).is_greater(0)
	var shrine := ShrineSite.all(_realm, SEED)[0]
	# Far from the shrine: refused.
	_player(1).place(ShrineSite.all(_realm, SEED)[1].position)
	_leveling.give(1, cost)
	assert_bool(_leveling.respec(1)).is_false()
	_world.chunks.ensure_around(shrine.position)
	_player(1).place(shrine.position)
	_leveling._xp[1] = cost - 1
	assert_bool(_leveling.respec(1)).is_false()
	_leveling._xp[1] = cost + 3
	assert_bool(_leveling.respec(1)).is_true()
	assert_int(_leveling.xp(1)).is_equal(3)
	assert_array(_leveling.perks(1)).is_empty()
	assert_int(_leveling.points(1)).is_equal(1)
	assert_int(_leveling.level(1)).is_equal(2)


func test_a_saved_perk_needs_its_prerequisite_first() -> void:
	var out := CharacterSave.progress_of(
		{"level": 5, "xp": 0, "perks": ["warrior_honed", "warrior_edge", "ranger_eye"]}
	)
	assert_array(out["perks"]).is_equal(["warrior_edge", "ranger_eye"])
