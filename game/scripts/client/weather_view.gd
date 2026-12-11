class_name WeatherView
extends Node3D
## The weather a player sees and hears (M44), from Weather.at for the realm the player is in:
## rain and drizzle as streaks falling along the player's local down around the camera, mist as
## thicker fog (SkyView.fog_boost), the wind as the global shader uniforms `wind` and `wind_dir`
## (project.godot [shader_globals]; sway.gdshaderinc reads them, M45), rain and gale loops on the
## Ambience bus. View only.

## Drops at full rain on High (amount_ratio scales it, HitEffects.COUNT_SCALE the preset: M73).
const RAIN_AMOUNT := 6000
## Drizzle is rain at this share of the drops.
const DRIZZLE_SHARE := 0.33
## Meters above the camera the drops start, and the half size of the box they start in.
const RAIN_HEIGHT := 12.0
const RAIN_SPREAD := 22.0
const RAIN_SPEED := 20.0

## [kind, strength] pinned by --weather, null to follow the world.
var pin: Variant = null
## What the player has now (read by GameClient for the wind's sound).
var state := Weather.make(&"clear", 0.0)
## Where the wind blows to now, world space (the `wind_dir` global).
var wind_dir := Vector3.RIGHT
var _rain: GPUParticles3D
var _sound: AudioStreamPlayer


func _ready() -> void:
	name = "WeatherView"
	_rain = _make_rain()
	add_child(_rain)
	_sound = AudioStreamPlayer.new()
	add_child(_sound)


## Each frame from GameClient: the weather at the player, drops around the camera, the mist on
## the sky, the wind uniform and the loops.
func update(
	point: Vector3, up: Vector3, world_seed: int, world_seconds: float, eye: Vector3, sky: SkyView
) -> void:
	var realm := Layout.realm_at(point)
	state = current(realm, world_seed, world_seconds, pin)
	var ratio := rain_ratio(state)
	_rain.emitting = ratio > 0.0
	_rain.amount_ratio = ratio
	_rain.global_transform = Transform3D(rain_basis(up), eye + up * RAIN_HEIGHT)
	if sky != null:
		sky.fog_boost = state.strength if state.kind == &"mist" else 0.0
		sky.overcast = state.strength
	RenderingServer.global_shader_parameter_set(&"wind", state.wind)
	var yaw := 0.0 if realm == null else Weather.wind_direction(realm, world_seed, world_seconds)
	wind_dir = wind_vector(up, yaw)
	RenderingServer.global_shader_parameter_set(&"wind_dir", wind_dir)
	Sounds.weather(_sound, state.kind, state.strength)


## The weather to show: the pinned one, else the realm's (clear outside every realm).
static func current(
	realm: RealmDef, world_seed: int, world_seconds: float, pinned: Variant
) -> Weather.State:
	if pinned is Array:
		return Weather.make(pinned[0], pinned[1])
	if realm == null:
		return Weather.make(&"clear", 0.0)
	return Weather.at(realm, world_seed, world_seconds)


## Share of RAIN_AMOUNT falling now.
static func rain_ratio(weather: Weather.State) -> float:
	match weather.kind:
		&"rain":
			return weather.strength
		&"drizzle":
			return weather.strength * DRIZZLE_SHARE
	return 0.0


## The wind's yaw (Weather.wind_direction) as a world direction in the plane of `up`.
static func wind_vector(up: Vector3, yaw: float) -> Vector3:
	return rain_basis(up) * Vector3(sin(yaw), 0.0, cos(yaw))


## The emitter's frame: its +Y is the player's up, so drops fall along local gravity, not world
## down (on a round realm they differ everywhere but at the arrival).
static func rain_basis(up: Vector3) -> Basis:
	return SimPlayer.frame(up, SimPlayer._tangent(Vector3.FORWARD, up))


func _make_rain() -> GPUParticles3D:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(RAIN_SPREAD, 1.0, RAIN_SPREAD)
	process.direction = Vector3.DOWN
	process.spread = 2.0
	process.initial_velocity_min = RAIN_SPEED * 0.9
	process.initial_velocity_max = RAIN_SPEED * 1.1
	process.gravity = Vector3.ZERO
	process.particle_flag_align_y = true
	var look := StandardMaterial3D.new()
	# Lit like the scene: unshaded drops glared white at night.
	look.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_color = Color(0.75, 0.78, 0.84, 0.5)
	var streak := BoxMesh.new()
	streak.size = Vector3(0.02, 0.6, 0.02)
	streak.material = look
	var rain := GPUParticles3D.new()
	rain.amount = maxi(1, roundi(RAIN_AMOUNT * HitEffects.COUNT_SCALE[Graphics.preset]))
	rain.lifetime = (RAIN_HEIGHT * 2.0) / RAIN_SPEED
	rain.process_material = process
	rain.draw_pass_1 = streak
	rain.emitting = false
	# Drops keep falling where they started while the camera moves on.
	rain.local_coords = false
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var reach := RAIN_SPREAD + 2.0
	rain.visibility_aabb = AABB(
		Vector3(-reach, -RAIN_HEIGHT * 2.5, -reach),
		Vector3(reach * 2.0, RAIN_HEIGHT * 3.0, reach * 2.0)
	)
	return rain
