class_name BotPlans
extends RefCounted
## The scripted bot plans of the network test and the screenshots (--bot-plan), moved out of
## GameClient unchanged. A BotBrain (--bot-skill) plays like a person instead.


## Fills the controls for a plan at `seconds` since the start. `yaw` and `pitch` are the camera's
## (--look); `peer_id` spreads the circle walk of several bots.
static func fill(
	plan: String, controls: PlayerControls, seconds: float, yaw: float, pitch: float, peer_id: int
) -> void:
	var b := PlayerControls.Buttons
	if plan == "combo" or plan == "combo_walk":
		# Looks where --look points and chains light combos, every 4th time a heavy; combo_walk
		# also walks forward and sweeps the camera (rubberband checks: STELLAMORTIS_SNAP_LOG=1).
		var walking := plan == "combo_walk"
		controls.move = Vector2(0.0, 1.0) if walking else Vector2.ZERO
		controls.yaw = yaw + (sin(seconds * 1.3) * 0.8 if walking else 0.0)
		controls.pitch = pitch
		controls.weapon = SimPlayer.Weapon.SWORD
		var beat := int(seconds * 5.0)
		var heavy := beat % 40 >= 30
		controls.buttons = (b.HEAVY if heavy else b.ATTACK) if beat % 2 == 0 else 0
		return
	if plan == "skill" or plan == "skill_ranged":
		# M48 screenshots: looks where --look points and presses the weapon skill at 12, 24, 36 s
		# (longer than any cooldown) with set 1, or set 2 aimed (skill_ranged).
		var ranged := plan == "skill_ranged"
		controls.move = Vector2.ZERO
		controls.yaw = yaw
		controls.pitch = pitch
		controls.weapon = SimPlayer.Weapon.CROSSBOW if ranged else SimPlayer.Weapon.SWORD
		controls.buttons = b.SKILL if fmod(seconds, 12.0) < 0.25 and seconds > 1.0 else 0
		if ranged:
			controls.buttons |= b.BLOCK
		return
	if plan.begins_with("throw:"):
		# M53 screenshots (with --debug-belt): throws the item after the colon along --look every
		# 3 s from 2 s on.
		controls.move = Vector2.ZERO
		controls.yaw = yaw
		controls.pitch = pitch
		controls.throw_item = Items.index(StringName(plan.trim_prefix("throw:")))
		controls.buttons = b.THROW if fmod(seconds, 3.0) < 0.2 and seconds > 2.0 else 0
		return
	if plan == "slam":
		# M74 screenshots: walks along --look from 1 to 2.4 s, then jumps in place every 4 s from
		# 4 s on and attacks 0.3 s into the jump.
		var beat := fmod(seconds, 4.0)
		var walking := seconds > 1.0 and seconds < 2.4
		controls.move = Vector2(0.0, 1.0) if walking else Vector2.ZERO
		controls.yaw = yaw
		controls.pitch = pitch
		controls.weapon = SimPlayer.Weapon.SWORD
		controls.buttons = 0
		if seconds > 3.0 and beat < 0.1:
			controls.buttons = b.JUMP
		elif seconds > 3.0 and beat >= 0.3 and beat < 0.4:
			controls.buttons = b.ATTACK
		return
	if plan == "set2":
		# M74 screenshots: stands with set 2 (the ranged cell's weapon) in use, along --look.
		controls.move = Vector2.ZERO
		controls.yaw = yaw
		controls.pitch = pitch
		controls.weapon = SimPlayer.Weapon.CROSSBOW
		return
	if plan == "walk":
		# M73 screenshots (wading): walks along --look.
		controls.move = Vector2(0.0, 1.0)
		controls.yaw = yaw
		controls.pitch = pitch
		return
	if plan == "shoot":
		controls.move = Vector2.ZERO
		controls.yaw = yaw
		controls.pitch = pitch
		controls.weapon = SimPlayer.Weapon.CROSSBOW
		controls.buttons = b.BLOCK | (b.ATTACK if fmod(seconds, 1.4) < 1.0 else 0)
		return
	# Walks a circle and runs through jump, attack, heavy, roll and block on a rhythm.
	controls.move = Vector2(0.0, 1.0)
	controls.yaw = fposmod(seconds * 0.8 + peer_id % 7, TAU)
	controls.buttons = [b.JUMP, b.ATTACK, b.HEAVY, b.ROLL, b.BLOCK, 0][int(seconds * 2.0) % 6]
	# Every other 4 s with the crossbow: draws on ATTACK, aims on BLOCK.
	controls.weapon = int(seconds / 4.0) % 2
