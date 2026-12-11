class_name Jotun
extends RefCounted
## Myrkfen's boss (M60), run by Enemy._rollback_tick for BOSS_JOTUN: a drowned giant on the boss
## island. A wading sweep close in (roll through it; it churns the water around it into a slowing
## pool), rocks hurled on long lobbed arcs at range that land where a player stood and leave a
## short hurting splash (keep moving), and below half health a wave that runs out along the ground
## from its feet (jump it: in the fen's low gravity a jump carries far). The numbers are its
## EnemyDef and AttackDefs; `attack` indexes the moves below in the def's attack list.

enum Move { SWEEP, HURL, WAVE }

## Meters within which it sweeps, and beyond which it walks in between hurls.
const SWEEP_RANGE := 6.5
const HURL_RANGE := 40.0
## Seconds of walking toward a target before it hurls anyway.
const HURL_WAIT := 2.5


static func tick(enemy: Enemy, delta: float) -> void:
	enemy._fly_bolts(delta)
	if enemy.action == Enemy.Action.DOWN:
		enemy._sync_body()
		return
	var target := enemy.nearest_player(80.0)
	var wish := Vector3.ZERO
	if enemy.action == Enemy.Action.RISE:
		enemy._end_rise()
	elif enemy._advance_attack():
		pass
	elif enemy.action == Enemy.Action.STAGGER:
		enemy._end_stagger()
	elif enemy.action == Enemy.Action.FLINCH:
		enemy._end_flinch()
	elif enemy.action == Enemy.Action.BROKEN:
		enemy._end_broken()
	elif target:
		wish = _engage(enemy, target, delta)
	enemy._walk(wish, enemy.def.phase_2_speed if enemy.phase_2() else enemy.def.speed, delta)
	enemy._orient()
	enemy._sync_body()


## Picks the next move by distance and phase; returns where to walk.
static func _engage(enemy: Enemy, target: SimPlayer, delta: float) -> Vector3:
	enemy._turn_toward(target.global_position, enemy.def.turn_rate, delta)
	var to := SimPlayer._tangent(target.global_position - enemy.global_position, enemy.up)
	var distance := target.global_position.distance_to(enemy.global_position)
	var phase_2 := enemy.phase_2()
	if enemy.action_time < Combat.ticks(0.6 if phase_2 else 1.0):
		return to if distance > SWEEP_RANGE else Vector3.ZERO
	if phase_2 and enemy.combo % 3 == 2:
		_begin(enemy, Move.WAVE)
	elif distance < SWEEP_RANGE:
		_begin(enemy, Move.SWEEP)
	elif (
		distance < HURL_RANGE
		and (enemy.combo % 2 == 0 or enemy.action_time > Combat.ticks(HURL_WAIT))
	):
		_begin(enemy, Move.HURL)
	else:
		return to
	return Vector3.ZERO


static func _begin(enemy: Enemy, move: Move) -> void:
	enemy.combo += 1
	enemy._start_attack(move)
