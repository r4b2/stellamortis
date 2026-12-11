class_name EnemyDef
extends Resource
## One kind of enemy (M21): body, stats, ranges and which behavior runs it. Files live in
## res://data/enemies/, listed by Combat.ENEMY_KINDS (a slot's rolled back `kind` indexes it).
## Times are in seconds, speeds in m/s.

## Which logic moves it (Enemy._rollback_tick): DUMMY stands and swings, MELEE and RANGED are
## the mob (Mob.tick), BOSS_WARDEN is the Warden's (Warden.tick), BOSS_JOTUN Myrkfen's drowned
## jotun (Jotun.tick, M60), BOSS_KING Jarnfell's forge king (King.tick, M61). NONE is the free slot.
enum Behavior { NONE, DUMMY, MELEE, RANGED, BOSS_WARDEN, BOSS_JOTUN, BOSS_KING }

## How EnemyView dresses it: free (nothing), squire, swordsman, archer, warden.
@export var look: StringName = &"free"
@export var behavior := Behavior.NONE
@export var health := 90.0
@export var speed := 3.6
## Radians per second it turns toward a target.
@export var turn_rate := 6.0
@export var radius := 0.5
@export var height := 1.8
## Shortest flinch (AttackDef.flinch) that interrupts a swing in progress.
@export var poise := 0.3
@export var flinches := true
## M49: the poise meter, in points (AttackDef.poise_damage drains it; 0 never breaks: the
## dummies). At 0 it kneels BROKEN for `broken_time` s, where a `criticals` hit deals `critical`
## times; after `poise_delay` s without a hit it refills by `poise_regen` points per s.
@export var poise_max := 0
@export var poise_delay := 3.0
@export var poise_regen := 30.0
@export var broken_time := 2.5
@export var critical := 2.0
## Share of an attack's knockback it takes (heavy bodies slide less).
@export var shove := 1.0
## Frontal guard: hits from inside this arc (degrees, 0 = none; centered on its facing) deal
## `guard_damage` of their damage, with no knockback or flinch, unless it is striking,
## recovering, staggered or flinching. An idle guard plays GUARD for `guard_react` seconds.
@export var guard_arc := 0.0
@export var guard_damage := 0.2
@export var guard_react := 0.25
## M61: armor from every side: a hit that is no critical (heavies, counters, the daggers' lights),
## not on a parried stagger and not on a broken enemy deals and drains this share of its damage
## and poise (1: none). Parries and heavy attacks open it.
@export var armor := 1.0
## Damage multiplier per type (Combat.DamageType): 1.0 when absent, under 1 resists, over 1
## weak, 0 immune. Applied before the guard and the riposte.
@export var resist: Dictionary[int, float] = {}
## M49 senses (Mob.sense): it sees players within `sight` m inside `sight_arc` degrees of its
## facing (and a clear line), hears them within `hearing` m at walking speed (sprinting doubles it,
## crouching halves it, standing still is silent); once alerted it alerts the others within
## `call_radius` m.
@export var sight := 16.0
@export var sight_arc := 120.0
@export var hearing := 6.0
@export var call_radius := 14.0
## Buildup multiplier per status (Status.Kind, M50): 1.0 when absent, 0 immune.
@export var status_resist: Dictionary[int, float] = {}
## Damage multiplier for hits while staggered by a parry.
@export var riposte := 2.5
@export var stagger_time := 1.5
## Dummy: seconds on the ground before it gets back up.
@export var down_time := 2.0
## Dummy: seconds without damage before it heals up.
@export var heal_after := 0.0
## It notices players this far away (plus its distance from its post).
@export var notice := 16.0
## It gives up on players this far from its post and walks back.
@export var leash := 24.0
## Ranged: the distance band it tries to keep.
@export var keep_near := 7.0
@export var keep_far := 13.0
## Seconds between attacks.
@export var rest := 0.8
## Attack ids it uses (the rolled back `attack` indexes this), and the one its bolts deal.
@export var attacks: Array[StringName] = [&"dummy_swing"]
@export var shot_attack: StringName = &""
## Bolt slots it needs (World gives a slot node that many).
@export var bolt_slots := 0
## M60: ground area slots it needs (AttackDef.area_time; World gives every slot the most).
@export var area_slots := 0
## M60: it bursts as its attack ends (the wisp): DOWN, and no XP.
@export var bursts := false
## The loot table (res://data/loot/<id>.tres) it drops when it dies, empty for nothing.
@export var loot: StringName = &""
## XP a kill pays to every nearby player and damager (M57; Levels). 0: none (dummies).
@export var xp := 0
## Seconds it takes to rise when woken.
@export var rise_time := 3.0
## Extra health per player beyond the first, as a share of `health` (bosses).
@export var per_player := 0.0
## Boss: below half health it winds up this much faster and walks at phase_2_speed.
@export var phase_2_pace := 1.0
@export var phase_2_speed := 0.0
## Boss: the attack that opens a gravity well (empty: none), how long it pulls, how far, how hard.
@export var well_attack: StringName = &""
@export var well_time := 0.0
@export var well_reach := 0.0
@export var well_pull := 0.0


## A realm's boss (always alerted, a phase 2, kills the downed, a bar on the HUD).
func is_boss() -> bool:
	return behavior in [Behavior.BOSS_WARDEN, Behavior.BOSS_JOTUN, Behavior.BOSS_KING]
