extends GdUnitTestSuite
## M61 task 4: the forge king, Jarnfell's boss: he waits hidden in the realm's boss slot, rises
## for the ring, sets king_fallen; his moves: a two-blow hammer combo, a slam whose well pulls the
## players in and a burst that throws them back as it ends, and in phase 2 a fan of slag that
## floods the arena around him with burning pools.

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
	_fight = Encounter.of(_world, "jarnfell")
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


## Starts a move at once, the player standing `meters` out in front of him.
func _move(move: King.Move, meters: float) -> void:
	await _raise()
	var boss := _boss()
	_players[0].place(_ground(meters))
	boss._turn_toward(_players[0].global_position, 100.0, 1.0)
	boss._start_attack(move)


func test_the_king_waits_in_his_slot_and_falls_for_the_flag() -> void:
	assert_str(String(Combat.ENEMY_KINDS[_boss().kind])).is_equal("forge_king")
	assert_str(_boss().name).is_equal("Pool2")
	assert_int(_boss().action).is_equal(Enemy.Action.HIDDEN)
	assert_bool(_boss().def.is_boss()).is_true()
	assert_bool(_boss().def.armor < 1.0).is_true()
	# The boss disc stands over the slag.
	var field := Terrain.Field.new(_site.realm, SEED)
	assert_float(field.height(_site.direction)).is_greater(field.water_line())
	await _raise()
	assert_int(_fight.phase).is_equal(Encounter.Phase.BOSS)
	assert_int(_boss().awareness).is_equal(Enemy.Awareness.ALERTED)
	_boss().take_hit(100000.0, Vector3.ZERO, 0.0, 0.0, 0.0, true)
	await _run(1)
	assert_int(_fight.phase).is_equal(Encounter.Phase.CLEARED)
	assert_array(_world.flags()).is_equal([&"king_fallen"])


func test_the_hammer_falls_twice() -> void:
	await _move(King.Move.HAMMER, 3.0)
	var player := _players[0]
	var before := player.health
	var first := _boss().attack_def()
	await _run(_boss().windup_ticks() + Combat.ticks(first.active) + 1)
	assert_int(_boss().attack).is_equal(King.Move.HAMMER_FOLLOW)
	var after_first := player.health
	assert_float(after_first).is_less(before)
	player.invulnerable = 0
	player.place(_ground(3.0))
	await _run(_boss().windup_ticks() + 2)
	assert_float(player.health).is_less(after_first)


func test_the_slam_pulls_in_and_the_burst_throws_back() -> void:
	await _move(King.Move.SLAM, 10.0)
	var boss := _boss()
	var player := _players[0]
	await _run(boss.windup_ticks() + 2)
	assert_int(boss.well_time).is_greater(0)
	var start := player.global_position.distance_to(boss.global_position)
	await _run(Combat.ticks(boss.def.well_time / 2.0))
	var pulled := player.global_position.distance_to(boss.global_position)
	assert_float(pulled).is_less(start - 1.0)
	# The well ends: the burst begins and throws the player out.
	await _run(boss.well_time)
	assert_int(boss.attack).is_equal(King.Move.BURST)
	var before := player.health
	player.invulnerable = 0
	await _run(boss.windup_ticks() + 2)
	assert_float(player.health).is_less(before)
	await _run(10)
	assert_float(player.global_position.distance_to(boss.global_position)).is_greater(pulled)


func test_phase_two_floods_the_arena_with_slag() -> void:
	await _raise()
	var boss := _boss()
	boss.take_hit(boss.max_health * 0.6, Vector3.ZERO, 0.0, 0.0, 0.0, true)
	assert_bool(boss.phase_2()).is_true()
	boss.combo = 2
	boss.action_time = Combat.ticks(2.0)
	_players[0].place(_ground(12.0))
	King._engage(boss, _players[0], DELTA)
	assert_int(boss.attack).is_equal(King.Move.FLOOD)
	var flood := boss.shot_def()
	await _run(boss.windup_ticks() + Combat.ticks(flood.lob) + 8)
	var pools := 0
	for i in boss.area_life.size():
		if boss.area_life[i] > 0:
			pools += 1
	assert_int(pools).is_greater_equal(4)
