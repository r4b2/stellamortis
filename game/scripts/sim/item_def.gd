class_name ItemDef
extends Resource
## One kind of item (M23). Files live in res://data/items/, the id is the file name; Items.ids
## numbers them for the rolled back state.

## Append only (saves and Inventory.sort read it); RUNE (M59) goes into sockets.
enum Kind {
	WEAPON,
	SHIELD,
	RANGED,
	ARMOR,
	TRINKET,
	MATERIAL,
	BOLT,
	CONSUMABLE,
	FLASK,
	THROWABLE,
	RUNE,
}
## The gear slot an item goes to (NONE: bag only).
enum Slot { NONE, MAIN, OFF, RANGED, HELM, CHEST, LEGS, CAPE, TRINKET, BOLTS, FLASK }

## Rarity colors, the one place color is spent on loot (M51, docs/STYLE.md): bone, green, teal,
## violet, rose. The same in every realm; each stays clear of the meaning colors (ember, gate
## blue, gold: tests/rarity_test.gd checks the hues).
const RARITY_COLORS: Array[Color] = [
	Color(0.86, 0.84, 0.78),
	Color(0.4, 0.78, 0.35),
	Color(0.2, 0.78, 0.78),
	Color(0.66, 0.4, 0.95),
	Color(0.95, 0.3, 0.55),
]

@export var id: StringName = &""
@export var title := ""
@export var kind := Kind.MATERIAL
@export var slot := Slot.NONE
## Most items in one stack.
@export var stack := 1
## 0 common (bone), 1 green, 2 teal, 3 violet, 4 rose. Since M51 the least rarity an instance
## rolls (Inventory.Stack.rarity); 4 is a legendary with fixed attributes.
@export_range(0, 4) var rarity := 0
@export var weight := 0.1
## Weapons and crossbows: multiplier on the attack's damage (1.0 is the starting kit).
@export var damage := 1.0
## Armor: flat damage removed from each hit. Shield: extra share of a hit a block stops.
@export var defense := 0.0
## Weapons and crossbows: damage type (Combat.DamageType) to share, replacing the attack's types
## when set (a fire sword {SLASH: 0.7, FIRE: 0.3}). Worn gear: flat damage off hits of a type, on
## top of `defense` (which is off every type).
@export var damage_types: Dictionary[int, float] = {}
@export var resist: Dictionary[int, float] = {}
## Weapons and crossbows (M50): Status.Kind to buildup points added to each hit (bolts too).
## Worn gear: Status.Kind to the share of buildup it stops (Stats.status_resist).
@export var buildup: Dictionary[int, float] = {}
@export var status_resist: Dictionary[int, float] = {}
@export var stamina := 0.0
## Consumables: health restored, and the statuses (Status.Kind) it ends (M53 cures).
@export var heal := 0.0
@export var cures: Array[int] = []
## Bolts (M53 ammunition): seconds added to the bolt's flinch (Tuning.bolt_flinch).
@export var flinch := 0.0
## Flasks (M52): the charges a rest fills (SimPlayer.flask_max while worn).
@export var charges := 0
## Throwables (M53): the AttackDef id of its burst (damage, types, buildup, AttackDef.burst).
@export var throw_attack: StringName = &""
@export var icon: Texture2D
## The generator id of its look (`Generators`: sword, axe, round_shield, helm, ...), empty for
## items with no model, and the generator's params (sizes, material roles, wear).
@export var look: StringName = &""
@export var look_params: Dictionary = {}
## Weapons, crossbows and bows: the WeaponType id (data/weapons/); empty is `sword` for the main
## hand and `crossbow` for the ranged slot (Combat.weapon_type).
@export var weapon_type: StringName = &""
## The CharacterModel.show_prop name of a hand item.
@export var prop: StringName = &""
## M51: a legendary's fixed attributes (Attributes id to value); other items roll theirs.
@export var attributes: Dictionary[StringName, int] = {}
## M57: perks it grants while worn (Perks ids), and the gear set it belongs to (SetDef id).
@export var perks: Array[StringName] = []
@export var set_id: StringName = &""
## M58: a tool's kind (NodeDef.tool: `axe`, `pickaxe`; empty for no tool) and its tier.
@export var tool: StringName = &""
@export var tool_tier := 0
## M59: the materials of the first upgrade level at the smithy (level n + 1 costs n + 1 times
## it); empty: it cannot be upgraded (Upgrades).
@export var upgrade: Dictionary[StringName, int] = {}
## M59, runes: the attributes it adds in the socket of a weapon or ranged weapon, and of armor
## or a shield (Upgrades.rune_effect).
@export var rune_weapon: Dictionary[StringName, int] = {}
@export var rune_armor: Dictionary[StringName, int] = {}


## Whether instances of this item roll a rarity and attributes (M51): gear that does not stack,
## below legendary. Everything else is its def's rarity with no attributes.
func rolls() -> bool:
	return stack == 1 and kind <= Kind.TRINKET and rarity < 4
