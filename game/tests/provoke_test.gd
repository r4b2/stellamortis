extends GdUnitTestSuite
## M73 task 2: a shot enemy fights back (Mob.provoked): a hit from beyond its notice and leash
## makes it chase the shooter, its camp mates within call_radius join at once, others do not,
## and it calms down once Tuning.hit_chase is over.

const DELTA := 1.0 / 30.0
## The shooter stands 40 m south of the camp, out of every sense.
const SHOOTER := Vector3(0, 0, 40)

var _world: Node3D
var _player: SimPlayer
var _hit: Enemy
var _mate: Enemy
var _other: Enemy


func before_test() -> void:
	_world = auto_free(Node3D.new()) as Node3D
	add_child(_world)
	FlatGround.add(_world)
	_player = SimPlayer.new()
	_world.add_child(_player)
	_player.place(SHOOTER)
	_hit = _make(Vector3.ZERO)
	_mate = _make(Vector3(6, 0, 0))
	# Beyond both their call radii (14 m), on the far side from the shooter.
	_other = _make(Vector3(0, 0, -24))


## A swordsman at a point, facing away from the shooter (-Z).
func _make(at: Vector3) -> Enemy:
	var enemy := Enemy.new()
	enemy.kind = Combat.enemy_kind(&"swordsman")
	_world.add_child(enemy)
	enemy.home = Transform3D(Basis.IDENTITY, at)
	enemy.reset(Enemy.Action.IDLE)
	return enemy


func _run(ticks: int) -> void:
	for i in ticks:
		await get_tree().physics_frame
		for enemy: Enemy in [_hit, _mate, _other]:
			enemy._rollback_tick(DELTA, i, true)


## Where a bolt from the shooter strikes the enemy.
func _shoot(enemy: Enemy) -> void:
	var from := enemy.global_position + (SHOOTER - enemy.global_position).normalized()
	enemy.take_hit(10.0, from, Tuning.data().bolt_knockback)


func test_a_bolt_from_40_m_pulls_the_camp_toward_the_shooter() -> void:
	await _run(3)
	assert_int(_hit.awareness).is_equal(Enemy.Awareness.UNAWARE)
	_shoot(_hit)
	await _run(1)
	assert_int(_hit.awareness).is_equal(Enemy.Awareness.ALERTED)
	assert_int(_mate.awareness).is_equal(Enemy.Awareness.ALERTED)
	assert_bool(Mob.provoked(_mate)).is_true()
	await _run(Combat.ticks(2.0))
	var gained := SHOOTER.distance_to(_hit.home.origin) - SHOOTER.distance_to(_hit.global_position)
	assert_float(gained).is_greater(4.0)
	gained = SHOOTER.distance_to(_mate.home.origin) - SHOOTER.distance_to(_mate.global_position)
	assert_float(gained).is_greater(4.0)
	assert_int(_other.awareness).is_equal(Enemy.Awareness.UNAWARE)
	assert_float(_other.global_position.distance_to(_other.home.origin)).is_less(0.5)


func test_it_gives_up_after_the_chase_and_calms_at_its_post() -> void:
	_shoot(_hit)
	await _run(Combat.ticks(Tuning.data().hit_chase) + 1)
	assert_bool(Mob.provoked(_hit)).is_false()
	# The shooter is beyond its leash: it walks home and calms down there.
	await _run(Combat.ticks(12.0))
	assert_float(_hit.global_position.distance_to(_hit.home.origin)).is_less(1.5)
	assert_int(_hit.awareness).is_equal(Enemy.Awareness.SUSPICIOUS)


func test_a_fresh_enemy_is_not_provoked() -> void:
	assert_bool(Mob.provoked(_hit)).is_false()
	_hit.awareness = Enemy.Awareness.ALERTED
	await _run(2)
	# Alerted at its post with no one in reach: it calms down, as before M73.
	assert_int(_hit.awareness).is_equal(Enemy.Awareness.SUSPICIOUS)
