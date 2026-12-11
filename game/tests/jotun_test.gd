extends GdUnitTestSuite
## M60 task 4: the drowned jotun, Myrkfen's boss, on its island: it waits hidden in the realm's
## boss slot, rises for the ring, scales with the players, sets jotun_fallen (and the level cap);
## its moves: a wading sweep that churns a slowing pool around it, rocks hurled on lobbed arcs
## that land where a player stood and splash, and in phase 2 a wave that runs out along the ground.

const DELTA := 1.0 / 30.0
const SEED := 1234

var _world: World
var _fight: Encounter
var _site: BossSite
var _players: Array[SimPlayer] = []


func after_test() -> void:
	Layout.set_world_seed(0)


func before_test() -> void:
	_world = auto_free(World.new(false)) as World
	add_child(_world)
	_world.build(SEED, "test")
	_world.chunks.anchors = func() -> Array: return []
	_fight = Encounter.of(_world, "myrkfen")
	_site = _fight.site
	_world.chunks.ensure_around(_site.center(), 40.0)
	_players.clear()
	_add_player(_ground(30.0))


func _add_player(at: Vector3) -> SimPlayer:
	var player := SimPlayer.new()
	player.peer_id = _players.size() + 1
	_world.players.add_child(player)
	player.place(at)
	_players.append(player)
	return player


## A spot on the ground this many meters from the ring's center.
func _ground(meters: float) -> Vector3:
	var up := _site.direction
	var east := up.cross(Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT).normalized()
	var toward := (up * _site.realm.radius + east * meters).normalized()
	return Terrain.surface(_site.realm, SEED, toward) + toward * 0.1


func _boss() -> Enemy:
	return _fight.boss


func _run(ticks: int) -> void:
	for i in ticks:
		await get_tree().physics_frame
		for fight in _world.encounters:
			fight._rollback_tick(DELTA, 0, true)
		for node in get_tree().get_nodes_in_group(Enemy.GROUP):
			node.call("_rollback_tick", DELTA, 0, true)
		for player in _players:
			player.step(Vector2.ZERO, 0.0, 0, DELTA)


func _raise() -> void:
	_players[0].place(_ground(4.0))
	await _run(1)
	await _run(Combat.ticks(_boss().def.rise_time) + 1)


## Starts a move at once, the player standing `meters` out in front of it.
func _move(move: Jotun.Move, meters: float) -> void:
	await _raise()
	var boss := _boss()
	_players[0].place(_ground(meters))
	boss._turn_toward(_players[0].global_position, 100.0, 1.0)
	boss._start_attack(move)


func test_the_jotun_waits_on_its_island_and_falls_for_the_flag() -> void:
	assert_str(String(Combat.ENEMY_KINDS[_boss().kind])).is_equal("jotun")
	assert_str(_boss().name).is_equal("Pool1")
	assert_int(_boss().action).is_equal(Enemy.Action.HIDDEN)
	assert_bool(_boss().def.is_boss()).is_true()
	# The island stands over the water.
	var field := Terrain.Field.new(_site.realm, SEED)
	assert_float(field.height(_site.direction)).is_greater(field.water_line())
	_add_player(_ground(2.0))
	await _raise()
	assert_int(_fight.phase).is_equal(Encounter.Phase.BOSS)
	assert_float(_boss().max_health).is_equal(_boss().def.health * 1.5)
	assert_int(_boss().awareness).is_equal(Enemy.Awareness.ALERTED)
	_boss().take_hit(100000.0, Vector3.ZERO)
	await _run(1)
	assert_int(_fight.phase).is_equal(Encounter.Phase.CLEARED)
	assert_array(_world.flags()).is_equal([&"jotun_fallen"])
	assert_int(Levels.data().cap(_world.flags().size())).is_equal(20)


func test_the_sweep_hits_close_and_churns_a_slowing_pool() -> void:
	await _move(Jotun.Move.SWEEP, 4.0)
	var player := _players[0]
	var before := player.health
	var swing := _boss().attack_def()
	await _run(_boss().windup_ticks() + 2)
	assert_float(player.health).is_less(before)
	assert_int(_boss().area_life.count(0)).is_less(_boss().area_life.size())
	player.place(_ground(3.0))
	assert_float(Mire.scale(player, Tuning.data())).is_less_equal(swing.area_slow)


func test_hurled_rocks_come_down_around_the_target() -> void:
	await _move(Jotun.Move.HURL, 22.0)
	var player := _players[0]
	var before := player.health
	var hurl := _boss().shot_def()
	await _run(_boss().windup_ticks() + Combat.ticks(hurl.lob) + 6)
	# The middle rock falls on the player; the others splash beside.
	assert_float(player.health).is_less(before)
	var splashes := 0
	for i in _boss().area_life.size():
		if _boss().area_life[i] > 0:
			splashes += 1
			assert_float(_boss().area_pos[i].distance_to(player.global_position)).is_less(12.0)
	assert_int(splashes).is_greater_equal(1)


func test_phase_two_sends_a_wave_along_the_ground() -> void:
	await _raise()
	var boss := _boss()
	boss.take_hit(boss.max_health * 0.6, Vector3.ZERO)
	assert_bool(boss.phase_2()).is_true()
	# Its third move in phase 2 is the wave.
	boss.combo = 2
	boss.action_time = Combat.ticks(2.0)
	_players[0].place(_ground(9.0))
	Jotun._engage(boss, _players[0], DELTA)
	assert_int(boss.attack).is_equal(Jotun.Move.WAVE)
	var before := _players[0].health
	var wave := boss.attack_def()
	await _run(boss.windup_ticks() + 2)
	assert_float(_players[0].health).is_equal(before)
	await _run(Combat.ticks(9.0 / wave.area_wave) + 4)
	assert_float(_players[0].health).is_less(before)
