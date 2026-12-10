class_name BotItems
extends RefCounted
## What a bot takes from its bag (M53; the bandage for low health is BotBrain._eat_bandage): a
## cure for a running status and the pot to throw, through the same intents and input a person's
## keys send. BotBrain keeps one for its throw and cure state.

## The Items index of the throwable picked for the next press (BotBrain.fill sends it).
var throw_item := 0
var _throw_until := 0.0
var _next_throw := 0.0
var _next_cure := 0.0


## A pot at a group (skill.throw_group foes within its burst of the target, none still rising:
## they take no hit) from a hotbar throwable that hurts; it holds the aim on the target until the
## release.
func throws(brain: BotBrain, view: BotBrain.Seen, now: float, foe: BotBrain.Foe) -> bool:
	if now < _throw_until:
		brain._aim = foe.center
		return true
	if not brain.skill.throws or now < _next_throw:
		return false
	var dist := brain._flat(foe.pos - brain.me.global_position).length()
	var item := throwable(brain.me.stats)
	if item == 0 or dist > 16.0 or foe.action == Enemy.Action.RISE:
		return false
	var burst := Combat.attack(Items.def(item).throw_attack).burst
	var group := 0
	for other in view.foes:
		var hurt := other.action != Enemy.Action.DOWN and other.action != Enemy.Action.RISE
		if hurt and other.pos.distance_to(foe.pos) <= burst + 1.0:
			group += 1
	if group < brain.skill.throw_group:
		return false
	throw_item = item
	brain._aim = foe.center
	brain._tap(PlayerControls.Buttons.THROW, now)
	_next_throw = now + brain.skill.throw_rest
	_throw_until = now + Tuning.data().throw_time
	return true


## A running status with a cure in the bag is cured (at most every 2 s).
func cure_now(brain: BotBrain, now: float) -> void:
	if not brain.skill.cures or now < _next_cure or not brain.cure.is_valid():
		return
	for kind in Status.COUNT:
		if brain.me.status_left[kind] > 0 and brain.cure.call(kind):
			_next_cure = now + 2.0
			return


## M53: uses the first cure for a Status.Kind in the bag; false without one (BotBrain.cure).
static func cure(kind: int, client: GameClient) -> bool:
	for cell in Inventory.BAG_SIZE:
		var stack := client.inventory.at(cell)
		var def := Items.by_id(stack.id) if stack else null
		if def != null and def.cures.has(kind):
			client.send_intent(Net.Op.USE, cell)
			return true
	return false


## M53: the Items index of a hotbar throwable that hurts (not a lure), 0 for none.
static func throwable(stats: Stats) -> int:
	for item in stats.throwables:
		if not Combat.attack(Items.def(item).throw_attack).lure:
			return item
	return 0
