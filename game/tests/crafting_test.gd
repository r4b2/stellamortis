extends GdUnitTestSuite
## Crafting (M58 task 3): every recipe is sound data; a player at the station makes a recipe from
## the bag once and the client gets the cells; out of reach, missing materials, an unset flag
## or a full bag change nothing; the stations stand solid beside the arrival.

const SEED := 1234
const PLAYER := 1

var _world: World
var _inventories: Inventories
var _crafting: Crafting
var _player: SimPlayer
var _changed: Array[Dictionary] = []
var _notices: Array[String] = []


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
	_crafting = auto_free(Crafting.new()) as Crafting
	_crafting.world = _world
	_crafting.inventories = _inventories
	add_child(_crafting)
	_changed.clear()
	_notices.clear()
	_inventories.changed.connect(func(_id: int, cells: Dictionary) -> void: _changed.append(cells))
	_crafting.notice.connect(func(_id: int, text: String) -> void: _notices.append(text))
	_stand_at(0)


func after_test() -> void:
	Layout.set_world_seed(0)


func _bag() -> Inventory:
	return _inventories.inventory(PLAYER)


## Stands the player 1.5 m in front of a station.
func _stand_at(station: int) -> void:
	var post := Layout.station_post(station)
	var toward := Layout.arrival_spot(Layout.start_realm(), 0.0, 0.0)[0] as Vector3
	var at: Vector3 = post[0]
	_player.place(at + SimPlayer._tangent(toward - at, post[1]) * 1.5)


func test_every_recipe_is_sound() -> void:
	for id in Recipe.IDS:
		var recipe := Recipe.by_id(id)
		assert_str(String(recipe.id)).is_equal(String(id))
		assert_bool(Recipe.STATIONS.has(recipe.station)).is_true()
		assert_object(Items.by_id(recipe.output)).is_not_null()
		assert_int(recipe.count).is_between(1, Items.by_id(recipe.output).stack)
		assert_bool(recipe.inputs.is_empty()).is_false()
		for item: StringName in recipe.inputs:
			assert_object(Items.by_id(item)).is_not_null()
			assert_int(recipe.inputs[item]).is_greater(0)
	# Tier 1 has both sets, three pieces each.
	for set_id: StringName in [&"scrapiron", &"bonehide"]:
		var made := 0
		for id in Recipe.IDS:
			made += 1 if Items.by_id(Recipe.by_id(id).output).set_id == set_id else 0
		assert_int(made).is_equal(SetDef.by_id(set_id).pieces)


func test_a_recipe_takes_its_inputs_and_gives_its_output() -> void:
	_bag().add(&"wood", 10)
	assert_bool(_crafting.craft(PLAYER, &"shield_wood")).is_true()
	assert_int(_bag().count_of(&"wood")).is_equal(2)
	assert_int(_bag().count_of(&"shield_wood")).is_equal(1)
	assert_int(_changed.size()).is_equal(1)
	# Not enough for a second one.
	assert_bool(_crafting.craft(PLAYER, &"shield_wood")).is_false()
	assert_int(_bag().count_of(&"wood")).is_equal(2)
	assert_str(_notices[-1]).is_equal("Missing materials")
	# Ore to iron at the smithy, bolts by twenty at the workbench.
	_bag().add(&"iron_ore", 2)
	assert_bool(_crafting.craft(PLAYER, &"iron_scrap")).is_false()
	_stand_at(1)
	assert_bool(_crafting.craft(PLAYER, &"iron_scrap")).is_true()
	assert_int(_bag().count_of(&"iron_scrap")).is_equal(1)
	_stand_at(0)
	_bag().add(&"wood", 1)
	assert_bool(_crafting.craft(PLAYER, &"bolts")).is_true()
	assert_int(_bag().count_of(&"bolt")).is_equal(20)


func test_out_of_reach_or_an_unset_flag_changes_nothing() -> void:
	_bag().add(&"wood", 10)
	var far := Layout.station_post(0)
	_player.place((far[0] as Vector3) + SimPlayer._tangent(Vector3.FORWARD, far[1]) * 6.0)
	assert_bool(_crafting.craft(PLAYER, &"shield_wood")).is_false()
	_stand_at(0)
	var recipe := Recipe.by_id(&"shield_wood")
	recipe.needs_flag = &"warden_fallen"
	assert_bool(_crafting.craft(PLAYER, &"shield_wood")).is_false()
	recipe.needs_flag = &""
	assert_int(_bag().count_of(&"wood")).is_equal(10)
	assert_bool(_changed.is_empty()).is_true()
	assert_bool(_crafting.craft(PLAYER, &"nothing")).is_false()


func test_a_full_bag_keeps_its_inputs() -> void:
	_stand_at(1)
	for cell in Inventory.BAG_SIZE:
		_bag().cells[cell] = Inventory.Stack.new(&"iron_scrap", 1)
	assert_bool(_crafting.craft(PLAYER, &"sword")).is_false()
	assert_int(_bag().count_of(&"iron_scrap")).is_equal(Inventory.BAG_SIZE)
	assert_str(_notices[-1]).is_equal("Missing materials")
	# Two of three wood and six scrap off full stacks free no cell: the sword does not fit.
	_bag().cells[0] = Inventory.Stack.new(&"wood", 3)
	_bag().cells[1] = Inventory.Stack.new(&"iron_scrap", 50)
	_bag().cells[2] = Inventory.Stack.new(&"iron_scrap", 50)
	for cell in range(3, Inventory.BAG_SIZE):
		_bag().cells[cell] = Inventory.Stack.new(&"bone", 50)
	var before := _bag().cell_dict()
	assert_bool(_crafting.craft(PLAYER, &"sword")).is_false()
	assert_str(_notices[-1]).is_equal("Bag full")
	assert_bool(_bag().cell_dict() == before).is_true()
	assert_bool(_changed.is_empty()).is_true()
	# Taking the last wood frees its cell for the sword.
	_bag().cells[0].count = 2
	assert_bool(_crafting.craft(PLAYER, &"sword")).is_true()
	assert_int(_bag().count_of(&"sword")).is_equal(1)


func test_the_stations_stand_by_the_arrival() -> void:
	for i in Recipe.STATIONS.size():
		var post := Layout.station_post(i)
		assert_int(CraftingView.station_near(post[0])).is_equal(i)
		var arrival := Layout.arrival_spot(Layout.start_realm(), 0.0, 0.0)[0] as Vector3
		var apart := (post[0] as Vector3).distance_to(arrival)
		assert_float(apart).is_greater(Arena.STONE_RING + 2.0)
		assert_float(apart).is_less(Scatter.CLEARING - 5.0)
	assert_int(CraftingView.station_near(Layout.station_post(0)[0] * 1.01)).is_equal(-1)
	# The ray hits the workbench's solid.
	var frame := Arena.station_frame(0)
	await get_tree().physics_frame
	var from := frame.origin + frame.basis.y * 0.5 + frame.basis.z * 3.0
	var hit := Combat.ray(_world, from, frame.origin + frame.basis.y * 0.5 - frame.basis.z * 3.0)
	assert_bool(hit.is_empty()).is_false()


func test_material_tooltips_name_their_source() -> void:
	assert_str(ItemTooltip.source_text(&"wood")).is_equal("From trees and resin trees, with an axe")
	assert_str(ItemTooltip.source_text(&"stone")).is_equal(
		"From rocks, boulders, outcrops and ore veins, with a pickaxe"
	)
	assert_str(ItemTooltip.source_text(&"iron_ore")).is_equal(
		"From outcrops, with a pickaxe (tier 2)"
	)
	assert_str(ItemTooltip.source_text(&"sword")).is_equal("")


func test_a_locked_recipe_says_why() -> void:
	var recipe := Recipe.by_id(&"helm_fen")
	assert_str(StationPanel.lock_text(recipe, [])).is_equal("Needs: the Warden slain")
	assert_str(StationPanel.lock_text(recipe, [&"warden_fallen"])).is_equal("")
	assert_str(StationPanel.lock_text(Recipe.by_id(&"sword"), [])).is_equal("")
	assert_str(StationPanel.lock_text(Recipe.by_id(&"helm_forge"), [])).is_equal(
		"Needs: the drowned jotun slain"
	)


func test_stations_list_the_posts_and_built_ones() -> void:
	var list := CraftingView.stations(null, Vector3.ZERO)
	assert_int(list.size()).is_equal(Recipe.STATIONS.size())
	assert_str(list[1][1]).is_equal("smithy")
