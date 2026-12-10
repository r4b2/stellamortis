extends GdUnitTestSuite
## M56 downed and revive (Downed): alone a fallen player dies, with an ally near it goes down; the
## clock, the Warden or a wipe ends it in death; an ally holding USE lifts it with part of its
## health and a grace; each revive shortens the next clock; enemies skip the downed.

const DELTA := 1.0 / 30.0
const B := PlayerControls.Buttons

var _world: Node3D
var _a: SimPlayer
var _b: SimPlayer
var _mob: Enemy
var _warden: Enemy


func before_test() -> void:
	_world = auto_free(Node3D.new()) as Node3D
	add_child(_world)
	FlatGround.add(_world)
	_mob = _enemy(0, &"dummy", Vector3(0, 0, -20))
	_warden = _enemy(1, &"warden", Vector3(0, 0, -30))
	_a = _player(1, Vector3.ZERO)
	_b = _player(2, Vector3(1.0, 0, 0))


func _enemy(index: int, kind: StringName, at: Vector3) -> Enemy:
	var enemy := Enemy.new()
	enemy.kind = Combat.enemy_kind(kind)
	enemy.index = index
	enemy.passive = true
	_world.add_child(enemy)
	enemy.global_transform = Transform3D(Basis.IDENTITY, at)
	return enemy


func _player(peer: int, at: Vector3) -> SimPlayer:
	var player := SimPlayer.new()
	player.peer_id = peer
	_world.add_child(player)
	player.place(at)
	return player


## Steps both players; b holds b_buttons.
func _run(ticks: int, b_buttons := 0) -> void:
	for i in ticks:
		await get_tree().physics_frame
		_a.step(Vector2.ZERO, 0.0, 0, DELTA)
		_b.step(Vector2.ZERO, 0.0, b_buttons, DELTA)


## A hit from the dummy that takes all of p's health.
func _fell(p: SimPlayer) -> void:
	var def := AttackDef.new()
	def.damage = 10.0
	p.health = 1.0
	p._take(_mob, def, Tuning.data())


func test_alone_a_fallen_player_dies() -> void:
	_b.place(Vector3(Tuning.data().downed_ally_range + 5.0, 0, 0))
	_fell(_a)
	assert_int(_a.action).is_equal(SimPlayer.Action.DEAD)
	assert_float(_a.health).is_equal(0.0)


func test_with_an_ally_near_it_goes_down_and_bleeds_out() -> void:
	var t := Tuning.data()
	_a.status_left[Status.Kind.POISON] = 50
	_fell(_a)
	assert_int(_a.action).is_equal(SimPlayer.Action.DOWNED)
	assert_int(_a.action_length).is_equal(Combat.ticks(t.downed_time))
	assert_int(_a.status_left[Status.Kind.POISON]).is_equal(0)
	assert_bool(Downed.fallen(_a)).is_true()
	# No attack while down.
	_a.step(Vector2.ZERO, 0.0, B.ATTACK, DELTA)
	assert_int(_a.action).is_equal(SimPlayer.Action.DOWNED)
	_a.action_time = _a.action_length - 3
	await _run(2)
	assert_int(_a.action).is_equal(SimPlayer.Action.DOWNED)
	await _run(2)
	assert_int(_a.action).is_equal(SimPlayer.Action.DEAD)


func test_the_warden_finishes_a_downed_player_a_mob_does_not() -> void:
	_fell(_a)
	_a.invulnerable = 0
	_a._take(_mob, Combat.attack(&"dummy_swing"), Tuning.data())
	assert_int(_a.action).is_equal(SimPlayer.Action.DOWNED)
	_a._take(_warden, Combat.attack(&"warden_slam"), Tuning.data())
	assert_int(_a.action).is_equal(SimPlayer.Action.DEAD)


func test_holding_use_lifts_with_health_and_grace() -> void:
	var t := Tuning.data()
	_fell(_a)
	_a.flask_charges = 1
	var hold := Combat.ticks(t.revive_time)
	await _run(hold - 1, B.USE)
	assert_int(_b.revive_progress).is_equal(hold - 1)
	assert_int(_a.action).is_equal(SimPlayer.Action.DOWNED)
	await _run(1, B.USE)
	assert_int(_a.action).is_equal(SimPlayer.Action.NONE)
	assert_float(_a.health).is_equal_approx(t.revive_health * _a.max_health(), 0.001)
	assert_int(_a.invulnerable).is_greater(Combat.ticks(t.revive_grace) - 3)
	assert_int(_a.revives).is_equal(1)
	assert_int(_a.flask_charges).is_equal(1)
	assert_int(_b.revive_progress).is_equal(0)


func test_letting_go_or_moving_resets_the_hold() -> void:
	_fell(_a)
	await _run(20, B.USE)
	assert_int(_b.revive_progress).is_equal(20)
	await _run(1)
	assert_int(_b.revive_progress).is_equal(0)
	await _run(10, B.USE)
	await get_tree().physics_frame
	_b.step(Vector2(0, 1), 0.0, B.USE, DELTA)
	assert_int(_b.revive_progress).is_equal(0)
	# Too far: nothing.
	_b.place(Vector3(Tuning.data().revive_range + 1.0, 0, 0))
	await _run(5, B.USE)
	assert_int(_b.revive_progress).is_equal(0)


func test_each_revive_shortens_the_next_clock_and_a_respawn_resets_it() -> void:
	var t := Tuning.data()
	_fell(_a)
	var first := _a.action_length
	Downed.lift(_a, t)
	_fell(_a)
	assert_int(_a.action_length).is_equal(Downed.bleed_ticks(t, 1))
	assert_int(_a.action_length).is_less(first)
	assert_int(Downed.bleed_ticks(t, 50)).is_equal(Combat.ticks(t.downed_time * t.revive_floor))
	_a._respawn(t)
	assert_int(_a.revives).is_equal(0)


func test_a_wipe_kills_every_downed_player() -> void:
	var c := _player(3, Vector3(-1.0, 0, 0))
	_fell(_a)
	_fell(_b)
	assert_int(_a.action).is_equal(SimPlayer.Action.DOWNED)
	assert_int(_b.action).is_equal(SimPlayer.Action.DOWNED)
	# The last one standing falls with nobody up: dead, and the downed follow within a tick.
	_fell(c)
	assert_int(c.action).is_equal(SimPlayer.Action.DEAD)
	await _run(1)
	assert_int(_a.action).is_equal(SimPlayer.Action.DEAD)
	assert_int(_b.action).is_equal(SimPlayer.Action.DEAD)


func test_enemies_skip_the_downed() -> void:
	_b.place(Vector3(0, 0, 10))
	assert_object(_mob.nearest_player(100.0)).is_same(_a)
	_fell(_a)
	assert_object(_mob.nearest_player(100.0)).is_same(_b)


func test_a_status_tick_fells_into_downed() -> void:
	_a.health = 0.5
	# The next tick is a burn tick (Status.tick: on whole periods).
	_a.status_left[Status.Kind.BURN] = Combat.ticks(Tuning.data().status_period) + 1
	await _run(2)
	assert_int(_a.action).is_equal(SimPlayer.Action.DOWNED)
	assert_float(_a.health).is_equal(0.0)
