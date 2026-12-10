extends GdUnitTestSuite
## What attributes do (M51 task 2): Stats.of sums the worn gear, and each stat changes its one
## number in the player's sim, on flat ground against a passive dummy.

const DELTA := 1.0 / 30.0
const B := PlayerControls.Buttons
const T := Combat.DamageType
const C := Inventory.Cell

var _world: Node3D
var _player: SimPlayer
var _dummy: Enemy


func before_test() -> void:
	_world = auto_free(Node3D.new()) as Node3D
	add_child(_world)
	FlatGround.add(_world)
	_dummy = Enemy.new()
	_dummy.kind = Combat.enemy_kind(&"dummy")
	_dummy.passive = true
	_world.add_child(_dummy)
	var at := Vector3(-4.0, 0.0, -10.0)
	_dummy.global_transform = Transform3D(SimPlayer.frame(Vector3.UP, Vector3.BACK), at)
	_player = SimPlayer.new()
	_world.add_child(_player)
	_player.place(_dummy.global_position + Vector3.BACK * 1.6)
	_player.facing = Vector3.FORWARD
	_player.ref_forward = Vector3.FORWARD


func _attrs(raw: Dictionary) -> Dictionary[StringName, int]:
	var typed: Dictionary[StringName, int] = {}
	for key: Variant in raw:
		typed[StringName(key)] = int(raw[key])
	return typed


func _run(ticks: int, buttons := 0, weapon := SimPlayer.Weapon.SWORD, move := Vector2.ZERO) -> void:
	for i in ticks:
		await get_tree().physics_frame
		_dummy._rollback_tick(DELTA, 0, true)
		_player.step(move, 0.0, buttons, DELTA, 0.0, weapon)


## Everything worn with attributes on it, each a roll its rarity allows: a sword, a crossbow, a
## chest piece and a ring.
func _geared() -> Inventory:
	var inv := Inventory.starting_kit()
	inv.cells[C.MAIN] = Inventory.Stack.new(
		&"sword", 1, 2, _attrs({"damage": 10, "damage_fire": 4})
	)
	inv.cells[C.RANGED] = Inventory.Stack.new(
		&"crossbow", 1, 2, _attrs({"damage": 6, "damage_pierce": 2})
	)
	inv.cells[C.CHEST] = Inventory.Stack.new(
		&"chest_chain", 1, 2, _attrs({"armor": 2, "health": 10})
	)
	inv.cells[C.TRINKET_A] = Inventory.Stack.new(
		&"ring_ember", 1, 3, _attrs({"resist_fire": 4, "stamina_cost": 10, "move_speed": 5})
	)
	return inv


func _same(a: Stats, b: Stats) -> bool:
	return (
		a.melee_scale == b.melee_scale
		and a.ranged_scale == b.ranged_scale
		and a.melee_added == b.melee_added
		and a.ranged_added == b.ranged_added
		and a.resist == b.resist
		and a.status_resist == b.status_resist
		and a.stamina_cost == b.stamina_cost
		and a.move == b.move
		and a.health == b.health
		and a.life_on_hit == b.life_on_hit
		and a.regen == b.regen
		and a.last_stand == b.last_stand
	)


func test_the_starting_kit_changes_nothing() -> void:
	assert_bool(_same(Stats.of(Inventory.starting_kit()), Stats.new())).is_true()
	assert_bool(_same(Stats.of(Inventory.new_character_kit()), Stats.new())).is_true()
	assert_int(Loadout.armor_attributes(Inventory.starting_kit())).is_equal(0)


func test_of_sums_the_worn_cells() -> void:
	var inv := _geared()
	var stats := Stats.of(inv)
	assert_float(stats.melee_scale).is_equal_approx(1.1, 0.0001)
	assert_float(stats.ranged_scale).is_equal_approx(1.06, 0.0001)
	assert_dict(stats.melee_added).is_equal({T.FIRE: 4.0})
	assert_dict(stats.ranged_added).is_equal({T.PIERCE: 2.0})
	# The Ember Ring's own 5 plus the rolled 4.
	assert_float(stats.resist.get(T.FIRE, 0.0)).is_equal(9.0)
	assert_float(stats.stamina_cost).is_equal_approx(0.9, 0.0001)
	assert_float(stats.move).is_equal_approx(1.05, 0.0001)
	assert_float(stats.health).is_equal(10.0)
	# The armor attribute adds to the rolled back armor int.
	var plain := Loadout.of(Inventory.starting_kit()).armor
	inv.cells[C.CHEST] = Inventory.Stack.new(&"chest_chain", 1)
	var without := Loadout.of(inv).armor
	assert_int(Loadout.of(_geared()).armor).is_equal(without + 2)
	assert_int(plain).is_less_equal(without)
	# A bag item does nothing.
	var bagged := Inventory.starting_kit()
	bagged.cells[0] = _geared().cells[C.TRINKET_A]
	assert_bool(_same(Stats.of(bagged), Stats.new())).is_true()


func test_boost_picks_the_weapon_and_adds_the_last_stand() -> void:
	var stats := Stats.of(_geared())
	var hit: Dictionary[int, float] = {T.SLASH: 10.0}
	assert_dict(Stats.new().boost(hit, false)).is_equal(hit)
	assert_dict(stats.boost(hit, false)).is_equal({T.SLASH: 11.0, T.FIRE: 4.0})
	var bolt: Dictionary[int, float] = {T.PIERCE: 10.0}
	assert_float(stats.boost(bolt, true)[T.PIERCE]).is_equal_approx(12.6, 0.0001)
	assert_bool(stats.boost(bolt, true).has(T.FIRE)).is_false()
	stats.last_stand = 0.25
	assert_float(stats.boost(hit, false, true)[T.SLASH]).is_equal_approx(13.5, 0.0001)


func test_a_swing_deals_the_boost_and_heals_on_hit() -> void:
	_player.stats.melee_scale = 1.5
	_player.stats.melee_added = {T.FIRE: 2.0}
	_player.stats.life_on_hit = 0.5
	_player.health = 40.0
	await _run(1, B.ATTACK)
	await _run(25)
	var parts := _player.stats.boost(
		Loadout.parts(Combat.attack(&"light_1"), _player.main_hand), false
	)
	var dealt := Loadout.damage_dealt(parts, _dummy.kind)
	assert_float(dealt).is_greater(Combat.attack(&"light_1").damage)
	assert_float(_dummy.health).is_equal_approx(_dummy.max_health - dealt, 0.01)
	assert_float(_player.health).is_equal_approx(40.0 + dealt * 0.5, 0.01)


func test_the_last_stand_only_counts_near_death() -> void:
	_player.stats.last_stand = 1.0
	_player.health = 50.0
	await _run(1, B.ATTACK)
	await _run(25)
	var light := Combat.attack(&"light_1").damage
	assert_float(_dummy.max_health - _dummy.health).is_equal_approx(light, 0.01)
	_dummy.health = _dummy.max_health
	_player.health = 10.0
	await _run(1, B.ATTACK)
	await _run(25)
	assert_float(_dummy.max_health - _dummy.health).is_equal_approx(light * 2.0, 0.01)


func test_bolts_read_the_ranged_cell_only() -> void:
	_player.place(_dummy.global_position + Vector3.BACK * 8.0)
	_player.stats.melee_scale = 5.0
	_player.stats.ranged_scale = 2.0
	var crossbow := SimPlayer.Weapon.CROSSBOW
	await _run(5, 0, crossbow)
	var t := Tuning.data()
	await _run(Combat.ticks(t.draw_time) + 2, B.ATTACK, crossbow)
	await _run(21, 0, crossbow)
	var parts := Loadout.split(t.bolt_damage_max, SimPlayer.BOLT_SHARES)
	var dealt := Loadout.damage_dealt(_player.stats.boost(parts, true), _dummy.kind)
	assert_float(_dummy.max_health - _dummy.health).is_equal_approx(dealt, 0.01)


## M47: set 2 may hold a melee weapon; its swings take the ranged cell's attributes.
func test_set_two_swings_with_the_ranged_cells_attributes() -> void:
	_player.ranged = Items.index(&"axe_bronze")
	_player.stats.melee_scale = 5.0
	_player.stats.ranged_scale = 2.0
	var set_two := SimPlayer.Weapon.CROSSBOW
	await _run(1, 0, set_two)
	await _run(1, B.ATTACK, set_two)
	var first := Combat.attack(&"axe_1")
	await _run(first.active_end_ticks(), 0, set_two)
	var parts := _player.stats.boost(Loadout.parts(first, _player.ranged), true)
	var dealt := Loadout.damage_dealt(parts, _dummy.kind)
	assert_float(_dummy.max_health - _dummy.health).is_equal_approx(dealt, 0.01)


func test_stamina_cost_move_and_regen() -> void:
	var t := Tuning.data()
	_player.stats.stamina_cost = 0.5
	await _run(1, B.ATTACK)
	var cost := Combat.attack(&"light_1").stamina
	assert_float(_player.stamina).is_equal_approx(t.max_stamina - cost * 0.5, 0.01)
	# Regen, once the wait is over.
	_player.stats.regen = 2.0
	_player.stamina = 10.0
	_player.stamina_wait = 0
	_player.action = SimPlayer.Action.NONE
	await _run(1)
	assert_float(_player.stamina).is_equal_approx(10.0 + 2.0 * t.stamina_regen * DELTA, 0.01)
	# Walking: the same second at 1.2 goes about a fifth farther.
	_player.place(Vector3(10, 0, 20))
	await _run(30, 0, SimPlayer.Weapon.SWORD, Vector2(0, 1))
	var plain := (_player.global_position - Vector3(10, 0, 20)).length()
	_player.stats.move = 1.2
	_player.place(Vector3(10, 0, 20))
	_player.velocity = Vector3.ZERO
	await _run(30, 0, SimPlayer.Weapon.SWORD, Vector2(0, 1))
	var faster := (_player.global_position - Vector3(10, 0, 20)).length()
	assert_float(faster / plain).is_between(1.12, 1.25)


func test_health_raises_the_maximum_and_a_change_clamps_it() -> void:
	var t := Tuning.data()
	_player.stats.health = 20.0
	assert_float(_player.max_health()).is_equal(t.max_health + 20.0)
	_player._respawn(t)
	assert_float(_player.health).is_equal(t.max_health + 20.0)
	# The server takes the piece off: health comes down to the new maximum, no further.
	var world := auto_free(World.new(false)) as World
	add_child(world)
	var player := SimPlayer.new()
	player.peer_id = 1
	player.name = "Player1"
	world.players.add_child(player)
	var inventories := auto_free(Inventories.new()) as Inventories
	inventories.world = world
	inventories.add_peer(1, _geared())
	inventories._apply_gear(0)
	assert_float(player.max_health()).is_equal(t.max_health + 10.0)
	player.health = t.max_health + 10.0
	assert_bool(inventories.apply(1, Net.Op.UNEQUIP, C.CHEST, 0)).is_true()
	inventories._apply_gear(1)
	assert_float(player.health).is_equal(t.max_health)
	# Putting it back on heals nothing.
	var cell := -1
	for i in Inventory.BAG_SIZE:
		if inventories.inventory(1).at(i) != null:
			cell = i
	assert_bool(inventories.apply(1, Net.Op.EQUIP, cell, 0)).is_true()
	inventories._apply_gear(2)
	assert_float(player.health).is_equal(t.max_health)


func test_the_clients_copy_gives_the_servers_stats() -> void:
	var server := Inventory.new()
	var client := Inventory.new()
	var before := server.cell_dict()
	var geared := _geared()
	for cell in Inventory.CELLS:
		server.cells[cell] = geared.cells[cell]
	client.apply_cells(server.changes_since(before))
	assert_bool(_same(Stats.of(client), Stats.of(server))).is_true()
	before = server.cell_dict()
	server.unequip(C.MAIN)
	client.apply_cells(server.changes_since(before))
	assert_bool(_same(Stats.of(client), Stats.of(server))).is_true()
	assert_float(Stats.of(client).melee_scale).is_equal(1.0)


## M53 trinkets: a fixed passive adds to what the trinket rolled; each new stat has its number.
func test_trinket_passives() -> void:
	var inv := Inventory.starting_kit()
	inv.cells[C.TRINKET_A] = Inventory.Stack.new(&"charm_wind", 1, 2, {&"health": 7})
	inv.cells[C.TRINKET_B] = Inventory.Stack.new(&"charm_quick_draught", 1)
	var stats := Stats.of(inv)
	assert_float(stats.stamina).is_equal(25.0)
	assert_float(stats.health).is_equal(7.0)
	assert_float(stats.flask_speed).is_equal_approx(1.4, 0.0001)
	inv.cells[C.TRINKET_A] = Inventory.Stack.new(&"ring_riposte", 1)
	inv.cells[C.TRINKET_B] = Inventory.Stack.new(&"ring_second_wind", 1)
	stats = Stats.of(inv)
	assert_float(stats.parry_damage).is_equal_approx(0.5, 0.0001)
	assert_float(stats.second_wind).is_equal_approx(0.3, 0.0001)
	assert_float(Stats.of(Inventory.starting_kit()).flask_speed).is_equal(1.0)


func test_a_faster_flask_heals_sooner() -> void:
	var inv := Inventory.starting_kit()
	inv.cells[C.TRINKET_A] = Inventory.Stack.new(&"charm_quick_draught", 1)
	_player.stats = Stats.of(inv)
	assert_int(Flask.windup_ticks(_player, Tuning.data())).is_less(
		Combat.ticks(Tuning.data().drink_windup)
	)


func test_the_second_wind_stands_once_per_rest() -> void:
	var inv := Inventory.starting_kit()
	inv.cells[C.TRINKET_A] = Inventory.Stack.new(&"ring_second_wind", 1)
	_player.stats = Stats.of(inv)
	Downed.fall(_player)
	assert_int(_player.action).is_equal(SimPlayer.Action.NONE)
	assert_float(_player.health).is_equal_approx(_player.max_health() * 0.3, 0.001)
	assert_bool(_player.second_wind).is_true()
	Downed.fall(_player)
	assert_int(_player.action).is_equal(SimPlayer.Action.DEAD)
	_player._respawn(Tuning.data())
	assert_bool(_player.second_wind).is_false()


func test_parry_damage_adds_to_a_riposte() -> void:
	var def := Combat.attack(&"light_1")
	_dummy.parried = true
	_dummy._set_action(Enemy.Action.STAGGER)
	var before := _dummy.health
	PlayerHits.melee(_player, _dummy, def)
	var plain := before - _dummy.health
	var inv := Inventory.starting_kit()
	inv.cells[C.TRINKET_A] = Inventory.Stack.new(&"ring_riposte", 1)
	_player.stats = Stats.of(inv)
	_dummy.health = before
	_dummy.parried = true
	_dummy._set_action(Enemy.Action.STAGGER)
	PlayerHits.melee(_player, _dummy, def)
	assert_float(before - _dummy.health).is_equal_approx(plain * 1.5, 0.01)
