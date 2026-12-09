class_name SpearKind
extends RefCounted
## A spear, origin at the grip, shaft along +Y, a leaf blade at the top. Params: `shaft` (2.0,
## the whole shaft), `back` (0.45, shaft behind the grip), `head` (0.3, blade length), `width`
## (0.07), `role` blade metal (steel), `shaft_role` (wood), `wear`.

const DEFAULTS := {"shaft": 2.0, "back": 0.45, "head": 0.3, "width": 0.07}


## How far the blade's point is from the grip.
static func total(params: Dictionary) -> float:
	var p := _merged(params)
	return float(p["shaft"]) - float(p["back"]) + float(p["head"])


static func build(rng: RandomNumberGenerator, palette: Palette, lod: int, params := {}) -> Array:
	var p := _merged(params)
	var shape := PropKit.shape(rng)
	var look := MeshKit.jitter(rng)
	var back: float = p["back"]
	var top: float = float(p["shaft"]) - back
	var head: float = p["head"]
	var width: float = p["width"]
	var parts: Array = []
	var path := PackedVector3Array([Vector3(0, -back, 0), Vector3(0, top, 0)])
	var shaft := MeshKit.tube(
		path, PackedFloat32Array([0.019, 0.016]), PropKit.sides(lod, 6), 0.0, rng
	)
	var wood := GearKit.role(p, "shaft_role", &"wood")
	parts.append(GearKit.paint(shaft, palette, wood, rng, look, p))
	var metal := GearKit.role(p, "role", &"steel")
	var socket := Vector3(0.036, 0.1, 0.036)
	parts.append(GearKit.box(palette, rng, look, p, metal, socket, Vector3(0, top - 0.04, 0), lod))
	var leaf := PackedVector2Array(
		[
			Vector2(0.0, 0.0),
			Vector2(width * 0.5, head * 0.3),
			Vector2(width * 0.35, head * 0.75),
			Vector2(0.0, head),
			Vector2(-width * 0.35, head * 0.75),
			Vector2(-width * 0.5, head * 0.3),
		]
	)
	parts.append(GearKit.prism(palette, rng, look, p, metal, leaf, 0.02, Vector3(0, top, 0), lod))
	var ferrule := Vector3(0.032, 0.06, 0.032)
	parts.append(GearKit.box(palette, rng, look, p, &"iron", ferrule, Vector3(0, -back, 0), lod))
	return PropKit.shaped(MeshKit.merge(parts), shape)


static func _merged(params: Dictionary) -> Dictionary:
	var p := DEFAULTS.duplicate()
	p.merge(params, true)
	return p
