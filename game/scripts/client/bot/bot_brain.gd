class_name BotBrain
extends RefCounted
## A bot that plays like a person of a skill (M24): it fills PlayerControls where a person's
## input would go, from what a client sees (its own SimPlayer, the players, enemies and drops in
## the world as this client predicts and interpolates them, enemy actions as the telegraph a
## player sees) and nothing else. It never reads server state and calls no sim decision function
## (only pure geometry: Combat.in_arc, Combat.aim_basis, Combat.ray). Every observation (also the
## own health) goes through a delay queue first, so the bot reacts as late as its skill says.
## All randomness comes from the bot's seed; the same observations give the same inputs.
##
## What it does, in this order: dead: nothing; a telegraph it chose to answer: EVADE (a roll, a
## parry or a block, timed from the enemy's windup); a downed ally with no foe within lift_safe:
## LIFT (M56: walks there and holds USE); an enemy it wants within reach of its eyes:
## ENGAGE (melee combos, or draws of the crossbow in the ranged role), or RECOVER when stamina or
## health ran low (backs away, drinks the flask, else eats a bandage); else the BODY run to where
## it died, REST at a lit shrine near when hurt (M52), LOOT, FOLLOW the party, GATHER (M58, goal
## `gather`: fells the nearest tree its tool can, takes the wood to the workbench and makes what
## it can afford there), SMITH (M59, goal `smith`: BotSmith; M67, goal `build`: BotBuild), or TRAVEL
## to the goal.

enum State { TRAVEL, ENGAGE, EVADE, RECOVER, LOOT, BODY, FOLLOW, REST, LIFT, GATHER, SMITH }
enum Evade { NONE, ROLL, PARRY, BLOCK }
enum Slip { NONE, PANIC, INTO, WRONG_WAY }

const TICK := 1.0 / Combat.TICKRATE
## A melee bot takes the crossbow only when the sword's type multiplier is at most this share of
## the bolt's: a bot lands far fewer bolts than blows (M46: a solo expert that switched against
## the Warden's slash 0.75 dealt 800 in 240 s and never won, against a 45 s win with the sword).
const CROSSBOW_WHEN_BLADE_BELOW := 0.5
## M52: with no foe about, under this share of max health, a bot walks to a lit shrine within
## REST_REACH meters and rests there.
const REST_HEALTH := 0.7
const REST_REACH := 30.0
## M58: a gathering bot looks for trees this far, chops this often (s), and makes these recipes
## at the workbench, the first it can afford, before it goes back to the trees.
const GATHER_REACH := 90.0
const CHOP_EVERY := 0.9
const GATHER_RECIPES: Array[StringName] = [&"shield_wood"]

## The bot's state this frame (tests and logs read it), and what it has killed.
var state := State.TRAVEL
var kills := 0
var skill: BotSkill
## camp, boss, roam, dummy or follow.
var goal: StringName = &"camp"
var me: SimPlayer
## Role: the crossbow instead of the sword.
var ranged := false
## Whether it fights with set 2 now (M47: any weapon, the crossbow in the starting kit): the
## role's set, or the other one against a target that resists the role's type
## (BotSkill.reads_types).
var crossbow := false
## Where to walk when it has nowhere known to go (null: it searches).
var goal_point: Variant = null
## Returns where the objects it could take lie (an Array of Vector3), and eats what heals.
var drops: Callable
var heal: Callable
## M53: uses a cure for a Status.Kind from the bag; true when it had one.
var cure: Callable
## M53: its throws and cures.
var items := BotItems.new()
## M52: asks the server to use the shrine of a key (Net.use_shrine).
var rest: Callable
## M58: asks the server to make a recipe (Net.craft), and returns the own inventory copy.
var craft: Callable
## The goal's own work: BotSmith for `smith` (M59), BotBuild for `build` (M67); null for others.
var goal_work: RefCounted
var bag: Callable

var _rng := RandomNumberGenerator.new()
var _queue: Array[Seen] = []
var _last_ready := 0.0
var _last_now := 0.0
var _plans := {}
var _alive := {}
var _target_index := -1
## What this frame wants.
var _wish := Vector3.ZERO
var _look: Variant = null
var _aim: Variant = null
var _held := 0
var _taps := {}
var _bias_yaw := 0.0
var _bias_pitch := 0.0
var _bias_at := 0.0
var _last_out := 0
var _press_log: Array[float] = []
## Combo bookkeeping: links pressed so far, when the next link goes in, when the swing is over.
var _chain_n := 0
var _chain_id: StringName = &"light_1"
var _chain_link_at := INF
var _chain_ends := 0.0
var _rest_until := 0.0
var _recover_until := 0.0
var _armed := true
var _stamina_low := false
var _next_heal := 0.0
var _next_rest := 0.0
var _drawing := false
var _draw_end := 0.0
var _draw_rest := 0.0
var _dead := false
var _death_point := Vector3.ZERO
var _body_until := -1.0
var _search := Vector3.ZERO
var _search_until := -1.0
var _last_foe_at := 0.0
var _sprinting := false
var _following := false
var _loot_at := Vector3.INF
var _loot_since := 0.0
var _ignored: Array[Vector3] = []
var _chop_at := 0.0
var _craft_at := 0.0
## The tree it is felling: [chunk key, index, world position], or [] for none.
var _tree: Array = []
var _tree_until := 0.0


## A brain for a bot client (GameClient with --bot-skill): its skill file, goal and seed, and the
## client's ways to see drops, heal, cure, rest and craft.
static func for_client(client: GameClient) -> BotBrain:
	var skill_file := load("res://data/bots/%s.tres" % client.bot_skill) as BotSkill
	if skill_file == null:
		push_error("No bot skill %s in res://data/bots/" % client.bot_skill)
		client.get_tree().quit(2)
	var brain := BotBrain.new(skill_file, StringName(client.bot_goal), client.bot_seed)
	brain.me = client.me
	brain.drops = client._objects.spots
	brain.heal = func() -> void: _eat_bandage(client)
	brain.cure = func(kind: int) -> bool: return BotItems.cure(kind, client)
	brain.rest = func(key: String) -> void: client.net.use_shrine.rpc_id(1, key)
	brain.craft = func(id: StringName) -> void: client.net.craft.rpc_id(1, String(id))
	var works := {"smith": BotSmith.for_client, "build": BotBuild.for_client}
	brain.goal_work = works[client.bot_goal].call(client) if works.has(client.bot_goal) else null
	brain.bag = func() -> Inventory: return client.inventory
	return brain


## Eats the first bandage in the bag (the bot's answer to low health).
static func _eat_bandage(client: GameClient) -> void:
	for cell in Inventory.BAG_SIZE:
		var stack := client.inventory.at(cell)
		var def := Items.by_id(stack.id) if stack else null
		if def != null and def.kind == ItemDef.Kind.CONSUMABLE and def.heal > 0.0:
			client.send_intent(Net.Op.USE, cell)
			return


func _init(bot_skill: BotSkill, bot_goal: StringName, seed_value: int) -> void:
	skill = bot_skill
	goal = bot_goal
	_rng.seed = seed_value


## Fills the controls for this tick loop; `now` is seconds on any steady clock.
func fill(controls: PlayerControls, now: float) -> void:
	var dt := clampf(now - _last_now, 0.0, 0.25)
	_last_now = now
	_observe(now)
	_wish = Vector3.ZERO
	_look = null
	_aim = null
	_held = 0
	var view := _view(now)
	if view != null:
		_think(view, now, dt)
	controls.weapon = SimPlayer.Weapon.CROSSBOW if crossbow else SimPlayer.Weapon.SWORD
	controls.throw_item = items.throw_item
	_output(controls, now)


# --- Observing ------------------------------------------------------------------------------


## What one frame looked like, and when the brain may act on it.
class Seen:
	extends RefCounted
	var t := 0.0
	var ready := 0.0
	var health := 0.0
	var stamina := 0.0
	var burden := 0
	var action := SimPlayer.Action.NONE
	var foes: Array[Foe] = []
	var drops: Array[Vector3] = []
	var leader: Variant = null
	## M56: the nearest downed ally, null for none.
	var downed: Variant = null


## An enemy as seen: where, what it is doing and the attack it runs (the telegraph).
class Foe:
	extends RefCounted
	var index := 0
	var kind: StringName = &""
	var pos := Vector3.ZERO
	var center := Vector3.ZERO
	var facing := Vector3.FORWARD
	var action := Enemy.Action.IDLE
	var action_time := 0
	var radius := 0.5
	var parried := false
	var swing: AttackDef
	var windup := 0.0


## An answer to one enemy swing: what to press and when (seconds on the brain's clock).
class Plan:
	extends RefCounted
	var kind := Evade.NONE
	var slip := Slip.NONE
	var start := 0.0
	var strike_at := 0.0
	var press_at := 0.0
	var end_at := 0.0
	var fired := false
	var move_until := 0.0
	var roll_dir := Vector3.ZERO
	var side := 1.0


func _observe(now: float) -> void:
	var seen := Seen.new()
	seen.t = now
	var delay := maxf(0.0, _rng.randfn(skill.reaction_ms, skill.reaction_spread_ms)) / 1000.0
	_last_ready = maxf(_last_ready, now + delay)
	seen.ready = _last_ready
	seen.health = me.health
	seen.stamina = me.stamina
	seen.burden = me.burden
	seen.action = me.action
	var tree := me.get_tree()
	for node in tree.get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy.action == Enemy.Action.HIDDEN or enemy.attack >= enemy.def.attacks.size():
			continue
		if enemy.global_position.distance_to(me.global_position) <= skill.sight:
			seen.foes.append(_foe_of(enemy))
	var lowest := 0
	for node in tree.get_nodes_in_group(SimPlayer.GROUP):
		var other := node as SimPlayer
		if other != me and other.action == SimPlayer.Action.DOWNED:
			var far := INF if seen.downed == null else me.global_position.distance_to(seen.downed)
			if me.global_position.distance_to(other.global_position) < far:
				seen.downed = other.global_position
		if other != me and not Downed.fallen(other):
			if seen.leader == null or other.peer_id < lowest:
				lowest = other.peer_id
				seen.leader = other.global_position
	if drops.is_valid():
		seen.drops.assign(drops.call())
	_queue.append(seen)


static func _foe_of(enemy: Enemy) -> Foe:
	var foe := Foe.new()
	foe.index = enemy.index
	foe.kind = Combat.ENEMY_KINDS[enemy.kind]
	foe.pos = enemy.global_position
	foe.center = enemy.center()
	foe.facing = enemy.facing
	foe.action = enemy.action
	foe.action_time = enemy.action_time
	foe.radius = enemy.radius
	foe.parried = enemy.parried
	foe.swing = enemy.attack_def()
	foe.windup = enemy.windup_ticks() * TICK
	return foe


## The newest observation that is old enough, null before the first one is.
func _view(now: float) -> Seen:
	while _queue.size() > 1 and _queue[1].ready <= now:
		_queue.pop_front()
	return _queue[0] if _queue[0].ready <= now else null


## Notes deaths and kills, and makes a plan for every swing that begins.
func _track(view: Seen, now: float) -> void:
	if view.action == SimPlayer.Action.DEAD:
		if not _dead:
			_dead = true
			_death_point = me.global_position
			_plans.clear()
			_chain_n = 0
			_drawing = false
	elif _dead:
		_dead = false
		if _flat(_death_point - me.global_position).length() > 8.0:
			_body_until = now + skill.body_seconds
	for foe in view.foes:
		if foe.action != Enemy.Action.DOWN:
			_alive[foe.index] = true
		elif _alive.erase(foe.index):
			kills += 1
		if foe.action != Enemy.Action.WINDUP:
			continue
		var start := view.t - foe.action_time * TICK
		var plan := _plans.get(foe.index) as Plan
		if plan == null or absf(plan.start - start) > 0.25:
			_plans[foe.index] = _plan(foe, start, now, view.burden)


# --- Answering telegraphs -------------------------------------------------------------------


## Decides how (and whether) to answer a swing, and when to press.
func _plan(foe: Foe, start: float, now: float, burden: int) -> Plan:
	var t := Tuning.data()
	var swing := foe.swing
	var plan := Plan.new()
	plan.start = start
	plan.strike_at = start + foe.windup
	if swing.bolts > 0:
		plan.strike_at += _dist(foe) / swing.bolt_speed
	plan.end_at = plan.strike_at + swing.active + 0.2
	plan.side = 1.0 if _rng.randf() < 0.5 else -1.0
	var window_scale := SimPlayer.iframe_scale_of(t, burden)
	var roll_at := plan.strike_at - (t.roll_iframes_start + t.roll_iframes_end) / 2.0 * window_scale
	roll_at += swing.active / 2.0 - TICK
	if _rng.randf() < skill.mistake_rate:
		plan.slip = _rng.randi_range(1, 3) as Slip
	match plan.slip:
		Slip.PANIC:
			plan.kind = Evade.ROLL
			plan.press_at = roll_at + _rng.randf_range(0.25, 0.5) * plan.side
		Slip.WRONG_WAY:
			plan.kind = Evade.ROLL
			plan.press_at = roll_at + _rng.randfn(0.0, skill.dodge_error_ms) / 1000.0
		Slip.NONE:
			var parry := swing.parryable and swing.bolts == 0
			if parry and _rng.randf() < skill.parry_chance:
				plan.kind = Evade.PARRY
				plan.press_at = plan.strike_at - me.weapon_type().parry_window / 2.0 - TICK
				plan.press_at += _rng.randfn(0.0, skill.parry_error_ms) / 1000.0
			elif burden != Loadout.Burden.OVERLOADED and _rng.randf() < skill.dodge_chance:
				plan.kind = Evade.ROLL
				plan.press_at = roll_at + _rng.randfn(0.0, skill.dodge_error_ms) / 1000.0
			elif _rng.randf() < skill.block_chance:
				plan.kind = Evade.BLOCK
				plan.press_at = plan.strike_at - 0.35
				plan.press_at += _rng.randfn(0.0, skill.block_error_ms) / 1000.0
	# Seen too late to still press in time.
	if plan.kind != Evade.NONE and plan.end_at < now + TICK:
		plan.kind = Evade.NONE
	return plan


## Presses what the plans say now; true while an answer takes over the controls.
func _evade(view: Seen, now: float) -> bool:
	var busy := false
	for index: int in _plans.keys():
		var plan: Plan = _plans[index]
		if now > plan.end_at + 0.5:
			_plans.erase(index)
			continue
		if plan.kind == Evade.ROLL and plan.fired:
			if now < plan.move_until:
				_wish = plan.roll_dir
				busy = true
			continue
		var foe := _foe_at(view, index)
		if plan.kind == Evade.NONE or foe == null or now < plan.press_at or now > plan.end_at:
			continue
		if not plan.fired and not _threat(foe):
			plan.kind = Evade.NONE
			continue
		var to := _flat(foe.pos - me.global_position).normalized()
		plan.fired = true
		_chain_n = 0
		_drawing = false
		if plan.kind == Evade.ROLL:
			plan.roll_dir = to if plan.slip == Slip.WRONG_WAY else _side_step(to, plan.side)
			plan.move_until = now + skill.tap_seconds + TICK
			_tap(PlayerControls.Buttons.ROLL, now)
			_wish = plan.roll_dir
		else:
			_held |= PlayerControls.Buttons.BLOCK
			_look = to
		busy = true
	return busy


## Sideways to the enemy, a little away from it.
func _side_step(to: Vector3, side: float) -> Vector3:
	return (me.up.cross(to) * side * 0.8 - to * 0.4).normalized()


func _foe_at(view: Seen, index: int) -> Foe:
	for foe in view.foes:
		if foe.index == index:
			return foe
	return null


## Whether a swing of this enemy would reach the bot (a little generously).
func _threat(foe: Foe) -> bool:
	var swing := foe.swing
	if swing.bolts > 0:
		return _dist(foe) < 60.0
	if swing.leap > 0.0:
		return _dist(foe) <= swing.leap + swing.reach + 0.5
	var origin := foe.center + foe.facing * swing.offset
	return Combat.in_arc(
		origin,
		foe.facing,
		me.up,
		swing.reach + 0.5,
		swing.arc_degrees,
		me.center(),
		SimPlayer.RADIUS
	)


## Whether an answer is due before a swing of `commit` seconds would be over.
func _attack_blocked(now: float, commit: float) -> bool:
	for index: int in _plans:
		var plan: Plan = _plans[index]
		if plan.kind != Evade.NONE and now < plan.end_at and plan.press_at < now + commit + 0.05:
			return true
	return false


# --- Deciding -------------------------------------------------------------------------------


func _think(view: Seen, now: float, dt: float) -> void:
	_track(view, now)
	if _dead or view.action == SimPlayer.Action.DOWNED:
		return
	_update_bias(now, dt)
	items.cure_now(self, now)
	var foe := _pick(view)
	_arm(foe)
	if foe != null or _any_foe(view):
		_last_foe_at = now
	if _evade(view, now):
		state = State.EVADE
	elif view.downed != null and not _foe_within(view, skill.lift_safe):
		state = State.LIFT
		_lift(view)
	elif foe != null and _counters():
		# M48: a heavy in the guard window after its own block took a hit.
		state = State.ENGAGE
		_look = _flat(foe.pos - me.global_position).normalized()
		_swing(_type().counter, now, PlayerControls.Buttons.HEAVY)
	elif foe != null and items.throws(self, view, now, foe):
		state = State.ENGAGE
	elif foe != null and _recovering(view, now):
		state = State.RECOVER
		_back_away(foe)
	elif foe != null:
		state = State.ENGAGE
		if _type().ranged:
			_shoot(view, now, foe)
		else:
			_melee(view, now, foe)
	else:
		_idle(view, now)


## Without a target: the body run, loot, following, the goal.
func _idle(view: Seen, now: float) -> void:
	var near := _nearest_drop(view, now)
	if _body_until > now:
		state = State.BODY
		if _go(view, _death_point) < 2.5:
			_body_until = -1.0
	elif _rests(view, now):
		state = State.REST
	elif near.is_finite():
		state = State.LOOT
		# A gatherer walks onto its wood (materials come by themselves within Looting.AUTO_REACH).
		if _go(view, near, false) < (0.8 if goal == &"gather" else 1.5):
			_wish = Vector3.ZERO
	elif goal == &"follow" and view.leader != null:
		state = State.FOLLOW
		_follow(view)
	elif goal == &"gather" and craft.is_valid():
		state = State.GATHER
		_gather(view, now)
	elif goal_work != null:
		state = State.SMITH
		goal_work.call(&"step", self, view, now)
	elif goal == &"camp" and kills > 0 and now - _last_foe_at >= skill.camp_quiet:
		state = State.TRAVEL
	elif goal_point != null and _go(view, goal_point) < 3.0:
		state = State.TRAVEL
		_wish = Vector3.ZERO
	else:
		state = State.TRAVEL
		if goal_point == null:
			_wander(now)


## M52: hurt with a lit shrine near: walks there and rests (standing still for the rest).
func _rests(view: Seen, now: float) -> bool:
	if not rest.is_valid() or view.health >= REST_HEALTH * me.max_health():
		return false
	var site := ShrineSite.nearest(me.global_position, REST_REACH)
	var shrines := me.get_tree().get_first_node_in_group(Shrines.GROUP) as Shrines
	if site == null or shrines == null or not shrines.is_lit(site.key()):
		return false
	if _go(view, site.position) > ShrineSite.REACH - 1.0:
		return true
	_wish = Vector3.ZERO
	if now >= _next_rest and Party.player_holds(me):
		_next_rest = now + Shrines.REST_SECONDS + 1.0
		rest.call(site.key())
	return true


## M58: enough wood for a recipe: to the workbench and make it; else fell the nearest tree.
func _gather(view: Seen, now: float) -> void:
	var inventory: Inventory = bag.call()
	for id in GATHER_RECIPES:
		if Recipe.by_id(id).missing(inventory).is_empty():
			var post: Array = Layout.station_post(Recipe.STATIONS.find(Recipe.by_id(id).station))
			if _go(view, post[0]) > Recipe.REACH - 1.0:
				return
			_wish = Vector3.ZERO
			if now >= _craft_at:
				_craft_at = now + 3.0
				craft.call(id)
			return
	if _tree.is_empty() or now >= _tree_until:
		_tree = _nearest_tree()
		_tree_until = now + 5.0
	if _tree.is_empty():
		_wander(now)
		return
	var chunks := me.get_tree().get_first_node_in_group(TerrainChunks.GROUP) as TerrainChunks
	if (chunks.felled.get(_tree[0], {}) as Dictionary).has(_tree[1]):
		_tree = []
		return
	var trunk: Vector3 = _tree[2]
	if _go(view, trunk, false) > 1.9:
		return
	_wish = Vector3.ZERO
	_look = _flat(trunk - me.global_position).normalized()
	if now >= _chop_at and view.action == SimPlayer.Action.NONE:
		_chop_at = now + CHOP_EVERY
		_tap(PlayerControls.Buttons.ATTACK, now)


## The nearest standing tree the main hand's tool fells, from the chunks this client has.
func _nearest_tree() -> Array:
	var tool := Items.def(me.main_hand)
	var chunks := me.get_tree().get_first_node_in_group(TerrainChunks.GROUP) as TerrainChunks
	var realm := Layout.realm_at(me.global_position)
	if tool == null or chunks == null or realm == null:
		return []
	var best := []
	var best_distance := GATHER_REACH
	for key: Vector4i in chunks.points:
		var gone: Dictionary = chunks.felled.get(key, {})
		var list: Array = chunks.points[key]
		for index in list.size():
			var point: Scatter.Point = list[index]
			if gone.has(index) or ResourceNodes.hit_of(point, tool, 1.0) <= 0.0:
				continue
			if not Scatter.is_tree(point.kind):
				continue
			var at := realm.center + point.position
			var distance := at.distance_to(me.global_position)
			if distance < best_distance:
				best = [key, index, at]
				best_distance = distance
	return best


func _follow(view: Seen) -> void:
	var dist := _flat(view.leader - me.global_position).length()
	if dist > skill.follow_far:
		_following = true
	elif dist < skill.follow_near:
		_following = false
	if _following:
		_go(view, view.leader)


## The nearest living enemy the goal wants within notice, with a little loyalty to the last one.
func _pick(view: Seen) -> Foe:
	var best: Foe = null
	var best_distance := skill.notice
	for foe in view.foes:
		if foe.action == Enemy.Action.DOWN or not _wants(foe):
			continue
		var distance := _dist(foe) - (3.0 if foe.index == _target_index else 0.0)
		if distance < best_distance:
			best = foe
			best_distance = distance
	_target_index = best.index if best != null else -1
	return best


## Picks the weapon for the target (the role's without one); a switch drops a draw in progress.
func _arm(foe: Foe) -> void:
	var want := ranged if foe == null else crossbow_against(foe.kind)
	if want != crossbow:
		crossbow = want
		_drawing = false
		_held = 0


## Whether it fights this kind with set 2: its role's set, unless the skill reads types and it
## holds both: a ranged bot takes set 1 when the kind resists set 2's types and not set 1's, a
## melee bot takes set 2 only when set 1 does at most CROSSBOW_WHEN_BLADE_BELOW of it.
func crossbow_against(kind_id: StringName) -> bool:
	if not skill.reads_types or me == null or me.main_hand == 0 or me.ranged == 0:
		return ranged
	var kind := Combat.enemy_kind(kind_id)
	var first := _type_multiplier(me.main_hand, kind)
	var second := _type_multiplier(me.ranged, kind)
	if ranged:
		return not (second < 1.0 and first >= 1.0)
	return first <= second * CROSSBOW_WHEN_BLADE_BELOW


## What a weapon's types multiply its hits on a kind by: bolts for ranged types, the first swing
## for melee ones.
static func _type_multiplier(item: int, kind: int) -> float:
	var type := Combat.weapon_type(item)
	var base := SimPlayer.BOLT_SHARES if type.ranged else Combat.attack(type.light).shares()
	return Loadout.damage_dealt(Loadout.shares(base, item), kind)


## The type of the set it fights with now.
func _type() -> WeaponType:
	return Combat.weapon_type(me.ranged if crossbow else me.main_hand)


func _wants(foe: Foe) -> bool:
	match goal:
		&"dummy":
			return foe.kind == &"dummy"
		&"boss":
			return Combat.enemy_def(Combat.enemy_kind(foe.kind)).is_boss()
	return foe.kind != &"dummy"


## M56: walks to the downed ally and holds USE beside it, still (a step breaks the hold).
func _lift(view: Seen) -> void:
	if _go(view, view.downed) > Tuning.data().revive_range - 0.7:
		return
	_wish = Vector3.ZERO
	_held |= PlayerControls.Buttons.USE


func _foe_within(view: Seen, meters: float) -> bool:
	for foe in view.foes:
		if foe.action != Enemy.Action.DOWN and foe.kind != &"dummy" and _dist(foe) <= meters:
			return true
	return false


func _any_foe(view: Seen) -> bool:
	for foe in view.foes:
		if foe.action != Enemy.Action.DOWN and foe.kind != &"dummy":
			return true
	return false


## Low on stamina or health: back away until it has both again (health only for a while).
func _recovering(view: Seen, now: float) -> bool:
	var t := Tuning.data()
	if view.health < skill.retreat_health * t.max_health:
		if _armed:
			_armed = false
			_recover_until = now + skill.recover_seconds
		if now >= _next_heal:
			_next_heal = now + 2.5
			if me.flask_charges > 0:
				_tap(PlayerControls.Buttons.DRINK, now)
			elif heal.is_valid():
				heal.call()
	else:
		_armed = true
	if view.stamina < skill.stamina_reserve * 0.6:
		_stamina_low = true
	elif view.stamina >= skill.stamina_reserve + skill.recover_margin:
		_stamina_low = false
	return now < _recover_until or _stamina_low or (skill.minds_status and _hurting())


## M50: burning or bleeding.
func _hurting() -> bool:
	return me.status_left[Status.Kind.BURN] > 0 or me.status_left[Status.Kind.BLEED] > 0


func _back_away(foe: Foe) -> void:
	_chain_n = 0
	_drawing = false
	var to := _flat(foe.pos - me.global_position)
	_look = to.normalized()
	if to.length() < skill.ranged_near + 2.0:
		_wish = -to.normalized()


# --- Fighting -------------------------------------------------------------------------------


func _melee(view: Seen, now: float, foe: Foe) -> void:
	var to := _flat(foe.pos - me.global_position)
	var dist := to.length()
	var dir := to / maxf(dist, 0.001)
	_look = dir
	var type := _type()
	var light := Combat.attack(type.light)
	var stand := light.reach * 0.7 + foe.radius
	if dist > stand + 0.3:
		_wish = _clear(dir)
		if dist > 10.0 and _can_sprint(view):
			_held |= PlayerControls.Buttons.SPRINT
	elif dist < stand - 0.8 or (now < _rest_until and dist < stand + 2.0):
		_wish = -dir * 0.6
	if view.action == SimPlayer.Action.STAGGER or view.action == SimPlayer.Action.ROLL:
		_chain_n = 0
	if _chain_n > 0 and now >= _chain_ends:
		_chain_n = 0
		_rest_until = now + (1.0 - skill.aggression) * skill.pause_seconds
	var facing := dir.rotated(me.up, _bias_yaw)
	var reach := Combat.in_arc(
		me.center(), facing, me.up, light.reach, light.arc_degrees, foe.center, foe.radius
	)
	# A parry's riposte, or a broken foe (M49): no rest before the punish.
	var riposte := (
		(skill.uses_riposte and foe.action == Enemy.Action.STAGGER and foe.parried)
		or foe.action == Enemy.Action.BROKEN
	)
	var into := _plan_slip(foe) == Slip.INTO
	if not reach or view.stamina <= skill.stamina_reserve * 0.6:
		return
	if _chain_n == 0 and _wants_skill(view, foe, now):
		_swing(type.skill, now, PlayerControls.Buttons.SKILL)
	elif _chain_n > 0:
		if now >= _chain_link_at and not _attack_blocked(now, light.windup + light.active):
			_swing(Combat.attack(_chain_id).next, now, PlayerControls.Buttons.ATTACK)
	elif (now >= _rest_until or riposte) and view.stamina > skill.stamina_reserve:
		var heavy := _wants_heavy(view, foe)
		var id := type.heavy if heavy else type.light
		var def := Combat.attack(id)
		if into or not _attack_blocked(now, def.windup + def.active):
			var bit := PlayerControls.Buttons.HEAVY if heavy else PlayerControls.Buttons.ATTACK
			_swing(id, now, bit)
			if heavy and _wants_charge(foe):
				# Held to a full charge (a tap is the plain heavy).
				_taps[bit] = now + type.charge_time + TICK
				_chain_ends += type.charge_time


## Presses an attack and notes when the next link goes in and when the swing is over.
func _swing(id: StringName, now: float, bit: int) -> void:
	var def := Combat.attack(id)
	_tap(bit, now)
	_chain_n += 1
	_chain_id = id
	var type := _type()
	# combo_length counts links of the sword's three; other chains scale it (daggers have four).
	var links := roundi(skill.combo_length * type.chain_length() / 3.0)
	var link := def.next != &"" and bit == PlayerControls.Buttons.ATTACK and _chain_n < links
	_chain_link_at = now + def.windup + def.active + TICK if link else INF
	_chain_ends = now + def.windup + def.active + def.recover + 2.0 * TICK
	if bit == PlayerControls.Buttons.SKILL and def.next != &"":
		var then := Combat.attack(def.next)
		_chain_ends += then.windup + then.active + then.recover


## M48: the skill when it is ready, affordable and the foe is open (not winding up or striking).
func _wants_skill(view: Seen, foe: Foe, now: float) -> bool:
	var id := _type().skill
	if not skill.uses_skill or id == &"" or me.skill_cooldown > 0:
		return false
	var def := Combat.attack(id)
	var open := foe.action != Enemy.Action.WINDUP and foe.action != Enemy.Action.STRIKE
	var affordable := view.stamina >= skill.stamina_reserve + def.stamina
	return open and affordable and not _attack_blocked(now, def.windup + def.active)


## M48: the guard window is open (a blocked hit), the type has a counter, no press is out yet.
func _counters() -> bool:
	var counter := _type().counter
	var pressing := _taps.has(PlayerControls.Buttons.HEAVY)
	return skill.uses_counter and me.guard_left > 0 and counter != &"" and not pressing


## M48: a full charge only against a staggered foe (it has the time).
func _wants_charge(foe: Foe) -> bool:
	return skill.uses_charge and _type().charge_time > 0.0 and foe.action == Enemy.Action.STAGGER


func _wants_heavy(view: Seen, foe: Foe) -> bool:
	# M49: a broken foe takes criticals: a heavy, or the light where it criticals (the daggers').
	var broken := foe.action == Enemy.Action.BROKEN
	if broken and Combat.attack(_type().light).criticals:
		return false
	var open := foe.action == Enemy.Action.STAGGER or foe.action == Enemy.Action.RECOVER or broken
	var cost := Combat.attack(_type().heavy).stamina
	return skill.uses_heavy and open and view.stamina >= skill.stamina_reserve + cost


## The slip chosen for the enemy's swing now winding up, if any.
func _plan_slip(foe: Foe) -> Slip:
	var plan := _plans.get(foe.index) as Plan
	return plan.slip if plan != null else Slip.NONE


## Ranged role: keeps its distance, aims and draws full, releases, draws again.
func _shoot(view: Seen, now: float, foe: Foe) -> void:
	var to := _flat(foe.pos - me.global_position)
	var dist := to.length()
	var t := Tuning.data()
	_aim = foe.center
	if dist < skill.ranged_near:
		_wish = -to / maxf(dist, 0.001)
	elif dist > skill.ranged_far:
		_wish = _clear(to / dist)
	_held |= PlayerControls.Buttons.BLOCK
	var shot := _type().skill
	if not _drawing and now >= _draw_rest and shot != &"" and _wants_skill(view, foe, now):
		# M48: the bow's spread or the crossbow's piercing bolt instead of a draw.
		var def := Combat.attack(shot)
		_tap(PlayerControls.Buttons.SKILL, now)
		_draw_rest = now + def.windup + def.active + def.recover + 0.1
	elif not _drawing and now >= _draw_rest and view.stamina > skill.stamina_reserve:
		var draw := float(me.draw_ticks()) / Combat.TICKRATE
		if not _attack_blocked(now, draw):
			_drawing = true
			_draw_end = now + draw
			_bias_yaw = deg_to_rad(_rng.randfn(0.0, skill.aim_error_deg))
			_bias_pitch = deg_to_rad(_rng.randfn(0.0, skill.aim_error_deg))
	if _drawing:
		_held |= PlayerControls.Buttons.ATTACK
		if now >= _draw_end:
			_drawing = false
			_draw_rest = now + t.shoot_recover + _type().reload + 0.1
			_held &= ~PlayerControls.Buttons.ATTACK


## Melee aim error is rolled anew now and then, a drawing crossbow's settles.
func _update_bias(now: float, dt: float) -> void:
	if _type().ranged:
		if _drawing:
			var settle := exp(-skill.aim_settle * dt)
			_bias_yaw *= settle
			_bias_pitch *= settle
	elif now >= _bias_at:
		_bias_yaw = deg_to_rad(_rng.randfn(0.0, skill.aim_error_deg))
		_bias_at = now + skill.aim_period


# --- Moving ---------------------------------------------------------------------------------


## Walks toward a point along the ground; returns the distance left.
func _go(view: Seen, point: Vector3, sprint := true) -> float:
	var to := _flat(point - me.global_position)
	var dist := to.length()
	if dist > 0.05:
		_wish = _clear(to / dist)
	if sprint and dist > 10.0 and _can_sprint(view):
		_held |= PlayerControls.Buttons.SPRINT
	return dist


## Sprints while stamina is over 60 until it is under 20.
func _can_sprint(view: Seen) -> bool:
	if view.stamina > 60.0:
		_sprinting = true
	elif view.stamina < 20.0:
		_sprinting = false
	return _sprinting


func _wander(now: float) -> void:
	if now >= _search_until:
		_search = me.ref_forward.rotated(me.up, _rng.randf_range(0.0, TAU))
		_search_until = now + skill.search_leg / Tuning.data().walk_speed
	_wish = _clear(_flat(_search).normalized())


## The nearest drop in reach of its legs that it has not given up on, INF for none.
func _nearest_drop(view: Seen, now: float) -> Vector3:
	var best := Vector3.INF
	var best_distance := skill.loot_radius
	for point in view.drops:
		var distance := _flat(point - me.global_position).length()
		if distance < best_distance and not _is_ignored(point):
			best = point
			best_distance = distance
	if not best.is_finite():
		_loot_at = Vector3.INF
	elif best != _loot_at:
		_loot_at = best
		_loot_since = now
	elif now - _loot_since > skill.loot_seconds:
		_ignored.append(best)
		_loot_at = Vector3.INF
		return Vector3.INF
	return best


func _is_ignored(point: Vector3) -> bool:
	for spot in _ignored:
		if spot.distance_to(point) < 1.0:
			return true
	return false


## A wish that a wall ahead would stop turns along the wall (the idea of Enemy._around).
func _clear(wish: Vector3) -> Vector3:
	if wish == Vector3.ZERO:
		return wish
	var from := me.global_position + me.up * 0.6
	var hit := Combat.ray(me, from, from + wish.normalized() * 1.5)
	if hit.is_empty():
		return wish
	var wall: Vector3 = hit.normal
	if absf(wall.dot(me.up)) > 0.5:
		return wish
	var along := me.up.cross(wall).normalized()
	return along * (1.0 if along.dot(wish) >= 0.0 else -1.0)


func _flat(v: Vector3) -> Vector3:
	return v - me.up * v.dot(me.up)


func _dist(foe: Foe) -> float:
	return _flat(foe.pos - me.global_position).length()


# --- Output ---------------------------------------------------------------------------------


func _tap(bit: int, now: float) -> void:
	_taps[bit] = now + skill.tap_seconds


## Turns what the frame wants into controls, keeping to the cap on new presses per second.
func _output(controls: PlayerControls, now: float) -> void:
	var buttons := _held
	for bit: int in _taps.keys():
		if now < _taps[bit]:
			buttons |= bit
		else:
			_taps.erase(bit)
	while not _press_log.is_empty() and _press_log[0] <= now - 1.0:
		_press_log.pop_front()
	for bit: int in PlayerControls.Buttons.values():
		if buttons & bit == 0 or _last_out & bit != 0:
			continue
		if _press_log.size() + 1 > skill.presses_per_second:
			buttons &= ~bit
		else:
			_press_log.append(now)
	_last_out = buttons
	var yaw := 0.0
	var pitch := 0.0
	if _aim != null:
		var angles := _aim_toward(_aim)
		yaw = angles.x + _bias_yaw
		pitch = angles.y + _bias_pitch
	elif _look != null:
		yaw = _yaw_of(_look) + _bias_yaw
	else:
		yaw = _yaw_of(_wish if _wish.length_squared() > 0.01 else me.facing)
	var forward := me.ref_forward.rotated(me.up, yaw)
	controls.yaw = yaw
	controls.pitch = pitch
	controls.buttons = buttons
	controls.move = Vector2(_wish.dot(forward.cross(me.up)), _wish.dot(forward)).limit_length(1.0)


## The input yaw that looks along a direction (the reverse of ref_forward.rotated(up, yaw)).
func _yaw_of(dir: Vector3) -> float:
	var local := SimPlayer.frame(me.up, me.ref_forward).transposed() * dir
	return atan2(-local.x, -local.z)


## The yaw and pitch that put the crosshair (the camera's ray, which starts behind the shoulder)
## on a point: the ray's start depends on the yaw, so it settles over a few rounds.
func _aim_toward(point: Vector3) -> Vector2:
	var frame := SimPlayer.frame(me.up, me.ref_forward).transposed()
	var from := me.global_position + me.up * Combat.AIM_HEAD
	var angles := Vector2.ZERO
	for i in 3:
		var local := frame * (point - from).normalized()
		angles = Vector2(atan2(-local.x, -local.z), asin(clampf(local.y, -1.0, 1.0)))
		var basis := Combat.aim_basis(me, angles.x, angles.y)
		from = (
			me.global_position
			+ me.up * Combat.AIM_HEAD
			+ basis.x * Combat.AIM_SHOULDER
			+ basis.z * Combat.AIM_ARM
		)
	return angles
