class_name PlayerBolts
extends RefCounted
## A player's bolts (SimPlayer.BOLTS, MAX_BOLTS fixed slots that roll back with the player):
## the drawn shot, a skill's shot (M48: fans and piercing bolts) and their flight. Runs inside
## the player's own tick, like the rest of SimPlayer.


## M73: a release of the draw. Before the type's min_draw it lets the shot down and returns false
## (the draw ends, nothing spent); else it shoots and the player stays in SHOOT.
static func release(p: SimPlayer, yaw: float, pitch: float, t: Tuning) -> bool:
	if p.action_time < Combat.ticks(Combat.weapon_type(p.ranged).min_draw):
		return false
	shoot(p, yaw, pitch, t)
	return true


## M73: ticks a shot holds the player before the next draw (Tuning.shoot_recover and the reload).
static func recover_ticks(p: SimPlayer) -> int:
	return Combat.ticks(Tuning.data().shoot_recover + Combat.weapon_type(p.ranged).reload)


## Releases the drawn bolt toward what the crosshair is on (Combat.aim_target).
static func shoot(p: SimPlayer, yaw: float, pitch: float, t: Tuning) -> void:
	var type := Combat.weapon_type(p.ranged)
	p.charge = clampf(float(p.action_time) / p.draw_ticks(), 0.0, 1.0)
	p._set_action(SimPlayer.Action.SHOOT)
	var slot := p.bolt_life.find(0)
	if slot < 0:
		slot = 0
	var speed := lerpf(t.bolt_speed_min, t.bolt_speed_max, p.charge) * type.shot_speed
	var damage := (
		lerpf(t.bolt_damage_min, t.bolt_damage_max, p.charge)
		* type.shot_damage
		* Loadout.damage_scale(p.ranged)
	)
	var muzzle := muzzle(p)
	launch(p, slot, muzzle, (Combat.aim_target(p, yaw, pitch) - muzzle).normalized() * speed, t)
	p.bolt_damage[slot] = damage
	# M53: the worn ammunition rides with the bolt (fly reads its types, buildup and flinch).
	p.bolt_item[slot] = p.stats.ammo
	p._spend(lerpf(t.bolt_stamina_min, t.bolt_stamina_max, p.charge) * type.shot_stamina, t)


## A skill's shot: def.bolts bolts fanned over spread_degrees toward the crosshair, from free
## slots (the first ones when none is free), each passing def.pierce enemies.
static func fire(p: SimPlayer, def: AttackDef, yaw: float, pitch: float, t: Tuning) -> void:
	var muzzle := muzzle(p)
	var base := (Combat.aim_target(p, yaw, pitch) - muzzle).normalized() * def.bolt_speed
	for n in def.bolts:
		var slot := p.bolt_life.find(0)
		if slot < 0:
			slot = n % SimPlayer.MAX_BOLTS
		var fan := 0.0
		if def.bolts > 1:
			fan = deg_to_rad(def.spread_degrees) * (float(n) / (def.bolts - 1) - 0.5)
		launch(p, slot, muzzle, base.rotated(p.up, fan), t)
		p.bolt_damage[slot] = def.damage * Loadout.damage_scale(p.active_item())
		p.bolt_pierce[slot] += def.pierce


## Enemy bolts reaching this body: the first one hits (blocks work, parries don't) and ends.
## Rolling through them is safe and leaves them flying.
static func catch(p: SimPlayer, t: Tuning) -> void:
	var foot := p.global_position + p.up * SimPlayer.RADIUS
	var head := p.global_position + p.up * (SimPlayer.HEIGHT - SimPlayer.RADIUS)
	for node in p.get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		# Free slots (most of the pool) have no bolts; so do kinds without any.
		if enemy.action == Enemy.Action.HIDDEN or enemy.bolt_slots() == 0:
			continue
		for i in enemy.bolt_slots():
			if enemy.bolt_life[i] <= 0:
				continue
			var at := enemy.bolt_pos[i]
			var closest := Geometry3D.get_closest_point_to_segment(at, foot, head)
			if closest.distance_to(at) > SimPlayer.RADIUS + Enemy.BOLT_RADIUS:
				continue
			enemy.bolt_life[i] = 0
			SimPlayer._mutate(enemy)
			p._take(enemy, enemy.shot_def(), t)
			return


static func muzzle(p: SimPlayer) -> Vector3:
	return p.global_position + p.up * 1.3 + p.facing * 0.4 + p.facing.cross(p.up) * 0.15


static func launch(p: SimPlayer, slot: int, at: Vector3, velocity: Vector3, t: Tuning) -> void:
	p.bolt_pos[slot] = at
	p.bolt_vel[slot] = velocity
	p.bolt_life[slot] = Combat.ticks(t.bolt_life)
	p.bolt_hits[slot] = 0
	p.bolt_item[slot] = 0
	# The bolt_pierce perk flag (M57): every bolt passes one more enemy.
	p.bolt_pierce[slot] = 1 if p.stats.has(&"bolt_pierce") else 0


## Bolt slot i reaching an enemy: the crossbow's types (synced in GEAR), or the ammunition's
## (M53, bolt_item) with its damage scale, buildup and flinch on top. Returns the damage dealt.
static func _hit(p: SimPlayer, i: int, enemy: Enemy, from: Vector3, t: Tuning) -> float:
	var ammo := Items.def(p.bolt_item[i])
	var shares := Loadout.shares(SimPlayer.BOLT_SHARES, p.ranged)
	var buildup := Status.buildup(null, p.ranged)
	var amount := p.bolt_damage[i]
	var flinch := t.bolt_flinch
	if ammo != null:
		shares = Loadout.shares(shares, p.bolt_item[i])
		amount *= ammo.damage
		flinch += ammo.flinch
		for kind: int in ammo.buildup:
			buildup[kind] = buildup.get(kind, 0.0) + ammo.buildup[kind]
	var parts := Loadout.split(amount, shares)
	var damage := enemy.take_hit(
		Loadout.damage_dealt(p.stats.boost(parts, true, p._low()), enemy.kind),
		from,
		t.bolt_knockback,
		flinch,
		amount * t.bolt_poise
	)
	Status.hit_enemy(enemy, buildup, damage)
	enemy.damagers[p.peer_id] = true
	SimPlayer._mutate(enemy)
	if EventLog.server:
		EventLog.player_hit(p.peer_id, enemy, ammo.id if ammo else &"bolt", damage)
	return damage


## Moves the bolts one tick under the gravity where they are, and ends them on the first wall or
## enemy they reach (a piercing bolt passes bolt_pierce enemies first, each once: bolt_hits).
static func fly(p: SimPlayer, delta: float, t: Tuning) -> void:
	for i in SimPlayer.MAX_BOLTS:
		if p.bolt_life[i] <= 0:
			continue
		if Throws.thrown(p, i):
			Throws.fly(p, i, delta)
			continue
		p.bolt_life[i] -= 1
		var from := p.bolt_pos[i]
		var velocity := p.bolt_vel[i] + Gravity.sample(from) * delta
		var to := from + velocity * delta
		p.bolt_vel[i] = velocity
		p.bolt_pos[i] = to
		var enemy := Combat.enemy_on_segment(p, from, to, p.bolt_hits[i])
		if enemy:
			p.bolt_hits[i] |= 1 << enemy.index
			var damage := _hit(p, i, enemy, from, t)
			p._leech(damage)
			if p.bolt_pierce[i] <= 0:
				p.bolt_pos[i] = Combat.closest_on_segment(from, to, enemy.center())
				p.bolt_life[i] = 0
				continue
			p.bolt_pierce[i] -= 1
		var wall := Combat.ray(p, from, to)
		if not wall.is_empty():
			p.bolt_pos[i] = wall.position
			p.bolt_life[i] = 0
