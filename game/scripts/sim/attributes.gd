class_name Attributes
extends RefCounted
## The attributes items roll (M51), by id: the file name in res://data/attributes/. Saves and
## deltas name attributes by id, so the order of IDS only decides the roll's candidate order
## (keep it, or seeded rolls change).

const IDS: Array[StringName] = [
	&"damage",
	&"damage_slash",
	&"damage_blunt",
	&"damage_pierce",
	&"damage_fire",
	&"damage_frost",
	&"damage_spirit",
	&"armor",
	&"resist_slash",
	&"resist_blunt",
	&"resist_pierce",
	&"resist_fire",
	&"resist_frost",
	&"resist_poison",
	&"resist_spirit",
	&"stamina_cost",
	&"move_speed",
	&"health",
	&"life_on_hit",
	&"stamina_regen",
	&"last_stand",
	&"max_stamina",
	&"roll_cost",
	&"carry",
	&"melee_damage",
	&"ranged_damage",
	&"parry_window",
	&"gather",
	&"parry_damage",
	&"flask_speed",
	&"second_wind",
]

## The most attributes one item holds (a legendary's fixed ones included).
const MAX := 4

static var _defs := {}


static func by_id(id: StringName) -> AttributeDef:
	if not IDS.has(id):
		return null
	if not _defs.has(id):
		_defs[id] = load("res://data/attributes/%s.tres" % id) as AttributeDef
	return _defs[id]


## How many attributes an item of this rarity rolls (0 for legendaries and out of range).
static func count(rarity: int) -> int:
	var counts := Tuning.data().rarity_attributes
	return counts[rarity] if rarity >= 0 and rarity < counts.size() else 0


## The attributes an item of `def` rolls at `rarity`: distinct ones by weight among those its
## kind may carry, each with a value in the rarity's range. Pure: the same rng gives the same.
static func roll(
	def: ItemDef, rarity: int, rng: RandomNumberGenerator
) -> Dictionary[StringName, int]:
	var result: Dictionary[StringName, int] = {}
	if def == null or not def.rolls():
		return result
	var pool := _pool(def, result)
	for i in mini(count(rarity), pool.size()):
		_pick(pool, rarity, rng, result)
	return result


## M59: `attrs` with the attribute `replaced` rolled anew: a pick by weight among those the item
## may carry and does not hold besides it (it may come again), the value in the rarity's range.
## Unchanged when the item does not hold it or does not roll.
static func reroll(
	def: ItemDef,
	rarity: int,
	attrs: Dictionary[StringName, int],
	replaced: StringName,
	rng: RandomNumberGenerator
) -> Dictionary[StringName, int]:
	var result: Dictionary[StringName, int] = attrs.duplicate()
	if def == null or not def.rolls() or not attrs.has(replaced):
		return result
	result.erase(replaced)
	var pool := _pool(def, result)
	if not pool.is_empty():
		_pick(pool, rarity, rng, result)
	return result


## The attributes an item of `def` may roll that `held` does not have, in IDS order.
static func _pool(def: ItemDef, held: Dictionary[StringName, int]) -> Array[AttributeDef]:
	var pool: Array[AttributeDef] = []
	for id in IDS:
		var attribute := by_id(id)
		if not attribute.legendary and attribute.kinds.has(def.kind) and not held.has(id):
			pool.append(attribute)
	return pool


## One pick by weight from `pool` into `result` (taken out of the pool).
static func _pick(
	pool: Array[AttributeDef],
	rarity: int,
	rng: RandomNumberGenerator,
	result: Dictionary[StringName, int]
) -> void:
	var total := 0
	for attribute in pool:
		total += maxi(attribute.weight, 1)
	var pick := rng.randi_range(0, total - 1)
	for attribute in pool:
		pick -= maxi(attribute.weight, 1)
		if pick < 0:
			result[attribute.id] = rng.randi_range(attribute.low[rarity], attribute.high[rarity])
			pool.erase(attribute)
			return


## What a file or a delta may say an item of `def` at `rarity` carries: known attributes its
## kind can roll, values clamped to the rarity's range, at most the rarity's count. Anything else
## is dropped; nothing throws (the server trusts character files, PLAN §4.8).
static func clean(def: ItemDef, rarity: int, raw: Variant) -> Dictionary[StringName, int]:
	var result: Dictionary[StringName, int] = {}
	if def == null or not def.rolls() or not raw is Dictionary:
		return result
	for key: Variant in raw:
		if result.size() >= count(rarity):
			break
		var value: Variant = (raw as Dictionary)[key]
		if not (key is String or key is StringName) or not (value is int or value is float):
			continue
		if not is_finite(float(value)):
			continue
		var attribute := by_id(StringName(key))
		if attribute == null or attribute.legendary or not attribute.kinds.has(def.kind):
			continue
		var number := clampf(float(value), attribute.low[rarity], attribute.high[rarity])
		result[attribute.id] = roundi(number)
	return result
