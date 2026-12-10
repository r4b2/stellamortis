class_name ShrineKind
extends RefCounted
## An old shrine (M52): a stepped base, a carved stone pillar with a rune band and a stone fire
## bowl on top; `ShrinesView` lights a `torch_flame` in the bowl once the shrine is lit. Fits
## `data/scatter/shrine.tres`. Origin: ground, center.

const NOMINAL := Vector3(1.6, 1.55, 1.6)
## Where the flame's foot sits.
const FLAME_AT := Vector3(0.0, 1.45, 0.0)
const SINK := 0.35


static func build(rng: RandomNumberGenerator, palette: Palette, lod: int) -> Array:
	var look := MeshKit.jitter(rng)
	var shape := PropKit.shape(rng)
	var tilt := rng.randf_range(-0.04, 0.04)
	var parts: Array = [
		PropKit.box(
			palette,
			rng,
			&"stone",
			Vector3(1.6, 0.25 + SINK, 1.6),
			Vector3(0, (0.25 - SINK) / 2.0, 0),
			look,
			lod
		),
		PropKit.box(
			palette, rng, &"stone", Vector3(1.15, 0.2, 1.15), Vector3(0, 0.25, 0), look, lod
		),
	]
	var pillar := PropKit.box(
		palette, rng, &"stone", Vector3(0.62, 0.85, 0.62), Vector3(0, 0.77, 0), look, lod, 0.06
	)
	parts.append(PropKit.moved(pillar, Vector3.ZERO, tilt))
	if lod < Budgets.FAR:
		# The rune band: a thin darker collar round the pillar.
		parts.append(
			PropKit.box(
				palette,
				rng,
				&"stone_dark",
				Vector3(0.68, 0.12, 0.68),
				Vector3(0, 0.95, 0),
				look,
				lod,
				0.0
			)
		)
	var sides := PropKit.sides(lod, 10)
	var bowl := PackedVector2Array(
		[Vector2(0.22, 1.18), Vector2(0.42, 1.26), Vector2(0.52, 1.42), Vector2(0.5, 1.5)]
	)
	parts.append(PropKit.turned(palette, rng, &"stone", bowl, sides, Vector3.ZERO, look))
	if lod < Budgets.FAR:
		var coals := PackedVector2Array([Vector2(0.44, 1.4), Vector2(0.46, 1.44)])
		parts.append(PropKit.turned(palette, rng, &"stone_dark", coals, sides, Vector3.ZERO, look))
	return PropKit.shaped(MeshKit.merge(parts), shape)
