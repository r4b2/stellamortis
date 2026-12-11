class_name SetDef
extends Resource
## A gear set (M57): items name it by ItemDef.set_id; wearing `pieces` of them grants its perks.
## Files live in res://data/sets/, the id is the file name.

const IDS: Array[StringName] = [
	&"barrow_king",
	&"barrow_guard",
	&"scrapiron",
	&"bonehide",
	&"feniron",
	&"resinhide",
	&"forgeplate",
	&"ashcloak",
]

static var _defs := {}

@export var id: StringName = &""
@export var title := ""
## Worn pieces needed for the perks.
@export var pieces := 2
@export var perks: Array[StringName] = []


static func by_id(set_id: StringName) -> SetDef:
	if not IDS.has(set_id):
		return null
	if not _defs.has(set_id):
		_defs[set_id] = load("res://data/sets/%s.tres" % set_id) as SetDef
	return _defs[set_id]
