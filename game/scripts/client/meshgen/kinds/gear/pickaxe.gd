class_name PickaxeKind
extends RefCounted
## A pickaxe (M58), origin at the grip (a third up the haft), haft along +Y, a long point toward
## +X and a short chisel toward -X, both bent a little down. Params: `haft` (0.8), `head` (0.24,
## how far the point reaches), `role` for the head (iron), `haft_role` (wood), `wear`.

const DEFAULTS := {"haft": 0.8, "head": 0.24}


## How far the head is from the grip (it swings like the axe: AxeKind.total).
static func total(params: Dictionary) -> float:
	var p := _merged(params)
	return float(p["haft"]) * 0.7 + 0.02


static func build(rng: RandomNumberGenerator, palette: Palette, lod: int, params := {}) -> Array:
	var p := _merged(params)
	var shape := PropKit.shape(rng)
	var look := MeshKit.jitter(rng)
	var haft: float = p["haft"]
	var reach: float = p["head"]
	var parts: Array = []
	var top := haft * 0.7
	var path := PackedVector3Array([Vector3(0, -haft * 0.3, 0), Vector3(0, top + 0.03, 0)])
	var sides := PropKit.sides(lod, 6)
	var shaft := MeshKit.tube(path, PackedFloat32Array([0.022, 0.019]), sides, 0.0, rng)
	parts.append(GearKit.paint(shaft, palette, GearKit.role(p, "haft_role", &"wood"), rng, look, p))
	var metal := GearKit.role(p, "role", &"iron")
	# The point: thick at the eye, down to a tip.
	var point := PackedVector2Array(
		[
			Vector2(0.0, -0.035),
			Vector2(reach * 0.55, -0.045),
			Vector2(reach, -0.085),
			Vector2(reach * 0.55, 0.0),
			Vector2(0.0, 0.035),
		]
	)
	# The chisel: shorter, ends in a flat edge.
	var chisel := PackedVector2Array(
		[
			Vector2(0.0, 0.035),
			Vector2(-reach * 0.5, 0.005),
			Vector2(-reach * 0.7, -0.03),
			Vector2(-reach * 0.7, -0.06),
			Vector2(-reach * 0.4, -0.04),
			Vector2(0.0, -0.035),
		]
	)
	var at := Vector3(0, top, 0)
	parts.append(GearKit.prism(palette, rng, look, p, metal, point, 0.035, at, lod))
	parts.append(GearKit.prism(palette, rng, look, p, metal, chisel, 0.035, at, lod))
	var eye := Vector3(0.06, 0.08, 0.055)
	parts.append(GearKit.box(palette, rng, look, p, metal, eye, at, lod))
	return PropKit.shaped(MeshKit.merge(parts), shape)


static func _merged(params: Dictionary) -> Dictionary:
	var p := DEFAULTS.duplicate()
	p.merge(params, true)
	return p
