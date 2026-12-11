class_name King
extends RefCounted
## Jarnfell's boss (M61), run by Enemy._rollback_tick for BOSS_KING: the forge king in black
## plate. A two-blow hammer combo close in (roll out after the first); a slam that opens a gravity
## well (the Warden's, Gravity.pull) and pulls everyone in while he holds still, then throws them
## back with a burst all around him as the well ends (get out of the pull or block); and below
## half health slag hurled in a wide fan that floods parts of the arena with burning pools. The
## numbers are its EnemyDef and AttackDefs; `attack` indexes the moves below in the def's list.

enum Move { HAMMER, HAMMER_FOLLOW, SLAM, BURST, FLOOD }

## Meters within which he swings the hammer, within which he slams (pulling the far ones in), and
## within which he floods in phase 2.
const HAMMER_RANGE := 5.0
const SLAM_RANGE := 13.0
const FLOOD_RANGE := 30.0


static func tick(enemy: Enemy, delta: float) -> void:
	var well_ends := enemy.well_time == 1
	enemy.well_time = maxi(0, enemy.well_time - 1)
	enemy._fly_bolts(delta)
	if enemy.action == Enemy.Action.DOWN:
		enemy._sync_body()
		return
	var target := enemy.nearest_player(80.0)
	var wish := Vector3.ZERO
	if well_ends and _free_to_throw(enemy):
		# The throw back: the burst starts the tick the pull lets go, whatever he was doing.
		_begin(enemy, Move.BURST)
	elif enemy.action == Enemy.Action.RISE:
		enemy._end_rise()
	elif enemy._advance_attack():
		pass
	elif enemy.action == Enemy.Action.STAGGER:
		enemy._end_stagger()
	elif enemy.action == Enemy.Action.FLINCH:
		enemy._end_flinch()
	elif enemy.action == Enemy.Action.BROKEN:
		enemy._end_broken()
	elif target and enemy.well_time == 0:
		wish = _engage(enemy, target, delta)
	enemy._walk(wish, enemy.def.phase_2_speed if enemy.phase_2() else enemy.def.speed, delta)
	enemy._orient()
	enemy._sync_body()


## Not staggered, broken or rising: a parry or a break during the well spares the players.
static func _free_to_throw(enemy: Enemy) -> bool:
	return (
		enemy.alive()
		and not enemy.action in [Enemy.Action.STAGGER, Enemy.Action.BROKEN, Enemy.Action.RISE]
	)


## Picks the next move by distance and phase; returns where to walk.
static func _engage(enemy: Enemy, target: SimPlayer, delta: float) -> Vector3:
	enemy._turn_toward(target.global_position, enemy.def.turn_rate, delta)
	var to := SimPlayer._tangent(target.global_position - enemy.global_position, enemy.up)
	var distance := target.global_position.distance_to(enemy.global_position)
	var phase_2 := enemy.phase_2()
	if enemy.action_time < Combat.ticks(0.6 if phase_2 else 1.0):
		return to if distance > HAMMER_RANGE else Vector3.ZERO
	var turn := enemy.combo % 3
	if phase_2 and turn == 2 and distance < FLOOD_RANGE:
		_begin(enemy, Move.FLOOD)
	elif distance < HAMMER_RANGE and turn != 1:
		_begin(enemy, Move.HAMMER)
	elif distance < SLAM_RANGE:
		_begin(enemy, Move.SLAM)
	else:
		return to
	return Vector3.ZERO


static func _begin(enemy: Enemy, move: Move) -> void:
	enemy.combo += 1
	enemy._start_attack(move)
