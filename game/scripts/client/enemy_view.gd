class_name EnemyView
extends Node3D
## How an enemy looks (PLAN §4.5, §4.6, §3.2): a figure posed from its state, dressed by
## Gear (rebuilt when the slot's kind changes): training squires as peasants, the dead as grey
## peasants in dark rags with ember eyes
## (rusted swords, or crossbows for the archers), and the Warden, a giant dead knight in black
## iron.
## The telegraph makes dodging fair: an orange glow building up over the windup and the swing's
## area drawn on the ground. Parries flash yellow, hits pop damage numbers, a bar shows health
## (the Warden's is on the HUD), embers fly as their shots, the Warden's well is a pulsing shell
## with motes falling in.

## Clips per model: idle, walk, hit, down (powering off or dying), rise (down played backwards).
## down_time: how long the down clip runs (seconds).
const HUMAN_CLIPS := {
	"idle": &"Sword_Idle",
	"walk": &"Walk",
	"hit": &"Hit_Chest",
	"down": &"Death01",
	"down_time": 1.6
}
const UNDEAD_CLIPS := {
	"idle": &"Zombie_Idle",
	"walk": &"Zombie_Walk_Fwd",
	"hit": &"Hit_Chest",
	"down": &"Death01",
	"down_time": 1.6
}
const ARCHER_CLIPS := {
	"idle": &"Pistol_Idle",
	"walk": &"Walk",
	"hit": &"Hit_Chest",
	"down": &"Death01",
	"down_time": 1.6
}
const WARDEN_CLIPS := {
	"idle": &"Sword_Idle",
	"walk": &"Walk",
	"hit": &"Hit_Knockback",
	"down": &"Death01",
	"down_time": 2.0
}
const SHIELD_CLIPS := {
	"idle": &"Idle_Shield",
	"walk": &"Walk",
	"guard": &"Sword_Block",
	"hit": &"Hit_Chest",
	"down": &"Death01",
	"down_time": 1.6
}
const BERSERKER_CLIPS := {
	"idle": &"Sword_Idle",
	"walk": &"Sprint",
	"stride": 4.5,
	"hit": &"Hit_Chest",
	"down": &"Death01",
	"down_time": 1.2
}
const ELITE_CLIPS := {
	"idle": &"Sword_Idle",
	"walk": &"Walk",
	"hit": &"Hit_Knockback",
	"down": &"Death01",
	"down_time": 2.0
}
## The berserker's axes.
const RUSTED_AXE := {"role": "rot", "wear": 0.8}
const TELEGRAPH := Color(1.0, 0.45, 0.1)
## Death: the body lies this long (s) after the fall starts, then burns away over BURN_TIME,
## shedding an ember burst every EMBER_EVERY seconds.
const LINGER := 2.0
const BURN_TIME := 1.4
const EMBER_EVERY := 0.15
## Pitch of the kill's boom, and its level (dB).
const BOOM_PITCH := 0.6
const BOOM_DB := 2.0
## Moving faster than this (m/s) plays the walk.
const WALKING := 0.4
## Hit numbers by Combat.Outcome (M46): immune dim, resisted grey, normal white, weak warm (the
## one meaning color). A riposte stays gold whatever the type did.
const OUTCOME_COLORS: Array[Color] = [
	Color(0.5, 0.5, 0.48, 0.8), Color(0.62, 0.62, 0.6), Color.WHITE, Color(1.0, 0.55, 0.2)
]
const RIPOSTE_COLOR := Color(1, 0.85, 0.3)
## Said over the first such hit on a kind this session ("immune" replaces the number every time).
const OUTCOME_WORDS: Array[String] = ["immune", "resists", "", "weak"]
## Hit layer by Combat.DamageType; pierce has none (bolts play their own where they land).
const TYPE_SOUNDS: Array[StringName] = [
	&"hit", &"hit_blunt", &"", &"hit_fire", &"hit_frost", &"hit_poison", &"hit_spirit"
]
## A type plays its layer from this share of the hit on.
const TYPE_SOUND_SHARE := 0.25
const SLASH_ONLY: Dictionary[int, float] = {Combat.DamageType.SLASH: 1.0}

## Enemy kind -> the outcomes already named by a word this session.
static var _told := {}

var enemy: Enemy
## The kind the model was built for, -1 before the first build.
var _kind := -1
var _model: CharacterModel
## A training dummy is a static mesh, not a posed figure: set instead of _model for the dummy look.
var _dummy: DummyModel
var _arc: MeshInstance3D
var _arc_material: StandardMaterial3D
## The bright edge around the area.
var _edge: MeshInstance3D
var _edge_material: StandardMaterial3D
## Fill and edge meshes by attack path: [fill, edge].
var _arcs := {}
var _bar: MeshInstance3D
var _status := StatusView.new(true)
var _bar_material: ShaderMaterial
var _well: MeshInstance3D
var _well_material: ShaderMaterial
var _motes: GPUParticles3D
var _last_health := -1.0
var _was_parried := false
## Player instance id -> whether its swing had hit this enemy by last frame (to see new hits).
var _swing_seen := {}
## The last hit found on it: who dealt it (null: unknown) and its types (empty: unknown).
var _hitter: SimPlayer
var _hit_shares: Dictionary[int, float] = {}
## Sounds: the action last frame, and the Warden's well loop.
var _heard_action := -1
var _well_sound: AudioStreamPlayer3D
var _clips := HUMAN_CLIPS
## Hit stop: seconds left of the held pose.
var _hold := 0.0
## Seconds until the next ember burst of a burning body.
var _ember_wait := 0.0
## M49: the awareness mark over its head ("?" suspicious, "!" alerted, none unaware) and the
## awareness last frame (a break of an enemy that had not noticed anyone is a backstab).
var _mark: Label3D
var _seen_awareness := Enemy.Awareness.UNAWARE


func _init(of: Enemy) -> void:
	enemy = of
	name = "View"
	_add_arc()
	_add_bar()
	_add_mark()
	add_child(_status)
	if not enemy.bolt_life.is_empty():
		add_child(BoltsView.new(enemy, BoltsView.ENEMY_COLOR))
	if not enemy.area_life.is_empty():
		add_child(AreasView.new(enemy))
	_rebuild()


## Whether the slot's kind is the boss (iron, giant sounds, the well, its bar on the HUD).
func _boss() -> bool:
	return enemy.def.is_boss()


## Dresses the slot as its kind: drops the old model and well (with its loop), builds the new.
## A free slot has no model.
func _rebuild() -> void:
	_kind = enemy.kind
	if _model:
		remove_child(_model)
		_model.queue_free()
		_model = null
	if _dummy:
		remove_child(_dummy)
		_dummy.queue_free()
		_dummy = null
	if _well:
		remove_child(_well)
		_well.queue_free()
		_well = null
		_well_sound = null
	if _motes:
		remove_child(_motes)
		_motes.queue_free()
		_motes = null
	_last_health = -1.0
	_heard_action = enemy.action
	_hold = 0.0
	if enemy.def.look == &"free":
		return
	if enemy.def.look == &"dummy" or enemy.def.look == &"wisp":
		var wisp := enemy.def.look == &"wisp"
		_dummy = FenLooks.wisp(enemy.index) if wisp else DummyModel.new(enemy.index)
		add_child(_dummy)
	else:
		# A realm's own looks (one of the two answers, the other is empty), else the dead's.
		var fen := FenLooks.model(enemy) + ForgeLooks.model(enemy)
		_model = _make_model() if fen.is_empty() else fen[0]
		if not fen.is_empty():
			_clips = fen[1]
		add_child(_model)
	_bar.position.y = enemy.height + 0.5
	_status.height = enemy.height
	_status.bar_top = _bar.position.y
	if enemy.def.well_attack != &"":
		_add_well()


## A small ember light in the Warden's face, so the eyes light the helm from inside.
static func _glare() -> OmniLight3D:
	var light := OmniLight3D.new()
	light.light_color = Gear.EMBER
	light.light_energy = 1.5
	light.omni_range = 0.6
	light.position = Vector3(0, 0.09, 0.12)
	light.shadow_enabled = false
	return light


## Params of one of the dead's swords: rotten metal, worn.
static func _rusty(length: float, wear := 0.8) -> Dictionary:
	return {"role": "rot", "length": length, "wear": wear}


## Which figure in which gear, at which size, with its clips.
func _make_model() -> CharacterModel:
	if _boss():
		_clips = WARDEN_CLIPS
		return (
			Gear
			. armored(
				{
					"sword":
					["RightHand", Gear.sword({"role": "iron", "length": 1.3, "guard": 0.3})],
					"helm": ["Head", Gear.helm({"role": "iron"})],
					"horns": ["Head", Gear.horns({"size": 1.6, "role": "stone_dark"})],
					"crown": ["Head", Gear.crown()],
					"eyes": ["Head", Gear.eyes(Gear.EMBER, 16.0)],
					"glare": ["Head", _glare()],
					"cape": ["UpperChest", Gear.cape()],
					"pauldrons": ["UpperChest", Gear.pauldrons({"role": "iron"})],
				},
				enemy.height / SimPlayer.HEIGHT,
				Gear.IRON.lightened(0.08)
			)
		)
	match enemy.def.look:
		&"shield_bearer":
			_clips = SHIELD_CLIPS.duplicate()
			var bearer := Gear.bearer(
				{"weapon": ["RightHand", Gear.sword(_rusty(0.5))]}, enemy.index
			)
			_clips["walk"] = bearer.mix(&"shield_walk", &"Walk", &"Idle_Shield")
			return bearer
		&"berserker":
			_clips = BERSERKER_CLIPS
			return Gear.berserker(
				{
					"axe_r": ["RightHand", Gear.axe(RUSTED_AXE)],
					"axe_l": ["LeftHand", Gear.axe(RUSTED_AXE)]
				}
			)
		&"barrow_elite":
			_clips = ELITE_CLIPS
			return (
				Gear
				. armored(
					{
						"sword": ["RightHand", Gear.sword(_rusty(1.1, 0.5))],
						"helm": ["Head", Gear.helm({"role": "iron", "wear": 0.4})],
						"eyes": ["Head", Gear.eyes(Gear.EMBER, 12.0)],
						"pauldrons": ["UpperChest", Gear.pauldrons({"role": "iron", "wear": 0.4})],
					},
					enemy.height / SimPlayer.HEIGHT,
					Color(0.3, 0.25, 0.22)
				)
			)
	if enemy.def.look != &"squire":
		var ranged := enemy.def.behavior == EnemyDef.Behavior.RANGED
		_clips = ARCHER_CLIPS if ranged else UNDEAD_CLIPS
		var weapon := Gear.crossbow() if ranged else Gear.sword(_rusty(0.7))
		return Gear.dead(ranged, {"weapon": ["RightHand", weapon]}, enemy.index)
	_clips = HUMAN_CLIPS
	return Gear.squire(enemy.index, {"sword": ["RightHand", Gear.sword()]})


func _add_arc() -> void:
	_arc_material = StandardMaterial3D.new()
	_arc_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_arc_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_arc_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_arc_material.albedo_color = Color(TELEGRAPH, 0.0)
	_arc = MeshInstance3D.new()
	_arc.material_override = _arc_material
	_arc.position.y = 0.05
	_arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_arc)
	_edge_material = _arc_material.duplicate() as StandardMaterial3D
	_edge = MeshInstance3D.new()
	_edge.material_override = _edge_material
	_edge.position.y = 0.06
	_edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_edge)


## The ground shape a melee attack hits: a fan of its reach and arc around its origin, and a
## thin band along its border.
func _arc_meshes(def: AttackDef) -> Array[ArrayMesh]:
	var fill := PackedVector3Array()
	var edge := PackedVector3Array()
	var half := deg_to_rad(def.arc_degrees) / 2.0
	var steps := 48
	var reach := def.reach + SimPlayer.RADIUS
	var width := 0.12
	var origin := Vector3(0, 0, -def.offset)
	for i in steps:
		var a0 := -half + 2.0 * half * i / steps
		var a1 := -half + 2.0 * half * (i + 1) / steps
		var d0 := Vector3(sin(a0), 0, -cos(a0))
		var d1 := Vector3(sin(a1), 0, -cos(a1))
		fill.append_array([origin, origin + d0 * reach, origin + d1 * reach])
		_quad(
			edge,
			origin + d0 * (reach - width),
			origin + d0 * reach,
			origin + d1 * reach,
			origin + d1 * (reach - width)
		)
	if def.arc_degrees < 359.0:
		for side in [-half, half]:
			var d := Vector3(sin(side), 0, -cos(side))
			var across := d.cross(Vector3.UP) * width * 0.5
			_quad(
				edge,
				origin - across,
				origin + across,
				origin + d * reach + across,
				origin + d * reach - across
			)
	return [_mesh(fill), _mesh(edge)]


static func _quad(
	points: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3
) -> void:
	points.append_array([a, b, c, a, c, d])


static func _mesh(points: PackedVector3Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _add_bar() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.2, 0.12)
	_bar_material = ShaderMaterial.new()
	_bar_material.shader = load("res://shaders/billboard_bar.gdshader")
	_bar = MeshInstance3D.new()
	_bar.mesh = quad
	_bar.material_override = _bar_material
	_bar.position.y = enemy.height + 0.5
	_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bar)


func _add_well() -> void:
	var shell := SphereMesh.new()
	shell.radius = enemy.def.well_reach
	shell.height = enemy.def.well_reach * 2.0
	_well_material = ShaderMaterial.new()
	_well_material.shader = load("res://shaders/gravity_well.gdshader")
	_well = MeshInstance3D.new()
	_well.mesh = shell
	_well.material_override = _well_material
	_well.position.y = enemy.height / 2.0
	_well.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_well.visible = false
	add_child(_well)
	_motes = GPUParticles3D.new()
	_motes.amount = 400
	_motes.lifetime = 1.2
	_motes.emitting = false
	_motes.position.y = enemy.height / 2.0
	_motes.visibility_aabb = AABB(
		Vector3.ONE * -enemy.def.well_reach, Vector3.ONE * enemy.def.well_reach * 2
	)
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE
	process.emission_sphere_radius = enemy.def.well_reach - 0.5
	process.gravity = Vector3.ZERO
	process.radial_accel_min = -16.0
	process.radial_accel_max = -10.0
	process.scale_min = 0.5
	process.scale_max = 1.2
	_motes.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2(0.12, 0.12)
	var mote := StandardMaterial3D.new()
	mote.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mote.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mote.albedo_color = Color(0.75, 0.5, 1.0)
	mote.emission_enabled = true
	mote.emission = Color(0.6, 0.25, 1.0)
	mote.emission_energy_multiplier = 4.0
	quad.material = mote
	_motes.draw_pass_1 = quad
	add_child(_motes)


func _process(delta: float) -> void:
	if enemy.kind != _kind:
		_rebuild()
	visible = (
		(_model != null or _dummy != null)
		and enemy.action != Enemy.Action.HIDDEN
		and Arena.shows(enemy.global_position)
	)
	_show_status(delta)
	if _dummy != null:
		_process_dummy()
		return
	if _model == null:
		return
	_typed_hit(_last_health - enemy.health if _last_health >= 0.0 else 0.0)
	if _last_health >= 0.0 and enemy.health < _last_health:
		_hit_sounds(_last_health - enemy.health)
	if _last_health >= 0.0 and enemy.health < _last_health and enemy.alive():
		_model.flash(
			Color(1, 1, 1, clampf(0.5 + HitEffects.weight(_last_health - enemy.health), 0.5, 1.0)),
			0.12
		)
		_pop_number(_last_health - enemy.health, enemy.parried)
	elif _last_health >= 0.0 and enemy.health < _last_health:
		_pop_number(_last_health - enemy.health, false)
	if _last_health >= 0.0 and enemy.health < _last_health:
		_hit(_last_health - enemy.health)
	_last_health = enemy.health
	if enemy.parried and not _was_parried:
		_model.flash(Color(1, 0.9, 0.2, 0.7), 0.3)
		_pop_text("PARRY", Color(1, 0.9, 0.3))
		Sounds.play(self, &"parry")
	_was_parried = enemy.parried
	_bar_material.set_shader_parameter("fill", enemy.health / enemy.max_health)
	_bar.visible = (enemy.health < enemy.max_health and enemy.alive() and not _boss())
	if _hold > 0.0:
		_hold -= delta
	else:
		_pose()
	_burn(delta)
	_sounds()
	_show_mark()
	if _well:
		_show_well()


## The dummy's frame: hit tint, sway, damage numbers and sounds as for a figure, no hit stop, no
## clips; it tips over when it is downed and disappears once the body would burn.
func _process_dummy() -> void:
	var lost := _last_health - enemy.health
	_typed_hit(lost if _last_health >= 0.0 else 0.0)
	if _last_health >= 0.0 and lost > 0.0:
		_hit_sounds(lost)
		if enemy.alive():
			_dummy.flash(Color(1, 1, 1, clampf(0.5 + HitEffects.weight(lost), 0.5, 1.0)), 0.12)
		_pop_number(lost, enemy.parried and enemy.alive())
		var away := (-enemy.facing).slide(Vector3.UP).normalized()
		_dummy.sway(0.03 + 0.1 * clampf(HitEffects.weight(lost), 0.0, 1.0), away)
		if visible:
			HitEffects.burst(
				self,
				enemy.global_position + enemy.up * enemy.height * 0.6,
				-enemy.facing + enemy.up * 0.4,
				HitEffects.Kind.BLOOD
			)
	_last_health = enemy.health
	if enemy.parried and not _was_parried:
		_dummy.flash(Color(1, 0.9, 0.2, 0.7), 0.3)
		_pop_text("PARRY", Color(1, 0.9, 0.3))
		Sounds.play(self, &"parry")
	_was_parried = enemy.parried
	_bar_material.set_shader_parameter("fill", enemy.health / enemy.max_health)
	_bar.visible = enemy.health < enemy.max_health and enemy.alive()
	_pose()
	var seconds := (enemy.action_time + NetworkTime.tick_factor) / Combat.TICKRATE
	var lies := seconds < LINGER and not enemy.def.bursts
	_dummy.visible = enemy.action != Enemy.Action.DOWN or lies
	_sounds()
	_show_mark()


## M50: the body's statuses (StatusView). A burn or poison tick pops its number in the status's
## color and is no hit: the drop is taken out of _last_health before the hit code sees it.
func _show_status(delta: float) -> void:
	var left := enemy.status_left
	var tint := _status.show_state(enemy.status_meter, left, delta, visible and enemy.alive())
	if tint.a > 0.0 and _model:
		_model.flash(tint, 0.3)
	elif tint.a > 0.0 and _dummy:
		_dummy.flash(tint, 0.3)
	if _status.ticked and _last_health >= 0.0 and enemy.health < _last_health:
		var kind := Status.Kind.BURN if left[Status.Kind.BURN] > 0 else Status.Kind.POISON
		_pop_text("%d" % roundi(_last_health - enemy.health), StatusView.COLORS[kind], 44)
		_last_health = enemy.health


## A hit seen in the health: hold the pose a moment (view only, never sim time), punch the model
## and throw blood, or sparks off the Warden's iron. Called once per drop; a respawn or reset
## refills health and never counts.
func _hit(lost: float) -> void:
	var critical := _critical()
	_hold = HitEffects.STOP_CRITICAL if critical else HitEffects.stop_time(lost)
	if critical:
		_pop_text("CRITICAL", _meaning(&"gold"), 72, 0.4)
		Sounds.play(self, &"boom", -2.0, 0.8)
		if visible:
			HitEffects.burst(self, enemy.center(), enemy.up, HitEffects.Kind.CRITICAL)
	_model.freeze()
	_model.punch(0.03 + 0.05 * clampf(HitEffects.weight(lost), 0.0, 1.0), 0.15)
	if not visible:
		return
	var flat := enemy.velocity - enemy.up * enemy.velocity.dot(enemy.up)
	var away := flat.normalized() if flat.length() > 0.5 else -enemy.facing
	var kind := HitEffects.Kind.SPARKS if _boss() else HitEffects.Kind.BLOOD
	HitEffects.burst(
		self, enemy.global_position + enemy.up * enemy.height * 0.6, away + enemy.up * 0.4, kind
	)


## Hit sounds in layers: a body thud always, the blade for heavy hits, a low boom for the kill,
## and the Warden's iron rings on top.
func _hit_sounds(lost: float) -> void:
	var weight := HitEffects.weight(lost)
	Sounds.play(self, &"thud", clampf(weight, 0.0, 1.0) * 4.0 - 4.0)
	var shares := _hit_shares if not _hit_shares.is_empty() else SLASH_ONLY
	for type: int in shares:
		var sound := TYPE_SOUNDS[type]
		if sound == &"" or shares[type] < TYPE_SOUND_SHARE:
			continue
		# The blade only on heavy hits, as before types.
		if type != Combat.DamageType.SLASH or weight >= HitEffects.BLADE_WEIGHT:
			Sounds.play(self, sound)
	if not enemy.alive():
		Sounds.play(self, &"boom", BOOM_DB, BOOM_PITCH)
	if _boss():
		Sounds.play(self, &"clang", -4.0)


## The dead burn away: after LINGER seconds on the ground the body dissolves and sheds embers.
## Derived from DOWN and action_time alone, so a late joiner sees the same state, and anything
## that leaves DOWN (rise, reset) puts the body back whole.
func _burn(delta: float) -> void:
	var burned := 0.0
	if enemy.action == Enemy.Action.DOWN:
		var seconds := (enemy.action_time + NetworkTime.tick_factor) / Combat.TICKRATE
		burned = clampf((seconds - LINGER) / BURN_TIME, 0.0, 1.0)
	_model.dissolve(burned)
	_ember_wait -= delta
	if burned > 0.0 and burned < 1.0 and visible and _ember_wait <= 0.0:
		_ember_wait = EMBER_EVERY
		var at := enemy.global_position + enemy.up * enemy.height * randf()
		HitEffects.burst(self, at, enemy.up, HitEffects.Kind.EMBERS)


## Windups growl, strikes swoosh (embers hiss for shots), falls thud, the Warden stomps as it
## rises.
func _sounds() -> void:
	var action := enemy.action
	if action == _heard_action:
		return
	var giant := _boss()
	var a := Enemy.Action
	match action:
		a.WINDUP:
			var big := giant or enemy.def.look == &"barrow_elite"
			Sounds.play(self, &"telegraph_giant" if big else &"telegraph", -4.0, _voice())
		a.STRIKE:
			if enemy.attack_def().melee():
				if giant:
					Sounds.play(self, &"swing_heavy", 2.0, 0.7)
				else:
					Sounds.play(self, &"swing")
			else:
				Sounds.play(self, &"ember")
		a.DOWN when enemy.def.bursts:
			Sounds.play(self, &"boom", 0.0, 1.3)
			var core := enemy.global_position + enemy.up * FenLooks.WISP_HOVER
			HitEffects.burst(self, core, enemy.up, HitEffects.Kind.FROST)
		a.DOWN:
			Sounds.play(self, &"fall")
			if giant:
				Sounds.play(self, &"stomp")
		a.RISE:
			Sounds.play(self, &"stomp", 2.0)
		a.BROKEN:
			# M49: a break, or a backstab when it had noticed no one.
			var stab := _seen_awareness != Enemy.Awareness.ALERTED
			_pop_text("BACKSTAB" if stab else "BROKEN", _meaning(&"gold"))
			Sounds.play(self, &"clang", -2.0, 0.6)
	_heard_action = action


## Pitch of a kind's telegraph: the berserker shrieks high, the shield bearer grunts low.
func _voice() -> float:
	match enemy.def.look:
		&"berserker":
			return 1.5
		&"shield_bearer":
			return 0.75
		&"barrow_elite":
			return 1.25
	return 1.0


func _show_well() -> void:
	var seconds := enemy.well_time / 30.0
	var strength := clampf(minf(seconds, enemy.def.well_time - seconds) * 2.0, 0.0, 1.0)
	_well.visible = strength > 0.0
	_well_material.set_shader_parameter("strength", strength)
	_motes.emitting = enemy.well_time > 0
	if _well_sound == null:
		_well_sound = Sounds.loop(_well, &"well", 0.0, 30.0, false)
	if (enemy.well_time > 0) != _well_sound.playing and visible:
		if enemy.well_time > 0:
			_well_sound.play()
		else:
			_well_sound.stop()


func _pose() -> void:
	var def := enemy.attack_def()
	var time := enemy.action_time + NetworkTime.tick_factor
	var windup := enemy.windup_ticks()
	var active := Combat.ticks(def.active)
	var total := float(windup + active + Combat.ticks(def.recover))
	var seconds := total / 30.0
	_arc_material.albedo_color.a = 0.0
	_edge_material.albedo_color.a = 0.0
	if def.melee():
		if not _arcs.has(def.resource_path):
			_arcs[def.resource_path] = _arc_meshes(def)
		_arc.mesh = _arcs[def.resource_path][0]
		_edge.mesh = _arcs[def.resource_path][1]
	# A leap's area is drawn where it will land; any other attack's on the enemy itself.
	var landing := enemy.action == Enemy.Action.WINDUP and enemy.leap_to != Vector3.ZERO
	var tilt := _ground_tilt()
	for shape: MeshInstance3D in [_arc, _edge]:
		shape.basis = tilt
		if landing:
			shape.global_position = enemy.leap_to + enemy.up * 0.1
		else:
			shape.position = Vector3(0, 0.15 if shape == _arc else 0.16, 0)
	if _dummy != null:
		_pose_dummy(def, time, windup)
		return
	match enemy.action:
		Enemy.Action.WINDUP:
			var progress := time / windup
			_model.play_timed(def.animation, time / total, seconds)
			_model.glow(Color(TELEGRAPH, 0.1 + 0.3 * progress))
			# Visible from the first windup tick, filling in toward the hit.
			if def.melee():
				_arc_material.albedo_color = Color(TELEGRAPH, 0.2 + 0.4 * progress)
				_edge_material.albedo_color = Color(
					TELEGRAPH.lightened(0.3), 0.75 + 0.25 * progress
				)
		Enemy.Action.STRIKE:
			_model.play_timed(def.animation, (windup + time) / total, seconds)
			_model.glow(Color(1, 0.2, 0.1, 0.45))
			if def.melee():
				_arc_material.albedo_color = Color(1, 0.2, 0.1, 0.65)
				_edge_material.albedo_color = Color(1, 0.35, 0.2, 1.0)
		Enemy.Action.RECOVER:
			_model.play_timed(def.animation, (windup + active + time) / total, seconds)
			_model.glow(Color(0, 0, 0, 0))
		Enemy.Action.STAGGER:
			var ticks := Combat.ticks(enemy.def.stagger_time)
			_model.play_timed(_clips["hit"], time / ticks, enemy.def.stagger_time)
		Enemy.Action.GUARD:
			var guard := Combat.ticks(enemy.def.guard_react)
			_model.play_timed(
				_clips.get("guard", _clips["hit"]), time / guard, enemy.def.guard_react
			)
		Enemy.Action.FLINCH:
			var length := float(enemy.flinch_time) / Combat.TICKRATE
			_model.play_timed(_clips["hit"], time / enemy.flinch_time, length)
		Enemy.Action.DOWN:
			var down: float = _clips["down_time"]
			var fallen := time / Combat.ticks(down)
			_model.play_timed(_clips["down"], fallen, down)
		Enemy.Action.RISE:
			var rise := Combat.ticks(enemy.def.rise_time)
			_model.play_timed(_clips["down"], time / rise, enemy.def.rise_time, true)
		Enemy.Action.BROKEN:
			_model.glow(Color(0, 0, 0, 0))
			_model.loop(&"Fixing_Kneeling")
		_:
			_idle_or_walk()


## The dummy's pose: the same telegraph fan as a figure, its own tint, and the fall and rise.
func _pose_dummy(def: AttackDef, time: float, windup: float) -> void:
	var down := false
	match enemy.action:
		Enemy.Action.WINDUP:
			var progress := time / windup
			_dummy.glow(Color(TELEGRAPH, 0.1 + 0.3 * progress))
			if def.melee():
				_arc_material.albedo_color = Color(TELEGRAPH, 0.2 + 0.4 * progress)
				_edge_material.albedo_color = Color(
					TELEGRAPH.lightened(0.3), 0.75 + 0.25 * progress
				)
		Enemy.Action.STRIKE:
			_dummy.glow(Color(1, 0.2, 0.1, 0.45))
			if def.melee():
				_arc_material.albedo_color = Color(1, 0.2, 0.1, 0.65)
				_edge_material.albedo_color = Color(1, 0.35, 0.2, 1.0)
		Enemy.Action.DOWN:
			down = true
			_dummy.fall(time / Combat.ticks(1.0))
		Enemy.Action.RISE:
			down = true
			_dummy.fall(1.0 - time / Combat.ticks(enemy.def.rise_time))
		_:
			_dummy.glow(Color(0, 0, 0, 0))
	if not down and _dummy.fallen:
		_dummy.stand()


## The telegraph lies along the ground under the enemy, in its own frame: on a slope of a round
## realm a flat fan would sink into the hill in front of it.
func _ground_tilt() -> Basis:
	if not enemy.is_on_floor():
		return Basis.IDENTITY
	var local := enemy.global_basis.inverse() * enemy.get_floor_normal()
	if local.y < 0.5:
		return Basis.IDENTITY
	return Basis(Quaternion(Vector3.UP, local.normalized()))


func _idle_or_walk() -> void:
	_model.glow(Color(0, 0, 0, 0))
	var moving := enemy.velocity - enemy.up * enemy.velocity.dot(enemy.up)
	var speed := moving.length()
	if speed > WALKING:
		_model.loop(_clips["walk"], speed / float(_clips.get("stride", 2.0)))
	else:
		_model.loop(_clips["idle"])


func _pop_number(amount: float, riposte: bool) -> void:
	var outcome := _outcome()
	if outcome == Combat.Outcome.IMMUNE:
		return
	var size := roundi(64 * (1.0 + 0.6 * clampf(HitEffects.weight(amount), 0.0, 1.0)))
	_pop_text("%d" % roundi(amount), number_color(outcome, riposte), size)


## The color of a hit number: gold on a riposte, else by the type's outcome.
static func number_color(outcome: Combat.Outcome, riposte: bool) -> Color:
	return RIPOSTE_COLOR if riposte else OUTCOME_COLORS[outcome]


## A hit this frame (health lost, or a new swing hit that dealt nothing): finds its types, says
## "immune" (every time) or "weak"/"resists" (the first time per kind this session), and the
## own player learns the kind's weaknesses (Settings.known). View only: the sim dealt the numbers.
func _typed_hit(lost: float) -> void:
	var swing := _new_swing()
	if lost <= 0.0 and swing == null:
		return
	_find_hit(swing)
	var outcome := _outcome()
	if lost <= 0.0 and outcome != Combat.Outcome.IMMUNE:
		return
	var told: Array = _told.get(enemy.kind, [])
	if outcome == Combat.Outcome.IMMUNE:
		_pop_text(OUTCOME_WORDS[outcome], OUTCOME_COLORS[outcome], 48)
	elif OUTCOME_WORDS[outcome] != "" and not told.has(outcome):
		told.append(outcome)
		_told[enemy.kind] = told
		_pop_text(OUTCOME_WORDS[outcome], OUTCOME_COLORS[outcome], 44, 0.45)
	if _hitter != null and _hitter.peer_id == multiplayer.get_unique_id():
		CharacterSave.learn(Settings.known, enemy.kind, _hit_shares)


## The player whose swing hit this enemy since the last frame (its bit in swing_hits turned on),
## null when none did.
func _new_swing() -> SimPlayer:
	var bit := 1 << enemy.index
	var found: SimPlayer = null
	for node in get_tree().get_nodes_in_group(SimPlayer.GROUP):
		var player := node as SimPlayer
		var id := player.get_instance_id()
		var on := (player.swing_hits & bit) != 0
		if on and not _swing_seen.get(id, false) and found == null:
			found = player
		_swing_seen[id] = on
	return found


## Who dealt the hit and its types: the swing's attack with its main hand, else the spent bolt
## nearest to the body with its shooter's crossbow; unknown when neither is found.
func _find_hit(swing: SimPlayer) -> void:
	_hitter = swing
	_hit_shares = {}
	if swing != null:
		var def := Combat.player_attack(swing.attack)
		_hit_shares = Loadout.shares(def.shares(), swing.main_hand)
		return
	var nearest := enemy.radius + 1.0
	var center := enemy.center()
	for node in get_tree().get_nodes_in_group(SimPlayer.GROUP):
		var player := node as SimPlayer
		for i in player.bolt_life.size():
			var gap := player.bolt_pos[i].distance_to(center)
			if player.bolt_life[i] <= 0 and gap < nearest:
				nearest = gap
				_hitter = player
	if _hitter != null:
		_hit_shares = Loadout.shares(SimPlayer.BOLT_SHARES, _hitter.ranged)


## The Combat.Outcome of the last hit found on this kind; NORMAL when its types are unknown.
func _outcome() -> Combat.Outcome:
	if _hit_shares.is_empty():
		return Combat.Outcome.NORMAL
	return Combat.outcome(Loadout.damage_dealt(_hit_shares, enemy.kind))


func _pop_text(text: String, color: Color, size := 64, rise := 0.0) -> void:
	var label := Label3D.new()
	label.text = text
	label.modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font_size = size
	label.pixel_size = 0.006
	label.outline_size = 14
	label.position = Vector3(randf_range(-0.3, 0.3), enemy.height + 0.2 + rise, 0)
	add_child(label)
	var tween := label.create_tween().set_parallel()
	tween.tween_property(label, "position:y", label.position.y + 0.9, 0.8)
	tween.tween_property(label, "modulate:a", 0.0, 0.8).set_delay(0.3)
	tween.chain().tween_callback(label.queue_free)


func _add_mark() -> void:
	_mark = Label3D.new()
	_mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_mark.no_depth_test = true
	_mark.font_size = 96
	_mark.pixel_size = 0.006
	_mark.outline_size = 16
	_mark.visible = false
	add_child(_mark)


## The awareness mark (M49): none unaware, "?" suspicious, "!" alerted; never on the boss (always
## alerted) or a body that is down.
func _show_mark() -> void:
	var aware := enemy.awareness
	_mark.visible = aware != Enemy.Awareness.UNAWARE and enemy.alive() and not _boss()
	if _mark.visible:
		_mark.text = "!" if aware == Enemy.Awareness.ALERTED else "?"
		_mark.modulate = _meaning(&"ember" if aware == Enemy.Awareness.ALERTED else &"gold")
		_mark.position.y = enemy.height + 0.85
	_seen_awareness = aware


## A hit on a broken enemy (last frame's action) by a swing that criticals: the sim dealt it
## EnemyDef.critical times.
func _critical() -> bool:
	return (
		_heard_action == Enemy.Action.BROKEN
		and _hitter != null
		and _hitter.swinging()
		and Combat.player_attack(_hitter.attack).criticals
	)


## A meaning color of the realm's palette (docs/STYLE.md: gold, ember), opaque.
static func _meaning(role: StringName) -> Color:
	var color := Palette.of(Gear.REALM).color(role)
	color.a = 1.0
	return color
