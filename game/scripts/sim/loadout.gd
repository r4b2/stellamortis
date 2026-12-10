class_name Loadout
extends RefCounted
## What combat needs from an Inventory (M23): six small ints that travel in the rolled back
## state (SimPlayer.GEAR) and the rules that read them. Nothing else about items reaches the
## simulation. Item indices are Items.IDS; 0 is "nothing worn".

## How heavy the worn gear is (M42): the roll and stamina classes. Not Class: that shadows a
## native name.
enum Burden { LIGHT, MEDIUM, HEAVY, OVERLOADED }

var main_hand := 0
var off_hand := 0
var ranged := 0
## Sum of the worn armor pieces' defense, 0 to 255.
var armor := 0
## The Burden of the worn gear (equip_load against Tuning.equip_load_max plus Stats.carry).
var burden := 0
## M52: the worn flask's charges (0 without one).
var flask := 0


static func of(inventory: Inventory, carry := 0.0) -> Loadout:
	var loadout := Loadout.new()
	loadout.main_hand = _worn(inventory, Inventory.Cell.MAIN)
	loadout.off_hand = _worn(inventory, Inventory.Cell.OFF)
	loadout.ranged = _worn(inventory, Inventory.Cell.RANGED)
	var total := 0.0
	for cell: int in [Inventory.Cell.HELM, Inventory.Cell.CHEST, Inventory.Cell.LEGS]:
		var def := Items.def(_worn(inventory, cell))
		total += def.defense if def else 0.0
		total += Upgrades.armor(inventory.at(cell))
	total += armor_attributes(inventory)
	loadout.armor = clampi(roundi(total), 0, 255)
	loadout.burden = burden_of(equip_load(inventory), Tuning.data(), carry)
	var flask := Items.def(_worn(inventory, Inventory.Cell.FLASK))
	loadout.flask = flask.charges if flask else 0
	return loadout


## M51: the ARMOR attributes of everything worn (rolled, or a legendary's), summed.
static func armor_attributes(inventory: Inventory) -> int:
	var total := 0
	for cell in range(Inventory.Cell.MAIN, Inventory.Cell.BOLTS + 1):
		var stack := inventory.at(cell)
		if stack == null:
			continue
		var attributes := stack.attributes()
		for id: StringName in attributes:
			var attribute := Attributes.by_id(id)
			if attribute != null and attribute.stat == AttributeDef.Stat.ARMOR:
				total += attributes[id]
	return total


## The weight of everything worn (the gear cells, bolts by count); the bag weighs nothing.
static func equip_load(inventory: Inventory) -> float:
	var total := 0.0
	for cell in range(Inventory.Cell.MAIN, Inventory.Cell.BOLTS + 1):
		var stack := inventory.at(cell)
		var def := Items.by_id(stack.id) if stack else null
		if def:
			total += def.weight * stack.count
	return total


## The class of a load: a ratio below a limit is the lower class.
static func burden_of(load_value: float, t: Tuning, carry := 0.0) -> int:
	var ratio := load_value / (t.equip_load_max + carry)
	if ratio < t.load_light_ratio:
		return Burden.LIGHT
	if ratio < t.load_medium_ratio:
		return Burden.MEDIUM
	return Burden.HEAVY if ratio < 1.0 else Burden.OVERLOADED


## The item index in a gear cell, 0 when empty.
static func _worn(inventory: Inventory, cell: int) -> int:
	var stack := inventory.at(cell)
	return Items.index(stack.id) if stack else 0


## M49: the longest flinch (AttackDef.flinch of an enemy's hit, seconds) the worn armor shrugs
## off without a stagger.
static func poise(armor_total: int, t: Tuning) -> float:
	return armor_total * t.armor_poise


## Multiplier on the damage of the attack or bolt of a weapon (main hand or crossbow).
static func damage_scale(item_index: int) -> float:
	var def := Items.def(item_index)
	return def.damage if def else Tuning.data().unarmed_damage


## Type to share of a hit with this weapon: its damage_types when set, else `base`.
static func shares(base: Dictionary[int, float], weapon_index: int) -> Dictionary[int, float]:
	var def := Items.def(weapon_index)
	return def.damage_types if def and not def.damage_types.is_empty() else base


## A hit split by type: amount times each share.
static func split(amount: float, by: Dictionary[int, float]) -> Dictionary[int, float]:
	var parts: Dictionary[int, float] = {}
	for type: int in by:
		parts[type] = amount * by[type]
	return parts


## A player attack's damage by type with this weapon (its scale and its types).
static func parts(def: AttackDef, weapon_index: int) -> Dictionary[int, float]:
	return split(def.damage * damage_scale(weapon_index), shares(def.shares(), weapon_index))


## What a typed hit deals to an enemy kind, before its guard and riposte.
static func damage_dealt(parts_of: Dictionary[int, float], kind: int) -> float:
	var total := 0.0
	for type: int in parts_of:
		total += parts_of[type] * Combat.resist(kind, type)
	return total


## A typed hit's damage after armor, before a block: the all-type armor comes off each part by
## its share of the hit, the worn resistance of its type too; no part drops under a quarter.
static func damage_taken(
	parts_of: Dictionary[int, float], armor_value: int, worn: Dictionary[int, float] = {}
) -> float:
	var total := 0.0
	for amount: float in parts_of.values():
		total += amount
	if total <= 0.0:
		return 0.0
	var left := 0.0
	for type: int in parts_of:
		var amount := parts_of[type]
		var off: float = armor_value * amount / total + worn.get(type, 0.0)
		left += maxf(amount - off, amount * 0.25)
	return left


## The share of a hit a block stops with this off hand item (a shield adds its defense, and
## `upgraded` the block of its upgrade levels, Stats.block).
static func block_share(off_hand_index: int, upgraded := 0.0) -> float:
	var t := Tuning.data()
	var def := Items.def(off_hand_index)
	var bonus := def.defense if def and def.kind == ItemDef.Kind.SHIELD else 0.0
	return clampf(t.block_reduction + bonus + upgraded, 0.0, maxf(t.block_cap, t.block_reduction))
