class_name Items
extends RefCounted
## The item kinds by index, like Combat.ENEMY_KINDS: the index is what travels in rolled back
## state (SimPlayer.main_hand and friends), 0 is "none". APPEND ONLY: a reorder changes the wire
## meaning, which is a protocol bump. The id is the file name in res://data/items/.

const IDS: Array[StringName] = [
	&"",
	&"sword",
	&"axe_bronze",
	&"sword_runed",
	&"shield_wood",
	&"shield_iron",
	&"crossbow",
	&"crossbow_ash",
	&"helm_leather",
	&"chest_chain",
	&"legs_barrow",
	&"ring_ember",
	&"charm_bone",
	&"bolt",
	&"hide",
	&"iron_scrap",
	&"bone",
	&"ember",
	&"bandage",
	&"greatsword",
	&"mace_iron",
	&"spear_ash",
	&"daggers_seax",
	&"bow_yew",
	&"gravebinder",
	&"barrow_kings_ring",
	&"wardens_mail",
	&"flask",
	&"wood",
	&"stone",
	&"iron_ore",
	&"axe_iron",
	&"pickaxe_iron",
	&"helm_scrap",
	&"chest_scrap",
	&"legs_scrap",
	&"hood_hide",
	&"jerkin_hide",
	&"leggings_hide",
	&"pot_fire",
	&"flask_frost",
	&"jar_poison",
	&"stone_noise",
	&"bolt_fire",
	&"bolt_frost",
	&"bolt_barbed",
	&"bolt_heavy",
	&"salve",
	&"warm_draught",
	&"antidote",
	&"charm_wind",
	&"ring_second_wind",
	&"charm_quick_draught",
	&"ring_riposte",
	&"rune_dust",
	&"rune_chisel",
	&"rune_fire",
	&"rune_frost",
	&"rune_spirit",
	&"rune_stone",
	&"rune_wind",
	&"resin",
	&"bog_iron",
	&"helm_fen",
	&"chest_fen",
	&"legs_fen",
	&"hood_resin",
	&"jerkin_resin",
	&"leggings_resin",
	&"black_iron",
	&"coal",
	&"pickaxe_fen",
	&"helm_forge",
	&"chest_forge",
	&"legs_forge",
	&"hood_ash",
	&"jerkin_ash",
	&"leggings_ash",
	&"meat_raw",
]

static var _defs := {}


static func has(id: StringName) -> bool:
	return id != &"" and IDS.has(id)


## The definition of an id, null for "" and ids that are not in IDS.
static func by_id(id: StringName) -> ItemDef:
	if not has(id):
		return null
	if not _defs.has(id):
		_defs[id] = load("res://data/items/%s.tres" % id) as ItemDef
	return _defs[id]


## The index of an id in IDS, 0 (none) for unknown ones.
static func index(id: StringName) -> int:
	return maxi(0, IDS.find(id))


## The definition behind an index, null for 0 and out of range.
static func def(item_index: int) -> ItemDef:
	if item_index <= 0 or item_index >= IDS.size():
		return null
	return by_id(IDS[item_index])
