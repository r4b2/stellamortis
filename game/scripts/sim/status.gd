class_name Status
extends RefCounted
## Status buildup (M50): bleed, burn, frostbite and poison. Every body (SimPlayer, Enemy) has
## two rolled back PackedInt32Arrays of COUNT: `status_meter` (buildup, 0 to FULL) and
## `status_left` (ticks the effect still runs). Hits add points to a meter (AttackDef.buildup,
## ItemDef.buildup, times the body's resistance); at FULL it empties and its effect starts. A
## meter decays while its effect does not run, and builds nothing while it does. Everything is
## ints and fixed amounts per tick, so a resimulated tick deals the same.
##
## Bleed: a burst of a share of max health at the trigger (capped). Burn and poison: damage
## every Tuning.status_period. Frostbite: slower walking and stamina regain, more damage taken.

## Append only: data (AttackDef.buildup, ItemDef.buildup and status_resist, EnemyDef
## status_resist) keys on the index.
enum Kind { BLEED, BURN, FROST, POISON }

const COUNT := 4
## A full meter. Meters travel as varuints (Wire.Statuses): 1 byte up to 127, 2 above. The scale
## is fine enough that a decay of whole points per tick drains slowly (Tuning.status_decay).
const FULL := 1000
const NAMES: Array[StringName] = [&"bleed", &"burn", &"frost", &"poison"]


## Empty meters or ticks for a new body.
static func fresh() -> PackedInt32Array:
	var values := PackedInt32Array()
	values.resize(COUNT)
	return values


static func clear(meters: PackedInt32Array, left: PackedInt32Array) -> void:
	meters.fill(0)
	left.fill(0)


## Whether any meter or effect is non-zero.
static func any(meters: PackedInt32Array, left: PackedInt32Array) -> bool:
	for i in COUNT:
		if meters[i] != 0 or left[i] != 0:
			return true
	return false


## Adds points (rounded) to a meter; at FULL it empties and the effect starts. Nothing builds
## while the effect runs. True on a trigger.
static func build(
	meters: PackedInt32Array, left: PackedInt32Array, kind: int, points: float
) -> bool:
	if left[kind] > 0:
		return false
	meters[kind] = mini(FULL, meters[kind] + maxi(0, roundi(points)))
	if meters[kind] < FULL:
		return false
	meters[kind] = 0
	left[kind] = ticks_of(kind, Tuning.data())
	return true


## How many ticks an effect runs.
static func ticks_of(kind: int, t: Tuning) -> int:
	match kind:
		Kind.BLEED:
			return maxi(1, Combat.ticks(t.bleed_time))
		Kind.BURN:
			return Combat.ticks(t.burn_time)
		Kind.FROST:
			return Combat.ticks(t.frost_time)
	return Combat.ticks(t.poison_time)


## One tick: effects count down (burn and poison deal their damage every status_period), meters
## without an effect decay. Returns the damage of the tick.
static func tick(meters: PackedInt32Array, left: PackedInt32Array, t: Tuning) -> float:
	var period := maxi(1, Combat.ticks(t.status_period))
	var damage := 0.0
	for kind in COUNT:
		if left[kind] > 0:
			left[kind] -= 1
			if left[kind] % period == 0:
				if kind == Kind.BURN:
					damage += t.burn_damage
				elif kind == Kind.POISON:
					damage += t.poison_damage
		elif meters[kind] > 0:
			meters[kind] = maxi(0, meters[kind] - t.status_decay)
	return damage


## Bleed's burst on a body of this max health.
static func burst(max_health: float, t: Tuning) -> float:
	return minf(max_health * t.bleed_share, t.bleed_cap)


## Frostbite's multipliers (1.0 without it).
static func move_scale(left: PackedInt32Array, t: Tuning) -> float:
	return t.frost_move if left[Kind.FROST] > 0 else 1.0


## A player's walking multiplier: the worn gear's (Stats.move) and frostbite's.
static func walk_scale(p: SimPlayer, t: Tuning) -> float:
	return p.stats.move * move_scale(p.status_left, t) * Mire.scale(p, t)


static func regen_scale(left: PackedInt32Array, t: Tuning) -> float:
	return t.frost_regen if left[Kind.FROST] > 0 else 1.0


static func taken_scale(left: PackedInt32Array, t: Tuning) -> float:
	return t.frost_taken if left[Kind.FROST] > 0 else 1.0


## The buildup of a hit with an attack (null for a bolt) and a weapon item (Items index): the
## attack's plus the item's, by kind.
static func buildup(def: AttackDef, item_index: int) -> Dictionary[int, float]:
	var sum: Dictionary[int, float] = {}
	if def:
		sum.merge(def.buildup)
	var item := Items.def(item_index)
	if item:
		for kind: int in item.buildup:
			sum[kind] = sum.get(kind, 0.0) + item.buildup[kind]
	return sum


## A player takes buildup (scale: what a block lets through), times its worn resistance.
static func hit_player(p: SimPlayer, points: Dictionary[int, float], scale := 1.0) -> void:
	if scale <= 0.0 or Downed.fallen(p):
		return
	var t := Tuning.data()
	for kind: int in points:
		var amount: float = points[kind] * scale * p.stats.status_resist.get(kind, 1.0)
		if build(p.status_meter, p.status_left, kind, amount):
			_note(p.peer_id, -1, kind)
			if kind == Kind.BLEED:
				_hurt_player(p, burst(p.max_health(), t))


## An enemy takes buildup from a hit that dealt damage, times its kind's resistance (0: immune).
static func hit_enemy(e: Enemy, points: Dictionary[int, float], damage: float) -> void:
	if damage <= 0.0 or not e.alive():
		return
	var t := Tuning.data()
	for kind: int in points:
		var amount: float = points[kind] * e.def.status_resist.get(kind, 1.0)
		if build(e.status_meter, e.status_left, kind, amount):
			_note(0, e.index, kind)
			if kind == Kind.BLEED:
				_hurt_enemy(e, burst(e.max_health, t))


## A standing player's statuses run one tick (SimPlayer.step).
static func tick_player(p: SimPlayer, t: Tuning) -> void:
	if Downed.fallen(p):
		return
	var damage := tick(p.status_meter, p.status_left, t)
	if damage > 0.0 and _hurt_player(p, damage) and EventLog.server:
		var what := "death" if p.action == SimPlayer.Action.DEAD else "downed"
		EventLog.note(what, {"who": p.peer_id, "attack": "status", "enemy": -1})


## A living enemy's statuses run one tick (Enemy._rollback_tick).
static func tick_enemy(e: Enemy, t: Tuning) -> void:
	var damage := tick(e.status_meter, e.status_left, t)
	if damage > 0.0 and _hurt_enemy(e, damage) and EventLog.server:
		EventLog.note("kill", {"by": 0, "enemy": e.index, "kind": Combat.ENEMY_KINDS[e.kind]})


## Damage outside a hit; true when it felled (Downed.fall: DOWNED or DEAD).
static func _hurt_player(p: SimPlayer, damage: float) -> bool:
	p.health -= damage
	if p.health > 0.0 or Downed.fallen(p):
		return false
	Downed.fall(p)
	return Downed.fallen(p)


static func _hurt_enemy(e: Enemy, damage: float) -> bool:
	e.health -= damage
	if e.health > 0.0:
		return false
	e.health = 0.0
	e._set_action(Enemy.Action.DOWN)
	return true


static func _note(peer: int, enemy: int, kind: int) -> void:
	if EventLog.server:
		EventLog.note("status", {"who": peer, "enemy": enemy, "status": NAMES[kind]})
