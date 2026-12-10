extends GdUnitTestSuite
## Upgrades and runes (M59 task 1): costs and the station cap; each piece of station work at its
## station, refused out of reach, without materials or past the cap; the combat numbers move;
## a stack with every instance field survives deltas, files and JSON, and old dicts read plain.

const SEED := 1234
const PLAYER := 1
const WORKBENCH := 0
const SMITHY := 1

var _world: World
var _inventories: Inventories
var _smithing: Smithing
var _player: SimPlayer
var _changed: Array[Dictionary] = []
var _notices: Array[String] = []
var _done: Array[int] = []


func before_test() -> void:
	_world = auto_free(World.new(false)) as World
	add_child(_world)
	_world.build(SEED, "test")
	_player = auto_free(SimPlayer.new()) as SimPlayer
	_player.peer_id = PLAYER
	_player.name = "Player%d" % PLAYER
	_world.players.add_child(_player)
	_inventories = auto_free(Inventories.new()) as Inventories
	_inventories.net = auto_free(Net.new()) as Net
	_inventories.world = _world
	add_child(_inventories)
	_inventories.add_peer(PLAYER, Inventory.new())
	_smithing = auto_free(Smithing.new()) as Smithing
	_smithing.world = _world
	_smithing.inventories = _inventories
	_smithing.rng.seed = 59
	add_child(_smithing)
	_changed.clear()
	_notices.clear()
	_done.clear()
	_inventories.changed.connect(func(_id: int, cells: Dictionary) -> void: _changed.append(cells))
	_smithing.notice.connect(func(_id: int, text: String) -> void: _notices.append(text))
	_smithing.smithed.connect(func(_id: int, op: int, _cell: int) -> void: _done.append(op))
	_stand_at(SMITHY)


func after_test() -> void:
	_world.encounter.phase = Encounter.Phase.IDLE
	Layout.set_world_seed(0)


func _bag() -> Inventory:
	return _inventories.inventory(PLAYER)


func _stand_at(station: int) -> void:
	var post := Layout.station_post(station)
	var toward := Layout.arrival_spot(Layout.start_realm(), 0.0, 0.0)[0] as Vector3
	var at: Vector3 = post[0]
	_player.place(at + SimPlayer._tangent(toward - at, post[1]) * 1.5)


func _smith(op: int, cell: int, arg := 0) -> bool:
	return _smithing.smith(PLAYER, op, cell, arg)


func test_costs_rise_and_the_cap_follows_the_bosses() -> void:
	var sword := Items.by_id(&"sword")
	assert_bool(Upgrades.upgradable(sword)).is_true()
	assert_bool(Upgrades.upgradable(Items.by_id(&"ring_ember"))).is_false()
	assert_bool(Upgrades.upgradable(Items.by_id(&"gravebinder"))).is_false()
	assert_dict(Upgrades.cost(sword, 0)).is_equal({&"iron_scrap": 2, &"wood": 1})
	assert_dict(Upgrades.cost(sword, 2)).is_equal({&"iron_scrap": 6, &"wood": 3})
	var none: Array[StringName] = []
	var warden: Array[StringName] = [&"warden_fallen"]
	assert_int(Upgrades.cap(none)).is_equal(2)
	assert_int(Upgrades.cap(warden)).is_equal(Tuning.data().upgrade_max)
	# Every gear item names known materials; runes have both sides.
	for id in Items.IDS:
		var def := Items.by_id(id)
		if def == null:
			continue
		for item: StringName in def.upgrade:
			assert_object(Items.by_id(item)).is_not_null()
		if Upgrades.is_rune(def):
			assert_bool(def.rune_weapon.is_empty() or def.rune_armor.is_empty()).is_false()
			for key: StringName in def.rune_weapon.keys() + def.rune_armor.keys():
				assert_object(Attributes.by_id(key)).is_not_null()


func test_an_upgrade_takes_materials_up_to_the_cap() -> void:
	_bag().cells[Inventory.Cell.MAIN] = Inventory.Stack.new(&"sword", 1)
	_bag().add(&"iron_scrap", 15)
	_bag().add(&"wood", 10)
	var before := Stats.of(_bag()).melee_scale
	assert_bool(_smith(Net.SmithOp.UPGRADE, Inventory.Cell.MAIN)).is_true()
	assert_bool(_smith(Net.SmithOp.UPGRADE, Inventory.Cell.MAIN)).is_true()
	assert_int(_bag().at(Inventory.Cell.MAIN).level).is_equal(2)
	assert_int(_bag().count_of(&"iron_scrap")).is_equal(15 - 2 - 4)
	assert_int(_bag().count_of(&"wood")).is_equal(10 - 1 - 2)
	assert_float(Stats.of(_bag()).melee_scale).is_equal_approx(before + 0.12, 0.0001)
	assert_float(Stats.of(_bag()).ranged_scale).is_equal_approx(1.0, 0.0001)
	assert_array(_done).is_equal([Net.SmithOp.UPGRADE, Net.SmithOp.UPGRADE])
	assert_int(_changed.size()).is_equal(2)
	assert_int(_changed[0][Inventory.Cell.MAIN]["level"]).is_equal(1)
	# The cap until the Warden falls; after it, two more.
	assert_bool(_smith(Net.SmithOp.UPGRADE, Inventory.Cell.MAIN)).is_false()
	assert_str(_notices[-1]).is_equal("The forge can do no more yet")
	_world.encounter.phase = Encounter.Phase.CLEARED
	assert_bool(_smith(Net.SmithOp.UPGRADE, Inventory.Cell.MAIN)).is_true()
	assert_bool(_smith(Net.SmithOp.UPGRADE, Inventory.Cell.MAIN)).is_false()
	assert_str(_notices[-1]).is_equal("Missing materials")
	assert_int(_bag().at(Inventory.Cell.MAIN).level).is_equal(3)


func test_station_work_needs_its_station_and_the_materials() -> void:
	_bag().cells[0] = Inventory.Stack.new(&"chest_scrap", 1)
	_bag().cells[1] = Inventory.Stack.new(&"rune_fire", 2)
	_bag().at(0).sockets = 2
	_bag().add(&"iron_scrap", 1)
	assert_bool(_smith(Net.SmithOp.UPGRADE, 0)).is_false()
	assert_str(_notices[-1]).is_equal("Missing materials")
	assert_int(_bag().count_of(&"iron_scrap")).is_equal(1)
	# Runes are the workbench's.
	assert_bool(_smith(Net.SmithOp.SOCKET, 0, 1)).is_false()
	_stand_at(WORKBENCH)
	_bag().add(&"iron_scrap", 1)
	assert_bool(_smith(Net.SmithOp.UPGRADE, 0)).is_false()
	assert_bool(_smith(Net.SmithOp.SOCKET, 0, 1)).is_true()
	var far := Layout.station_post(WORKBENCH)
	_player.place((far[0] as Vector3) + SimPlayer._tangent(Vector3.FORWARD, far[1]) * 6.0)
	assert_bool(_smith(Net.SmithOp.SOCKET, 0, 1)).is_false()
	assert_int(_bag().at(0).runes.size()).is_equal(1)
	assert_bool(_smith(Net.SmithOp.UPGRADE, 99)).is_false()


func test_upgrades_raise_armor_and_the_block() -> void:
	var inv := _bag()
	inv.cells[Inventory.Cell.CHEST] = Inventory.Stack.new(&"chest_scrap", 1)
	inv.cells[Inventory.Cell.OFF] = Inventory.Stack.new(&"shield_iron", 1)
	var armor := Loadout.of(inv).armor
	var shield := Items.index(&"shield_iron")
	var block := Loadout.block_share(shield, Stats.of(inv).block)
	inv.at(Inventory.Cell.CHEST).level = 4
	inv.at(Inventory.Cell.OFF).level = 2
	var share := Items.by_id(&"chest_scrap").defense * Tuning.data().upgrade_armor * 4
	assert_int(Loadout.of(inv).armor).is_equal(armor + roundi(share))
	var t := Tuning.data()
	var upgraded := Loadout.block_share(shield, Stats.of(inv).block)
	assert_float(upgraded).is_equal_approx(minf(block + 2 * t.upgrade_block, t.block_cap), 0.0001)
	# The player wears the server's numbers after the next step.
	_inventories.edited(PLAYER, {})
	_inventories._apply_gear(0)
	assert_int(_player.armor).is_equal(Loadout.of(inv).armor)
	assert_float(_player.block_share()).is_equal_approx(upgraded, 0.0001)


func test_runes_add_their_side_and_come_out() -> void:
	_stand_at(WORKBENCH)
	var inv := _bag()
	inv.cells[Inventory.Cell.MAIN] = Inventory.Stack.new(&"sword", 1)
	inv.at(Inventory.Cell.MAIN).sockets = 1
	inv.cells[Inventory.Cell.CHEST] = Inventory.Stack.new(&"chest_scrap", 1)
	inv.at(Inventory.Cell.CHEST).sockets = 1
	inv.cells[0] = Inventory.Stack.new(&"rune_fire", 3)
	assert_bool(_smith(Net.SmithOp.SOCKET, Inventory.Cell.MAIN, 0)).is_true()
	assert_bool(_smith(Net.SmithOp.SOCKET, Inventory.Cell.CHEST, 0)).is_true()
	assert_bool(_smith(Net.SmithOp.SOCKET, Inventory.Cell.MAIN, 0)).is_false()
	assert_str(_notices[-1]).is_equal("No free socket")
	assert_int(inv.count_of(&"rune_fire")).is_equal(1)
	var stats := Stats.of(inv)
	assert_float(stats.melee_added.get(Combat.DamageType.FIRE, 0.0)).is_equal(4.0)
	assert_float(stats.ranged_added.get(Combat.DamageType.FIRE, 0.0)).is_equal(0.0)
	assert_float(stats.resist.get(Combat.DamageType.FIRE, 0.0)).is_equal(3.0)
	# Without the chisel a rune crumbles; with it, it comes back.
	assert_bool(_smith(Net.SmithOp.UNSOCKET, Inventory.Cell.MAIN, 0)).is_true()
	assert_int(inv.count_of(&"rune_fire")).is_equal(1)
	assert_bool(inv.at(Inventory.Cell.MAIN).runes.is_empty()).is_true()
	inv.add(&"rune_chisel", 1)
	assert_bool(_smith(Net.SmithOp.UNSOCKET, Inventory.Cell.CHEST, 0)).is_true()
	assert_int(inv.count_of(&"rune_fire")).is_equal(2)
	assert_int(inv.count_of(&"rune_chisel")).is_equal(1)
	assert_bool(_smith(Net.SmithOp.UNSOCKET, Inventory.Cell.CHEST, 0)).is_false()
	# Only runes go into sockets.
	inv.cells[1] = Inventory.Stack.new(&"wood", 1)
	assert_bool(_smith(Net.SmithOp.SOCKET, Inventory.Cell.MAIN, 1)).is_false()


func test_salvage_returns_materials_and_dust() -> void:
	var inv := _bag()
	var chest := Inventory.Stack.new(&"chest_scrap", 1)
	chest.level = 2
	chest.sockets = 1
	chest.runes = [&"rune_stone"]
	inv.cells[5] = chest
	# Half of the recipe (10 scrap, 2 hide) and of levels 1 and 2 (2 and 4 scrap), the rune's dust.
	var parts := {&"iron_scrap": 8, &"hide": 1, &"rune_dust": 2}
	assert_dict(Upgrades.salvage(chest)).is_equal(parts)
	assert_bool(_smith(Net.SmithOp.SALVAGE, 5)).is_true()
	assert_object(inv.at(5)).is_null()
	for item: StringName in parts:
		assert_int(inv.count_of(item)).is_equal(parts[item])
	# Worn gear and materials are not broken down; loot without a recipe gives its upgrade cost.
	inv.cells[Inventory.Cell.MAIN] = Inventory.Stack.new(&"sword_runed", 1)
	assert_bool(_smith(Net.SmithOp.SALVAGE, Inventory.Cell.MAIN)).is_false()
	assert_bool(_smith(Net.SmithOp.SALVAGE, 0)).is_false()
	var loot := Inventory.Stack.new(&"sword_runed", 1)
	assert_dict(Upgrades.salvage(loot)).is_equal({&"iron_scrap": 2, &"wood": 1})


func test_a_full_bag_keeps_the_salvaged_item() -> void:
	var inv := _bag()
	for cell in Inventory.BAG_SIZE:
		inv.cells[cell] = Inventory.Stack.new(&"bone", 50)
	var chest := Inventory.Stack.new(&"chest_scrap", 1)
	chest.sockets = 1
	chest.runes = [&"rune_stone"]
	inv.cells[0] = chest
	var before := inv.cell_dict()
	assert_bool(_smith(Net.SmithOp.SALVAGE, 0)).is_false()
	assert_str(_notices[-1]).is_equal("Bag full")
	assert_bool(inv.cell_dict() == before).is_true()


func test_a_reroll_waits_for_the_warden_and_replaces_one() -> void:
	var inv := _bag()
	var def := Items.by_id(&"sword_runed")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	inv.cells[0] = Inventory.Stack.new(&"sword_runed", 1, 3, Attributes.roll(def, 3, rng))
	inv.add(&"rune_dust", 10)
	inv.add(&"iron_scrap", 10)
	var first: StringName = inv.at(0).attrs.keys()[0]
	var kept: Dictionary = inv.at(0).attrs.duplicate()
	kept.erase(first)
	var index := Attributes.IDS.find(first)
	assert_bool(_smith(Net.SmithOp.REROLL, 0, index)).is_false()
	assert_str(_notices[-1]).is_equal("Not yet: the realm's lord still stands")
	_world.encounter.phase = Encounter.Phase.CLEARED
	assert_bool(_smith(Net.SmithOp.REROLL, 0, index)).is_true()
	var now := inv.at(0).attrs
	assert_int(now.size()).is_equal(3)
	for id: StringName in kept:
		assert_int(now[id]).is_equal(kept[id])
	assert_int(inv.count_of(&"rune_dust")).is_equal(7)
	assert_int(inv.count_of(&"iron_scrap")).is_equal(8)
	# Not an attribute it holds: nothing.
	var missing := Attributes.IDS.find(&"second_wind")
	assert_bool(_smith(Net.SmithOp.REROLL, 0, missing)).is_false()


func test_every_field_survives_deltas_files_and_json() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var stack := Inventory.Stack.new(&"sword", 1, 2, Attributes.roll(Items.by_id(&"sword"), 2, rng))
	stack.level = 3
	stack.sockets = 2
	stack.runes = [&"rune_fire", &"rune_stone"]
	var back := Inventory.Stack.from_variant(JSON.parse_string(JSON.stringify(stack.to_dict())))
	assert_bool(back.same(stack)).is_true()
	assert_bool(back.copy(1).same(stack)).is_true()
	var inv := Inventory.new()
	inv.cells[Inventory.Cell.MAIN] = stack
	var read := Inventory.from_dict(JSON.parse_string(JSON.stringify(inv.to_dict())))
	assert_bool(read.same_as(inv)).is_true()
	var copy := Inventory.new()
	copy.apply_cells(inv.changes_since({}))
	assert_bool(copy.same_as(inv)).is_true()
	# The world's objects keep them too (drops and graves in the world file).
	var objects := WorldObjects.new()
	var id := objects.add_drop(stack.copy(1), Vector3.ZERO, Vector3.UP, 0.0)
	var loaded := WorldObjects.from_dict(JSON.parse_string(JSON.stringify(objects.to_dict())))
	assert_bool(loaded.at(id).stack().same(stack)).is_true()
	# An item the merge must not join: another level.
	var other := stack.copy(1)
	other.level = 2
	assert_bool(other.same(stack)).is_false()


func test_old_and_broken_dicts_read_plain() -> void:
	var old := Inventory.Stack.from_variant({"id": "sword", "count": 1})
	assert_int(old.level).is_equal(0)
	assert_int(old.sockets).is_equal(0)
	assert_dict(old.to_dict()).is_equal({"id": "sword", "count": 1})
	var bad := (
		Inventory
		. Stack
		. from_variant(
			{
				"id": "sword",
				"count": 1,
				"level": 99,
				"sockets": 7,
				"runes": ["sword", "rune_fire", 3, "rune_frost", "rune_wind"],
			}
		)
	)
	assert_int(bad.level).is_equal(Tuning.data().upgrade_max)
	assert_int(bad.sockets).is_equal(Upgrades.MAX_SOCKETS)
	assert_array(bad.runes).is_equal([&"rune_fire", &"rune_frost"])
	var ring := Inventory.Stack.from_variant(
		{"id": "ring_ember", "count": 1, "level": 2, "sockets": 1, "runes": ["rune_fire"]}
	)
	assert_int(ring.level).is_equal(0)
	assert_int(ring.sockets).is_equal(0)
	assert_bool(ring.runes.is_empty()).is_true()
	var nan := Inventory.Stack.from_variant({"id": "sword", "count": 1, "level": NAN})
	assert_int(nan.level).is_equal(0)


func test_loot_and_crafts_roll_sockets_in_range() -> void:
	var table := LootTable.by_id(&"chest_elite")
	var t := Tuning.data()
	var seen := {}
	for i in 60:
		var rng := RandomNumberGenerator.new()
		rng.seed = i
		for stack in table.roll(rng):
			var def := Items.by_id(stack.id)
			if not Upgrades.socketable(def):
				assert_int(stack.sockets).is_equal(0)
				continue
			assert_int(stack.sockets).is_between(
				t.socket_low[stack.rarity], t.socket_high[stack.rarity]
			)
			seen[stack.sockets] = true
	assert_bool(seen.size() >= 2).is_true()


func test_reroll_never_doubles_an_attribute() -> void:
	var def := Items.by_id(&"chest_chain")
	for i in 40:
		var rng := RandomNumberGenerator.new()
		rng.seed = i
		var attrs := Attributes.roll(def, 3, rng)
		var replaced: StringName = attrs.keys()[i % attrs.size()]
		var after := Attributes.reroll(def, 3, attrs, replaced, rng)
		assert_int(after.size()).is_equal(attrs.size())
		assert_dict(Attributes.clean(def, 3, after)).is_equal(after)
