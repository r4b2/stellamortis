class_name Stats
extends RefCounted
## What the worn gear does to a player's combat beyond the rolled back ints of Loadout (M51): the
## worn ItemDef.resist and every attribute, summed. M57 adds levels, perks and sets to `of`. Not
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


## The stats of what an inventory wears (its gear cells).
static func of(inventory: Inventory) -> Stats:
	var stats := Stats.new()
	var melee_pct := 0
	var ranged_pct := 0
	var cost_pct := 0
	var move_pct := 0
	var regen_pct := 0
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
			var attribute := Attributes.by_id(id)
			if attribute == null:
				continue
			var value: int = attributes[id]
			match attribute.stat:
				AttributeDef.Stat.DAMAGE:
					melee_pct += value if for_melee else 0
					ranged_pct += value if for_ranged else 0
				AttributeDef.Stat.TYPE_DAMAGE:
					if for_melee:
						_add(stats.melee_added, attribute.type, value)
					if for_ranged:
						_add(stats.ranged_added, attribute.type, value)
				AttributeDef.Stat.RESIST:
					_add(stats.resist, attribute.type, value)
				AttributeDef.Stat.STAMINA_COST:
					cost_pct += value
				AttributeDef.Stat.MOVE_SPEED:
					move_pct += value
				AttributeDef.Stat.HEALTH:
					stats.health += value
				AttributeDef.Stat.LIFE_ON_HIT:
					stats.life_on_hit += value / 100.0
				AttributeDef.Stat.STAMINA_REGEN:
					regen_pct += value
				AttributeDef.Stat.LAST_STAND:
					stats.last_stand += value / 100.0
				# ARMOR goes into the rolled back armor int (Loadout.of).
	for kind: int in stats.status_resist:
		stats.status_resist[kind] = maxf(0.0, stats.status_resist[kind])
	stats.melee_scale = 1.0 + melee_pct / 100.0
	stats.ranged_scale = 1.0 + ranged_pct / 100.0
	stats.stamina_cost = maxf(STAMINA_FLOOR, 1.0 - cost_pct / 100.0)
	stats.move = 1.0 + move_pct / 100.0
	stats.regen = 1.0 + regen_pct / 100.0
	return stats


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


static func _add(sums: Dictionary[int, float], type: int, value: float) -> void:
	if type >= 0:
		sums[type] = sums.get(type, 0.0) + value
