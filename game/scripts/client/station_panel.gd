class_name StationPanel
extends Control
## A crafting station's panel (M58, E at the workbench or the smithy): every recipe of the
## station with what it takes, what the bag holds of it and a Make button. Shows the inventory
## copy the server last confirmed; Make sends Net.craft and the server answers with the cells
## (or a notice). Nothing here decides.

## Closed by E or Esc (GameClient grabs the mouse again).
signal closed

const GOLD := Color(0.85, 0.66, 0.3)
const DIM := Color(Menus.PARCHMENT, 0.4)
const TITLES := {&"workbench": "WORKBENCH", &"smithy": "SMITHY"}

var net: Net
## Recipe.STATIONS member shown.
var station: StringName = &""
## World flags set (World.flags), for recipes that wait for one.
var flags: Array[StringName] = []
var _title: Label
var _rows: VBoxContainer
var _inventory := Inventory.new()


func _ready() -> void:
	theme = Menus.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	var back := ColorRect.new()
	back.color = Color(0.0, 0.0, 0.0, 0.5)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(back)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var frame := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.045, 0.038, 0.035, 0.96)
	box.border_color = Color(Menus.PARCHMENT, 0.28)
	box.set_border_width_all(1)
	box.set_content_margin_all(18)
	frame.add_theme_stylebox_override("panel", box)
	center.add_child(frame)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	frame.add_child(column)
	_title = Menus.title("", 26)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	column.add_child(_title)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 6)
	column.add_child(_rows)
	var hint := Label.new()
	hint.text = "E or Esc closes"
	hint.add_theme_color_override("font_color", DIM)
	column.add_child(hint)


## Esc and E close before the pause menu or the game see them.
func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed(&"pause") or event.is_action_pressed(&"interact")):
		close()
		get_viewport().set_input_as_handled()


## Opens on a station.
func open(station_id: StringName) -> void:
	station = station_id
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	refresh()


func close() -> void:
	if visible:
		visible = false
		closed.emit()


## The inventory the server last confirmed; redraws when open.
func show_for(inventory: Inventory) -> void:
	_inventory = inventory
	if visible:
		refresh()


func refresh() -> void:
	_title.text = TITLES.get(station, String(station).to_upper())
	for child in _rows.get_children():
		child.queue_free()
	for recipe in Recipe.of_station(station):
		_rows.add_child(_row(recipe))


func _row(recipe: Recipe) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var output := Items.by_id(recipe.output)
	var name_label := Label.new()
	name_label.text = output.title + ("  x%d" % recipe.count if recipe.count > 1 else "")
	name_label.custom_minimum_size.x = 230
	row.add_child(name_label)
	var needs := Label.new()
	needs.text = inputs_text(recipe, _inventory)
	needs.custom_minimum_size.x = 380
	row.add_child(needs)
	var ready := can_make(recipe, _inventory, flags)
	var button := Menus.button("Make", _make.bind(recipe.id))
	button.focus_mode = Control.FOCUS_NONE
	button.disabled = not ready
	row.add_child(button)
	var color := Menus.PARCHMENT if ready else DIM
	name_label.add_theme_color_override("font_color", GOLD if ready else color)
	needs.add_theme_color_override("font_color", color)
	return row


func _make(recipe_id: StringName) -> void:
	if net != null:
		net.craft.rpc_id(1, String(recipe_id))


## "Wood 4/8, Iron Scrap 2/2": what the bag holds of each input, over what it takes.
static func inputs_text(recipe: Recipe, inventory: Inventory) -> String:
	var parts: Array[String] = []
	for item: StringName in recipe.inputs:
		var have := inventory.count_of(item)
		parts.append("%s %d/%d" % [Items.by_id(item).title, have, recipe.inputs[item]])
	return ", ".join(parts)


## Whether the bag holds the inputs and the recipe's flag is set (the server checks again).
static func can_make(recipe: Recipe, inventory: Inventory, set_flags: Array[StringName]) -> bool:
	if recipe.needs_flag != &"" and not set_flags.has(recipe.needs_flag):
		return false
	return recipe.missing(inventory).is_empty()
