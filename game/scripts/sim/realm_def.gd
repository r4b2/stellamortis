class_name RealmDef
extends Resource
## A generated round realm (M20): where it floats, how big, how it pulls, and the numbers that
## shape its ground (Terrain). Data in res://data/realms/*.tres, listed by Layout.realms().

## Gravity reaches this far above the surface.
const GRAVITY_REACH := 300.0
## M60: dry_rise holds out to DRY_RADIUS meters from the arrival and fades over DRY_BLEND more.
const DRY_RADIUS := 45.0
const DRY_BLEND := 40.0

@export var id := ""
## The name players read (gates, the map).
@export var title := ""
@export var center := Vector3.ZERO
## Radius of the sea-level sphere, meters.
@export var radius := 1000.0
## m/s² toward the center.
@export var gravity := 9.8
## Mixed into the world seed so realms differ under one seed.
@export var seed_salt := 0
@export var biome := ""
## Where players arrive: a direction from the center.
@export var arrival := Vector3.UP
## The fixed point on the realm that north points to: a unit direction from the center. Not the
## arrival (the image's pole is +Y, where players start, so a north taken from it is undefined
## there). See Layout.north.
@export var north_pole := Vector3.BACK
## Weather kinds (Weather.KINDS) and their weights; one is drawn per spell (Weather.at). Empty
## is always clear.
@export var weather: Dictionary[StringName, float] = {}
## The world flag (World.flags) set when the realm's boss falls.
@export var boss_flag: StringName = &""
## Water (M45) stands where the ground is lower than this, meters from the sea-level radius
## (Terrain.Field.water_line keeps the arrival and the boss disc dry). The default is below any
## ground: no water.
@export var water_level := -1000.0
## M60 (off at 0): the ground never lies deeper than this under water_level (no pools to drown
## in; swimming is not planned, decided 2026-12-11: every realm with water sets it, M73), the
## arrival's ground stands at least dry_rise over it out to DRY_RADIUS, and the boss disc at
## least boss_island over it (an island).
@export var water_floor := 0.0
@export var dry_rise := 0.0
@export var boss_island := 0.0
## M61: the liquid under water_level is slag, not water: it glows and burns whoever stands in it
## (Mire.catch, Tuning.slag_dps and slag_burn) instead of only slowing the walk.
@export var slag := false
## M61: stamina a roll costs here, times the usual (Mire.roll_scale; heavy ground costs more).
@export var roll_cost := 1.0
## How its boss is named ("Facing the Warden").
@export var boss_title := "the Warden"
## The enemy kind of its boss (Combat.ENEMY_KINDS), raised by its Encounter.
@export var boss_kind: StringName = &"warden"
## Ground shape, meters: low rolling moor, broad hills, a few ridges where the mask is high.
@export var moor_height := 3.0
@export var moor_wavelength := 120.0
@export var hill_height := 22.0
@export var hill_wavelength := 350.0
@export var ridge_height := 45.0
@export var ridge_wavelength := 260.0
## Wavelength of the noise that decides where ridges stand.
@export var ridge_mask_wavelength := 900.0


func reach() -> float:
	return radius + GRAVITY_REACH
