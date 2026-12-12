class_name StationPanel
extends Control
## A crafting station's panel (M58, E at the workbench or the smithy): every recipe of the
## station with what it takes, what the bag holds of it and a Make button. Shows the inventory
## copy the server last confirmed; Make sends Net.craft and the server answers with the cells
## (or a notice). Nothing here decides. M59: below the recipes, the gear the station works on:
## at the smithy each upgradable item with its level, the next level's cost, Upgrade, Reforge per
## attribute (from the station level Tuning.reroll_station_level) and Salvage for bag items; at
## the workbench each item with sockets, a Set button per rune the bag holds for a free socket and
## Remove for a set one (Net.smith).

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
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(980, 560)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 6)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)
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
	var cells := work_cells(_inventory, station)
	if cells.is_empty():
		return
	var heading := Menus.title("UPGRADE" if station == &"smithy" else "RUNES", 20)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_rows.add_child(heading)
	for cell in cells:
		_rows.add_child(_smithy_row(cell) if station == &"smithy" else _bench_row(cell))


func _row(recipe: Recipe) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var output := Items.by_id(recipe.output)
	var name_label := Label.new()
	name_label.text = output.title + ("  x%d" % recipe.count if recipe.count > 1 else "")
	name_label.custom_minimum_size.x = 230
	row.add_child(name_label)
	var needs := Label.new()
	var lock := lock_text(recipe, flags)
	needs.text = lock if lock != "" else inputs_text(recipe, _inventory)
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


## M73: why a recipe is locked, "Needs: the Warden slain" (the boss of the realm whose flag it
## waits for), "" when its flag is set or it has none.
static func lock_text(recipe: Recipe, set_flags: Array[StringName]) -> String:
	if recipe.needs_flag == &"" or set_flags.has(recipe.needs_flag):
		return ""
	for realm in Layout.realms():
		if realm.boss_flag == recipe.needs_flag:
			return "Needs: %s slain" % realm.boss_title
	return "Needs: %s" % String(recipe.needs_flag).replace("_", " ")


## Whether the bag holds the inputs and the recipe's flag is set (the server checks again).
static func can_make(recipe: Recipe, inventory: Inventory, set_flags: Array[StringName]) -> bool:
	if recipe.needs_flag != &"" and not set_flags.has(recipe.needs_flag):
		return false
	return recipe.missing(inventory).is_empty()


## M59: the cells (gear cells first, then the bag) holding what a station works on: upgradable
## items at the smithy, items with sockets at the workbench.
static func work_cells(inventory: Inventory, station_id: StringName) -> Array[int]:
	var out: Array[int] = []
	var order: Array[int] = []
	order.assign(range(Inventory.BAG_SIZE, Inventory.CELLS) + range(Inventory.BAG_SIZE))
	for cell in order:
		var stack := inventory.at(cell)
		var def := Items.by_id(stack.id) if stack else null
		if def == null:
			continue
		if station_id == &"smithy" and Upgrades.upgradable(def):
			out.append(cell)
		elif station_id == &"workbench" and stack.sockets > 0:
			out.append(cell)
	return out


## "Iron Sword +2" (no "+0").
static func item_name(stack: Inventory.Stack) -> String:
	var title := Items.by_id(stack.id).title
	return title + (" +%d" % stack.level if stack.level > 0 else "")


## The next level's cost against the bag ("Iron Scrap 2/6, Wood 1/3"), or why there is none.
static func upgrade_text(
	stack: Inventory.Stack, inventory: Inventory, set_flags: Array[StringName]
) -> String:
	if stack.level >= Tuning.data().upgrade_max:
		return "As good as it gets"
	if stack.level >= Upgrades.cap(set_flags):
		return "The forge can do no more yet"
	var parts: Array[String] = []
	var cost := Upgrades.cost(Items.by_id(stack.id), stack.level)
	for item: StringName in cost:
		var have := inventory.count_of(item)
		parts.append("%s %d/%d" % [Items.by_id(item).title, have, cost[item]])
	return ", ".join(parts)


## Whether the smithy can raise this stack now with what the bag holds (the server checks again).
static func can_upgrade(
	stack: Inventory.Stack, inventory: Inventory, set_flags: Array[StringName]
) -> bool:
	if stack.level >= Upgrades.cap(set_flags):
		return false
	return Upgrades.missing(Upgrades.cost(Items.by_id(stack.id), stack.level), inventory).is_empty()


func _smithy_row(cell: int) -> VBoxContainer:
	var stack := _inventory.at(cell)
	var def := Items.by_id(stack.id)
	var box := VBoxContainer.new()
	var row := _item_row(stack)
	var needs := Label.new()
	needs.text = upgrade_text(stack, _inventory, flags)
	needs.custom_minimum_size.x = 380
	var ready := can_upgrade(stack, _inventory, flags)
	needs.add_theme_color_override("font_color", Menus.PARCHMENT if ready else DIM)
	row.add_child(needs)
	row.add_child(_button("Upgrade", Net.SmithOp.UPGRADE, cell, 0, ready))
	if not Inventory.is_gear(cell):
		row.add_child(_button("Salvage", Net.SmithOp.SALVAGE, cell, 0, true))
	box.add_child(row)
	var t := Tuning.data()
	if not def.rolls() or stack.attrs.is_empty():
		return box
	if Upgrades.station_level(flags) < t.reroll_station_level:
		return box
	var rerolls := HBoxContainer.new()
	rerolls.add_theme_constant_override("separation", 8)
	var paid := Upgrades.missing(t.reroll_cost, _inventory).is_empty()
	for id: StringName in stack.attrs:
		var title := Attributes.by_id(id).title % stack.attrs[id]
		var index := Attributes.IDS.find(id)
		rerolls.add_child(_button("Reforge " + title, Net.SmithOp.REROLL, cell, index, paid))
	box.add_child(rerolls)
	return box


func _bench_row(cell: int) -> HBoxContainer:
	var stack := _inventory.at(cell)
	var row := _item_row(stack)
	for socket in stack.sockets:
		if socket < stack.runes.size():
			var rune := Items.by_id(stack.runes[socket]).title
			row.add_child(_button("Remove " + rune, Net.SmithOp.UNSOCKET, cell, socket, true))
			continue
		var offered := {}
		for bag in Inventory.BAG_SIZE:
			var held := _inventory.at(bag)
			if held != null and Upgrades.is_rune(Items.by_id(held.id)) and not offered.has(held.id):
				offered[held.id] = true
				var title := Items.by_id(held.id).title
				row.add_child(_button("Set " + title, Net.SmithOp.SOCKET, cell, bag, true))
		if offered.is_empty():
			var empty := Label.new()
			empty.text = "Empty socket"
			empty.add_theme_color_override("font_color", DIM)
			row.add_child(empty)
		break
	return row


func _item_row(stack: Inventory.Stack) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var label := Label.new()
	label.text = item_name(stack)
	label.custom_minimum_size.x = 230
	label.add_theme_color_override("font_color", ItemDef.RARITY_COLORS[stack.rarity])
	row.add_child(label)
	return row


func _button(text: String, op: int, cell: int, arg: int, ready: bool) -> Button:
	var button := Menus.button(text, _smith.bind(op, cell, arg))
	button.focus_mode = Control.FOCUS_NONE
	button.disabled = not ready
	return button


func _smith(op: int, cell: int, arg: int) -> void:
	if net != null:
		net.smith.rpc_id(1, op, cell, arg)
