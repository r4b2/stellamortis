class_name StatusBars
extends HBoxContainer
## The own player's statuses (M50) under the stamina bar: one small bar per status in its color
## (StatusView.COLORS), filling while it builds; while the effect runs the bar shows the time
## left and its name with the seconds ("Burn 4"). Nothing shows without statuses.

const WIDTH := 70.0

var _bars: Array[ProgressBar] = []
var _labels: Array[Label] = []
var _chips: Array[Control] = []


func _init() -> void:
	name = "StatusBars"
	add_theme_constant_override("separation", 8)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for kind in Status.COUNT:
		var chip := VBoxContainer.new()
		chip.add_theme_constant_override("separation", 1)
		var label := Label.new()
		label.add_theme_font_size_override("font_size", 13)
		label.add_theme_color_override("font_color", StatusView.COLORS[kind])
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(WIDTH, 4)
		bar.show_percentage = false
		bar.max_value = 1.0
		var fill := StyleBoxFlat.new()
		fill.bg_color = StatusView.COLORS[kind]
		var back := StyleBoxFlat.new()
		back.bg_color = Color(0.02, 0.03, 0.04, 0.6)
		bar.add_theme_stylebox_override("fill", fill)
		bar.add_theme_stylebox_override("background", back)
		chip.add_child(label)
		chip.add_child(bar)
		chip.visible = false
		add_child(chip)
		_chips.append(chip)
		_labels.append(label)
		_bars.append(bar)


## Shows a body's meters and running effects.
func show_for(meters: PackedInt32Array, left: PackedInt32Array) -> void:
	visible = Status.any(meters, left)
	for kind in Status.COUNT:
		var running := left[kind] > 0
		_chips[kind].visible = running or meters[kind] > 0
		_bars[kind].value = StatusView.fill(meters, left, kind)
		var title := String(Status.NAMES[kind]).capitalize()
		_labels[kind].text = (
			"%s %d" % [title, ceili(float(left[kind]) / Combat.TICKRATE)] if running else title
		)
