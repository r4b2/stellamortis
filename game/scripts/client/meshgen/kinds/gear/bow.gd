class_name BowKind
extends RefCounted
## A braced long bow, origin at the grip, limbs along +Y and -Y; it shoots toward +Z, the limbs
## bend back toward -Z and the string runs behind them. Params: `length` (1.4, tip to tip),
## `bend` (0.08), `role` limbs (wood), `grip_role` (leather), `wear`.

const DEFAULTS := {"length": 1.4, "bend": 0.08}


static func build(rng: RandomNumberGenerator, palette: Palette, lod: int, params := {}) -> Array:
	var p := DEFAULTS.duplicate()
	p.merge(params, true)
	var shape := PropKit.shape(rng)
	var look := MeshKit.jitter(rng)
	var half: float = float(p["length"]) * 0.5
	var bend: float = p["bend"]
	var wood := GearKit.role(p, "role", &"wood")
	var parts: Array = []
	var sides := PropKit.sides(lod, 5)
	for side: float in [-1.0, 1.0]:
		var path := PackedVector3Array(
			[
				Vector3(0, side * 0.06, 0),
				Vector3(0, side * half * 0.55, -bend * 0.5),
				Vector3(0, side * half, -bend * 1.2),
			]
		)
		var limb := MeshKit.tube(path, PackedFloat32Array([0.022, 0.017, 0.01]), sides, 0.0, rng)
		parts.append(GearKit.paint(limb, palette, wood, rng, look, p))
	var wrap := GearKit.role(p, "grip_role", &"leather")
	parts.append(
		GearKit.box(palette, rng, look, p, wrap, Vector3(0.04, 0.14, 0.045), Vector3.ZERO, lod)
	)
	var string := Vector3(0.006, half * 2.0 - 0.02, 0.006)
	parts.append(
		GearKit.box(palette, rng, look, p, &"cloth", string, Vector3(0, 0, -bend * 1.2), lod)
	)
	return PropKit.shaped(MeshKit.merge(parts), shape)
