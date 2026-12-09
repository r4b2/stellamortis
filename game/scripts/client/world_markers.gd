class_name WorldMarkers
extends Control
## Pings on screen (M54): a diamond where the ping is with who, what and how far; one off screen
## or behind the camera sticks to the screen's edge. Client only, drawn on the HUD.

## Pixels kept free along the screen's edge.
const MARGIN := 28.0
## Meters above the pinged ground the marker floats.
const LIFT := 1.2

var marks: Marks
var camera: Camera3D
var me: Node3D


## Where a marker goes: the projected point when it is in front and inside `rect` (shrunk by
## MARGIN), else on the shrunk edge in its direction from the middle (mirrored when behind).
static func edge_point(screen_pos: Vector2, behind: bool, rect: Rect2) -> Vector2:
	var inner := rect.grow(-MARGIN)
	if not behind and inner.has_point(screen_pos):
		return screen_pos
	var middle := inner.get_center()
	var direction := screen_pos - middle
	if behind:
		direction = -direction
	if direction.length_squared() < 0.0001:
		direction = Vector2.DOWN
	var half := inner.size * 0.5
	var scale := minf(
		half.x / maxf(absf(direction.x), 0.0001), half.y / maxf(absf(direction.y), 0.0001)
	)
	return middle + direction * scale


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if marks == null or camera == null or me == null:
		return
	var font := get_theme_font("font", "Label")
	var rect := Rect2(Vector2.ZERO, size)
	var realm := Layout.realm_at(me.global_position)
	for ping in marks.pings_in(realm):
		var at: Vector3 = ping["at"]
		var up := (at - realm.center).normalized() if realm != null else Vector3.UP
		var point := at + up * LIFT
		var behind := camera.is_position_behind(point)
		var p := edge_point(camera.unproject_position(point), behind, rect)
		var color: Color = Marks.KIND_COLORS[ping["kind"]]
		Marks.draw_diamond(self, p, color, 9.0)
		var meters := roundi(me.global_position.distance_to(at))
		var text := "%s  %d m" % [Marks.ping_text(ping), meters]
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var left := clampf(p.x - width * 0.5, 4.0, size.x - width - 4.0)
		draw_string_outline(
			font, Vector2(left, p.y - 14.0), text, 0, -1, 15, 4, Color(0, 0, 0, 0.7)
		)
		draw_string(font, Vector2(left, p.y - 14.0), text, 0, -1, 15, color)
