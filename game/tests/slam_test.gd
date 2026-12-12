extends GdUnitTestSuite
## M74 jump slam (Slam) on flat ground with the sword: the push, the strike on the landing tick
## only, the circle around the landing spot and the air time cap off a ledge.

const DELTA := 1.0 / 30.0
const B := PlayerControls.Buttons

var _world: Node3D
var _player: SimPlayer
var _passive: Enemy
var _swinger: Enemy
var _dummies: Array[Enemy] = []


func before_test() -> void:
	_world = auto_free(Node3D.new()) as Node3D
	add_child(_world)
	FlatGround.add(_world)
	_dummies.clear()
	_passive = _dummy(0, Vector3(-4.0, 0.0, -10.0))
	_swinger = _dummy(1, Vector3(4.0, 0.0, -10.0))
	_player = SimPlayer.new()
	_world.add_child(_player)
	_player.place(Vector3(0, 0, 0))


func _dummy(index: int, at: Vector3) -> Enemy:
	var dummy := Enemy.new()
	dummy.kind = Combat.enemy_kind(&"dummy")
	dummy.index = index
	dummy.passive = true
	dummy.facing = Vector3.BACK
	_world.add_child(dummy)
	dummy.global_transform = Transform3D(SimPlayer.frame(Vector3.UP, dummy.facing), at)
	_dummies.append(dummy)
	return dummy


func _run(ticks: int, buttons := 0) -> void:
	for i in ticks:
		await get_tree().physics_frame
		for dummy in _dummies:
			dummy._rollback_tick(DELTA, 0, true)
		_player.step(Vector2.ZERO, 0.0, buttons, DELTA)


func _lost(dummy: Enemy) -> float:
	return dummy.max_health - dummy.health


## M74: falling from 3 m the slam outlasts the swing's windup (the old strike hit in the air,
## its arc ignores height); the dummy ahead takes nothing before the landing tick, the hit on it.
func test_the_slam_strikes_on_the_landing_tick_and_not_before() -> void:
	_passive.global_position = Vector3(0, 0, -1.5)
	_player.place(Vector3(0, 3, 0))
	await _run(1)
	assert_bool(_player.grounded).is_false()
	await _run(1, B.ATTACK)
	assert_int(_player.action).is_equal(SimPlayer.Action.JUMP_ATTACK)
	var down := -_player.velocity.dot(Vector3.UP)
	assert_float(down).is_greater_equal(Tuning.data().slam_push)
	var windup := Combat.attack(&"sword_jump").windup_ticks()
	while not _player.grounded:
		assert_float(_lost(_passive)).is_equal(0.0)
		assert_int(_player.action_length).is_equal(0)
		await _run(1)
	assert_int(_player.action_time).is_greater(windup + 1)
	assert_float(_lost(_passive)).is_greater(0.0)
	assert_int(_player.action_length).is_greater(0)


## M74: a fast dive from 8 m lands far ahead of where it started; a dummy beside the landing spot
## is hit, one under the top of the jump is not (a dry run finds the landing spot).
func test_the_slam_hits_beside_the_landing_spot_and_not_under_the_top() -> void:
	var landed := await _dive()
	assert_float(landed.distance_to(Vector3.ZERO)).is_greater(3.5)
	_passive.health = _passive.max_health
	_passive.global_position = Vector3.ZERO
	_swinger.global_position = landed + Vector3.RIGHT * 1.5
	assert_float((await _dive()).distance_to(landed)).is_less(0.05)
	assert_float(_lost(_swinger)).is_greater(0.0)
	assert_float(_lost(_passive)).is_equal(0.0)


## From 8 m up moving 8 m/s forward, a jump attack pressed at once; returns where it landed.
func _dive() -> Vector3:
	_player.place(Vector3(0, 8, 0))
	_player.velocity = Vector3.FORWARD * 8.0
	_player.action = SimPlayer.Action.NONE
	_player.stamina = _player.max_stamina()
	await _run(1)
	await _run(1, B.ATTACK)
	assert_int(_player.action).is_equal(SimPlayer.Action.JUMP_ATTACK)
	while not _player.grounded:
		await _run(1)
	return _player.global_position


## M74: off a ledge with no ground under it, the slam strikes at Tuning.slam_air_time (a dummy put
## by the feet then is hit) and recovers in the air.
func test_a_slam_that_never_lands_strikes_at_the_air_time_cap() -> void:
	var cap := Combat.ticks(Tuning.data().slam_air_time)
	var landing := Combat.ticks(Combat.attack(&"sword_jump").landing)
	_player.place(Vector3(300, 0, 0))
	await _run(1)
	await _run(1, B.ATTACK)
	assert_int(_player.action).is_equal(SimPlayer.Action.JUMP_ATTACK)
	while _player.action_time < cap - 1:
		await _run(1)
	assert_int(_player.action_length).is_equal(0)
	# Where the feet will be after the next tick's fall, a little ahead.
	var fall := _player.velocity * DELTA
	_passive.global_position = _player.global_position + fall + Vector3.FORWARD * 0.8
	await _run(1)
	assert_bool(_player.grounded).is_false()
	assert_int(_player.action_length).is_equal(cap + landing)
	assert_float(_lost(_passive)).is_greater(0.0)
	await _run(landing)
	assert_int(_player.action).is_equal(SimPlayer.Action.NONE)


## M74: the push is slam_push under slam_gravity, faster under a weaker pull, never endless.
func test_the_slam_push_grows_under_a_weak_pull() -> void:
	var t := Tuning.data()
	assert_float(Slam.push_speed(t, t.slam_gravity)).is_equal_approx(t.slam_push, 0.001)
	assert_float(Slam.push_speed(t, 3.5)).is_greater(t.slam_push)
	assert_float(Slam.push_speed(t, 18.0)).is_less(t.slam_push)
	assert_float(Slam.push_speed(t, 0.0)).is_equal_approx(t.slam_push * 3.0, 0.001)
