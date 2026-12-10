class_name ResinTreeKind
extends RefCounted
## Resin tree (M60): a grown dead tree of Myrkfen with lumps of resin on its lower trunk, where an
## axe finds them. The lumps sit on trunk vertices, so they never float off a leaning trunk.

## Height band (meters) the lumps sit in, their size and count per level (full, half, far).
const BAND := Vector2(0.4, 2.4)
const LUMP := Vector2(0.14, 0.26)
const LUMPS := Vector3i(6, 4, 0)
const DETAIL := Vector3i(1, 0, 0)


static func build(rng: RandomNumberGenerator, palette: Palette, lod: int) -> Array:
	var tree: Array = DeadTreeKind.build(rng, palette, lod, TreeKit.AGES.find("grown"))
	# Every draw comes first, the same for every level (TreeKit's rule).
	var picks: Array = []
	for i in LUMPS.x:
		picks.append([rng.randf(), rng.randf_range(LUMP.x, LUMP.y), rng.randi()])
	var verts: PackedVector3Array = tree[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = tree[Mesh.ARRAY_NORMAL]
	var band: Array[int] = []
	for i in verts.size():
		if verts[i].y > BAND.x and verts[i].y < BAND.y:
			band.append(i)
	var parts: Array = [tree]
	var look := MeshKit.jitter(rng)
	for i in LUMPS[lod]:
		if band.is_empty():
			break
		var at: int = band[int(picks[i][0] * band.size()) % band.size()]
		var size: float = picks[i][1]
		var lump_rng := RandomNumberGenerator.new()
		lump_rng.seed = picks[i][2]
		var middle := verts[at] + normals[at] * size * 0.2
		var lump := RockKind.lump(
			lump_rng, Vector3(size, size * 1.4, size), middle, DETAIL[lod], []
		)
		parts.append(MeshKit.paint(lump, palette.color(&"resin"), lump_rng, Vector3.DOWN, look))
	var built := MeshKit.merge(parts)
	var top := maxf(Generators.bounds(built).end.y, TreeKit.STILL_BELOW + 1.0)
	return MeshKit.sway(built, TreeKit.STILL_BELOW, top)
