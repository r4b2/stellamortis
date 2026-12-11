class_name AmbientEffects
extends Node3D
## The world's small life (M45), client only, view only: motes drifting in old wood by day, low
## mist in hollows at dawn, leaves blown along a gale (three emitters that follow the camera,
## child of GameClient, `update` each frame), embers rising from torches (`torch_embers`, one per
## torch), and puffs under feet (`puff`: dust on bare ground, a splash in water) from a small
## pool like HitEffects. `footing` says what the ground under a point is, for the footstep sound
## and the puff. Muted on purpose (docs/STYLE.md): few, small, slow. Headless draws nothing.

enum Ground { GRASS, EARTH, STONE, WATER }
enum Puff { DUST, SPLASH }

## Puffs of each kind alive at once; the oldest is reused.
const POOL := 6
## Per puff: lifetime (s), speed min and max (m/s), gravity (m/s^2), size (m), color, count.
const PUFF_LOOK := {
	Puff.DUST: [0.7, 0.3, 0.8, 0.4, 0.22, Color(0.36, 0.31, 0.25, 0.35), 5],
	Puff.SPLASH: [0.45, 1.0, 2.2, 7.0, 0.07, Color(0.62, 0.66, 0.66, 0.6), 10],
}
## Ground: feet this far (m) above the terrain stand on something else (a stone, a prop).
const ON_TOP := 0.4
## Feet in water deeper than this splash.
const WET := 0.05
## Cosine of the slope under which the ground is rock, and the height over which it is (as the
## ground shader paints it, roughly: terrain.gdshader slope_to/slope_from, rock_height).
const ROCK_SLOPE := 0.83
const ROCK_HEIGHT := 44.0
## Forest noise over which the floor is leaf litter (terrain.gdshader litter_wood + its edge).
const LITTER := 0.3
## Camera emitters: half size of the box around the emitter (m), and the most particles. M73:
## wider boxes and fewer, fainter dots, so they read as air and not as a bubble on the player.
const MOTES_SPREAD := 35.0
const MOTES := 30
const MIST_SPREAD := 40.0
const MIST := 18
const LEAVES_SPREAD := 30.0
const LEAVES := 45
## The emitters move on a world grid this coarse (m), never restart: particles already in the
## air stay where they are and the box slides one cell at a time.
const GRID := 16.0
## The wind at which leaves start to fly, and the most a gale carries.
const LEAVES_FROM := 0.55
## Mist lies in ground lower than the water line plus this (m), thinning out to MIST_TO.
const MIST_FROM := 3.0
const MIST_TO := 10.0

static var _pool := {}
static var _next := {}
## [realm id, seed] -> [Terrain.Field, forest noise, age noise]
static var _fields := {}

var _motes: GPUParticles3D
var _mist: GPUParticles3D
var _leaves: GPUParticles3D


func _ready() -> void:
	name = "AmbientEffects"
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	_motes = _emitter(MOTES, 6.0, 0.05, Color(0.85, 0.82, 0.62, 0.45), MOTES_SPREAD, 0.6)
	_mist = _emitter(MIST, 12.0, 8.0, Color(0.7, 0.72, 0.74, 0.12), MIST_SPREAD, 0.25)
	_leaves = _emitter(LEAVES, 3.0, 0.16, Color(0.48, 0.42, 0.26, 0.6), LEAVES_SPREAD, 6.0)
	# Leaves fly with the wind, not every way.
	(_leaves.process_material as ParticleProcessMaterial).spread = 20.0
	for emitter in [_motes, _mist, _leaves]:
		add_child(emitter)


## Each frame from GameClient: how much of each emitter shows where the player stands.
func update(
	point: Vector3,
	up: Vector3,
	world_seed: int,
	world_seconds: float,
	eye: Vector3,
	weather: WeatherView
) -> void:
	if _motes == null:
		return
	var realm := Layout.realm_at(point)
	var frame := Transform3D(WeatherView.rain_basis(up), eye)
	var motes := 0.0
	var mist := 0.0
	if realm != null:
		var noises: Array = _noises(realm, world_seed)
		var field: Terrain.Field = noises[0]
		var at := (point - realm.center).normalized() * realm.radius
		var age := (noises[2] as FastNoiseLite).get_noise_3d(at.x, at.y, at.z)
		var wood := (noises[1] as FastNoiseLite).get_noise_3d(at.x, at.y, at.z)
		motes = smoothstep(Scatter.OLD_FROM - 0.1, Scatter.OLD_FROM + 0.1, age)
		motes *= smoothstep(0.0, 0.2, wood) * Daylight.light(world_seconds)
		if Daylight.phase(world_seconds) == Daylight.Phase.DAWN:
			var height := field.height(at.normalized())
			var line := field.water_line()
			var dawn := sin(PI * Daylight.progress(world_seconds))
			mist = dawn * (1.0 - smoothstep(line + MIST_FROM, line + MIST_TO, height))
	_show(_motes, motes, Transform3D(frame.basis, _grid(eye, up)))
	# Mist lies on the ground, not around the eye.
	_show(_mist, mist, Transform3D(frame.basis, _grid(point + up * 0.6, up)))
	var leaves := smoothstep(LEAVES_FROM, 1.0, weather.state.wind)
	var flow := weather.wind_dir
	(_leaves.process_material as ParticleProcessMaterial).direction = frame.basis.inverse() * flow
	_show(_leaves, leaves, Transform3D(frame.basis, _grid(eye - flow * LEAVES_SPREAD * 0.5, up)))


## `p` snapped to the world grid across `up` and left alone along it, so the box stays at the
## right height over a hill while it slides over the ground in whole cells.
static func _grid(p: Vector3, up: Vector3) -> Vector3:
	var height := p.dot(up)
	var snapped_p := p.snapped(Vector3.ONE * GRID)
	return snapped_p + up * (height - snapped_p.dot(up))


func _show(emitter: GPUParticles3D, ratio: float, at: Transform3D) -> void:
	emitter.emitting = ratio > 0.01
	emitter.amount_ratio = clampf(ratio, 0.0, 1.0)
	emitter.global_transform = at


## What the ground under `feet` (world space) is: water, stone (rock, or standing on something
## that is not the ground), leaf litter (earth) or grass. Main thread (caches a Field per world).
static func footing(realm: RealmDef, world_seed: int, feet: Vector3) -> Ground:
	var noises: Array = _noises(realm, world_seed)
	var field: Terrain.Field = noises[0]
	var direction := (feet - realm.center).normalized()
	var height := field.height(direction)
	var above := (feet - realm.center).length() - realm.radius - height
	if above > ON_TOP:
		return Ground.STONE
	if field.water_depth(direction) > WET:
		return Ground.WATER
	if height > ROCK_HEIGHT or Terrain._normal(field, direction).dot(direction) < ROCK_SLOPE:
		return Ground.STONE
	var at := direction * realm.radius
	if (noises[1] as FastNoiseLite).get_noise_3d(at.x, at.y, at.z) > LITTER:
		return Ground.EARTH
	return Ground.GRASS


static func _noises(realm: RealmDef, world_seed: int) -> Array:
	var key := [realm.id, world_seed]
	if not _fields.has(key):
		_fields[key] = [
			Terrain.Field.new(realm, world_seed),
			Scatter._noise(realm, world_seed, 11, Scatter.FOREST_WAVELENGTH),
			Scatter._noise(realm, world_seed, 13, Scatter.AGE_WAVELENGTH),
		]
	return _fields[key]


## A puff of kind at a world point, rising along up. `from` is any node in the tree.
static func puff(from: Node, at: Vector3, up: Vector3, kind: Puff) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var particles := _take(from, kind)
	var look: Array = PUFF_LOOK[kind]
	var material := particles.process_material as ParticleProcessMaterial
	material.direction = up
	material.gravity = -up * look[3]
	particles.amount = maxi(1, roundi(look[6] * HitEffects.COUNT_SCALE[Graphics.preset]))
	particles.global_position = at
	particles.restart()
	particles.emitting = true


static func _take(from: Node, kind: Puff) -> GPUParticles3D:
	var list: Array = _pool.get(kind, [])
	if list.size() < POOL:
		list.resize(POOL)
		_pool[kind] = list
	var index: int = _next.get(kind, 0)
	var particles := list[index] as GPUParticles3D
	if not is_instance_valid(particles):
		particles = _make_puff(kind)
		list[index] = particles
	_next[kind] = (index + 1) % POOL
	if not particles.is_inside_tree():
		from.get_tree().root.add_child(particles)
	return particles


static func _make_puff(kind: Puff) -> GPUParticles3D:
	var look: Array = PUFF_LOOK[kind]
	var particles := GPUParticles3D.new()
	particles.one_shot = true
	particles.emitting = false
	particles.explosiveness = 0.9
	particles.lifetime = look[0]
	particles.local_coords = false
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var process := ParticleProcessMaterial.new()
	process.spread = 60.0 if kind == Puff.DUST else 25.0
	process.initial_velocity_min = look[1]
	process.initial_velocity_max = look[2]
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.15
	process.scale_curve = _fade(kind == Puff.DUST)
	particles.process_material = process
	particles.draw_pass_1 = _dot(look[4], look[5])
	return particles


## Embers rising from a torch's flame (a child of the flame's holder, `at` local). Visual only.
static func torch_embers(at: Vector3) -> GPUParticles3D:
	var embers := GPUParticles3D.new()
	embers.amount = maxi(3, roundi(8 * HitEffects.COUNT_SCALE[Graphics.preset]))
	embers.lifetime = 1.6
	embers.position = at
	embers.local_coords = false
	embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	embers.visibility_aabb = AABB(Vector3(-1, -0.5, -1), Vector3(2, 3, 2))
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3.UP
	process.spread = 15.0
	process.initial_velocity_min = 0.4
	process.initial_velocity_max = 0.9
	process.gravity = Vector3(0, 0.2, 0)
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 0.4
	process.scale_curve = _fade(true)
	embers.process_material = process
	var dot := _dot(0.04, Color(1.0, 0.45, 0.1))
	var paint := dot.material as StandardMaterial3D
	paint.emission_enabled = true
	paint.emission = Color(1.0, 0.45, 0.1)
	paint.emission_energy_multiplier = 6.0
	embers.draw_pass_1 = dot
	return embers


## A camera emitter: slow drifting dots in a box, along the emitter's +Y unless told.
func _emitter(
	count: int, life: float, size: float, color: Color, spread: float, speed: float
) -> GPUParticles3D:
	var emitter := GPUParticles3D.new()
	emitter.amount = maxi(1, roundi(count * HitEffects.COUNT_SCALE[Graphics.preset]))
	emitter.lifetime = life
	emitter.emitting = false
	emitter.local_coords = false
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	emitter.visibility_aabb = AABB(Vector3.ONE * -spread * 2.0, Vector3.ONE * spread * 4.0)
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(spread, spread * 0.3, spread)
	process.direction = Vector3.UP
	process.spread = 180.0
	process.initial_velocity_min = speed * 0.5
	process.initial_velocity_max = speed
	process.gravity = Vector3.ZERO
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 0.3
	process.scale_curve = _fade(true)
	emitter.process_material = process
	emitter.draw_pass_1 = _dot(size, color)
	return emitter


## Grows in and fades out (`swell`), or only fades out.
static func _fade(swell: bool) -> CurveTexture:
	var fade := Curve.new()
	if swell:
		fade.add_point(Vector2(0, 0.2))
		fade.add_point(Vector2(0.25, 1))
	else:
		fade.add_point(Vector2(0, 1))
	fade.add_point(Vector2(1, 0))
	var curve := CurveTexture.new()
	curve.curve = fade
	return curve


## A soft round billboard of size and color (alpha is its opacity).
static func _dot(size: float, color: Color) -> QuadMesh:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	paint.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var round_dot := GradientTexture2D.new()
	round_dot.fill = GradientTexture2D.FILL_RADIAL
	round_dot.fill_from = Vector2(0.5, 0.5)
	round_dot.fill_to = Vector2(1.0, 0.5)
	round_dot.gradient = Gradient.new()
	round_dot.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	paint.albedo_texture = round_dot
	paint.albedo_color = color
	paint.vertex_color_use_as_albedo = true
	quad.material = paint
	return quad
