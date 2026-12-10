class_name ThrowsView
extends Node3D
## A player's throws in flight and their bursts (M53, Throws): the pot, flask, jar or stone that
## flies in a bolt slot (SimPlayer.bolt_item; BoltsView leaves those slots out), a burst by kind
## where it ends, and flames on the ground for Tuning.burn_time after a fire pot. Drawn from the
## rolled back state; the sim decides who was hit.

## Look per throw attack: body color, the HitEffects kinds of its burst, a flame on the ground.
const LOOKS := {
	&"pot_fire": [Color(0.55, 0.3, 0.18), [HitEffects.Kind.EMBERS, HitEffects.Kind.SPARKS], true],
	&"flask_frost":
	[Color(0.72, 0.86, 0.95), [HitEffects.Kind.FROST, HitEffects.Kind.GLINT], false],
	&"jar_poison": [Color(0.4, 0.55, 0.2), [HitEffects.Kind.POISON], false],
	&"stone_noise": [Color(0.5, 0.48, 0.45), [HitEffects.Kind.WOOD], false],
}

var player: SimPlayer
var _bodies: Array[MeshInstance3D] = []
var _items := PackedInt32Array()


func _init(of: SimPlayer) -> void:
	player = of
	name = "Throws"
	top_level = true


func _ready() -> void:
	for i in SimPlayer.MAX_BOLTS:
		var body := MeshInstance3D.new()
		var mesh := SphereMesh.new()
		mesh.radius = 0.13
		mesh.height = 0.24
		mesh.radial_segments = 7
		mesh.rings = 4
		body.mesh = mesh
		body.visible = false
		add_child(body)
		_bodies.append(body)
		_items.append(0)


func _process(_delta: float) -> void:
	var ahead := NetworkTime.tick_factor * NetworkTime.ticktime
	for i in SimPlayer.MAX_BOLTS:
		var flying := player.bolt_life[i] > 0 and Throws.thrown(player, i)
		var body := _bodies[i]
		if flying:
			if _items[i] != player.bolt_item[i]:
				body.material_override = _material(player.bolt_item[i])
				Sounds.play(body, &"skill", -10.0)
			body.global_position = player.bolt_pos[i] + player.bolt_vel[i] * ahead
			body.rotate_x(0.3)
		elif _items[i] != 0:
			_burst(Items.def(_items[i]), player.bolt_pos[i])
		body.visible = flying
		_items[i] = player.bolt_item[i] if flying else 0


func _material(item: int) -> StandardMaterial3D:
	var look: Array = LOOKS.get(Items.def(item).throw_attack, LOOKS[&"stone_noise"])
	var material := StandardMaterial3D.new()
	material.albedo_color = look[0]
	material.roughness = 0.9
	return material


func _burst(item: ItemDef, at: Vector3) -> void:
	if item == null:
		return
	var look: Array = LOOKS.get(item.throw_attack, LOOKS[&"stone_noise"])
	var up := player.up
	# The center and four points around it at half the radius, so the area reads at range (5 of
	# HitEffects.POOL 8 per kind).
	var points: Array[Vector3] = [at]
	var side := SimPlayer._tangent(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD, up)
	var reach := Combat.attack(item.throw_attack).burst * 0.5
	for step in 4:
		points.append(at + side.rotated(up, TAU * step / 4.0) * reach)
	for kind: HitEffects.Kind in look[1]:
		for point in points:
			HitEffects.burst(self, point, up, kind)
	Sounds.play(_bodies[0], &"shatter", -4.0)
	if look[2]:
		Sounds.play(_bodies[0], &"flame", -6.0)
		_flames(at)


## Flames on the ground where a fire pot burst, for as long as a burn runs.
func _flames(at: Vector3) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var fire := GPUParticles3D.new()
	fire.amount = 48
	fire.lifetime = 0.9
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = Combat.attack(&"pot_fire").burst * 0.6
	process.direction = Vector3.UP
	process.spread = 15.0
	process.initial_velocity_min = 0.6
	process.initial_velocity_max = 1.8
	process.gravity = Vector3.ZERO
	var fade := Gradient.new()
	fade.set_color(0, Color(1.0, 0.6, 0.15, 0.9))
	fade.set_color(1, Color(0.6, 0.12, 0.02, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	process.color_ramp = ramp
	fire.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2(0.3, 0.3)
	var mote := StandardMaterial3D.new()
	mote.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mote.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mote.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mote.vertex_color_use_as_albedo = true
	mote.emission_enabled = true
	mote.emission = Color(1.0, 0.45, 0.1)
	mote.emission_energy_multiplier = 3.0
	quad.material = mote
	fire.draw_pass_1 = quad
	add_child(fire)
	var ahead := SimPlayer._tangent(Vector3.FORWARD, player.up)
	fire.global_transform = Transform3D(SimPlayer.frame(player.up, ahead), at)
	fire.emitting = true
	var seconds := Tuning.data().burn_time
	get_tree().create_timer(seconds).timeout.connect(func() -> void: fire.emitting = false)
	get_tree().create_timer(seconds + 1.0).timeout.connect(fire.queue_free)
