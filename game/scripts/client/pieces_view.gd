class_name PiecesView
extends Node3D
## Draws the built pieces (M67) this client knows (World.building): a mesh from each piece's
## generator in the palette of the realm it stands on, a door's leaf that swings, a torch's flame
## and light, the forge's embers, the chest's lid. A piece placed or taken down near the camera
## knocks (hammer) or cracks (unbuild) with a burst of dust. Decides nothing.

## Seconds a door leaf takes to swing.
const SWING := 0.35
const TORCH_LIGHT := Color(1.0, 0.62, 0.32)
## Pieces farther than this from the camera are not drawn (m).
const DRAW_RANGE := 160.0

var building: Building
## Generator look + "#" + palette id -> ArrayMesh (full level).
var _meshes := {}
## Piece id -> its Node3D.
var _shown := {}
## Piece id -> door leaf Node3D (swings toward its flag).
var _leaves := {}


func _ready() -> void:
	name = "PiecesView"
	building.changed.connect(_on_changed)
	for id: int in building.pieces.entries:
		_on_changed(id, true)


## The full mesh of a generator look in a realm's palette (shared with the build mode's ghost).
func mesh_of(look: String, realm_id: String) -> ArrayMesh:
	var key := "%s#%s" % [look, realm_id]
	if not _meshes.has(key):
		_meshes[key] = Generators.build(look, 1, Palette.of(realm_id))[0]
	return _meshes[key]


## The palette of the realm a point lies on (the start realm's off any).
static func realm_id(at: Vector3) -> String:
	var realm := Layout.realm_at(at)
	return String((realm if realm != null else Layout.start_realm()).id)


## Plays the placing knock and dust (a piece came by hand, not by the join stream).
func placed(id: int) -> void:
	var node: Node3D = _shown.get(id)
	if node != null:
		Sounds.play(node, &"hammer")
		HitEffects.burst(self, node.global_position, node.global_basis.y, HitEffects.Kind.WOOD)


## The crack and dust where a piece was taken down.
func removed_at(at: Vector3, up: Vector3) -> void:
	var spot := Node3D.new()
	add_child(spot)
	spot.global_position = at
	Sounds.play(spot, &"unbuild")
	HitEffects.burst(self, at, up, HitEffects.Kind.STONE)
	get_tree().create_timer(2.0).timeout.connect(spot.queue_free)


func _on_changed(id: int, there: bool) -> void:
	var entry := building.pieces.at(id)
	if not there or entry == null:
		var gone: Node3D = _shown.get(id)
		if gone != null:
			_shown.erase(id)
			_leaves.erase(id)
			removed_at(gone.global_position, gone.global_basis.y)
			gone.queue_free()
		return
	if _shown.has(id):
		return  # a flag changed: the leaf follows in _process
	var def := entry.piece()
	var root := Node3D.new()
	add_child(root)
	root.global_transform = entry.transform
	var realm := realm_id(entry.transform.origin)
	_add_mesh(root, def.look, realm, Transform3D.IDENTITY)
	match def.id:
		&"door_wood":
			var leaf := _add_mesh(
				root,
				"piece_door_leaf",
				realm,
				Transform3D(Basis(), Vector3(-PieceKind.DOOR.x * 0.5, 0, 0))
			)
			_leaves[id] = leaf
		&"torch":
			_add_mesh(root, "torch_flame", realm, Transform3D(Basis(), PieceKind.FLAME_AT))
			_add_light(root, PieceKind.FLAME_AT + Vector3(0, 0.3, 0), 8.0)
		&"forge":
			root.add_child(AmbientEffects.torch_embers(Vector3(0.5, 1.0, 0)))
			_add_light(root, Vector3(0.5, 1.4, 0.4), 7.0)
		&"chest":
			_add_mesh(root, "chest_lid", realm, Transform3D(Basis(), ChestKind.HINGE))
	_shown[id] = root


func _add_mesh(parent: Node3D, look: String, realm: String, at: Transform3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh_of(look, realm)
	node.transform = at
	node.visibility_range_end = DRAW_RANGE
	parent.add_child(node)
	return node


func _add_light(parent: Node3D, at: Vector3, reach: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = TORCH_LIGHT
	light.omni_range = reach
	light.position = at
	light.visibility_range_end = DRAW_RANGE * 0.5
	parent.add_child(light)


func _process(delta: float) -> void:
	for id: int in _leaves:
		var entry := building.pieces.at(id)
		if entry == null:
			continue
		var leaf: Node3D = _leaves[id]
		var goal := -PI * 0.5 if entry.flags.get("open", false) else 0.0
		leaf.rotation.y = move_toward(leaf.rotation.y, goal, PI * 0.5 * delta / SWING)
