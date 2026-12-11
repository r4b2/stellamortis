class_name Recipe
extends Resource
## One thing a station makes (M58): its inputs (taken from the bag), its output and the world flag
## it waits for. Files live in res://data/recipes/<id>.tres; IDS is the order a station panel
## lists them in (append only).

## The stations, by Layout.station_post index.
const STATIONS: Array[StringName] = [&"workbench", &"smithy"]
## Meters from a station a player may craft at (the server allows Crafting.REACH_SLACK more).
const REACH := 3.0

const IDS: Array[StringName] = [
	&"shield_wood",
	&"crossbow",
	&"bolts",
	&"pickaxe_iron",
	&"hood_hide",
	&"jerkin_hide",
	&"leggings_hide",
	&"iron_scrap",
	&"sword",
	&"axe_iron",
	&"shield_iron",
	&"helm_scrap",
	&"chest_scrap",
	&"legs_scrap",
	&"rune_stone",
	&"rune_fire",
	&"helm_fen",
	&"chest_fen",
	&"legs_fen",
	&"hood_resin",
	&"jerkin_resin",
	&"leggings_resin",
	&"pickaxe_fen",
	&"helm_forge",
	&"chest_forge",
	&"legs_forge",
	&"hood_ash",
	&"jerkin_ash",
	&"leggings_ash",
]

static var _defs := {}

@export var id: StringName = &""
## Recipe.STATIONS member.
@export var station: StringName = &""
## Item id to count.
@export var inputs: Dictionary[StringName, int] = {}
@export var output: StringName = &""
@export var count := 1
## A world flag (World.flags) that must be set first; empty for none.
@export var needs_flag: StringName = &""


static func by_id(recipe_id: StringName) -> Recipe:
	if not IDS.has(recipe_id):
		return null
	if not _defs.has(recipe_id):
		_defs[recipe_id] = load("res://data/recipes/%s.tres" % recipe_id) as Recipe
	return _defs[recipe_id]


## The recipes of a station, in IDS order.
static func of_station(station_id: StringName) -> Array[Recipe]:
	var out: Array[Recipe] = []
	for recipe_id in IDS:
		var recipe := by_id(recipe_id)
		if recipe.station == station_id:
			out.append(recipe)
	return out


## What of the inputs an inventory lacks: item id to the count missing (empty: it has them all).
func missing(inventory: Inventory) -> Dictionary:
	var out := {}
	for item: StringName in inputs:
		var short := inputs[item] - inventory.count_of(item)
		if short > 0:
			out[item] = short
	return out
