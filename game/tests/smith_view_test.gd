extends GdUnitTestSuite
## Upgrades and runes on the client (M59 tasks 2 and 3): what each station panel lists, the cost
## text, the tooltip's level and socket rows, the rune recipes and loot, and the smith bot's next
## piece of work.

var _none: Array[StringName] = []


func _kit() -> Inventory:
	var inv := Inventory.starting_kit()
	inv.at(Inventory.Cell.MAIN).sockets = 2
	inv.add(&"iron_scrap", 4)
	inv.add(&"wood", 1)
	inv.add(&"rune_fire", 1)
	inv.add(&"ring_ember", 1)
	return inv


func test_each_station_lists_its_work() -> void:
	var inv := _kit()
	var smithy := StationPanel.work_cells(inv, &"smithy")
	assert_int(smithy[0]).is_equal(Inventory.Cell.MAIN)
	assert_bool(smithy.has(Inventory.Cell.OFF)).is_true()
	assert_bool(smithy.has(Inventory.Cell.FLASK)).is_false()
	for cell in smithy:
		assert_bool(Upgrades.upgradable(Items.by_id(inv.at(cell).id))).is_true()
	assert_array(StationPanel.work_cells(inv, &"workbench")).is_equal([Inventory.Cell.MAIN])


func test_the_cost_text_follows_the_bag_and_the_cap() -> void:
	var inv := _kit()
	var sword := inv.at(Inventory.Cell.MAIN)
	assert_str(StationPanel.upgrade_text(sword, inv, _none)).is_equal("Iron Scrap 4/2, Wood 1/1")
	assert_bool(StationPanel.can_upgrade(sword, inv, _none)).is_true()
	sword.level = 1
	assert_bool(StationPanel.can_upgrade(sword, inv, _none)).is_false()
	assert_str(StationPanel.item_name(sword)).is_equal("Iron Sword +1")
	sword.level = 2
	assert_str(StationPanel.upgrade_text(sword, inv, _none)).is_equal(
		"The forge can do no more yet"
	)
	sword.level = Tuning.data().upgrade_max
	assert_str(StationPanel.upgrade_text(sword, inv, _none)).is_equal("As good as it gets")


func test_the_tooltip_shows_level_sockets_and_rune_sides() -> void:
	var sword := Inventory.Stack.new(&"sword", 1)
	sword.level = 2
	sword.sockets = 2
	sword.runes = [&"rune_fire"]
	var rows := ItemTooltip.socket_rows(sword)
	assert_str(rows[0]["value"]).is_equal("2/%d" % Tuning.data().upgrade_max)
	assert_str(rows[-1]["value"]).is_equal("Kaun Rune, empty")
	# The rune's damage is among the attributes.
	var names := ItemTooltip.attribute_rows(sword, null).map(
		func(row: Dictionary) -> String: return row["name"]
	)
	assert_array(names).contains(["+4 fire damage"])
	var rune := ItemTooltip.socket_rows(Inventory.Stack.new(&"rune_fire", 1))
	assert_str(rune[0]["value"]).is_equal("+4 fire damage")
	assert_str(rune[1]["value"]).is_equal("+3 fire resistance")
	assert_bool(ItemTooltip.socket_rows(Inventory.Stack.new(&"ring_ember", 1)).is_empty()).is_true()


func test_runes_come_from_loot_and_the_workbench() -> void:
	var found := {}
	for table_id: StringName in [&"barrow_elite", &"warden", &"chest_elite", &"swordsman"]:
		for entry: Dictionary in LootTable.by_id(table_id).entries:
			found[entry["item"]] = true
	for id: StringName in [
		&"rune_fire", &"rune_frost", &"rune_spirit", &"rune_stone", &"rune_wind"
	]:
		assert_bool(found.has(id)).override_failure_message(String(id)).is_true()
	assert_bool(found.has(Upgrades.CHISEL)).is_true()
	assert_bool(found.has(Upgrades.DUST)).is_true()
	for id: StringName in [&"rune_stone", &"rune_fire"]:
		var recipe := Recipe.by_id(id)
		assert_str(String(recipe.station)).is_equal("workbench")
		assert_bool(recipe.inputs.has(Upgrades.DUST)).is_true()


func test_the_smith_bot_upgrades_then_sets_runes() -> void:
	var inv := _kit()
	var smithy := Recipe.STATIONS.find(&"smithy")
	var workbench := Recipe.STATIONS.find(&"workbench")
	assert_array(BotSmith.next(inv, _none)).is_equal([Net.SmithOp.UPGRADE, smithy, 0])
	inv.at(Inventory.Cell.MAIN).level = 1
	var rune_cell := -1
	for cell in Inventory.BAG_SIZE:
		if inv.at(cell) != null and inv.at(cell).id == &"rune_fire":
			rune_cell = cell
	assert_array(BotSmith.next(inv, _none)).is_equal([Net.SmithOp.SOCKET, workbench, rune_cell])
	inv.at(Inventory.Cell.MAIN).runes = [&"rune_fire", &"rune_fire"]
	assert_bool(BotSmith.next(inv, _none).is_empty()).is_true()
