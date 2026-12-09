class_name PinEditor
extends PanelContainer
## The little editor a click on the map opens (M54): an icon, a label and shared or personal.
## Enter or Place places, Esc or Cancel cancels; either way `closed` follows. The map stays open
## while this is (MapPanel.editing) and the game reads no input (GameClient.input_scope).

signal placed(icon: int, label: String, shared: bool)
signal closed

var _icons: Array[Button] = []
var _label: LineEdit
var _shared: CheckBox
var _icon := 0


func _ready() -> void:
	theme = Menus.theme()
	visible = false
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	var row := HBoxContainer.new()
	box.add_child(row)
	var group := ButtonGroup.new()
	for i in Marks.ICON_TITLES.size():
		var button := Button.new()
		button.text = Marks.ICON_TITLES[i]
		button.toggle_mode = true
		button.button_group = group
		button.focus_mode = Control.FOCUS_NONE
		button.pressed.connect(func() -> void: _icon = i)
		row.add_child(button)
		_icons.append(button)
	_label = LineEdit.new()
	_label.max_length = Party.LABEL_MAX
	_label.placeholder_text = "label"
	_label.text_submitted.connect(func(_text: String) -> void: _place())
	box.add_child(_label)
	_shared = CheckBox.new()
	_shared.text = "Shared with everyone in this world"
	_shared.focus_mode = Control.FOCUS_NONE
	box.add_child(_shared)
	var buttons := HBoxContainer.new()
	box.add_child(buttons)
	var place := Button.new()
	place.text = "Place"
	place.pressed.connect(_place)
	buttons.add_child(place)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.pressed.connect(cancel_edit)
	buttons.add_child(cancel)


## Opens at a screen point (kept inside the parent), the label empty and focused.
func open(at: Vector2) -> void:
	_icon = 0
	_icons[0].button_pressed = true
	_label.text = ""
	_shared.button_pressed = true
	visible = true
	reset_size()
	var room := get_parent_area_size() - size
	position = Vector2(clampf(at.x + 12.0, 0.0, room.x), clampf(at.y + 12.0, 0.0, room.y))
	_label.grab_focus()


func cancel_edit() -> void:
	if visible:
		visible = false
		closed.emit()


func _place() -> void:
	visible = false
	placed.emit(_icon, Party.clean_text(_label.text, Party.LABEL_MAX), _shared.button_pressed)
	closed.emit()


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if visible and key != null and key.pressed and key.keycode == KEY_ESCAPE:
		cancel_edit()
		get_viewport().set_input_as_handled()
