class_name Perks
extends RefCounted
## The perks by id (M57): the file name in res://data/perks/. Saves name perks by id; IDS is the
## order the character panel lists a tree in (append only, so a panel never reshuffles).

const TREES: Array[StringName] = [&"warrior", &"ranger", &"crafter"]

const IDS: Array[StringName] = [
	&"barrow_king",
	&"warrior_edge",
	&"warrior_hide",
	&"warrior_breath",
	&"warrior_lungs",
	&"warrior_honed",
	&"warrior_scarred",
	&"warrior_bulwark",
	&"warrior_parry",
	&"warrior_last",
	&"warrior_answer",
	&"ranger_eye",
	&"ranger_stride",
	&"ranger_lungs",
	&"ranger_frugal",
	&"ranger_draw",
	&"ranger_tumble",
	&"ranger_wind",
	&"ranger_fen",
	&"ranger_light",
	&"ranger_deadeye",
	&"crafter_back",
	&"crafter_hands",
	&"crafter_hide",
	&"crafter_lungs",
	&"crafter_mule",
	&"crafter_axe",
	&"crafter_forge",
	&"crafter_frugal",
	&"crafter_rest",
	&"crafter_packhorse",
	&"barrow_guard",
	&"scrapiron",
	&"bonehide",
	&"feniron",
	&"resinhide",
	&"warrior_sinew",
	&"warrior_weight",
	&"ranger_marsh",
	&"ranger_steady",
	&"crafter_bog",
	&"crafter_load",
	&"forgeplate",
	&"ashcloak",
	&"warrior_anvil",
	&"warrior_bellows",
	&"ranger_ash",
	&"ranger_iron",
	&"crafter_coal",
	&"crafter_smelter",
]

static var _defs := {}


static func by_id(id: StringName) -> Perk:
	# Tests put their own perks in the cache.
	if _defs.has(id) or not IDS.has(id):
		return _defs.get(id)
	_defs[id] = load("res://data/perks/%s.tres" % id) as Perk
	return _defs[id]


## The tree perks of one tree, in IDS order.
static func of_tree(tree: StringName) -> Array[Perk]:
	var found: Array[Perk] = []
	for id in IDS:
		var perk := by_id(id)
		if perk.tree == tree:
			found.append(perk)
	return found
