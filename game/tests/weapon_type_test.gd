extends GdUnitTestSuite
## Weapon types (M47): chains by type, the attack table on the wire, the second weapon set and
## the two-handed block. Same setup as gear_test.

const DELTA := 1.0 / 30.0
const B := PlayerControls.Buttons
const CHAINS := {
	&"sword": 3,
	&"axe": 2,
	&"mace": 3,
	&"spear": 2,
	&"greatsword": 2,
	&"daggers": 4,
	&"crossbow": 0,
	&"bow": 0,
}

var _world: Node3D
var _player: SimPlayer
var _passive: Enemy
var _swinger: Enemy


func before_test() -> void:
	_world = auto_free(Node3D.new()) as Node3D
	add_child(_world)
	FlatGround.add(_world)
	_passive = _dummy(0, Vector3(-4.0, 0.0, -10.0), true)
	_swinger = _dummy(1, Vector3(4.0, 0.0, -10.0), false)
	_player = SimPlayer.new()
	_world.add_child(_player)
	_player.place(Vector3(0, 0, 0))


func _dummy(index: int, at: Vector3, passive: bool) -> Enemy:
	var dummy := Enemy.new()
	dummy.kind = Combat.enemy_kind(&"dummy")
	dummy.index = index
	dummy.passive = passive
	dummy.facing = Vector3.BACK
	_world.add_child(dummy)
	dummy.global_transform = Transform3D(SimPlayer.frame(Vector3.UP, dummy.facing), at)
	return dummy


func _face(dummy: Enemy, distance := 1.6) -> void:
	_player.place(dummy.global_position + Vector3.BACK * distance)
	_player.facing = Vector3.FORWARD
	_player.ref_forward = Vector3.FORWARD


func _run(ticks: int, buttons := 0) -> void:
	for i in ticks:
		await get_tree().physics_frame
		_passive._rollback_tick(DELTA, 0, true)
		_swinger._rollback_tick(DELTA, 0, true)
		_player.step(Vector2.ZERO, 0.0, buttons, DELTA)


func _attack_id() -> StringName:
	return Combat.player_attacks()[_player.attack]


func test_every_type_has_its_chain_and_every_next_resolves() -> void:
	assert_array(Combat.WEAPON_TYPES).contains_exactly_in_any_order(CHAINS.keys())
	for id: StringName in Combat.WEAPON_TYPES:
		var type := Combat.weapon_type_by_id(id)
		assert_object(type).override_failure_message("no file for %s" % id).is_not_null()
		assert_int(type.chain_length()).override_failure_message(String(id)).is_equal(CHAINS[id])
		assert_bool(type.ranged).is_equal(CHAINS[id] == 0)
		for attack_id in type.attacks():
			var def := Combat.attack(attack_id)
			assert_object(def).override_failure_message("no attack %s" % attack_id).is_not_null()
			assert_int(Combat.player_attack_index(attack_id)).is_greater_equal(0)
			if def.next != &"":
				assert_bool(type.attacks().has(def.next)).is_true()
		if not type.ranged:
			assert_bool(type.heavy != &"").is_true()


func test_the_attack_table_is_sorted_and_fits_a_byte() -> void:
	var table := Combat.player_attacks()
	var sorted := table.duplicate()
	sorted.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	assert_array(table).is_equal(sorted)
	assert_int(table.size()).is_less(256)
	assert_int(table.size()).is_equal(_unique_attacks())
	# Built once: the same array (and order) on every call.
	assert_bool(is_same(table, Combat.player_attacks())).is_true()


func _unique_attacks() -> int:
	var seen := {}
	for id: StringName in Combat.WEAPON_TYPES:
		for attack_id in Combat.weapon_type_by_id(id).attacks():
			seen[attack_id] = true
	return seen.size()


func test_items_name_their_type() -> void:
	assert_object(Combat.weapon_type(Items.index(&"sword"))).is_same(
		Combat.weapon_type_by_id(&"sword")
	)
	assert_object(Combat.weapon_type(0)).is_same(Combat.weapon_type_by_id(&"sword"))
	assert_object(Combat.weapon_type(Items.index(&"crossbow_ash"))).is_same(
		Combat.weapon_type_by_id(&"crossbow")
	)
	assert_object(Combat.weapon_type(Items.index(&"axe_bronze"))).is_same(
		Combat.weapon_type_by_id(&"axe")
	)
	assert_bool(Combat.weapon_type(Items.index(&"greatsword")).two_handed).is_true()


func test_the_sword_chain_is_todays() -> void:
	_face(_passive)
	await _run(1, B.ATTACK)
	assert_str(String(_attack_id())).is_equal("light_1")
	await _run(Combat.attack(&"light_1").active_end_ticks())
	await _run(1, B.ATTACK)
	assert_str(String(_attack_id())).is_equal("light_2")
	await _run(Combat.attack(&"light_2").total_ticks() + 2)
	await _run(1, B.HEAVY)
	assert_str(String(_attack_id())).is_equal("heavy")


func test_set_two_with_an_axe_swings_the_axe_chain() -> void:
	_player.ranged = Items.index(&"axe_bronze")
	_face(_passive)
	_player.step(Vector2.ZERO, 0.0, 0, DELTA, 0.0, SimPlayer.Weapon.CROSSBOW)
	assert_int(_player.weapon).is_equal(SimPlayer.Weapon.CROSSBOW)
	await _run(1, B.ATTACK)
	assert_int(_player.action).is_equal(SimPlayer.Action.ATTACK)
	assert_str(String(_attack_id())).is_equal("axe_1")
	var first := Combat.attack(&"axe_1")
	await _run(first.active_end_ticks())
	# The axe's damage, its own scale and types, reached the dummy.
	var expected := Loadout.damage_dealt(
		Loadout.parts(first, _player.ranged), Combat.enemy_kind(&"dummy")
	)
	assert_float(_passive.max_health - _passive.health).is_equal_approx(expected, 0.01)
	await _run(1, B.ATTACK)
	assert_str(String(_attack_id())).is_equal("axe_2")
	await _run(Combat.attack(&"axe_2").total_ticks() + 2)
	await _run(1, B.HEAVY)
	assert_str(String(_attack_id())).is_equal("axe_heavy")


func test_set_two_with_a_bow_draws_faster_and_hits_softer_than_the_crossbow() -> void:
	var bow := Combat.weapon_type_by_id(&"bow")
	_player.weapon = SimPlayer.Weapon.CROSSBOW
	var crossbow_ticks := _player.draw_ticks()
	assert_int(crossbow_ticks).is_equal(Combat.ticks(Tuning.data().draw_time))
	assert_float(bow.draw_scale).is_less(1.0)
	assert_float(bow.shot_damage).is_less(1.0)
	# No bow item yet (task 2): the type's numbers are what _shoot scales by.
	assert_bool(bow.ranged).is_true()


func test_a_two_handed_weapon_blocks_without_the_shield() -> void:
	var t := Tuning.data()
	_player.off_hand = Items.index(&"shield_iron")
	assert_float(_player.block_share()).is_equal(Loadout.block_share(_player.off_hand))
	_player.main_hand = Items.index(&"greatsword")
	var great := Combat.weapon_type_by_id(&"greatsword")
	assert_float(_player.block_share()).is_equal(great.block_share)
	# Set 2 has no shield, whatever it holds.
	_player.main_hand = Items.index(&"sword")
	_player.ranged = Items.index(&"axe_bronze")
	_player.weapon = SimPlayer.Weapon.CROSSBOW
	assert_float(_player.block_share()).is_equal(Combat.weapon_type_by_id(&"axe").block_share)
	# And the block holds that share of a dummy's swing.
	_player.weapon = SimPlayer.Weapon.SWORD
	_player.main_hand = Items.index(&"greatsword")
	_player.off_hand = 0
	var damage := Combat.attack(&"dummy_swing").damage
	_face(_swinger)
	await _run(1, B.BLOCK)
	while _swinger.action != Enemy.Action.RECOVER:
		await _run(1, B.BLOCK)
	assert_float(_player.health).is_equal_approx(
		t.max_health - damage * (1.0 - great.block_share), 0.01
	)


func test_a_two_handed_weapon_and_an_off_hand_are_never_worn_together() -> void:
	var inv := Inventory.starting_kit()
	inv.cells[0] = Inventory.Stack.new(&"greatsword", 1)
	assert_bool(inv.equip(0)).is_true()
	assert_str(String(inv.at(Inventory.Cell.MAIN).id)).is_equal("greatsword")
	assert_object(inv.at(Inventory.Cell.OFF)).is_null()
	# The sword took the greatsword's bag cell, the shield the next free one.
	assert_str(String(inv.at(0).id)).is_equal("sword")
	assert_str(String(inv.at(1).id)).is_equal("shield_wood")
	# A shield worn with the two-handed main sends the weapon to the bag.
	assert_bool(inv.move(1, Inventory.Cell.OFF)).is_true()
	assert_str(String(inv.at(Inventory.Cell.OFF).id)).is_equal("shield_wood")
	assert_object(inv.at(Inventory.Cell.MAIN)).is_null()
	assert_int(inv.count_of(&"greatsword")).is_equal(1)


func test_a_two_handed_equip_with_a_full_bag_changes_nothing() -> void:
	var inv := Inventory.starting_kit()
	for cell in Inventory.BAG_SIZE:
		inv.cells[cell] = Inventory.Stack.new(&"hide", 1)
	inv.cells[5] = Inventory.Stack.new(&"greatsword", 1)
	var before := inv.cell_dict()
	# The sword swaps into cell 5, but the shield finds no room.
	assert_bool(inv.equip(5)).is_false()
	assert_bool(inv.cell_dict() == before).is_true()


func test_the_second_set_takes_any_weapon() -> void:
	var inv := Inventory.starting_kit()
	inv.cells[0] = Inventory.Stack.new(&"axe_bronze", 1)
	assert_bool(Inventory.fits(Inventory.Cell.RANGED, &"axe_bronze")).is_true()
	assert_bool(Inventory.fits(Inventory.Cell.RANGED, &"shield_wood")).is_false()
	assert_bool(Inventory.fits(Inventory.Cell.MAIN, &"crossbow")).is_false()
	assert_bool(inv.move(0, Inventory.Cell.RANGED)).is_true()
	assert_str(String(inv.at(Inventory.Cell.RANGED).id)).is_equal("axe_bronze")
	assert_str(String(inv.at(0).id)).is_equal("crossbow")
	# A two-handed weapon in set 2 leaves set 1's shield alone.
	inv.cells[1] = Inventory.Stack.new(&"greatsword", 1)
	assert_bool(inv.move(1, Inventory.Cell.RANGED)).is_true()
	assert_str(String(inv.at(Inventory.Cell.OFF).id)).is_equal("shield_wood")
	assert_int(Loadout.of(inv).ranged).is_equal(Items.index(&"greatsword"))


func test_bag_moves_work_with_an_old_two_handed_main_and_a_shield() -> void:
	var inv := Inventory.starting_kit()
	# A character saved before a type turned two-handed wears both.
	inv.cells[Inventory.Cell.MAIN] = Inventory.Stack.new(&"greatsword", 1)
	inv.cells[0] = Inventory.Stack.new(&"hide", 3)
	inv.cells[1] = Inventory.Stack.new(&"hide", 4)
	assert_bool(inv.move(0, 1)).is_true()
	assert_object(inv.at(0)).is_null()
	assert_int(inv.at(1).count).is_equal(7)
	assert_bool(inv.move(1, 5)).is_true()
	assert_str(String(inv.at(Inventory.Cell.OFF).id)).is_equal("shield_wood")


## Every weapon item has a registered look, and a melee one is as long as its type's first swing
## reaches: the reach counts from the body's center, so the arm and shoulder (ARM_REACH, the
## sword's 2.3 m less its blade) come off it.
func test_every_weapon_looks_as_long_as_it_reaches() -> void:
	const ARM_REACH := 1.3
	var types := {}
	for id in Items.IDS:
		var def := Items.by_id(id)
		if def == null or def.kind not in [ItemDef.Kind.WEAPON, ItemDef.Kind.RANGED]:
			continue
		(
			assert_bool(Generators.ids().has(String(def.look)))
			. override_failure_message("%s has no look" % id)
			. is_true()
		)
		var type := Combat.weapon_type(Items.index(id))
		types[type] = true
		if type.ranged:
			continue
		var reach := Combat.attack(type.light).reach
		var length := GearKit.length(def.look, def.look_params)
		(
			assert_float(ARM_REACH + length)
			. override_failure_message("%s: %.2f m long, reaches %.2f m" % [id, length, reach])
			. is_between(reach * 0.9, reach * 1.1)
		)
	# Every type has an item.
	assert_int(types.size()).is_equal(Combat.WEAPON_TYPES.size())


## M48: jump, counter and skill attacks (and the skill's follow-up) are in the table.
func test_the_moves_are_in_the_attack_table() -> void:
	var table := Combat.player_attacks()
	for id: StringName in Combat.WEAPON_TYPES:
		var type := Combat.weapon_type_by_id(id)
		for move: StringName in [type.jump, type.counter, type.skill]:
			if move != &"":
				assert_bool(table.has(move)).override_failure_message(String(move)).is_true()
	assert_bool(table.has(&"greatsword_sweep")).is_true()
	assert_int(table.size()).is_less(256)
