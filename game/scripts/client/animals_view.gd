class_name AnimalsView
extends Node3D
## Draws the animals the server sends (M76): an AnimalModel per Animals.seen entry, moved from
## where it stood to the newest position over one send interval, with Idle, Walk, Run or Graze by
## mode, its clip speed set by the distance it really moved, its feet on the client's own ground
## (the terrain function, within a step of what the server said), a flinch and a cry on a hit,
## footsteps on the run, a call now and then, and a fall onto its side then a burn away on death.

const CLIPS := {
	Animal.Mode.IDLE: &"Idle",
	Animal.Mode.WALK: &"Walk",
	Animal.Mode.GRAZE: &"Graze",
	Animal.Mode.FLEE: &"Run",
	Animal.Mode.DEAD: &"Idle",
}
## Meters between two footfalls on the run, by kind (Herd.IDS order).
const STRIDE := [2.2, 1.1, 1.5, 2.8, 1.8]
## Calls: seconds between two (random in the range) while calm; the hare only squeaks, fleeing.
const CALL_EVERY := Vector2(25.0, 70.0)
## The clip speed scale stays within these (see _clip_speed).
const CLIP_MIN := 0.5
const CLIP_MAX := 1.8
## A server position this close (m, along up) to the client's ground is put on it.
const PLANT := 0.6
const FALL_TIME := 0.5
## The corpse burns away over its last seconds (Animal.DEATH_SHOW is 4).
const BURN_FROM := 2.5
const FLINCH_TIME := 0.3
const FLINCH_BACK := 0.3
## Footsteps are heard this close to the camera only.
const HEARD := 45.0


## One drawn animal.
class Shown:
	extends RefCounted
	var model: AnimalModel
	var kind := 0
	var from := Vector3.ZERO
	var latest := Vector3.ZERO
	var stamp := -1
	var t := 1.0
	var clip: StringName = &""
	var mode := Animal.Mode.IDLE
	## Ground speed in m/s over the last two sends.
	var speed := 0.0
	var walked := 0.0
	var flinch := 0.0
	var dead_for := -1.0
	var call_left := 0.0


var animals: Animals
var _shown := {}
var _fields := {}


func _init(of: Animals) -> void:
	name = "AnimalsView"
	animals = of


func _process(delta: float) -> void:
	for id: int in _shown.keys():
		if not animals.seen.has(id):
			(_shown[id] as Shown).model.queue_free()
			_shown.erase(id)
	for id: int in animals.seen:
		var entry: Animals.Seen = animals.seen[id]
		var shown: Shown = _shown.get(id)
		if shown == null:
			shown = _add(id, entry)
		_update(shown, entry, delta)


func _add(id: int, entry: Animals.Seen) -> Shown:
	var shown := Shown.new()
	shown.kind = entry.kind
	shown.model = AnimalModel.new(Herd.IDS[entry.kind])
	shown.latest = entry.position
	shown.call_left = randf_range(CALL_EVERY.x, CALL_EVERY.y)
	add_child(shown.model)
	shown.model.position = entry.position
	_shown[id] = shown
	return shown


func _update(shown: Shown, entry: Animals.Seen, delta: float) -> void:
	if shown.stamp != entry.stamp:
		var seconds := maxf((entry.stamp - shown.stamp) / 1000.0, 0.05) if shown.stamp >= 0 else 0.2
		shown.speed = shown.latest.distance_to(entry.position) / seconds
		shown.stamp = entry.stamp
		shown.from = shown.model.position
		shown.latest = entry.position
		shown.t = 0.0
		if entry.hit:
			shown.flinch = FLINCH_TIME
			Sounds.play(
				shown.model, &"animal_hit" if entry.mode != Animal.Mode.DEAD else &"animal_death"
			)
		elif entry.mode != shown.mode and entry.mode == Animal.Mode.FLEE:
			_call(shown)  # the alarm
	shown.mode = entry.mode
	shown.t = minf(shown.t + delta / Animals.SEND_EVERY, 1.0)
	var at := _planted(shown.from.lerp(entry.position, shown.t))
	var realm := Layout.realm_at(at)
	var up := (at - realm.center).normalized() if realm != null else Vector3.UP
	var frame := SimPlayer.frame(up, SimPlayer._tangent(entry.facing, up))
	if shown.flinch > 0.0:
		shown.flinch = maxf(shown.flinch - delta, 0.0)
		var k := shown.flinch / FLINCH_TIME
		at -= entry.facing * FLINCH_BACK * k
		frame = Basis(frame.x, -0.25 * k) * frame
	if entry.mode == Animal.Mode.DEAD:
		_dead(shown, entry, delta, frame, at)
		return
	shown.model.dissolve(0.0)
	shown.model.transform = Transform3D(frame, at)
	var clip: StringName = CLIPS[entry.mode]
	if shown.clip != clip:
		shown.clip = clip
		shown.model.play(clip)
	shown.model.animation.speed_scale = _clip_speed(shown, entry)
	_sounds(shown, delta, at)


## A corpse: falls onto its side, lies, burns away in its last seconds.
func _dead(shown: Shown, entry: Animals.Seen, delta: float, frame: Basis, at: Vector3) -> void:
	if shown.dead_for < 0.0:
		shown.dead_for = 0.0
	shown.dead_for += delta
	var fall := smoothstep(0.0, FALL_TIME, shown.dead_for)
	# Rolls about its own length, sinking a little as the legs go over.
	frame = Basis(entry.facing, PI / 2.0 * fall) * frame
	shown.model.transform = Transform3D(frame, at - frame.y * 0.1 * fall)
	if shown.clip != &"Idle":
		shown.clip = &"Idle"
		shown.model.play(&"Idle")
	shown.model.animation.speed_scale = 0.0 if fall >= 1.0 else 1.0
	shown.model.dissolve(
		clampf((shown.dead_for - BURN_FROM) / (Animal.DEATH_SHOW - BURN_FROM), 0.0, 1.0)
	)


## Walk and run clips play as fast as the animal really moves (1 at the AnimalDef's own speeds).
func _clip_speed(shown: Shown, entry: Animals.Seen) -> float:
	var def := Herd.def_of(entry.kind)
	if entry.mode == Animal.Mode.WALK:
		return clampf(shown.speed / def.speed, CLIP_MIN, CLIP_MAX)
	if entry.mode == Animal.Mode.FLEE:
		return clampf(shown.speed / def.run_speed, CLIP_MIN, CLIP_MAX)
	return 1.0


## Footsteps on the run and calls now and then.
func _sounds(shown: Shown, delta: float, at: Vector3) -> void:
	if shown.mode == Animal.Mode.FLEE:
		shown.walked += shown.speed * delta
		if shown.walked >= STRIDE[shown.kind]:
			shown.walked = 0.0
			var camera := get_viewport().get_camera_3d()
			if camera != null and camera.global_position.distance_to(at) < HEARD:
				Sounds.play(shown.model, &"step_grass", -9.0, 1.1)
	if Herd.IDS[shown.kind] != &"hare" and shown.mode in [Animal.Mode.IDLE, Animal.Mode.GRAZE]:
		shown.call_left -= delta
		if shown.call_left <= 0.0:
			shown.call_left = randf_range(CALL_EVERY.x, CALL_EVERY.y)
			_call(shown)


func _call(shown: Shown) -> void:
	Sounds.play(shown.model, StringName("animal_" + String(Herd.IDS[shown.kind])), -4.0)


## `at` set on the client's own terrain when the server's point is within PLANT of it.
func _planted(at: Vector3) -> Vector3:
	var realm := Layout.realm_at(at)
	if realm == null:
		return at
	if not _fields.has(realm.id):
		_fields[realm.id] = Terrain.Field.new(realm, animals.world_seed)
	var direction := (at - realm.center).normalized()
	var ground: Vector3 = realm.center + (_fields[realm.id] as Terrain.Field).surface(direction)
	return ground if absf((at - ground).dot(direction)) < PLANT else at
