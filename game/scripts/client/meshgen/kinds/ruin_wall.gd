class_name RuinWallKind
extends RefCounted
## A ruin's wall: a run of laid stone courses with a broken top and a few blocks fallen beside
## it. Origin: ground, center of the run; the kind's `ScatterShape` box is NOMINAL.

const NOMINAL := Vector3(4.0, 2.5, 0.8)
const SINK := 0.2
## Columns of the run and courses of the tallest column, per level (full, half, far).
const COLUMNS: Array[int] = [5, 4, 3]
const COURSES: Array[int] = [5, 1, 1]
## Fallen blocks per level.
const FALLEN: Array[int] = [3, 2, 0]


static func build(rng: RandomNumberGenerator, palette: Palette, lod: int) -> Array:
	var look := MeshKit.jitter(rng)
	var cols := COLUMNS[lod]
	var wide := NOMINAL.x / cols
	var parts: Array = []
	for c in cols:
		# The broken top: heights fall off toward the ends, one column keeps the full height.
		var share := 1.0 if c == cols / 2 else rng.randf_range(0.35, 0.9)
		var h := NOMINAL.y * share * rng.randf_range(0.94, 1.0)
		var depth := NOMINAL.z * rng.randf_range(0.85, 1.0)
		var x := (c + 0.5) * wide - NOMINAL.x * 0.5
		var courses := maxi(1, roundi(COURSES[lod] * share))
		var low := -SINK
		for k in courses:
			var top := lerpf(-SINK, h, float(k + 1) / courses)
			var size := Vector3(wide * rng.randf_range(0.94, 1.0), top - low, depth)
			var shift := Vector3(rng.randf_range(-0.04, 0.04), 0.0, rng.randf_range(-0.05, 0.05))
			var at := Vector3(x, (low + top) * 0.5, 0.0) + shift
			parts.append(PropKit.box(palette, rng, &"stone", size, at, look, lod, 0.04))
			low = top
	for n in FALLEN[lod]:
		var side := -1.0 if n % 2 == 0 else 1.0
		var size := Vector3(rng.randf_range(0.4, 0.7), rng.randf_range(0.25, 0.4), 0.4)
		var at := Vector3(
			rng.randf_range(0.1, 0.45) * NOMINAL.x * side, size.y * 0.5 - 0.05, 0.0
		)
		at.z = rng.randf_range(0.15, 0.2) * side
		var part := MeshKit.box(size, 0.04 if lod == Budgets.FULL else 0.0)
		part = PropKit.moved(part, at, rng.randf_range(0.0, PI))
		parts.append(MeshKit.paint(part, palette.color(&"stone"), rng, Vector3.DOWN, look))
	return MeshKit.merge(parts)
