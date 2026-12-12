class_name AnimalDef
extends Resource
## One kind of wild animal (M76): where its herds live, how it moves and flees, what a kill
## drops. Files live in res://data/animals/<id>.tres; Herd.IDS is the order herds are drawn in and
## the kind byte on the wire. M70 adds feed, products and breeding here.

@export var id: StringName = &""
@export var title := ""
## Herds of this kind per realm id (a realm not named has none).
@export var herds: Dictionary[String, int] = {}
@export var herd_min := 2
@export var herd_max := 4
## Meters: members stand this far around the herd's center when it wakes.
@export var spread := 8.0
## Meters: wander targets lie this far around the herd's center.
@export var roam := 30.0
## Meters per second walking and fleeing.
@export var speed := 1.2
@export var run_speed := 8.0
## The run is this much faster while the animal is hurt.
@export var hit_speed := 1.25
@export var health := 40.0
## Meters: a standing player this close scares it (a crouched one at half).
@export var flee_radius := 25.0
## Seconds it keeps fleeing after the last scare.
@export var calm_time := 6.0
## Meters: the body sphere (collision with the world, and what swings and bolts must reach).
@export var radius := 0.4
## Meters of water it walks into (slag never).
@export var max_depth := 0.0
## Item id -> Vector2i(min, max) dropped by a kill.
@export var drops: Dictionary[StringName, Vector2i] = {}
## World seconds before a herd's lost member is back.
@export var regrow := 900.0
