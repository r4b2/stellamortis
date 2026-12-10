class_name Throws
extends RefCounted
## Throwables (M53): SimPlayer's THROW action and the flight and burst of what it throws, kept
## here beside the action machine's other rules (SimPlayer._keep_acting) because sim_player.gd is
## near gdlint's line limit. A throw flies in one of the player's bolt slots, marked by its item
## (SimPlayer.bolt_item), so it rolls back with the bolts.
##
## Rules:
## - A THROW press starts it only when free to act, with stamina, for `throwing` (the input's
##   throw_item) when the hotbar holds one (Stats.throwables: server-set, the owner's copy).
## - At Tuning.throw_windup it leaves the hand toward the crosshair with an upward lift and costs
##   Tuning.throw_stamina; a hit before that staggers it and nothing is thrown or spent. The
##   server takes the item from the bag at that tick (Inventories._apply_gear).
## - It falls with the gravity where it is and bursts on the first enemy or wall it reaches, or
##   where it is when Tuning.bolt_life runs out.
## - A burst hits every living enemy within the item's AttackDef.burst: the attack's damage by
##   type and its buildup. Players are never hurt (no friendly fire). A `lure` (the noise stone)
##   hurts no one: unaware enemies in it turn toward the point, suspicious.


## From the free branch of SimPlayer._advance_action, with a THROW press queued.
static func start(p: SimPlayer, look_forward: Vector3, _t: Tuning) -> void:
	p.queued = SimPlayer.Queued.NOTHING
	if p.throwing <= 0 or not p.stats.throwables.has(p.throwing) or p.stamina <= 0.0:
		return
	p.facing = SimPlayer._tangent(look_forward, p.up)
	p._set_action(SimPlayer.Action.THROW)


## One tick of a throw: true while it goes on.
static func keep(p: SimPlayer, yaw: float, pitch: float, t: Tuning) -> bool:
	if p.action_time == release_tick(t):
		release(p, yaw, pitch, t)
	return p.action_time < Combat.ticks(t.throw_time)


## The action_time of a throw's release.
static func release_tick(t: Tuning) -> int:
	return Combat.ticks(t.throw_windup)


## The throwable leaves the hand into a free bolt slot (the first one when none is free).
static func release(p: SimPlayer, yaw: float, pitch: float, t: Tuning) -> void:
	var item := Items.def(p.throwing)
	if item == null or item.kind != ItemDef.Kind.THROWABLE:
		return
	p._spend(t.throw_stamina, t)
	var slot := p.bolt_life.find(0)
	if slot < 0:
		slot = 0
	var hand := PlayerBolts.muzzle(p)
	var toward := (Combat.aim_target(p, yaw, pitch) - hand).normalized()
	PlayerBolts.launch(p, slot, hand, toward * t.throw_speed + p.up * t.throw_lift, t)
	p.bolt_item[slot] = p.throwing
	p.bolt_pierce[slot] = 0
	p.bolt_damage[slot] = 0.0
	if EventLog.server:
		EventLog.note("throw", {"peer": p.peer_id, "item": item.id})


## Whether bolt slot i carries a throwable.
static func thrown(p: SimPlayer, i: int) -> bool:
	var item := Items.def(p.bolt_item[i])
	return item != null and item.kind == ItemDef.Kind.THROWABLE


## One tick of a thrown slot (PlayerBolts.fly): it falls, and bursts on an enemy, a wall or at
## the end of its life.
static func fly(p: SimPlayer, i: int, delta: float) -> void:
	p.bolt_life[i] -= 1
	var from := p.bolt_pos[i]
	var velocity := p.bolt_vel[i] + Gravity.sample(from) * delta
	var to := from + velocity * delta
	p.bolt_vel[i] = velocity
	p.bolt_pos[i] = to
	var at := to
	var enemy := Combat.enemy_on_segment(p, from, to)
	var wall := Combat.ray(p, from, to)
	if enemy:
		at = Combat.closest_on_segment(from, to, enemy.center())
	if (
		not wall.is_empty()
		and (enemy == null or from.distance_to(wall.position) < from.distance_to(at))
	):
		at = wall.position
	elif enemy == null and p.bolt_life[i] > 0:
		return
	p.bolt_pos[i] = at
	p.bolt_life[i] = 0
	burst(p, Items.def(p.bolt_item[i]), at)


## A throwable bursting at a point: every living enemy within its attack's burst radius.
static func burst(p: SimPlayer, item: ItemDef, at: Vector3) -> void:
	var def := Combat.attack(item.throw_attack)
	if def == null:
		return
	var hits := 0
	for node in p.get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		# A rising enemy takes no hit (Enemy.take_hit), nor a status.
		if not enemy.alive() or enemy.action == Enemy.Action.RISE:
			continue
		if enemy.center().distance_to(at) > def.burst + enemy.radius:
			continue
		if def.lure:
			if enemy.awareness == Enemy.Awareness.UNAWARE:
				enemy.awareness = Enemy.Awareness.SUSPICIOUS
				enemy.facing = SimPlayer._tangent(at - enemy.global_position, enemy.up)
				SimPlayer._mutate(enemy)
			continue
		var parts := Loadout.split(def.damage, def.shares())
		var damage := enemy.take_hit(
			Loadout.damage_dealt(parts, enemy.kind), at, def.knockback, def.flinch, def.poise_hit()
		)
		Status.hit_enemy(enemy, def.buildup, damage)
		enemy.damagers[p.peer_id] = true
		SimPlayer._mutate(enemy)
		hits += 1
		if EventLog.server:
			EventLog.player_hit(p.peer_id, enemy, item.throw_attack, damage)
	if EventLog.server:
		EventLog.note("burst", {"peer": p.peer_id, "item": item.id, "hits": hits})
