class_name Sneak
extends RefCounted
## Crouching (M49): a toggle on the CROUCH press, rolled back as SimPlayer.crouched. Crouched a
## player walks at Tuning.crouch_speed, cannot sprint and makes less noise (Mob.noise); a jump or
## any action (a roll, an attack, a block, a hit) stands it up. Runs inside the player's own tick.


## After the action machine ran this tick: toggles on the press, stands up on anything else.
static func update(p: SimPlayer, pressed: int) -> void:
	if pressed & PlayerControls.Buttons.CROUCH:
		p.crouched = not p.crouched
	if p.action != SimPlayer.Action.NONE or pressed & PlayerControls.Buttons.JUMP:
		p.crouched = false


## Walking speed before the burden and the gear's move scale.
static func speed(p: SimPlayer, t: Tuning, sprinting: bool) -> float:
	if p.crouched:
		return t.crouch_speed
	return t.sprint_speed if sprinting else t.walk_speed
