class_name Perk
extends Resource
## One perk (M57): from a tree (a point per level), an item (ItemDef.perks) or a full set
## (SetDef.perks). What it does is attributes (AttributeDef ids, the path rolled items take
## through Stats.of) and a few named flags the sim checks where their effect lives. Files live
## in res://data/perks/, the id is the file name (Perks).

## Flags the sim knows (each has a test): one more enemy passed by every player bolt
## (PlayerBolts), a parried enemy staggers Tuning.parry_stagger_extra seconds longer (SimPlayer).
const FLAGS: Array[StringName] = [&"bolt_pierce", &"parry_stagger_long"]

@export var id: StringName = &""
@export var title := ""
@export_multiline var text := ""
## Perks.TREES member for tree perks, empty for item and set perks.
@export var tree: StringName = &""
## Tree perks that must be taken first (same tree).
@export var needs: Array[StringName] = []
## The character level a tree perk opens at (M60 tier 2: past the first cap, after a boss).
@export var level := 0
## Attribute id to value, summed like an item's.
@export var attributes: Dictionary[StringName, int] = {}
@export var flags: Array[StringName] = []
