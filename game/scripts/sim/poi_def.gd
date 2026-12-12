class_name PoiDef
extends Resource
## One kind of place to find (M75): how many a realm has, how much ground it keeps and the solid
## parts it stands (Scatter kinds, in the place's own frame). Files live in
## res://data/pois/<id>.tres; PoiSite.IDS is the order they are drawn in.

@export var id: StringName = &""
## Places of this kind per realm id (a realm not named has none).
@export var count: Dictionary[String, int] = {}
## Meters: no random scatter stands within this (plus its own body) of the center, and the ground
## is probed for flatness and water out to here.
@export var radius := 6.0
## Flatness: the probed heights differ by at most this many meters.
@export var max_spread := 1.5
## Solid parts: {"kind": Scatter.Kind name in lower case, "at": Vector2(meters right, meters
## ahead) of the center, "yaw": degrees, "size": the point's size roll (0.4 = as made)}.
@export var parts: Array[Dictionary] = []
## Chance (0 to 1) that a place of this kind holds a camp of its own (Spawner.place_camps).
@export var camp_chance := 0.0
## The loot table (res://data/loot/<id>.tres) of the chest a place of this kind holds, "" for none,
## and where it stands in the place's frame (meters right, meters ahead of the center).
@export var chest: StringName = &""
@export var chest_at := Vector2.ZERO
