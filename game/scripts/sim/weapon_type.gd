class_name WeaponType
extends Resource
## How a kind of weapon fights (M47): its attack chain, block and the clips the view plays. Files
## live in res://data/weapons/, the id is the file name (Combat.WEAPON_TYPES); an item names its
## type in ItemDef.weapon_type. Not `Weapon`: that is SimPlayer.Weapon, the set in use.

## The first light attack (an AttackDef id); the chain follows AttackDef.next. Empty for ranged.
@export var light: StringName = &""
## The heavy attack, empty for ranged types.
@export var heavy: StringName = &""
## M48 moves (AttackDef ids, empty = the type has no such move): the attack started in the air
## (SimPlayer JUMP_ATTACK), the heavy after a block (guard counter) and the weapon skill (SKILL).
@export var jump: StringName = &""
@export var counter: StringName = &""
@export var skill: StringName = &""
## The skill's name in tooltips.
@export var skill_name := ""
## Seconds of holding the heavy to a full charge (0: the heavy does not charge), and the damage
## and flinch multipliers at a full charge.
@export var charge_time := 0.0
@export var charge_damage := 1.0
@export var charge_flinch := 1.0
## Takes both hands: worn in the main hand it empties the off hand, and it blocks without a shield.
@export var two_handed := false
## Draws and shoots bolts (SimPlayer DRAW and SHOOT) instead of swinging.
@export var ranged := false
## Share of a hit a block stops when no shield is in use (two-handed, or the second set).
@export var block_share := 0.8
## A block started this soon (seconds) before a parryable hit parries it.
@export var parry_window := 0.2
## Walk speed scale while attacking (0: only the attack's lunge moves the body).
@export var swing_move := 0.0
## Ranged types: scales on Tuning's draw time and bolt speed, damage and stamina (the crossbow
## is 1 on all).
@export var draw_scale := 1.0
@export var shot_speed := 1.0
@export var shot_damage := 1.0
@export var shot_stamina := 1.0
## M73: seconds after a shot, on top of Tuning.shoot_recover, before the next draw (the
## crossbow's reload), and the shortest draw that shoots: a release before it lets the shot down.
@export var reload := 0.0
@export var min_draw := 0.0
## UAL clips of the view while it is out and while blocking without a shield (a shield is always
## raised with Idle_Shield) or aiming.
@export var idle_clip: StringName = &"Sword_Idle"
@export var block_clip: StringName = &"Sword_Block"
## Seconds into block_clip the view holds while blocking (Sword_Block raises the guard by 0.2 s
## and lowers it after 0.6 s); below 0 the clip loops (the crossbow's aim pose).
@export var block_hold := 0.4
## M49: damage multiplier of a backstab with this type (0: Tuning.backstab).
@export var backstab := 0.0


## Every attack of the type: the light chain in order, then the heavy, then the jump, counter and
## skill with what follows them (AttackDef.next).
func attacks() -> Array[StringName]:
	var ids: Array[StringName] = []
	for first in [light, heavy, jump, counter, skill]:
		var id: StringName = first
		while id != &"" and not ids.has(id):
			ids.append(id)
			id = Combat.attack(id).next
	return ids


## How many light attacks the chain has.
func chain_length() -> int:
	var length := 0
	var id := light
	while id != &"" and length < 16:
		length += 1
		id = Combat.attack(id).next
	return length
