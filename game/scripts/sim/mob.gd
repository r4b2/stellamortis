class_name Mob
extends RefCounted
## The skeletons' behavior (PLAN §4.6), run by Enemy._rollback_tick for the MELEE and RANGED
## kinds: wakes when a player comes near, chases within a leash around its post and attacks with a
## telegraph. Melee mobs walk up and chop; the ranged one keeps its distance and shoots bolts
## that fall with gravity. Stays down when killed, until its slot is reset. No state of its own:
## the numbers are the enemy's EnemyDef, the rest is the enemy's rolled back state.
## M49 senses: an unaware mob stands until it sees or hears a player (sense), a suspicious one
## turns toward the noise, only an alerted one chases.
## M73: a hit provokes it for Tuning.hit_chase (provoked): it hunts the shooter beyond its notice
## and leash, does not calm down, and its mates within call_radius join at once.

## Senses run on every SENSE_EVERY-th tick of an action (action_time: rolled back, the same on
## every peer), not every tick: the sight ray is the cost.
const SENSE_EVERY := 6


static func tick(enemy: Enemy, delta: float) -> void:
	var ranged := enemy.def.behavior == EnemyDef.Behavior.RANGED
	enemy._fly_bolts(delta)
	if enemy.action == Enemy.Action.DOWN:
		enemy._sync_body()
		return
	if enemy.action != Enemy.Action.RISE and enemy.action_time % SENSE_EVERY == 0:
		sense(enemy)
	if enemy.quiet_time == 1:
		_call_mates(enemy)
	var target := _target(enemy)
	var wish := Vector3.ZERO
	if enemy.action == Enemy.Action.RISE:
		enemy._end_rise()
	elif enemy._advance_attack():
		# Melee commits to its swing, ranged keeps aiming through the windup.
		if ranged and target and enemy.action == Enemy.Action.WINDUP:
			enemy._turn_toward(target.global_position, enemy.def.turn_rate, delta)
	elif enemy.action == Enemy.Action.STAGGER:
		enemy._end_stagger()
	elif enemy.action == Enemy.Action.FLINCH:
		enemy._end_flinch()
	elif enemy.action == Enemy.Action.BROKEN:
		enemy._end_broken()
	elif enemy.action == Enemy.Action.GUARD:
		enemy._end_guard()
	elif target:
		wish = _engage(enemy, target, ranged, delta)
	elif enemy.awareness == Enemy.Awareness.SUSPICIOUS:
		_look(enemy, delta)
	elif enemy.global_position.distance_to(enemy.home.origin) > 1.0:
		wish = SimPlayer._tangent(enemy.home.origin - enemy.global_position, enemy.up)
		enemy._turn_toward(enemy.home.origin, enemy.def.turn_rate, delta)
	elif enemy.awareness == Enemy.Awareness.ALERTED and not provoked(enemy):
		# Back at its post with no one to chase: it calms down, but listens.
		enemy.awareness = Enemy.Awareness.SUSPICIOUS
	enemy._walk(wish, enemy.def.speed, delta)
	enemy._orient()
	enemy._sync_body()


## The nearest player it may chase: alerted, noticed and within the leash; provoked, any within
## twice the leash.
static func _target(enemy: Enemy) -> SimPlayer:
	if enemy.awareness != Enemy.Awareness.ALERTED:
		return null
	if provoked(enemy):
		return enemy.nearest_player(enemy.def.leash * 2.0)
	var home := enemy.home.origin
	var target := enemy.nearest_player(enemy.def.notice + enemy.global_position.distance_to(home))
	if target and target.global_position.distance_to(home) > enemy.def.leash:
		return null
	return target


## M73: hit within the last Tuning.hit_chase seconds (quiet_time: ticks since its last damage).
static func provoked(enemy: Enemy) -> bool:
	return enemy.quiet_time < Combat.ticks(Tuning.data().hit_chase)


## M73: the tick after a hit (quiet_time 1, on exactly one tick), the living mobs within its
## call_radius are alerted and provoked too. Their quiet_time becomes 1, so their own next tick
## counts it to 2 and the call does not spread from them (sense still alerts the next ring).
static func _call_mates(enemy: Enemy) -> void:
	for node in enemy.get_tree().get_nodes_in_group(Enemy.GROUP):
		var other := node as Enemy
		if (
			other == enemy
			or not other.alive()
			or other.action == Enemy.Action.RISE
			or not (other.def.behavior in [EnemyDef.Behavior.MELEE, EnemyDef.Behavior.RANGED])
			or other.global_position.distance_to(enemy.global_position) > enemy.def.call_radius
		):
			continue
		other.awareness = Enemy.Awareness.ALERTED
		other.quiet_time = mini(other.quiet_time, 1)
		SimPlayer._mutate(other)


## Turns to the target, attacks when it can and returns where to walk.
static func _engage(enemy: Enemy, target: SimPlayer, ranged: bool, delta: float) -> Vector3:
	var def := enemy.def
	enemy._turn_toward(target.global_position, def.turn_rate, delta)
	var to := SimPlayer._tangent(target.global_position - enemy.global_position, enemy.up)
	var distance := target.global_position.distance_to(enemy.global_position)
	var rested := enemy.action_time >= Combat.ticks(def.rest)
	if ranged:
		if rested and distance < def.keep_far + 4.0 and _in_sight(enemy, target):
			enemy._start_attack(0)
			return Vector3.ZERO
		if distance > def.keep_far:
			return to
		if distance < def.keep_near:
			return -to
		return Vector3.ZERO
	var close := Combat.attack(def.attacks[0]).reach + 0.2
	if rested and distance >= close:
		var closer := _gap_closer(def, distance)
		if closer > 0:
			enemy._start_attack(closer)
			return Vector3.ZERO
	if distance < close:
		if rested:
			enemy._start_attack(0)
		return Vector3.ZERO
	return to


## The attack (after the first) that closes a gap of this distance: a leap or a slam, never one
## that is only a combo's follow-up. 0: none, walk up.
static func _gap_closer(def: EnemyDef, distance: float) -> int:
	for i in range(1, def.attacks.size()):
		var swing := Combat.attack(def.attacks[i])
		var follow := false
		for id in def.attacks:
			follow = follow or Combat.attack(id).next == def.attacks[i]
		if not follow and distance <= swing.gap_range():
			return i
	return 0


static func _in_sight(enemy: Enemy, target: SimPlayer) -> bool:
	return Combat.ray(enemy, enemy.center(), target.center()).is_empty()


## Looks and listens (M49): a player in sight alerts it, one heard makes it suspicious, an alerted
## enemy within its call_radius alerts it. Only players within reach of its senses are checked.
static func sense(enemy: Enemy) -> void:
	if enemy.awareness == Enemy.Awareness.ALERTED:
		return
	var def := enemy.def
	var t := Tuning.data()
	var reach := maxf(def.sight, def.hearing * t.sprint_noise)
	for node in enemy.get_tree().get_nodes_in_group(SimPlayer.GROUP):
		var player := node as SimPlayer
		if Downed.fallen(player):
			continue
		var distance := player.global_position.distance_to(enemy.global_position)
		if distance > reach:
			continue
		if sees(enemy, player, distance):
			enemy.awareness = Enemy.Awareness.ALERTED
			return
		if distance <= def.hearing * noise(player, t):
			enemy.awareness = Enemy.Awareness.SUSPICIOUS
	for node in enemy.get_tree().get_nodes_in_group(Enemy.GROUP):
		var other := node as Enemy
		if (
			other != enemy
			and other.awareness == Enemy.Awareness.ALERTED
			and other.alive()
			and other.global_position.distance_to(enemy.global_position) <= other.def.call_radius
		):
			enemy.awareness = Enemy.Awareness.ALERTED
			return


## In its sight range, inside its sight arc and with nothing solid between.
static func sees(enemy: Enemy, player: SimPlayer, distance: float) -> bool:
	if distance > enemy.def.sight:
		return false
	var to := SimPlayer._tangent(player.global_position - enemy.global_position, enemy.up)
	if to != Vector3.ZERO and enemy.facing.angle_to(to) > deg_to_rad(enemy.def.sight_arc) / 2.0:
		return false
	return _in_sight(enemy, player)


## The share of an enemy's hearing a player's move makes: none standing still, crouch_noise
## crouched, sprint_noise faster than a walk (sprints, rolls), else 1.
static func noise(player: SimPlayer, t: Tuning) -> float:
	var along := player.velocity - player.up * player.velocity.dot(player.up)
	var speed := along.length()
	if speed < t.quiet_speed:
		return 0.0
	if player.crouched:
		return t.crouch_noise
	return t.sprint_noise if speed > t.walk_speed + 0.5 else 1.0


## Suspicious: turns toward the nearest player within its hearing at a sprint (the noise).
static func _look(enemy: Enemy, delta: float) -> void:
	var heard := enemy.nearest_player(enemy.def.hearing * Tuning.data().sprint_noise)
	if heard:
		enemy._turn_toward(heard.global_position, enemy.def.turn_rate, delta)
