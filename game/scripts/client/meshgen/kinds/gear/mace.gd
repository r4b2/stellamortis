class_name MaceKind
extends RefCounted
## A flanged mace, origin at the grip, haft along +Y. Params: `haft` (0.55, grip to the head's
## middle), `head` (0.075, the head's radius), `flanges` (5), `role` head metal (iron),
## `haft_role` (wood), `wear`.

const DEFAULTS := {"haft": 0.55, "head": 0.095, "flanges": 5}


## How far the head's top is from the grip.
static func total(params: Dictionary) -> float:
	var p := _merged(params)
	return float(p["haft"]) + float(p["head"]) * 0.8


static func build(rng: RandomNumberGenerator, palette: Palette, lod: int, params := {}) -> Array:
	var p := _merged(params)
	var shape := PropKit.shape(rng)
	var look := MeshKit.jitter(rng)
	var haft: float = p["haft"]
	var h: float = p["head"]
	var parts: Array = []
	var path := PackedVector3Array([Vector3(0, -0.14, 0), Vector3(0, haft, 0)])
	var shaft := MeshKit.tube(
		path, PackedFloat32Array([0.024, 0.02]), PropKit.sides(lod, 6), 0.0, rng
	)
	parts.append(GearKit.paint(shaft, palette, GearKit.role(p, "haft_role", &"wood"), rng, look, p))
	var metal := GearKit.role(p, "role", &"iron")
	var ball := PackedVector2Array(
		[
			Vector2(0.0, -h * 0.7),
			Vector2(h * 0.55, -h * 0.55),
			Vector2(h * 0.7, 0.0),
			Vector2(h * 0.55, h * 0.55),
			Vector2(0.0, h * 0.8),
		]
	)
	var sides := PropKit.sides(lod, 6)
	parts.append(GearKit.turned(palette, rng, look, p, metal, ball, sides, Vector3(0, haft, 0)))
	var flange := PackedVector2Array(
		[
			Vector2(h * 0.4, -h * 0.75),
			Vector2(h * 1.1, -h * 0.4),
			Vector2(h * 1.1, h * 0.45),
			Vector2(h * 0.4, h * 0.8)
		]
	)
	# One flange fewer below full detail keeps the half level inside the weapon budget.
	var count: int = p["flanges"] if lod == Budgets.FULL else int(p["flanges"]) - 1
	for i in count:
		var fin := GearKit.prism(palette, rng, look, p, metal, flange, 0.02, Vector3.ZERO, lod)
		parts.append(GearKit.placed(fin, Vector3(0, haft, 0), Basis(Vector3.UP, TAU * i / count)))
	var knob := Vector3(0.04, 0.035, 0.04)
	parts.append(GearKit.box(palette, rng, look, p, metal, knob, Vector3(0, -0.15, 0), lod))
	return PropKit.shaped(MeshKit.merge(parts), shape)


static func _merged(params: Dictionary) -> Dictionary:
	var p := DEFAULTS.duplicate()
	p.merge(params, true)
	return p
