extends GdUnitTestSuite
## The perk trees and sets as data (M57 task 3): every perk and set loads, prerequisites exist,
## stay in their tree and form no cycle, attributes are known (never ARMOR: the rolled back armor
## is gear only), flags are the ones the sim checks, and each tree stays inside the balance
## limits.

## Most of an attribute one whole tree may give (single digit percents per perk, one capstone).
const LIMITS := {
	&"melee_damage": 20,
	&"ranged_damage": 20,
	&"health": 40,
	&"max_stamina": 25,
	&"stamina_cost": 15,
	&"stamina_regen": 15,
	&"move_speed": 10,
	&"roll_cost": 30,
	&"parry_window": 30,
	&"last_stand": 10,
	&"carry": 20,
	&"gather": 40,
}
## Flat resists: at most this much per type in one tree.
const RESIST_LIMIT := 5


func test_every_perk_and_set_loads() -> void:
	for id in Perks.IDS:
		var perk := Perks.by_id(id)
		assert_object(perk).override_failure_message("no file for %s" % id).is_not_null()
		assert_str(String(perk.id)).is_equal(String(id))
		assert_str(perk.title).is_not_empty()
		assert_str(perk.text).is_not_empty()
		assert_bool(perk.tree == &"" or Perks.TREES.has(perk.tree)).is_true()
		for flag in perk.flags:
			assert_bool(Perk.FLAGS.has(flag)).override_failure_message(String(flag)).is_true()
		for attribute: StringName in perk.attributes:
			var def := Attributes.by_id(attribute)
			assert_object(def).override_failure_message(String(attribute)).is_not_null()
			assert_int(def.stat).is_not_equal(AttributeDef.Stat.ARMOR)
			assert_int(perk.attributes[attribute]).is_greater(0)
	for id in SetDef.IDS:
		var gear_set := SetDef.by_id(id)
		assert_str(String(gear_set.id)).is_equal(String(id))
		var pieces := 0
		for item in Items.IDS:
			var def := Items.by_id(item)
			pieces += 1 if def != null and def.set_id == id else 0
		assert_int(gear_set.pieces).is_between(2, pieces)
		for perk in gear_set.perks:
			assert_str(String(Perks.by_id(perk).tree)).is_empty()
	for item in Items.IDS:
		var def := Items.by_id(item)
		if def != null and def.set_id != &"":
			assert_object(SetDef.by_id(def.set_id)).is_not_null()


func test_prerequisites_stay_in_the_tree_without_cycles() -> void:
	for tree in Perks.TREES:
		var perks := Perks.of_tree(tree)
		assert_int(perks.size()).is_between(8, 12)
		var known: Array[StringName] = []
		# IDS order lists a prerequisite before what needs it: no cycle can pass.
		for perk in perks:
			for need in perk.needs:
				(
					assert_bool(known.has(need))
					. override_failure_message("%s needs %s first" % [perk.id, need])
					. is_true()
				)
			known.append(perk.id)


func test_each_tree_stays_inside_the_limits() -> void:
	for tree in Perks.TREES:
		var sums := {}
		var capstones := 0
		for perk in Perks.of_tree(tree):
			for attribute: StringName in perk.attributes:
				sums[attribute] = sums.get(attribute, 0) + perk.attributes[attribute]
				if Attributes.by_id(attribute).stat != AttributeDef.Stat.RESIST:
					(
						assert_bool(LIMITS.has(attribute))
						. override_failure_message(String(attribute))
						. is_true()
					)
			capstones += 1 if not perk.flags.is_empty() else 0
		assert_int(capstones).is_less_equal(1)
		for attribute: StringName in sums:
			var limit: int = LIMITS.get(attribute, RESIST_LIMIT)
			(
				assert_int(sums[attribute])
				. override_failure_message("%s gives %d %s" % [tree, sums[attribute], attribute])
				. is_less_equal(limit)
			)


## Everything a tree can give at once still loads into Stats.
func test_a_whole_tree_makes_sane_stats() -> void:
	for tree in Perks.TREES:
		var ids: Array[StringName] = []
		for perk in Perks.of_tree(tree):
			ids.append(perk.id)
		var stats := Stats.of(Inventory.starting_kit(), ids)
		assert_float(stats.stamina_cost).is_greater_equal(Stats.STAMINA_FLOOR)
		assert_float(stats.roll_cost).is_greater_equal(Stats.STAMINA_FLOOR)
		assert_float(stats.melee_scale).is_less_equal(1.25)
		assert_float(stats.ranged_scale).is_less_equal(1.25)
