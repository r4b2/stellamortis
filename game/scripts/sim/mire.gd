class_name Mire
extends RefCounted
## What slows a walker's feet on wet ground (M60): standing water of a realm with a water level
## (wading), scaled by depth. A pure function of the position and the world seed, so it needs no
## rolled back state and every peer and every resimulated tick agrees. Read by Status.walk_scale.

## Realm id -> [world seed, water line]: the line costs a few dozen height samples.
static var _lines := {}


## The walk scale here: 1 on dry ground, down to Tuning.wade_slow at Tuning.wade_depth of water.
static func scale(p: SimPlayer, t: Tuning) -> float:
	return scale_at(wade_depth(p.global_position), t)


## The walk scale in water this deep.
static func scale_at(depth: float, t: Tuning) -> float:
	if depth <= 0.0:
		return 1.0
	return lerpf(1.0, t.wade_slow, minf(1.0, depth / t.wade_depth))


## Meters of water over these feet (0 above the water line or in a dry realm).
static func wade_depth(feet: Vector3) -> float:
	var realm := Layout.realm_at(feet)
	if realm == null or realm.water_level <= -999.0:
		return 0.0
	var seed_now := Layout.current_seed()
	var cached: Array = _lines.get(realm.id, [])
	if cached.is_empty() or cached[0] != seed_now:
		cached = [seed_now, Terrain.water_line(realm, seed_now)]
		_lines[realm.id] = cached
	return maxf(0.0, cached[1] - (feet.distance_to(realm.center) - realm.radius))
