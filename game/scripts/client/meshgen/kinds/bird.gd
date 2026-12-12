class_name BirdKind
extends RefCounted
## A small bird (M76): a plump body, a head, a beak, a tail and two wings, wings folded (perched)
## or raised or lowered (the two flap poses Birds swaps between). Faces -Z, feet at y 0, about
## 0.28 m long. View only, never solid.

const LENGTH := 0.28
const WING := 0.2
## Generator id -> wing pose: 0 folded, 1 wings up, -1 wings down (Birds swaps the two to flap).
const POSES := {"bird": 0, "bird_up": 1, "bird_down": -1}


## `pose` 0 folded, 1 wings up, -1 wings down.
static func build(rng: RandomNumberGenerator, palette: Palette, lod: int, pose: int) -> Array:
	var look := MeshKit.jitter(rng)
	var detail := 1 if lod == Budgets.FULL else 0
	var body := MeshKit.blob(0.08, detail, 0.05, 1.0, rng)
	body = _put(body, Vector3(0.75, 0.75, 1.1), Vector3(0, 0.1, 0), Basis(Vector3.RIGHT, 0.2))
	var head := _put(MeshKit.blob(0.045, 0, 0.0, 1.0, rng), Vector3.ONE, Vector3(0, 0.17, -0.09))
	var beak := _put(
		MeshKit.box(Vector3(0.02, 0.018, 0.045), 0.0), Vector3.ONE, Vector3(0, 0.165, -0.15)
	)
	var tail := _put(
		MeshKit.box(Vector3(0.05, 0.012, 0.1), 0.0),
		Vector3.ONE,
		Vector3(0, 0.08, 0.15),
		Basis(Vector3.RIGHT, -0.25)
	)
	var parts: Array = [
		MeshKit.paint(body, palette.color(&"hair_c"), rng, Vector3.DOWN, look),
		MeshKit.paint(head, palette.color(&"cloth_dark"), rng, Vector3.DOWN, look),
		MeshKit.paint(beak, palette.color(&"bone"), rng, Vector3.DOWN, look),
		MeshKit.paint(tail, palette.color(&"cloth_dark"), rng, Vector3.DOWN, look),
	]
	for side in [-1.0, 1.0]:
		var shoulder := Vector3(side * 0.055, 0.125, 0.0)
		var wing: Array
		if pose == 0:
			# Folded: a long narrow blade along the flank, the tip trailing over the tail.
			wing = MeshKit.box(Vector3(0.05, 0.012, 0.17), 0.0)
			wing = _put(
				wing,
				Vector3.ONE,
				shoulder + Vector3(side * 0.02, -0.02, 0.07),
				Basis(Vector3.RIGHT, -0.15)
			)
		else:
			# Spread: out to the side, swung up (pose 1) or down (-1) about the shoulder.
			var swing := Basis(Vector3.BACK, side * 0.8 * pose)
			wing = MeshKit.box(Vector3(WING, 0.012, 0.11), 0.0)
			wing = _put(
				wing, Vector3.ONE, shoulder + swing * Vector3(side * WING * 0.5, 0, 0), swing
			)
		parts.append(MeshKit.paint(wing, palette.color(&"stone_dark"), rng, Vector3.DOWN, look))
	return MeshKit.merge(parts)


## `arrays` scaled, turned and moved (flat normals recomputed per face).
static func _put(arrays: Array, scale: Vector3, offset: Vector3, turn := Basis.IDENTITY) -> Array:
	var v: PackedVector3Array = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
	var n: PackedVector3Array = (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate()
	for i in v.size():
		v[i] = turn * (v[i] * scale) + offset
		n[i] = (turn * n[i]).normalized()
	var out := arrays.duplicate()
	out[Mesh.ARRAY_VERTEX] = v
	out[Mesh.ARRAY_NORMAL] = n
	return out
