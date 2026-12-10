class_name StatusView
extends Node3D
## What statuses (M50, Status) look like on a body, for PlayerView and EnemyView: a sound and,
## for bleed, a spray when an effect starts, particles and a tint while it runs, a crackle loop
## while it burns, and for enemies small meters under the health bar while one builds or runs.
## The view calls show_state once a frame with the body's rolled back arrays.

## Status colors by Status.Kind: blood, ember, ice, bile (apart from the rarity, gate and gold
## colors of docs/STYLE.md).
const COLORS: Array[Color] = [
	Color(0.62, 0.05, 0.06),
	Color(1.0, 0.45, 0.1),
	Color(0.66, 0.86, 1.0),
	Color(0.48, 0.68, 0.12),
]
const SOUNDS: Array[StringName] = [&"hit", &"hit_fire", &"hit_frost", &"hit_poison"]
const PARTICLES: Array[HitEffects.Kind] = [
	HitEffects.Kind.BLOOD, HitEffects.Kind.EMBERS, HitEffects.Kind.FROST, HitEffects.Kind.POISON
]
## Seconds between particle puffs and tints of a running effect.
const EVERY := 0.4
const TINT_ALPHA := 0.3
const BAR_SIZE := Vector2(0.9, 0.06)
const BAR_GAP := 0.08

## Set by show_state: a burn or poison tick dealt its damage since the last frame, so the view
## skips its hit effects for that drop in health.
var ticked := false
## The body's height (particles) and where the meters hang from (the health bar's height).
var height := 1.8
var bar_top := 2.3
var _seen := Status.fresh()
var _wait := 0.0
var _crackle: AudioStreamPlayer3D
var _bars: Array[MeshInstance3D] = []


## A view for a body; `bars` adds the meters (enemies; the own player has the HUD's).
func _init(bars: bool) -> void:
	name = "Status"
	if not bars:
		return
	for kind in Status.COUNT:
		var quad := QuadMesh.new()
		quad.size = BAR_SIZE
		var material := ShaderMaterial.new()
		material.shader = load("res://shaders/billboard_bar.gdshader")
		material.set_shader_parameter("color", COLORS[kind])
		var bar := MeshInstance3D.new()
		bar.mesh = quad
		bar.material_override = material
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bar.visible = false
		add_child(bar)
		_bars.append(bar)


## A meter's fill (0..1) as shown: the buildup while it builds, the time left while it runs.
static func fill(meters: PackedInt32Array, left: PackedInt32Array, kind: int) -> float:
	if left[kind] > 0:
		return clampf(float(left[kind]) / Status.ticks_of(kind, Tuning.data()), 0.0, 1.0)
	return float(meters[kind]) / Status.FULL


## Whether burn or poison dealt a tick between two frames' ticks left (a period boundary lies in
## [now, before)).
static func dot_ticked(before: PackedInt32Array, now: PackedInt32Array, period: int) -> bool:
	for kind: int in [Status.Kind.BURN, Status.Kind.POISON]:
		var was := before[kind]
		var is_left := now[kind]
		if is_left < was and (was - 1) / period >= (is_left + period - 1) / period:
			return true
	return false


## One frame of a body's statuses; `shown`: the body is drawn. Returns a tint to flash on the
## model (alpha 0: none).
func show_state(
	meters: PackedInt32Array, left: PackedInt32Array, delta: float, shown: bool
) -> Color:
	var t := Tuning.data()
	ticked = dot_ticked(_seen, left, maxi(1, Combat.ticks(t.status_period)))
	var up := global_basis.y
	for kind in Status.COUNT:
		if left[kind] > _seen[kind] and shown:
			Sounds.play(self, SOUNDS[kind], -4.0)
			if kind == Status.Kind.BLEED:
				HitEffects.burst(self, global_position + up * height * 0.6, up, PARTICLES[kind])
	_seen = left.duplicate()
	for kind in _bars.size():
		var value := fill(meters, left, kind)
		_bars[kind].visible = shown and value > 0.0
		_bars[kind].position.y = bar_top - (kind + 1) * BAR_GAP
		(_bars[kind].material_override as ShaderMaterial).set_shader_parameter("fill", value)
	_burning(left[Status.Kind.BURN] > 0 and shown)
	_wait -= delta
	if _wait > 0.0:
		return Color.TRANSPARENT
	var tint := Color.TRANSPARENT
	for kind in Status.COUNT:
		if left[kind] <= 0 or kind == Status.Kind.BLEED:
			continue
		_wait = EVERY
		tint = Color(COLORS[kind], TINT_ALPHA)
		if shown:
			var at := global_position + up * height * randf_range(0.3, 0.9)
			HitEffects.burst(self, at, up, PARTICLES[kind])
	return tint


func _burning(on: bool) -> void:
	if on and _crackle == null:
		_crackle = Sounds.loop(self, &"torch", -8.0, 12.0)
	elif not on and _crackle != null:
		_crackle.queue_free()
		_crackle = null
