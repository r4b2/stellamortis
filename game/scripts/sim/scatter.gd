class_name Scatter
extends RefCounted
## What stands on a generated realm's ground (M20, M37): trees of five species and three ages,
## rocks, boulders, outcrops, standing stones and burial mounds, a pure function of (realm, world
## seed, chunk). No scene tree and no shared state, so a worker thread can run it; the client
## draws the points (TerrainView) and the server and clients give the same points collision
## (ScatterShape). Points carry a rank in [0, 1): a view that wants fewer (lower graphics
## presets) draws those under its density and every peer's solid objects stay the same.
## Bigger things push smaller ones away (`_spaced`): a candidate is dropped when a bigger one
## (by its room, ties by rank) is within that one's room plus the candidate's own body, in this
## chunk or across its edge, so a neighbouring chunk makes the same call.

## Trees by species then age (young, grown, old: `tree(species, age)`), then the rest.
enum Kind {
	PINE_YOUNG,
	PINE_GROWN,
	PINE_OLD,
	SPRUCE_YOUNG,
	SPRUCE_GROWN,
	SPRUCE_OLD,
	BIRCH_YOUNG,
	BIRCH_GROWN,
	BIRCH_OLD,
	OAK_YOUNG,
	OAK_GROWN,
	OAK_OLD,
	DEAD_TREE_YOUNG,
	DEAD_TREE_GROWN,
	DEAD_TREE_OLD,
	ROCK,
	BOULDER,
	OUTCROP,
	STANDING_STONE,
	MOUND,
	## M52: an old shrine at each ShrineSite (after the random points, like the boss ring).
	SHRINE,
	## M60: Myrkfen's dead trees that weep resin, and bog iron lumps in its shallow water.
	RESIN_TREE,
	BOG_IRON,
	## M61: Jarnfell's black iron veins (near the slag) and coal seams, tier 3 pickaxe nodes.
	ORE_VEIN,
	COAL_SEAM,
	## M75: the solid parts of the places to find (PoiSite, after the shrines).
	RUIN_WALL,
	WATCHTOWER,
	BARREL,
	CRATE,
	CAULDRON,
}
enum Species { PINE, SPRUCE, BIRCH, OAK, DEAD_TREE }

enum Age { YOUNG, GROWN, OLD }

## M58: the points are gameplay now (felled nodes are saved by their index). Raise this with any
## change to what `points` returns: a world saved under another version forgets its felled nodes.
## 2 (M73): the Barrowlands' water_floor reshapes its tarns and their shores.
## 3 (M75): the places to find clear their footprints and stand their parts.
const VERSION := 3

## Candidate spacing in meters (one jittered candidate per square of this size).
const SPACING := 5.0
## Nothing stands this close to the arrival (the gates stand around it), plus its own footprint.
const CLEARING := 30.0
const FOREST_WAVELENGTH := 140.0
## The "old wood" noise: patches this wide. Above OLD_FROM the trees are old, below YOUNG_BELOW
## young (a point's own roll blurs the edges by AGE_BLUR).
const AGE_WAVELENGTH := 260.0
const OLD_FROM := 0.3
const YOUNG_BELOW := -0.25
const AGE_BLUR := 0.2
## Old trees: this share of them are giants, sized GIANT_FROM to GIANT_TO (point.size, the scale
## is 0.8 + 0.5 size: 1.6 to 2.0 times, against 0.8 to 1.3 for the rest). The collision and the
## spacing follow the same size.
const GIANT_SHARE := 0.2
const GIANT_FROM := 1.6
const GIANT_TO := 2.4
## Forest noise above SPRUCE_FROM is spruce wood, down to PINE_FROM pine wood, down to
## BIRCH_FROM a birch fringe; below OAK_FROM the moor has dead trees only, between OAK_FROM and
## BIRCH_FROM oaks on low ground.
const SPRUCE_FROM := 0.3
const PINE_FROM := 0.1
const BIRCH_FROM := -0.05
const OAK_FROM := -0.3
const OAK_HEIGHT := 12.0
## Trees keep to ground flatter than this (cosine of the slope) and lower than TREE_LINE m.
const TREE_SLOPE := 0.85
const TREE_LINE := 20.0
const SPRUCE_CHANCE := 0.6
const PINE_CHANCE := 0.55
const BIRCH_CHANCE := 0.2
const OAK_CHANCE := 0.07
## Dead trees stand alone on the moor, the roll band [DEAD_ROLL, DEAD_ROLL + DEAD_CHANCE).
const DEAD_ROLL := 0.5
const DEAD_CHANCE := 0.015
## Ground steeper than this (cosine) gets many rocks, else the moor gets a few. A roll `variant`
## under the first share is a rock, under the second a boulder, else an outcrop.
const STEEP := 0.8
const STEEP_ROCK_CHANCE := 0.3
const STEEP_SHARES := Vector2(0.5, 0.9)
const MOOR_ROCK_CHANCE := 0.025
const MOOR_SHARES := Vector2(0.6, 0.96)
## Standing stones on flat high ground, mounds on flat low ground.
const STONE_HEIGHT := 14.0
const STONE_SLOPE := 0.93
const STONE_CHANCE := 0.02
const MOUND_HEIGHT := 8.0
const MOUND_SLOPE := 0.97
const MOUND_CHANCE := 0.002
## A roll from IDLE_FROM up to IDLE_TO makes nothing anywhere, so the ground is not even read.
const IDLE_FROM := 0.6
const IDLE_TO := 1.0 - MOOR_ROCK_CHANCE
## M60, Myrkfen (RealmDef.biome FEN): dead trees and young birches on the drier ground where the
## wood noise is high (FEN_WOOD_FROM), a few dead trees in the open fen, rocks only on slopes and
## now and then on the flats. Heights there are meters above the water line.
const FEN := "myrkfen"
const FEN_WOOD_FROM := 0.15
const FEN_DEAD_CHANCE := 0.16
const FEN_BIRCH_CHANCE := 0.26
const FEN_OPEN_FROM := -0.25
const FEN_OPEN_CHANCE := 0.035
const FEN_ROCK_CHANCE := 0.01
## Trees keep this far (m) over the water line (their roots rot in it).
const FEN_TREE_DRY := 0.3
## Share of the fen's grown and old dead trees that are resin trees.
const FEN_RESIN_SHARE := 0.5
## Bog iron: the chance of a candidate in water no deeper than FEN_IRON_DEPTH meters.
const FEN_IRON_CHANCE := 0.03
const FEN_IRON_DEPTH := 0.7
## M61, Jarnfell (RealmDef.biome JARN): black rock everywhere, many boulders and outcrops,
## more on the slopes; burnt dead trees here and there where the wood noise is high and the
## ground stands clear of the slag. Heights there are meters above the slag line.
const JARN := "jarnfell"
const JARN_ROCK_CHANCE := 0.06
const JARN_SHARES := Vector2(0.45, 0.85)
const JARN_STEEP_CHANCE := 0.4
const JARN_DEAD_CHANCE := 0.025
const JARN_WOOD_FROM := 0.0
const JARN_TREE_DRY := 1.0
## Ore veins within JARN_ORE_NEAR m over the slag line, coal seams anywhere flat enough.
const JARN_ORE_CHANCE := 0.02
const JARN_ORE_NEAR := 4.0
const JARN_COAL_CHANCE := 0.012
## Candidates this close (m) to a chunk's edge, from the chunks around it, take part in its
## spacing: more than the biggest room plus the biggest body.
const BAND := 16.0
## Spatial hash cell of the spacing pass (m): at least the biggest reach (room plus body).
const HASH_CELL := 16.0


class Point:
	extends RefCounted
	var kind: Kind
	## Realm-relative, on the ground.
	var position: Vector3
	## The direction from the realm center (local up).
	var up: Vector3
	var yaw: float
	## 0.0 to 1.0, a size roll for the view (giant old trees: GIANT_FROM to GIANT_TO).
	var size: float
	var rank: float
	## Meters: how much ground the thing keeps for itself (its spacing) and its solid footprint.
	var room := 0.0
	var body := 0.0


## Whether a kind is a tree (felled with an axe, falls when felled).
static func is_tree(kind: int) -> bool:
	return kind < Kind.ROCK or kind == Kind.RESIN_TREE


static func _is_old(kind: int) -> bool:
	return kind < Kind.ROCK and kind % 3 == Age.OLD


## The kind of a tree of a species and age.
static func tree(species: Species, age: Age) -> Kind:
	return (species * 3 + age) as Kind


## The points of chunk (face, x, y) (Terrain.chunk_at), in a fixed order. Without `with_places`
## the places to find (PoiSite) neither clear their ground nor stand their parts: the scatter as
## it was before them, which Spawner draws its camps against so their ids hold.
static func points(
	realm: RealmDef, world_seed: int, chunk: Vector3i, with_places := true
) -> Array[Point]:
	return points_and_band(realm, world_seed, chunk, with_places)[0]


## M75: [points(), the candidates of the chunks around within BAND of this chunk's edges before
## spacing]. The second is a superset of what those chunks stand there, but for their boss ring,
## shrines and places: Spawner.Solids sees across a chunk's edges with it, without building the
## chunks around.
static func points_and_band(
	realm: RealmDef, world_seed: int, chunk: Vector3i, with_places := true
) -> Array[Array]:
	var field := Terrain.Field.new(realm, world_seed)
	var forest := _noise(realm, world_seed, 11, FOREST_WAVELENGTH)
	var age := _noise(realm, world_seed, 13, AGE_WAVELENGTH)
	var shrines := ShrineSite.all(realm, world_seed)
	var places: Array[PoiSite] = []
	if with_places:
		places = PoiSite.all(realm, world_seed)
	var mine := _candidates(realm, field, forest, age, world_seed, chunk, [], shrines, places)
	# The candidates of the chunks around, near this chunk's edges, only to push mine away.
	var frame := _frame(realm, chunk)
	var around: Array[Point] = []
	var seen := {chunk: true}
	var along_x: Vector3 = frame[1]
	var along_y: Vector3 = frame[2]
	var middle: Vector3 = (frame[0] as Vector3) + (along_x + along_y) * 0.5
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			var spot: Vector3 = (middle + (along_x * dx + along_y * dy) * 0.95).normalized()
			var other := Terrain.chunk_at(realm, spot)
			if not seen.has(other):
				seen[other] = true
				around.append_array(
					_candidates(
						realm, field, forest, age, world_seed, other, frame, shrines, places
					)
				)
	var found := _spaced(mine, around)
	found.append_array(_ring(realm, field, chunk))
	found.append_array(_shrines(realm, chunk, shrines))
	found.append_array(_places(realm, field, chunk, places))
	return [found, around]


static func _noise(
	realm: RealmDef, world_seed: int, offset: int, wavelength: float
) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = hash(Vector2i(world_seed, realm.seed_salt)) + offset
	noise.frequency = 1.0 / wavelength
	return noise


## A chunk's corner direction and its two edges as chord vectors, plus the band margin as a
## fraction of each edge: [corner, along x, along y, margin x, margin y].
static func _frame(realm: RealmDef, chunk: Vector3i) -> Array:
	var cells := Terrain.grid_cells(realm)
	var first := Vector2i(chunk.y, chunk.z) * Terrain.CHUNK_CELLS
	var span := Terrain.CHUNK_CELLS
	var corner := Terrain.vertex_direction(chunk.x, first.x, first.y, cells)
	var along_x := Terrain.vertex_direction(chunk.x, first.x + span, first.y, cells) - corner
	var along_y := Terrain.vertex_direction(chunk.x, first.x, first.y + span, cells) - corner
	return [
		corner,
		along_x,
		along_y,
		BAND / (along_x.length() * realm.radius),
		BAND / (along_y.length() * realm.radius)
	]


## The things a chunk would hold before spacing. With a `band` (another chunk's _frame) only the
## candidates within BAND meters of that chunk are made; every roll is drawn whatever the
## outcome, so the stream never depends on the ground or the band.
static func _candidates(
	realm: RealmDef,
	field: Terrain.Field,
	forest: FastNoiseLite,
	age_noise: FastNoiseLite,
	world_seed: int,
	chunk: Vector3i,
	band: Array,
	shrines: Array[ShrineSite],
	places: Array[PoiSite]
) -> Array[Point]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector4i(world_seed, realm.seed_salt, chunk.x, chunk.y * 4096 + chunk.z))
	var cells := Terrain.grid_cells(realm)
	var first := Vector2i(chunk.y, chunk.z) * Terrain.CHUNK_CELLS
	var span := Terrain.CHUNK_CELLS
	var corner := Terrain.vertex_direction(chunk.x, first.x, first.y, cells)
	var along_x := Terrain.vertex_direction(chunk.x, first.x + span, first.y, cells)
	var along_y := Terrain.vertex_direction(chunk.x, first.x, first.y + span, cells)
	var count_x := maxi(1, roundi(corner.distance_to(along_x) * realm.radius / SPACING))
	var count_y := maxi(1, roundi(corner.distance_to(along_y) * realm.radius / SPACING))
	var arrival := realm.arrival.normalized()
	var site := field.site
	var found: Array[Point] = []
	for iy in count_y:
		for ix in count_x:
			var jitter_x := rng.randf()
			var jitter_y := rng.randf()
			var roll := rng.randf()
			var variant := rng.randf()
			var point := Point.new()
			point.yaw = rng.randf() * TAU
			point.size = rng.randf()
			point.rank = rng.randf()
			var direction := Terrain.vertex_direction(
				chunk.x,
				first.x + (ix + jitter_x) / count_x * span,
				first.y + (iy + jitter_y) / count_y * span,
				cells
			)
			if roll >= IDLE_FROM and roll <= IDLE_TO:
				continue
			if not band.is_empty() and not _in_band(direction, band):
				continue
			if direction.dot(arrival) > cos(CLEARING / realm.radius):
				continue
			if site.covers(direction):
				continue
			var height := field.height(direction)
			var dry := height - field.water_line()
			# Nothing stands in water (M45) but the fen's bog iron (M60).
			if dry < 0.0 and not (realm.biome == FEN and _bog_iron(roll, -dry)):
				continue
			var flat := Terrain._normal(field, direction).dot(direction)
			var at := direction * realm.radius
			var wood := forest.get_noise_3d(at.x, at.y, at.z)
			var old_wood := age_noise.get_noise_3d(at.x, at.y, at.z) + (variant - 0.5) * AGE_BLUR
			var kind: int = Kind.BOG_IRON
			if realm.biome == JARN:
				kind = _jarn_kind(roll, variant, dry, flat, wood, old_wood)
			elif realm.biome != FEN:
				kind = _kind(roll, variant, height, flat, wood, old_wood)
			elif dry >= 0.0:
				kind = _fen_kind(roll, variant, dry, flat, wood, old_wood)
			if kind < 0:
				continue
			point.kind = kind as Kind
			if _is_old(point.kind) and fposmod(variant * 37.0, 1.0) < GIANT_SHARE:
				point.size = lerpf(GIANT_FROM, GIANT_TO, point.size)
			var shape := ScatterShape.of_kind(kind)
			var scale_by := 0.8 + 0.5 * point.size
			point.body = shape.footprint(shape.size * scale_by)
			point.room = maxf(point.body, shape.room * scale_by)
			# Not on the arrival's clearing, the boss disc or a shrine's disc, by the thing's own reach.
			if direction.dot(arrival) > cos((CLEARING + point.body) / realm.radius):
				continue
			if site.covers(direction, point.body):
				continue
			if ShrineSite.near_any(shrines, direction, ShrineSite.CLEAR + point.body):
				continue
			if PoiSite.near_any(places, direction, point.body):
				continue
			point.up = direction
			point.position = direction * (realm.radius + height)
			found.append(point)
	return found


## Whether a direction is within the band of a chunk's frame (see _frame).
static func _in_band(direction: Vector3, frame: Array) -> bool:
	var apart: Vector3 = direction - (frame[0] as Vector3)
	var along_x: Vector3 = frame[1]
	var along_y: Vector3 = frame[2]
	var a := apart.dot(along_x) / along_x.length_squared()
	var b := apart.dot(along_y) / along_y.length_squared()
	return a > -frame[3] and a < 1.0 + frame[3] and b > -frame[4] and b < 1.0 + frame[4]


## `mine` without the points a bigger one of `mine` or `around` keeps ground from. Bigger is by
## room, a tie goes to the higher rank. Order is kept.
static func _spaced(mine: Array[Point], around: Array[Point]) -> Array[Point]:
	var cells := {}
	for list: Array[Point] in [mine, around]:
		for point in list:
			var key := Vector3i((point.position / HASH_CELL).floor())
			if not cells.has(key):
				cells[key] = [] as Array[Point]
			(cells[key] as Array[Point]).append(point)
	var found: Array[Point] = []
	for point in mine:
		var middle := Vector3i((point.position / HASH_CELL).floor())
		var pushed := false
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				for dz in [-1, 0, 1]:
					var near: Array = cells.get(middle + Vector3i(dx, dy, dz), [])
					for other: Point in near:
						if other == point or other.room < point.room:
							continue
						if other.room == point.room and other.rank < point.rank:
							continue
						if other.position.distance_to(point.position) < other.room + point.body:
							pushed = true
		if not pushed:
			found.append(point)
	return found


## The boss site's ring of standing stones that fall in this chunk, after the random points.
## Their size and yaw come from the stone's number, not a generator, so they never move.
static func _ring(realm: RealmDef, field: Terrain.Field, chunk: Vector3i) -> Array[Point]:
	var found: Array[Point] = []
	var stones := field.site.stones()
	for n in stones.size():
		if Terrain.chunk_at(realm, stones[n]) != chunk:
			continue
		var point := Point.new()
		point.kind = Kind.STANDING_STONE
		point.up = stones[n]
		point.position = field.surface(stones[n])
		point.yaw = TAU * n / stones.size() + PI / 2.0
		point.size = 0.75
		point.rank = 0.0
		found.append(point)
	return found


## The shrines (ShrineSite) that fall in this chunk, solid on every peer like the boss ring.
static func _shrines(realm: RealmDef, chunk: Vector3i, shrines: Array[ShrineSite]) -> Array[Point]:
	var found: Array[Point] = []
	for site in shrines:
		if Terrain.chunk_at(realm, site.direction) != chunk:
			continue
		var point := Point.new()
		point.kind = Kind.SHRINE
		point.up = site.direction
		point.position = site.position - realm.center
		point.yaw = TAU * site.index / ShrineSite.COUNT
		# Scale 1.0 (0.8 + 0.5 size): the shape and the model as made.
		point.size = 0.4
		point.rank = 0.0
		found.append(point)
	return found


## The solid parts of the places (PoiSite) that fall in this chunk, after the shrines, in the
## places' order then their parts'.
static func _places(
	realm: RealmDef, field: Terrain.Field, chunk: Vector3i, places: Array[PoiSite]
) -> Array[Point]:
	var found: Array[Point] = []
	for site in places:
		for part: Dictionary in site.def.parts:
			var direction := site.spot(part["at"])
			if Terrain.chunk_at(realm, direction) != chunk:
				continue
			var point := Point.new()
			point.kind = int(Kind[String(part["kind"]).to_upper()]) as Kind
			point.up = direction
			point.position = field.surface(direction)
			point.yaw = site.yaw + deg_to_rad(float(part.get("yaw", 0.0)))
			point.size = float(part.get("size", 0.4))
			point.rank = 0.0
			found.append(point)
	return found


## The thing standing at a spot (roll and variant in [0, 1)), -1 for none. Height in meters above
## sea level, flat the cosine of the slope, wood the forest noise, old_wood the age noise (blurred
## by the point's own roll).
static func _kind(
	roll: float, variant: float, height: float, flat: float, wood: float, old_wood: float
) -> int:
	if flat < STEEP:
		if roll < STEEP_ROCK_CHANCE:
			return _rock(variant, STEEP_SHARES)
		return -1
	if height > STONE_HEIGHT and flat > STONE_SLOPE and roll < STONE_CHANCE:
		return Kind.STANDING_STONE
	if height < MOUND_HEIGHT and flat > MOUND_SLOPE and wood < BIRCH_FROM and roll < MOUND_CHANCE:
		return Kind.MOUND
	if flat > TREE_SLOPE and height < TREE_LINE:
		var age := Age.GROWN
		if old_wood > OLD_FROM:
			age = Age.OLD
		elif old_wood < YOUNG_BELOW:
			age = Age.YOUNG
		if wood > SPRUCE_FROM and roll < SPRUCE_CHANCE:
			return tree(Species.SPRUCE, age)
		if wood > PINE_FROM and wood <= SPRUCE_FROM and roll < PINE_CHANCE:
			return tree(Species.PINE, age)
		if wood > BIRCH_FROM and wood <= PINE_FROM and roll < BIRCH_CHANCE:
			return tree(Species.BIRCH, age)
		if wood <= BIRCH_FROM:
			if wood > OAK_FROM and height < OAK_HEIGHT and roll < OAK_CHANCE:
				return tree(Species.OAK, age)
			if roll >= DEAD_ROLL and roll < DEAD_ROLL + DEAD_CHANCE:
				return tree(Species.DEAD_TREE, age)
	if roll > 1.0 - MOOR_ROCK_CHANCE:
		return _rock(variant, MOOR_SHARES)
	return -1


## The Myrkfen kind at a spot (see FEN), -1 for none; `dry` is meters above the water line.
static func _fen_kind(
	roll: float, variant: float, dry: float, flat: float, wood: float, old_wood: float
) -> int:
	if flat < STEEP:
		return _rock(variant, STEEP_SHARES) if roll < STEEP_ROCK_CHANCE else -1
	if dry > FEN_TREE_DRY and flat > TREE_SLOPE:
		var age := Age.GROWN
		if old_wood > OLD_FROM:
			age = Age.OLD
		elif old_wood < YOUNG_BELOW:
			age = Age.YOUNG
		if wood > FEN_WOOD_FROM:
			if roll < FEN_DEAD_CHANCE:
				return _fen_dead(age, variant)
			if roll < FEN_BIRCH_CHANCE:
				return tree(Species.BIRCH, Age.YOUNG if age == Age.YOUNG else Age.GROWN)
		elif wood > FEN_OPEN_FROM and roll < FEN_OPEN_CHANCE:
			return _fen_dead(age, variant)
	if roll > 1.0 - FEN_ROCK_CHANCE:
		return _rock(variant, MOOR_SHARES)
	return -1


## A dead tree of the fen: grown and old ones weep resin by the variant roll.
static func _fen_dead(age: Age, variant: float) -> int:
	if age != Age.YOUNG and fposmod(variant * 13.0, 1.0) < FEN_RESIN_SHARE:
		return Kind.RESIN_TREE
	return tree(Species.DEAD_TREE, age)


## Whether a fen candidate `depth` meters under the water line is bog iron.
static func _bog_iron(roll: float, depth: float) -> bool:
	return depth < FEN_IRON_DEPTH and roll < FEN_IRON_CHANCE


## The Jarnfell kind at a spot (see JARN), -1 for none; `dry` is meters above the slag line.
static func _jarn_kind(
	roll: float, variant: float, dry: float, flat: float, wood: float, old_wood: float
) -> int:
	if flat < STEEP:
		return _rock(variant, STEEP_SHARES) if roll < JARN_STEEP_CHANCE else -1
	if roll < JARN_ROCK_CHANCE:
		return _rock(variant, JARN_SHARES)
	roll -= JARN_ROCK_CHANCE
	if roll < JARN_DEAD_CHANCE:
		if wood > JARN_WOOD_FROM and dry > JARN_TREE_DRY and flat > TREE_SLOPE:
			var age := Age.GROWN
			if old_wood > OLD_FROM:
				age = Age.OLD
			elif old_wood < YOUNG_BELOW:
				age = Age.YOUNG
			return tree(Species.DEAD_TREE, age)
		return -1
	roll -= JARN_DEAD_CHANCE
	if roll < JARN_ORE_CHANCE:
		return Kind.ORE_VEIN if dry < JARN_ORE_NEAR else -1
	roll -= JARN_ORE_CHANCE
	if roll < JARN_COAL_CHANCE:
		return Kind.COAL_SEAM
	return -1


## A rock, boulder or outcrop by the variant roll: under shares.x a rock, under shares.y a
## boulder, else an outcrop.
static func _rock(variant: float, shares: Vector2) -> int:
	if variant < shares.x:
		return Kind.ROCK
	return Kind.BOULDER if variant < shares.y else Kind.OUTCROP
