class_name AnimalModel
extends Node3D
## A generated animal (M76, tools/make_animals.py): one skinned body with the clips Idle, Walk,
## Run and Graze, painted at load from the realm's palette. Faces -Z like the character models.
## The vertex colors are role indices (ROLES, the script's order); each kind maps them to
## palette roles in LOOKS. Task 2 (the actor) and task 3 (views) build on this; it holds no
## state of its own.

const PATH := "res://assets/animals/%s.glb"
const ROLES: Array[StringName] = [&"coat", &"belly", &"dark", &"horn", &"eye", &"mark"]
## Clip names, as the importer leaves them (the glb's `_Loop` suffix makes them loop).
const CLIPS: Array[StringName] = [&"Idle", &"Walk", &"Run", &"Graze"]
## Kind -> realm (palette) and the palette role of each body role.
const LOOKS := {
	&"deer":
	{
		"realm": "barrowlands",
		"coat": &"hair_c",
		"belly": &"hair_d",
		"dark": &"cloth_dark",
		"horn": &"bone",
		"eye": &"iron",
		"mark": &"bark_pale",
	},
	&"hare":
	{
		"realm": "barrowlands",
		"coat": &"hair_b",
		"belly": &"bone",
		"dark": &"cloth_dark",
		"horn": &"bone",
		"eye": &"iron",
		"mark": &"bone",
	},
	&"boar":
	{
		"realm": "barrowlands",
		"coat": &"stone_dark",
		"belly": &"earth",
		"dark": &"iron",
		"horn": &"bone",
		"eye": &"iron",
		"mark": &"earth",
	},
	&"elk":
	{
		"realm": "myrkfen",
		"coat": &"bark",
		"belly": &"bark_pale",
		"dark": &"cloth_dark",
		"horn": &"bone",
		"eye": &"iron",
		"mark": &"bark_pale",
	},
	&"ash_goat":
	{
		"realm": "jarnfell",
		"coat": &"bark_pale",
		"belly": &"hair_d",
		"dark": &"stone_dark",
		"horn": &"bone",
		"eye": &"iron",
		"mark": &"hair_d",
	},
}

## Painted meshes by kind and mesh name (the glb's meshes are shared resources).
static var _painted := {}

var kind: StringName
var animation: AnimationPlayer
var _meshes: Array[MeshInstance3D] = []
var _burn: ShaderMaterial


func _init(kind_id: StringName) -> void:
	assert(LOOKS.has(kind_id), "unknown animal " + String(kind_id))
	kind = kind_id
	var model := (load(PATH % kind_id) as PackedScene).instantiate() as Node3D
	model.rotation.y = PI
	add_child(model)
	animation = model.find_children("*", "AnimationPlayer", true, false)[0]
	if DisplayServer.get_name() == "headless":
		return
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var key := "%s|%s" % [kind_id, mesh.name]
		if not _painted.has(key):
			_painted[key] = _resolve(mesh.mesh as ArrayMesh, LOOKS[kind_id])
		mesh.mesh = _painted[key]
		_meshes.append(mesh)


## Plays a clip (CLIPS) with a short blend from the one before.
func play(clip: StringName, blend := 0.25) -> void:
	animation.play(clip, blend)


## Burns the body away, 0 whole to 1 gone (the character models' dissolve); skipped headless.
func dissolve(amount: float) -> void:
	if _meshes.is_empty() or (amount <= 0.0 and _burn == null):
		return
	if _burn == null:
		_burn = MeshKit.burn_material()
		for mesh in _meshes:
			for i in mesh.mesh.get_surface_count():
				mesh.set_surface_override_material(i, _burn)
	_burn.set_shader_parameter("burn_amount", amount)


## A copy of a body mesh with the role indices replaced by palette colors (alpha: roughness).
static func _resolve(source: ArrayMesh, look: Dictionary) -> ArrayMesh:
	var palette := Palette.of(look["realm"])
	var colors: Array[Color] = []
	for role in ROLES:
		colors.append(palette.color(look[String(role)]))
	var painted := ArrayMesh.new()
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var vertex_colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		for i in vertex_colors.size():
			vertex_colors[i] = colors[clampi(
				roundi(vertex_colors[i].r * 255.0), 0, colors.size() - 1
			)]
		arrays[Mesh.ARRAY_COLOR] = vertex_colors
		# UV.x is the flat shader's sway weight (M45): animals never sway.
		arrays[Mesh.ARRAY_TEX_UV] = null
		var flags: int = source.surface_get_format(surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		painted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, flags)
		painted.surface_set_material(surface, MeshKit.material())
	return painted
