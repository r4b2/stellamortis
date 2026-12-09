extends GdUnitTestSuite
## Rarity and rolled attributes (M51 task 1): seeded rolls, item instances in the inventory, their
## dictionaries (deltas and saves) and the clamps on what a file says.

const C := Inventory.Cell


func _attrs(raw: Dictionary) -> Dictionary[StringName, int]:
	var typed: Dictionary[StringName, int] = {}
	for key: Variant in raw:
		typed[StringName(key)] = int(raw[key])
	return typed


## A rare sword: a common item that rolled better.
func _rare_sword(damage := 8) -> Inventory.Stack:
	return Inventory.Stack.new(&"sword", 1, 2, _attrs({"damage": damage, "damage_fire": 3}))


func test_every_attribute_file_loads() -> void:
	for id in Attributes.IDS:
		var attribute := Attributes.by_id(id)
		assert_object(attribute).override_failure_message("no file for %s" % id).is_not_null()
		assert_str(String(attribute.id)).is_equal(String(id))
		assert_int(attribute.low.size()).is_equal(4)
		assert_int(attribute.high.size()).is_equal(4)
		assert_bool(attribute.kinds.is_empty()).is_false()
		for rarity in range(1, 4):
			assert_int(attribute.low[rarity]).is_less_equal(attribute.high[rarity])
	assert_object(Attributes.by_id(&"nothing_like_it")).is_null()


func test_a_roll_is_seeded_and_follows_its_rarity() -> void:
	var sword := Items.by_id(&"sword")
	for rarity in 4:
		for seed_value in 40:
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value
			var rolled := Attributes.roll(sword, rarity, rng)
			assert_int(rolled.size()).is_equal(Attributes.count(rarity))
			for id: StringName in rolled:
				var attribute := Attributes.by_id(id)
				assert_bool(attribute.legendary).is_false()
				assert_bool(attribute.kinds.has(ItemDef.Kind.WEAPON)).is_true()
				assert_int(rolled[id]).is_between(attribute.low[rarity], attribute.high[rarity])
			rng.seed = seed_value
			assert_dict(Attributes.roll(sword, rarity, rng)).is_equal(rolled)


func test_only_gear_rolls() -> void:
	for id: StringName in [&"sword", &"shield_iron", &"crossbow", &"chest_chain", &"ring_ember"]:
		assert_bool(Items.by_id(id).rolls()).override_failure_message(id).is_true()
	for id: StringName in [&"bolt", &"bone", &"bandage", &"ember"]:
		assert_bool(Items.by_id(id).rolls()).override_failure_message(id).is_false()
	var rng := RandomNumberGenerator.new()
	assert_dict(Attributes.roll(Items.by_id(&"bone"), 3, rng)).is_empty()


func test_a_plain_stack_keeps_its_old_dict() -> void:
	assert_dict(Inventory.Stack.new(&"sword_runed", 1).to_dict()).is_equal(
		{"id": "sword_runed", "count": 1}
	)
	assert_dict(Inventory.Stack.new(&"hide", 12).to_dict()).is_equal({"id": "hide", "count": 12})
	assert_dict(_rare_sword().to_dict()).is_equal(
		{"id": "sword", "count": 1, "rarity": 2, "attrs": {"damage": 8, "damage_fire": 3}}
	)


func test_an_old_dict_reads_as_its_defs_rarity() -> void:
	var stack := Inventory.Stack.from_variant({"id": "sword_runed", "count": 1})
	assert_int(stack.rarity).is_equal(2)
	assert_dict(stack.attrs).is_empty()
	assert_int(Inventory.Stack.from_variant({"id": "sword", "count": 1}).rarity).is_equal(0)


func test_instances_survive_json() -> void:
	var inv := Inventory.new()
	inv.cells[3] = _rare_sword()
	inv.cells[C.CHEST] = Inventory.Stack.new(&"chest_chain", 1, 3, _attrs({"armor": 2}))
	inv.cells[5] = Inventory.Stack.new(&"hide", 7)
	var text := JSON.stringify(inv.to_dict())
	var read := Inventory.from_dict(JSON.parse_string(text))
	assert_bool(read.same_as(inv)).is_true()
	assert_int(read.at(3).rarity).is_equal(2)
	assert_dict(read.at(3).attrs).is_equal(_attrs({"damage": 8, "damage_fire": 3}))


func test_a_broken_file_is_clamped() -> void:
	var stack := (
		Inventory
		. Stack
		. from_variant(
			{
				"id": "sword",
				"count": 1,
				"rarity": 9,
				"attrs":
				{
					"nope": 5,
					"health": 5,
					"armor": 3,
					"damage": 999,
					"damage_fire": -50,
					"damage_frost": 4,
					"damage_spirit": 4,
				},
			}
		)
	)
	assert_int(stack.rarity).is_equal(3)
	# Health and armor never roll on a weapon; values come into the epic range; three at most.
	assert_dict(stack.attrs).is_equal(_attrs({"damage": 15, "damage_fire": 4, "damage_frost": 4}))
	# Under its def's rarity it is the def's; garbage attributes are none.
	var runed := Inventory.Stack.from_variant(
		{"id": "sword_runed", "count": 1, "rarity": -3, "attrs": "garbage"}
	)
	assert_int(runed.rarity).is_equal(2)
	assert_dict(runed.attrs).is_empty()
	# Items that do not roll keep their def's rarity and carry nothing.
	var bone := Inventory.Stack.from_variant(
		{"id": "bone", "count": 3, "rarity": 3, "attrs": {"damage": 5}}
	)
	assert_int(bone.rarity).is_equal(0)
	assert_dict(bone.attrs).is_empty()
	var bolts := Inventory.Stack.from_variant({"id": "bolt", "count": 9, "rarity": 2})
	assert_int(bolts.rarity).is_equal(Items.by_id(&"bolt").rarity)
	# A common rolls nothing.
	var common := Inventory.Stack.from_variant(
		{"id": "sword", "count": 1, "rarity": 0, "attrs": {"damage": 5}}
	)
	assert_dict(common.attrs).is_empty()


func test_rolled_items_never_merge_and_keep_their_attributes() -> void:
	var inv := Inventory.new()
	inv.cells[0] = _rare_sword(7)
	inv.cells[1] = _rare_sword(9)
	# Two swords of one id but different rolls swap.
	assert_bool(inv.move(0, 1)).is_true()
	assert_int(inv.at(0).attrs[&"damage"]).is_equal(9)
	assert_int(inv.at(1).attrs[&"damage"]).is_equal(7)
	# Two plain swords do not merge (stack 1), as before M51.
	inv.cells[2] = Inventory.Stack.new(&"sword", 1)
	inv.cells[3] = Inventory.Stack.new(&"sword", 1)
	assert_bool(inv.move(2, 3)).is_false()
	# Worn and taken off again.
	assert_bool(inv.equip(0)).is_true()
	assert_int(inv.at(C.MAIN).attrs[&"damage"]).is_equal(9)
	assert_bool(inv.unequip(C.MAIN)).is_true()
	var back := -1
	for cell in Inventory.BAG_SIZE:
		if inv.at(cell) != null and inv.at(cell).attrs.get(&"damage", 0) == 9:
			back = cell
	assert_int(back).is_not_equal(-1)
	assert_object(inv.at(C.MAIN)).is_null()
	# Sorting keeps every instance.
	var before: Array = []
	for cell in Inventory.BAG_SIZE:
		if inv.at(cell) != null:
			before.append(inv.at(cell).to_dict())
	inv.sort()
	var after: Array = []
	for cell in Inventory.BAG_SIZE:
		if inv.at(cell) != null:
			after.append(inv.at(cell).to_dict())
	assert_array(after).contains_exactly_in_any_order(before)
	# Rare first among the swords.
	assert_int(inv.at(0).rarity).is_equal(2)
	assert_int(inv.at(1).rarity).is_equal(2)
	# Dropped, stored and given, the instance goes along.
	var dropped := inv.drop(0, 1)
	assert_dict(dropped.attrs).is_not_empty()
	var chest := Inventory.new()
	chest.add(&"sword", 1)
	inv.cells[0] = dropped
	assert_bool(inv.store_matching(chest)).is_true()
	var stored := 0
	for cell in Inventory.BAG_SIZE:
		var stack := chest.at(cell)
		if stack != null and stack.same(dropped):
			stored += 1
	assert_int(stored).is_equal(1)


func test_give_keeps_the_instance() -> void:
	var inventories := auto_free(Inventories.new()) as Inventories
	inventories.add_peer(1, Inventory.new())
	var sent: Array[Dictionary] = []
	inventories.changed.connect(func(_peer: int, cells: Dictionary) -> void: sent.append(cells))
	assert_int(inventories.give(1, _rare_sword())).is_equal(0)
	assert_bool(inventories.inventory(1).at(0).same(_rare_sword())).is_true()
	# The delta carries it, so the client's copy is the same.
	var copy := Inventory.new()
	copy.apply_cells(sent[0])
	assert_bool(copy.same_as(inventories.inventory(1))).is_true()


func _table(weights: Array[int]) -> LootTable:
	var table := LootTable.new()
	table.rolls = 12
	table.entries = [
		{"item": &"sword", "weight": 10, "min": 1, "max": 1, "chance": 1.0},
		{"item": &"sword_runed", "weight": 10, "min": 1, "max": 1, "chance": 1.0},
		{"item": &"bone", "weight": 10, "min": 1, "max": 3, "chance": 1.0},
	]
	table.rarity = weights
	return table


func _pile(table: LootTable, seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return table.roll(rng).map(func(stack: Inventory.Stack) -> Dictionary: return stack.to_dict())


func test_tables_roll_rarity_never_below_the_def() -> void:
	var plain := _table([])
	var epic := _table([0, 0, 0, 1])
	for seed_value in 20:
		var pile := _pile(epic, seed_value)
		assert_array(pile).is_equal(_pile(epic, seed_value))
		var ids := func(d: Dictionary) -> String: return "%s:%d" % [d["id"], d["count"]]
		# The weights change rarities, never the picks.
		assert_array(pile.map(ids)).is_equal(_pile(plain, seed_value).map(ids))
		for data: Dictionary in pile:
			var stack := Inventory.Stack.from_variant(data)
			if Items.by_id(stack.id).rolls():
				assert_int(stack.rarity).is_equal(3)
				assert_int(stack.attrs.size()).is_equal(3)
			else:
				assert_int(stack.rarity).is_equal(Items.by_id(stack.id).rarity)
		for data: Dictionary in _pile(plain, seed_value):
			var stack := Inventory.Stack.from_variant(data)
			assert_int(stack.rarity).is_equal(Items.by_id(stack.id).rarity)
			assert_int(stack.attrs.size()).is_equal(Attributes.count(stack.rarity))
