class_name SkyView
extends Node3D
## The sky and its light (M44): one directional light that is the sun by day and the moon by
## night (two with shadows cost too much), the sky shader, ambient light and fog, blended from
## the realm palette's sky entries (Palette.sky, sky_numbers) by the time of day (Daylight).
## Client only: Arena makes it when it draws. Not named Sky: that is a native class.

const PHASES: Array[String] = ["night", "dawn", "day", "dusk"]
const COLORS: Array[String] = ["sky_top", "sky_horizon", "sun", "ambient", "fog"]
const NUMBERS: Array[String] = ["sun_energy", "ambient_energy", "fog_density"]
## The moon stands here in the walker's local frame (degrees, Basis.from_euler).
const MOON_ROTATION := Vector3(-38.0, 30.0, 0.0)
## Where the sky's banded moon-planet hangs in the walker's local frame.
const PLANET_DIRECTION := Vector3(-0.45, 0.32, -0.83)
## How fast the light and sky follow a walker's local up on a round realm (per second,
## exponential), so crossing a pole of the frame does not snap.
const FOLLOW := 1.5
## Degrees the sun moves at once (about every 0.2 s of a 1800 s day). A step of 0.5 ticked like a
## clock hand about every 3 s (M73); a sun that moves every frame makes shadow cascades shimmer.
const SUN_STEP := 0.03
## How far the sun's path leans from the zenith to the south (degrees): a low northern sun.
const SUN_TILT := 55.0
## The sun's angle along its path stops here (degrees from noon), a little above the horizon,
## so it never lights the ground from below in the dark edges of dawn and dusk.
const SUN_MAX_ANGLE := 80.0
## Hours around the switch between sun and moon (start of dawn, end of dusk) over which the
## light fades to nothing and back, so the jump of its direction is never seen.
const SWITCH_HOURS := 0.25
## Fog density never goes above this, however thick the mist: past it the player is blind.
const FOG_CAP := 0.04

## Mist from 0 to 1 (WeatherView): fog thickens from the hour's density toward the palette's
## "fog_density_mist".
var fog_boost := 0.0
## Any weather from 0 to 1 (WeatherView): clouds the night sky (stars and nebula fade).
var overcast := 0.0

var environment: Environment
var light: DirectionalLight3D
var _sky: ShaderMaterial
## The walker's local frame, eased toward the target (FOLLOW).
var _frame := Basis()
var _framed := false


func _init() -> void:
	name = "SkyView"
	light = DirectionalLight3D.new()
	light.rotation = MOON_ROTATION * (PI / 180.0)
	light.shadow_enabled = true
	light.directional_shadow_max_distance = 140.0
	add_child(light)

	_sky = ShaderMaterial.new()
	_sky.shader = load("res://shaders/space_sky.gdshader")
	_sky.set_shader_parameter("nebula_warm", Color(0.1, 0.06, 0.1))
	_sky.set_shader_parameter("nebula_cold", Color(0.03, 0.04, 0.09))
	_sky.set_shader_parameter("horizon_glow", Color(0.2, 0.14, 0.16))
	_sky.set_shader_parameter("planet_size", 0.2)
	_sky.set_shader_parameter("planet_light", Color(0.78, 0.74, 0.66))
	_sky.set_shader_parameter("planet_dark", Color(0.5, 0.46, 0.42))
	var sky := Sky.new()
	sky.sky_material = _sky
	sky.process_mode = Sky.PROCESS_MODE_REALTIME

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# The night sky is mostly black, so ambient light comes from the palette's color instead.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.25
	env.ssao_enabled = true
	env.ssao_intensity = 1.2
	# No SSIL or SDFGI anywhere: they darken shade here (M41 task 1, Graphics).
	env.ssil_enabled = false
	env.sdfgi_enabled = false
	env.glow_enabled = true
	env.glow_bloom = 0.06
	# Muted: grim, not cute. Barely any extra contrast, which crushed the shadows to black.
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.02
	env.adjustment_saturation = 0.85
	env.fog_enabled = true
	env.fog_sky_affect = 0.0
	# Only the zones' FogVolumes add volumetric fog.
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0
	env.volumetric_fog_emission_energy = 1.0
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	environment = env
	add_child(world_env)
	update(Layout.start_realm().center + Layout.start_realm().arrival * 1000.0, 0.0, 0.0)


## Lights the world for a walker at `point` at that world time: the realm's palette blended by
## the hour, the light's direction in the walker's local frame (on a round realm up is local).
func update(point: Vector3, world_seconds: float, delta: float) -> void:
	var def := Layout.realm_at(point)
	var up := Vector3.UP if def == null else (point - def.center).normalized()
	var target := SimPlayer.frame(up, SimPlayer._tangent(Vector3.FORWARD, up))
	_frame = target if not _framed else _frame.slerp(target, 1.0 - exp(-FOLLOW * delta))
	_framed = true
	var palette := Palette.of((def if def != null else Layout.start_realm()).id)
	var look := blend(palette, world_seconds)
	var hour := Daylight.hour(world_seconds)
	light.basis = _frame * light_basis(hour)
	light.light_color = look["sun"]
	light.light_energy = look["sun_energy"] * switch_fade(hour)
	environment.ambient_light_color = look["ambient"]
	environment.ambient_light_energy = look["ambient_energy"]
	environment.fog_light_color = look["fog"]
	environment.fog_density = fog_density(
		look["fog_density"], palette.sky_numbers["fog_density_mist"], fog_boost
	)
	_sky.set_shader_parameter("sky_up", up)
	_sky.set_shader_parameter("planet_direction", _frame * PLANET_DIRECTION)
	_sky.set_shader_parameter("day", look["day"])
	_sky.set_shader_parameter("overcast", overcast)
	_sky.set_shader_parameter("sky_top", look["sky_top"])
	_sky.set_shader_parameter("sky_horizon", look["sky_horizon"])


## The palette's sky at that time: NIGHT and DAY take their entries, DAWN goes night, dawn, day
## and DUSK day, dusk, night by Daylight.progress; "day" is Daylight.light (the sky shader's).
static func blend(palette: Palette, world_seconds: float) -> Dictionary:
	var p := Daylight.progress(world_seconds)
	var from := "night"
	var to := "night"
	# Each half of dawn and dusk blends one pair of entries.
	var weight := fposmod(p * 2.0, 1.0)
	match Daylight.phase(world_seconds):
		Daylight.Phase.NIGHT:
			weight = 0.0
		Daylight.Phase.DAY:
			from = "day"
			to = "day"
			weight = 0.0
		Daylight.Phase.DAWN:
			from = "night" if p < 0.5 else "dawn"
			to = "dawn" if p < 0.5 else "day"
		Daylight.Phase.DUSK:
			from = "day" if p < 0.5 else "dusk"
			to = "dusk" if p < 0.5 else "night"
	var look := {"day": Daylight.light(world_seconds)}
	for key in COLORS:
		var a: Color = palette.sky[key + "_" + from]
		look[key] = a.lerp(palette.sky[key + "_" + to], weight)
	for key in NUMBERS:
		look[key] = lerpf(
			palette.sky_numbers[key + "_" + from], palette.sky_numbers[key + "_" + to], weight
		)
	look["ambient_energy"] = maxf(look["ambient_energy"], palette.sky_numbers["ambient_floor"])
	return look


## The fog density with mist: from the hour's density toward the mist's by boost, never below
## the hour's (thinner fog would show the realm's curve, PLAN §4.8) and never above FOG_CAP.
static func fog_density(hour_density: float, mist_density: float, boost: float) -> float:
	return clampf(lerpf(hour_density, mist_density, boost), hour_density, FOG_CAP)


## The light's rotation in the walker's local frame (+Z north, -X east) at that hour: the sun
## from the middle of dawn to the middle of dusk along a path leaning south, in SUN_STEP steps;
## at night (Daylight.Phase.NIGHT) the moon's fixed place.
static func light_basis(hour: float) -> Basis:
	var b := Daylight.bounds()
	if hour < b[0] or hour >= b[3]:
		return Basis.from_euler(MOON_ROTATION * (PI / 180.0))
	var sunrise := (b[0] + b[1]) * 0.5
	var sunset := (b[2] + b[3]) * 0.5
	var angle := (hour - (sunrise + sunset) * 0.5) / (sunset - sunrise) * PI
	var limit := deg_to_rad(SUN_MAX_ANGLE)
	angle = snappedf(clampf(angle, -limit, limit), deg_to_rad(SUN_STEP))
	var tilt := deg_to_rad(SUN_TILT)
	# Morning (negative angle) is east, -X; noon stands in the south, -Z.
	var toward := Vector3(sin(angle), cos(angle) * cos(tilt), -cos(angle) * sin(tilt))
	return Basis.looking_at(-toward, Vector3.UP)


## 1 most of the day and night, falling to 0 at the switch between moon and sun (the start of
## dawn and the end of dusk) over SWITCH_HOURS each side.
static func switch_fade(hour: float) -> float:
	var b := Daylight.bounds()
	var near := 24.0
	for at: float in [b[0], b[3]]:
		var d := absf(hour - at)
		near = minf(near, minf(d, 24.0 - d))
	return clampf(near / SWITCH_HOURS, 0.0, 1.0)
