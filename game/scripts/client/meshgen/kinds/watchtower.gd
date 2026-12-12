class_name WatchtowerKind
extends RefCounted
## A ruined watchtower: a tapering stone shaft with a ledge where its floor was, a broken top cut
## aslant and a few blocks fallen at its foot. Origin: ground, center; the kind's `ScatterShape`
## box is NOMINAL.

const NOMINAL := Vector3(3.2, 9.0, 3.2)
const SINK := 0.4
## Radius at the foot and at the top, a fraction of half the box.
const FOOT := 0.78
const TOP := 0.62
const WOBBLE := 0.04
## Height of the ledge ring and its extra radius.
const LEDGE_AT := 0.62
const LEDGE_OUT := 1.1
## Corners, rings and fallen blocks per level (full, half, far).
const SIDES: Array[int] = [8, 6, 6]
const RINGS: Array[int] = [9, 5, 3]
const FALLEN: Array[int] = [4, 2, 0]


static func build(rng: RandomNumberGenerator, palette: Palette, lod: int) -> Array:
	var look := MeshKit.jitter(rng)
	var half := NOMINAL.x * 0.5
	var h := NOMINAL.y * rng.randf_range(0.93, 1.0)
	var phase := rng.randf_range(0.0, TAU)
	var profile := PackedVector2Array()
	for k in RINGS[lod]:
		var f := float(k) / (RINGS[lod] - 1)
		var y := lerpf(-SINK, h, f)
		var r := lerpf(FOOT, TOP, f) * half
		# The worked ledge: one step out at the floor's height.
		if lod != Budgets.FAR and absf(f - LEDGE_AT) < 0.5 / (RINGS[lod] - 1):
			r *= LEDGE_OUT
		profile.append(Vector2(r, y))
	profile.append(Vector2(0.0, h))
	var shaft := MeshKit.lathe(profile, SIDES[lod], WOBBLE, rng, phase)
	# Broken top: one aslant plane cuts it, a second takes a corner of the rim.
	var cut := Vector3(rng.randf_range(-0.35, 0.35), 1.0, rng.randf_range(-0.35, 0.35)).normalized()
	var planes: Array[Plane] = [Plane(cut, cut.y * h * 0.93)]
	shaft = MeshKit.chip(shaft, planes)
	var parts: Array = [MeshKit.paint(shaft, palette.color(&"stone"), rng, Vector3.DOWN, look)]
	if lod == Budgets.FULL:
		# Two beam stumps of the floor stick out of the shaft at the ledge.
		for n in 2:
			var angle := phase + rng.randf_range(0.0, TAU)
			var y := lerpf(-SINK, h, LEDGE_AT) + 0.1
			var reach := half * lerpf(FOOT, TOP, LEDGE_AT) * LEDGE_OUT
			var at := Vector3(cos(angle) * reach, y, sin(angle) * reach)
			var beam := PropKit.box(
				palette, rng, &"wood", Vector3(0.6, 0.18, 0.2), Vector3.ZERO, look, lod, 0.01
			)
			parts.append(PropKit.moved(beam, at, -angle))
	for n in FALLEN[lod]:
		var angle := phase + (n + rng.randf_range(0.0, 0.8)) * TAU / maxi(FALLEN[lod], 1)
		var size := Vector3(rng.randf_range(0.3, 0.5), rng.randf_range(0.25, 0.4), 0.35)
		var out := half * FOOT + 0.1
		var at := Vector3(cos(angle) * out, size.y * 0.5 - 0.05, sin(angle) * out)
		var block := MeshKit.box(size, 0.04 if lod == Budgets.FULL else 0.0)
		block = PropKit.moved(block, at, -angle + rng.randf_range(-0.4, 0.4))
		parts.append(MeshKit.paint(block, palette.color(&"stone"), rng, Vector3.DOWN, look))
	return MeshKit.merge(parts)
