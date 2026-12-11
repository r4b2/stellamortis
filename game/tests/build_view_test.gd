extends GdUnitTestSuite
## Build mode's pieces of the client (M67 task 2): every piece has a registered look; the piece
## wheel picks among all pieces; ground placement turns in steps about the local up; PiecesView
## draws a piece when it comes and lets go of it when it goes, and a door's leaf swings open.


func test_every_piece_has_a_look() -> void:
	var ids := Generators.ids()
	for id in PieceDef.IDS:
		assert_bool(ids.has(PieceDef.by_id(id).look)).is_true()
	assert_bool(ids.has("piece_door_leaf")).is_true()


func test_the_piece_wheel_has_a_segment_per_piece() -> void:
	var wheel := auto_free(EmoteWheel.new()) as EmoteWheel
	for id in PieceDef.IDS:
		wheel.titles.append(PieceDef.by_id(id).title)
	var count := wheel.count()
	assert_int(count).is_equal(PieceDef.IDS.size())
	assert_int(EmoteWheel.pick(Vector2(0, -100), EmoteWheel.INNER, count)).is_equal(0)
	assert_int(EmoteWheel.pick(Vector2(0, 100), EmoteWheel.INNER, count)).is_equal(
		int(count / 2.0 + 0.5)
	)
	assert_int(EmoteWheel.pick(Vector2(0, -10), EmoteWheel.INNER, count)).is_equal(-1)
	# The emote wheel is unchanged.
	assert_int((auto_free(EmoteWheel.new()) as EmoteWheel).count()).is_equal(EmoteWheel.SEGMENTS)


func test_ground_frames_stand_in_the_local_up_and_turn_in_steps() -> void:
	var up := Vector3(1, 2, 0.5).normalized()
	var flat := Pieces.ground_frame(Vector3.ONE, up, Vector3.FORWARD, 0)
	var turned := Pieces.ground_frame(Vector3.ONE, up, Vector3.FORWARD, 4)
	assert_vector(flat.basis.y).is_equal_approx(up, Vector3.ONE * 0.001)
	assert_float(flat.basis.determinant()).is_equal_approx(1.0, 0.001)
	assert_float(rad_to_deg(flat.basis.z.angle_to(turned.basis.z))).is_equal_approx(90.0, 0.01)


func test_pieces_view_draws_and_drops_pieces() -> void:
	var building := auto_free(Building.new()) as Building
	var view := PiecesView.new()
	view.building = building
	building.add_child(view)
	add_child(building)
	var door := PieceDef.IDS.find(&"door_wood")
	building._add_net([1, door, Transform3D.IDENTITY, {}])
	assert_int(view.get_child_count()).is_equal(1)
	building._set_flags(1, {"open": true})
	for i in 20:
		view._process(0.05)
	var leaf := view._leaves[1] as Node3D
	assert_float(leaf.rotation.y).is_equal_approx(-PI * 0.5, 0.01)
	building._drop(1)
	assert_bool(view._shown.has(1)).is_false()
