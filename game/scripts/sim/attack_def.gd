class_name AttackDef
extends Resource
## One melee attack (PLAN §4.5), for players and enemies. Times are in seconds and become
## network ticks through Combat.ticks. Files live in res://data/attacks/, the id is the file name.

## Telegraph before the hit: the attacker is committed and can't turn.
@export var windup := 0.3
## The hit window: targets in reach and arc during it get hit (once per swing).
@export var active := 0.12
@export var recover := 0.3
@export var damage := 20.0
## Damage type (Combat.DamageType) to its share of `damage`; shares sum to 1. Empty: all slash for
## swings, all pierce for bolts. A weapon's ItemDef.damage_types replaces it.
@export var types: Dictionary[int, float] = {}
## Status buildup (M50): Status.Kind to points per hit (a meter is full at Status.FULL, 1000).
@export var buildup: Dictionary[int, float] = {}
@export var stamina := 12.0
@export var reach := 2.3
@export var arc_degrees := 110.0
## Forward speed during windup and active, m/s (a step into the swing).
@export var lunge := 2.0
## Whether a well-timed block (parry) can stagger the attacker.
@export var parryable := true
## Enemies: it leaps up to this many metres (along the ground) toward where its target stood when
## the attack began, landing the hit area as the windup ends; 0 = no leap.
@export var leap := 0.0
## Players: next attack in the combo when attack is pressed again during recover. Enemies: the
## attack (an id in the kind's attacks) that follows the strike at once, without recovery. Empty
## ends it.
@export var next: StringName = &""
## Where the hit area is centered, metres ahead of the attacker's center (a slam lands in front),
## and how many bolts the strike fires instead of hitting (0: melee).
@export var offset := 0.0
@export var bolts := 0
## Bolts: fan width in degrees and speed in m/s.
@export var spread_degrees := 0.0
@export var bolt_speed := 16.0
## M60. Shots: seconds a lobbed shot flies on a high arc that comes down on the target's feet (0:
## a flat bolt at bolt_speed).
@export var lob := 0.0
## M60: an area it leaves on the ground for area_time seconds (0: none), a shot where it lands, a
## melee attack at its hit area's center as the strike begins. Players inside (feet within
## area_radius) walk at area_slow and take area_dps (of its types) per second. A wave (area_wave
## m/s) is a ring spreading from there instead, area_radius wide, that hits only walkers on the
## ground (jump it). Enemies need EnemyDef.area_slots.
@export var area_time := 0.0
@export var area_radius := 0.0
@export var area_slow := 1.0
@export var area_dps := 0.0
@export var area_wave := 0.0
## M61: status buildup per second (Status.Kind to points) to whoever stands in its area.
@export var area_buildup: Dictionary[int, float] = {}
## Speed (m/s, along the ground) the target is pushed away from the attacker, and for how long
## (seconds) a hit enemy flinches. A swing in progress is only interrupted by a flinch at least as
## long as its poise (Enemy.poise). Players hit by enemies take the knockback (a quarter if
## blocked); their stagger length is Tuning.hurt_time.
@export var knockback := 0.0
@export var flinch := 0.0
## Players (M49): poise points a hit drains from an enemy (0: its `damage`), and whether it is a
## critical (EnemyDef.critical) on a broken enemy: heavies, counters, the daggers' lights. Enemy
## attacks stagger a player only with a `flinch` at least the player's poise (Loadout.poise).
@export var poise_damage := 0.0
@export var criticals := false
## Players (M48). Seconds of recovery after a jump attack lands.
@export var landing := 0.0
## Players' jump attacks (M74, Slam): the circle on the ground the landing hits, its radius and
## how far ahead of the feet its center lies (metres).
@export var slam_radius := 0.0
@export var slam_offset := 0.0
## Skills: seconds before the skill can be used again.
@export var cooldown := 0.0
## Hits taken during its windup and active window neither stagger nor interrupt it.
@export var stance := false
## The body passes through enemies during its windup and active window (a step through them).
@export var through := false
## Shots: how many enemies a bolt passes through before the next one ends it.
@export var pierce := 0
## Throws (M53, Throws.burst): the radius in metres every enemy in takes the hit; a `lure` hurts
## no one and turns the unaware ones in it toward the point instead (the noise stone).
@export var burst := 0.0
@export var lure := false
## Animation of the model that uses it (EnemyView, PlayerView), stretched to windup + active +
## recover.
@export var animation: StringName = &"Sword_Regular_A"


## Hits in an area (reach and arc) during its active window.
func melee() -> bool:
	return bolts == 0 and reach > 0.0


## Type to share of its damage: `types`, or the default of a swing or a shot.
func shares() -> Dictionary[int, float]:
	if not types.is_empty():
		return types
	var type := Combat.DamageType.PIERCE if bolts > 0 else Combat.DamageType.SLASH
	var all: Dictionary[int, float] = {type: 1.0}
	return all


## How far from the attacker a target may stand for it to be worth starting this attack as a
## gap closer: a leap's distance, or a slam's centre ahead plus its reach.
func gap_range() -> float:
	return leap if leap > 0.0 else offset + reach


## Poise points a player's hit drains (M49).
func poise_hit() -> float:
	return poise_damage if poise_damage > 0.0 else damage


func windup_ticks() -> int:
	return Combat.ticks(windup)


func active_end_ticks() -> int:
	return Combat.ticks(windup + active)


func total_ticks() -> int:
	return Combat.ticks(windup + active + recover)
