extends GdUnitTestSuite
## M61's enemy kinds: the iron brute's armor that only a parry, a heavy (a critical) or a broken
## stance opens, the forge thrall's slag that leaves a burning area (area_buildup), the ash
## crawlers' packs at one post, and Jarnfell's camps made of its own kinds.

const DELTA := 1.0 / 30.0
const SEED := 1234

var _world: Node3D
var _player: SimPlayer


func before_test() -> void:
	_world = auto_free(Node3D.new()) as Node3D
	add_child(_world)
	FlatGround.add(_world)
	_player = SimPlayer.new()
	_world.add_child(_player)
	_player.place(Vector3(0, 0, 12))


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


func _run(enemy: Enemy, ticks: int) -> void:
	for i in ticks:
		await get_tree().physics_frame
		enemy._rollback_tick(DELTA, 0, true)
		_player.step(Vector2.ZERO, 0.0, 0, DELTA)


func test_the_brute_shrugs_off_light_hits_but_not_heavies_parries_or_a_break() -> void:
	var brute := _make(&"iron_brute")
	var armor := brute.def.armor
	assert_float(armor).is_less(0.5)
	var from := brute.global_position + Vector3(0, 0, 2)
	var light := brute.take_hit(20.0, from, 0.0, 0.0, 20.0)
	assert_float(light).is_equal_approx(20.0 * armor, 0.001)
	assert_int(brute.poise_left).is_equal(brute.def.poise_max - ceili(20.0 * armor))
	var heavy := brute.take_hit(20.0, from, 0.0, 0.0, 20.0, true)
	assert_float(heavy).is_equal_approx(20.0, 0.001)
	brute.parry()
	var riposte := brute.take_hit(20.0, from)
	assert_float(riposte).is_equal_approx(20.0 * brute.def.riposte, 0.001)
	brute._set_action(Enemy.Action.BROKEN)
	assert_float(brute.take_hit(20.0, from)).is_equal_approx(20.0, 0.001)
	# Other kinds wear no armor.
	var crawler := _make(&"ash_crawler")
	assert_float(crawler.take_hit(5.0, from)).is_equal_approx(5.0, 0.001)


func test_the_thralls_slag_leaves_a_burning_area() -> void:
	var thrall := _make(&"forge_thrall")
	_player.place(Vector3(0, 0, 10))
	await _run(thrall, 2)
	thrall.awareness = Enemy.Awareness.ALERTED
	thrall._start_attack(0)
	var slag := thrall.shot_def()
	await _run(thrall, thrall.windup_ticks() + 1)
	_player.place(Vector3(4, 0, 10))
	await _run(thrall, Combat.ticks(slag.lob) + 3)
	assert_int(thrall.area_life[0]).is_greater(0)
	_player.place(thrall.area_pos[0])
	var before := _player.health
	await _run(thrall, 30)
	assert_float(_player.health).is_less(before)
	assert_int(_player.status_meter[Status.Kind.BURN]).is_greater(0)


func test_crawlers_come_in_packs_at_one_post() -> void:
	var jarn := Layout.realm_by_id("jarnfell")
	var crawler := Combat.enemy_kind(&"ash_crawler")
	var camps := {}
	for point in Spawner.points(jarn, SEED):
		if not camps.has(point.camp):
			camps[point.camp] = []
		camps[point.camp].append(point)
	var packs := 0
	var kinds := {}
	for id: int in camps:
		var members: Array = camps[id]
		for point: Spawner.SpawnPoint in members:
			kinds[Combat.ENEMY_KINDS[point.kind]] = true
		var lead: Spawner.SpawnPoint = members[0]
		if (
			members.size() < 2
			or not members.all(func(p: Spawner.SpawnPoint) -> bool: return p.kind == crawler)
		):
			continue
		if lead.position.distance_to(members[1].position) > Spawner.PACK_RING + 0.5:
			continue
		packs += 1
		var size: Array = Spawner.PACKS[&"ash_crawler"]
		assert_int(members.size()).is_between(size[0], size[1])
		for point: Spawner.SpawnPoint in members:
			assert_float(point.position.distance_to(lead.position)).is_less(Spawner.PACK_RING + 0.5)
	assert_int(packs).is_greater(5)
	assert_array(kinds.keys()).contains_exactly_in_any_order(
		[&"iron_brute", &"ash_crawler", &"forge_thrall"]
	)
