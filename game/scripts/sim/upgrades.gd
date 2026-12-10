class_name Upgrades
extends RefCounted
## Upgrade levels, sockets and runes of an item instance (M59), pure rules: what may be
## upgraded or socketed, what a level costs and gives, what a rune adds, what salvage returns.
## Smithing (server) applies them; Stats, Loadout and the views read them. Nothing here is rolled
## back: the bonuses reach combat through Stats and the armor int, like an attribute.

## The most sockets an instance has.
const MAX_SOCKETS := 2
## The rare tool that keeps a rune whole when it comes out of its socket (kept, not spent).
const CHISEL := &"rune_chisel"
## What a salvaged rune leaves.
const DUST := &"rune_dust"


## Whether instances of this item have upgrade levels (it names the first level's materials).
static func upgradable(def: ItemDef) -> bool:
	return def != null and def.stack == 1 and not def.upgrade.is_empty()


## Whether instances of this item have sockets: weapons, shields, ranged weapons and armor.
static func socketable(def: ItemDef) -> bool:
	return def != null and def.stack == 1 and def.kind <= ItemDef.Kind.ARMOR


static func is_rune(def: ItemDef) -> bool:
	return def != null and def.kind == ItemDef.Kind.RUNE


## The materials that raise an item from `level` to the next: the first level's, times the
## level reached.
static func cost(def: ItemDef, level: int) -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	if def != null:
		for item: StringName in def.upgrade:
			out[item] = def.upgrade[item] * (level + 1)
	return out


## What of `needs` (item id to count) the bag lacks: id to the count missing.
static func missing(needs: Dictionary[StringName, int], inventory: Inventory) -> Dictionary:
	var out := {}
	for item: StringName in needs:
		var short := needs[item] - inventory.count_of(item)
		if short > 0:
			out[item] = short
	return out


## A station's level: 1, plus one for every boss fallen (World.flags), until M67 builds them.
static func station_level(flags: Array[StringName]) -> int:
	return 1 + flags.size()


## The highest level the smithy raises an item to now.
static func cap(flags: Array[StringName]) -> int:
	var t := Tuning.data()
	return mini(t.upgrade_max, t.upgrade_per_station * station_level(flags))


## Percent more damage a weapon's levels give its set (0 for anything else).
static func damage(stack: Inventory.Stack) -> int:
	var def := Items.by_id(stack.id) if stack else null
	if def == null or not (def.kind == ItemDef.Kind.WEAPON or def.kind == ItemDef.Kind.RANGED):
		return 0
	return Tuning.data().upgrade_damage * stack.level


## Armor an armor piece's levels add to the worn total (0 for anything else).
static func armor(stack: Inventory.Stack) -> float:
	var def := Items.by_id(stack.id) if stack else null
	if def == null or def.kind != ItemDef.Kind.ARMOR:
		return 0.0
	return def.defense * Tuning.data().upgrade_armor * stack.level


## Block share a shield's levels add (0 for anything else).
static func block(stack: Inventory.Stack) -> float:
	var def := Items.by_id(stack.id) if stack else null
	if def == null or def.kind != ItemDef.Kind.SHIELD:
		return 0.0
	return Tuning.data().upgrade_block * stack.level


## The sockets a new instance of `def` at `rarity` gets (0 for items without sockets).
static func roll_sockets(def: ItemDef, rarity: int, rng: RandomNumberGenerator) -> int:
	var t := Tuning.data()
	if not socketable(def) or rarity < 0 or rarity >= t.socket_low.size():
		return 0
	var low := t.socket_low[rarity]
	var high := maxi(low, t.socket_high[rarity])
	return clampi(rng.randi_range(low, high), 0, MAX_SOCKETS)


## The attributes a rune adds in the socket of an item of `def`: its weapon side in weapons and
## ranged weapons, its armor side in armor and shields.
static func rune_effect(rune_id: StringName, def: ItemDef) -> Dictionary[StringName, int]:
	var rune := Items.by_id(rune_id)
	if not is_rune(rune) or def == null:
		return {}
	if def.kind == ItemDef.Kind.WEAPON or def.kind == ItemDef.Kind.RANGED:
		return rune.rune_weapon
	return rune.rune_armor


## What breaking an instance gives back: a share of its materials (the recipe that makes it, or
## twice its first upgrade level's when none does) and of the upgrade materials spent on it, at
## least one of each, plus rune dust for every socketed rune.
static func salvage(stack: Inventory.Stack) -> Dictionary[StringName, int]:
	var t := Tuning.data()
	var def := Items.by_id(stack.id) if stack else null
	var out: Dictionary[StringName, int] = {}
	if def == null:
		return out
	var total := {}
	var recipe := recipe_of(def.id)
	if recipe != null:
		for item: StringName in recipe.inputs:
			total[item] = total.get(item, 0) + recipe.inputs[item]
	else:
		for item: StringName in def.upgrade:
			total[item] = total.get(item, 0) + def.upgrade[item] * 2
	for level in stack.level:
		var spent := cost(def, level)
		for item: StringName in spent:
			total[item] = total.get(item, 0) + spent[item]
	for item: StringName in total:
		out[item] = maxi(1, floori(total[item] * t.salvage_share))
	if not stack.runes.is_empty():
		out[DUST] = out.get(DUST, 0) + t.salvage_dust * stack.runes.size()
	return out


## The recipe whose output is this item, null for none.
static func recipe_of(item_id: StringName) -> Recipe:
	for id in Recipe.IDS:
		var recipe := Recipe.by_id(id)
		if recipe.output == item_id:
			return recipe
	return null
