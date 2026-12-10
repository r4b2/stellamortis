extends GdUnitTestSuite
## M49 task 1: the poise meter drains by a hit's poise, breaks at 0 into BROKEN, refills when
## BROKEN ends and after a pause without hits; criticals on a broken enemy; the dummies never
## break; armor's poise keeps light enemy hits from staggering a player.

const DELTA := 1.0 / 30.0

var _world: Node3D
var _player: SimPlayer
var _enemy: Enemy


func before_test() -> void:
	_world = auto_free(Node3D.new()) as Node3D
	add_child(_world)
	FlatGround.add(_world)
	_player = SimPlayer.new()
	_world.add_child(_player)
	_player.place(Vector3(0, 0, 2))
	_enemy = _make(&"swordsman")


func _make(kind: StringName) -> Enemy:
	var enemy := Enemy.new()
	enemy.kind = Combat.enemy_kind(kind)
	_world.add_child(enemy)
	# Faces +Z, toward the player.
	enemy.home = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	enemy.reset(Enemy.Action.IDLE)
	return enemy


func _run(ticks: int) -> void:
	for i in ticks:
		await get_tree().physics_frame
		_enemy._rollback_tick(DELTA, 0, true)


## Health the player's swing `id` takes off the enemy (health raised: a critical would kill it).
func _swing(id: StringName) -> float:
	_enemy.health = 10000.0
	_player.attack = Combat.player_attack_index(id)
	var before := _enemy.health
	PlayerHits.melee(_player, _enemy, Combat.attack(id))
	return before - _enemy.health


func test_poise_drains_by_poise_damage_and_breaks_at_zero() -> void:
	var full := _enemy.def.poise_max
	assert_int(_enemy.poise_left).is_equal(full)
	_enemy.take_hit(1.0, Vector3(0, 0, 2), 0.0, 0.0, 40.0)
	assert_int(_enemy.poise_left).is_equal(full - 40)
	assert_int(_enemy.action).is_not_equal(Enemy.Action.BROKEN)
	_enemy.take_hit(1.0, Vector3(0, 0, 2), 0.0, 0.0, float(full))
	assert_int(_enemy.poise_left).is_equal(0)
	assert_int(_enemy.action).is_equal(Enemy.Action.BROKEN)
	# A flinch does not end the kneel.
	_enemy.take_hit(1.0, Vector3(0, 0, 2), 0.0, 2.0, 10.0)
	assert_int(_enemy.action).is_equal(Enemy.Action.BROKEN)


func test_broken_ends_after_broken_time_with_a_full_meter() -> void:
	_enemy._break(100000.0)
	assert_int(_enemy.action).is_equal(Enemy.Action.BROKEN)
	await _run(Combat.ticks(_enemy.def.broken_time) - 1)
	assert_int(_enemy.action).is_equal(Enemy.Action.BROKEN)
	await _run(2)
	assert_int(_enemy.action).is_not_equal(Enemy.Action.BROKEN)
	assert_int(_enemy.poise_left).is_equal(_enemy.def.poise_max)


func test_poise_refills_after_the_delay_without_hits() -> void:
	var def := _enemy.def
	_enemy.take_hit(1.0, Vector3(0, 0, 2), 0.0, 0.0, 60.0)
	var left := _enemy.poise_left
	await _run(Combat.ticks(def.poise_delay))
	assert_int(_enemy.poise_left).is_equal(left)
	await _run(Combat.TICKRATE)
	assert_int(_enemy.poise_left).is_equal(mini(def.poise_max, left + roundi(def.poise_regen)))
	await _run(Combat.ticks(def.poise_max / def.poise_regen))
	assert_int(_enemy.poise_left).is_equal(def.poise_max)


func test_a_heavy_on_a_broken_enemy_is_a_critical() -> void:
	var plain := _swing(&"heavy")
	_enemy.reset(Enemy.Action.IDLE)
	_enemy._break(100000.0)
	assert_float(_swing(&"heavy")).is_equal_approx(plain * _enemy.def.critical, 0.01)


func test_a_sword_light_is_no_critical_and_a_daggers_light_is() -> void:
	var plain := _swing(&"light_1")
	_enemy.reset(Enemy.Action.IDLE)
	_enemy._break(100000.0)
	assert_float(_swing(&"light_1")).is_equal_approx(plain, 0.01)
	_player.main_hand = Items.index(&"daggers_seax")
	_enemy.reset(Enemy.Action.IDLE)
	plain = _swing(&"daggers_1")
	_enemy.reset(Enemy.Action.IDLE)
	_enemy._break(100000.0)
	assert_float(_swing(&"daggers_1")).is_equal_approx(plain * _enemy.def.critical, 0.01)


func test_the_dummies_never_break() -> void:
	_enemy = _make(&"dummy")
	_enemy.take_hit(1.0, Vector3(0, 0, 2), 0.0, 0.0, 100000.0)
	_enemy._break(100000.0)
	assert_int(_enemy.action).is_not_equal(Enemy.Action.BROKEN)
	# Nor are they backstabbed (from behind, unaware).
	_player.place(Vector3(0, 0, -2))
	assert_bool(PlayerHits.backstab(_player, _enemy)).is_false()


func test_armor_poise_shrugs_off_light_hits() -> void:
	var t := Tuning.data()
	var shot := Combat.attack(&"mob_shot")
	_player.armor = 0
	_player._take_hit(_enemy, shot, t)
	assert_int(_player.action).is_equal(SimPlayer.Action.STAGGER)
	_player._set_action(SimPlayer.Action.NONE)
	_player.armor = ceili(shot.flinch / t.armor_poise) + 1
	assert_float(Loadout.poise(_player.armor, t)).is_greater(shot.flinch)
	_player._take_hit(_enemy, shot, t)
	assert_int(_player.action).is_equal(SimPlayer.Action.NONE)
	# A hit with a longer flinch than the armor's poise still staggers.
	_player._take_hit(_enemy, Combat.attack(&"warden_slam"), t)
	assert_int(_player.action).is_equal(SimPlayer.Action.STAGGER)
