extends GdUnitTestSuite
## M48 moves on flat ground with the sword: the jump attack (its M74 slam: slam_test.gd), the
## charged heavy, the guard counter, the weapon skill and its cooldown, a stance, a `through`
## dash, `offset` and piercing bolts.
## Tests that need a move's other numbers change the sword skill's def and put it back after.

const DELTA := 1.0 / 30.0
const DUMMY_AT := [Vector3(-4.0, 0.0, -10.0), Vector3(4.0, 0.0, -10.0)]
const B := PlayerControls.Buttons
const SKILL_FIELDS := [
	"windup",
	"active",
	"lunge",
	"stance",
	"through",
	"offset",
	"reach",
	"arc_degrees",
	"bolts",
	"pierce",
	"bolt_speed",
]

var _world: Node3D
var _player: SimPlayer
var _passive: Enemy
var _swinger: Enemy
var _dummies: Array[Enemy] = []
var _skill_saved := {}


func before_test() -> void:
	var skill := Combat.attack(&"sword_skill")
	for field: String in SKILL_FIELDS:
		_skill_saved[field] = skill.get(field)
	_world = auto_free(Node3D.new()) as Node3D
	add_child(_world)
	FlatGround.add(_world)
	_dummies.clear()
	_passive = _dummy(0, DUMMY_AT[0], true)
	_swinger = _dummy(1, DUMMY_AT[1], false)
	_player = SimPlayer.new()
	_world.add_child(_player)
	_player.place(Vector3(0, 0, 0))


func after_test() -> void:
	var skill := Combat.attack(&"sword_skill")
	for field: String in _skill_saved:
		skill.set(field, _skill_saved[field])


func _dummy(index: int, at: Vector3, passive: bool) -> Enemy:
	var dummy := Enemy.new()
	dummy.kind = Combat.enemy_kind(&"dummy")
	dummy.index = index
	dummy.passive = passive
	dummy.facing = Vector3.BACK
	_world.add_child(dummy)
	dummy.global_transform = Transform3D(SimPlayer.frame(Vector3.UP, dummy.facing), at)
	_dummies.append(dummy)
	return dummy


func _face(dummy: Enemy, distance := 1.6) -> void:
	_player.place(dummy.global_position + Vector3.BACK * distance)
	_player.facing = Vector3.FORWARD
	_player.ref_forward = Vector3.FORWARD


func _run(ticks: int, buttons := 0, move := Vector2.ZERO) -> void:
	for i in ticks:
		await get_tree().physics_frame
		for dummy in _dummies:
			dummy._rollback_tick(DELTA, 0, true)
		_player.step(move, 0.0, buttons, DELTA)


func _attack_id() -> StringName:
	return Combat.player_attacks()[_player.attack]


func _lost(dummy: Enemy) -> float:
	return dummy.max_health - dummy.health


## Blocks the swinger's next swing long before it lands (no parry).
func _block_a_hit() -> void:
	_face(_swinger)
	while _swinger.action == Enemy.Action.RECOVER:
		await _run(1, B.BLOCK)
	while _swinger.action != Enemy.Action.RECOVER:
		await _run(1, B.BLOCK)


func test_a_jump_attack_starts_only_in_the_air_and_lands_into_its_recovery() -> void:
	var def := Combat.attack(&"sword_jump")
	await _run(3)
	assert_bool(_player.grounded).is_true()
	await _run(1, B.ATTACK)
	assert_int(_player.action).is_equal(SimPlayer.Action.ATTACK)
	assert_str(_attack_id()).is_equal("light_1")
	await _run(30)
	await _run(1, B.JUMP)
	await _run(2)
	assert_bool(_player.grounded).is_false()
	await _run(1, B.ATTACK)
	assert_int(_player.action).is_equal(SimPlayer.Action.JUMP_ATTACK)
	assert_str(_attack_id()).is_equal("sword_jump")
	assert_int(_player.action_length).is_equal(0)
	while not _player.grounded:
		await _run(1)
	await _run(1)
	assert_int(_player.action).is_equal(SimPlayer.Action.JUMP_ATTACK)
	assert_int(_player.action_length).is_greater_equal(Combat.ticks(def.landing))
	while _player.action == SimPlayer.Action.JUMP_ATTACK:
		await _run(1)
	assert_int(_player.action).is_equal(SimPlayer.Action.NONE)


func test_a_full_charge_scales_the_heavy_and_a_tap_is_the_plain_heavy() -> void:
	var type := Combat.weapon_type_by_id(&"sword")
	var heavy := Combat.attack(&"heavy")
	_face(_passive)
	await _run(2)
	await _run(1, B.HEAVY)
	await _run(40)
	assert_float(_lost(_passive)).is_equal_approx(heavy.damage, 0.01)
	assert_float(_player.charge).is_equal(0.0)
	_passive.health = _passive.max_health
	await _run(Combat.ticks(Tuning.data().charge_tap) + 2, B.HEAVY)
	assert_int(_player.action).is_equal(SimPlayer.Action.CHARGE)
	await _run(Combat.ticks(type.charge_time), B.HEAVY)
	assert_float(_player.charge).is_equal(1.0)
	await _run(40)
	assert_float(_lost(_passive)).is_equal_approx(heavy.damage * type.charge_damage, 0.01)


func test_a_charge_released_halfway_is_part_charged_and_a_roll_cancels_it() -> void:
	var type := Combat.weapon_type_by_id(&"sword")
	var tap := Combat.ticks(Tuning.data().charge_tap)
	var full := Combat.ticks(type.charge_time)
	_face(_passive)
	await _run(2)
	await _run(tap + (full - tap) / 2, B.HEAVY)
	await _run(1)
	assert_int(_player.action).is_equal(SimPlayer.Action.ATTACK)
	assert_float(_player.charge).is_between(0.3, 0.7)
	await _run(40)
	await _run(tap + 3, B.HEAVY)
	assert_int(_player.action).is_equal(SimPlayer.Action.CHARGE)
	await _run(1, B.HEAVY | B.ROLL)
	assert_int(_player.action).is_equal(SimPlayer.Action.ROLL)


func test_a_heavy_in_the_guard_window_is_the_counter_and_after_it_the_heavy() -> void:
	await _block_a_hit()
	assert_int(_player.guard_left).is_greater(0)
	await _run(1, B.BLOCK | B.HEAVY)
	assert_int(_player.action).is_equal(SimPlayer.Action.ATTACK)
	assert_str(_attack_id()).is_equal("sword_counter")
	assert_int(_player.guard_left).is_equal(0)
	await _run(40)
	await _block_a_hit()
	await _run(Combat.ticks(Tuning.data().counter_window) + 1, B.BLOCK)
	await _run(1, B.HEAVY)
	assert_str(_attack_id()).is_equal("heavy")


func test_a_parry_opens_no_counter_window() -> void:
	_face(_swinger)
	var def := Combat.attack(&"dummy_swing")
	while not (
		_swinger.action == Enemy.Action.WINDUP and _swinger.action_time >= def.windup_ticks() - 2
	):
		await _run(1)
	while _swinger.action != Enemy.Action.STAGGER and _swinger.action != Enemy.Action.RECOVER:
		await _run(1, B.BLOCK)
	assert_bool(_swinger.parried).is_true()
	assert_int(_player.guard_left).is_equal(0)
	await _run(1, B.HEAVY)
	assert_str(_attack_id()).is_equal("heavy")


func test_the_skill_starts_sets_its_cooldown_and_is_refused_while_it_runs() -> void:
	var def := Combat.attack(&"sword_skill")
	await _run(1, B.SKILL)
	assert_int(_player.action).is_equal(SimPlayer.Action.SKILL)
	assert_str(_attack_id()).is_equal("sword_skill")
	assert_int(_player.skill_cooldown).is_equal(Combat.ticks(def.cooldown))
	while _player.action == SimPlayer.Action.SKILL:
		await _run(1)
	await _run(1, B.SKILL)
	assert_int(_player.action).is_equal(SimPlayer.Action.NONE)
	await _run(_player.skill_cooldown)
	await _run(1, B.SKILL)
	assert_int(_player.action).is_equal(SimPlayer.Action.SKILL)


func test_a_stance_takes_a_hit_without_a_stagger() -> void:
	var skill := Combat.attack(&"sword_skill")
	skill.stance = true
	skill.windup = 6.0
	skill.lunge = 0.0
	_face(_swinger)
	await _run(1, B.SKILL)
	while _swinger.action != Enemy.Action.RECOVER:
		await _run(1)
	assert_float(_player.health).is_less(Tuning.data().max_health)
	assert_int(_player.action).is_equal(SimPlayer.Action.SKILL)


func test_without_a_stance_the_same_hit_staggers() -> void:
	var skill := Combat.attack(&"sword_skill")
	skill.windup = 6.0
	skill.lunge = 0.0
	_face(_swinger)
	await _run(1, B.SKILL)
	while _swinger.action != Enemy.Action.RECOVER:
		await _run(1)
	assert_int(_player.action).is_equal(SimPlayer.Action.STAGGER)


func test_a_through_dash_ends_on_the_far_side_of_a_dummy() -> void:
	var skill := Combat.attack(&"sword_skill")
	skill.through = true
	_face(_passive)
	await _run(1, B.SKILL)
	await _run(30)
	assert_float(_player.global_position.z).is_less(_passive.global_position.z - 0.8)
	assert_int(_player.collision_mask).is_equal(SimPlayer.LAYER_WORLD | SimPlayer.LAYER_ENEMIES)


func test_without_through_the_dash_stops_at_the_dummy() -> void:
	_face(_passive)
	await _run(1, B.SKILL)
	await _run(30)
	assert_float(_player.global_position.z).is_greater(_passive.global_position.z)


func test_the_strike_honors_offset() -> void:
	var skill := Combat.attack(&"sword_skill")
	skill.lunge = 0.0
	skill.reach = 1.0
	skill.arc_degrees = 360.0
	_face(_passive, 4.0)
	await _run(1, B.SKILL)
	await _run(30)
	assert_float(_lost(_passive)).is_equal(0.0)
	await _run(_player.skill_cooldown)
	skill.offset = 4.0
	await _run(1, B.SKILL)
	await _run(30)
	assert_float(_lost(_passive)).is_greater(0.0)


func test_a_piercing_shot_hits_each_enemy_in_line_once() -> void:
	var skill := Combat.attack(&"sword_skill")
	skill.lunge = 0.0
	skill.bolts = 1
	skill.pierce = 1
	skill.bolt_speed = 40.0
	var near := _dummy(2, Vector3(0, 0, -6), true)
	var far := _dummy(3, Vector3(0, 0, -9), true)
	var behind := _dummy(4, Vector3(0, 0, -12), true)
	await _run(1, B.SKILL)
	await _run(40)
	assert_float(_lost(near)).is_greater(0.0)
	assert_float(_lost(far)).is_equal_approx(_lost(near), 0.01)
	assert_float(_lost(behind)).is_equal(0.0)
	assert_int(_player.bolt_hits[0]).is_equal((1 << 2) | (1 << 3))


## Task 2: every type has a skill with a name and a cooldown; melee types have a jump attack, a
## counter and a charge, ranged ones none of them. All are in the attack table.
func test_every_type_has_its_moves() -> void:
	for id: StringName in Combat.WEAPON_TYPES:
		var type := Combat.weapon_type_by_id(id)
		var why := String(id)
		assert_str(String(type.skill)).override_failure_message(why).is_not_empty()
		assert_str(type.skill_name).override_failure_message(why).is_not_empty()
		assert_float(Combat.attack(type.skill).cooldown).override_failure_message(why).is_greater(0)
		var moves: Array[StringName] = [type.skill, type.jump, type.counter]
		for move in moves:
			if move != &"":
				assert_int(Combat.player_attack_index(move)).is_greater_equal(0)
		assert_bool(type.jump == &"").override_failure_message(why).is_equal(type.ranged)
		assert_bool(type.counter == &"").override_failure_message(why).is_equal(type.ranged)
		assert_bool(type.charge_time > 0.0).override_failure_message(why).is_equal(not type.ranged)
		if not type.ranged:
			assert_float(type.charge_damage).override_failure_message(why).is_greater(1.0)
			assert_float(Combat.attack(type.jump).landing).is_greater(0.0)
			assert_float(Combat.attack(type.jump).slam_radius).is_greater(0.0)


func test_the_greatsword_stance_goes_on_into_its_sweep() -> void:
	_player.main_hand = Items.index(&"greatsword")
	var stance := Combat.attack(&"greatsword_skill")
	assert_bool(stance.stance).is_true()
	await _run(1, B.SKILL)
	assert_bool(_player.in_stance()).is_true()
	await _run(stance.active_end_ticks())
	assert_int(_player.action).is_equal(SimPlayer.Action.SKILL)
	assert_str(_attack_id()).is_equal("greatsword_sweep")
	assert_bool(_player.in_stance()).is_false()


func test_the_daggers_step_through_a_dummy() -> void:
	_player.main_hand = Items.index(&"daggers_seax")
	_face(_passive)
	await _run(1, B.SKILL)
	await _run(30)
	assert_float(_player.global_position.z).is_less(_passive.global_position.z - 0.8)
	assert_float(_lost(_passive)).is_greater(0.0)


func test_the_bow_skill_looses_three_arrows() -> void:
	_player.ranged = Items.index(&"bow_yew")
	_player.weapon = SimPlayer.Weapon.CROSSBOW
	await _run(1, B.SKILL)
	await _run(Combat.attack(&"bow_skill").windup_ticks() + 1)
	var flying := 0
	for life in _player.bolt_life:
		flying += 1 if life > 0 else 0
	assert_int(flying).is_equal(3)


func test_the_mace_slam_hits_all_around_ahead() -> void:
	_player.main_hand = Items.index(&"mace_iron")
	_face(_passive, 3.0)
	await _run(1, B.SKILL)
	await _run(30)
	assert_float(_lost(_passive)).is_greater(0.0)
