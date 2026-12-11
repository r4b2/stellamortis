class_name PieceKind
extends RefCounted
## Built pieces (M67, docs/STYLE.md budget "building piece"): timber or stone from the realm's
## palette, each the shape of its PieceDef box. `build(rng, palette, lod, id)` takes the piece id
## (PieceDef.IDS member, or `door_leaf`, `forge`, `bed`) bound at registration. Origins match the
## piece frames: floors' top face, walls' foot, roof and stairs' low edge; a door leaf's hinge.

## Ids drawn here, registered as `piece_<id>`; the budget row of each is building_piece except the
## stations (prop_large).
const IDS: Array[String] = [
	"floor_wood",
	"wall_wood",
	"half_wall_wood",
	"roof_wood",
	"door_wood",
	"door_leaf",
	"stairs_wood",
	"beam_wood",
	"fence_wood",
	"torch",
	"floor_stone",
	"wall_stone",
	"half_wall_stone",
	"stairs_stone",
	"forge",
	"bed",
]
const STATIONS: Array[String] = ["forge", "bed"]
## The door opening (m): width and height.
const DOOR := Vector2(1.1, 2.2)
## Where a torch post's flame sits.
const FLAME_AT := Vector3(0.0, 1.45, 0.0)


static func register_all() -> void:
	for id in IDS:
		Generators.register(
			"piece_" + id, "prop_large" if id in STATIONS else "building_piece", build.bind(id)
		)


static func build(rng: RandomNumberGenerator, palette: Palette, lod: int, id: String) -> Array:
	var look := MeshKit.jitter(rng)
	# Half a percent, not PropKit.shape's two: pieces meet at their snaps.
	var stretch := (
		Vector3.ONE + Vector3(rng.randf(), rng.randf(), rng.randf()) * 0.01 - Vector3.ONE * 0.005
	)
	var stone := id.ends_with("_stone")
	var role := &"stone" if stone else &"wood"
	var parts: Array = []
	var add := func(part_role: StringName, size: Vector3, center: Vector3, bevel: float) -> void:
		parts.append(PropKit.box(palette, rng, part_role, size, center, look, lod, bevel))
	match id.trim_suffix("_wood").trim_suffix("_stone"):
		"floor":
			_floor(add, role, stone, lod)
		"wall":
			_wall(add, role, stone, lod, 3.0, rng)
		"half_wall":
			_wall(add, role, stone, lod, 1.5, rng)
		"roof":
			return PropKit.shaped(_roof(palette, rng, look, lod), stretch)
		"door":
			_door_frame(add, lod)
		"door_leaf":
			_door_leaf(add, lod)
		"stairs":
			_stairs(add, role, stone, lod)
		"beam":
			add.call(&"wood", Vector3(0.25, 3.0, 0.25), Vector3(0, 1.5, 0), 0.03)
		"fence":
			_fence(add, lod)
		"torch":
			add.call(&"wood", Vector3(0.14, 1.4, 0.14), Vector3(0, 0.7, 0), 0.01)
			if lod != Budgets.FAR:
				add.call(&"iron", Vector3(0.22, 0.12, 0.22), Vector3(0, 1.36, 0), 0.01)
		"forge":
			_forge(add, lod)
		"bed":
			_bed(add, lod)
	return PropKit.shaped(MeshKit.merge(parts), stretch)


static func _floor(add: Callable, role: StringName, stone: bool, lod: int) -> void:
	if lod == Budgets.FAR:
		add.call(role, Vector3(2, 0.2, 2), Vector3(0, -0.1, 0), 0.03)
		return
	if stone:
		for x: float in [-0.5, 0.5]:
			for z: float in [-0.5, 0.5]:
				add.call(role, Vector3(0.97, 0.2, 0.97), Vector3(x, -0.1, z), 0.05)
		return
	for i in 5:
		add.call(role, Vector3(0.38, 0.12, 2.0), Vector3(-0.8 + i * 0.4, -0.06, 0), 0.03)
	add.call(&"wood", Vector3(2.0, 0.08, 0.16), Vector3(0, -0.16, 0), 0.01)


## Timber: boards along X between two posts. Stone: courses of two blocks split at a seeded place.
static func _wall(
	add: Callable,
	role: StringName,
	stone: bool,
	lod: int,
	height: float,
	rng: RandomNumberGenerator
) -> void:
	if lod == Budgets.FAR:
		add.call(role, Vector3(2, height, 0.2), Vector3(0, height * 0.5, 0), 0.03)
		return
	var rows := int(height / 0.5) if not stone else int(height / 0.75)
	var row := height / rows
	for r in rows:
		var y := (r + 0.5) * row
		if stone:
			var split := rng.randf_range(-0.4, 0.4)
			add.call(
				role,
				Vector3(1.0 + split - 0.02, row - 0.03, 0.2),
				Vector3((split - 1.0) * 0.5, y, 0),
				0.04
			)
			add.call(
				role,
				Vector3(1.0 - split - 0.02, row - 0.03, 0.2),
				Vector3((split + 1.0) * 0.5, y, 0),
				0.04
			)
		else:
			add.call(role, Vector3(1.8, row - 0.02, 0.16), Vector3(0, y, 0), 0.03)
	if not stone:
		for x: float in [-0.92, 0.92]:
			add.call(&"wood", Vector3(0.16, height, 0.2), Vector3(x, height * 0.5, 0), 0.03)


## Shingle rows of thatch on two rafters, rising 45 degrees toward +Z.
static func _roof(palette: Palette, rng: RandomNumberGenerator, look: Vector2, lod: int) -> Array:
	var length := 2.0 * sqrt(2.0)
	var parts: Array = []
	var rows := 4 if lod != Budgets.FAR else 1
	for r in rows:
		var along := length / rows
		var size := Vector3(2.1, 0.08, along + 0.1)
		var at := Vector3(0, -0.04, (r + 0.5) * along)
		parts.append(PropKit.box(palette, rng, &"thatch", size, at, look, lod))
	if lod != Budgets.FAR:
		for x: float in [-0.8, 0.8]:
			parts.append(
				PropKit.box(
					palette,
					rng,
					&"wood",
					Vector3(0.12, 0.12, length),
					Vector3(x, -0.14, length * 0.5),
					look,
					lod
				)
			)
	return _tilted(MeshKit.merge(parts), 45.0)


## The arrays of a ramp laid in its own frame, turned up by `tilt` degrees about X.
static func _tilted(arrays: Array, tilt: float) -> Array:
	var turn := Basis(Vector3.RIGHT, -deg_to_rad(tilt))
	var v: PackedVector3Array = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
	var n: PackedVector3Array = (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate()
	for i in v.size():
		v[i] = turn * v[i]
		n[i] = turn * n[i]
	var out := arrays.duplicate()
	out[Mesh.ARRAY_VERTEX] = v
	out[Mesh.ARRAY_NORMAL] = n
	return out


## Two side panels and a lintel around the opening (the leaf is its own kind).
static func _door_frame(add: Callable, lod: int) -> void:
	var side := (2.0 - DOOR.x) * 0.5
	var top := 3.0 - DOOR.y
	var bevel := 0.03 if lod != Budgets.FAR else 0.0
	for x: float in [-1.0 + side * 0.5, 1.0 - side * 0.5]:
		add.call(&"wood", Vector3(side, 3.0, 0.2), Vector3(x, 1.5, 0), bevel)
	add.call(&"wood", Vector3(DOOR.x, top, 0.22), Vector3(0, DOOR.y + top * 0.5, 0), bevel)


## Three planks and two iron bands, hinged at the origin and spanning +X.
static func _door_leaf(add: Callable, lod: int) -> void:
	var plank := DOOR.x / 3.0
	if lod == Budgets.FAR:
		add.call(
			&"wood", Vector3(DOOR.x, DOOR.y, 0.1), Vector3(DOOR.x * 0.5, DOOR.y * 0.5, 0), 0.03
		)
		return
	for i in 3:
		add.call(
			&"wood",
			Vector3(plank - 0.02, DOOR.y - 0.04, 0.1),
			Vector3((i + 0.5) * plank, DOOR.y * 0.5, 0),
			0.03
		)
	for y: float in [0.5, DOOR.y - 0.5]:
		add.call(&"iron", Vector3(DOOR.x - 0.1, 0.08, 0.12), Vector3(DOOR.x * 0.5, y, 0), 0.0)


## Five steps up 1.5 m over 2 m toward +Z: timber treads on two stringers, or stone blocks.
static func _stairs(add: Callable, role: StringName, stone: bool, lod: int) -> void:
	if lod == Budgets.FAR:
		for i in 3:
			var h := (i + 1) * 0.5
			add.call(role, Vector3(2, h, 0.67), Vector3(0, h * 0.5, (i + 0.5) * 0.667), 0.03)
		return
	for i in 5:
		var top := (i + 1) * 0.3
		var z := (i + 0.5) * 0.4
		if stone:
			add.call(role, Vector3(2, top, 0.4), Vector3(0, top * 0.5, z), 0.04)
		else:
			add.call(role, Vector3(1.9, 0.08, 0.42), Vector3(0, top - 0.04, z), 0.03)
	if not stone and lod == Budgets.FULL:
		for x: float in [-0.95, 0.95]:
			for i in 5:
				var top := (i + 1) * 0.3
				add.call(
					&"wood", Vector3(0.1, top, 0.4), Vector3(x, top * 0.5, (i + 0.5) * 0.4), 0.0
				)


static func _fence(add: Callable, lod: int) -> void:
	for x: float in [-0.95, 0.95]:
		add.call(
			&"wood",
			Vector3(0.12, 1.1, 0.12),
			Vector3(x, 0.55, 0),
			0.01 if lod != Budgets.FAR else 0.0
		)
	for y: float in [0.45, 0.9]:
		add.call(
			&"wood", Vector3(1.8, 0.1, 0.06), Vector3(0, y, 0), 0.01 if lod != Budgets.FAR else 0.0
		)


## A stone hearth with a bed of embers and a hood, and an iron anvil on a block beside it.
static func _forge(add: Callable, lod: int) -> void:
	add.call(&"stone", Vector3(1.2, 0.9, 1.0), Vector3(0.5, 0.45, 0), 0.05)
	add.call(&"ember", Vector3(0.9, 0.06, 0.7), Vector3(0.5, 0.93, 0), 0.0)
	add.call(&"wood", Vector3(0.4, 0.5, 0.4), Vector3(-0.6, 0.25, 0), 0.03)
	add.call(&"iron", Vector3(0.6, 0.16, 0.24), Vector3(-0.6, 0.58, 0), 0.01)
	if lod != Budgets.FAR:
		add.call(&"stone_dark", Vector3(0.9, 0.5, 0.8), Vector3(0.5, 1.75, -0.05), 0.04)
		add.call(&"stone_dark", Vector3(0.3, 0.6, 0.3), Vector3(0.5, 2.3, -0.1), 0.02)


## A timber frame with a hide-covered straw mattress and a headboard at -Z.
static func _bed(add: Callable, lod: int) -> void:
	add.call(&"wood", Vector3(1.0, 0.25, 2.1), Vector3(0, 0.2, 0), 0.03)
	add.call(&"cloth", Vector3(0.9, 0.12, 1.9), Vector3(0, 0.38, 0.05), 0.04)
	if lod != Budgets.FAR:
		add.call(&"wood", Vector3(1.0, 0.7, 0.1), Vector3(0, 0.35, -1.0), 0.03)
		add.call(&"leather", Vector3(0.92, 0.06, 1.1), Vector3(0, 0.46, 0.45), 0.02)
		add.call(&"cloth", Vector3(0.5, 0.1, 0.3), Vector3(0, 0.48, -0.75), 0.03)
