extends GdUnitTestSuite
## The flask (M52 task 2, Flask): a drink heals and spends a charge at the end of its wind-up, a
## hit in the wind-up staggers it and wastes nothing, no charges no drink; death and a rest fill
## it; the worn flask sets flask_max; a replayed drink gives the same state.

const DELTA := 1.0 / 30.0
const B := PlayerControls.Buttons

var _world: Node3D
var _player: SimPlayer


func before_test() -> void:
	_world = auto_free(Node3D.new()) as Node3D
	add_child(_world)
	FlatGround.add(_world)
	_player = SimPlayer.new()
	_world.add_child(_player)
	_player.place(Vector3.ZERO)


func _run(ticks: int, buttons := 0, dummy: Enemy = null) -> void:
	for i in ticks:
		await get_tree().physics_frame
		if dummy != null:
			dummy._rollback_tick(DELTA, 0, true)
		_player.step(Vector2.ZERO, 0.0, buttons, DELTA)


func _windup() -> int:
	return Combat.ticks(Tuning.data().drink_windup)


func test_a_drink_heals_and_spends_a_charge() -> void:
	var t := Tuning.data()
	_player.health = 30.0
	await _run(1, B.DRINK)
	assert_int(_player.action).is_equal(SimPlayer.Action.DRINK)
	assert_bool(Flask.in_windup(_player)).is_true()
	await _run(_windup() - 2)
	assert_float(_player.health).is_equal(30.0)
	assert_int(_player.flask_charges).is_equal(3)
	await _run(2)
	assert_float(_player.health).is_equal(30.0 + t.flask_heal)
	assert_int(_player.flask_charges).is_equal(2)
	await _run(Combat.ticks(t.drink_time))
	assert_int(_player.action).is_equal(SimPlayer.Action.NONE)
	# Never over the maximum.
	_player.health = _player.max_health() - 5.0
	await _run(1, B.DRINK)
	await _run(_windup() + 1)
	assert_float(_player.health).is_equal(_player.max_health())
	assert_int(_player.flask_charges).is_equal(1)


func test_no_charges_no_drink() -> void:
	_player.flask_charges = 0
	_player.health = 30.0
	await _run(1, B.DRINK)
	assert_int(_player.action).is_equal(SimPlayer.Action.NONE)
	await _run(_windup() + 2)
	assert_float(_player.health).is_equal(30.0)
	assert_int(_player.queued).is_equal(SimPlayer.Queued.NOTHING)


func test_a_hit_in_the_windup_staggers_and_wastes_nothing() -> void:
	var dummy := Enemy.new()
	dummy.kind = Combat.enemy_kind(&"dummy")
	dummy.index = 0
	dummy.facing = Vector3.BACK
	_world.add_child(dummy)
	dummy.global_transform = Transform3D(SimPlayer.frame(Vector3.UP, Vector3.BACK), Vector3.ZERO)
	_player.place(Vector3.BACK * 1.6)
	var def := Combat.attack(&"dummy_swing")
	while not (dummy.action == Enemy.Action.WINDUP and dummy.action_time >= def.windup_ticks() - 3):
		await _run(1, 0, dummy)
	_player.health = 50.0
	await _run(1, B.DRINK, dummy)
	assert_int(_player.action).is_equal(SimPlayer.Action.DRINK)
	await _run(6, 0, dummy)
	assert_float(_player.health).is_less(50.0)
	assert_int(_player.action).is_equal(SimPlayer.Action.STAGGER)
	assert_int(_player.flask_charges).is_equal(3)


func test_death_fills_the_flask() -> void:
	_player.flask_charges = 0
	_player._respawn(Tuning.data())
	assert_int(_player.flask_charges).is_equal(_player.flask_max)


func test_the_worn_flask_sets_its_charges_and_a_rest_fills_them() -> void:
	assert_int(Loadout.of(Inventory.starting_kit()).flask).is_equal(3)
	var bare := Inventory.starting_kit()
	bare.cells[Inventory.Cell.FLASK] = null
	assert_int(Loadout.of(bare).flask).is_equal(0)
	var world := auto_free(World.new(false)) as World
	add_child(world)
	var body := SimPlayer.new()
	body.name = "Player4"
	body.peer_id = 4
	world.players.add_child(body)
	var inventories := auto_free(Inventories.new()) as Inventories
	inventories.net = auto_free(Net.new()) as Net
	inventories.world = world
	add_child(inventories)
	inventories.add_peer(4, bare)
	inventories._apply_gear(1)
	assert_int(body.flask_max).is_equal(0)
	assert_int(body.flask_charges).is_equal(0)
	inventories.add_peer(4, Inventory.starting_kit())
	inventories._apply_gear(2)
	assert_int(body.flask_max).is_equal(3)
	assert_int(body.flask_charges).is_equal(0)
	body.health = 10.0
	body.status_left[0] = 40
	inventories.rest(4)
	var tick := NetworkTime.tick + 1
	inventories._apply_gear(tick)
	assert_int(body.flask_charges).is_equal(3)
	assert_float(body.health).is_equal(body.max_health())
	assert_int(body.status_left[0]).is_equal(0)
	# A resimulated tick restores the older state; the rest is given again.
	body.flask_charges = 0
	inventories._apply_gear(tick)
	assert_int(body.flask_charges).is_equal(3)


func test_old_characters_get_a_flask_once() -> void:
	var old := Inventory.starting_kit()
	old.cells[Inventory.Cell.FLASK] = null
	var loaded := Inventory.for_character({"inventory": old.to_dict()})
	assert_str(String(loaded.at(Inventory.Cell.FLASK).id)).is_equal("flask")
	old.cells[3] = Inventory.Stack.new(&"flask", 1)
	loaded = Inventory.for_character({"inventory": old.to_dict()})
	assert_object(loaded.at(Inventory.Cell.FLASK)).is_null()
	assert_int(loaded.count_of(&"flask")).is_equal(1)


## Rollback: the ticks of a drink run again from the recorded state give the same state.
func test_a_replayed_drink_is_the_same() -> void:
	_player.health = 30.0
	await _run(1, B.DRINK)
	await _run(_windup() - 4)
	var saved := [_player.global_transform, _player.velocity, _player.net_combat]
	var ends := []
	for run in 2:
		_player.global_transform = saved[0]
		_player.velocity = saved[1]
		_player.net_combat = saved[2]
		await _run(10)
		ends.append([_player.health, _player.flask_charges, _player.action, _player.action_time])
	assert_that(ends[1]).is_equal(ends[0])
	assert_int(ends[0][1]).is_equal(2)
