class_name Slam
extends RefCounted
## M74: the jump attack comes down as a slam. Its start pushes the body down (push), the swing
## stays in the air until the landing tick, and then strikes once (land): every enemy on a ground
## circle a little ahead (AttackDef.slam_radius, slam_offset) is hit and knocked outward. The
## landing tick is the rolled back `grounded` flag only, so every peer finds the same tick. A jump
## attack that never lands soon (off a ledge) strikes at Tuning.slam_air_time instead.

## The weakest pull the push grows for, as a share of Tuning.slam_gravity: near zero gravity
## would make it endless.
const WEAKEST := 1.0 / 9.0


## The downward speed (m/s) a slam starts with under a gravity strength: slam_push at
## slam_gravity, faster under a weaker pull (the fen's jumps go higher), slower under a stronger.
static func push_speed(t: Tuning, strength: float) -> float:
	return t.slam_push * sqrt(t.slam_gravity / maxf(strength, t.slam_gravity * WEAKEST))


## At the start of a jump attack: the rise ends and the body falls at least at push_speed.
static func push(p: SimPlayer, t: Tuning) -> void:
	var down := push_speed(t, Gravity.sample(p.global_position).length())
	var along := p.velocity.dot(p.up)
	p.velocity += p.up * (minf(along, -down) - along)


## After the tick's move: on the landing tick (or at the air time cap) the slam strikes and the
## landing recovery starts (action_length is its end; 0 while in the air).
static func land(p: SimPlayer, t: Tuning) -> void:
	if p.action_length != 0:
		return
	if not p.grounded and p.action_time < Combat.ticks(t.slam_air_time):
		return
	var def := Combat.player_attack(p.attack)
	p.action_length = p.action_time + Combat.ticks(def.landing)
	strike(p, def)


## The circle ahead of the feet where a slam lands.
static func center(p: SimPlayer, def: AttackDef) -> Vector3:
	return p.global_position + p.facing * def.slam_offset


## Every living enemy whose body reaches into the circle, its feet within a body height of the
## circle's plane, takes the jump attack's hit, pushed away from the circle's center.
static func strike(p: SimPlayer, def: AttackDef) -> void:
	var at := center(p, def)
	var hits := 0
	for node in p.get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy.action == Enemy.Action.HIDDEN or not enemy.alive():
			continue
		var bit := 1 << enemy.index
		if p.swing_hits & bit:
			continue
		if absf((enemy.global_position - at).dot(p.up)) > SimPlayer.HEIGHT:
			continue
		if Combat.in_arc(at, p.facing, p.up, def.slam_radius, 360.0, enemy.center(), enemy.radius):
			p.swing_hits |= bit
			PlayerHits.melee(p, enemy, def, at)
			hits += 1
	if EventLog.server:
		EventLog.note("slam", {"peer": p.peer_id, "hits": hits})
