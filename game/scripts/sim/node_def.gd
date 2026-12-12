class_name NodeDef
extends Resource
## What a scatter kind gives when it is gathered (M58): the tool that works on it, how strong it
## must be, how many hits it takes and what falls out. Files live in res://data/nodes/<id>.tres
## (ResourceNodes maps Scatter kinds to them).

@export var id: StringName = &""
## What the node is called in the tooltip of what it drops ("trees", "ore veins").
@export var source := ""
## ItemDef.tool that works on it (`axe`, `pickaxe`); a weaker or other tool bounces off.
@export var tool: StringName = &""
@export var tier := 1
## Tool hits at size factor 1.0 (a hit is the item's damage times Stats.gather).
@export var health := 5.0
## Item id to count at size factor 1.0 (rounded, at least 1).
@export var drops: Dictionary[StringName, int] = {}
## World seconds until it stands again; 0 never (ore).
@export var regrow := 0.0
