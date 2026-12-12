class_name StationLabels
extends Control
## M73: a name over each crafting station within RANGE meters of the player, so a new player sees
## where to craft; the E prompt (CraftingView) takes over within Recipe.REACH. Client only, drawn
## on the HUD from the camera's projection.

## Meters from which a label shows.
const RANGE := 15.0
## Meters above the station's feet.
const LIFT := 2.6

var camera: Camera3D
var me: Node3D
var world: World


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if camera == null or me == null or world == null:
		return
	var font := get_theme_font("font", "Label")
	for station: Array in CraftingView.stations(world.building, me.global_position, RANGE):
		var feet: Vector3 = station[0]
		var meters := feet.distance_to(me.global_position)
		var up := (
			(feet - Layout.realm_at(feet).center).normalized()
			if Layout.realm_at(feet)
			else Vector3.UP
		)
		var point := feet + up * LIFT
		if meters > RANGE or camera.is_position_behind(point):
			continue
		var text := "%s  %d m" % [str(station[1]).capitalize(), roundi(meters)]
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		var at := camera.unproject_position(point) - Vector2(width * 0.5, 0.0)
		draw_string_outline(font, at, text, 0, -1, 16, 4, Color(0, 0, 0, 0.7))
		draw_string(font, at, text, 0, -1, 16, MapPanel.STATION)
