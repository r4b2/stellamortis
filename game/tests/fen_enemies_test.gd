extends GdUnitTestSuite
## M60's enemy kinds on flat ground: the bog wight's lobbed spit comes down where the target stood
## and leaves a slowing pool (rolled back area slots that travel only while they last), the wisp
## bursts as its attack ends (no XP), the drowned's leap closes long gaps, waves hit only walkers
## on the ground, and Myrkfen's camps are made of its own kinds.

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
	_player.place(Vector3(0, 0, 12))
	_enemy = _make(&"bog_wight")


func _make(kind: StringName) -> Enemy:
	var enemy := Enemy.new()
	enemy.kind = Combat.enemy_kind(kind)
	enemy.make_bolts(4)
	GroundAreas.make(enemy, 3)
	_world.add_child(enemy)
	# Faces +Z, toward the player.
	enemy.home = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	enemy.reset(Enemy.Action.IDLE)
	return enemy


func _run(ticks: int, enemy := _enemy) -> void:
	for i in ticks:
		await get_tree().physics_frame
		enemy._rollback_tick(DELTA, 0, true)
		_player.step(Vector2.ZERO, 0.0, 0, DELTA)


func test_a_lob_comes_down_on_the_point() -> void:
	var gravity := Vector3(0, -3.5, 0)
	var to := Vector3(9.0, -1.2, 4.0)
	var velocity := GroundAreas.lob(to, gravity, 1.4)
	var at := Vector3.ZERO
	# The way Enemy._fly_bolts steps a bolt.
	for n in Combat.ticks(1.4):
		velocity += gravity * DELTA
		at += velocity * DELTA
	assert_float(at.distance_to(to)).is_less(0.3)
	# It flies high, not flat: the apex is well over the straight line.
	assert_float(GroundAreas.lob(to, gravity, 1.4).y).is_greater(1.0)


func test_the_spit_leaves_a_slowing_pool_where_it_lands() -> void:
	_player.place(Vector3(0, 0, 10))
	await _run(2)
	_enemy.awareness = Enemy.Awareness.ALERTED
	_enemy._start_attack(0)
	var spit := _enemy.shot_def()
	await _run(_enemy.windup_ticks() + 1)
	assert_int(_enemy.bolt_life[0]).is_greater(0)
	# The player steps aside: the spit lands where it stood.
	_player.place(Vector3(4, 0, 10))
	await _run(Combat.ticks(spit.lob) + 3)
	assert_int(_enemy.area_life[0]).is_greater(0)
	assert_float(_enemy.area_pos[0].distance_to(Vector3(0, 0, 10))).is_less(0.8)
	var t := Tuning.data()
	assert_float(Mire.scale(_player, t)).is_equal(1.0)
	_player.place(_enemy.area_pos[0])
	assert_float(Mire.scale(_player, t)).is_equal(spit.area_slow)
	var before := _player.health
	await _run(30)
	assert_float(_player.health).is_less(before)
	# It dries up after area_time.
	await _run(Combat.ticks(spit.area_time))
	assert_int(_enemy.area_life[0]).is_equal(0)
	assert_float(Mire.scale(_player, t)).is_equal(1.0)


func test_areas_travel_only_while_they_last() -> void:
	_enemy._set_action(Enemy.Action.IDLE)
	var quiet := _enemy.net_combat.size()
	GroundAreas.leave(_enemy, Vector3(1, 2, 3), Enemy.SHOT_AREA, _enemy.shot_def())
	var bytes := _enemy.net_combat
	assert_int(bytes.size()).is_equal(quiet + 15)
	var other := auto_free(Enemy.new()) as Enemy
	other.kind = _enemy.kind
	other.make_bolts(4)
	GroundAreas.make(other, 3)
	other.net_combat = bytes
	assert_int(other.area_life[0]).is_equal(_enemy.area_life[0])
	assert_vector(other.area_pos[0]).is_equal(Vector3(1, 2, 3))
	assert_int(other.area_attack[0]).is_equal(Enemy.SHOT_AREA)
	_enemy.area_life[0] = 0
	other.net_combat = _enemy.net_combat
	assert_int(other.area_life[0]).is_equal(0)


func test_a_wave_hits_only_walkers_on_the_ground() -> void:
	var swing := AttackDef.new()
	swing.area_time = 3.0
	swing.area_radius = 1.6
	swing.area_wave = 9.0
	swing.area_dps = 150.0
	Combat._attacks[&"test_wave"] = swing
	_enemy.def = _enemy.def.duplicate() as EnemyDef
	_enemy.def.attacks = [&"test_wave"] as Array[StringName]
	_player.place(Vector3(0, 0, 9))
	await _run(2)
	GroundAreas.leave(_enemy, Vector3.ZERO, 0, swing)
	# Half a second: the ring is 4.5 m out, short of the player.
	_enemy.area_life[0] -= Combat.ticks(0.5)
	assert_bool(Mire.inside(_enemy, 0, _player)).is_false()
	_enemy.area_life[0] -= Combat.ticks(0.5)
	assert_bool(Mire.inside(_enemy, 0, _player)).is_true()
	_player.grounded = false
	assert_bool(Mire.inside(_enemy, 0, _player)).is_false()


func test_the_wisp_bursts_as_its_attack_ends() -> void:
	var wisp := _make(&"wisp")
	_enemy.reset(Enemy.Action.HIDDEN)
	_player.place(Vector3(0, 0, 1.5))
	wisp.awareness = Enemy.Awareness.ALERTED
	var before := _player.health
	wisp._start_attack(0)
	var swing := wisp.attack_def()
	await _run(wisp.windup_ticks() + Combat.ticks(swing.active) + 2, wisp)
	assert_int(wisp.action).is_equal(Enemy.Action.DOWN)
	assert_float(wisp.health).is_greater(0.0)
	assert_float(_player.health).is_less(before)
	assert_bool(wisp.def.bursts).is_true()


func test_the_drowned_leap_closes_long_gaps() -> void:
	var def := Combat.enemy_def(Combat.enemy_kind(&"drowned"))
	assert_int(Mob._gap_closer(def, 10.0)).is_equal(1)
	assert_float(Combat.attack(def.attacks[1]).leap).is_greater(
		Combat.attack(&"berserker_leap").leap
	)


func test_myrkfen_camps_are_its_own_kinds() -> void:
	var fen := Layout.realm_by_id("myrkfen")
	var own := [&"drowned", &"bog_wight", &"wisp"]
	var seen := {}
	for point in Spawner.points(fen, 1234):
		var id := Combat.ENEMY_KINDS[point.kind]
		assert_bool(own.has(id)).override_failure_message(String(id)).is_true()
		seen[id] = true
	assert_int(seen.size()).is_equal(own.size())
	for point in Spawner.points(Layout.realms()[0], 1234):
		assert_bool(own.has(Combat.ENEMY_KINDS[point.kind])).is_false()
