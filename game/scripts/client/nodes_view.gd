class_name NodesView
extends RefCounted
## What gathering looks and sounds like (M58), for TerrainView: chips and a chop or crack where a
## tool struck a node (a clang when it bounced), a felled tree leaning and falling away from the
## own player before it sinks into the ground, a broken rock bursting. Views only: the server has
## decided the hit and the fall already (Gathering).

## Seconds a tree takes to fall, then to sink away.
const FALL_TIME := 1.6
const SINK_TIME := 1.2
## Meters a fallen tree sinks before it is freed.
const SINK := 1.5


## A tool struck a node standing at `at` (world) along `up`.
static func struck(holder: Node3D, point: Scatter.Point, at: Vector3, bounced: bool) -> void:
	var tree := point.kind < Scatter.Kind.ROCK
	var chip := at + point.up * 1.1
	var kind := HitEffects.Kind.WOOD if tree else HitEffects.Kind.STONE
	HitEffects.burst(holder, chip, point.up, HitEffects.Kind.SPARKS if bounced else kind)
	var sound := &"clang" if bounced else (&"chop" if tree else &"crack")
	Sounds.play(_spot(holder, chip), sound, -2.0)


## A node fell: a tree falls (its full model, `mesh`), a rock bursts.
static func fell(
	holder: Node3D, point: Scatter.Point, at: Vector3, mesh: Mesh, away_from: Vector3
) -> void:
	if point.kind >= Scatter.Kind.ROCK or mesh == null:
		for i in 3:
			HitEffects.burst(
				holder, at + point.up * (0.4 + 0.5 * i), point.up, HitEffects.Kind.STONE
			)
		Sounds.play(_spot(holder, at), &"boom", -4.0, 0.8)
		return
	var up := point.up
	var forward := SimPlayer._tangent(Vector3.FORWARD, up)
	var basis := SimPlayer.frame(up, forward).rotated(up, point.yaw)
	basis = basis.scaled_local(Vector3.ONE * ResourceNodes.scale_of(point))
	var away := SimPlayer._tangent(at - away_from, up)
	if away == Vector3.ZERO:
		away = forward
	var axis := up.cross(away).normalized()
	var model := MeshInstance3D.new()
	model.mesh = mesh
	holder.add_child(model)
	model.global_transform = Transform3D(basis, at)
	var tween := model.create_tween()
	tween.tween_method(
		func(t: float) -> void:
			model.global_transform = Transform3D(Basis(axis, t * t * PI * 0.48) * basis, at),
		0.0,
		1.0,
		FALL_TIME
	)
	tween.tween_callback(func() -> void: Sounds.play(model, &"boom", -2.0, 0.7))
	tween.tween_property(model, "global_position", at - up * SINK, SINK_TIME)
	tween.tween_callback(model.queue_free)
	Sounds.play(_spot(holder, at), &"fall", 0.0, 0.8)


## A node at a world point for a one-shot sound, freed after a few seconds.
static func _spot(holder: Node3D, at: Vector3) -> Node3D:
	var spot := Node3D.new()
	holder.add_child(spot)
	spot.global_position = at
	holder.get_tree().create_timer(3.0).timeout.connect(spot.queue_free)
	return spot
