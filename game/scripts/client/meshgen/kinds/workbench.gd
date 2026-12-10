class_name WorkbenchKind
extends RefCounted
## A workbench (M58): a heavy plank top on four splayed legs with a stretcher, a vise block at
## one end, a mallet and a few offcuts on top. Long side along X. Origin: ground, center.

const NOMINAL := Vector3(1.9, 0.95, 0.85)


static func build(rng: RandomNumberGenerator, palette: Palette, lod: int) -> Array:
	var look := MeshKit.jitter(rng)
	var shape := PropKit.shape(rng)
	var top := 0.88
	var parts: Array = [
		PropKit.box(palette, rng, &"wood", Vector3(1.85, 0.1, 0.8), Vector3(0, top, 0), look, lod),
		PropKit.box(
			palette, rng, &"wood", Vector3(1.4, 0.08, 0.08), Vector3(0, 0.25, 0), look, lod, 0.01
		),
	]
	for x: float in [-0.78, 0.78]:
		for z: float in [-0.3, 0.3]:
			var leg := MeshKit.box(
				Vector3(0.1, top - 0.05, 0.1), 0.01 if lod == Budgets.FULL else 0.0
			)
			var tilt := Basis(Vector3(z, 0, -x).normalized(), 0.05)
			var turned := GearKit.placed(leg, Vector3(x, (top - 0.05) * 0.5, z), tilt)
			parts.append(MeshKit.paint(turned, palette.color(&"wood"), rng, Vector3.DOWN, look))
	if lod == Budgets.FAR:
		return PropKit.shaped(MeshKit.merge(parts.slice(0, 1) + parts.slice(2)), shape)
	# The vise: a block and its iron screw at the right end.
	parts.append(
		PropKit.box(
			palette,
			rng,
			&"wood",
			Vector3(0.14, 0.22, 0.3),
			Vector3(0.86, top + 0.12, 0.25),
			look,
			lod
		)
	)
	parts.append(
		PropKit.box(
			palette,
			rng,
			&"iron",
			Vector3(0.24, 0.04, 0.04),
			Vector3(0.98, top + 0.12, 0.25),
			look,
			lod,
			0.0
		)
	)
	if lod == Budgets.FULL:
		# A mallet and two offcuts.
		parts.append(
			PropKit.box(
				palette,
				rng,
				&"wood",
				Vector3(0.16, 0.1, 0.1),
				Vector3(-0.4, top + 0.1, -0.15),
				look,
				lod,
				0.01
			)
		)
		parts.append(
			PropKit.box(
				palette,
				rng,
				&"wood",
				Vector3(0.04, 0.03, 0.3),
				Vector3(-0.4, top + 0.07, 0.03),
				look,
				lod,
				0.0
			)
		)
		for i in 2:
			var size := Vector3(rng.randf_range(0.25, 0.45), 0.05, rng.randf_range(0.08, 0.14))
			var at := Vector3(0.1 + 0.25 * i, top + 0.08 + 0.05 * i, -0.1 + 0.15 * i)
			parts.append(PropKit.box(palette, rng, &"wood", size, at, look, lod, 0.01))
	return PropKit.shaped(MeshKit.merge(parts), shape)
