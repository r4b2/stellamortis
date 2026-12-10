extends GdUnitTestSuite
## M50 status buildup: the meter rules of Status (pure), and the bodies: a player hit by an attack
## with buildup, a player's strike on an enemy, damage over time killing, resets clearing.

const DELTA := 1.0 / 30.0
const K := Status.Kind

var _world: Node3D
var _player: SimPlayer
var _dummy: Enemy


func before_test() -> void:
	_world = auto_free(Node3D.new()) as Node3D
	add_child(_world)
	FlatGround.add(_world)
	_dummy = Enemy.new()
	_dummy.kind = Combat.enemy_kind(&"dummy")
	_dummy.passive = true
	_dummy.facing = Vector3.BACK
	_world.add_child(_dummy)
	_dummy.global_transform = Transform3D(
		SimPlayer.frame(Vector3.UP, Vector3.BACK), Vector3(0, 0, -1.6)
	)
	_player = SimPlayer.new()
	_world.add_child(_player)
	_player.place(Vector3.ZERO)


func _attack(points: Dictionary[int, float], damage := 10.0) -> AttackDef:
	var def := AttackDef.new()
	def.damage = damage
	def.buildup = points
	return def


func test_buildup_triggers_at_full_and_empties() -> void:
	var meters := Status.fresh()
	var left := Status.fresh()
	assert_bool(Status.build(meters, left, K.BURN, 0.8 * Status.FULL)).is_false()
	assert_int(meters[K.BURN]).is_equal(roundi(0.8 * Status.FULL))
	assert_bool(Status.build(meters, left, K.BURN, 0.25 * Status.FULL)).is_true()
	assert_int(meters[K.BURN]).is_equal(0)
	assert_int(left[K.BURN]).is_equal(Combat.ticks(Tuning.data().burn_time))
	# Nothing builds while the effect runs.
	assert_bool(Status.build(meters, left, K.BURN, 500.0)).is_false()
	assert_int(meters[K.BURN]).is_equal(0)


func test_meters_decay_only_without_their_effect() -> void:
	var t := Tuning.data()
	var meters := Status.fresh()
	var left := Status.fresh()
	meters[K.POISON] = 100
	meters[K.FROST] = 100
	left[K.FROST] = 5
	Status.tick(meters, left, t)
	assert_int(meters[K.POISON]).is_equal(100 - t.status_decay)
	assert_int(meters[K.FROST]).is_equal(100)
	assert_int(left[K.FROST]).is_equal(4)


func test_burn_and_poison_deal_whole_steps_over_their_time() -> void:
	var t := Tuning.data()
	var period := Combat.ticks(t.status_period)
	for kind: int in [K.BURN, K.POISON]:
		var meters := Status.fresh()
		var left := Status.fresh()
		Status.build(meters, left, kind, Status.FULL)
		var total := 0.0
		var steps := 0
		while left[kind] > 0:
			var damage := Status.tick(meters, left, t)
			total += damage
			steps += 1 if damage > 0.0 else 0
		var each := t.burn_damage if kind == K.BURN else t.poison_damage
		var expected := Status.ticks_of(kind, t) / period
		assert_int(steps).is_equal(expected)
		assert_float(total).is_equal(each * expected)


func test_bleed_bursts_a_share_of_max_health_with_a_cap() -> void:
	var t := Tuning.data()
	assert_float(Status.burst(100.0, t)).is_equal_approx(100.0 * t.bleed_share, 0.001)
	assert_float(Status.burst(100000.0, t)).is_equal(t.bleed_cap)


func test_frostbite_slows_regain_and_raises_damage_taken() -> void:
	var t := Tuning.data()
	var left := Status.fresh()
	assert_float(Status.move_scale(left, t)).is_equal(1.0)
	left[K.FROST] = 10
	assert_float(Status.move_scale(left, t)).is_equal(t.frost_move)
	assert_float(Status.regen_scale(left, t)).is_equal(t.frost_regen)
	assert_float(Status.taken_scale(left, t)).is_equal(t.frost_taken)
	_dummy.status_left[K.FROST] = 10
	assert_float(_dummy.take_hit(10.0, Vector3.ZERO)).is_equal_approx(10.0 * t.frost_taken, 0.001)


func test_a_player_builds_from_a_hit_less_blocked_and_with_gear_resist() -> void:
	var t := Tuning.data()
	_player._take_hit(_dummy, _attack({K.POISON: 100.0}), t)
	assert_int(_player.status_meter[K.POISON]).is_equal(100)
	_player.status_meter.fill(0)
	_player.invulnerable = 0
	_player._set_action(SimPlayer.Action.BLOCK)
	_player.action_time = 100
	_player._take_hit(_dummy, _attack({K.POISON: 100.0}, 1.0), t)
	assert_int(_player.status_meter[K.POISON]).is_equal(
		roundi(100.0 * (1.0 - _player.block_share()))
	)
	_player.status_meter.fill(0)
	_player._set_action(SimPlayer.Action.NONE)
	_player.stats.status_resist = {K.POISON: 0.25}
	_player._take_hit(_dummy, _attack({K.POISON: 100.0}), t)
	assert_int(_player.status_meter[K.POISON]).is_equal(25)


func test_a_parry_builds_nothing() -> void:
	_player._set_action(SimPlayer.Action.BLOCK)
	_player._take_hit(_dummy, _attack({K.BLEED: 100.0}), Tuning.data())
	assert_int(_player.status_meter[K.BLEED]).is_equal(0)


func test_bleed_bursts_on_the_player_when_it_triggers() -> void:
	var t := Tuning.data()
	var before := _player.health
	_player._take_hit(_dummy, _attack({K.BLEED: Status.FULL}, 0.0), t)
	assert_float(before - _player.health).is_equal_approx(
		Status.burst(_player.max_health(), t), 0.5
	)
	assert_int(_player.status_left[K.BLEED]).is_greater(0)


func test_a_strike_builds_on_an_enemy_by_its_kind_resist() -> void:
	var dummy_def := _dummy.def
	var saved := dummy_def.status_resist
	var light := Combat.attack(&"light_1")
	var light_saved := light.buildup
	light.buildup = {K.BURN: 50.0, K.POISON: 50.0}
	dummy_def.status_resist = {K.POISON: 0.0, K.BURN: 0.5}
	_player.facing = Vector3.FORWARD
	_player.ref_forward = Vector3.FORWARD
	_player.step(Vector2.ZERO, 0.0, PlayerControls.Buttons.ATTACK, DELTA)
	for i in 20:
		await get_tree().physics_frame
		_player.step(Vector2.ZERO, 0.0, 0, DELTA)
	light.buildup = light_saved
	dummy_def.status_resist = saved
	assert_float(_dummy.health).is_less(_dummy.max_health)
	assert_int(_dummy.status_meter[K.BURN]).is_equal(25)
	assert_int(_dummy.status_meter[K.POISON]).is_equal(0)


func test_weapon_item_buildup_adds_to_the_attack() -> void:
	var def := _attack({K.BLEED: 10.0})
	var item := Items.def(Items.index(&"daggers_seax"))
	var saved := item.buildup
	item.buildup = {K.BLEED: 5.0, K.BURN: 7.0}
	var sum := Status.buildup(def, Items.index(&"daggers_seax"))
	var bolt := Status.buildup(null, Items.index(&"daggers_seax"))
	item.buildup = saved
	assert_float(sum[K.BLEED]).is_equal(15.0)
	assert_float(sum[K.BURN]).is_equal(7.0)
	assert_float(bolt[K.BLEED]).is_equal(5.0)


func test_damage_over_time_kills_a_player_and_an_enemy() -> void:
	var t := Tuning.data()
	_player.health = t.burn_damage
	_player.status_left[K.BURN] = Combat.ticks(t.status_period) + 1
	for i in Combat.ticks(t.status_period) + 1:
		Status.tick_player(_player, t)
	assert_float(_player.health).is_equal(0.0)
	assert_int(_player.action).is_equal(SimPlayer.Action.DEAD)
	_dummy.health = t.poison_damage
	_dummy.status_left[K.POISON] = 1
	_dummy._rollback_tick(DELTA, 0, true)
	assert_int(_dummy.action).is_equal(Enemy.Action.DOWN)


func test_respawn_reset_and_wake_clear_statuses() -> void:
	_player.status_meter[K.FROST] = 50
	_player.status_left[K.POISON] = 50
	_player._respawn(Tuning.data())
	assert_bool(Status.any(_player.status_meter, _player.status_left)).is_false()
	_dummy.status_meter[K.BURN] = 9
	_dummy.status_left[K.BLEED] = 9
	_dummy.reset(Enemy.Action.IDLE)
	assert_bool(Status.any(_dummy.status_meter, _dummy.status_left)).is_false()
	_dummy.status_left[K.BLEED] = 9
	_dummy.wake()
	assert_bool(Status.any(_dummy.status_meter, _dummy.status_left)).is_false()


func test_gear_status_resist_sums_and_never_goes_under_zero() -> void:
	var inventory := Inventory.new()
	var mail := Items.by_id(&"wardens_mail")
	var saved := mail.status_resist
	mail.status_resist = {K.FROST: 1.5}
	inventory.cells[Inventory.Cell.CHEST] = Inventory.Stack.new(&"wardens_mail", 1)
	var stats := Stats.of(inventory)
	mail.status_resist = saved
	assert_float(stats.status_resist[K.FROST]).is_equal(0.0)
