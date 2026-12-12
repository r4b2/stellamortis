class_name ColdFireKind
extends RefCounted
## The cold fire of an abandoned camp (M75): a ring of stones around a bed of ash with two
## charred logs. View only, no solid. Origin: ground, center of the ring.

const NOMINAL := Vector3(1.8, 0.2, 1.8)
const RING := 0.62
## Stones in the ring per level (full, half, far).
const STONES: Array[int] = [8, 6, 5]


static func build(rng: RandomNumberGenerator, palette: Palette, lod: int) -> Array:
	var look := MeshKit.jitter(rng)
	var parts: Array = []
	var ash := PackedVector2Array([Vector2(0.55, 0.0), Vector2(0.5, 0.06), Vector2(0.0, 0.07)])
	parts.append(
		PropKit.turned(palette, rng, &"stone_dark", ash, PropKit.sides(lod, 8), Vector3.ZERO, look)
	)
	var phase := rng.randf_range(0.0, TAU)
	for n in STONES[lod]:
		var angle := phase + TAU * n / STONES[lod] + rng.randf_range(-0.12, 0.12)
		var size := Vector3(
			rng.randf_range(0.2, 0.3), rng.randf_range(0.14, 0.22), rng.randf_range(0.18, 0.26)
		)
		var at := Vector3(cos(angle), 0.0, sin(angle)) * RING * rng.randf_range(0.95, 1.1)
		at.y = size.y * 0.5 - 0.03
		var stone := PropKit.moved(MeshKit.box(size, 0.0), at, -angle + rng.randf_range(-0.3, 0.3))
		parts.append(MeshKit.paint(stone, palette.color(&"stone"), rng, Vector3.DOWN, look))
	if lod != Budgets.FAR:
		for n in 2:
			var turn := phase + n * 1.9 + rng.randf_range(-0.2, 0.2)
			var log := PropKit.moved(
				MeshKit.box(Vector3(0.7, 0.08, 0.09), 0.0), Vector3(0, 0.1, 0), turn
			)
			parts.append(MeshKit.paint(log, palette.color(&"stone_dark"), rng, Vector3.DOWN, look))
	return MeshKit.merge(parts)
