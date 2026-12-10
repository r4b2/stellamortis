class_name PlayerHits
extends RefCounted
## What a player's melee hit does to an enemy (M49 moved it out of SimPlayer._strike): damage by
## type and charge, the flinch, the poise drain and the critical on a broken enemy. Runs inside
## the player's own tick, like the rest of SimPlayer.


## One swing landing on one enemy (the caller checked the area and swing_hits).
static func melee(p: SimPlayer, enemy: Enemy, def: AttackDef) -> void:
	var type := p.weapon_type()
	var parts := Loadout.parts(def, p.active_item())
	for part: int in parts:
		parts[part] *= lerpf(1.0, type.charge_damage, p.charge)
	# Set 2 swings the ranged cell's weapon, and its attributes (Stats.boost).
	parts = p.stats.boost(parts, p.weapon != SimPlayer.Weapon.SWORD, p._low())
	var stagger := lerpf(1.0, type.charge_flinch, p.charge)
	var damage := enemy.take_hit(
		Loadout.damage_dealt(parts, enemy.kind),
		p.global_position,
		def.knockback,
		def.flinch * stagger,
		def.poise_hit() * stagger,
		def.criticals
	)
	SimPlayer._mutate(enemy)
	p._leech(damage)
	if EventLog.server:
		EventLog.player_hit(p.peer_id, enemy, Combat.player_attacks()[p.attack], damage)
