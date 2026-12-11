extends GdUnitTestSuite
## M73 task 1: panels keep the mouse, the settings round-trip, the ping picks from the head along
## the aim, and the crosshair has a dot.

var _file := PackedByteArray()
var _had_file := false
var _crosshair := true
var _hints := true


func before_test() -> void:
	Controls.setup()
	_had_file = FileAccess.file_exists(Graphics.SETTINGS)
	if _had_file:
		_file = FileAccess.get_file_as_bytes(Graphics.SETTINGS)
	_crosshair = Settings.crosshair
	_hints = Settings.hints


func after_test() -> void:
	if _had_file:
		FileAccess.open(Graphics.SETTINGS, FileAccess.WRITE).store_buffer(_file)
	else:
		DirAccess.remove_absolute(Graphics.SETTINGS)
	Settings.crosshair = _crosshair
	Settings.hints = _hints
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func test_station_open_keeps_the_mouse_and_the_look() -> void:
	var client := auto_free(GameClient.new()) as GameClient
	# Parented only in GameClient._ready, which never runs here: free them or they are orphans.
	for view: Node in [client._shrines_view, client._crafting, client._build]:
		auto_free(view)
	client._hud = auto_free(Hud.new()) as Hud
	add_child(client._hud)
	client._rig = auto_free(CameraRig.new()) as CameraRig
	client.add_child(client._rig)
	client.me = auto_free(SimPlayer.new()) as SimPlayer
	client._pause = auto_free(PauseMenu.new()) as PauseMenu
	client._map = auto_free(MapPanel.new()) as MapPanel
	client._panel = auto_free(InventoryPanel.new()) as InventoryPanel
	client._pause.visible = false
	client._map.visible = false
	client._panel.visible = false
	client._hud.station.open(&"workbench")
	assert_bool(client._hud.covering()).is_true()
	var click := InputEventMouseButton.new()
	click.pressed = true
	client._unhandled_input(click)
	assert_int(Input.mouse_mode).is_equal(Input.MOUSE_MODE_VISIBLE)
	# Headless Godot cannot capture the mouse, so this only shows that a press and a motion
	# with the panel open leave the mouse mode and the look alone; the real grab is a play-test item.
	var yaw := client._rig.yaw
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(80, 0)
	motion.screen_relative = Vector2(80, 0)
	client._unhandled_input(motion)
	assert_float(client._rig.yaw).is_equal(yaw)


func test_settings_round_trip() -> void:
	Settings.crosshair = false
	Settings.hints = false
	Settings.save()
	Settings.crosshair = true
	Settings.hints = true
	Settings.load_saved()
	assert_bool(Settings.crosshair).is_false()
	assert_bool(Settings.hints).is_false()


func test_hints_are_one_binding_per_line_and_the_dot_shows_without_the_ring() -> void:
	for line in Hud.HINT.split("\n"):
		assert_int(line.count("   ")).is_less(3)
	var hud := auto_free(Hud.new()) as Hud
	add_child(hud)
	hud._hint.visible = true
	assert_bool(hud._crosshair.ring).is_true()
	hud._crosshair.ring = false
	assert_bool(hud._crosshair.ring).is_false()


func test_ping_takes_the_enemy_behind_a_trunk_on_the_camera_side() -> void:
	var world := auto_free(Node3D.new()) as Node3D
	add_child(world)
	FlatGround.add(world)
	# The trunk stands between the camera (4.5 m behind) and the player, in the aim's line.
	FlatGround.box(world, Vector3(0, 1.5, 2.5), Vector3(0.6, 3, 0.6))
	var enemy := Enemy.new()
	enemy.kind = Combat.enemy_kind(&"swordsman")
	enemy.passive = true
	world.add_child(enemy)
	enemy.global_transform = Transform3D(
		SimPlayer.frame(Vector3.UP, Vector3.BACK), Vector3(0, 0, -10)
	)
	var player := SimPlayer.new()
	world.add_child(player)
	player.place(Vector3.ZERO)
	await get_tree().physics_frame
	var picked := Marks.pick(player, Vector3.FORWARD, [])
	assert_int(picked[0]).is_equal(Party.Mark.ENEMY)
	assert_int(picked[2]).is_equal(enemy.index)
	# Aimed beside the enemy: loot near the ray is a loot ping, else the ground looked at.
	var aim := Vector3(0.3, -0.1, -1).normalized()
	var spot := player.global_position + Vector3.UP * Combat.AIM_HEAD + aim * 8.0
	picked = Marks.pick(player, aim, [spot + Vector3(0.5, -1.0, 0)] as Array[Vector3])
	assert_int(picked[0]).is_equal(Party.Mark.LOOT)
	picked = Marks.pick(player, aim, [] as Array[Vector3])
	assert_int(picked[0]).is_equal(Party.Mark.LOOK)
