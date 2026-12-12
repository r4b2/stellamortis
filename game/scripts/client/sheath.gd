class_name Sheath
extends RefCounted
## M74: where weapons hang when put away (look only: nothing in the sim depends on it). Two-handed
## weapons, bows, crossbows and shields go on the back (UpperChest), one-handed weapons and
## daggers at the hips. Poses are in the bone's rest frame: +Y up, +Z to the front, +X to the
## character's left; a prop's own long axis is +Y.

const BACK := &"UpperChest"
const HIP := &"Hips"


## Whether a weapon type hangs on the back: those that take both hands, but not the pair of
## daggers (two handed in the sim, small at the hips), and the spear, which is too long for a hip.
static func long(type: WeaponType) -> bool:
	var daggers := Combat.weapon_type_by_id(&"daggers")
	return (type.two_handed and type != daggers) or type == Combat.weapon_type_by_id(&"spear")


## The bone and the transform a held prop hangs at, by its name in PlayerView's props ("sword",
## "shield", "crossbow", "left") and whether its weapon hangs on the back (`long`, Sheath.long).
static func pose(prop: String, long: bool) -> Array:
	match prop:
		"shield":
			return [BACK, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0.0, 0.02, -0.13))]
		"left":
			return [HIP, _hang(Vector3(-0.21, 0.08, 0.0), Vector3(-0.1, -0.95, -0.3), 0.0)]
		"crossbow":
			return [BACK, _hang(Vector3(-0.2, 0.3, -0.2), Vector3(0.55, -0.85, 0.0), 0.0)]
	if long:
		return [BACK, _hang(Vector3(-0.18, 0.3, -0.17), Vector3(0.5, -0.87, 0.0), 0.0)]
	return [HIP, _hang(Vector3(0.21, 0.08, 0.0), Vector3(0.1, -0.95, -0.3), 0.0)]


## A prop whose long axis points along `along`, its grip at `at`, turned `roll` about the axis.
static func _hang(at: Vector3, along: Vector3, roll: float) -> Transform3D:
	var basis := Basis(Quaternion(Vector3.UP, along.normalized()))
	return Transform3D(basis * Basis(Vector3.UP, roll), at)


## Whether an action draws the weapons at once (any attack, block, aim, skill, throw or roll).
static func draws(action: int) -> bool:
	var a := SimPlayer.Action
	return (
		action
		in [a.ATTACK, a.ROLL, a.BLOCK, a.DRAW, a.SHOOT, a.THROW, a.JUMP_ATTACK, a.CHARGE, a.SKILL]
	)


## Whether an emote puts the weapons away while it plays (Party.EMOTES column 3).
static func emote_stows(emote: int) -> bool:
	return emote > 0 and emote < Party.EMOTES.size() and Party.EMOTES[emote][3]
