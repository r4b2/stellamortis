class_name SettingsPanel
extends VBoxContainer
## Graphics, sensitivity, volume, fullscreen, vsync and frame cap, saved as they change. Shown by
## the main menu and the pause menu; on_graphics re-applies the preset to a running game.

signal closed

## Called after the preset changes (the game re-applies it); unset in the main menu.
var on_graphics: Callable

var _sensitivity_label: Label


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	add_child(Menus.title("SETTINGS", 28))

	var graphics := OptionButton.new()
	for preset_name: String in Graphics.NAMES:
		graphics.add_item(preset_name)
	graphics.selected = Graphics.preset
	graphics.item_selected.connect(_on_graphics)
	add_child(Menus.row("Graphics", graphics))

	_sensitivity_label = Label.new()
	var slider := HSlider.new()
	slider.min_value = Settings.SENSITIVITY_MIN
	slider.max_value = Settings.SENSITIVITY_MAX
	slider.step = 0.05
	slider.value = Settings.sensitivity
	slider.custom_minimum_size.x = 160
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(_on_sensitivity)
	var sensitivity := HBoxContainer.new()
	sensitivity.add_child(slider)
	sensitivity.add_child(_sensitivity_label)
	_on_sensitivity(Settings.sensitivity)
	add_child(Menus.row("Mouse sensitivity", sensitivity))

	var volume := HSlider.new()
	volume.min_value = 0.0
	volume.max_value = 1.0
	volume.step = 0.05
	volume.value = Settings.volume
	volume.custom_minimum_size.x = 160
	volume.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	volume.value_changed.connect(_on_volume)
	add_child(Menus.row("Volume", volume))
	for bus: StringName in Sounds.BUSES:
		var level := HSlider.new()
		level.max_value = 1.0
		level.step = 0.05
		level.value = Settings.bus_volume[bus]
		level.custom_minimum_size.x = 160
		level.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		level.value_changed.connect(_on_bus_volume.bind(bus))
		add_child(Menus.row("  %s" % bus, level))

	var shake := HSlider.new()
	shake.min_value = 0.0
	shake.max_value = 1.0
	shake.step = 0.05
	shake.value = Settings.shake
	shake.custom_minimum_size.x = 160
	shake.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	shake.value_changed.connect(_on_shake)
	add_child(Menus.row("Camera shake", shake))

	var fullscreen := CheckBox.new()
	fullscreen.button_pressed = get_window().mode == Window.MODE_FULLSCREEN
	fullscreen.toggled.connect(_on_fullscreen)
	add_child(Menus.row("Fullscreen (F11)", fullscreen))

	var vsync := CheckBox.new()
	vsync.button_pressed = Settings.vsync
	vsync.toggled.connect(_on_vsync)
	add_child(Menus.row("Vsync", vsync))

	var minimap := CheckBox.new()
	minimap.button_pressed = Settings.minimap
	minimap.toggled.connect(_on_minimap)
	add_child(Menus.row("Minimap", minimap))

	var marks := CheckBox.new()
	marks.button_pressed = Settings.marks
	marks.toggled.connect(
		func(on: bool) -> void:
			Settings.marks = on
			Settings.save()
	)
	add_child(Menus.row("Pings and names on screen", marks))

	var crosshair := CheckBox.new()
	crosshair.button_pressed = Settings.crosshair
	crosshair.toggled.connect(
		func(on: bool) -> void:
			Settings.crosshair = on
			Settings.save()
	)
	add_child(Menus.row("Crosshair dot", crosshair))

	var hints := CheckBox.new()
	hints.button_pressed = Settings.hints
	hints.toggled.connect(
		func(on: bool) -> void:
			Settings.hints = on
			Settings.save()
	)
	add_child(Menus.row("Key hints", hints))

	var chat := CheckBox.new()
	chat.button_pressed = Settings.chat
	chat.toggled.connect(
		func(on: bool) -> void:
			Settings.chat = on
			Settings.save()
	)
	add_child(Menus.row("Chat (Enter)", chat))
	var fade := HSlider.new()
	fade.min_value = 5.0
	fade.max_value = 60.0
	fade.step = 5.0
	fade.value = Settings.chat_fade
	fade.custom_minimum_size.x = 160
	fade.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	fade.value_changed.connect(
		func(value: float) -> void:
			Settings.chat_fade = value
			Settings.save()
	)
	add_child(Menus.row("Chat fades after (s)", fade))
	var text_size := HSlider.new()
	text_size.min_value = 14.0
	text_size.max_value = 22.0
	text_size.step = 1.0
	text_size.value = Settings.chat_size
	text_size.custom_minimum_size.x = 160
	text_size.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	text_size.value_changed.connect(
		func(value: float) -> void:
			Settings.chat_size = int(value)
			Settings.save()
	)
	add_child(Menus.row("Chat text size", text_size))

	var cap := OptionButton.new()
	for fps: int in Settings.FPS_CAPS:
		cap.add_item("Unlimited" if fps == 0 else str(fps))
	cap.selected = maxi(Settings.FPS_CAPS.find(Settings.max_fps), 0)
	cap.item_selected.connect(_on_cap)
	add_child(Menus.row("Frame cap", cap))

	add_child(Menus.button("Back", func() -> void: closed.emit()))


func _on_graphics(index: int) -> void:
	Graphics.preset = index as Graphics.Preset
	Graphics.save()
	if on_graphics.is_valid():
		on_graphics.call()


func _on_sensitivity(value: float) -> void:
	_sensitivity_label.text = "%.2f" % value
	if not is_equal_approx(value, Settings.sensitivity):
		Settings.sensitivity = value
		Settings.save()


func _on_volume(value: float) -> void:
	Settings.volume = value
	Sounds.apply_volume()
	Settings.save()


func _on_bus_volume(value: float, bus: StringName) -> void:
	Settings.bus_volume[bus] = value
	Sounds.apply_volume()
	Settings.save()


func _on_shake(value: float) -> void:
	Settings.shake = value
	Settings.save()


func _on_fullscreen(on: bool) -> void:
	Settings.fullscreen = on
	Settings.apply_window(get_window())
	Settings.save()


func _on_vsync(on: bool) -> void:
	Settings.vsync = on
	Settings.apply_pacing()
	Settings.save()


func _on_minimap(on: bool) -> void:
	Settings.minimap = on
	Settings.save()


func _on_cap(index: int) -> void:
	Settings.max_fps = Settings.FPS_CAPS[index]
	Settings.apply_pacing()
	Settings.save()
