class_name Controls
extends RefCounted
## The input actions, registered in code so the key list lives in one place.

const KEYS := {
	&"move_forward": [KEY_W],
	&"move_back": [KEY_S],
	&"move_left": [KEY_A],
	&"move_right": [KEY_D],
	&"jump": [KEY_SPACE],
	&"sprint": [KEY_SHIFT],
	&"heavy": [KEY_Q],
	# F is also inv_junk, but only while the inventory panel is open (no fight input then).
	&"skill": [KEY_F],
	# Z, not V: V is inv_split.
	&"crouch": [KEY_Z],
	# R is also inv_sort, but only while the inventory panel is open (no fight input then).
	&"drink": [KEY_R],
	&"roll": [KEY_CTRL, KEY_C],
	&"copy_room": [KEY_F2],
	&"toggle_debug": [KEY_F3],
	&"graphics": [KEY_F4],
	&"weapon_1": [KEY_1],
	&"weapon_2": [KEY_2],
	&"toggle_fullscreen": [KEY_F11],
	&"pause": [KEY_ESCAPE],
	&"map": [KEY_M],
	&"interact": [KEY_E],
	&"emote_wheel": [KEY_G],
	# M74: put the weapons away or draw them.
	&"sheathe": [KEY_H],
	&"chat": [KEY_ENTER, KEY_KP_ENTER],
	&"inventory": [KEY_I, KEY_TAB],
	&"character": [KEY_K],
	# M67: build mode (BuildView).
	&"build": [KEY_B],
	&"use_1": [KEY_3],
	&"use_2": [KEY_4],
	&"use_3": [KEY_5],
	&"use_4": [KEY_6],
	&"use_5": [KEY_7],
	&"use_6": [KEY_8],
	# Only while the inventory panel is open (E uses or equips the cell under the cursor).
	&"inv_sort": [KEY_R],
	&"inv_drop": [KEY_X],
	&"inv_split": [KEY_V],
	&"inv_junk": [KEY_F],
	&"inv_grab": [KEY_ENTER, KEY_KP_ENTER],
}
const MOUSE := {
	&"attack": [MOUSE_BUTTON_LEFT],
	&"block": [MOUSE_BUTTON_RIGHT],
	&"roll": [MOUSE_BUTTON_XBUTTON1],
	&"skill": [MOUSE_BUTTON_XBUTTON2],
	&"weapon_next": [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN],
	&"ping": [MOUSE_BUTTON_MIDDLE],
}
const MOUSE_SENSITIVITY := 0.0025


static func setup() -> void:
	for action: StringName in KEYS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key: Key in KEYS[action]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			InputMap.action_add_event(action, event)
	for action: StringName in MOUSE:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for button: MouseButton in MOUSE[action]:
			var event := InputEventMouseButton.new()
			event.button_index = button
			InputMap.action_add_event(action, event)
