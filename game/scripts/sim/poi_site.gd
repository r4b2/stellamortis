class_name PoiSite
extends RefCounted
## A place to find on a realm's ground (M75): a ruin, an abandoned camp, a watchtower or a lone
## chest. A pure function of (realm, world seed) like ShrineSite, so every peer and every worker
## thread finds the same ones; Scatter clears each one's footprint and stands its solid parts,
## Spawner drops camps that would stand on one.
##
## Kinds are drawn in IDS order, PoiDef.count of each per realm: random directions, each kept when
## it is clear of the arrival (and so of its gates and stations), the boss disc and the shrines,
## MIN_APART from every place before it, dry and flat over its radius. Every try draws the same
## numbers whatever the outcome, so one kind's luck never moves another kind's places.

## The draw order; also the files in res://data/pois/.
const IDS: Array[StringName] = [&"ruin", &"abandoned_camp", &"watchtower", &"lone_chest"]
## Tries per place wanted before a kind gives up.
const ATTEMPTS := 40
## Meters along the ground between the centers of any two places of a realm.
const MIN_APART := 150.0
## Meters between the arrival and a place's edge: the gates (Layout.GATE_BEHIND) and stations
## (Layout.STATIONS) stand within 11 m of it, the training dummies within 9 m.
const ARRIVAL_CLEAR := 100.0
## Meters between a shrine's cleared disc (ShrineSite.CLEAR) and a place's edge.
const SHRINE_GAP := 30.0
## No camp or roamer center stands within this (plus Spawner.CAMP_RADIUS) of a place's edge.
const CAMP_CLEAR := 30.0
## The lowest probe stands this far above the water (or slag) line.
const WATER_MARGIN := 1.0
const PROBES := 8

static var _cache := {}
static var _lock := Mutex.new()
static var _defs: Array[PoiDef] = []

var realm: RealmDef
var def: PoiDef
## Index in the realm's list (all()), the key's number.
var index := 0
## Unit direction from the realm's center.
var direction := Vector3.UP
## The place's center on the ground, world space.
var position := Vector3.ZERO
## Radians around up, in the frame scatter points turn in (ScatterShape.solids).
var yaw := 0.0


## The place kinds in IDS order (loaded whole, then swapped in: workers call this too).
static func defs() -> Array[PoiDef]:
	if _defs.is_empty():
		var built: Array[PoiDef] = []
		for id in IDS:
			built.append(load("res://data/pois/%s.tres" % id) as PoiDef)
		_defs = built
	return _defs


## The places of a realm under a seed (cached), in draw order.
static func all(for_realm: RealmDef, world_seed: int) -> Array[PoiSite]:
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
	var found: Array[PoiSite] = _cache.get(key, [] as Array[PoiSite])
	var known := _cache.has(key)
	_lock.unlock()
	if known:
		return found
	found = _find(for_realm, world_seed)
	_lock.lock()
	_cache[key] = found
	_lock.unlock()
	return found


## The place a key names in the current world (Layout.current_seed), null for none.
static func by_key(key: String) -> PoiSite:
	var parts := key.split(":")
	if parts.size() != 2 or not parts[1].is_valid_int():
		return null
	var realm := Layout.realm_by_id(parts[0])
	if realm == null:
		return null
	var sites := all(realm, Layout.current_seed())
	var i := parts[1].to_int()
	return sites[i] if i >= 0 and i < sites.size() else null


## Whether a direction is within meters of the edge (PoiDef.radius) of any of the places.
static func near_any(sites: Array[PoiSite], toward: Vector3, meters: float) -> bool:
	for site in sites:
		if site.distance(toward) < site.def.radius + meters:
			return true
	return false


static func _find(for_realm: RealmDef, world_seed: int) -> Array[PoiSite]:
	var field := Terrain.Field.new(for_realm, world_seed)
	var water := field.water_line()
	var shrines := ShrineSite.all(for_realm, world_seed)
	var arrival := for_realm.arrival.normalized()
	var apart := cos(MIN_APART / for_realm.radius)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(world_seed, for_realm.seed_salt)) + 53
	var sites: Array[PoiSite] = []
	for kind in defs():
		var wanted: int = kind.count.get(for_realm.id, 0)
		var made := 0
		var tries := 0
		while made < wanted and tries < wanted * ATTEMPTS:
			tries += 1
			var toward := Spawner._random_direction(rng)
			var turn := rng.randf() * TAU
			if toward.dot(arrival) > cos((ARRIVAL_CLEAR + kind.radius) / for_realm.radius):
				continue
			if field.site.covers(toward, kind.radius):
				continue
			if ShrineSite.near_any(shrines, toward, ShrineSite.CLEAR + SHRINE_GAP + kind.radius):
				continue
			if sites.any(func(other: PoiSite) -> bool: return toward.dot(other.direction) > apart):
				continue
			var heights := _probe(for_realm, field, toward, kind.radius)
			if (
				heights.min() < water + WATER_MARGIN
				or heights.max() - heights.min() > kind.max_spread
			):
				continue
			var site := PoiSite.new()
			site.realm = for_realm
			site.def = kind
			site.index = sites.size()
			site.direction = toward
			site.position = for_realm.center + field.surface(toward)
			site.yaw = turn
			sites.append(site)
			made += 1
	return sites


## Heights at the center and PROBES points `meters` around it.
static func _probe(
	for_realm: RealmDef, field: Terrain.Field, center: Vector3, meters: float
) -> Array[float]:
	var east := center.cross(Vector3.UP if absf(center.y) < 0.9 else Vector3.RIGHT).normalized()
	var north := center.cross(east)
	var step := meters / for_realm.radius
	var found: Array[float] = [field.height(center)]
	for n in PROBES:
		var angle := TAU * n / PROBES
		var spot := center * cos(step) + (east * cos(angle) + north * sin(angle)) * sin(step)
		found.append(field.height(spot.normalized()))
	return found


## "<realm id>:<index>": how saves and RPCs name a place.
func key() -> String:
	return "%s:%d" % [realm.id, index]


## Meters along the ground from the center to a direction.
func distance(toward: Vector3) -> float:
	return direction.angle_to(toward) * realm.radius


## The direction of a spot in the place's frame (meters right, meters ahead of the center, turned
## by yaw like a scatter point).
func spot(at: Vector2) -> Vector3:
	var forward := SimPlayer._tangent(Vector3.FORWARD, direction)
	var basis := SimPlayer.frame(direction, forward).rotated(direction, yaw)
	var offset := basis * Vector3(at.x, 0.0, -at.y)
	return (direction * realm.radius + offset).normalized()


## The direction of the chest this place holds (PoiDef.chest_at), Vector3.ZERO when it holds none.
func chest_direction() -> Vector3:
	return spot(def.chest_at) if def.chest != &"" else Vector3.ZERO
