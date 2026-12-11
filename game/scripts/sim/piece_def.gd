class_name PieceDef
extends Resource
## One kind of built piece (M67): its box (collision and the overlap test), its snap points, what
## it costs and what E does on it. Files live in res://data/pieces/<id>.tres; IDS is the order of
## the piece wheel and the index pieces are sent and saved by (append only).

const IDS: Array[StringName] = [
	&"floor_wood",
	&"wall_wood",
	&"half_wall_wood",
	&"roof_wood",
	&"door_wood",
	&"stairs_wood",
	&"beam_wood",
	&"fence_wood",
	&"torch",
	&"floor_stone",
	&"wall_stone",
	&"half_wall_stone",
	&"stairs_stone",
	&"workbench",
	&"forge",
	&"chest",
	&"bed",
]

static var _defs := {}

@export var id: StringName = &""
@export var title := ""
## Generator id of its look (Generators), drawn at the piece's origin.
@export var look := ""
## The box: its size, its middle in the tilted frame and the tilt (degrees the box rises toward
## +Z about the piece's X axis: roof and stairs are ramps).
@export var size := Vector3.ONE
@export var center := Vector3.ZERO
@export var tilt := 0.0
## Where other pieces meet this one, in its frame.
@export var snaps := PackedVector3Array()
## Item id to count, taken from the bag on placing and given back on removal.
@export var cost: Dictionary[StringName, int] = {}
## Hit points (nothing hits pieces before M72's raids).
@export var health := 100.0
## What E does: &"" nothing, a Recipe.STATIONS member (a station), &"door", &"bed", &"chest".
@export var use: StringName = &""


static func by_id(piece_id: StringName) -> PieceDef:
	if not IDS.has(piece_id):
		return null
	if not _defs.has(piece_id):
		_defs[piece_id] = load("res://data/pieces/%s.tres" % piece_id) as PieceDef
	return _defs[piece_id]


## The def at an IDS index, null outside.
static func at(index: int) -> PieceDef:
	return by_id(IDS[index]) if index >= 0 and index < IDS.size() else null


## The box in the piece's frame (its basis carries the tilt).
func box_frame() -> Transform3D:
	var turn := Basis(Vector3.RIGHT, -deg_to_rad(tilt))
	return Transform3D(turn, turn * center)
