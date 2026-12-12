class_name Spawner
extends Node
## Who lives on the generated realms (M21): `points` lays out camps and lone roamers from the
## world seed (pure, same on every run), the Spawner node wakes the ones near a player into free
## pool slots and frees them again when everyone is far away. Server only: it decides after the
## tick's rollback step (NetworkRollback.after_process_tick, before netfox records the state), so
## a woken slot is state like any other change and clients only ever see slot state. What it
## remembers (which slot serves which camp member, who is dead, how long a camp stays cleared)
## lives on the server alone; a rollback that replays a tick decides again from the same state.
## Loot (M23) is rolled here, the first time a member is seen down: `_looted` remembers it, so a
## replayed tick finds the kill paid already.

## A kill's (or the Warden's) pile: where it fell, the up there, the stacks rolled and the seed
## the roll came from (Looting scatters them with it). Server only.
signal dropped(position: Vector3, up: Vector3, stacks: Array, loot_seed: int)
## An enemy fell, once (with its loot; M57 pays XP from it). `boss`: a realm's Warden.
signal killed(enemy: Enemy, boss: bool)

## Camps of CAMP_MIN to CAMP_MAX around a center, one per CAMP_AREA m2 of ground; lone roamers
## one per ROAMER_AREA. A player walking 6 m/s sweeps about 180 m of wake range, so one camp
## per 60000 m2 (about 245 m apart) was something to meet every minute or two; the play-test of
## 2026-12-11 found that empty, so M75 halved it (the load test against the pool decides).
const CAMP_AREA := 30000.0
const ROAMER_AREA := CAMP_AREA * 2.5
const CAMP_MIN := 3
const CAMP_MAX := 6
## Members stand within this many meters of the camp's center, at least MEMBER_GAP apart.
const CAMP_RADIUS := 7.0
const MEMBER_GAP := 2.5
const MEMBER_TRIES := 8
## Centers of camps and roamers keep this far apart.
const UNIT_GAP := 80.0
## Nothing lives this close to a realm's arrival: farther than WAKE, so arriving is calm.
const ARRIVAL_CLEAR := 120.0
## M75: lone roamers may come closer: one wakes as a player arrives, the camps still do not.
const ROAMER_ARRIVAL_CLEAR := 60.0
## M75: a place's camp has the id PLACE_CAMP + the place's index (a drawn camp's id is its count,
## far below), so the drawn camps keep theirs; PLACE_CAMP_MAX is its largest size.
const PLACE_CAMP := 100000
const PLACE_CAMP_MAX := 5
## Where a place's camp is tried, as (meters right, meters ahead) of the place's center: first
## walkable and clear spot is the camp's center.
const PLACE_CAMP_SPOTS := [
	Vector2(0.0, 0.0), Vector2(3.0, 0.0), Vector2(-3.0, 0.0), Vector2(0.0, 3.0), Vector2(0.0, -3.0)
]
## Ground steeper than this (cosine of the slope) is no place to stand a camp.
const WALKABLE := 0.85
## Kinds of a camp by recipe, member 0 (the center) first, cut to the camp's size; a camp picks
## one by weight (the plain dead are the old mix of swordsmen and archers). A recipe camp faces
## one way and the kinds go front to back along it, so archers stand behind the bearers.
const RECIPES := [
	{"weight": 40, "kinds": []},
	{
		"weight": 25,
		"kinds": [&"shield_bearer", &"shield_bearer", &"archer", &"archer", &"swordsman", &"archer"]
	},
	{
		"weight": 20,
		"kinds": [&"berserker", &"berserker", &"swordsman", &"swordsman", &"archer", &"swordsman"]
	},
	{
		"weight": 15,
		"kinds":
		[&"shield_bearer", &"barrow_elite", &"shield_bearer", &"swordsman", &"archer", &"archer"]
	},
]
## Lone roamers: kind by weight.
const ROAMERS := {&"swordsman": 55, &"archer": 20, &"berserker": 25}
## M60: camps and roamers per realm id (RECIPES and ROAMERS are the Barrowlands'). Myrkfen mixes
## the drowned, the bog wights and the wisps; every recipe names its kinds.
const FEN_RECIPES := [
	{
		"weight": 35,
		"kinds": [&"drowned", &"drowned", &"bog_wight", &"drowned", &"wisp", &"bog_wight"]
	},
	{"weight": 30, "kinds": [&"drowned", &"bog_wight", &"bog_wight", &"wisp", &"drowned", &"wisp"]},
	{"weight": 20, "kinds": [&"wisp", &"wisp", &"drowned", &"wisp", &"bog_wight", &"wisp"]},
	{
		"weight": 15,
		"kinds": [&"drowned", &"drowned", &"drowned", &"drowned", &"bog_wight", &"wisp"]
	},
]
const FEN_ROAMERS := {&"drowned": 45, &"wisp": 35, &"bog_wight": 20}
## M61: Jarnfell's iron brutes in front, forge thralls behind them, ash crawlers between.
const JARN_RECIPES := [
	{
		"weight": 35,
		"kinds":
		[
			&"iron_brute",
			&"forge_thrall",
			&"ash_crawler",
			&"ash_crawler",
			&"forge_thrall",
			&"ash_crawler"
		]
	},
	{
		"weight": 30,
		"kinds":
		[
			&"iron_brute",
			&"iron_brute",
			&"forge_thrall",
			&"forge_thrall",
			&"ash_crawler",
			&"forge_thrall"
		]
	},
	{
		"weight": 20,
		"kinds":
		[
			&"forge_thrall",
			&"ash_crawler",
			&"ash_crawler",
			&"forge_thrall",
			&"ash_crawler",
			&"iron_brute"
		]
	},
	{
		"weight": 15,
		"kinds":
		[
			&"iron_brute",
			&"forge_thrall",
			&"iron_brute",
			&"forge_thrall",
			&"forge_thrall",
			&"iron_brute"
		]
	},
]
const JARN_ROAMERS := {&"ash_crawler": 55, &"iron_brute": 25, &"forge_thrall": 20}
const CAMPS := {
	"barrowlands": [RECIPES, ROAMERS],
	"myrkfen": [FEN_RECIPES, FEN_ROAMERS],
	"jarnfell": [JARN_RECIPES, JARN_ROAMERS],
}
## M61: a lone roamer of one of these kinds is a pack (the ash crawlers): kind -> [least, most]
## members, all at the roamer's post, the others on a ring PACK_RING m around it.
const PACKS := {&"ash_crawler": [4, 6]}
const PACK_RING := 1.6
## The old plain mix.
const ARCHER_SHARE := 0.25
## Candidates tried per camp or roamer wanted before giving up.
const ATTEMPTS := 8
## Feet this far above the ground (the body settles).
const LIFT := 0.1
## Pool slots from here on are the spawner's; the first ones are the realms' bosses (World.
## _add_pool, one per realm: raise this with the realm count).
const FIRST_SLOT := 3
## A camp wakes when a player is this close (m), and sleeps when all are farther than SLEEP.
const WAKE := 90.0
const SLEEP := 140.0
## M75: camps wake while the awake slots stay at or below this (of the 19 spawner slots; the
## bosses' are not counted). The load test of PLAN §8 held 29 tps up to about 15 to 18 awake, and
## M75's denser camps filled the pool wherever six bots spread: 14 leaves headroom, above any one
## camp (6 at most) so every camp can still wake.
const MAX_AWAKE := 14
## The decision runs every this many ticks.
const PERIOD := 6
## Seconds a fallen enemy lies there before its slot is free again.
const CORPSE_TIME := 20.0
## Seconds without damage before an enemy counts as out of a fight.
const FIGHT_QUIET := 6.0
## Minutes a camp whose enemies all died stays empty.
const RESPAWN_MINUTES := 10.0
## Chunks are made right under a camp before it wakes (a no-op when they stand).
const GROUND_RADIUS := 12.0
## The elite's chest stands this far (m) behind the center of its camp, along its facing.
const CHEST_BEHIND := 5.0
## Where the chest is tried, as (meters behind the center, meters to the side), first walkable
## and clear spot wins.
const CHEST_SPOTS := [
	Vector2(5.0, 0.0), Vector2(5.0, 2.5), Vector2(5.0, -2.5), Vector2(7.0, 0.0), Vector2(4.0, 3.0)
]
## A member keeps this far (m) from the skin of a scatter solid (its body is about 0.5).
const SOLID_GAP := 0.7
## `Solids.blocked` also reads the chunks this far (m) to each side: an outcrop reaches 8 m.
const LOOK := 10.0


class SpawnPoint:
	extends RefCounted
	var realm: RealmDef
	## Index into Combat.ENEMY_KINDS.
	var kind := 0
	## World position, a little above the ground, and the direction from the realm's center.
	var position := Vector3.ZERO
	var up := Vector3.UP
	## Which way it faces, radians around up.
	var yaw := 0.0
	## A camp's id within its realm; a roamer is a camp of one.
	var camp := 0

	## Where an enemy stands, as a slot's `home`.
	func post() -> Transform3D:
		var facing := SimPlayer._tangent(Vector3.FORWARD, up).rotated(up, yaw)
		return Transform3D(SimPlayer.frame(up, facing), position)


## Where an elite camp's chest stands: behind the camp, on walkable ground. `unit` is set by
## the Spawner that guards it (-1 until then).
class ChestSpot:
	extends RefCounted
	var realm: RealmDef
	var camp := 0
	var position := Vector3.ZERO
	var up := Vector3.UP
	## The camp's facing, radians around up.
	var yaw := 0.0
	var unit := -1

	## "realm:camp", how a saved chest is told from the spots.
	func key() -> String:
		return "%s:%d" % [realm.id, camp]


## Where scatter solids stand, by chunk, for the posts `points` picks (M35: nobody wakes inside
## a trunk). Pure: the scatter is a function of the seed.
class Solids:
	extends RefCounted
	var realm: RealmDef
	var world_seed: int
	## M75: the places' parts count (and their cleared ground is clear). `points` draws without
	## them, so the stream and every camp id stay what they were before places.
	var with_places := true
	var _field: Terrain.Field
	var _by_chunk := {}

	func _init(for_realm: RealmDef, for_seed: int, places := true) -> void:
		realm = for_realm
		world_seed = for_seed
		with_places = places
		_field = Terrain.Field.new(for_realm, for_seed)

	## A body of this radius at a direction overlaps a solid (the chunk's and the ones across
	## its edges: without places from the chunk's band, with them by looking a few meters to
	## each side).
	func blocked(direction: Vector3) -> bool:
		var spot := _field.surface(direction)
		if not with_places:
			return _hits(_solids(Terrain.chunk_at(realm, direction)), spot, direction)
		var east := direction.cross(Vector3.UP if absf(direction.y) < 0.9 else Vector3.RIGHT)
		east = east.normalized()
		var north := direction.cross(east)
		var seen := {}
		var diagonal := (east + north).normalized()
		var across := (east - north).normalized()
		for offset: Vector3 in [
			Vector3.ZERO, east, -east, north, -north, diagonal, -diagonal, across, -across
		]:
			var near := (direction * realm.radius + offset * LOOK).normalized()
			var chunk := Terrain.chunk_at(realm, near)
			if seen.has(chunk):
				continue
			seen[chunk] = true
			if _hits(_solids(chunk), spot, direction):
				return true
		return false

	func _hits(solids: Array[ScatterShape.Solid], spot: Vector3, direction: Vector3) -> bool:
		for solid in solids:
			var apart := solid.transform.origin - spot
			apart -= direction * apart.dot(direction)
			if apart.length() < solid.shape.footprint(solid.extents()) + SOLID_GAP:
				return true
		return false

	## M75: without places a chunk's solids include its band's candidates (Scatter.
	## points_and_band, a superset of the neighbours' solids there), so `points` builds only
	## the chunks its posts stand in, not the ones LOOK reaches into (the cost is the chunks:
	## a third less time under seed 1234).
	func _solids(chunk: Vector3i) -> Array[ScatterShape.Solid]:
		if not _by_chunk.has(chunk):
			# Without the shrines (M52): camps near one are dropped after the draw anyway, and a
			# shrine refusing a camp in _fits would shift the random stream.
			var both := Scatter.points_and_band(realm, world_seed, chunk, with_places)
			var points: Array[Scatter.Point] = []
			for point: Scatter.Point in both[0]:
				if point.kind != Scatter.Kind.SHRINE:
					points.append(point)
			if not with_places:
				points.append_array(both[1])
			_by_chunk[chunk] = ScatterShape.solids(points)
		return _by_chunk[chunk]


## points() by realm and seed (they never change).
static var _points_cache := {}
static var _points_lock := Mutex.new()

## The elite camps' chests (chests), with the unit that guards each, server only.
var chest_spots: Array[ChestSpot] = []
## Realm id -> true once its Warden's loot was rolled (task 4 saves it).
var boss_looted := {}
var world: World
var _units: Array[Array] = []
var _centers := PackedVector3Array()
## Unit -> [realm id, camp id], as the clients' map knows a camp.
var _ids: Array[Array] = []
## Unit -> {member index: pool slot index} of the members awake.
var _awake := {}
## Unit -> {member index: tick first seen down}.
var _dead := {}
## Unit -> tick its camp is open again.
var _cleared_until := {}
## Unit -> {member index: true} for the members whose loot was rolled. Unlike `_dead` this is
## never cleared by a replayed alive state, only when the camp is open again.
var _looted := {}
## Pool slot index -> the tick it last rose on. A replay of that tick restores the slot from
## before the rise, which can be awake as another camp's member (one camp slept and another woke
## into its slots on the same tick), so _reconcile rises it again.
var _risen_at := {}


func _init(for_world: World) -> void:
	name = "Spawner"
	world = for_world
	for realm in Layout.realms():
		var grouped := {}
		var found := points(realm, for_world.world_seed)
		var first_unit := _units.size()
		var staffed := found.duplicate()
		staffed.append_array(place_camps(realm, for_world.world_seed))
		for point in staffed:
			if not grouped.has(point.camp):
				grouped[point.camp] = []
			grouped[point.camp].append(point)
		for camp: Array in grouped.values():
			var center := Vector3.ZERO
			for point: SpawnPoint in camp:
				center += point.position
			_units.append(camp)
			_ids.append([realm.id, (camp[0] as SpawnPoint).camp])
			_centers.append(center / camp.size())
		for spot in chests(realm, for_world.world_seed, found):
			spot.unit = _ids.find([realm.id, spot.camp], first_unit)
			chest_spots.append(spot)


func _ready() -> void:
	NetworkRollback.after_process_tick.connect(update)


## The camps and roamers of a realm under a seed, in a fixed order. Cached per realm and seed
## (seconds in a debug build: the chunks Solids builds): the array is a copy, the SpawnPoints
## are shared and nobody may change them.
static func points(realm: RealmDef, world_seed: int) -> Array[SpawnPoint]:
	var key := [
		realm.id,
		realm.center,
		realm.radius,
		realm.seed_salt,
		realm.arrival,
		realm.moor_height,
		realm.moor_wavelength,
		realm.hill_height,
		realm.hill_wavelength,
		realm.ridge_height,
		realm.ridge_wavelength,
		realm.ridge_mask_wavelength,
		world_seed
	]
	_points_lock.lock()
	var cached: Array[SpawnPoint] = _points_cache.get(key, [] as Array[SpawnPoint])
	_points_lock.unlock()
	if not cached.is_empty():
		return cached.duplicate()
	var found := _find_points(realm, world_seed)
	_points_lock.lock()
	_points_cache[key] = found
	_points_lock.unlock()
	return found.duplicate()


static func _find_points(realm: RealmDef, world_seed: int) -> Array[SpawnPoint]:
	var field := Terrain.Field.new(realm, world_seed)
	var solids := Solids.new(realm, world_seed, false)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(world_seed, realm.seed_salt)) + 23
	var area := 4.0 * PI * realm.radius * realm.radius
	var found: Array[SpawnPoint] = []
	var centers: Array[Vector3] = []
	var shrines := ShrineSite.all(realm, world_seed)
	var places := PoiSite.all(realm, world_seed)
	var paths := CampPaths.of(places)
	# M75: the path weight's own stream, one number per camp candidate, so leaning toward the
	# paths moves the main stream only by the candidates it turns down (like any other test).
	var lean := RandomNumberGenerator.new()
	lean.seed = rng.seed + 1
	var camp := 0
	for lone in [false, true]:
		var wanted := roundi(area / (ROAMER_AREA if lone else CAMP_AREA))
		var clear := ROAMER_ARRIVAL_CLEAR if lone else ARRIVAL_CLEAR
		var made := 0
		var tries := 0
		while made < wanted and tries < wanted * ATTEMPTS:
			var direction := _random_direction(rng)
			# Turned down before the costly tests and not counted as a try: CampPaths.FLOOR
			# keeps the loop short (at most 1 / FLOOR candidates a try).
			if not lone and lean.randf() > CampPaths.weight(paths, direction, realm.radius):
				continue
			tries += 1
			if not _fits(realm, field, solids, direction, centers, clear):
				continue
			var count := 1 if lone else rng.randi_range(CAMP_MIN, CAMP_MAX)
			var members := _members(realm, field, solids, rng, direction, count)
			if members.size() < (1 if lone else CAMP_MIN):
				continue
			var first := found.size()
			for position in members:
				found.append(_point(realm, field, rng, position, camp))
			var salt := hash(Vector3i(world_seed, realm.seed_salt, camp))
			_dress(found.slice(first), lone, salt, realm)
			if lone:
				found.append_array(_pack(realm, field, found[first], salt))
			# A camp by a shrine (M52) is drawn and counted, then dropped: the stream, the camps
			# after it and every camp id stay what they were before shrines.
			if ShrineSite.near_any(shrines, direction, ShrineSite.CAMP_CLEAR + CAMP_RADIUS):
				found.resize(first)
			# M73: so is a camp with anyone in the water outside the fen (whose drowned wade).
			elif _wet(realm, field, found.slice(first)):
				found.resize(first)
			# M75: and a camp on a place to find (task 2 gives some places camps of their own).
			elif PoiSite.near_any(places, direction, PoiSite.CAMP_CLEAR + CAMP_RADIUS):
				found.resize(first)
			centers.append(direction)
			camp += 1
			made += 1
	return found


## M75: the camps of the places that hold one (PoiDef.camp_chance), a separate stream per place
## after `points` so the drawn camps and their ids hold. Members are placed with the places on,
## so nobody stands in a wall. Pure; ids are PLACE_CAMP + the place's index.
static func place_camps(realm: RealmDef, world_seed: int) -> Array[SpawnPoint]:
	var found: Array[SpawnPoint] = []
	var sites := PoiSite.all(realm, world_seed)
	var field := Terrain.Field.new(realm, world_seed)
	var solids: Solids = null
	for site in sites:
		if site.def.camp_chance <= 0.0:
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("%d:%s:camp" % [world_seed, site.key()])
		if rng.randf() >= site.def.camp_chance:
			continue
		var count := rng.randi_range(CAMP_MIN, PLACE_CAMP_MAX)
		if solids == null:
			solids = Solids.new(realm, world_seed)
		var center := Vector3.ZERO
		for offset: Vector2 in PLACE_CAMP_SPOTS:
			var direction := site.spot(offset)
			if (
				_walkable(field, direction)
				and not _in_slag(realm, field, direction)
				and not solids.blocked(direction)
			):
				center = direction
				break
		if center == Vector3.ZERO:
			continue
		var members := _members(realm, field, solids, rng, center, count)
		if members.size() < CAMP_MIN:
			continue
		var id := PLACE_CAMP + site.index
		var camp: Array[SpawnPoint] = []
		for position in members:
			camp.append(_point(realm, field, rng, position, id))
		if _wet(realm, field, camp):
			continue
		_dress(camp, false, hash(Vector3i(world_seed, realm.seed_salt, id)), realm)
		found.append_array(camp)
	return found


## The chests of a realm: one per camp that holds a barrow elite, behind the camp's center along
## its facing. Pure like `points` (pass its result to save the second call).
static func chests(
	realm: RealmDef, world_seed: int, found: Array[SpawnPoint] = []
) -> Array[ChestSpot]:
	if found.is_empty():
		found = points(realm, world_seed)
	var field := Terrain.Field.new(realm, world_seed)
	var solids := Solids.new(realm, world_seed)
	var elite := Combat.enemy_kind(&"barrow_elite")
	var camps := {}
	for point in found:
		if not camps.has(point.camp):
			camps[point.camp] = []
		camps[point.camp].append(point)
	var spots: Array[ChestSpot] = []
	for id: int in camps:
		var members: Array = camps[id]
		if not members.any(func(point: SpawnPoint) -> bool: return point.kind == elite):
			continue
		var center := Vector3.ZERO
		for point: SpawnPoint in members:
			center += point.up
		center = center.normalized()
		var front := SimPlayer._tangent(Vector3.FORWARD, center).rotated(
			center, (members[0] as SpawnPoint).yaw
		)
		var side := front.cross(center)
		var chosen := Vector3.ZERO
		for offset: Vector2 in CHEST_SPOTS:
			var direction := (
				(center * realm.radius - front * offset.x + side * offset.y).normalized()
			)
			if chosen == Vector3.ZERO:
				chosen = direction
			if _walkable(field, direction) and not solids.blocked(direction):
				chosen = direction
				break
		var spot := ChestSpot.new()
		spot.realm = realm
		spot.camp = id
		spot.up = chosen
		spot.position = realm.center + field.surface(chosen)
		spot.yaw = (members[0] as SpawnPoint).yaw
		spots.append(spot)
	return spots


static func _random_direction(rng: RandomNumberGenerator) -> Vector3:
	var z := rng.randf_range(-1.0, 1.0)
	var angle := rng.randf() * TAU
	var r := sqrt(1.0 - z * z)
	return Vector3(r * cos(angle), r * sin(angle), z)


## A camp or roamer may stand here: walkable, `clear` m from the arrival and clear of the others.
static func _fits(
	realm: RealmDef,
	field: Terrain.Field,
	solids: Solids,
	direction: Vector3,
	centers: Array[Vector3],
	clear := ARRIVAL_CLEAR
) -> bool:
	if direction.dot(realm.arrival.normalized()) > cos(clear / realm.radius):
		return false
	if field.site.covers(direction, CAMP_RADIUS):
		return false
	if not _walkable(field, direction) or _in_slag(realm, field, direction):
		return false
	if solids.blocked(direction):
		return false
	var near := cos(UNIT_GAP / realm.radius)
	for other in centers:
		if direction.dot(other) > near:
			return false
	return true


## M61: nobody stands in a slag realm's slag (in water they may: the fen's drowned wade).
static func _in_slag(realm: RealmDef, field: Terrain.Field, direction: Vector3) -> bool:
	return realm.slag and field.water_depth(direction) > 0.0


## M73: whether any of these points stands in water, in a realm other than the fen.
static func _wet(realm: RealmDef, field: Terrain.Field, members: Array[SpawnPoint]) -> bool:
	if realm.biome == Scatter.FEN:
		return false
	return members.any(func(point: SpawnPoint) -> bool: return field.water_depth(point.up) > 0.0)


static func _walkable(field: Terrain.Field, direction: Vector3) -> bool:
	return Terrain._normal(field, direction).dot(direction) > WALKABLE


## Directions for count members around a center (the first stands on it), walkable and apart.
static func _members(
	realm: RealmDef,
	field: Terrain.Field,
	solids: Solids,
	rng: RandomNumberGenerator,
	center: Vector3,
	count: int
) -> Array[Vector3]:
	var east := center.cross(Vector3.UP if absf(center.y) < 0.9 else Vector3.RIGHT).normalized()
	var north := center.cross(east)
	var found: Array[Vector3] = [center]
	var spots: Array[Vector3] = [field.surface(center)]
	for n in range(1, count):
		for attempt in MEMBER_TRIES:
			var angle := rng.randf() * TAU
			var distance := CAMP_RADIUS * sqrt(rng.randf())
			var offset := (east * cos(angle) + north * sin(angle)) * distance
			var direction := (center * realm.radius + offset).normalized()
			if not _walkable(field, direction) or _in_slag(realm, field, direction):
				continue
			if solids.blocked(direction):
				continue
			var spot := field.surface(direction)
			var apart := true
			for other in spots:
				apart = apart and other.distance_to(spot) >= MEMBER_GAP
			if apart:
				found.append(direction)
				spots.append(spot)
				break
	return found


static func _point(
	realm: RealmDef, field: Terrain.Field, rng: RandomNumberGenerator, direction: Vector3, id: int
) -> SpawnPoint:
	var point := SpawnPoint.new()
	point.realm = realm
	point.camp = id
	point.up = direction
	point.position = realm.center + field.surface(direction) + direction * LIFT
	point.yaw = rng.randf() * TAU
	var archer := rng.randf() < ARCHER_SHARE
	point.kind = Combat.enemy_kind(&"archer" if archer else &"swordsman")
	return point


## Gives a camp's members their kinds: by recipe (or the roamer's pick), from a generator of its
## own so the layout above stays the same whatever the recipes are. A recipe camp faces one way.
static func _dress(camp: Array[SpawnPoint], lone: bool, salt: int, realm: RealmDef) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = salt
	var table: Array = CAMPS.get(realm.id, CAMPS["barrowlands"])
	var recipes: Array = table[0]
	var roamers: Dictionary = table[1]
	if lone:
		camp[0].kind = Combat.enemy_kind(_weighted(rng, roamers.keys(), roamers.values()))
		return
	var weights := []
	for recipe: Dictionary in recipes:
		weights.append(recipe.weight)
	var kinds: Array = recipes[_weighted(rng, range(recipes.size()), weights)].kinds
	if kinds.is_empty():
		return
	var yaw := rng.randf() * TAU
	var front := Vector3.ZERO
	for point in camp:
		point.yaw = yaw
		front = SimPlayer._tangent(Vector3.FORWARD, point.up).rotated(point.up, yaw)
	var ahead := func(a: SpawnPoint, b: SpawnPoint) -> bool:
		return a.position.dot(front) > b.position.dot(front)
	camp.sort_custom(ahead)
	for i in camp.size():
		camp[i].kind = Combat.enemy_kind(kinds[i])


## The rest of a pack (PACKS) around a lone roamer `lead`, empty for any other kind: one post,
## the members on a ring around it facing out, the count from a generator of its own.
static func _pack(
	realm: RealmDef, field: Terrain.Field, lead: SpawnPoint, salt: int
) -> Array[SpawnPoint]:
	var more: Array[SpawnPoint] = []
	var size: Array = PACKS.get(Combat.ENEMY_KINDS[lead.kind], [])
	if size.is_empty():
		return more
	var rng := RandomNumberGenerator.new()
	rng.seed = salt + 1
	var count := rng.randi_range(size[0], size[1]) - 1
	var front := SimPlayer._tangent(Vector3.FORWARD, lead.up)
	for n in count:
		var yaw := lead.yaw + TAU * n / count
		var out := front.rotated(lead.up, yaw) * PACK_RING
		var member := SpawnPoint.new()
		member.realm = realm
		member.camp = lead.camp
		member.kind = lead.kind
		member.up = (lead.up * realm.radius + out).normalized()
		member.position = realm.center + field.surface(member.up) + member.up * LIFT
		member.yaw = yaw
		more.append(member)
	return more


static func _weighted(rng: RandomNumberGenerator, items: Array, weights: Array) -> Variant:
	var roll := rng.randi_range(0, weights.reduce(func(a: int, b: int) -> int: return a + b) - 1)
	for i in items.size():
		roll -= weights[i]
		if roll < 0:
			return items[i]
	return items[0]


func unit_count() -> int:
	return _units.size()


## The unit of a realm's camp, -1 for none.
func unit_of(realm_id: String, camp: int) -> int:
	return _ids.find([realm_id, camp])


## Whether every member of a camp is dead (the elite's chest opens then).
func camp_clear(unit: int) -> bool:
	return unit >= 0 and unit < _units.size() and _dead.get(unit, {}).size() == _units[unit].size()


## Debug map (M33): camp id -> seconds until the camp is open again, for the cleared camps of
## a realm. Read only.
func cleared_camps(realm_id: StringName, tick: int) -> Dictionary:
	return cleared_left(_ids, _cleared_until, realm_id, tick)


## The answer builder of cleared_camps: `ids` are [realm id, camp id] per unit, `until` unit ->
## tick the camp is open again.
static func cleared_left(
	ids: Array[Array], until: Dictionary, realm_id: StringName, tick: int
) -> Dictionary:
	var left := {}
	for unit: int in until:
		if ids[unit][0] == realm_id:
			left[ids[unit][1]] = maxf(0.0, float(until[unit] - tick) / Combat.TICKRATE)
	return left


## Every cleared camp for the world file: [realm id, camp id, seconds until it is open again].
func cleared_saved(tick: int) -> Array:
	var saved := []
	for unit: int in _cleared_until:
		var left := maxf(0.0, float(_cleared_until[unit] - tick) / Combat.TICKRATE)
		saved.append([String(_ids[unit][0]), _ids[unit][1], left])
	return saved


## Closes the camps a world file says were cleared (cleared_saved): ticks restart with every
## server run, so each keeps the seconds it had left. Entries that name no camp (the layout
## changed) or are malformed are skipped.
func restore_cleared(saved: Variant, tick: int) -> void:
	if not saved is Array:
		return
	for entry: Variant in saved:
		if not entry is Array or (entry as Array).size() != 3:
			continue
		var parts: Array = entry
		if not parts[0] is String or not (parts[1] is int or parts[1] is float):
			continue
		if not (parts[2] is int or parts[2] is float) or not is_finite(float(parts[2])):
			continue
		var unit := unit_of(parts[0], int(parts[1]))
		if unit >= 0:
			_cleared_until[unit] = tick + Combat.ticks(clampf(float(parts[2]), 0.0, 86400.0))


## Slots now serving a unit (camp), member index -> slot index.
func slots_of(unit: int) -> Dictionary:
	return _awake.get(unit, {})


## Wakes camps near players and frees the ones left behind (a few times a second).
func update(tick: int) -> void:
	if tick % PERIOD != 0:
		return
	var players := _players()
	_reconcile(players, tick)
	for unit: int in _awake.keys():
		_tend(unit, tick, players)
	for unit: int in _cleared_until.keys():
		if tick >= _cleared_until[unit]:
			_cleared_until.erase(unit)
			_dead.erase(unit)
			_looted.erase(unit)
	_loot_bosses()
	_wake_near(players, tick)


## Netfox restores and replays ticks on the server, which puts slots back to an older state
## while this memory stays: a slot meant to be awake that is hidden again rises again, and a
## slot nobody assigned that is awake again (a camp freed since) goes back to sleep, and a replay
## of a slot's rise tick rises it again (its restored state is from before). Runs on every
## decision, so a rolled back wake or sleep is made good within PERIOD ticks.
func _reconcile(players: Array[SimPlayer], tick: int) -> void:
	var assigned := {}
	for unit: int in _awake:
		var dead: Dictionary = _dead.get(unit, {})
		for member: int in _awake[unit]:
			var index: int = _awake[unit][member]
			assigned[index] = true
			var enemy := world.pool_slot(index)
			if dead.has(member):
				continue
			var replayed: bool = _risen_at.get(index, -1) == tick
			if not replayed and enemy.kind != 0 and enemy.action != Enemy.Action.HIDDEN:
				continue
			var count := 0
			for player in players:
				if player.global_position.distance_to(_centers[unit]) <= WAKE:
					count += 1
			_rise(index, _units[unit][member], maxi(1, count), tick)
	for i in range(FIRST_SLOT, World.POOL):
		var enemy := world.pool_slot(i)
		if not assigned.has(i) and enemy.action != Enemy.Action.HIDDEN:
			_free(enemy)


## Alive players on a realm (nobody else is near anything that lives there).
func _players() -> Array[SimPlayer]:
	var found: Array[SimPlayer] = []
	for node in get_tree().get_nodes_in_group(SimPlayer.GROUP):
		var player := node as SimPlayer
		if player.action != SimPlayer.Action.DEAD and Layout.realm_at(player.global_position):
			found.append(player)
	return found


static func _nearest(players: Array[SimPlayer], point: Vector3) -> float:
	var best := INF
	for player in players:
		best = minf(best, player.global_position.distance_to(point))
	return best


## One awake camp: note the dead, free corpses that lay long enough, put the rest to sleep when
## everyone is far and none is in a fight.
func _tend(unit: int, tick: int, players: Array[SimPlayer]) -> void:
	var slots: Dictionary = _awake[unit]
	var dead: Dictionary = _dead.get(unit, {})
	var calm := true
	var living := 0
	for member: int in slots:
		var enemy := world.pool_slot(slots[member])
		if enemy.action == Enemy.Action.DOWN:
			dead[member] = dead.get(member, tick)
			_loot(unit, member, enemy)
			continue
		dead.erase(member)
		living += 1
		var fighting := enemy.quiet_time < Combat.ticks(FIGHT_QUIET) or _attacking(enemy)
		if fighting or _nearest(players, enemy.global_position) <= SLEEP:
			calm = false
	_dead[unit] = dead
	if dead.size() == _units[unit].size() and not _cleared_until.has(unit):
		_cleared_until[unit] = tick + Combat.ticks(RESPAWN_MINUTES * 60.0)
	for member: int in slots.keys():
		var enemy := world.pool_slot(slots[member])
		var corpse := dead.has(member)
		var gone := tick - int(dead.get(member, tick)) >= Combat.ticks(CORPSE_TIME)
		if (corpse and gone) or (not corpse and calm and living > 0):
			if EventLog.server:
				EventLog.emit_now(
					"sleep", {"unit": unit, "kind": Combat.ENEMY_KINDS[enemy.kind], "dead": corpse}
				)
			_free(enemy)
			slots.erase(member)
	if slots.is_empty():
		_awake.erase(unit)


## Rolls a fallen member's table, once (a replayed tick finds it in `_looted`). Seeded from the
## world seed, the camp and the member, so a restart gives the same pile.
func _loot(unit: int, member: int, enemy: Enemy) -> void:
	var paid: Dictionary = _looted.get(unit, {})
	if paid.has(member):
		return
	paid[member] = true
	_looted[unit] = paid
	killed.emit(enemy, false)
	var key := "%d:%s:%d:%d" % [world.world_seed, _ids[unit][0], _ids[unit][1], member]
	_pay(enemy, enemy.def.loot, key)


## The Warden's loot, once per cleared realm.
func _loot_bosses() -> void:
	for fight in world.encounters:
		if fight.phase == Encounter.Phase.CLEARED and not boss_looted.has(fight.realm.id):
			boss_looted[fight.realm.id] = true
			killed.emit(fight.boss, true)
			var key := "%d:%s:boss" % [world.world_seed, fight.realm.id]
			_pay(fight.boss, fight.boss.def.loot, key)


func _pay(enemy: Enemy, table_id: StringName, key: String) -> void:
	var table := LootTable.by_id(table_id)
	if table == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var stacks := table.roll(rng)
	if not stacks.is_empty():
		dropped.emit(enemy.global_position, enemy.up, stacks, int(rng.seed))


static func _attacking(enemy: Enemy) -> bool:
	return enemy.action in [Enemy.Action.WINDUP, Enemy.Action.STRIKE, Enemy.Action.STAGGER]


func _free(enemy: Enemy) -> void:
	enemy.become(Combat.enemy_kind(&"free"), enemy.home, Enemy.Action.HIDDEN)
	SimPlayer._mutate(enemy)


## Camps within WAKE of a player, nearest first, as long as free slots under MAX_AWAKE are left
## for them.
func _wake_near(players: Array[SimPlayer], tick: int) -> void:
	if players.is_empty():
		return
	var free := _free_slots()
	# Slots past MAX_AWAKE stay free: the lowest indices are popped first, so drop from the front.
	var used := World.POOL - FIRST_SLOT - free.size()
	free = free.slice(free.size() - clampi(MAX_AWAKE - used, 0, free.size()))
	if free.is_empty():
		return
	var near: Array[Vector2] = []
	for unit in _units.size():
		if _awake.has(unit) or _cleared_until.has(unit):
			continue
		var distance := _nearest(players, _centers[unit])
		if distance <= WAKE:
			near.append(Vector2(distance, unit))
	near.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	for entry in near:
		var unit := int(entry.y)
		var members := _living_members(unit)
		if members.size() > free.size():
			continue
		var count := 0
		for player in players:
			if player.global_position.distance_to(_centers[unit]) <= WAKE:
				count += 1
		var slots := {}
		for member in members:
			slots[member] = free.pop_back()
			_rise(slots[member], _units[unit][member], count, tick)
		_awake[unit] = slots
		if EventLog.server:
			EventLog.emit_now(
				"wake",
				{
					"unit": unit,
					"players": count,
					"kinds":
					members.map(
						func(m: int) -> String: return Combat.ENEMY_KINDS[_units[unit][m].kind]
					),
				}
			)
		if free.is_empty():
			return


func _living_members(unit: int) -> Array[int]:
	var dead: Dictionary = _dead.get(unit, {})
	var found: Array[int] = []
	for member in _units[unit].size():
		if not dead.has(member):
			found.append(member)
	return found


## Free pool slots after the bosses', the lowest index last (popped first).
func _free_slots() -> Array[int]:
	var free: Array[int] = []
	for i in range(World.POOL - 1, FIRST_SLOT - 1, -1):
		if world.pool_slot(i).action == Enemy.Action.HIDDEN:
			free.append(i)
	return free


func _rise(index: int, point: SpawnPoint, players: int, tick: int) -> void:
	var enemy := world.pool_slot(index)
	_risen_at[index] = tick
	if world.chunks != null:
		world.chunks.ensure_around(point.position, GROUND_RADIUS)
	enemy.become(point.kind, point.post(), Enemy.Action.IDLE)
	enemy.wake(players)
	SimPlayer._mutate(enemy)
