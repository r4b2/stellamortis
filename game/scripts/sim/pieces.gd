class_name Pieces
extends RefCounted
## The built pieces of a world (M67): id to Entry, indexed by cell (CELL m cubes in world space,
## the unit the server streams to clients). Pure: Building (net/building.gd) decides and keeps the
## collision; this holds the registry, the snap and overlap rules and the wire and file forms.

## Edge of a streaming cell (m).
const CELL := 64.0
## Each box is shrunk by this much per side before the overlap test, so pieces that meet at a
## snap (faces touching, walls meeting at a corner) do not count as overlapping.
const SHRINK := 0.12
const MIN_HALF := 0.02
## A snap point of a placed piece counts when it is this close to the aim (m).
const SNAP_RANGE := 1.0
## Pieces whose origin lies this close to the aim are searched for snaps and overlaps (m).
const SEARCH := 6.0
## Ground placement turns in steps of this many degrees.
const GROUND_STEP := 22.5
## from_dict keeps at most this many pieces (a hostile or broken file).
const MAX_PIECES := 20000

## Piece id (counting up, never reused) -> Entry.
var entries := {}
var next_id := 1
## Cell -> {piece id: true}.
var _cells := {}


class Entry:
	extends RefCounted
	## PieceDef.IDS index.
	var def := 0
	var transform := Transform3D.IDENTITY
	var health := 0.0
	## Small saved and sent state: a door's "open", a bed's "owner" (player ID).
	var flags := {}

	func piece() -> PieceDef:
		return PieceDef.at(def)


## Adds a piece (under `id` when given, else the next) and returns its id.
func add(def: int, transform: Transform3D, flags := {}, id := 0) -> int:
	var entry := Entry.new()
	entry.def = def
	entry.transform = transform
	entry.health = PieceDef.at(def).health
	entry.flags = flags
	if id <= 0:
		id = next_id
	next_id = maxi(next_id, id + 1)
	remove(id)
	entries[id] = entry
	var cell := cell_of(transform.origin)
	if not _cells.has(cell):
		_cells[cell] = {}
	_cells[cell][id] = true
	return id


func remove(id: int) -> bool:
	var entry: Entry = entries.get(id)
	if entry == null:
		return false
	var cell := cell_of(entry.transform.origin)
	(_cells[cell] as Dictionary).erase(id)
	if (_cells[cell] as Dictionary).is_empty():
		_cells.erase(cell)
	return entries.erase(id)


func at(id: int) -> Entry:
	return entries.get(id)


func size() -> int:
	return entries.size()


static func cell_of(point: Vector3) -> Vector3i:
	return Vector3i((point / CELL).floor())


## Ids of the pieces in a cell.
func in_cell(cell: Vector3i) -> Array[int]:
	var out: Array[int] = []
	out.assign((_cells.get(cell, {}) as Dictionary).keys())
	return out


## Ids of the pieces whose origin lies within `radius` (at most CELL) of a point.
func near(point: Vector3, radius := SEARCH) -> Array[int]:
	var out: Array[int] = []
	var middle := cell_of(point)
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				for id: int in _cells.get(middle + Vector3i(x, y, z), {}):
					if (entries[id] as Entry).transform.origin.distance_to(point) <= radius:
						out.append(id)
	return out


## The box of a piece placed at `transform`, and its half size shrunk for the overlap test.
static func box_of(def: PieceDef, transform: Transform3D) -> Transform3D:
	return transform * def.box_frame()


static func half_of(def: PieceDef) -> Vector3:
	return (def.size * 0.5 - Vector3.ONE * SHRINK).max(Vector3.ONE * MIN_HALF)


## Whether a piece placed at `transform` would overlap a placed one (but `skip`).
func overlaps(def: PieceDef, transform: Transform3D, skip := -1) -> bool:
	var box := box_of(def, transform)
	var half := half_of(def)
	for id in near(transform.origin, SEARCH + def.size.length()):
		if id == skip:
			continue
		var other: Entry = entries[id]
		var other_def := other.piece()
		if boxes_overlap(box, half, box_of(other_def, other.transform), half_of(other_def)):
			return true
	return false


## Separating axis test of two oriented boxes (orthonormal bases, half sizes).
static func boxes_overlap(a: Transform3D, a_half: Vector3, b: Transform3D, b_half: Vector3) -> bool:
	var axes: Array[Vector3] = [a.basis.x, a.basis.y, a.basis.z, b.basis.x, b.basis.y, b.basis.z]
	for i in 3:
		for j in 3:
			var cross := a.basis[i].cross(b.basis[j])
			if cross.length_squared() > 1e-8:
				axes.append(cross.normalized())
	var between := b.origin - a.origin
	for axis in axes:
		if absf(between.dot(axis)) >= _reach(a, a_half, axis) + _reach(b, b_half, axis):
			return false
	return true


static func _reach(box: Transform3D, half: Vector3, axis: Vector3) -> float:
	return (
		half.x * absf(box.basis.x.dot(axis))
		+ half.y * absf(box.basis.y.dot(axis))
		+ half.z * absf(box.basis.z.dot(axis))
	)


## Whether a point lies inside a box grown by `margin`.
static func box_holds(box: Transform3D, half: Vector3, point: Vector3, margin: float) -> bool:
	var local := box.basis.transposed() * (point - box.origin)
	var grown := half + Vector3.ONE * margin
	return absf(local.x) <= grown.x and absf(local.y) <= grown.y and absf(local.z) <= grown.z


## Where a piece snaps near `aim`: one of its snap points on one of a placed piece's, in that
## piece's frame turned by `turn` quarter turns about its up. Free spots come first, then the
## nearest snap, then the snap point nearest the ghost's own origin (a wall stands on its foot).
## null when no snap point lies within SNAP_RANGE.
func snap(def: PieceDef, aim: Vector3, turn: int) -> Variant:
	var best: Variant = null
	var best_score := INF
	for id in near(aim):
		var other: Entry = entries[id]
		var basis := other.transform.basis * Basis(Vector3.UP, turn * PI * 0.5)
		for theirs in other.piece().snaps:
			var spot := other.transform * theirs
			var distance := spot.distance_to(aim)
			if distance > SNAP_RANGE:
				continue
			for mine in def.snaps:
				var placed := Transform3D(basis, spot - basis * mine)
				var score := distance + 0.1 * mine.length()
				if overlaps(def, placed):
					score += 100.0
				if score < best_score:
					best_score = score
					best = placed
	return best


## A piece standing on the aim point in the local `up`, facing `forward` turned by `steps` of
## GROUND_STEP degrees about up.
static func ground_frame(aim: Vector3, up: Vector3, forward: Vector3, steps: int) -> Transform3D:
	var y := up.normalized()
	var z := (forward - y * forward.dot(y)).normalized()
	if z.length_squared() < 0.5:
		z = y.cross(Vector3.RIGHT).normalized()
	z = z.rotated(y, deg_to_rad(GROUND_STEP * steps))
	return Transform3D(Basis(y.cross(z), y, z), aim)


## A piece as clients get it: [id, def, transform, flags].
func to_net(id: int) -> Array:
	var entry: Entry = entries[id]
	return [id, entry.def, entry.transform, entry.flags]


## Adds or replaces a piece from to_net's form (a client); false when it cannot be read.
func add_net(data: Variant) -> bool:
	if not data is Array or (data as Array).size() != 4:
		return false
	var parts: Array = data
	if not (
		parts[0] is int and parts[1] is int and parts[2] is Transform3D and parts[3] is Dictionary
	):
		return false
	if PieceDef.at(parts[1]) == null:
		return false
	add(parts[1], parts[2], parts[3], parts[0])
	return true


func to_dict() -> Dictionary:
	var saved := {}
	for id: int in entries:
		var entry: Entry = entries[id]
		var t := entry.transform
		saved[id] = {
			"piece": String(PieceDef.IDS[entry.def]),
			"t":
			[
				t.basis.x.x,
				t.basis.x.y,
				t.basis.x.z,
				t.basis.y.x,
				t.basis.y.y,
				t.basis.y.z,
				t.basis.z.x,
				t.basis.z.y,
				t.basis.z.z,
				t.origin.x,
				t.origin.y,
				t.origin.z,
			],
			"health": entry.health,
			"flags": entry.flags,
		}
	return {"next_id": next_id, "entries": saved}


## Reads what to_dict wrote; what cannot be read is skipped and nothing throws.
static func from_dict(data: Variant) -> Pieces:
	var pieces := Pieces.new()
	if not data is Dictionary:
		return pieces
	var saved: Variant = (data as Dictionary).get("entries")
	if saved is Dictionary:
		for key: Variant in saved:
			if pieces.size() >= MAX_PIECES:
				break
			if not (key is int or key is float or String(key).is_valid_int()):
				continue
			var raw: Variant = saved[key]
			if not raw is Dictionary:
				continue
			var def := PieceDef.IDS.find(StringName(str((raw as Dictionary).get("piece", ""))))
			var t: Variant = transform_of((raw as Dictionary).get("t"))
			if def < 0 or t == null:
				continue
			var flags: Variant = (raw as Dictionary).get("flags")
			var id := pieces.add(
				def, t, (flags as Dictionary).duplicate() if flags is Dictionary else {}, int(key)
			)
			var health: Variant = (raw as Dictionary).get("health")
			if (health is int or health is float) and is_finite(float(health)):
				pieces.at(id).health = clampf(float(health), 0.0, PieceDef.at(def).health)
	var next: Variant = (data as Dictionary).get("next_id")
	if next is int or next is float:
		pieces.next_id = maxi(pieces.next_id, int(next))
	return pieces


## A transform from 12 numbers (basis columns, then origin), orthonormalized; null when the
## numbers are not usable.
static func transform_of(data: Variant) -> Variant:
	if not data is Array or (data as Array).size() != 12:
		return null
	var n: Array[float] = []
	for part: Variant in data:
		if not (part is int or part is float) or not is_finite(float(part)):
			return null
		n.append(float(part))
	var basis := Basis(
		Vector3(n[0], n[1], n[2]), Vector3(n[3], n[4], n[5]), Vector3(n[6], n[7], n[8])
	)
	return clean(Transform3D(basis, Vector3(n[9], n[10], n[11])))


## A transform a client sent or a file held as a rigid frame: finite, orthonormal and right
## handed, else null.
static func clean(t: Transform3D) -> Variant:
	if not (
		t.origin.is_finite()
		and t.basis.x.is_finite()
		and t.basis.y.is_finite()
		and t.basis.z.is_finite()
	):
		return null
	if t.basis.determinant() < 0.5:
		return null
	return Transform3D(t.basis.orthonormalized(), t.origin)
