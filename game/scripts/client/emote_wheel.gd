class_name EmoteWheel
extends Control
## The emote wheel (M54): held open with G, the mouse free and put in its middle; releasing G
## plays the emote under the mouse (Party.EMOTES 1 to 8), nothing inside the dead zone. Client
## only; GameClient opens and closes it and sends the pick.

const RADIUS := 150.0
const INNER := 46.0
const SEGMENTS := 8
const FILL := Color(0.05, 0.045, 0.04, 0.72)
const LIT := Color(0.32, 0.26, 0.17, 0.88)
const EDGE := Color(0.86, 0.8, 0.68, 0.35)


## The segment (0 at the top, clockwise) a mouse offset from the middle points at, -1 inside the
## dead zone.
static func pick(offset: Vector2, dead_zone := INNER) -> int:
	if offset.length() < dead_zone:
		return -1
	# Clockwise from straight up: atan2 of (x, -y), segment 0 centered on the top.
	var angle := fposmod(atan2(offset.x, -offset.y) + PI / SEGMENTS, TAU)
	return int(angle / (TAU / SEGMENTS)) % SEGMENTS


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
	return pick(_offset()) + 1


func _offset() -> Vector2:
	return get_local_mouse_position() - size * 0.5


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	var middle := size * 0.5
	var lit := pick(_offset())
	var font := get_theme_font("font", "Label")
	var step := TAU / SEGMENTS
	for i in SEGMENTS:
		var from := -PI * 0.5 + (i - 0.5) * step
		var points := PackedVector2Array()
		for k in 9:
			points.append(middle + Vector2.from_angle(from + step * k / 8.0) * RADIUS)
		for k in range(8, -1, -1):
			points.append(middle + Vector2.from_angle(from + step * k / 8.0) * INNER)
		draw_colored_polygon(points, LIT if i == lit else FILL)
		draw_line(
			middle + Vector2.from_angle(from) * INNER,
			middle + Vector2.from_angle(from) * RADIUS,
			EDGE,
			1.0
		)
		var title: String = Party.EMOTES[i + 1][0]
		var at := middle + Vector2.from_angle(from + step * 0.5) * (INNER + RADIUS) * 0.5
		var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		var color := Color.WHITE if i == lit else Menus.PARCHMENT
		draw_string(font, at + Vector2(-width * 0.5, 6.0), title, 0, -1, 18, color)
	draw_arc(middle, RADIUS, 0.0, TAU, 64, EDGE, 1.5)
	draw_arc(middle, INNER, 0.0, TAU, 32, EDGE, 1.5)
