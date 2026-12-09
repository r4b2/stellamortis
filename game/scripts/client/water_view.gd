class_name WaterView
extends RefCounted
## The look of water (M45), client only: per terrain chunk, the shell at radius + the water
## line (Terrain.Field.water_line, a sphere on a round realm, not a plane) over every cell with a
## corner under it. The ground hides the parts of a cell above the shore. Built in TerrainView's
## chunk jobs from the points the ground mesh is made of (worker safe), one MeshInstance3D per
## chunk with water, drawn by water.gdshader.

# shortcut: one material for every realm (the first one's palette), fine while the Barrowlands
# is the only realm with water; key it by realm id when M60 brings Myrkfen.
static var _material: ShaderMaterial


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


## The water material of a realm (colors from its palette). Main thread.
static func material(realm: RealmDef) -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = load("res://shaders/water.gdshader")
		var color := Palette.of(realm.id).color(&"water")
		_material.set_shader_parameter("water_color", color)
		_material.set_shader_parameter("roughness", color.a)
	return _material
