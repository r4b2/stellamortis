class_name Downed
extends RefCounted
## Downed and revive (M56): SimPlayer's DOWNED action, kept here beside the action machine's other
## rules (SimPlayer._keep_acting) because sim_player.gd is near gdlint's line limit.
##
## Rules:
## - At zero health (a hit, a status tick) a player with a standing ally (not DEAD or DOWNED)
##   within Tuning.downed_ally_range goes DOWNED, its statuses cleared; alone it is DEAD as before.
## - Downed: health 0, no action, a crawl; the clock is the action's own (action_length, shorter
##   by Tuning.revive_shrink per earlier revive, `revives`). It runs out, or no standing ally is
##   in range any more (a wipe), and the player is DEAD (grave and respawn as any death).
## - Only the Warden's hits and bolts reach a downed player, and they kill; others pass. Enemies
##   never pick a downed player as a target (fallen).
## - Revive: the reviver holds USE, free (NONE) and still, within Tuning.revive_range of a downed
##   player; its own revive_progress counts the ticks and resets on letting go, moving, acting or
##   a hit. At Tuning.revive_time the downed player stands (lift); the flask is left as it was.

## Debug (--debug-downed): a player always has an ally, so one alone goes down and stays.
static var debug_alone := false
## Debug (--debug-fell=SECONDS, play-tests; server only): every that many ticks one player in
## turn by peer id goes down if it stands with an ally near, inside its own tick, so the revive
## path runs in a real fight. 0 off.
static var debug_fell := 0


## DEAD or DOWNED: out of the fight (no target, no statuses, no heals).
static func fallen(p: SimPlayer) -> bool:
	return p.action == SimPlayer.Action.DEAD or p.action == SimPlayer.Action.DOWNED


## A standing player other than p within range of it.
static func has_ally(p: SimPlayer, t: Tuning) -> bool:
	if debug_alone:
		return true
	for node in p.get_tree().get_nodes_in_group(SimPlayer.GROUP):
		var other := node as SimPlayer
		if (
			other != p
			and not fallen(other)
			and other.global_position.distance_to(p.global_position) <= t.downed_ally_range
		):
			return true
	return false


## Health reached zero: DOWNED with an ally near, else DEAD.
static func fall(p: SimPlayer) -> void:
	var t := Tuning.data()
	p.health = 0.0
	if fallen(p):
		return
	# M53: the second wind (a trinket) stands it up once per rest instead.
	if p.stats.second_wind > 0.0 and not p.second_wind:
		p.second_wind = true
		p.health = p.max_health() * p.stats.second_wind
		if EventLog.server:
			EventLog.note("second_wind", {"peer": p.peer_id})
		return
	p.queued = SimPlayer.Queued.NOTHING
	if not has_ally(p, t):
		p._set_action(SimPlayer.Action.DEAD)
		return
	Status.clear(p.status_meter, p.status_left)
	p._set_action(SimPlayer.Action.DOWNED, bleed_ticks(t, p.revives))


## Ticks to bleed out after `revives` revives.
static func bleed_ticks(t: Tuning, revives: int) -> int:
	return Combat.ticks(t.downed_time * maxf(t.revive_floor, pow(t.revive_shrink, revives)))


## One tick of DOWNED (SimPlayer._keep_acting): always busy; the clock or a wipe ends it in DEAD.
static func keep(p: SimPlayer, t: Tuning) -> bool:
	if p.action_time >= p.action_length or not has_ally(p, t):
		_die(p, "bled" if p.action_time >= p.action_length else "wipe")
	return true


## The crawl's walk target; turns the body toward the input.
static func crawl(p: SimPlayer, wish: Vector3, t: Tuning) -> Vector3:
	if wish.length_squared() > 0.01:
		p.facing = p.facing.slerp(wish.normalized(), minf(1.0, t.turn_rate / Combat.TICKRATE))
	return wish * t.walk_speed * t.downed_move


## An enemy's hit or bolt reaching p (SimPlayer._take): true when p is downed and nothing more
## happens there (the Warden's hit kills, any other passes). A standing p loses its revive hold.
static func struck(p: SimPlayer, enemy: Enemy) -> bool:
	if p.action != SimPlayer.Action.DOWNED:
		p.revive_progress = 0
		return false
	if enemy.def.behavior == EnemyDef.Behavior.BOSS_WARDEN:
		_die(p, Combat.ENEMY_KINDS[enemy.kind])
	return true


## The reviver's part, after its action machine ran this tick.
static func revive(p: SimPlayer, buttons: int, wish: Vector3, t: Tuning) -> void:
	if debug_fell > 0 and _debug_fell(p, t):
		return
	var target: SimPlayer = null
	if (
		buttons & PlayerControls.Buttons.USE
		and p.action == SimPlayer.Action.NONE
		and wish.length_squared() <= 0.01
	):
		target = nearest_downed(p, t.revive_range)
	if target == null:
		p.revive_progress = 0
		return
	p.revive_progress += 1
	if p.revive_progress >= Combat.ticks(t.revive_time):
		p.revive_progress = 0
		lift(target, t)
		SimPlayer._mutate(target)
		if EventLog.server:
			EventLog.note("revive", {"by": p.peer_id, "who": target.peer_id})


## The nearest DOWNED player within meters of p, null if none.
static func nearest_downed(p: SimPlayer, meters: float) -> SimPlayer:
	var best: SimPlayer = null
	var best_distance := meters
	for node in p.get_tree().get_nodes_in_group(SimPlayer.GROUP):
		var other := node as SimPlayer
		if other == p or other.action != SimPlayer.Action.DOWNED:
			continue
		var distance := other.global_position.distance_to(p.global_position)
		if distance <= best_distance:
			best = other
			best_distance = distance
	return best


## Stands a downed player up with part of its health and a grace.
static func lift(p: SimPlayer, t: Tuning) -> void:
	p.health = t.revive_health * p.max_health()
	p.invulnerable = Combat.ticks(t.revive_grace)
	p.revives = mini(p.revives + 1, 255)
	p.queued = SimPlayer.Queued.NOTHING
	p._set_action(SimPlayer.Action.NONE)


## --debug-fell: true when p went down this tick.
static func _debug_fell(p: SimPlayer, t: Tuning) -> bool:
	if not NetworkRollback.is_rollback() or NetworkRollback.tick % debug_fell != 0:
		return false
	if fallen(p) or not has_ally(p, t):
		return false
	var ids: Array[int] = []
	for node in p.get_tree().get_nodes_in_group(SimPlayer.GROUP):
		ids.append((node as SimPlayer).peer_id)
	ids.sort()
	if ids[(NetworkRollback.tick / debug_fell) % ids.size()] != p.peer_id:
		return false
	p.revive_progress = 0
	fall(p)
	if EventLog.server:
		EventLog.note("downed", {"who": p.peer_id, "attack": "debug", "enemy": -1})
	return true


static func _die(p: SimPlayer, cause: String) -> void:
	p.health = 0.0
	p._set_action(SimPlayer.Action.DEAD)
	if EventLog.server:
		EventLog.note("death", {"who": p.peer_id, "attack": cause, "enemy": -1})
