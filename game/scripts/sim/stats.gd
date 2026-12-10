class_name Stats
extends RefCounted
## What the worn gear does to a player's combat beyond the rolled back ints of Loadout (M51): the
## worn ItemDef.resist and every attribute, summed; since M57 also the perks of the trees, of worn
## items (ItemDef.perks) and of complete sets (SetDef), through the same attribute switch. Not
## rolled back and not synced: the server puts it on its SimPlayer after every rollback step
## (Inventories), the owning client computes the same from its inventory copy (GameClient), so
## both predict with one number. The defaults change nothing (tests that step a bare SimPlayer
## keep their numbers).

## The least share of a stamina spend that stamina cost attributes leave.
const STAMINA_FLOOR := 0.5

## Damage multipliers and flat points by type added to each hit: `melee` from the main hand and
## everything worn but the ranged cell (set 1), `ranged` from the ranged cell and the same rest
## (set 2: bolts, and since M47 any weapon swung from the second set).
var melee_scale := 1.0
var ranged_scale := 1.0
var melee_added: Dictionary[int, float] = {}
var ranged_added: Dictionary[int, float] = {}
## Flat damage off hits of a type (ItemDef.resist and RESIST attributes).
var resist: Dictionary[int, float] = {}
## Buildup multiplier per status (Status.Kind, M50): 1 minus the worn ItemDef.status_resist,
## never under 0; 1.0 when absent.
var status_resist: Dictionary[int, float] = {}
## Multiplier on every stamina spend (never under STAMINA_FLOOR).
var stamina_cost := 1.0
## Multiplier on walking and sprinting.
var move := 1.0
## Flat bonus to max health.
var health := 0.0
## Share of the damage dealt that heals (legendary).
var life_on_hit := 0.0
## Multiplier on stamina regeneration (legendary).
var regen := 1.0
## Extra damage share under Tuning.last_stand_health of max health (legendary).
var last_stand := 0.0
## M57 (perks): flat max stamina, multiplier on the roll's stamina, flat equip load max,
## multiplier on the parry window, multiplier on gathering (M58), and the perks' flags
## (Perk.FLAGS) by name.
var stamina := 0.0
var roll_cost := 1.0
var carry := 0.0
var parry_window := 1.0
var gather := 1.0
var flags: Dictionary[StringName, bool] = {}
## M53: the Items indices of the throwables on the hotbar (Inventory.BELT), what Throws.start
## lets go.
var throwables := PackedInt32Array()
## M53: the Items index of the worn ammunition (Cell.BOLTS, PlayerBolts.shoot), the extra damage
## share on a parried enemy, the drink speed multiplier and the second wind's health share (0:
## none).
var ammo := 0
var parry_damage := 0.0
var flask_speed := 1.0
var second_wind := 0.0
## M59: the block share a worn shield's upgrade levels add (Loadout.block_share).
var block := 0.0


## Whether a perk flag is on.
func has(flag: StringName) -> bool:
	return flags.has(flag)


## The stats of what an inventory wears (its gear cells) and of the tree perks taken.
static func of(inventory: Inventory, perks: Array[StringName] = []) -> Stats:
	var stats := Stats.new()
	var sums := {}
	var granted: Array[StringName] = perks.duplicate()
	for cell in range(Inventory.Cell.MAIN, Inventory.Cell.BOLTS + 1):
		var stack := inventory.at(cell)
		var def := Items.by_id(stack.id) if stack else null
		if def == null:
			continue
		for type: int in def.resist:
			stats.resist[type] = stats.resist.get(type, 0.0) + def.resist[type]
		for kind: int in def.status_resist:
			stats.status_resist[kind] = stats.status_resist.get(kind, 1.0) - def.status_resist[kind]
		var for_melee := cell != Inventory.Cell.RANGED
		var for_ranged := cell != Inventory.Cell.MAIN
		var attributes := stack.attributes()
		for id: StringName in attributes:
			stats._apply(sums, id, attributes[id], for_melee, for_ranged)
		# M59: a weapon's upgrade levels count like a damage attribute of its cell.
		stats._apply(sums, &"damage", Upgrades.damage(stack), for_melee, for_ranged)
		stats.block += Upgrades.block(stack)
		granted.append_array(def.perks)
	var worn := sets(inventory)
	for set_id: StringName in worn:
		var gear_set := SetDef.by_id(set_id)
		if worn[set_id] >= gear_set.pieces:
			granted.append_array(gear_set.perks)
	for perk_id in granted:
		var perk := Perks.by_id(perk_id)
		if perk == null:
			continue
		for id: StringName in perk.attributes:
			stats._apply(sums, id, perk.attributes[id], true, true)
		for flag in perk.flags:
			stats.flags[flag] = true
	for kind: int in stats.status_resist:
		stats.status_resist[kind] = maxf(0.0, stats.status_resist[kind])
	stats.melee_scale = 1.0 + _pct(sums, &"melee")
	stats.ranged_scale = 1.0 + _pct(sums, &"ranged")
	stats.stamina_cost = maxf(STAMINA_FLOOR, 1.0 - _pct(sums, AttributeDef.Stat.STAMINA_COST))
	stats.move = 1.0 + _pct(sums, AttributeDef.Stat.MOVE_SPEED)
	stats.regen = 1.0 + _pct(sums, AttributeDef.Stat.STAMINA_REGEN)
	stats.roll_cost = maxf(STAMINA_FLOOR, 1.0 - _pct(sums, AttributeDef.Stat.ROLL_COST))
	stats.parry_window = 1.0 + _pct(sums, AttributeDef.Stat.PARRY_WINDOW)
	stats.gather = 1.0 + _pct(sums, AttributeDef.Stat.GATHER)
	stats.parry_damage = _pct(sums, AttributeDef.Stat.PARRY_DAMAGE)
	stats.flask_speed = 1.0 + _pct(sums, AttributeDef.Stat.FLASK_SPEED)
	stats.second_wind = minf(1.0, _pct(sums, AttributeDef.Stat.SECOND_WIND))
	var ammo := inventory.at(Inventory.Cell.BOLTS)
	stats.ammo = Items.index(ammo.id) if ammo else 0
	for cell in Inventory.BELT:
		var stack := inventory.at(cell)
		var def := Items.by_id(stack.id) if stack else null
		if def != null and def.kind == ItemDef.Kind.THROWABLE:
			stats.throwables.append(Items.index(stack.id))
	return stats


## Worn pieces per set id (ItemDef.set_id of the gear cells).
static func sets(inventory: Inventory) -> Dictionary[StringName, int]:
	var counts: Dictionary[StringName, int] = {}
	for cell in range(Inventory.Cell.MAIN, Inventory.Cell.BOLTS + 1):
		var stack := inventory.at(cell)
		var def := Items.by_id(stack.id) if stack else null
		if def != null and SetDef.by_id(def.set_id) != null:
			counts[def.set_id] = counts.get(def.set_id, 0) + 1
	return counts


## One attribute's value into the stats: flat ones at once, percents summed in `sums` by stat
## (damage by set: &"melee", &"ranged").
func _apply(sums: Dictionary, id: StringName, value: int, melee: bool, ranged: bool) -> void:
	var attribute := Attributes.by_id(id)
	if attribute == null:
		return
	match attribute.stat:
		AttributeDef.Stat.DAMAGE:
			sums[&"melee"] = sums.get(&"melee", 0) + (value if melee else 0)
			sums[&"ranged"] = sums.get(&"ranged", 0) + (value if ranged else 0)
		AttributeDef.Stat.MELEE_DAMAGE:
			sums[&"melee"] = sums.get(&"melee", 0) + value
		AttributeDef.Stat.RANGED_DAMAGE:
			sums[&"ranged"] = sums.get(&"ranged", 0) + value
		AttributeDef.Stat.TYPE_DAMAGE:
			if melee:
				_add(melee_added, attribute.type, value)
			if ranged:
				_add(ranged_added, attribute.type, value)
		AttributeDef.Stat.RESIST:
			_add(resist, attribute.type, value)
		AttributeDef.Stat.HEALTH:
			health += value
		AttributeDef.Stat.LIFE_ON_HIT:
			life_on_hit += value / 100.0
		AttributeDef.Stat.LAST_STAND:
			last_stand += value / 100.0
		AttributeDef.Stat.MAX_STAMINA:
			stamina += value
		AttributeDef.Stat.CARRY:
			carry += value
		AttributeDef.Stat.ARMOR:
			pass  # Into the rolled back armor int (Loadout.of), from gear only.
		_:
			sums[attribute.stat] = sums.get(attribute.stat, 0) + value


## A hit by type with these stats: `ranged` picks the ranged cell's weapon attributes over the
## main hand's (true for bolts and for set 2's swings), `low` adds the last stand.
func boost(parts: Dictionary[int, float], ranged: bool, low := false) -> Dictionary[int, float]:
	var scale := (ranged_scale if ranged else melee_scale) + (last_stand if low else 0.0)
	var added := ranged_added if ranged else melee_added
	var result: Dictionary[int, float] = {}
	for type: int in parts:
		result[type] = parts[type] * scale
	for type: int in added:
		result[type] = result.get(type, 0.0) + added[type]
	return result


static func _pct(sums: Dictionary, key: Variant) -> float:
	return sums.get(key, 0) / 100.0


static func _add(sums: Dictionary[int, float], type: int, value: float) -> void:
	if type >= 0:
		sums[type] = sums.get(type, 0.0) + value
