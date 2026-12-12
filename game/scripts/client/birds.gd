class_name Birds
extends Node3D
## Birds (M76 task 3): view only, nothing synced. Now and then a flock of one to three sits in a
## tree near the camera (the trees of TerrainView.trees_near, picked by a hash of the tree, so
## the same trees hold birds every visit until they are scared). When the own player comes within
## `LIFT_RADIUS` the flock lifts off, flaps away from the player climbing, and is gone; that tree
## stays empty for `REST` seconds. Models: BirdKind (generator ids bird, bird_up, bird_down).

## Trees this close to the camera may hold a flock.
const RADIUS := 70.0
## A flock sits in about one tree in this many.
const ONE_IN := 14
const MAX_FLOCKS := 8
const LIFT_RADIUS := 14.0
## Seconds a scared tree stays empty.
const REST := 180.0
const FLY_TIME := 6.0
const FLY_SPEED := 7.0
const CLIMB := 5.0
const FLAP_HZ := 9.0
const THINK_EVERY := 1.0
const MESH_IDS: Array[String] = ["bird", "bird_up", "bird_down"]


## One bird: sits, then flies off.
class Bird:
	extends RefCounted
	var node: MeshInstance3D
	var offset := Vector3.ZERO
	var heading := Vector3.FORWARD
	var phase := 0.0
	var age := 0.0


## The birds in one tree.
class Flock:
	extends RefCounted
	var key := 0
	var up := Vector3.UP
	var flying := false
	var birds: Array[Bird] = []


var _meshes := {}
var _flocks := {}
var _rested := {}
var _think := 0.0
var _clock := 0.0


func _init() -> void:
	name = "Birds"


func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	_clock += delta
	var me := _own_player()
	_think -= delta
	if _think <= 0.0:
		_think = THINK_EVERY
		var camera := get_viewport().get_camera_3d()
		if camera != null:
			_refresh(camera.global_position)
	for key: int in _flocks.keys():
		var flock: Flock = _flocks[key]
		if not flock.flying and me != null and _near(flock, me.global_position):
			_lift(flock, me.global_position)
		if flock.flying:
			_fly(flock, delta)
			if flock.birds[0].age > FLY_TIME:
				_free(key)


## Does the flock sit within LIFT_RADIUS of `at`?
func _near(flock: Flock, at: Vector3) -> bool:
	return flock.birds[0].node.global_position.distance_to(at) < LIFT_RADIUS


## Fills the trees near `at` with flocks (new ones only) and drops the far perched ones.
func _refresh(at: Vector3) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for key: int in _flocks.keys():
		var flock: Flock = _flocks[key]
		if not flock.flying and flock.birds[0].node.global_position.distance_to(at) > RADIUS + 20.0:
			_free(key)
	var realm := Layout.realm_at(at)
	if realm == null:
		return
	for view: Node in get_tree().get_nodes_in_group(TerrainView.GROUP):
		if (view as TerrainView).realm != realm:
			continue
		for tree: Array in (view as TerrainView).trees_near(at, RADIUS):
			if _flocks.size() >= MAX_FLOCKS:
				return
			var key: int = tree[2]
			if _flocks.has(key) or now < _rested.get(key, 0.0) or key % ONE_IN != 0:
				continue
			_sit(key, tree[0], tree[1])


func _sit(key: int, at: Vector3, up: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = key
	var flock := Flock.new()
	flock.key = key
	flock.up = up
	for i in rng.randi_range(1, 3):
		var bird := Bird.new()
		bird.node = MeshInstance3D.new()
		bird.node.mesh = _mesh("bird", Layout.realm_at(at))
		add_child(bird.node)
		bird.offset = Vector3(
			rng.randf_range(-0.6, 0.6), rng.randf_range(-0.3, 0.3), rng.randf_range(-0.6, 0.6)
		)
		bird.phase = rng.randf()
		var around := _flat(Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)), up)
		bird.node.global_transform = Transform3D(SimPlayer.frame(up, around), at + bird.offset)
		flock.birds.append(bird)
	_flocks[key] = flock


## The flock leaves, away from `from`, each bird a little off the line.
func _lift(flock: Flock, from: Vector3) -> void:
	flock.flying = true
	for bird in flock.birds:
		var away := bird.node.global_position - from
		var spread := Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.6, 0.6))
		bird.heading = _flat(_flat(away, flock.up) + spread, flock.up)
		bird.age = 0.0
	var first := flock.birds[0].node
	Sounds.play(first, &"cloth", -6.0, 2.2)
	_rested[flock.key] = Time.get_ticks_msec() / 1000.0 + REST


func _fly(flock: Flock, delta: float) -> void:
	var realm := Layout.realm_at(flock.birds[0].node.global_position)
	for bird in flock.birds:
		bird.age += delta
		var climb := CLIMB * minf(1.0, bird.age / 1.5)
		var step := (bird.heading * FLY_SPEED + flock.up * climb) * delta
		bird.node.global_position += step
		bird.node.global_transform = Transform3D(
			SimPlayer.frame(flock.up, bird.heading), bird.node.global_position
		)
		var flap := fmod(_clock * FLAP_HZ + bird.phase, 1.0) < 0.5
		bird.node.mesh = _mesh("bird_up" if flap else "bird_down", realm)
		bird.node.visible = bird.age < FLY_TIME


func _free(key: int) -> void:
	for bird in (_flocks[key] as Flock).birds:
		bird.node.queue_free()
	_flocks.erase(key)


## The mesh of a generator id in a realm's palette, built once.
func _mesh(id: String, realm: RealmDef) -> ArrayMesh:
	var palette_id: String = realm.id if realm != null else Layout.start_realm().id
	var key := "%s:%s" % [palette_id, id]
	if not _meshes.has(key):
		_meshes[key] = Generators.build(id, 1, Palette.of(palette_id))[0]
	return _meshes[key]


func _flat(v: Vector3, up: Vector3) -> Vector3:
	return SimPlayer._tangent(v, up)


func _own_player() -> SimPlayer:
	for node in get_tree().get_nodes_in_group(SimPlayer.GROUP):
		var player := node as SimPlayer
		if player.peer_id == multiplayer.get_unique_id():
			return player
	return null
