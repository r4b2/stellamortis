class_name WispCoreKind
extends RefCounted
## M60: the wisp's core, a small knot of pale bone-white lumps (its light and motes are the
## view's, FenLooks): a few displaced blobs, no symmetry.

const RADIUS := 0.16
## Lumps and their detail per level (full, half; prop_small draws no far level).
const LUMPS: Array[int] = [3, 2, 1]
const DETAIL: Array[int] = [1, 0, 0]


static func build(rng: RandomNumberGenerator, palette: Palette, lod: int) -> Array:
	var look := MeshKit.jitter(rng)
	var parts: Array = []
	for i in LUMPS[lod]:
		var lump := MeshKit.blob(RADIUS * rng.randf_range(0.6, 1.0), DETAIL[lod], 0.25, 0.85, rng)
		var offset := Vector3(
			rng.randf_range(-1.0, 1.0), rng.randf_range(-0.6, 0.6), rng.randf_range(-1.0, 1.0)
		)
		var verts := (lump[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
		for k in verts.size():
			verts[k] += offset * RADIUS * 0.6 * float(i > 0)
		lump[Mesh.ARRAY_VERTEX] = verts
		parts.append(lump)
	var color := palette.color(&"bone")
	return MeshKit.paint(MeshKit.merge(parts), color, rng, Vector3.DOWN, look)
