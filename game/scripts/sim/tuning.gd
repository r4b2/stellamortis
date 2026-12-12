class_name Tuning
extends Resource
## Every movement number, loaded once from res://data/tuning.tres (PLAN §4.5: numbers live in
## data, not code).

const PATH := "res://data/tuning.tres"

static var _data: Tuning

@export var walk_speed := 5.0
@export var sprint_speed := 8.0
## m/s² toward the wished horizontal velocity on the ground and in the air.
@export var ground_accel := 40.0
@export var air_accel := 8.0
@export var jump_speed := 6.0
## How fast the body turns toward where it walks, per second (exponential).
@export var turn_rate := 12.0
## Seconds the up vector takes to follow a new gravity direction.
@export var up_turn_time := 0.25

@export_group("Combat")
@export var max_health := 100.0
@export var max_stamina := 100.0
## Per second, once stamina_delay passed since the last spend.
@export var stamina_regen := 35.0
@export var stamina_delay := 0.8
@export var sprint_stamina := 10.0
@export var roll_time := 0.6
## The roll's invulnerable window, seconds from its start.
@export var roll_iframes_start := 0.06
@export var roll_iframes_end := 0.4
@export var roll_speed := 11.5
@export var roll_stamina := 20.0
@export var block_speed := 2.5
## Share of damage a block stops; the rest goes through.
@export var block_reduction := 0.8
## Stamina lost per point of damage blocked; at zero stamina the guard breaks.
@export var block_stamina := 1.0
## Share of an attack's knockback a block lets through.
@export var block_knockback := 0.25
## Damage multiplier with no weapon in the main hand or no crossbow (Loadout.damage_scale).
@export var unarmed_damage := 0.35
## A block never stops more than this share of a hit, whatever a shield adds.
@export var block_cap := 0.95
## A block started this soon before a parryable hit parries it.
@export var parry_window := 0.2
## Seconds a parry staggers longer with the parry_stagger_long perk flag (M57).
@export var parry_stagger_extra := 1.0
@export var guard_break_time := 1.0
## M48: a heavy pressed this long after a blocked (not parried) hit is the type's guard counter.
@export var counter_window := 0.6
## M48: a charging heavy released within this many seconds is the plain heavy; the charge share
## counts from here to WeaponType.charge_time.
@export var charge_tap := 0.2
## M74 (Slam): a jump attack starts falling at slam_push m/s under slam_gravity (m/s²), faster
## under a weaker pull, and strikes at slam_air_time seconds if it has not landed by then.
@export var slam_push := 9.0
@export var slam_gravity := 9.8
@export var slam_air_time := 1.5
## Hit stun when struck unguarded, and the invulnerability after any hit (no double hits).
@export var hurt_time := 0.35
@export var hurt_invulnerable := 0.45
## M52 flask (Flask): a drink heals flask_heal after drink_windup seconds (a hit before that
## wastes nothing), ends after drink_time, walking at drink_move of the walk speed.
@export var flask_heal := 45.0
@export var drink_windup := 0.6
@export var drink_time := 1.2
@export var drink_move := 0.4
## M53 throws (Throws): released throw_windup seconds after the press, the action ends at
## throw_time; the pot leaves at throw_speed m/s toward the crosshair plus throw_lift m/s up (an
## arc under gravity), costs throw_stamina, and bursts where it hits or after bolt_life.
@export var throw_windup := 0.35
@export var throw_time := 0.7
@export var throw_speed := 16.0
@export var throw_lift := 3.0
@export var throw_stamina := 10.0
## M56 downed (Downed): at zero health with a standing ally within downed_ally_range metres a
## player goes down for downed_time seconds (times revive_shrink per revive since the last
## respawn or rest, never under revive_floor of it), crawling at downed_move of the walk speed.
## An ally holding the use key within revive_range for revive_time lifts it with revive_health
## of its max health and revive_grace seconds in which enemy hits pass.
@export var downed_ally_range := 40.0
@export var downed_time := 30.0
@export var downed_move := 0.25
@export var revive_range := 2.0
@export var revive_time := 4.0
@export var revive_health := 0.35
@export var revive_grace := 2.0
@export var revive_shrink := 0.8
@export var revive_floor := 0.4
## M49 sneak: walking speed crouched (no sprint), the share of an enemy's hearing a crouched or a
## sprinting move makes, and the speed under which a player makes no sound.
@export var crouch_speed := 2.2
@export var crouch_noise := 0.5
@export var sprint_noise := 2.0
@export var quiet_speed := 0.5
## M73: seconds a hit keeps a mob provoked (Mob.provoked: Enemy.quiet_time below it): it hunts the
## nearest player within twice its leash and does not calm down.
@export var hit_chase := 5.0
## M60 wading (Mire): the walk scale in water `wade_depth` m deep or deeper (shallower slows
## less, linearly).
@export var wade_slow := 0.6
@export var wade_depth := 0.8
## M61 slag (Mire.catch): fire damage per second to whoever stands in it, and burn buildup per
## second (Status.Kind.BURN; a meter is full at 1000).
@export var slag_dps := 12.0
@export var slag_burn := 300.0
## M49 backstab: a melee hit within this arc (degrees) of an unaware enemy's back deals this
## many times (WeaponType.backstab for the daggers) and empties its poise.
@export var backstab := 2.0
@export var backstab_arc := 120.0
## M49: seconds of an enemy hit's flinch the player's poise ignores per point of armor
## (Loadout.poise): hits whose flinch is under it do not stagger.
@export var armor_poise := 0.04
## Seconds a pressed action waits for the current one to allow it.
@export var input_buffer := 0.3
@export var death_time := 3.0

@export_group("Equip load")
## The worn load (Loadout.equip_load) at which the player cannot roll any more.
@export var equip_load_max := 25.0
## Load shares of the max below which the player is LIGHT and MEDIUM; below 1.0 is HEAVY.
@export var load_light_ratio := 0.4
@export var load_medium_ratio := 0.7
## Scale factors on the LIGHT numbers above, one entry per Loadout.Burden (LIGHT is 1.0). The
## OVERLOADED roll entries are never used (there is no roll). Read them through SimPlayer's
## static helpers only.
@export var roll_time_scale := PackedFloat32Array([1.0, 1.15, 1.4, 1.0])
@export var roll_speed_scale := PackedFloat32Array([1.0, 0.9, 0.7, 1.0])
@export var roll_stamina_scale := PackedFloat32Array([1.0, 1.2, 1.6, 1.0])
## On the start and end of the invulnerable window.
@export var roll_iframe_scale := PackedFloat32Array([1.0, 0.9, 0.7, 1.0])
@export var regen_scale := PackedFloat32Array([1.0, 0.85, 0.6, 0.4])
## On stamina_delay: the longer recovery.
@export var delay_scale := PackedFloat32Array([1.0, 1.0, 1.4, 1.6])
## On walk and sprint speed.
@export var move_scale := PackedFloat32Array([1.0, 0.95, 0.9, 0.75])

@export_group("Crossbow")
## Seconds to a full draw; charge scales bolt speed, damage and stamina.
@export var draw_time := 0.9
@export var bolt_speed_min := 22.0
@export var bolt_speed_max := 55.0
@export var bolt_damage_min := 10.0
@export var bolt_damage_max := 38.0
@export var bolt_stamina_min := 6.0
@export var bolt_stamina_max := 18.0
@export var shoot_recover := 0.3
@export var bolt_knockback := 4.0
@export var bolt_flinch := 0.15
## M49: share of a bolt's damage that drains an enemy's poise.
@export var bolt_poise := 0.5
@export var bolt_life := 3.0
## Walk speed while aiming or drawing.
@export var aim_speed := 3.0

## Seconds of a gravity well's pull that become drift toward it (PLAN §4.6).
@export var well_drag := 0.4

@export_group("Daylight")
## Seconds of one day and night (Daylight).
@export var day_length := 1800.0
## Share of the day that is night, centered on midnight.
@export var night_share := 0.3333
## Hours of dawn and of dusk each, between night and day.
@export var twilight_hours := 1.5
## Hour of the day at world second 0 (a new world starts in the morning).
@export var day_start_hour := 8.0

@export_group("Weather")
## Seconds of one weather spell (Weather.at).
@export var weather_spell := 600.0
## Share of a spell at each end over which its weather fades in and out.
@export var weather_fade := 0.2
## The weakest peak strength a spell may draw (the strongest is 1).
@export var weather_peak_min := 0.5
## Wind with no weather, 0 to 1.
@export var calm_wind := 0.15
## Wind of each weather kind at full strength; kinds not listed keep calm_wind.
@export var weather_wind: Dictionary[StringName, float] = {}

@export_group("Loot")
## Attributes an item of each rarity rolls (M51): common, uncommon, rare, epic. Legendaries carry
## their own (ItemDef.attributes).
@export var rarity_attributes := PackedInt32Array([0, 1, 2, 3])
## Share of max health under which a last stand attribute (Stats.last_stand) adds its damage.
@export var last_stand_health := 0.3

@export_group("Upgrades")
## M59 (Upgrades): the highest upgrade level, and the levels each station level allows (a
## station's level is 1 plus the boss flags set, until stations are built in M67).
@export var upgrade_max := 4
@export var upgrade_per_station := 2
## Per upgrade level: percent more damage of a weapon's set, the share of an armor piece's
## defense added to the armor total, and the block share a shield adds.
@export var upgrade_damage := 6
@export var upgrade_armor := 0.2
@export var upgrade_block := 0.02
## Sockets an instance rolls, the least and the most by rarity (common to legendary).
@export var socket_low := PackedInt32Array([0, 0, 0, 1, 2])
@export var socket_high := PackedInt32Array([1, 1, 2, 2, 2])
## The station level a reroll needs, and what it takes from the bag.
@export var reroll_station_level := 2
@export var reroll_cost: Dictionary[StringName, int] = {&"rune_dust": 3, &"iron_scrap": 2}
## Salvage: the share of an item's materials given back (rounded down, at least one of each)
## and the rune dust each socketed rune leaves.
@export var salvage_share := 0.5
@export var salvage_dust := 2

@export_group("Status")
## M50 (Status): meters run from 0 to Status.FULL; points decay per tick while no effect runs.
@export var status_decay := 1
## Seconds between the ticks of damage over time (burn, poison).
@export var status_period := 0.5
## Bleed: a burst of this share of max health at the trigger, never more than bleed_cap; it shows
## (views, bots) for bleed_time seconds.
@export var bleed_share := 0.3
@export var bleed_cap := 150.0
@export var bleed_time := 1.0
## Burn: burn_damage every status_period for burn_time seconds.
@export var burn_time := 6.0
@export var burn_damage := 3.0
## Frostbite: for frost_time seconds, walking and stamina regain scale by frost_move and
## frost_regen, damage taken by frost_taken.
@export var frost_time := 8.0
@export var frost_move := 0.65
@export var frost_regen := 0.5
@export var frost_taken := 1.2
## Poison: poison_damage every status_period for poison_time seconds.
@export var poison_time := 20.0
@export var poison_damage := 1.0

@export_group("Building")
## M67: pieces a world may hold (join snapshot, collision and frame cost; a first guess).
@export var piece_budget := 2000
## Meters from a player's feet to a piece's origin it may place or take down.
@export var build_reach := 8.0


static func data() -> Tuning:
	if _data == null:
		_data = load(PATH) as Tuning
	return _data
