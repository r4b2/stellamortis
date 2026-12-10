extends GdUnitTestSuite
## The weapon bar (M42 task 3): worn main hand, off hand and crossbow with its bolts, the
## active set lit from SimPlayer.weapon, empty cells empty.


func _bar(inv: Inventory) -> WeaponBar:
	var bar := auto_free(WeaponBar.new()) as WeaponBar
	add_child(bar)
	bar.show_inventory(inv)
	return bar


func test_slots_follow_the_worn_gear() -> void:
	var inv := Inventory.starting_kit()
	var bar := _bar(inv)
	assert_str(bar.slots[0].stack.id).is_equal("sword")
	assert_str(bar.slots[1].stack.id).is_equal("shield_wood")
	assert_str(bar.slots[2].stack.id).is_equal("crossbow")
	assert_int(bar.slots[2].stack.count).is_equal(20)
	inv.cells[Inventory.Cell.OFF] = Inventory.Stack.new(&"shield_iron", 1)
	inv.cells[Inventory.Cell.RANGED] = null
	bar.show_inventory(inv)
	assert_str(bar.slots[1].stack.id).is_equal("shield_iron")
	assert_object(bar.slots[2].stack).is_null()


func test_active_set_is_lit() -> void:
	var bar := _bar(Inventory.starting_kit())
	bar.set_active(SimPlayer.Weapon.SWORD)
	assert_bool(bar.slots[0].cursor and bar.slots[1].cursor).is_true()
	assert_bool(bar.slots[2].cursor).is_false()
	bar.set_active(SimPlayer.Weapon.CROSSBOW)
	assert_bool(bar.slots[0].cursor or bar.slots[1].cursor).is_false()
	assert_bool(bar.slots[2].cursor).is_true()


## M47: set 2 takes any weapon (no bolt count on a blade), a two-handed main greys the off hand.
func test_set_two_shows_any_weapon_and_two_hands_grey_the_off_hand() -> void:
	var inv := Inventory.starting_kit()
	inv.cells[Inventory.Cell.RANGED] = Inventory.Stack.new(&"axe_bronze", 1)
	var bar := _bar(inv)
	assert_str(bar.slots[2].stack.id).is_equal("axe_bronze")
	assert_int(bar.slots[2].stack.count).is_equal(1)
	assert_float(bar.slots[1].modulate.a).is_equal(1.0)
	inv.cells[Inventory.Cell.MAIN] = Inventory.Stack.new(&"greatsword", 1)
	bar.show_inventory(inv)
	assert_float(bar.slots[1].modulate.a).is_less(1.0)


## M48: the skill mark shows the key when ready, the seconds left while cooling, nothing without
## a skill.
func test_the_skill_mark_shows_the_cooldown() -> void:
	var bar := _bar(Inventory.starting_kit())
	bar.show_skill(true, 0)
	assert_bool(bar.skill_mark.visible).is_true()
	assert_str(bar.skill_mark.text).is_equal(WeaponBar.SKILL_KEY)
	bar.show_skill(true, Combat.ticks(4.5))
	assert_str(bar.skill_mark.text).is_equal("5")
	bar.show_skill(false, 0)
	assert_bool(bar.skill_mark.visible).is_false()
