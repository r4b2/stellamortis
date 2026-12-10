extends GdUnitTestSuite
## Cures (M53 task 2): a cure ends its status kind and nothing else, at its tick, also when the
## tick is simulated again; a cure with nothing to cure is not used up.

const C := Inventory.Cell

var _body: SimPlayer
var _inventories: Inventories
var _inv: Inventory


func before_test() -> void:
	var world := auto_free(World.new(false)) as World
	add_child(world)
	_body = SimPlayer.new()
	_body.name = "Player7"
	_body.peer_id = 7
	world.players.add_child(_body)
	_inventories = auto_free(Inventories.new()) as Inventories
	_inventories.net = auto_free(Net.new()) as Net
	_inventories.world = world
	add_child(_inventories)
	_inv = Inventory.starting_kit()
	_inventories.add_peer(7, _inv)


func _sick() -> void:
	for kind in Status.COUNT:
		_body.status_meter[kind] = 300
		_body.status_left[kind] = 40


func test_each_cure_ends_its_kind_and_nothing_else() -> void:
	for id: StringName in [&"bandage", &"salve", &"warm_draught", &"antidote"]:
		var def := Items.by_id(id)
		assert_int(def.cures.size()).is_equal(1)
		_sick()
		_inv.cells[0] = Inventory.Stack.new(id, 2)
		assert_bool(_inventories.apply(7, Net.Op.USE, 0, 0)).is_true()
		var at := NetworkTime.tick + 1
		_inventories._apply_gear(at)
		for kind in Status.COUNT:
			var left := _body.status_left[kind] + _body.status_meter[kind]
			if kind == def.cures[0]:
				assert_int(left).is_equal(0)
			else:
				assert_int(left).is_equal(340)
		# A resimulated tick (older state restored) is cured again.
		_sick()
		_inventories._apply_gear(at)
		assert_int(_body.status_left[def.cures[0]]).is_equal(0)
		assert_int(_inv.at(0).count).is_equal(1)
		_inv.cells[0] = null
		# The entry ages out (the test's NetworkTime.tick stands still).
		_inventories._apply_gear(at + 61)


func test_a_cure_with_nothing_to_cure_stays() -> void:
	_inv.cells[0] = Inventory.Stack.new(&"antidote", 1)
	assert_bool(_inventories.apply(7, Net.Op.USE, 0, 0)).is_false()
	assert_int(_inv.at(0).count).is_equal(1)
