class_name CharacterPanel
extends Control
## The character panel (M57, K): level, the XP toward the next one, points to spend, the three
## perk trees with their prerequisites, the gear sets worn and the respec. Shows what the server
## last said (Settings.progress, the inventory copy); buttons send Net.perk_intent and the server
## answers with Net.progress. Nothing here decides.

## Closed by K or Esc (GameClient grabs the mouse again).
signal closed

enum Look { TAKEN, OPEN, LOCKED }

const GOLD := Color(0.85, 0.66, 0.3)
const DIM := Color(Menus.PARCHMENT, 0.4)
const TREE_NAMES := {&"warrior": "WARRIOR", &"ranger": "RANGER", &"crafter": "CRAFTER"}

var net: Net
var _head: Label
var _xp: ProgressBar
var _trees: HBoxContainer
var _sets: Label
var _respec: Button
var _inventory := Inventory.new()


func _ready() -> void:
	theme = Menus.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	var back := ColorRect.new()
	back.color = Color(0.0, 0.0, 0.0, 0.5)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Swallows clicks, so they do not recapture the mouse for the game.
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
	column.add_theme_constant_override("separation", 12)
	frame.add_child(column)
	var title := Menus.title("CHARACTER", 26)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	column.add_child(title)
	_head = Label.new()
	column.add_child(_head)
	_xp = ProgressBar.new()
	_xp.custom_minimum_size = Vector2(760, 6)
	_xp.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = GOLD
	_xp.add_theme_stylebox_override("fill", fill)
	column.add_child(_xp)
	_trees = HBoxContainer.new()
	_trees.add_theme_constant_override("separation", 24)
	column.add_child(_trees)
	_sets = Label.new()
	_sets.add_theme_font_size_override("font_size", 15)
	column.add_child(_sets)
	var buttons := HBoxContainer.new()
	_respec = Menus.button("Forget all perks", func() -> void: _send(Net.PerkOp.RESPEC, ""))
	_respec.focus_mode = Control.FOCUS_NONE
	buttons.add_child(_respec)
	var hint := Label.new()
	hint.text = "   K or Esc closes"
	hint.add_theme_color_override("font_color", DIM)
	buttons.add_child(hint)
	column.add_child(buttons)


## Esc closes before the pause menu sees it.
func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"pause"):
		toggle()
		get_viewport().set_input_as_handled()


func toggle() -> void:
	visible = not visible
	if visible:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		refresh()
	else:
		closed.emit()


## The inventory the server last confirmed (for the sets); redraws when open.
func show_for(inventory: Inventory) -> void:
	_inventory = inventory
	if visible:
		refresh()


func refresh() -> void:
	var progress := CharacterSave.progress_of(Settings.progress)
	var level: int = progress["level"]
	var taken: Array[StringName] = []
	taken.assign(progress["perks"])
	var points := level - 1 - taken.size()
	var need := Levels.data().need(level)
	_head.text = (
		"Level %d    %d / %d XP    %d point%s to spend"
		% [level, progress["xp"], need, points, "" if points == 1 else "s"]
	)
	_xp.max_value = need
	_xp.value = progress["xp"]
	for child in _trees.get_children():
		child.queue_free()
	for tree in Perks.TREES:
		_trees.add_child(_tree(tree, taken, points, level))
	_sets.text = "\n".join(set_lines(_inventory))
	var cost := roundi(need * Levels.data().respec_share)
	_respec.text = "Forget all perks  (%d XP, at the arrival's shrine)" % cost
	_respec.disabled = taken.is_empty()


func _tree(tree: StringName, taken: Array[StringName], points: int, level: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 240
	box.add_child(Menus.title(TREE_NAMES.get(tree, String(tree)), 18))
	for perk in Perks.of_tree(tree):
		var look := look_of(perk, taken, points, level)
		var button := Menus.button(perk.title, _send.bind(Net.PerkOp.SPEND, String(perk.id)))
		button.focus_mode = Control.FOCUS_NONE
		button.tooltip_text = tooltip(perk)
		button.disabled = look != Look.OPEN
		var color: Color = [GOLD, Menus.PARCHMENT, DIM][look]
		button.add_theme_color_override("font_color", color)
		button.add_theme_color_override("font_disabled_color", color)
		box.add_child(button)
	return box


func _send(op: Net.PerkOp, id: String) -> void:
	if net != null:
		net.perk_intent.rpc_id(1, op, id)


## How a tree perk shows: taken, open to take now (a point and its prerequisites), or locked.
static func look_of(
	perk: Perk, taken: Array[StringName], points: int, level := Levels.MAX_LEVEL
) -> Look:
	if taken.has(perk.id):
		return Look.TAKEN
	if points <= 0 or level < perk.level:
		return Look.LOCKED
	if not perk.needs.all(func(id: StringName) -> bool: return taken.has(id)):
		return Look.LOCKED
	return Look.OPEN


## A perk's text, what it needs and its flags in words.
static func tooltip(perk: Perk) -> String:
	var lines: Array[String] = [perk.text]
	if not perk.needs.is_empty():
		var names: Array[String] = []
		for id in perk.needs:
			names.append(Perks.by_id(id).title)
		lines.append("Needs: %s" % ", ".join(names))
	if perk.level > 0:
		lines.append("Opens at level %d" % perk.level)
	return "\n".join(lines)


## One line per set with a piece worn: "Barrow-King's 2/3" and, when complete, its perks.
static func set_lines(inventory: Inventory) -> Array[String]:
	var lines: Array[String] = []
	var worn := Stats.sets(inventory)
	for set_id: StringName in worn:
		var gear_set := SetDef.by_id(set_id)
		var line := "%s  %d/%d" % [gear_set.title, worn[set_id], gear_set.pieces]
		if worn[set_id] >= gear_set.pieces:
			var names: Array[String] = []
			for id in gear_set.perks:
				names.append(Perks.by_id(id).title)
			line += "  active: %s" % ", ".join(names)
		lines.append(line)
	if lines.is_empty():
		lines.append("No set worn")
	return lines
