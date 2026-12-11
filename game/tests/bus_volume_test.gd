extends GdUnitTestSuite
## M73: a volume per bus survives a save/load round trip and Sounds.apply_volume sets the buses
## (the Ambience bus sits AMBIENCE_BASE below its slider).

var _file := PackedByteArray()
var _had_file := false
var _saved := {}


func before_test() -> void:
	_had_file = FileAccess.file_exists(Graphics.SETTINGS)
	if _had_file:
		_file = FileAccess.get_file_as_bytes(Graphics.SETTINGS)
	_saved = Settings.bus_volume.duplicate()


func after_test() -> void:
	if _had_file:
		var f := FileAccess.open(Graphics.SETTINGS, FileAccess.WRITE)
		f.store_buffer(_file)
	else:
		DirAccess.remove_absolute(Graphics.SETTINGS)
	Settings.bus_volume = _saved
	Sounds.apply_volume()


func test_round_trip() -> void:
	Settings.bus_volume = {&"Effects": 0.25, &"Ambience": 0.5, &"UI": 0.0}
	Settings.save()
	Settings.bus_volume = {&"Effects": 1.0, &"Ambience": 1.0, &"UI": 1.0}
	Settings.load_saved()
	assert_float(Settings.bus_volume[&"Effects"]).is_equal(0.25)
	assert_float(Settings.bus_volume[&"Ambience"]).is_equal(0.5)
	assert_float(Settings.bus_volume[&"UI"]).is_equal(0.0)


func test_apply_sets_the_buses() -> void:
	Sounds.setup()
	Settings.bus_volume[&"Effects"] = 0.5
	Settings.bus_volume[&"Ambience"] = 1.0
	Sounds.apply_volume()
	var effects := AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Effects"))
	var ambience := AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"Ambience"))
	assert_float(effects).is_equal_approx(linear_to_db(0.5), 0.01)
	assert_float(ambience).is_equal_approx(linear_to_db(Sounds.AMBIENCE_BASE), 0.01)
