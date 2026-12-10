extends GdUnitTestSuite
## Perks and sets in Stats (M57 task 1): perks change the player's numbers through the attribute
## path, flags change what they name, sets count only when complete, and the client computes
## the same block as the server.

const DELTA := 1.0 / 30.0
const B := PlayerControls.Buttons
const C := Inventory.Cell

var _world: Node3D
var _player: SimPlayer
var _swinger: Enemy
var _added: Array[StringName] = []


func before_test() -> void:
	_world = auto_free(Node3D.new()) as Node3D
	add_child(_world)
	FlatGround.add(_world)
	_swinger = Enemy.new()
	_swinger.kind = Combat.enemy_kind(&"dummy")
	_swinger.index = 1
	_swinger.facing = Vector3.BACK
	_world.add_child(_swinger)
	var frame := SimPlayer.frame(Vector3.UP, _swinger.facing)
	_swinger.global_transform = Transform3D(frame, Vector3(4.0, 0.0, -10.0))
	_player = SimPlayer.new()
	_world.add_child(_player)
	_player.place(_swinger.global_position + Vector3.BACK * 1.6)
	_player.facing = Vector3.FORWARD
	_player.ref_forward = Vector3.FORWARD


func after_test() -> void:
	for id in _added:
		Perks._defs.erase(id)
	_added.clear()


## A perk only this test knows (Perks.by_id finds it in the cache).
func _perk(id: StringName, attributes: Dictionary, flags: Array[StringName] = []) -> StringName:
	var perk := Perk.new()
	perk.id = id
	for key: Variant in attributes:
		perk.attributes[StringName(key)] = int(attributes[key])
	perk.flags = flags
	Perks._defs[id] = perk
	_added.append(id)
	return id


func _run(ticks: int, buttons := 0) -> void:
	for i in ticks:
		await get_tree().physics_frame
		_swinger._rollback_tick(DELTA, 0, true)
		_player.step(Vector2.ZERO, 0.0, buttons, DELTA)


func test_a_perk_changes_damage_stamina_and_the_roll() -> void:
	var id := _perk(
		&"test_all",
		{"melee_damage": 20, "stamina_cost": 10, "max_stamina": 15, "roll_cost": 50, "carry": 5}
	)
	var stats := Stats.of(Inventory.starting_kit(), [id])
	assert_float(stats.melee_scale).is_equal_approx(1.2, 0.0001)
	assert_float(stats.ranged_scale).is_equal(1.0)
	assert_float(stats.stamina_cost).is_equal_approx(0.9, 0.0001)
	assert_float(stats.stamina).is_equal(15.0)
	assert_float(stats.roll_cost).is_equal_approx(0.5, 0.0001)
	assert_float(stats.carry).is_equal(5.0)
	_player.stats = stats
	assert_float(_player.max_stamina()).is_equal(Tuning.data().max_stamina + 15.0)
	_player._respawn(Tuning.data())
	assert_float(_player.stamina).is_equal(_player.max_stamina())
	var before := _player.stamina
	await _run(1, B.ROLL)
	var cost := SimPlayer.roll_stamina_of(Tuning.data(), _player.burden) * 0.5 * 0.9
	assert_float(before - _player.stamina).is_equal_approx(cost, 0.01)


func test_unknown_perks_change_nothing() -> void:
	var plain := Stats.of(Inventory.starting_kit())
	var stats := Stats.of(Inventory.starting_kit(), [&"no_such_perk"])
	assert_float(stats.melee_scale).is_equal(plain.melee_scale)
	assert_float(stats.stamina).is_equal(0.0)
	assert_bool(stats.flags.is_empty()).is_true()


## Blocks right before the dummy's swing lands; returns the ticks it stays staggered.
func _parry_ticks() -> int:
	var def := Combat.attack(&"dummy_swing")
	while not (
		_swinger.action == Enemy.Action.WINDUP and _swinger.action_time >= def.windup_ticks() - 2
	):
		await _run(1)
	while _swinger.action != Enemy.Action.STAGGER and _swinger.action != Enemy.Action.RECOVER:
		await _run(1, B.BLOCK)
	assert_int(_swinger.action).is_equal(Enemy.Action.STAGGER)
	var ticks := 0
	while _swinger.action == Enemy.Action.STAGGER and ticks < 300:
		await _run(1)
		ticks += 1
	return ticks


func test_parry_stagger_long_staggers_longer() -> void:
	var plain := await _parry_ticks()
	_player.stats = Stats.of(
		Inventory.starting_kit(), [_perk(&"test_parry", {}, [&"parry_stagger_long"])]
	)
	await _run(60)
	var long := await _parry_ticks()
	assert_int(long - plain).is_equal(Combat.ticks(Tuning.data().parry_stagger_extra))


func test_parry_window_scales_with_the_perk() -> void:
	var stats := Stats.of(Inventory.starting_kit(), [_perk(&"test_window", {"parry_window": 50})])
	assert_float(stats.parry_window).is_equal_approx(1.5, 0.0001)


func test_bolt_pierce_passes_one_more_enemy() -> void:
	_player.stats = Stats.of(
		Inventory.starting_kit(), [_perk(&"test_pierce", {}, [&"bolt_pierce"])]
	)
	PlayerBolts._launch(_player, 0, Vector3.ZERO, Vector3.FORWARD, Tuning.data())
	assert_int(_player.bolt_pierce[0]).is_equal(1)
	_player.stats = Stats.new()
	PlayerBolts._launch(_player, 0, Vector3.ZERO, Vector3.FORWARD, Tuning.data())
	assert_int(_player.bolt_pierce[0]).is_equal(0)


func test_a_set_grants_its_perk_only_when_complete() -> void:
	var gear_set := SetDef.by_id(&"barrow_king")
	assert_object(gear_set).is_not_null()
	var inv := Inventory.starting_kit()
	inv.cells[C.CHEST] = Inventory.Stack.new(&"wardens_mail", 1)
	inv.cells[C.LEGS] = Inventory.Stack.new(&"legs_barrow", 1)
	assert_int(Stats.sets(inv)[&"barrow_king"]).is_equal(2)
	assert_float(Stats.of(inv).stamina).is_equal(0.0)
	inv.cells[C.TRINKET_A] = Inventory.Stack.new(&"barrow_kings_ring", 1)
	assert_int(Stats.sets(inv)[&"barrow_king"]).is_equal(gear_set.pieces)
	var perk := Perks.by_id(gear_set.perks[0])
	assert_float(Stats.of(inv).stamina).is_equal(float(perk.attributes[&"max_stamina"]))
	# In the bag it counts for nothing.
	inv.cells[0] = inv.cells[C.TRINKET_A]
	inv.cells[C.TRINKET_A] = null
	assert_float(Stats.of(inv).stamina).is_equal(0.0)


func test_carry_moves_the_burden() -> void:
	var t := Tuning.data()
	var load_value := t.equip_load_max * t.load_medium_ratio
	assert_int(Loadout.burden_of(load_value, t)).is_equal(Loadout.Burden.HEAVY)
	assert_int(Loadout.burden_of(load_value, t, 10.0)).is_equal(Loadout.Burden.MEDIUM)


## The server's Inventories and a client's copy (GameClient computes Stats.of(inventory, perks)
## from the snapshot and Net.progress) agree after a gear change and a perk.
func test_client_and_server_compute_the_same_stats() -> void:
	var id := _perk(&"test_same", {"health": 5, "carry": 30})
	var inventories := Inventories.new()
	var inv := Inventory.starting_kit()
	inv.cells[0] = Inventory.Stack.new(&"wardens_mail", 1)
	inventories.add_peer(7, inv)
	inventories.set_perks(7, [id])
	var server: Stats = inventories._stats[7]
	var copy := Inventory.new()
	copy.apply_cells(inventories.snapshot(7))
	var client := Stats.of(copy, inventories.perks(7))
	assert_float(client.health).is_equal(server.health)
	assert_float(client.carry).is_equal(server.carry)
	var light: int = inventories._gear[7][4]
	assert_int(light).is_equal(Loadout.Burden.LIGHT)
	inventories.free()
