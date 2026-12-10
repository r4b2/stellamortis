class_name Mire
extends RefCounted
## What slows and hurts a walker's feet on wet ground (M60): standing water of a realm with a
## water level (wading), scaled by depth, a pure function of the position and the world seed; and
## the ground areas enemies leave (Enemy.area_*, AttackDef.area_*), read from their rolled back
## slots. Neither needs state of the player's own, so every peer and every resimulated tick
## agrees. Read by Status.walk_scale and by the player's own tick (SimPlayer._defend).

## Realm id -> [world seed, water line]: the line costs a few dozen height samples.
static var _lines := {}


## The walk scale here: 1 on dry ground, down to Tuning.wade_slow at Tuning.wade_depth of water.
static func scale(p: SimPlayer, t: Tuning) -> float:
	var slowest := scale_at(wade_depth(p.global_position), t)
	for node in p.get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy.action == Enemy.Action.HIDDEN:
			continue
		for i in GroundAreas.slots(enemy):
			if enemy.area_life[i] > 0 and inside(enemy, i, p):
				slowest = minf(slowest, GroundAreas.def_of(enemy, i).area_slow)
	return slowest


## The player's tick, when it can be hit and is not dodging: enemy bolts (PlayerBolts.catch),
## then every area it stands in deals its damage per second for this tick.
static func catch(p: SimPlayer, t: Tuning) -> void:
	PlayerBolts.catch(p, t)
	if p.invulnerable > 0 or Downed.fallen(p):
		return
	for node in p.get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy.action == Enemy.Action.HIDDEN:
			continue
		for i in GroundAreas.slots(enemy):
			var swing := GroundAreas.def_of(enemy, i)
			if enemy.area_life[i] <= 0 or swing.area_dps <= 0.0 or not inside(enemy, i, p):
				continue
			var amount := swing.area_dps / Combat.TICKRATE * Status.taken_scale(p.status_left, t)
			p.health -= Loadout.damage_taken(
				Loadout.split(amount, swing.shares()), p.armor, p.stats.resist
			)
			if p.health <= 0.0:
				Downed.fall(p)
				return


## Whether a player's feet are in area i of an enemy: within its radius, or for a wave on the
## ground within half its width of the spreading ring.
static func inside(enemy: Enemy, i: int, p: SimPlayer) -> bool:
	var swing := GroundAreas.def_of(enemy, i)
	var apart := p.global_position.distance_to(enemy.area_pos[i])
	if swing.area_wave <= 0.0:
		return apart <= swing.area_radius
	return p.grounded and absf(apart - GroundAreas.reach(enemy, i)) <= swing.area_radius / 2.0


## The walk scale in water this deep.
static func scale_at(depth: float, t: Tuning) -> float:
	if depth <= 0.0:
		return 1.0
	return lerpf(1.0, t.wade_slow, minf(1.0, depth / t.wade_depth))


## Meters of water over these feet (0 above the water line or in a dry realm).
static func wade_depth(feet: Vector3) -> float:
	var realm := Layout.realm_at(feet)
	if realm == null or realm.water_level <= -999.0:
		return 0.0
	var seed_now := Layout.current_seed()
	var cached: Array = _lines.get(realm.id, [])
	if cached.is_empty() or cached[0] != seed_now:
		cached = [seed_now, Terrain.water_line(realm, seed_now)]
		_lines[realm.id] = cached
	return maxf(0.0, cached[1] - (feet.distance_to(realm.center) - realm.radius))
