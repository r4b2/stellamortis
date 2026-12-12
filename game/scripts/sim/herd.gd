class_name Herd
extends RefCounted
## A herd of wild animals on a realm's ground (M76). A pure function of (realm, world seed) like
## PoiSite, so the draw is the same on every run; only the server uses it (Animals wakes and
## sleeps herds by it, the world file names them by id).
##
## Kinds are drawn in IDS order, AnimalDef.herds of each per realm: random directions, each kept
## when it is clear of the arrival and the boss disc, MIN_APART from every herd before it and on
## ground no deeper than the kind's max_depth (dry in a slag realm). Every try draws the same
## numbers whatever the outcome, so one kind's luck never moves another kind's herds.

## The draw order, the kind byte on the wire and the files in res://data/animals/.
const IDS: Array[StringName] = [&"deer", &"hare", &"boar", &"elk", &"ash_goat"]
## Names the draw in the world file: raise it when a herd's id could name another herd.
const VERSION := 1
## Tries per herd wanted before a kind gives up.
const ATTEMPTS := 20
## Meters along the ground between two herd centers.
const MIN_APART := 60.0
## Meters between the arrival and a herd's center.
const ARRIVAL_CLEAR := 70.0
## Herd ids of one realm: realm index * PER_REALM + index.
const PER_REALM := 1024
## Members per herd at most: an animal's id is herd id * MAX_SIZE + member (u16 on the wire).
const MAX_SIZE := 8

static var _cache := {}
static var _lock := Mutex.new()
static var _defs: Array[AnimalDef] = []

var realm: RealmDef
var def: AnimalDef
## IDS index of the kind.
var kind := 0
## Global: realm index * PER_REALM + index in the realm's list.
var id := 0
## Unit direction from the realm's center.
var direction := Vector3.UP
## The center on the ground, world space.
var position := Vector3.ZERO
## Members when nothing was hunted.
var size := 1


## The kinds in IDS order (loaded whole, then swapped in).
static func defs() -> Array[AnimalDef]:
	if _defs.is_empty():
		var built: Array[AnimalDef] = []
		for kind_id in IDS:
			built.append(load("res://data/animals/%s.tres" % kind_id) as AnimalDef)
		_defs = built
	return _defs


static func def_of(kind_index: int) -> AnimalDef:
	return defs()[kind_index] if kind_index >= 0 and kind_index < IDS.size() else null


## The herds of a realm under a seed (cached), in draw order.
static func all(for_realm: RealmDef, world_seed: int) -> Array[Herd]:
	var key := [for_realm.id, for_realm.center, for_realm.radius, for_realm.seed_salt, world_seed]
	_lock.lock()
	var found: Array[Herd] = _cache.get(key, [] as Array[Herd])
	var known := _cache.has(key)
	_lock.unlock()
	if known:
		return found
	found = _find(for_realm, world_seed)
	_lock.lock()
	_cache[key] = found
	_lock.unlock()
	return found


static func _find(for_realm: RealmDef, world_seed: int) -> Array[Herd]:
	var field := Terrain.Field.new(for_realm, world_seed)
	var arrival := for_realm.arrival.normalized()
	var apart := cos(MIN_APART / for_realm.radius)
	var clear := cos(ARRIVAL_CLEAR / for_realm.radius)
	var realm_index := Layout.realms().find(for_realm)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(world_seed, for_realm.seed_salt)) + 76
	var herds: Array[Herd] = []
	for kind_index in IDS.size():
		var kind_def := defs()[kind_index]
		var wanted: int = kind_def.herds.get(for_realm.id, 0)
		var depth := 0.0 if for_realm.slag else kind_def.max_depth
		var made := 0
		var tries := 0
		while made < wanted and tries < wanted * ATTEMPTS:
			tries += 1
			var toward := Spawner._random_direction(rng)
			var members := rng.randi_range(kind_def.herd_min, kind_def.herd_max)
			if toward.dot(arrival) > clear or field.site.covers(toward):
				continue
			if herds.any(func(other: Herd) -> bool: return toward.dot(other.direction) > apart):
				continue
			if field.water_depth(toward) > depth:
				continue
			var herd := Herd.new()
			herd.realm = for_realm
			herd.def = kind_def
			herd.kind = kind_index
			herd.id = maxi(realm_index, 0) * PER_REALM + herds.size()
			herd.direction = toward
			herd.position = for_realm.center + field.surface(toward)
			herd.size = clampi(members, 1, MAX_SIZE)
			herds.append(herd)
			made += 1
	assert(herds.size() <= PER_REALM, "too many herds in a realm")
	return herds


## Meters along the ground from the center to a direction.
func distance(toward: Vector3) -> float:
	return direction.angle_to(toward) * realm.radius
