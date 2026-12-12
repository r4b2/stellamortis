class_name AnimalsView
extends Node3D
## Draws the animals the server sends (M76 task 2, the minimal view; task 3 adds the fall, the
## flinch, the feet on the ground and the sounds): an AnimalModel per Animals.seen entry, moved
## from where it stood to the newest position over one send interval, with Idle, Walk, Run or
## Graze by mode. A dead one lies on its side, still, until the server stops sending it.

const CLIPS := {
	Animal.Mode.IDLE: &"Idle",
	Animal.Mode.WALK: &"Walk",
	Animal.Mode.GRAZE: &"Graze",
	Animal.Mode.FLEE: &"Run",
	Animal.Mode.DEAD: &"Idle",
}


## One drawn animal.
class Shown:
	extends RefCounted
	var model: AnimalModel
	var from := Vector3.ZERO
	var stamp := -1
	var t := 1.0
	var clip: StringName = &""


var animals: Animals
var _shown := {}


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
			shown = Shown.new()
			shown.model = AnimalModel.new(Herd.IDS[entry.kind])
			add_child(shown.model)
			shown.model.position = entry.position
			_shown[id] = shown
		if shown.stamp != entry.stamp:
			shown.stamp = entry.stamp
			shown.from = shown.model.position
			shown.t = 0.0
		shown.t = minf(shown.t + delta / Animals.SEND_EVERY, 1.0)
		var at := shown.from.lerp(entry.position, shown.t)
		var realm := Layout.realm_at(at)
		var up := (at - realm.center).normalized() if realm != null else Vector3.UP
		var frame := SimPlayer.frame(up, SimPlayer._tangent(entry.facing, up))
		if entry.mode == Animal.Mode.DEAD:
			frame = Basis(entry.facing, PI / 2.0) * frame
		shown.model.transform = Transform3D(frame, at)
		var clip: StringName = CLIPS[entry.mode]
		if shown.clip != clip:
			shown.clip = clip
			shown.model.play(clip)
		shown.model.animation.speed_scale = 0.0 if entry.mode == Animal.Mode.DEAD else 1.0
