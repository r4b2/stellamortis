extends GdUnitTestSuite
## Resource nodes (M58 task 1): the seed gives every peer the same nodes; a tool swing fells a
## tree once per swing however often rollback replays it; a felled tree's shape is off, it stays
## felled through a world file and for a late joiner, and stands again (shape back) when its time
## has come and nobody stands on it.

const SEED := 1234
const PEER := 5
## The points of one chunk by the arrival under SEED (test_same_seed_same_nodes).
const EXPECTED_HASH := "729f59ef17f1da97a2fc50460980af74"

var _world: World
var _realm: RealmDef
var _player: SimPlayer
var _sent: Array = []


func before_test() -> void:
	_realm = Layout.realms()[0]
	_world = auto_free(World.new(false)) as World
	add_child(_world)
	_world.build(SEED, "t")
	_player = SimPlayer.new()
	_player.name = "Player%d" % PEER
	_player.peer_id = PEER
	_world.players.add_child(_player)
	_world.gathering.server = true
	_sent.clear()
	_world.gathering.relayed.connect(
		func(id: int, method: StringName, args: Array) -> void: _sent.append([id, method, args])
	)
	_world.gathering.join(PEER)


func after_test() -> void:
	Layout.set_world_seed(0)


func _calls(method: StringName) -> Array:
	return _sent.filter(func(entry: Array) -> bool: return entry[1] == method)


## A grown tree in a loaded chunk near the arrival: [key, index, point].
func _tree() -> Array:
	var arrival := Terrain.surface(_realm, SEED, _realm.arrival)
	_world.chunks.ensure_around(arrival, 80.0)
	var best := []
	var best_distance := INF
	for key: Vector4i in _world.chunks.points:
		var list: Array = _world.chunks.points[key]
		for index in list.size():
			var point: Scatter.Point = list[index]
			if ResourceNodes.def_of(point.kind) != ResourceNodes.def_of(Scatter.Kind.PINE_GROWN):
				continue
			var distance := (point.position + _realm.center).distance_to(arrival)
			if distance < best_distance:
				best = [key, index, point]
				best_distance = distance
	return best


## Stands the player 1.2 m from the point's trunk, facing it, in the first active tick of an
## axe swing with the bronze axe.
func _swing_at(point: Scatter.Point) -> AttackDef:
	var trunk := point.position + _realm.center
	var away := SimPlayer._tangent(Vector3.FORWARD, point.up)
	_player.place(trunk - away * (point.body + 1.0), away)
	_player.main_hand = Items.index(&"axe_bronze")
	_player.weapon = SimPlayer.Weapon.SWORD
	_player.health = _player.max_health()
	_player.attack = Combat.player_attack_index(&"axe_1")
	var def := Combat.player_attack(_player.attack)
	_player.action = SimPlayer.Action.ATTACK
	_player.action_time = def.windup_ticks() + 1
	return def


## The collision part of a node in its chunk body.
func _part(key: Vector4i, index: int) -> CollisionShape3D:
	var body := _world.chunks.bodies[key] as StaticBody3D
	for child in body.get_children():
		if child.has_meta(&"node") and int(child.get_meta(&"node")) == index:
			return child as CollisionShape3D
	return null


func test_same_seed_same_nodes() -> void:
	var at := Terrain.chunk_at(_realm, _realm.arrival)
	var chunk := Vector3i(at.x, at.y + 1, at.z)
	var a := Scatter.points(_realm, SEED, chunk)
	var b := Scatter.points(_realm, SEED, chunk)
	assert_int(a.size()).is_greater(10)
	var text := ""
	for i in a.size():
		assert_int(b[i].kind).is_equal(a[i].kind)
		assert_vector(b[i].position).is_equal(a[i].position)
		text += "%d:%v;" % [a[i].kind, a[i].position.snapped(Vector3.ONE * 0.01)]
	# Saved worlds name nodes by their index: a change here must raise Scatter.VERSION.
	assert_int(Scatter.VERSION).is_equal(1)
	(
		assert_str(text.md5_text())
		. override_failure_message(
			(
				"Scatter.points changed: raise Scatter.VERSION and update this hash (%s)"
				% text.md5_text()
			)
		)
		. is_equal(EXPECTED_HASH)
	)


func test_a_tool_fells_a_tree_once_per_swing() -> void:
	var tree := _tree()
	assert_int(tree.size()).is_equal(3)
	var key: Vector4i = tree[0]
	var index: int = tree[1]
	var point: Scatter.Point = tree[2]
	var def := _swing_at(point)
	# Replays of the same swing, and a resimulation that moved its start a tick, count once.
	_world.gathering.after_tick(100)
	_world.gathering.after_tick(100)
	_world.gathering.after_tick(101)
	assert_int(_calls(&"node_hit").size()).is_equal(1)
	assert_array(_calls(&"node_hit")[0][2]).is_equal([key, index, false])
	# Later swings count until it falls.
	var hits := ceili(ResourceNodes.health_of(point) / Items.by_id(&"axe_bronze").damage)
	var tick := 100
	for i in hits - 1:
		tick += def.active_end_ticks() + 10
		_world.gathering.after_tick(tick)
	assert_int(_calls(&"node_hit").size()).is_equal(hits)
	assert_int(_calls(&"node_felled").size()).is_equal(1)
	assert_bool((_world.gathering.felled[key] as Dictionary).has(index)).is_true()
	assert_bool(_part(key, index).disabled).is_true()
	# A felled tree is struck no more.
	tick += def.active_end_ticks() + 10
	_world.gathering.after_tick(tick)
	assert_int(_calls(&"node_felled").size()).is_equal(1)


func test_a_weak_or_wrong_tool_bounces() -> void:
	var tree := _tree()
	var point: Scatter.Point = tree[2]
	_swing_at(point)
	_player.main_hand = Items.index(&"sword")
	_world.gathering.after_tick(100)
	assert_int(_calls(&"node_hit").size()).is_equal(0)
	var old := Scatter.Point.new()
	old.kind = Scatter.Kind.PINE_OLD
	old.size = 0.5
	assert_float(ResourceNodes.hit_of(old, Items.by_id(&"axe_bronze"), 1.0)).is_equal(0.0)
	assert_float(ResourceNodes.hit_of(point, Items.by_id(&"axe_bronze"), 1.5)).is_greater(1.7)
	var rock := Scatter.Point.new()
	rock.kind = Scatter.Kind.ROCK
	assert_float(ResourceNodes.hit_of(rock, Items.by_id(&"axe_bronze"), 1.0)).is_equal(0.0)
	assert_object(ResourceNodes.def_of(Scatter.Kind.STANDING_STONE)).is_null()
	assert_object(ResourceNodes.def_of(Scatter.Kind.SHRINE)).is_null()


func test_felled_survives_the_world_file_and_a_late_joiner() -> void:
	var tree := _tree()
	var key: Vector4i = tree[0]
	var index: int = tree[1]
	_world.gathering.fell(key, index, PEER)
	_world.add_spawner()
	var data := WorldSave.capture(_world, WorldObjects.new(), 10.0, [], [], _world.gathering.felled)
	var read: Dictionary = JSON.parse_string(JSON.stringify(data))
	var other := auto_free(Gathering.new()) as Gathering
	WorldSave.restore_nodes(read, other)
	assert_bool((other.felled.get(key, {}) as Dictionary).has(index)).is_true()
	# Another scatter version forgets them.
	read["nodes"]["scatter"] = Scatter.VERSION + 1
	var fresh := auto_free(Gathering.new()) as Gathering
	WorldSave.restore_nodes(read, fresh)
	assert_bool(fresh.felled.is_empty()).is_true()
	# A late joiner gets the diff in its snapshot.
	_sent.clear()
	_world.gathering.join(PEER + 1)
	var snapshot: Array = _calls(&"nodes")[0][2][0]
	var client := auto_free(Gathering.new()) as Gathering
	client.restore(JSON.parse_string(JSON.stringify(snapshot)))
	assert_bool((client.felled.get(key, {}) as Dictionary).has(index)).is_true()


func test_a_felled_tree_stands_again_but_not_on_a_player() -> void:
	var tree := _tree()
	var key: Vector4i = tree[0]
	var index: int = tree[1]
	var point: Scatter.Point = tree[2]
	_world.gathering.fell(key, index, PEER)
	assert_bool(_part(key, index).disabled).is_true()
	# Long ago, but the player stands on its spot.
	_world.gathering.felled[key][index] = -1.0e6
	_player.place(point.position + _realm.center)
	_world.gathering.regrow()
	assert_bool(_part(key, index).disabled).is_true()
	_player.place(
		point.position + _realm.center + point.up.cross(Vector3.RIGHT).normalized() * 10.0
	)
	_world.gathering.regrow()
	assert_bool(_world.gathering.felled.has(key)).is_false()
	assert_bool(_part(key, index).disabled).is_false()
	assert_int(_calls(&"node_regrown").size()).is_equal(1)
	# A rebuilt chunk keeps a felled node's shape off.
	_world.gathering.fell(key, index, PEER)
	var job := _world.chunks._job(key)
	job.run()
	(_world.chunks.bodies[key] as StaticBody3D).free()
	_world.chunks.bodies.erase(key)
	_world.chunks._add_body(key, job)
	assert_bool(_part(key, index).disabled).is_true()
