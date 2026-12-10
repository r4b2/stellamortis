class_name ShrineSite
extends RefCounted
## An old shrine on a realm's ground (M52): a place to light, rest at and come back to after
## death. A pure function of (realm, world seed) like BossSite, so every peer and every worker
## thread finds the same ones; Scatter keeps a disc around each clear, Spawner keeps camps away,
## Shrines (net/shrines.gd) holds which are lit and who rested where.
##
## Index 0 stands beside the realm's arrival and counts lit from the start. The others are the
## flattest of CANDIDATES random directions that are dry and off the boss disc, taken flattest
## first while MIN_APART from every one chosen before, up to COUNT. The ground is not reshaped:
## flat spots are picked instead.

## Shrines per realm, the arrival's included.
const COUNT := 8
const CANDIDATES := 96
## Meters along the ground between any two shrines of a realm.
const MIN_APART := 300.0
## Flatness: the heights at the center and PROBES points PROBE_RADIUS around it differ by at most
## MAX_SPREAD meters.
const PROBES := 8
const PROBE_RADIUS := 6.0
const MAX_SPREAD := 1.5
## The lowest probe stands this far above the water line.
const WATER_MARGIN := 1.0
## The arrival's shrine: meters ahead of and to the right of the arrival point (Layout.arrival_spot:
## inside its clearing, outside the stone ring, away from the dummies ahead).
const ARRIVAL_SPOT := Vector2(0.0, 14.0)
## No scatter stands within this (plus its own body) of a shrine.
const CLEAR := 8.0
## No camp or roamer center stands within this (plus Spawner.CAMP_RADIUS) of a shrine.
const CAMP_CLEAR := 60.0
## How close a body must stand to light or rest (meters, feet to the shrine's foot).
const REACH := 3.0

static var _cache := {}
static var _lock := Mutex.new()

var realm: RealmDef
var index := 0
## Unit direction from the realm's center.
var direction := Vector3.UP
## The shrine's foot on the ground, world space.
var position := Vector3.ZERO


## The shrines of a realm under a seed (cached), index 0 first.
static func all(for_realm: RealmDef, world_seed: int) -> Array[ShrineSite]:
	var key := [
		for_realm.id,
		for_realm.center,
		for_realm.radius,
		for_realm.seed_salt,
		for_realm.arrival,
		for_realm.moor_height,
		for_realm.hill_height,
		for_realm.ridge_height,
		for_realm.water_level,
		world_seed
	]
	_lock.lock()
	var found: Array[ShrineSite] = _cache.get(key, [] as Array[ShrineSite])
	_lock.unlock()
	if not found.is_empty():
		return found
	found = _find(for_realm, world_seed)
	_lock.lock()
	_cache[key] = found
	_lock.unlock()
	return found


## The shrine a key names in the current world (Layout.current_seed), null for none.
static func by_key(key: String) -> ShrineSite:
	var parts := key.split(":")
	if parts.size() != 2 or not parts[1].is_valid_int():
		return null
	var realm := Layout.realm_by_id(parts[0])
	if realm == null:
		return null
	var sites := all(realm, Layout.current_seed())
	var i := parts[1].to_int()
	return sites[i] if i >= 0 and i < sites.size() else null


## Whether a direction is within meters (along the ground) of any of the shrines.
static func near_any(sites: Array[ShrineSite], toward: Vector3, meters: float) -> bool:
	for site in sites:
		if site.distance(toward) < meters:
			return true
	return false


## The shrine within meters of a point in the current world (the nearest), null for none.
static func nearest(point: Vector3, meters := REACH) -> ShrineSite:
	var realm := Layout.realm_at(point)
	if realm == null:
		return null
	var best: ShrineSite = null
	var best_distance := meters
	for site in all(realm, Layout.current_seed()):
		var apart := site.position.distance_to(point)
		if apart <= best_distance:
			best = site
			best_distance = apart
	return best


static func _find(for_realm: RealmDef, world_seed: int) -> Array[ShrineSite]:
	var field := Terrain.Field.new(for_realm, world_seed)
	var water := field.water_line()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(world_seed, for_realm.seed_salt)) + 41
	var chosen: Array[Vector3] = [_arrival(for_realm, field)]
	# [spread, draw number, direction]: the draw number breaks ties, so the order is fixed.
	var candidates := []
	for n in CANDIDATES:
		var toward := Spawner._random_direction(rng)
		if field.site.covers(toward, CLEAR):
			continue
		var heights := _probe(for_realm, field, toward)
		if heights.min() < water + WATER_MARGIN:
			continue
		var spread: float = heights.max() - heights.min()
		if spread <= MAX_SPREAD:
			candidates.append([spread, n, toward])
	candidates.sort_custom(
		func(a: Array, b: Array) -> bool: return a[0] < b[0] or (a[0] == b[0] and a[1] < b[1])
	)
	var apart := cos(minf(MIN_APART, 0.25 * TAU * for_realm.radius) / for_realm.radius)
	for candidate: Array in candidates:
		if chosen.size() >= COUNT:
			break
		var toward: Vector3 = candidate[2]
		if chosen.all(func(other: Vector3) -> bool: return toward.dot(other) < apart):
			chosen.append(toward)
	var sites: Array[ShrineSite] = []
	for i in chosen.size():
		var site := ShrineSite.new()
		site.realm = for_realm
		site.index = i
		site.direction = chosen[i]
		site.position = for_realm.center + field.surface(chosen[i])
		sites.append(site)
	return sites


## The arrival shrine's direction: ARRIVAL_SPOT from the arrival point, as Layout.arrival_spot
## finds it (not called here: that reads the world seed Layout was given, this may run on a
## worker before it is).
static func _arrival(for_realm: RealmDef, field: Terrain.Field) -> Vector3:
	var ground := field.surface(for_realm.arrival.normalized())
	var up := ground.normalized()
	var ahead := SimPlayer._tangent(Vector3.BACK, up)
	var right := up.cross(ahead)
	return (ground + ahead * ARRIVAL_SPOT.x + right * ARRIVAL_SPOT.y).normalized()


## Heights at the center and PROBES points PROBE_RADIUS around it.
static func _probe(for_realm: RealmDef, field: Terrain.Field, center: Vector3) -> Array[float]:
	var east := center.cross(Vector3.UP if absf(center.y) < 0.9 else Vector3.RIGHT).normalized()
	var north := center.cross(east)
	var step := PROBE_RADIUS / for_realm.radius
	var found: Array[float] = [field.height(center)]
	for n in PROBES:
		var angle := TAU * n / PROBES
		var spot := center * cos(step) + (east * cos(angle) + north * sin(angle)) * sin(step)
		found.append(field.height(spot.normalized()))
	return found


## "<realm id>:<index>": how saves and RPCs name a shrine.
func key() -> String:
	return "%s:%d" % [realm.id, index]


## Meters along the ground from the shrine to a direction.
func distance(toward: Vector3) -> float:
	return direction.angle_to(toward) * realm.radius


## Where a peer (re)spawns at this shrine: its slot on a ring around it, on the ground.
func spawn_spot(peer_id: int) -> Vector3:
	var spot := Layout.ring_point(position, peer_id, direction)
	var toward := (spot - realm.center).normalized()
	return Terrain.surface(realm, Layout.current_seed(), toward) + toward * Layout.ARRIVAL_LIFT
