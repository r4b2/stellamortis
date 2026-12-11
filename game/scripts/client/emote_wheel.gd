class_name EmoteWheel
extends Control
## The emote wheel (M54): held open with G, the mouse free and put in its middle; releasing G
## plays the emote under the mouse (Party.EMOTES 1 to 8), nothing inside the dead zone. Client
## only; GameClient opens and closes it and sends the pick. M67: with `titles` set it is the
## build mode's piece wheel (one segment per title, wider when there are many).

const RADIUS := 150.0
const INNER := 46.0
const SEGMENTS := 8
const FILL := Color(0.05, 0.045, 0.04, 0.72)
const LIT := Color(0.32, 0.26, 0.17, 0.88)
const EDGE := Color(0.86, 0.8, 0.68, 0.35)

## Segment titles; empty: Party.EMOTES.
var titles: Array[String] = []


## The segment (0 at the top, clockwise) a mouse offset from the middle points at, -1 inside the
## dead zone.
static func pick(offset: Vector2, dead_zone := INNER, segments := SEGMENTS) -> int:
	if offset.length() < dead_zone:
		return -1
	# Clockwise from straight up: atan2 of (x, -y), segment 0 centered on the top.
	var angle := fposmod(atan2(offset.x, -offset.y) + PI / segments, TAU)
	return int(angle / (TAU / segments)) % segments


func count() -> int:
	return titles.size() if not titles.is_empty() else SEGMENTS


func _radius() -> float:
	return RADIUS * maxf(1.0, count() / 10.0)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## Shows the wheel and puts the mouse in its middle.
func open() -> void:
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Input.warp_mouse(get_viewport_rect().size * 0.5)


## Hides the wheel; the emote picked (index into Party.EMOTES), 0 for none.
func close() -> int:
	if not visible:
		return 0
	visible = false
	return pick(_offset(), INNER, count()) + 1


func _offset() -> Vector2:
	return get_local_mouse_position() - size * 0.5


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	var middle := size * 0.5
	var lit := pick(_offset(), INNER, count())
	var font := get_theme_font("font", "Label")
	var step := TAU / count()
	var radius := _radius()
	var font_size := 18 if count() <= SEGMENTS else 14
	for i in count():
		var from := -PI * 0.5 + (i - 0.5) * step
		var points := PackedVector2Array()
		for k in 9:
			points.append(middle + Vector2.from_angle(from + step * k / 8.0) * radius)
		for k in range(8, -1, -1):
			points.append(middle + Vector2.from_angle(from + step * k / 8.0) * INNER)
		draw_colored_polygon(points, LIT if i == lit else FILL)
		draw_line(
			middle + Vector2.from_angle(from) * INNER,
			middle + Vector2.from_angle(from) * radius,
			EDGE,
			1.0
		)
		var title: String = titles[i] if not titles.is_empty() else Party.EMOTES[i + 1][0]
		var at := middle + Vector2.from_angle(from + step * 0.5) * (INNER + radius) * 0.55
		var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var color := Color.WHITE if i == lit else Menus.PARCHMENT
		draw_string(font, at + Vector2(-width * 0.5, 6.0), title, 0, -1, font_size, color)
	draw_arc(middle, radius, 0.0, TAU, 64, EDGE, 1.5)
	draw_arc(middle, INNER, 0.0, TAU, 32, EDGE, 1.5)
