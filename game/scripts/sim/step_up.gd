class_name StepUp
extends RefCounted
## SimPlayer's step-up probe, out of sim_player.gd for gdlint's line limit (M56).


## Walks up a step the slide stopped at: from where the tick began, lifts by STEP_HEIGHT, moves
## the tick's horizontal motion, drops back onto a floor. Takes that only if it gets further
## than the slide did. Uses test_move only, so it replays the same in rollback.
static func try(p: SimPlayer, start: Transform3D, motion: Vector3) -> bool:
	var wanted := motion.length()
	if wanted < 0.001:
		return false
	var slid := p.global_position - start.origin
	slid -= p.up * slid.dot(p.up)
	if slid.length() > wanted * 0.9:
		return false
	var hit := KinematicCollision3D.new()
	var at := start
	var lift := p.up * SimPlayer.STEP_HEIGHT
	if p.test_move(at, lift, hit):
		lift = hit.get_travel()
	at.origin += lift
	var forward := motion
	if p.test_move(at, motion, hit):
		forward = hit.get_travel()
	at.origin += forward
	if not p.test_move(at, -lift - p.up * 0.05, hit):
		return false
	if hit.get_normal().dot(p.up) < cos(p.floor_max_angle):
		return false
	at.origin += hit.get_travel()
	var moved := at.origin - start.origin
	var rise := moved.dot(p.up)
	moved -= p.up * rise
	if rise < 0.02 or moved.length() <= slid.length() + 0.01:
		return false
	p.global_transform = at
	return true
