class_name AttributeDef
extends Resource
## One attribute an item can carry (M51): what it changes, how much by rarity and which item
## kinds roll it. Files live in res://data/attributes/, the id is the file name (Attributes).
## Values are integers (percents or flat points), so they survive JSON exactly.

## What an attribute changes (APPEND ONLY: saves name attributes by id, but Stats reads this).
## DAMAGE: percent on every hit. TYPE_DAMAGE: flat points of `type` added to every hit. ARMOR:
## flat armor. RESIST: flat damage off hits of `type`. STAMINA_COST: percent less stamina spent.
## MOVE_SPEED: percent faster walking. HEALTH: flat max health. The last three are legendary
## effects (task 2): percent of damage dealt healed, percent faster stamina regen, percent more
## damage at low health. M57 (perks and sets, never rolled): MAX_STAMINA flat, ROLL_COST percent
## less, CARRY flat equip load max, MELEE_DAMAGE and RANGED_DAMAGE percent on one weapon set,
## PARRY_WINDOW percent longer, GATHER percent faster (read from M58 on). M53 (trinkets, never
## rolled): PARRY_DAMAGE percent more on a parried enemy, FLASK_SPEED percent faster drinks,
## SECOND_WIND percent of max health back once per rest instead of falling.
enum Stat {
	DAMAGE,
	TYPE_DAMAGE,
	ARMOR,
	RESIST,
	STAMINA_COST,
	MOVE_SPEED,
	HEALTH,
	LIFE_ON_HIT,
	STAMINA_REGEN,
	LAST_STAND,
	MAX_STAMINA,
	ROLL_COST,
	CARRY,
	MELEE_DAMAGE,
	RANGED_DAMAGE,
	PARRY_WINDOW,
	GATHER,
	PARRY_DAMAGE,
	FLASK_SPEED,
	SECOND_WIND,
}

@export var id: StringName = &""
## The tooltip row, a format of the value ("+%d%% damage").
@export var title := ""
@export var stat := Stat.DAMAGE
## Combat.DamageType for TYPE_DAMAGE and RESIST, -1 otherwise.
@export var type := -1
## ItemDef.Kind values that can roll it.
@export var kinds: Array[int] = []
## Value range by rarity (common, uncommon, rare, epic); index 0 is unused (commons roll none).
@export var low: Array[int] = [0, 0, 0, 0]
@export var high: Array[int] = [0, 0, 0, 0]
## Relative odds of being picked among the attributes an item can roll.
@export var weight := 10
## Never rolled: only a legendary's fixed attributes name it.
@export var legendary := false
