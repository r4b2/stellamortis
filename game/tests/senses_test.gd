extends GdUnitTestSuite
## M49 task 2: enemy senses (sight cone and range, hearing by the player's move, the call to
## others), crouching, and the backstab on an unaware enemy.

const DELTA := 1.0 / 30.0
const B := PlayerControls.Buttons

var _world: Node3D
var _player: SimPlayer
var _enemy: Enemy


func before_test() -> void:
	_world = auto_free(Node3D.new()) as Node3D
	add_child(_world)
	FlatGround.add(_world)
	_player = SimPlayer.new()
	_world.add_child(_player)
	_player.place(Vector3(0, 0, 100))
	_enemy = _make(Vector3.ZERO)


## A swordsman at a point, facing +Z.
func _make(at: Vector3) -> Enemy:
	var enemy := Enemy.new()
	enemy.kind = Combat.enemy_kind(&"swordsman")
	_world.add_child(enemy)
	enemy.home = Transform3D(Basis(Vector3.UP, PI), at)
	enemy.reset(Enemy.Action.IDLE)
	return enemy


## Puts the player at a point, moving along the ground at a speed.
func _stand(at: Vector3, speed := 0.0, crouched := false) -> void:
	_player.place(at)
	_player.velocity = Vector3.RIGHT * speed
	_player.crouched = crouched


func _sense() -> void:
	await get_tree().physics_frame
	Mob.sense(_enemy)


func test_it_does_not_see_a_player_behind_it() -> void:
	_stand(Vector3(0, 0, -6))
	await _sense()
	assert_int(_enemy.awareness).is_equal(Enemy.Awareness.UNAWARE)


func test_it_sees_a_player_in_its_cone_and_range() -> void:
	_stand(Vector3(0, 0, _enemy.def.sight + 4.0))
	await _sense()
	assert_int(_enemy.awareness).is_equal(Enemy.Awareness.UNAWARE)
	_stand(Vector3(0, 0, _enemy.def.sight - 2.0))
	await _sense()
	assert_int(_enemy.awareness).is_equal(Enemy.Awareness.ALERTED)


func test_it_hears_a_sprint_farther_than_a_crouch() -> void:
	var t := Tuning.data()
	var hearing := _enemy.def.hearing
	# Behind it: heard, never seen.
	_stand(Vector3(0, 0, -hearing * 0.75), t.crouch_speed, true)
	await _sense()
	assert_int(_enemy.awareness).is_equal(Enemy.Awareness.UNAWARE)
	_stand(Vector3(0, 0, -hearing * 1.5), t.walk_speed)
	await _sense()
	assert_int(_enemy.awareness).is_equal(Enemy.Awareness.UNAWARE)
	_stand(Vector3(0, 0, -hearing * 1.5), t.sprint_speed)
	await _sense()
	assert_int(_enemy.awareness).is_equal(Enemy.Awareness.SUSPICIOUS)
	# Standing still makes no sound.
	_enemy.awareness = Enemy.Awareness.UNAWARE
	_stand(Vector3(0, 0, -1.5))
	await _sense()
	assert_int(_enemy.awareness).is_equal(Enemy.Awareness.UNAWARE)


func test_an_alerted_enemy_alerts_others_within_its_call_radius() -> void:
	var call := _enemy.def.call_radius
	var near := _make(Vector3(call - 1.0, 0, 0))
	var far := _make(Vector3(-call - 1.0, 0, 0))
	_enemy.awareness = Enemy.Awareness.ALERTED
	await get_tree().physics_frame
	Mob.sense(near)
	Mob.sense(far)
	assert_int(near.awareness).is_equal(Enemy.Awareness.ALERTED)
	assert_int(far.awareness).is_equal(Enemy.Awareness.UNAWARE)


func test_a_hit_alerts_and_the_warden_always_is() -> void:
	_enemy.take_hit(1.0, Vector3(0, 0, -2))
	assert_int(_enemy.awareness).is_equal(Enemy.Awareness.ALERTED)
	_enemy.reset(Enemy.Action.IDLE)
	assert_int(_enemy.awareness).is_equal(Enemy.Awareness.UNAWARE)
	var boss := _make(Vector3(30, 0, 0))
	boss.become(Combat.enemy_kind(&"warden"), boss.home, Enemy.Action.IDLE)
	assert_int(boss.awareness).is_equal(Enemy.Awareness.ALERTED)


func test_a_backstab_on_an_unaware_enemy_multiplies_and_breaks_poise() -> void:
	_stand(Vector3(0, 0, -2))
	var heavy := Combat.attack(&"heavy")
	_player.attack = Combat.player_attack_index(&"heavy")
	_enemy.awareness = Enemy.Awareness.ALERTED
	_enemy.health = 10000.0
	var before := _enemy.health
	PlayerHits.melee(_player, _enemy, heavy)
	var plain := before - _enemy.health
	assert_int(_enemy.action).is_not_equal(Enemy.Action.BROKEN)
	_enemy.reset(Enemy.Action.IDLE)
	_enemy.health = 10000.0
	before = _enemy.health
	PlayerHits.melee(_player, _enemy, heavy)
	assert_float(before - _enemy.health).is_equal_approx(plain * Tuning.data().backstab, 0.01)
	assert_int(_enemy.action).is_equal(Enemy.Action.BROKEN)
	assert_int(_enemy.awareness).is_equal(Enemy.Awareness.ALERTED)
	# From the front it is no backstab, aware or not.
	_enemy.reset(Enemy.Action.IDLE)
	_stand(Vector3(0, 0, 2))
	assert_bool(PlayerHits.backstab(_player, _enemy)).is_false()


func test_crouch_toggles_slows_and_stands_up_on_a_roll() -> void:
	_player.place(Vector3(0, 0, 50))
	_player.step(Vector2.ZERO, 0.0, B.CROUCH, DELTA)
	assert_bool(_player.crouched).is_true()
	for i in 30:
		await get_tree().physics_frame
		_player.step(Vector2(0, 1), 0.0, B.SPRINT, DELTA)
	assert_bool(_player.crouched).is_true()
	var along := _player.velocity - _player.up * _player.velocity.dot(_player.up)
	assert_float(along.length()).is_less_equal(Tuning.data().crouch_speed + 0.01)
	_player.step(Vector2.ZERO, 0.0, B.ROLL, DELTA)
	assert_bool(_player.crouched).is_false()
	_player._set_action(SimPlayer.Action.NONE)
	_player.step(Vector2.ZERO, 0.0, B.CROUCH, DELTA)
	_player.step(Vector2.ZERO, 0.0, 0, DELTA)
	_player.step(Vector2.ZERO, 0.0, B.CROUCH, DELTA)
	assert_bool(_player.crouched).is_false()
