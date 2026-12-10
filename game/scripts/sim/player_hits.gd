class_name PlayerHits
extends RefCounted
## What a player's melee hit does to an enemy (M49 moved it out of SimPlayer._strike): damage by
## type and charge, the flinch, the poise drain, the critical on a broken enemy and the backstab
## on an unaware one. Runs inside the player's own tick, like the rest of SimPlayer.


## One swing landing on one enemy (the caller checked the area and swing_hits).
static func melee(p: SimPlayer, enemy: Enemy, def: AttackDef) -> void:
	var type := p.weapon_type()
	var parts := Loadout.parts(def, p.active_item())
	for part: int in parts:
		parts[part] *= lerpf(1.0, type.charge_damage, p.charge)
	# Set 2 swings the ranged cell's weapon, and its attributes (Stats.boost).
	parts = p.stats.boost(parts, p.weapon != SimPlayer.Weapon.SWORD, p._low())
	var stagger := lerpf(1.0, type.charge_flinch, p.charge)
	var poise := def.poise_hit() * stagger
	var dealt := Loadout.damage_dealt(parts, enemy.kind)
	if backstab(p, enemy):
		var t := Tuning.data()
		dealt *= type.backstab if type.backstab > 0.0 else t.backstab
		# Empties the meter: the backstab breaks it.
		poise = enemy.poise_left + 1.0
	var damage := enemy.take_hit(
		dealt, p.global_position, def.knockback, def.flinch * stagger, poise, def.criticals
	)
	Status.hit_enemy(enemy, Status.buildup(def, p.active_item()), damage)
	enemy.damagers[p.peer_id] = true
	SimPlayer._mutate(enemy)
	p._leech(damage)
	if EventLog.server:
		EventLog.player_hit(p.peer_id, enemy, Combat.player_attacks()[p.attack], damage)


## A backstab (M49): the enemy can break (not a dummy), has not noticed anyone (unaware or only
## suspicious) and the player stands within Tuning.backstab_arc of its back.
static func backstab(p: SimPlayer, enemy: Enemy) -> bool:
	if enemy.awareness == Enemy.Awareness.ALERTED or enemy.def.poise_max <= 0:
		return false
	var to := SimPlayer._tangent(p.global_position - enemy.global_position, enemy.up)
	if to == Vector3.ZERO:
		return false
	return (-enemy.facing).angle_to(to) <= deg_to_rad(Tuning.data().backstab_arc) / 2.0
