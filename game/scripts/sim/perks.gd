class_name Perks
extends RefCounted
## The perks by id (M57): the file name in res://data/perks/. Saves name perks by id; IDS is the
## order the character panel lists a tree in (append only, so a panel never reshuffles).

const TREES: Array[StringName] = [&"warrior", &"ranger", &"crafter"]

const IDS: Array[StringName] = [
	&"barrow_king",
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
