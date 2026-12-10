extends GdUnitTestSuite
## Throws (M53 task 1, Throws): a throw needs its item on the hotbar, flies in a bolt slot with
## gravity, bursts on a wall and on an enemy, hurts and builds on every enemy in the radius and
## none outside, never a player; the noise stone only turns the unaware; the server takes one
## item per release, also when the release runs again (also a few ticks later), a special bolt one
## per shot.

const DELTA := 1.0 / 30.0
const B := PlayerControls.Buttons

var _world: Node3D
var _player: SimPlayer
var _enemies: Array[Enemy] = []


func before_test() -> void:
	_world = auto_free(Node3D.new()) as Node3D
	add_child(_world)
	FlatGround.add(_world)
	_player = SimPlayer.new()
	_world.add_child(_player)
	_player.place(Vector3.ZERO)
	_enemies.clear()


func _enemy(at: Vector3, index: int) -> Enemy:
	var enemy := Enemy.new()
	enemy.kind = Combat.enemy_kind(&"swordsman")
	enemy.index = index
	enemy.passive = true
	_world.add_child(enemy)
	enemy.global_transform = Transform3D(SimPlayer.frame(Vector3.UP, Vector3.BACK), at)
	_enemies.append(enemy)
	return enemy


## Holds `id` on the hotbar (as Stats.of would say) and picks it for the next press.
func _hold(id: StringName) -> void:
	var inv := Inventory.starting_kit()
	inv.cells[0] = Inventory.Stack.new(id, 3)
	_player.stats = Stats.of(inv)
	_player.throwing = Items.index(id)


func _run(ticks: int, buttons := 0, pitch := 0.0) -> void:
	for i in ticks:
		await get_tree().physics_frame
		for enemy in _enemies:
			enemy._rollback_tick(DELTA, 0, true)
		_player.step(Vector2.ZERO, 0.0, buttons, DELTA, pitch)


func _throw(pitch := 0.0) -> void:
	await _run(1, B.THROW, pitch)
	await _run(Throws.release_tick(Tuning.data()), 0, pitch)


func _thrown_slot() -> int:
	for i in SimPlayer.MAX_BOLTS:
		if _player.bolt_life[i] > 0 and Throws.thrown(_player, i):
			return i
	return -1


func test_a_throw_needs_the_item_on_the_hotbar() -> void:
	_player.throwing = Items.index(&"pot_fire")
	await _throw()
	assert_int(_player.action).is_not_equal(SimPlayer.Action.THROW)
	assert_int(_thrown_slot()).is_equal(-1)
	_hold(&"pot_fire")
	_player.throwing = 0
	await _throw()
	assert_int(_thrown_slot()).is_equal(-1)
	_hold(&"pot_fire")
	var stamina := _player.stamina
	await _run(1, B.THROW)
	assert_int(_player.action).is_equal(SimPlayer.Action.THROW)
	assert_float(_player.stamina).is_equal(stamina)
	await _run(Throws.release_tick(Tuning.data()))
	assert_int(_thrown_slot()).is_not_equal(-1)
	assert_float(_player.stamina).is_less(stamina)


func test_it_falls_with_gravity_and_bursts_on_the_ground() -> void:
	_hold(&"pot_fire")
	await _throw(0.3)
	var slot := _thrown_slot()
	assert_int(slot).is_not_equal(-1)
	var rise := _player.bolt_vel[slot].y
	await _run(3)
	assert_float(_player.bolt_vel[slot].y).is_less(rise)
	for i in 120:
		if _player.bolt_life[slot] == 0:
			break
		await _run(1)
	assert_int(_player.bolt_life[slot]).is_equal(0)
	# It ended on the floor, well before its life ran out.
	assert_float(_player.bolt_pos[slot].y).is_less(0.2)


func test_a_burst_hurts_and_builds_on_every_enemy_in_its_radius() -> void:
	var hit := _enemy(Vector3(0, 0, -8), 2)
	var near := _enemy(Vector3(1.5, 0, -8.5), 3)
	var far := _enemy(Vector3(9, 0, -8), 4)
	var def := Combat.attack(&"pot_fire")
	_hold(&"pot_fire")
	await _throw()
	for i in 30:
		await _run(1)
	assert_float(hit.health).is_less(hit.max_health)
	assert_float(near.health).is_less(near.max_health)
	assert_float(far.health).is_equal(far.max_health)
	assert_int(hit.status_left[Status.Kind.BURN]).is_greater(0)
	assert_float(def.burst).is_greater(1.5)
	# Never the thrower (no friendly fire).
	assert_float(_player.health).is_equal(_player.max_health())


func test_burst_spares_a_rising_enemy() -> void:
	var rising := _enemy(Vector3(0, 0, -3), 2)
	rising._set_action(Enemy.Action.RISE)
	Throws.burst(_player, Items.by_id(&"pot_fire"), rising.center())
	assert_float(rising.health).is_equal(rising.max_health)
	assert_int(rising.status_left[Status.Kind.BURN]).is_equal(0)


func test_burst_misses_players() -> void:
	var other := SimPlayer.new()
	_world.add_child(other)
	other.place(Vector3(0, 0, -1))
	_hold(&"pot_fire")
	Throws.burst(_player, Items.by_id(&"pot_fire"), other.center())
	assert_float(other.health).is_equal(other.max_health())
	assert_int(other.status_left[Status.Kind.BURN]).is_equal(0)


func test_the_noise_stone_turns_only_the_unaware() -> void:
	var calm := _enemy(Vector3(0, 0, -8), 2)
	var alert := _enemy(Vector3(2, 0, -8), 3)
	alert.awareness = Enemy.Awareness.ALERTED
	var point := Vector3(6, 0.5, -8)
	Throws.burst(_player, Items.by_id(&"stone_noise"), point)
	assert_int(calm.awareness).is_equal(Enemy.Awareness.SUSPICIOUS)
	assert_int(alert.awareness).is_equal(Enemy.Awareness.ALERTED)
	assert_float(calm.health).is_equal(calm.max_health)
	assert_float(calm.facing.dot(Vector3.RIGHT)).is_greater(0.9)


func test_a_release_run_twice_takes_one_item() -> void:
	var world := auto_free(World.new(false)) as World
	add_child(world)
	var body := SimPlayer.new()
	body.name = "Player7"
	body.peer_id = 7
	world.players.add_child(body)
	var inventories := auto_free(Inventories.new()) as Inventories
	inventories.net = auto_free(Net.new()) as Net
	inventories.world = world
	add_child(inventories)
	var inv := Inventory.starting_kit()
	inv.cells[2] = Inventory.Stack.new(&"jar_poison", 3)
	inventories.add_peer(7, inv)
	body.throwing = Items.index(&"jar_poison")
	body._set_action(SimPlayer.Action.THROW)
	body.action_time = Throws.release_tick(Tuning.data())
	inventories._apply_gear(40)
	inventories._apply_gear(40)
	assert_int(inv.at(2).count).is_equal(2)
	# The tick after the release takes nothing either.
	body.action_time += 1
	inventories._apply_gear(41)
	assert_int(inv.at(2).count).is_equal(2)
	# A resimulation with late input may put the same release a few ticks later.
	body.action_time = Throws.release_tick(Tuning.data())
	inventories._apply_gear(44)
	assert_int(inv.at(2).count).is_equal(2)
	inventories._apply_gear(70)
	assert_int(inv.at(2).count).is_equal(1)
	assert_bool(body.stats.throwables.has(Items.index(&"jar_poison"))).is_true()
	# The last one gone: the hotbar holds none to throw.
	inventories._apply_gear(100)
	assert_object(inv.at(2)).is_null()
	assert_bool(body.stats.throwables.has(Items.index(&"jar_poison"))).is_false()


func test_a_special_bolt_is_taken_once_per_shot() -> void:
	var world := auto_free(World.new(false)) as World
	add_child(world)
	var body := SimPlayer.new()
	body.name = "Player7"
	body.peer_id = 7
	world.players.add_child(body)
	var inventories := auto_free(Inventories.new()) as Inventories
	inventories.net = auto_free(Net.new()) as Net
	inventories.world = world
	add_child(inventories)
	var inv := Inventory.starting_kit()
	inv.cells[Inventory.Cell.BOLTS] = Inventory.Stack.new(&"bolt_fire", 5)
	inventories.add_peer(7, inv)
	body._set_action(SimPlayer.Action.SHOOT)
	inventories._apply_gear(40)
	inventories._apply_gear(42)
	assert_int(inv.at(Inventory.Cell.BOLTS).count).is_equal(4)
	inventories._apply_gear(60)
	assert_int(inv.at(Inventory.Cell.BOLTS).count).is_equal(3)
