class_name PlacesView
extends Node
## What the places to find add to the client's world that Scatter does not (M75): the cold fire
## of every abandoned camp (a ring of stones and ash; its barrels, crates and cauldron are
## Scatter parts, drawn by TerrainView). View only. A child of GameClient.

var world: World

var _built := false


func _process(_delta: float) -> void:
	if _built or world == null or world.world_seed == 0 or DisplayServer.get_name() == "headless":
		return
	if world.arena == null:
		return
	_built = true
	var mesh := Generators.build("cold_fire", 0, Palette.of(Layout.start_realm().id))[0]
	for realm in Layout.realms():
		for site in PoiSite.all(realm, world.world_seed):
			if site.def.id != &"abandoned_camp":
				continue
			var place := world.arena.places.get(Layout.place_at(site.position)) as Node3D
			if place == null:
				continue
			var fire := MeshInstance3D.new()
			fire.mesh = mesh
			fire.position = site.position
			fire.basis = (
				SimPlayer
				. frame(site.direction, SimPlayer._tangent(Vector3.FORWARD, site.direction))
				. rotated(site.direction, site.yaw)
			)
			place.add_child(fire)
