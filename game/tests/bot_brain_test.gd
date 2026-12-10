extends GdUnitTestSuite
## BotBrain (M24): skilled bots beat a swordsman without dying, a novice takes clearly more
## damage, no bot presses faster than its cap, and a seed gives one input sequence. Duels run
## side by side on one flat floor (every duel is a player and a swordsman, far from the rest).

const DELTA := 1.0 / 30.0
const DUELS := 20
const SPACING := 60.0
## Longest duel, in ticks (a minute).
const MAX_TICKS := 1800
const B := PlayerControls.Buttons

## Duel results by skill, shared by the tests (a duel takes a while).
static var _results := {}

var _world: Node3D


## One player against one swordsman.
class Duel:
	extends RefCounted
	var player: SimPlayer
	var enemy: Enemy
	var brain: BotBrain
	var controls := PlayerControls.new()
	var inputs := PackedInt32Array()
	## Attack ids the player swung (M48: skills and counters show up here).
	var used := {}
	var finished := false

	func won() -> bool:
		return enemy.action == Enemy.Action.DOWN


func before_test() -> void:
	_world = auto_free(Node3D.new()) as Node3D
	add_child(_world)
	FlatGround.box(_world, Vector3(0, -0.5, 0), Vector3(500, 1, 500))


func _skill(id: String) -> BotSkill:
	return load("res://data/bots/%s.tres" % id) as BotSkill


func _duel(skill_id: String, seed_value: int, slot: int) -> Duel:
	var duel := Duel.new()
	var post := Vector3((slot % 5 - 2) * SPACING, 0.0, (slot / 5 - 1.5) * SPACING)
	duel.enemy = Enemy.new()
	duel.enemy.kind = Combat.enemy_kind(&"swordsman")
	duel.enemy.index = slot
	_world.add_child(duel.enemy)
	duel.enemy.home = Transform3D(Basis(Vector3.UP, PI), post)
	duel.enemy.reset(Enemy.Action.IDLE)
	duel.player = SimPlayer.new()
	_world.add_child(duel.player)
	duel.player.place(post + Vector3(0, 0, 8))
	duel.brain = BotBrain.new(_skill(skill_id), &"camp", seed_value)
	duel.brain.me = duel.player
	return duel


## Runs `count` duels of a skill (seeds 1 to count) at once until all are over; returns for each
## whether it was won, how much health it cost, whether the player died and the inputs.
func _fight(skill_id: String, count: int) -> Array[Dictionary]:
	if _results.has(skill_id) and _results[skill_id].size() >= count:
		return _results[skill_id]
	var duels: Array[Duel] = []
	for i in count:
		duels.append(_duel(skill_id, i + 1, i))
	for tick in MAX_TICKS:
		await get_tree().physics_frame
		var open := false
		for duel in duels:
			if duel.finished:
				continue
			duel.enemy._rollback_tick(DELTA, 0, true)
			duel.brain.fill(duel.controls, tick * DELTA)
			var c := duel.controls
			duel.inputs.append(c.buttons)
			duel.player.step(c.move, c.yaw, c.buttons, DELTA, c.pitch, c.weapon)
			if duel.player.swinging():
				duel.used[Combat.player_attacks()[duel.player.attack]] = true
			duel.finished = duel.won() or duel.player.action == SimPlayer.Action.DEAD
			open = open or not duel.finished
		if not open:
			break
	var found: Array[Dictionary] = []
	for duel in duels:
		(
			found
			. append(
				{
					"won": duel.won(),
					"damage": Tuning.data().max_health - duel.player.health,
					"dead": duel.player.health <= 0.0,
					"inputs": duel.inputs,
					"used": duel.used,
				}
			)
		)
		duel.controls.free()
	_results[skill_id] = found
	return found


static func _total_damage(duels: Array[Dictionary]) -> float:
	var total := 0.0
	for duel in duels:
		total += duel["damage"]
	return total


func test_expert_beats_a_swordsman_without_dying() -> void:
	var duels := await _fight("expert", DUELS)
	var wins := 0
	var deaths := 0
	for duel in duels:
		wins += 1 if duel["won"] else 0
		deaths += 1 if duel["dead"] else 0
	assert_int(wins).is_equal(DUELS)
	assert_int(deaths).is_equal(0)


func test_novice_takes_clearly_more_damage_than_expert() -> void:
	var expert := _total_damage(await _fight("expert", DUELS))
	var novice := _total_damage(await _fight("novice", DUELS))
	assert_float(novice).is_greater(expert * 1.5 + DUELS * 5.0)


func test_no_bot_presses_faster_than_its_cap() -> void:
	for id in ["novice", "average", "good", "expert"]:
		var duels := await _fight(id, 6)
		var cap := _skill(id).presses_per_second
		for duel in duels:
			assert_float(_most_presses_in_a_second(duel["inputs"])).is_less_equal(cap)


## The most new button presses (a bit going from up to down) in any second of the inputs.
static func _most_presses_in_a_second(inputs: PackedInt32Array) -> float:
	var times: Array[int] = []
	var most := 0
	var last := 0
	for tick in inputs.size():
		var rising := inputs[tick] & ~last
		last = inputs[tick]
		for bit: int in B.values():
			if rising & bit:
				times.append(tick)
		while not times.is_empty() and times[0] <= tick - Combat.TICKRATE:
			times.pop_front()
		most = maxi(most, times.size())
	return float(most)


## The same seed gives the same inputs against an enemy that winds up on a fixed script, another
## seed does not.
func test_a_seed_gives_one_input_sequence() -> void:
	var logs := await _scripted("good", [7, 7, 8])
	assert_array(logs[0]).is_equal(logs[1])
	assert_array(logs[0]).is_not_equal(logs[2])


## One bot per seed, each against its own swordsman that winds up, strikes and rests by the clock
## (the players stand 1.8 m from them, nothing moves): the inputs of 15 s for each.
func _scripted(skill_id: String, seeds: Array[int]) -> Array:
	var duels: Array[Duel] = []
	var logs := []
	for i in seeds.size():
		var duel := _duel(skill_id, seeds[i], i)
		duel.player.place(duel.enemy.home.origin + Vector3(0, 0, 1.8))
		duels.append(duel)
		logs.append([])
	var swing := duels[0].enemy.attack_def()
	var cycle := Combat.ticks(swing.windup + swing.active + swing.recover) + 30
	for tick in 450:
		await get_tree().physics_frame
		var phase := tick % cycle
		for i in duels.size():
			var duel := duels[i]
			duel.enemy.action_time = phase
			if phase < Combat.ticks(swing.windup):
				duel.enemy.action = Enemy.Action.WINDUP
			elif phase < Combat.ticks(swing.windup + swing.active):
				duel.enemy.action = Enemy.Action.STRIKE
			else:
				duel.enemy.action = Enemy.Action.IDLE
			duel.brain.fill(duel.controls, tick * DELTA)
			var c := duel.controls
			logs[i].append([c.buttons, snappedf(c.yaw, 0.001), snappedf(c.move.x, 0.001)])
	for duel in duels:
		duel.controls.free()
	return logs


## M46: a skill that reads types fights a kind that resists its role's weapon with the other one.
func test_bots_pick_the_weapon_by_resist() -> void:
	var player := auto_free(SimPlayer.new()) as SimPlayer
	player.main_hand = Items.index(&"sword")
	player.ranged = Items.index(&"crossbow")
	var expert := BotBrain.new(_skill("expert"), &"camp", 1)
	expert.me = player
	# The Warden resists slash (0.75): not enough to give up the sword. The dead resist pierce.
	assert_bool(expert.crossbow_against(&"warden")).is_false()
	assert_bool(expert.crossbow_against(&"swordsman")).is_false()
	expert.ranged = true
	assert_bool(expert.crossbow_against(&"swordsman")).is_false()
	assert_bool(expert.crossbow_against(&"dummy")).is_true()
	var novice := BotBrain.new(_skill("novice"), &"camp", 1)
	novice.me = player
	novice.ranged = true
	assert_bool(novice.crossbow_against(&"swordsman")).is_true()
	player.ranged = 0
	assert_bool(expert.crossbow_against(&"swordsman")).is_true()


## M47: the two sets compare by their weapons' types, whatever they are.
func test_bots_weigh_both_sets_by_type() -> void:
	var dead := Combat.enemy_kind(&"swordsman")
	var mace := BotBrain._type_multiplier(Items.index(&"mace_iron"), dead)
	var bolt := BotBrain._type_multiplier(Items.index(&"crossbow"), dead)
	var sword := BotBrain._type_multiplier(Items.index(&"sword"), dead)
	assert_float(mace).is_equal_approx(Combat.resist(dead, Combat.DamageType.BLUNT), 0.001)
	assert_float(bolt).is_equal_approx(Combat.resist(dead, Combat.DamageType.PIERCE), 0.001)
	assert_float(sword).is_equal_approx(1.0, 0.001)
	# A ranged expert whose set 2 is the mace keeps it against the dead (weak to blunt).
	var player := auto_free(SimPlayer.new()) as SimPlayer
	player.ranged = Items.index(&"mace_iron")
	var expert := BotBrain.new(_skill("expert"), &"camp", 1)
	expert.me = player
	expert.ranged = true
	assert_bool(expert.crossbow_against(&"swordsman")).is_true()


## M48: experts use the weapon skill when the foe is open.
func test_experts_use_the_skill() -> void:
	var expert := {}
	for duel in await _fight("expert", DUELS):
		expert.merge(duel["used"])
	assert_bool(expert.has(&"sword_skill")).is_true()


## M48: a bot that counters presses the heavy in an open guard window (opened here by hand: bots
## that win early seldom block) and the player starts the counter.
func test_a_good_bot_counters_in_the_guard_window() -> void:
	var duel := _duel("good", 1, 0)
	var countered := false
	for tick in 300:
		await get_tree().physics_frame
		if duel.player.action == SimPlayer.Action.NONE and tick > 60:
			duel.player.guard_left = 15
		duel.enemy._rollback_tick(DELTA, 0, true)
		duel.brain.fill(duel.controls, tick * DELTA)
		var c := duel.controls
		duel.player.step(c.move, c.yaw, c.buttons, DELTA, c.pitch, c.weapon)
		if (
			duel.player.swinging()
			and duel.player.attack == Combat.player_attack_index(&"sword_counter")
		):
			countered = true
			break
	duel.controls.free()
	assert_bool(countered).is_true()


## M50: a bot that minds statuses backs off while burning or bleeding; a novice fights on.
func test_a_good_bot_backs_off_while_burning() -> void:
	var player := auto_free(SimPlayer.new()) as SimPlayer
	var view := BotBrain.Seen.new()
	view.health = 100.0
	view.stamina = 100.0
	var good := BotBrain.new(_skill("good"), &"camp", 1)
	good.me = player
	var novice := BotBrain.new(_skill("novice"), &"camp", 1)
	novice.me = player
	assert_bool(good._recovering(view, 1.0)).is_false()
	player.status_left[Status.Kind.BURN] = 30
	assert_bool(good._recovering(view, 1.0)).is_true()
	assert_bool(novice._recovering(view, 1.0)).is_false()
	player.status_left[Status.Kind.BURN] = 0
	player.status_left[Status.Kind.FROST] = 30
	assert_bool(good._recovering(view, 1.0)).is_false()


## M52: low on health a bot drinks the flask while it has charges, then eats a bandage.
func test_a_hurt_bot_drinks_before_it_eats() -> void:
	var player := auto_free(SimPlayer.new()) as SimPlayer
	var view := BotBrain.Seen.new()
	view.health = 10.0
	view.stamina = 100.0
	var good := BotBrain.new(_skill("good"), &"camp", 1)
	good.me = player
	var eaten := [0]
	good.heal = func() -> void: eaten[0] += 1
	assert_bool(good._recovering(view, 1.0)).is_true()
	assert_bool(good._taps.has(B.DRINK)).is_true()
	assert_int(eaten[0]).is_equal(0)
	player.flask_charges = 0
	good._recovering(view, 5.0)
	assert_int(eaten[0]).is_equal(1)


## M56: with no foe about a bot walks to a downed ally and holds USE until it stands.
func test_a_bot_lifts_a_downed_ally() -> void:
	var downed := SimPlayer.new()
	_world.add_child(downed)
	downed.place(Vector3(6, 0, 0))
	var bot := SimPlayer.new()
	_world.add_child(bot)
	bot.place(Vector3.ZERO)
	Downed.fall(downed)
	assert_int(downed.action).is_equal(SimPlayer.Action.DOWNED)
	var brain := BotBrain.new(_skill("average"), &"camp", 3)
	brain.me = bot
	var controls := PlayerControls.new()
	for i in Combat.ticks(12.0):
		await get_tree().physics_frame
		brain.fill(controls, i * DELTA)
		bot.step(controls.move, controls.yaw, controls.buttons, DELTA)
		downed.step(Vector2.ZERO, 0.0, 0, DELTA)
		if downed.action == SimPlayer.Action.NONE:
			break
	controls.free()
	assert_int(downed.action).is_equal(SimPlayer.Action.NONE)
	assert_int(downed.revives).is_equal(1)
