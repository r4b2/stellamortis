class_name Levels
extends Resource
## Levels and XP (M57): the curve, the cap and every amount but a kill's (EnemyDef.xp), loaded
## once from res://data/levels.tres. Pure: Leveling (net/leveling.gd) decides with it.

const PATH := "res://data/levels.tres"
## A saved level is clamped to this (a hand-edited character file).
const MAX_LEVEL := 100

static var _data: Levels

## XP from level n to n + 1: first * n^power, rounded.
@export var first := 80
@export var power := 1.3
## The level cap: base_cap plus cap_per_flag for every fallen boss (World.flags).
@export var base_cap := 10
@export var cap_per_flag := 10
## A kill pays its full XP to every living player this close to it (and to every damager).
@export var share_radius := 40.0
## Lighting a shrine (a discovery) pays every player in its realm.
@export var shrine_xp := 60
## A respec costs this share of the level's need, from the progress XP (task 3).
@export var respec_share := 0.5
## Meters from the arrival shrine (ShrineSite index 0) within which a respec is allowed.
@export var respec_reach := 12.0


static func data() -> Levels:
	if _data == null:
		_data = load(PATH) as Levels
	return _data


## XP from `level` to the next.
func need(level: int) -> int:
	return roundi(first * pow(maxi(level, 1), power))


## The highest level gaining may reach with this many fallen bosses.
func cap(flags: int) -> int:
	return mini(base_cap + cap_per_flag * flags, MAX_LEVEL)


## Level and progress XP after gaining `amount`: levels are taken while the XP reaches the need;
## at `top` (the cap) the XP stops at the need. A level above the cap is kept.
func gain(level: int, xp: int, amount: int, top: int) -> Vector2i:
	xp += maxi(amount, 0)
	while level < top and xp >= need(level):
		xp -= need(level)
		level += 1
	if level >= top:
		xp = mini(xp, need(level))
	return Vector2i(level, xp)
