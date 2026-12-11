class_name ResourceNodes
extends RefCounted
## Trees and rocks as resource nodes (M58). A node is a Scatter point: its key is the chunk key
## (Vector4i realm index, face, x, y, as TerrainChunks has it) and its index in that chunk's
## Scatter.points list, which is the seed's order. The world keeps only the diff from the seed: a
## felled (or mined) node and the world second it fell (Gathering). Pure, no scene tree.

## Ages of a tree kind (Scatter.Age order) to their NodeDef ids.
const TREE_DEFS: Array[StringName] = [&"tree_young", &"tree_grown", &"tree_old"]

static var _defs := {}


## The NodeDef of a Scatter kind, null for a kind that gives nothing (stones, mounds, shrines).
static func def_of(kind: int) -> NodeDef:
	var id := &""
	if kind < Scatter.Kind.ROCK:
		id = TREE_DEFS[kind % 3]
	elif kind == Scatter.Kind.ROCK:
		id = &"rock"
	elif kind == Scatter.Kind.BOULDER:
		id = &"boulder"
	elif kind == Scatter.Kind.OUTCROP:
		id = &"outcrop"
	elif kind == Scatter.Kind.RESIN_TREE:
		id = &"resin_tree"
	elif kind == Scatter.Kind.BOG_IRON:
		id = &"bog_iron"
	elif kind == Scatter.Kind.ORE_VEIN:
		id = &"ore_vein"
	elif kind == Scatter.Kind.COAL_SEAM:
		id = &"coal_seam"
	else:
		return null
	if not _defs.has(id):
		_defs[id] = load("res://data/nodes/%s.tres" % id) as NodeDef
	return _defs[id]


## The size factor of a point (TerrainView and ScatterShape scale it the same way).
static func scale_of(point: Scatter.Point) -> float:
	return 0.8 + 0.5 * point.size


## Tool hits a point takes before it falls.
static func health_of(point: Scatter.Point) -> float:
	var def := def_of(point.kind)
	return def.health * scale_of(point) if def != null else 0.0


## What a felled point drops: item id to count (a bigger one gives more).
static func drops_of(point: Scatter.Point) -> Dictionary:
	var out := {}
	var def := def_of(point.kind)
	if def != null:
		for id: StringName in def.drops:
			out[id] = maxi(1, roundi(def.drops[id] * scale_of(point)))
	return out


## What one swing of an item does to a point: the hit points it takes off, 0 when the item is
## no tool for it or too weak (it bounces). `gather` is Stats.gather.
static func hit_of(point: Scatter.Point, item: ItemDef, gather: float) -> float:
	var def := def_of(point.kind)
	if def == null or item == null or item.tool != def.tool or item.tool_tier < def.tier:
		return 0.0
	return maxf(item.damage, 0.1) * gather


## The point of a swing: the nearest gatherable point of `points` (realm relative, chunk key ->
## Array[Scatter.Point]) inside the swing's arc, skipping felled ones; `origin` is realm relative
## too. Returns [key, index] or [].
static func struck(
	points: Dictionary,
	felled: Dictionary,
	origin: Vector3,
	forward: Vector3,
	up: Vector3,
	reach: float,
	arc_degrees: float
) -> Array:
	var best := []
	var best_distance := INF
	for key: Vector4i in points:
		var gone: Dictionary = felled.get(key, {})
		var list: Array = points[key]
		for index in list.size():
			var point: Scatter.Point = list[index]
			if gone.has(index) or def_of(point.kind) == null:
				continue
			var at := point.position + point.up * 1.0
			var distance := origin.distance_to(at)
			if distance > reach + point.body + 2.0 or distance >= best_distance:
				continue
			if Combat.in_arc(origin, forward, up, reach, arc_degrees, at, point.body):
				best = [key, index]
				best_distance = distance
	return best


## The diff as a JSON-friendly list: [realm, face, x, y, index, world second] per felled node.
static func to_list(felled: Dictionary) -> Array:
	var out := []
	for key: Vector4i in felled:
		for index: int in felled[key]:
			out.append([key.x, key.y, key.z, key.w, index, felled[key][index]])
	return out


## The diff out of a saved or sent list, whatever it holds (bad rows are left out).
static func from_list(saved: Variant) -> Dictionary:
	var out := {}
	if not saved is Array:
		return out
	for row: Variant in saved:
		if not row is Array or (row as Array).size() != 6:
			continue
		var ok := true
		for value: Variant in row:
			ok = ok and (value is int or value is float)
		if not ok:
			continue
		var key := Vector4i(int(row[0]), int(row[1]), int(row[2]), int(row[3]))
		if not out.has(key):
			out[key] = {}
		(out[key] as Dictionary)[int(row[4])] = float(row[5])
	return out
