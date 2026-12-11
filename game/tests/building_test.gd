extends GdUnitTestSuite
## Base building (M67 task 1): pieces are sound data; a player places a piece for its cost, the
## next one snaps into the first one's frame; overlaps, reach, the budget and missing materials
## are refused; removal refunds; pieces survive the world file and reach a late joiner by cell;
## doors, beds and built stations; a player stands on a placed floor through re-simulated ticks.

const SEED := 1234
const PLAYER := 1
const LATE := 2
const DELTA := 1.0 / 30.0

var _world: World
var _inventories: Inventories
var _building: Building
var _player: SimPlayer
var _sent: Array = []
var _notices: Array[String] = []
## A spot on the ground 30 m from the arrival and its up.
var _spot := Vector3.ZERO
var _up := Vector3.UP


func before_test() -> void:
	_world = auto_free(World.new(false)) as World
	add_child(_world)
	_world.build(SEED, "test")
	_inventories = auto_free(Inventories.new()) as Inventories
	_inventories.net = auto_free(Net.new()) as Net
	_inventories.world = _world
	add_child(_inventories)
	_building = _world.building
	_building.inventories = _inventories
	_building.server = true
	_sent.clear()
	_notices.clear()
	_building.relayed.connect(
		func(peer: int, method: StringName, args: Array) -> void:
			_sent.append([peer, method, args])
			if method == &"notice":
				_notices.append(args[0])
	)
	var at := Layout.arrival_spot(Layout.start_realm(), 30.0, 30.0)
	_spot = at[0]
	_up = at[1]
	_player = _add_player(PLAYER, _spot - SimPlayer._tangent(Vector3.BACK, _up) * 3.0)
	_inventories.add_peer(PLAYER, Inventory.new(), "p1")
	_building.join(PLAYER, "p1")
	_bag().add(&"wood", 60)


func after_test() -> void:
	Layout.set_world_seed(0)


func _add_player(peer: int, at: Vector3) -> SimPlayer:
	var body := auto_free(SimPlayer.new()) as SimPlayer
	body.peer_id = peer
	body.name = "Player%d" % peer
	_world.players.add_child(body)
	body.place(at)
	return body


func _bag() -> Inventory:
	return _inventories.inventory(PLAYER)


func _first_floor() -> Transform3D:
	return Pieces.ground_frame(_spot, _up, SimPlayer._tangent(Vector3.BACK, _up), 0)


func test_every_piece_is_sound() -> void:
	for id in PieceDef.IDS:
		var def := PieceDef.by_id(id)
		assert_str(String(def.id)).is_equal(String(id))
		assert_str(def.title).is_not_empty()
		assert_str(def.look).is_not_empty()
		assert_bool(def.snaps.is_empty()).is_false()
		assert_bool(def.cost.is_empty()).is_false()
		for item: StringName in def.cost:
			assert_object(Items.by_id(item)).is_not_null()
		assert_bool(def.use in [&"", &"door", &"bed", &"chest"] or Recipe.STATIONS.has(def.use))
		assert_float(def.health).is_greater(0.0)
	# A ramp's top snap lies on the top face of its box.
	var stairs := PieceDef.by_id(&"stairs_wood")
	var top := stairs.snaps[3]
	var box := stairs.box_frame()
	assert_float(absf((box.affine_inverse() * top).y - stairs.size.y * 0.5)).is_less(0.05)


func test_a_piece_costs_its_materials_and_the_next_one_snaps() -> void:
	var first := _building.place(PLAYER, &"floor_wood", _first_floor())
	assert_int(first).is_greater(0)
	assert_int(_bag().count_of(&"wood")).is_equal(58)
	var floor_t := _building.pieces.at(first).transform
	# Aimed near the floor's +X edge: the next floor lies beside it, in its frame.
	var aim := floor_t * Vector3(1.2, 0.0, 0.1)
	var snapped: Variant = _building.pieces.snap(PieceDef.by_id(&"floor_wood"), aim, 0)
	assert_bool(snapped is Transform3D).is_true()
	var next: Transform3D = snapped
	assert_vector(next.origin).is_equal_approx(floor_t * Vector3(2, 0, 0), Vector3.ONE * 0.01)
	assert_vector(next.basis.y).is_equal_approx(floor_t.basis.y, Vector3.ONE * 0.001)
	assert_int(_building.place(PLAYER, &"floor_wood", next)).is_greater(0)
	# A wall stands on its foot on the floor's edge, upright in the floor's frame.
	var wall: Variant = _building.pieces.snap(
		PieceDef.by_id(&"wall_wood"), floor_t * Vector3(0, 0.1, -0.9), 0
	)
	assert_vector((wall as Transform3D).origin).is_equal_approx(
		floor_t * Vector3(0, 0, -1), Vector3.ONE * 0.01
	)
	assert_int(_building.place(PLAYER, &"wall_wood", wall)).is_greater(0)
	# Nothing near: no snap.
	(
		assert_object(_building.pieces.snap(PieceDef.by_id(&"wall_wood"), _spot + _up * 20, 0))
		. is_null()
	)
	(
		assert_int(_sent.filter(func(s: Array) -> bool: return s[1] == &"piece_placed").size())
		. is_equal(3)
	)


func test_overlap_reach_budget_and_materials_are_refused() -> void:
	var t := _first_floor()
	assert_int(_building.place(PLAYER, &"floor_wood", t)).is_greater(0)
	assert_int(_building.place(PLAYER, &"floor_wood", t)).is_equal(0)
	var half := Transform3D(t.basis, t * Vector3(1, 0, 0))
	assert_int(_building.place(PLAYER, &"floor_wood", half)).is_equal(0)
	assert_str(_notices.back()).is_equal("Something is in the way")
	# A wall through the player.
	var through := Pieces.ground_frame(_player.global_position, _up, Vector3.FORWARD, 0)
	assert_int(_building.place(PLAYER, &"wall_wood", through)).is_equal(0)
	# Out of reach.
	var far := Transform3D(t.basis, t.origin + t.basis.x * 30)
	assert_int(_building.place(PLAYER, &"floor_wood", far)).is_equal(0)
	# Not paid for.
	var beside := Transform3D(t.basis, t * Vector3(-2, 0, 0))
	assert_int(_building.place(PLAYER, &"floor_stone", beside)).is_equal(0)
	assert_str(_notices.back()).is_equal("Missing materials")
	# The budget.
	var tuning := Tuning.data()
	var budget := tuning.piece_budget
	tuning.piece_budget = 1
	assert_int(_building.place(PLAYER, &"floor_wood", beside)).is_equal(0)
	tuning.piece_budget = budget
	assert_int(_building.place(PLAYER, &"floor_wood", beside)).is_greater(0)
	# Not a frame.
	var squashed := Transform3D(t.basis.scaled(Vector3(1, 0, 1)), t.origin)
	assert_int(_building.place(PLAYER, &"floor_wood", squashed)).is_equal(0)


func test_removal_refunds_the_whole_cost() -> void:
	var id := _building.place(PLAYER, &"wall_wood", _first_floor())
	assert_int(_bag().count_of(&"wood")).is_equal(56)
	assert_bool(_building.remove(PLAYER, id)).is_true()
	assert_int(_bag().count_of(&"wood")).is_equal(60)
	assert_object(_building.pieces.at(id)).is_null()
	assert_int(_building.get_child_count()).is_equal(0)
	assert_bool(_building.remove(PLAYER, id)).is_false()


func test_pieces_survive_the_world_file() -> void:
	var floor_id := _building.place(PLAYER, &"floor_wood", _first_floor())
	_bag().add(&"hide", 4)
	var on_floor: Transform3D = _building.pieces.snap(PieceDef.by_id(&"bed"), _spot, 1)
	var bed := _building.place(PLAYER, &"bed", on_floor)
	assert_int(bed).is_greater(0)
	assert_bool(_building.use(PLAYER, bed)).is_true()
	_world.add_spawner()
	var data := WorldSave.capture(_world, WorldObjects.new(), 0.0, [], [], {}, _building.pieces)
	assert_int(int(data["version"])).is_equal(4)
	var json: Variant = JSON.parse_string(JSON.stringify(data))
	var back := Pieces.from_dict((json as Dictionary)["pieces"])
	assert_int(back.size()).is_equal(2)
	assert_int(back.next_id).is_equal(_building.pieces.next_id)
	assert_vector(back.at(floor_id).transform.origin).is_equal_approx(
		_building.pieces.at(floor_id).transform.origin, Vector3.ONE * 0.001
	)
	assert_str(back.at(bed).flags.get("owner", "")).is_equal("p1")
	# Junk is skipped, not thrown.
	assert_int(Pieces.from_dict({"entries": {"1": {"piece": "nope"}, "x": 3}}).size()).is_equal(0)
	assert_int(Pieces.from_dict("broken").size()).is_equal(0)


func test_a_late_joiner_gets_the_pieces_around_it_by_cell() -> void:
	var near := _building.place(PLAYER, &"floor_wood", _first_floor())
	# One piece far away, in a cell nobody stands by.
	var far_t := Transform3D(_first_floor().basis, _spot + _up * (Pieces.CELL * 5))
	var far := _building.pieces.add(PieceDef.IDS.find(&"floor_wood"), far_t)
	_add_player(LATE, _spot + SimPlayer._tangent(Vector3.FORWARD, _up) * 4.0)
	_sent.clear()
	_building.join(LATE, "p2")
	var got := {}
	for s: Array in _sent:
		if s[0] == LATE and s[1] == &"pieces":
			for data: Array in s[2][0]:
				got[data[0]] = data
	assert_bool(got.has(near)).is_true()
	assert_bool(got.has(far)).is_false()
	# A client's Building takes them in and stands their bodies.
	var client := auto_free(Building.new()) as Building
	for data: Array in got.values():
		client._add_net(data)
	assert_int(client.pieces.size()).is_equal(1)
	assert_int(client.get_child_count()).is_equal(1)
	# Walking there sends that cell once, not again.
	(_world.player(LATE) as SimPlayer).place(far_t.origin)
	_sent.clear()
	_building.stream()
	_building.stream()
	var batches := _sent.filter(func(s: Array) -> bool: return s[0] == LATE and s[1] == &"pieces")
	assert_int(batches.size()).is_equal(1)


func test_a_door_opens_and_a_bed_is_where_its_owner_wakes() -> void:
	var door := _building.place(PLAYER, &"door_wood", _first_floor())
	var body := _building.get_child(0) as StaticBody3D
	assert_bool(_building.use(PLAYER, door)).is_true()
	assert_bool((body.get_child(0) as CollisionShape3D).disabled).is_true()
	assert_bool(_building.use(PLAYER, door)).is_true()
	assert_bool((body.get_child(0) as CollisionShape3D).disabled).is_false()
	_bag().add(&"hide", 8)
	var bed_t := Transform3D(_first_floor().basis, _first_floor() * Vector3(0, 0, 4))
	var bed := _building.place(PLAYER, &"bed", bed_t)
	assert_int(bed).is_greater(0)
	assert_object(Building.bed_spot(_player)).is_null()
	assert_bool(_building.use(PLAYER, bed)).is_true()
	var spot: Variant = Building.bed_spot(_player)
	assert_float((spot as Vector3).distance_to(bed_t.origin)).is_less(2.0)
	assert_float(Shrines.respawn_point(_player).distance_to(bed_t.origin)).is_less(2.0)
	assert_float(Shrines.spawn_of(_world.shrines, PLAYER).distance_to(bed_t.origin)).is_less(2.0)
	# A second bed takes over; the first is free again.
	var other := _building.place(PLAYER, &"bed", Transform3D(bed_t.basis, bed_t * Vector3(3, 0, 0)))
	_building.use(PLAYER, other)
	assert_dict(_building.pieces.at(bed).flags).is_empty()
	assert_int(_building.beds[PLAYER]).is_equal(other)
	# The owner comes back in another session and still wakes there.
	_building.leave(PLAYER)
	_building.join(PLAYER, "p1")
	assert_int(_building.beds[PLAYER]).is_equal(other)
	# Taking it down sends the player back to the shrines.
	_building.remove(PLAYER, other)
	assert_object(Building.bed_spot(_player)).is_null()


func test_a_built_workbench_is_a_station() -> void:
	assert_bool(Crafting.in_reach(_player, &"workbench")).is_false()
	_bag().add(&"wood", 10)
	var t := Transform3D(_first_floor().basis, _player.global_position + _first_floor().basis.z * 2)
	assert_int(_building.place(PLAYER, &"workbench", t)).is_greater(0)
	assert_bool(Crafting.in_reach(_player, &"workbench")).is_true()
	assert_bool(Crafting.in_reach(_player, &"smithy")).is_false()


## A floor placed in the air: a player on it stays on it, and ticks replayed from a saved state
## (what netfox does in rollback) end where they ended the first time.
func test_a_player_stands_on_a_placed_floor_through_resimulated_ticks() -> void:
	var stage := auto_free(Node3D.new()) as Node3D
	add_child(stage)
	FlatGround.add(stage)
	var building := Building.new()
	stage.add_child(building)
	var t := Pieces.ground_frame(Vector3(0, 5, 0), Vector3.UP, Vector3.BACK, 0)
	var floor_def := PieceDef.IDS.find(&"floor_wood")
	for x in range(-1, 2):
		for z in range(-1, 2):
			var at := Transform3D(t.basis, t * Vector3(x * 2, 0, z * 2))
			building._add_net([building.pieces.next_id, floor_def, at, {}])
	var body := SimPlayer.new()
	stage.add_child(body)
	body.place(Vector3(0, 5.05, 0))
	for i in 10:
		await get_tree().physics_frame
		body.step(Vector2.ZERO, 0.0, 0, DELTA)
	assert_float(body.global_position.y).is_equal_approx(5.0, 0.1)
	assert_bool(body.grounded).is_true()
	var saved := {}
	for property: String in SimPlayer.STATE:
		saved[property] = body.get(property)
	for i in 10:
		await get_tree().physics_frame
		body.step(Vector2(1, 0), 0.0, 0, DELTA)
	var first := body.global_position
	for property: String in saved:
		body.set(property, saved[property])
	for i in 10:
		await get_tree().physics_frame
		body.step(Vector2(1, 0), 0.0, 0, DELTA)
	assert_vector(body.global_position).is_equal_approx(first, Vector3.ONE * 0.01)
	assert_float(body.global_position.y).is_equal_approx(5.0, 0.1)
