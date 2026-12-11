class_name WaterView
extends RefCounted
## The look of water (M45), client only: per terrain chunk, the shell at radius + the water
## line (Terrain.Field.water_line, a sphere on a round realm, not a plane) over every cell with a
## corner under it. The ground hides the parts of a cell above the shore. Built in TerrainView's
## chunk jobs from the points the ground mesh is made of (worker safe), one MeshInstance3D per
## chunk with water, drawn by water.gdshader.

## Slag: how bright its glow is and how slowly it heaves.
const SLAG_GLOW := 2.2
const SLAG_FLOW := 0.2

## Realm id -> its material (M61: each realm's palette, and Jarnfell's slag glows).
static var _materials := {}


## Mesh arrays of the water over a span x span grid of realm-relative surface points that come
## with `margin` rings around them (TerrainView's chunk points have one), or [] when no cell is
## under the line. Same cells and winding as the ground.
static func arrays(
	points: PackedVector3Array, span: int, margin: int, line: float, radius: float
) -> Array:
	var side := span + 1 + 2 * margin
	var level := radius + line
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	for b in span:
		for a in span:
			var c := (b + margin) * side + a + margin
			var corners := [points[c], points[c + 1], points[c + side], points[c + side + 1]]
			var wet := false
			for p: Vector3 in corners:
				wet = wet or p.length() < level
			if not wet:
				continue
			for i: int in [0, 2, 1, 1, 2, 3]:
				var up := (corners[i] as Vector3).normalized()
				vertices.append(up * level)
				normals.append(up)
	if vertices.is_empty():
		return []
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = vertices
	out[Mesh.ARRAY_NORMAL] = normals
	return out


## A node for `arrays` (not empty), placed at the realm's center. Main thread.
static func make(arrays_of: Array, realm: RealmDef) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays_of)
	mesh.surface_set_material(0, material(realm))
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = realm.center
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## The water material of a realm (colors from its palette). Slag (RealmDef.slag, M61) glows in
## the palette's ember, the danger color: in Jarnfell nothing else glows warm but torches.
## Main thread.
static func material(realm: RealmDef) -> ShaderMaterial:
	if not _materials.has(realm.id):
		var made := ShaderMaterial.new()
		made.shader = load("res://shaders/water.gdshader")
		var palette := Palette.of(realm.id)
		made.set_shader_parameter("water_color", palette.color(&"water"))
		made.set_shader_parameter("roughness", palette.color(&"water").a)
		if realm.slag:
			made.set_shader_parameter("glow_color", palette.color(&"ember"))
			made.set_shader_parameter("glow", SLAG_GLOW)
			made.set_shader_parameter("rim_color", palette.color(&"ember"))
			made.set_shader_parameter("wave_speed", SLAG_FLOW)
		_materials[realm.id] = made
	return _materials[realm.id]
