class_name AreasView
extends Node3D
## M60: an enemy's ground areas (Enemy.area_*): a slowing pool as a dark film on the ground, an
## area that hurts as the telegraph's color, a wave as a spreading ring; and where each of its
## lobbed shots will land, a ring found once per shot by stepping its arc against the world.

const POOL := Color(0.14, 0.2, 0.1, 0.6)
const HURT := Color(1.0, 0.45, 0.1, 0.45)
const MARK := Color(1.0, 0.45, 0.1, 0.55)
## Ring width of a landing mark (m).
const MARK_WIDTH := 0.15
## Steps of 1/30 s a landing is looked for, at most (the bolt's life).
const STEPS := 150

var enemy: Enemy
var _areas: Array[MeshInstance3D] = []
var _marks: Array[MeshInstance3D] = []
var _area_life := PackedInt32Array()
var _bolt_life := PackedInt32Array()


func _init(of: Enemy) -> void:
	enemy = of
	name = "Areas"
	top_level = true


func _ready() -> void:
	for i in enemy.area_life.size():
		_areas.append(_mesh(POOL))
		_area_life.append(0)
	for i in enemy.bolt_life.size():
		var mark := _mesh(MARK)
		var ring := TorusMesh.new()
		ring.inner_radius = 1.0 - MARK_WIDTH
		ring.outer_radius = 1.0
		ring.rings = 24
		ring.ring_segments = 3
		mark.mesh = ring
		_marks.append(mark)
		_bolt_life.append(0)


func _mesh(color: Color) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = color
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var node := MeshInstance3D.new()
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visible = false
	add_child(node)
	return node


func _process(_delta: float) -> void:
	var awake := enemy.action != Enemy.Action.HIDDEN and Arena.shows(enemy.global_position)
	for i in _areas.size():
		var node := _areas[i]
		var life := enemy.area_life[i] if awake and i < GroundAreas.slots(enemy) else 0
		node.visible = life > 0
		if life > _area_life[i]:
			_show(node, i)
		_area_life[i] = life
		if life > 0 and GroundAreas.def_of(enemy, i).area_wave > 0.0:
			var ring := node.mesh as TorusMesh
			var reach := GroundAreas.reach(enemy, i)
			var width := GroundAreas.def_of(enemy, i).area_radius / 2.0
			ring.outer_radius = reach + width
			ring.inner_radius = maxf(0.01, reach - width)
	for i in _marks.size():
		var life := enemy.bolt_life[i] if awake and i < enemy.bolt_slots() else 0
		if life > _bolt_life[i] and _lobs():
			_land(_marks[i], i)
		elif life <= 0:
			_marks[i].visible = false
		_bolt_life[i] = life


## A new area: its shape, color and place, and a splash.
func _show(node: MeshInstance3D, i: int) -> void:
	var swing := GroundAreas.def_of(enemy, i)
	var material := node.material_override as StandardMaterial3D
	material.albedo_color = HURT if swing.area_dps > 0.0 else POOL
	if swing.area_wave > 0.0:
		var ring := TorusMesh.new()
		ring.rings = 48
		ring.ring_segments = 3
		node.mesh = ring
		node.scale = Vector3(1.0, 0.05, 1.0)
	else:
		var disc := CylinderMesh.new()
		disc.top_radius = swing.area_radius
		disc.bottom_radius = swing.area_radius
		disc.height = 0.04
		disc.radial_segments = 20
		disc.rings = 1
		node.mesh = disc
		node.scale = Vector3.ONE
	_place(node, enemy.area_pos[i])
	Sounds.play(node, &"splash", -6.0)


## Whether this kind lobs its shots (they are drawn where they land).
func _lobs() -> bool:
	return enemy.attack_def().lob > 0.0 or enemy.shot_def().area_time > 0.0


## Steps bolt i's arc under the local gravity until it meets the world, and marks the spot.
func _land(mark: MeshInstance3D, i: int) -> void:
	var at := enemy.bolt_pos[i]
	var velocity := enemy.bolt_vel[i]
	var step := 1.0 / Combat.TICKRATE
	for n in STEPS:
		velocity += Gravity.sample(at) * step
		var next := at + velocity * step
		var hit := Combat.ray(enemy, at, next)
		if not hit.is_empty():
			var reach := maxf(enemy.shot_def().area_radius, 1.0)
			mark.scale = Vector3(reach, 0.05, reach)
			_place(mark, hit.position)
			mark.visible = true
			return
		at = next
	mark.visible = false


func _place(node: Node3D, at: Vector3) -> void:
	var gravity := Gravity.sample(at)
	var up := -gravity.normalized() if gravity.length_squared() > 0.000001 else Vector3.UP
	var basis_scale := node.scale
	var frame := SimPlayer.frame(up, SimPlayer._tangent(Vector3.FORWARD, up))
	node.global_transform = Transform3D(frame, at + up * 0.06)
	node.scale = basis_scale
