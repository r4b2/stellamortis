class_name Hud
extends CanvasLayer
## Health and stamina bars with the damage taken popping next to them, the death notice, a
## controls hint (PLAN §4.5), and on top the realm's name, the Warden's bar and the notice when it
## has fallen (PLAN §4.6). Thin bars, spaced capitals in Cinzel (OFL), parchment and old
## blood colors: grim and quiet, not a toy.

## One binding per line (M73), shown while Settings.hints is on.
const HINT := (
	"LMB attack   Q heavy (hold: charge)   F weapon skill\n"
	+ "after a block: Q counter\n"
	+ "RMB shield (just before a hit: parry)\n"
	+ "attack in the air: jump attack\n"
	+ "Crossbow: RMB aim, hold LMB to draw, release to shoot\n"
	+ "1 / 2 / wheel: weapon\n"
	+ "Ctrl / C roll\n"
	+ "Shift sprint\n"
	+ "Space jump\n"
	+ "R drink flask\n"
	+ "Z crouch\n"
	+ "E pick up / open / light or rest at a shrine (then M: travel)\n"
	+ "hold E by a downed ally: lift them\n"
	+ "E at a workbench or smithy: craft\n"
	+ "Axe on trees, pickaxe on stone and ore (hit them)\n"
	+ "G emotes\n"
	+ "H sheathe weapons\n"
	+ "MMB ping\n"
	+ "K character\n"
	+ "Esc menu\n"
	+ "F3 debug\n"
	+ "F4 graphics"
)
const TEXT := Menus.PARCHMENT
const HEALTH := Color(0.62, 0.12, 0.1)
const STAMINA := Color(0.6, 0.55, 0.32)
const BOSS := Color(0.5, 0.08, 0.07)
## M52: the flask's charges beside the health bar, and the rest bar.
const FLASK := Color(1.0, 0.6, 0.25)
const XP := Color(0.85, 0.66, 0.3)
## Seconds the level-up banner stays.
const BANNER_TIME := 3.5

var player: SimPlayer
## The lobby room code friends join with, "" when not hosting through the lobby.
var room := ""
## Stays on screen while set (the connection to the server is silent).
var warning := ""
## What is in reach to pick up or open (ObjectsView), "" for nothing, in `prompt_color`.
var prompt := ""
var prompt_color := TEXT
## M52: how far the own rest is (0 to 1), below 0 for none (ShrinesView).
var rest := -1.0
var hotbar: Hotbar
var weapon_bar: WeaponBar
var minimap: Minimap
var compass: Compass
var emote_wheel: EmoteWheel
## M67: the build mode's piece wheel (PieceDef.IDS order).
var piece_wheel: EmoteWheel
var world_markers: WorldMarkers
var chat_box: ChatBox
var status_bars: StatusBars
## The character panel (M57, K).
var character: CharacterPanel
## M58: the crafting station's panel (CraftingView opens it).
var station: StationPanel
## Flat damage off per type from the own worn gear (Stats.resist of the client's copy):
## hits of those types pop tinted.
var worn_resist: Dictionary[int, float] = {}
var _hint: Label
var _health: ProgressBar
var _flask: Label
var _rest: ProgressBar
var _stamina: ProgressBar
var _dead: Label
## M56: the screen dims while the own player is down.
var _dim: ColorRect
var _crosshair: Crosshair
var _goal: Label
var _room: Label
var _notice: Label
var _prompt: Label
var _notice_left := 0.0
var _warning: Label
var _boss_bar: ProgressBar
var _last_health := -1.0
var _respawns := -1
var _xp: ProgressBar
var _banner: Label
var _banner_left := 0.0
## The level the HUD last showed (-1 before the first): a higher one raises the banner.
var _shown_level := -1


func _ready() -> void:
	var theme := Menus.theme(true)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = theme
	add_child(root)
	_dim = ColorRect.new()
	_dim.color = Color(0.06, 0.0, 0.0, 0.55)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.visible = false
	root.add_child(_dim)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	box.position = Vector2(24, -84)
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	_health = _bar(HEALTH, 300)
	_stamina = _bar(STAMINA, 240)
	_xp = _bar(XP, 240)
	_xp.custom_minimum_size.y = 3
	var health_row := HBoxContainer.new()
	health_row.add_theme_constant_override("separation", 10)
	box.add_child(health_row)
	health_row.add_child(_health)
	_flask = Label.new()
	_flask.add_theme_font_size_override("font_size", 15)
	_flask.add_theme_color_override("font_color", FLASK)
	health_row.add_child(_flask)
	box.add_child(_stamina)
	box.add_child(_xp)
	status_bars = StatusBars.new()
	box.add_child(status_bars)

	var hint := Label.new()
	_hint = hint
	hint.text = HINT
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.modulate = Color(1, 1, 1, 0.45)
	hint.add_theme_font_override("font", Menus.body_font())
	hint.add_theme_font_size_override("font_size", 14)
	hint.set_anchors_and_offsets_preset(
		Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 16
	)
	hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(hint)

	_crosshair = Crosshair.new()
	_crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	root.add_child(_crosshair)

	var top := VBoxContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 52)
	top.grow_horizontal = Control.GROW_DIRECTION_BOTH
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(top)
	_goal = Label.new()
	_goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_goal.add_theme_font_size_override("font_size", 19)
	top.add_child(_goal)
	_boss_bar = _bar(BOSS, 560)
	_boss_bar.custom_minimum_size.y = 8
	top.add_child(_boss_bar)

	_room = Label.new()
	_room.add_theme_font_size_override("font_size", 15)
	_room.modulate = Color(1, 1, 1, 0.8)
	_room.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, 16)
	_room.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_room.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(_room)
	compass = Compass.new()
	compass.set_anchors_preset(Control.PRESET_CENTER_TOP)
	compass.offset_left = -Compass.WIDTH * 0.5
	compass.offset_right = Compass.WIDTH * 0.5
	compass.offset_top = 8.0
	compass.offset_bottom = 8.0 + Compass.HEIGHT
	root.add_child(compass)
	minimap = Minimap.new()
	minimap.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	minimap.offset_left = -16.0 - Minimap.SIZE
	minimap.offset_right = -16.0
	minimap.offset_top = 48.0
	minimap.offset_bottom = 48.0 + Minimap.SIZE
	root.add_child(minimap)
	world_markers = WorldMarkers.new()
	root.add_child(world_markers)
	emote_wheel = EmoteWheel.new()
	root.add_child(emote_wheel)
	piece_wheel = EmoteWheel.new()
	for id in PieceDef.IDS:
		piece_wheel.titles.append(PieceDef.by_id(id).title)
	root.add_child(piece_wheel)
	chat_box = ChatBox.new()
	root.add_child(chat_box)
	_notice = Label.new()
	_notice.add_theme_font_size_override("font_size", 18)
	_notice.set_anchors_and_offsets_preset(
		Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 140
	)
	_notice.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_notice.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_notice)
	_prompt = Label.new()
	_prompt.add_theme_font_size_override("font_size", 20)
	_prompt.set_anchors_and_offsets_preset(
		Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 190
	)
	_prompt.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(_prompt)
	_rest = _bar(FLASK, 220)
	_rest.set_anchors_and_offsets_preset(
		Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 176
	)
	_rest.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_rest.max_value = 1.0
	root.add_child(_rest)
	hotbar = Hotbar.new()
	hotbar.set_anchors_and_offsets_preset(
		Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 16
	)
	hotbar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	hotbar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	root.add_child(hotbar)
	weapon_bar = WeaponBar.new()
	weapon_bar.set_anchors_and_offsets_preset(
		Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 16
	)
	weapon_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	weapon_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	weapon_bar.offset_right = -(Hotbar.WIDTH / 2.0 + 16.0)
	root.add_child(weapon_bar)
	_warning = Label.new()
	_warning.add_theme_font_size_override("font_size", 22)
	_warning.add_theme_color_override("font_color", Color(0.9, 0.5, 0.38))
	_warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_warning)

	_dead = Label.new()
	_dead.text = "YOU DIED"
	_dead.add_theme_font_size_override("font_size", 52)
	_dead.add_theme_constant_override("outline_size", 0)
	_dead.add_theme_color_override("font_color", Color(0.62, 0.1, 0.08))
	_dead.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_dead.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dead.visible = false
	root.add_child(_dead)
	_banner = Menus.title("", 44)
	_banner.add_theme_color_override("font_color", XP)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_banner.position.y = 150
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.visible = false
	root.add_child(_banner)
	character = CharacterPanel.new()
	root.add_child(character)
	station = StationPanel.new()
	root.add_child(station)


## Whether a full panel of the HUD (character, station) covers the game.
func covering() -> bool:
	return character.visible or station.visible or piece_wheel.visible


func _bar(color: Color, width: float) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(width, 6)
	bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.02, 0.03, 0.04, 0.6)
	back.border_color = Color(TEXT, 0.25)
	back.set_border_width_all(1)
	back.expand_margin_left = 1
	back.expand_margin_right = 1
	back.expand_margin_top = 1
	back.expand_margin_bottom = 1
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", back)
	return bar


## A line near the bottom for a few seconds, in `color` when given (a pickup's rarity, M51).
func notice(text: String, color := Color.TRANSPARENT) -> void:
	_notice.text = text
	if color.a > 0.0:
		_notice.add_theme_color_override("font_color", color)
	else:
		_notice.remove_theme_color_override("font_color")
	_notice_left = 2.5


func _process(delta: float) -> void:
	visible = player != null
	if player == null:
		return
	_notice_left = maxf(0.0, _notice_left - delta)
	_notice.visible = _notice_left > 0.0
	_prompt.text = prompt
	_prompt.add_theme_color_override("font_color", prompt_color)
	_warning.text = warning
	_warning.visible = warning != ""
	_room.text = "Room %s  (F2 copies it)" % room if room != "" else ""
	_health.max_value = player.max_health()
	_health.value = player.health
	_flask.text = "FLASK %d/%d" % [player.flask_charges, player.flask_max]
	_flask.visible = player.flask_max > 0
	_flask.modulate.a = 1.0 if player.flask_charges > 0 else 0.4
	# The rest bar doubles as the lift bar (M56: holding E over a downed ally).
	var lift := player.revive_progress / float(Combat.ticks(Tuning.data().revive_time))
	_rest.visible = rest >= 0.0 or player.revive_progress > 0
	_rest.value = maxf(rest, lift)
	_show_damage()
	_stamina.max_value = player.max_stamina()
	_stamina.value = player.stamina
	status_bars.show_for(player.status_meter, player.status_left)
	_show_level(delta)
	var downed := player.action == SimPlayer.Action.DOWNED
	_dim.visible = downed
	_dead.visible = player.action == SimPlayer.Action.DEAD or downed
	var left := (player.action_length - player.action_time) / float(Combat.TICKRATE)
	_dead.text = "DOWN  %d" % ceili(maxf(left, 0.0)) if downed else "YOU DIED"
	var crossbow := player.weapon_type().ranged
	weapon_bar.set_active(player.weapon)
	weapon_bar.show_skill(player.weapon_type().skill != &"", player.skill_cooldown)
	_hint.visible = Settings.hints
	_crosshair.ring = crossbow
	_crosshair.visible = player.action != SimPlayer.Action.DEAD and (crossbow or Settings.crosshair)
	var draw := 0.0
	if player.action == SimPlayer.Action.DRAW:
		draw = clampf(float(player.action_time) / player.draw_ticks(), 0.0, 1.0)
	elif player.action == SimPlayer.Action.SHOOT:
		draw = -1.0 + float(player.action_time) / PlayerBolts.recover_ticks(player)
	_crosshair.charge = draw
	_show_encounter()


## Pops the damage the own player just took next to the health bar: blocked hits smaller and
## grey. A respawn refills health without popping.
func _show_damage() -> void:
	if _respawns != player.respawns:
		_respawns = player.respawns
		_last_health = player.health
	var lost := _last_health - player.health
	_last_health = player.health
	if lost < 0.5:
		return
	var blocked := player.action == SimPlayer.Action.BLOCK
	var label := Label.new()
	label.text = "-%d" % roundi(lost)
	label.add_theme_font_size_override("font_size", 18 if blocked else 26)
	var color := Color(0.6, 0.62, 0.64) if blocked else HEALTH.lightened(0.25)
	if _resisted():
		color = color.lerp(Menus.PARCHMENT, 0.6)
	label.add_theme_color_override("font_color", color)
	var bar := _health.get_global_rect()
	label.position = Vector2(bar.end.x + 12.0 + randf_range(0.0, 16.0), bar.position.y - 14.0)
	_dead.get_parent().add_child(label)
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, "position:y", label.position.y - 36.0, 0.9)
	tween.tween_property(label, "modulate:a", 0.0, 0.6).set_delay(0.4)
	tween.chain().tween_callback(label.queue_free)


## Whether the own gear's type resistance took part of the hit just taken: the attack of the
## nearest enemy striking (else the nearest shooter's bolt) has a type the gear resists. A view
## guess; the server dealt the numbers.
func _resisted() -> bool:
	if worn_resist.is_empty():
		return false
	var def: AttackDef = null
	var nearest := INF
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy.action == Enemy.Action.HIDDEN:
			continue
		var gap := enemy.global_position.distance_to(player.global_position)
		var striking := enemy.striking()
		if gap < nearest and (striking or enemy.bolt_slots() > 0):
			nearest = gap
			def = enemy.attack_def() if striking else enemy.shot_def()
	if def == null:
		return false
	for type: int in def.shares():
		if worn_resist.get(type, 0.0) > 0.0:
			return true
	return false


func _show_encounter() -> void:
	_boss_bar.visible = false
	_goal.text = ""
	if player == null:
		return
	var place := Layout.place_at(player.global_position)
	var fight := Encounter.of(self, String(place))
	if fight == null:
		return
	match fight.phase:
		Encounter.Phase.IDLE:
			_goal.text = String(place).to_upper()
		Encounter.Phase.BOSS:
			var boss := fight.boss
			var enraged := "   ENRAGED" if boss.phase_2() else ""
			_goal.text = fight.realm.boss_title.to_upper() + enraged
			_boss_bar.visible = true
			_boss_bar.max_value = boss.max_health
			_boss_bar.value = boss.health
		Encounter.Phase.CLEARED:
			_goal.text = fight.realm.boss_title.to_upper() + " HAS FALLEN"


## Four short ticks around a gap, and a thin ring that fills while the shot charges (charge 0..1)
## and empties, dim, while the next shot reloads (charge -1..0, M73), with the ranged weapon;
## otherwise a 2 px dot (Settings.crosshair).
class Crosshair:
	extends Control

	var ring := true:
		set(value):
			if value != ring:
				ring = value
				queue_redraw()

	var charge := 0.0:
		set(value):
			if value != charge:
				charge = value
				queue_redraw()

	func _draw() -> void:
		if not ring:
			draw_circle(Vector2.ZERO, 1.0, Color(TEXT, 0.85))
			return
		var tick := Color(TEXT, 0.85)
		for direction: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(direction * 5.0, direction * 11.0, tick, 1.5, true)
		draw_arc(Vector2.ZERO, 16.0, 0.0, TAU, 64, Color(TEXT, 0.15), 1.0, true)
		if charge > 0.0:
			var full := charge >= 1.0
			var color := Gear.EMBER.lightened(0.3) if full else Color(TEXT, 0.9)
			draw_arc(Vector2.ZERO, 16.0, -PI / 2.0, -PI / 2.0 + TAU * charge, 64, color, 2.0, true)
		elif charge < 0.0:
			draw_arc(Vector2.ZERO, 16.0, -PI / 2.0, -PI / 2.0 - TAU * charge, 64, Color(TEXT, 0.4))


## The XP bar toward the next level, and a banner when the level rises (Settings.progress is
## what the server last said).
func _show_level(delta: float) -> void:
	var level := int(Settings.progress.get("level", 1))
	_xp.max_value = Levels.data().need(level)
	_xp.value = int(Settings.progress.get("xp", 0))
	if _shown_level >= 0 and level > _shown_level:
		_banner.text = "LEVEL %d" % level
		_banner_left = BANNER_TIME
	_shown_level = level
	_banner_left = maxf(0.0, _banner_left - delta)
	_banner.visible = _banner_left > 0.0
	_banner.modulate.a = clampf(_banner_left, 0.0, 1.0)
