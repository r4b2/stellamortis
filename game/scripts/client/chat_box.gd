class_name ChatBox
extends Control
## The party chat (M55): lines fade after Settings.chat_fade seconds, Enter opens the input and
## every kept line with a scroll back, Enter sends and closes, Esc closes. Plain Labels only:
## player text is untrusted and never goes through BBCode.

signal sent(text: String)
signal closed

const WIDTH := 460.0
const HEIGHT := 190.0
## Lines kept in the scroll back.
const KEEP := 100
const SYSTEM_COLOR := Color(0.7, 0.62, 0.4)
const NAME_COLOR := Color(0.95, 0.88, 0.7)
## Seconds the last part of a line's life takes to fade out.
const FADE_OUT := 1.0

## The input is open: the game reads no movement input (GameClient.input_scope).
var typing := false
var _scroll: ScrollContainer
var _list: VBoxContainer
var _back: Panel
var _row: HBoxContainer
var _field: LineEdit


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	offset_left = 24.0
	offset_right = 24.0 + WIDTH
	offset_top = -(HEIGHT + 124.0)
	offset_bottom = -124.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back = Panel.new()
	_back.set_anchors_preset(Control.PRESET_FULL_RECT)
	_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var look := StyleBoxFlat.new()
	look.bg_color = Color(0.03, 0.025, 0.025, 0.7)
	look.border_color = Color(Menus.PARCHMENT, 0.2)
	look.set_border_width_all(1)
	_back.add_theme_stylebox_override("panel", look)
	add_child(_back)
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 4)
	add_child(column)
	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.add_theme_constant_override("separation", 2)
	_scroll.add_child(_list)
	# Pushes the lines to the bottom while there are few.
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.add_child(spacer)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 6)
	column.add_child(_row)
	_field = LineEdit.new()
	_field.max_length = Party.CHAT_MAX
	_field.placeholder_text = "say something"
	_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_field.text_submitted.connect(_submit)
	_row.add_child(_field)
	_set_open(false)


## Sends what is typed to the server and shows what it relays (a `who` of "" is a system line).
func bind(net: Net) -> void:
	sent.connect(func(text: String) -> void: net.say.rpc_id(1, text))
	net.said_received.connect(
		func(who: String, text: String) -> void:
			if who == "":
				add_system(text)
			else:
				add(who, text)
	)


## Opens the input with every kept line shown; false when chat is off in the settings.
func open() -> bool:
	if not Settings.chat:
		return false
	_set_open(true)
	_field.grab_focus()
	return true


func close() -> void:
	if typing:
		_set_open(false)
		closed.emit()


## A line from a player.
func add(who: String, text: String) -> void:
	_add_label("%s: %s" % [who, text], NAME_COLOR)


## A line from the game, no name.
func add_system(text: String) -> void:
	_add_label(text, SYSTEM_COLOR)


## How many lines are on screen at `now_ms` (open: all of them).
func shown(now_ms: int) -> int:
	refresh(now_ms)
	var count := 0
	for label in _labels():
		if label.visible:
			count += 1
	return count


## Fades and hides lines by age; open shows all.
func refresh(now_ms: int) -> void:
	for label in _labels():
		var age := (now_ms - int(label.get_meta("born"))) / 1000.0
		var alpha := clampf((Settings.chat_fade - age) / FADE_OUT, 0.0, 1.0)
		label.visible = typing or alpha > 0.0
		label.modulate.a = 1.0 if typing else alpha


## The text of every line, oldest first.
func texts() -> PackedStringArray:
	var out := PackedStringArray()
	for label in _labels():
		out.append(label.text)
	return out


func _process(_delta: float) -> void:
	visible = Settings.chat
	if not typing:
		refresh(Time.get_ticks_msec())


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if typing and key != null and key.pressed and key.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


func _labels() -> Array[Label]:
	var out: Array[Label] = []
	for child in _list.get_children():
		if child is Label:
			out.append(child)
	return out


func _add_label(text: String, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", Menus.body_font())
	label.add_theme_font_size_override("font_size", Settings.chat_size)
	label.add_theme_color_override("font_color", color)
	label.set_meta("born", Time.get_ticks_msec())
	_list.add_child(label)
	var all := _labels()
	if all.size() > KEEP:
		all[0].free()
	_to_bottom.call_deferred()


func _to_bottom() -> void:
	await get_tree().process_frame
	_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)


func _set_open(on: bool) -> void:
	typing = on
	_row.visible = on
	_back.visible = on
	_scroll.vertical_scroll_mode = (
		ScrollContainer.SCROLL_MODE_AUTO if on else ScrollContainer.SCROLL_MODE_SHOW_NEVER
	)
	_scroll.mouse_filter = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE
	_field.text = ""
	if not on:
		_field.release_focus()
	refresh(Time.get_ticks_msec())
	_to_bottom.call_deferred()


func _submit(text: String) -> void:
	var clean := Party.clean_text(text, Party.CHAT_MAX)
	_set_open(false)
	if clean != "":
		sent.emit(clean)
	closed.emit()
