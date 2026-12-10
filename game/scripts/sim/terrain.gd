class_name Terrain
extends RefCounted
## The ground of a generated realm (M20): a pure function of (realm, world seed, direction), the
## only source of height. Server collision and client meshes both come from here, so heights are
## quantized and nothing touches the scene tree (safe on a worker thread: every call builds its
## own FastNoiseLite instances, nothing is shared).
##
## Cube sphere: 6 faces, each a grid of grid_cells() cells per side, cut into chunks of
## CHUNK_CELLS cells. A vertex is named by integers (face, i, j); its cube point is built from
## exact integer ratios, so two chunks, or two faces, that share a vertex build the identical
## Vector3 and with it the identical height and position.
##
## Vertex positions are relative to the realm center (put the chunk body at realm.center).
## Triangles wind clockwise seen from outside (Godot's front face).

const CHUNK_CELLS := 32
## Meters per cell at the center of a cube face (cells shrink toward the corners).
const CELL := 2.0
## Heights snap to this step, meters.
const QUANTUM := 0.01
const SAMPLES := 10000
## Water (M45) never reaches the ground within this many meters of the arrival, nor the boss
## disc: the water line stays DRY_MARGIN under the lowest of them.
const ARRIVAL_DRY := 30.0
const DRY_MARGIN := 0.5
## Face frames (normal, u axis, v axis) with u x v = normal.
const FACES := [
	[Vector3.RIGHT, Vector3.UP, Vector3.BACK],
	[Vector3.LEFT, Vector3.BACK, Vector3.UP],
	[Vector3.UP, Vector3.BACK, Vector3.RIGHT],
	[Vector3.DOWN, Vector3.RIGHT, Vector3.BACK],
	[Vector3.BACK, Vector3.RIGHT, Vector3.UP],
	[Vector3.FORWARD, Vector3.UP, Vector3.RIGHT],
]


## The noise layers of one realm under one seed.
class Field:
	extends RefCounted
	var realm: RealmDef
	var moor: FastNoiseLite
	var hills: FastNoiseLite
	var ridges: FastNoiseLite
	var mask: FastNoiseLite
	## The flat ground around the boss site (null in the raw field BossSite itself judges).
	var site: BossSite
	var _water := NAN

	func _init(for_realm: RealmDef, world_seed: int, flatten := true) -> void:
		realm = for_realm
		if flatten:
			site = BossSite.at(for_realm, world_seed)
		var base := hash(Vector2i(world_seed, for_realm.seed_salt))
		moor = _noise(base + 1, for_realm.moor_wavelength, 3)
		hills = _noise(base + 2, for_realm.hill_wavelength, 3)
		ridges = _noise(base + 3, for_realm.ridge_wavelength, 1)
		mask = _noise(base + 4, for_realm.ridge_mask_wavelength, 2)

	static func _noise(noise_seed: int, wavelength: float, octaves: int) -> FastNoiseLite:
		var n := FastNoiseLite.new()
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.seed = noise_seed
		n.frequency = 1.0 / wavelength
		n.fractal_type = FastNoiseLite.FRACTAL_FBM if octaves > 1 else FastNoiseLite.FRACTAL_NONE
		n.fractal_octaves = octaves
		return n

	## Height above the sea-level sphere in meters, quantized: the noise, flattened around the
	## boss site.
	func height(direction: Vector3) -> float:
		var h := _noise_height(direction)
		if site != null and site.near(direction, BossSite.FLAT + BossSite.BLEND):
			h = site.shape(direction, h)
		return roundi(h / QUANTUM) * QUANTUM

	## The ground without the site, quantized.
	func raw_height(direction: Vector3) -> float:
		return roundi(_noise_height(direction) / QUANTUM) * QUANTUM

	func _noise_height(direction: Vector3) -> float:
		var p := direction * realm.radius
		var h := moor.get_noise_3d(p.x, p.y, p.z) * realm.moor_height
		h += hills.get_noise_3d(p.x, p.y, p.z) * realm.hill_height
		var ridge := 1.0 - absf(ridges.get_noise_3d(p.x, p.y, p.z))
		var where := smoothstep(0.05, 0.4, mask.get_noise_3d(p.x, p.y, p.z))
		h += ridge * ridge * where * realm.ridge_height
		if realm.water_floor > 0.0:
			h = _wet(direction, h)
		return h

	## M60: a wet realm's ground, shallow under its water and dry at its arrival.
	func _wet(direction: Vector3, h: float) -> float:
		var floor_at := realm.water_level - realm.water_floor
		# A soft floor: deeper ground is squeezed into the last quarter of the depth.
		var soft := floor_at + realm.water_floor * 0.25
		if h < soft:
			h = soft - realm.water_floor * 0.25 * (1.0 - exp((h - soft) / realm.water_floor))
		var meters := direction.angle_to(realm.arrival.normalized()) * realm.radius
		var rise := (
			1.0 - smoothstep(RealmDef.DRY_RADIUS, RealmDef.DRY_RADIUS + RealmDef.DRY_BLEND, meters)
		)
		return maxf(h, lerpf(h, realm.water_level + realm.dry_rise, rise))

	## Realm-relative surface point.
	func surface(direction: Vector3) -> Vector3:
		return direction * (realm.radius + height(direction))

	## Height of the water surface above the sea-level sphere (M45): the realm's water_level,
	## kept under the ground around the arrival and the boss disc whatever the seed. Water
	## stands wherever the ground is lower. Not for the raw field (it has no site).
	func water_line() -> float:
		if is_nan(_water):
			var lowest := site.level if site != null else INF
			var arrival := realm.arrival.normalized()
			var axis := Vector3.UP if absf(arrival.y) < 0.9 else Vector3.RIGHT
			var east := arrival.cross(axis).normalized()
			var north := arrival.cross(east)
			lowest = minf(lowest, height(arrival))
			for ring: float in [ARRIVAL_DRY * 0.5, ARRIVAL_DRY]:
				for k in 8:
					var turn := TAU * k / 8.0
					var out := (east * cos(turn) + north * sin(turn)) * ring / realm.radius
					lowest = minf(lowest, height((arrival + out).normalized()))
			_water = minf(realm.water_level, lowest - DRY_MARGIN)
		return _water

	## Meters of water over the ground (0 on dry ground).
	func water_depth(direction: Vector3) -> float:
		return maxf(water_line() - height(direction), 0.0)


## Cells along one cube face edge: enough that the center cells are at most CELL wide, a whole
## number of chunks.
static func grid_cells(realm: RealmDef) -> int:
	return ceili(2.0 * realm.radius / (CELL * CHUNK_CELLS)) * CHUNK_CELLS


static func chunks_per_face(realm: RealmDef) -> int:
	return grid_cells(realm) / CHUNK_CELLS


## The unit direction of grid vertex (face, i, j), i and j in 0..cells. Only exact integer ratios
## and one normalize, so every caller gets the same bits.
static func vertex_direction(face: int, i: float, j: float, cells: int) -> Vector3:
	var frame: Array = FACES[face]
	var u := (2.0 * i - cells) / float(cells)
	var v := (2.0 * j - cells) / float(cells)
	var cube: Vector3 = frame[0] + frame[1] * u + frame[2] * v
	return cube.normalized()


static func height(realm: RealmDef, world_seed: int, direction: Vector3) -> float:
	return Field.new(realm, world_seed).height(direction)


## Height of the water surface above the sea-level sphere (M45, see Field.water_line).
static func water_line(realm: RealmDef, world_seed: int) -> float:
	return Field.new(realm, world_seed).water_line()


## Meters of water over the ground at a direction, 0 on dry ground. Pure; the sim does not call
## it yet (M60 will).
static func water_depth(realm: RealmDef, world_seed: int, direction: Vector3) -> float:
	return Field.new(realm, world_seed).water_depth(direction)


static func is_water(realm: RealmDef, world_seed: int, direction: Vector3) -> bool:
	return water_depth(realm, world_seed, direction) > 0.0


## World-space surface point.
static func surface(realm: RealmDef, world_seed: int, direction: Vector3) -> Vector3:
	return realm.center + Field.new(realm, world_seed).surface(direction)


## Surface normal (unit, pointing out) from points a meter either side along the tangents.
static func normal(realm: RealmDef, world_seed: int, direction: Vector3) -> Vector3:
	return _normal(Field.new(realm, world_seed), direction)


static func _normal(field: Field, direction: Vector3) -> Vector3:
	var axis := Vector3.UP if absf(direction.y) < 0.9 else Vector3.RIGHT
	var tangent := direction.cross(axis).normalized()
	var bitangent := direction.cross(tangent)
	var step := 1.0 / field.realm.radius
	var du := (
		field.surface((direction + tangent * step).normalized())
		- field.surface((direction - tangent * step).normalized())
	)
	var dv := (
		field.surface((direction + bitangent * step).normalized())
		- field.surface((direction - bitangent * step).normalized())
	)
	var n := du.cross(dv).normalized()
	return n if n.dot(direction) > 0.0 else -n


## The grid of surface points of chunk (face, x, y), realm-relative, row by row (b * side + a,
## side = CHUNK_CELLS + 1 + 2 * margin). A margin of 1 adds the ring of points of the neighbours
## around it (views take their normals from it).
static func chunk_points(
	realm: RealmDef, world_seed: int, face: int, x: int, y: int, margin := 0
) -> PackedVector3Array:
	return grid_points(
		realm,
		world_seed,
		face,
		grid_cells(realm),
		Vector2i(x * CHUNK_CELLS, y * CHUNK_CELLS),
		CHUNK_CELLS,
		margin
	)


## The surface points of a span x span block of cells of a face cut into cells x cells, from grid
## vertex first, row by row, with margin extra rings (the coarse far shell uses a coarser grid
## than the chunks).
static func grid_points(
	realm: RealmDef, world_seed: int, face: int, cells: int, first: Vector2i, span: int, margin := 0
) -> PackedVector3Array:
	var field := Field.new(realm, world_seed)
	var side := span + 1 + 2 * margin
	var points := PackedVector3Array()
	points.resize(side * side)
	for b in side:
		for a in side:
			var direction := vertex_direction(
				face, first.x + a - margin, first.y + b - margin, cells
			)
			points[b * side + a] = field.surface(direction)
	return points


## Collision triangles of chunk (face, x, y), realm-relative. No scene tree access.
static func chunk_arrays(
	realm: RealmDef, world_seed: int, face: int, x: int, y: int
) -> PackedVector3Array:
	var side := CHUNK_CELLS + 1
	var points := chunk_points(realm, world_seed, face, x, y)
	var tris := PackedVector3Array()
	tris.resize(CHUNK_CELLS * CHUNK_CELLS * 6)
	var n := 0
	for b in CHUNK_CELLS:
		for a in CHUNK_CELLS:
			var p00 := points[b * side + a]
			var p10 := points[b * side + a + 1]
			var p01 := points[(b + 1) * side + a]
			var p11 := points[(b + 1) * side + a + 1]
			tris[n] = p00
			tris[n + 1] = p01
			tris[n + 2] = p10
			tris[n + 3] = p10
			tris[n + 4] = p01
			tris[n + 5] = p11
			n += 6
	return tris


## n fixed unit directions from an integer generator (no trig, same on every platform).
static func sample_directions(count: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var s := 12345
	while out.size() < count:
		var c := Vector3.ZERO
		for axis in 3:
			s = (s * 1103515245 + 12345) & 0x7fffffff
			c[axis] = float(s) / 1073741824.0 - 1.0
		if c.length_squared() > 0.01:
			out.append(c.normalized())
	return out


## A fingerprint of the ground: the heights (whole centimeters) at SAMPLES fixed directions.
static func fingerprint(realm: RealmDef, world_seed: int) -> int:
	var field := Field.new(realm, world_seed)
	var h := 1469598103934665603
	for d in sample_directions(SAMPLES):
		h = (h ^ roundi(field.height(d) * 100.0)) * 1099511628211
	return h


## The chunk (face, x, y) holding a unit direction: the inverse of vertex_direction. A direction
## exactly on a face edge or chunk border goes to either neighbour.
static func chunk_at(realm: RealmDef, direction: Vector3) -> Vector3i:
	var a := direction.abs()
	var axis := 0 if a.x >= a.y and a.x >= a.z else (1 if a.y >= a.z else 2)
	var face := axis * 2 + (1 if direction[axis] < 0.0 else 0)
	var frame: Array = FACES[face]
	var cube := direction / a[axis]
	var cells := grid_cells(realm)
	var last := chunks_per_face(realm) - 1
	var x := floori((cube.dot(frame[1]) + 1.0) * 0.5 * cells / CHUNK_CELLS)
	var y := floori((cube.dot(frame[2]) + 1.0) * 0.5 * cells / CHUNK_CELLS)
	return Vector3i(face, clampi(x, 0, last), clampi(y, 0, last))
