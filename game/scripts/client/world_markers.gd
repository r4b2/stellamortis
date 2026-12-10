class_name WorldMarkers
extends Control
## Pings on screen (M54): a diamond where the ping is with who, what and how far; one off screen
## or behind the camera sticks to the screen's edge. Other players out of view are an arrow at
## the edge with name and distance (in view, their Label3D names them). Off with Settings.marks.
## Client only, drawn on the HUD.

## Pixels kept free along the screen's edge.
const MARGIN := 28.0
## Meters above the pinged ground the marker floats.
const LIFT := 1.2

var marks: Marks
var camera: Camera3D
var me: Node3D
## The players node of the World (others are drawn when out of view).
var players: Node
## The grave holding the own XP is marked (M57).
var objects: ObjectsView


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


## Whether a player at this screen point needs an edge arrow: behind the camera or off screen.
static func out_of_view(screen_pos: Vector2, behind: bool, rect: Rect2) -> bool:
	return behind or not rect.grow(-MARGIN).has_point(screen_pos)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	visible = Settings.marks
	queue_redraw()


func _draw() -> void:
	if marks == null or camera == null or me == null:
		return
	var font := get_theme_font("font", "Label")
	var rect := Rect2(Vector2.ZERO, size)
	_draw_players(font, rect)
	_draw_grave(font, rect)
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


## Players out of view: an arrow at the edge pointing their way, with name and distance.
func _draw_players(font: Font, rect: Rect2) -> void:
	if players == null:
		return
	for node in players.get_children():
		var player := node as SimPlayer
		if player == null or player == me:
			continue
		var point := player.global_position + player.up * (SimPlayer.HEIGHT + 0.3)
		var behind := camera.is_position_behind(point)
		var screen := camera.unproject_position(point)
		if not out_of_view(screen, behind, rect):
			continue
		var p := edge_point(screen, behind, rect)
		var out := (p - rect.get_center()).normalized()
		var tip := PackedVector2Array(
			[
				p + out * 9.0,
				p - out * 5.0 + out.orthogonal() * 7.0,
				p - out * 5.0 - out.orthogonal() * 7.0
			]
		)
		draw_colored_polygon(tip, MapPanel.FRIEND)
		var meters := roundi(me.global_position.distance_to(player.global_position))
		var text := "%s  %d m" % [player.player_name, meters]
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		var at := p - out * 22.0 + Vector2(-width * 0.5, 5.0)
		at.x = clampf(at.x, 4.0, size.x - width - 4.0)
		draw_string_outline(font, at, text, 0, -1, 15, 4, Color(0, 0, 0, 0.7))
		draw_string(font, at, text, 0, -1, 15, MapPanel.FRIEND)


## The own grave with XP in it: a bone diamond with the XP and the distance, at the edge when
## out of view.
func _draw_grave(font: Font, rect: Rect2) -> void:
	var grave := objects.own_grave() if objects != null else null
	if grave == null:
		return
	var point := grave.rest + grave.up * LIFT
	var p := edge_point(camera.unproject_position(point), camera.is_position_behind(point), rect)
	Marks.draw_diamond(self, p, ObjectsView.GraveLook.BONE, 9.0)
	var meters := roundi(me.global_position.distance_to(grave.rest))
	var text := "Your grave  %d XP  %d m" % [grave.xp, meters]
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var at := Vector2(clampf(p.x - width * 0.5, 4.0, size.x - width - 4.0), p.y - 14.0)
	draw_string_outline(font, at, text, 0, -1, 15, 4, Color(0, 0, 0, 0.7))
	draw_string(font, at, text, 0, -1, 15, ObjectsView.GraveLook.BONE)
