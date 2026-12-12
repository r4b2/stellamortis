class_name CraftingView
extends Node
## The stations on the client (M58): the E prompt in reach of the workbench or the smithy (the
## arrival's or a built one, M67) and their panel (Hud.station, StationPanel), kept on the
## inventory the server last confirmed.
## GameClient asks `use` on E; the panel sends Net.craft and Net.smith (M59), whose work sounds
## here when the server says it was done.

## The sound of each Net.SmithOp.
const SOUNDS: Array[StringName] = [&"upgrade", &"socket", &"salvage", &"salvage", &"upgrade"]

var client: GameClient
## The prompt for the station in reach, "" for none (GameClient shows it).
var prompt := ""
var _labels: StationLabels


func _ready() -> void:
	var panel := client._hud.station
	panel.net = client.net
	panel.closed.connect(client._grab)
	client.inventory_updated.connect(func() -> void: panel.show_for(client.inventory))
	client.net.smithed_received.connect(_smithed)
	var labels := StationLabels.new()
	labels.camera = client._rig.camera
	labels.me = client.me
	labels.world = client._world
	client._hud.add_child(labels)
	_labels = labels


func _process(_delta: float) -> void:
	var at := (
		station_near(client.me.global_position, client._world.building) if client.me != null else -1
	)
	_labels.me = client.me if is_instance_valid(client.me) else null
	var open := client._hud.station.visible
	prompt = "E  the %s" % Recipe.STATIONS[at] if at >= 0 and not open else ""


## E: opens the panel of the station in reach; false when none is.
func use() -> bool:
	var at := (
		station_near(client.me.global_position, client._world.building) if client.me != null else -1
	)
	if at < 0:
		return false
	var panel := client._hud.station
	panel.flags = client._world.flags()
	panel.show_for(client.inventory)
	panel.open(Recipe.STATIONS[at])
	return true


## The station (Recipe.STATIONS index) a point is within Recipe.REACH of, -1 for none: the posts
## by the arrival, then the stations built (M67) that `building` knows.
static func station_near(at: Vector3, building: Building = null) -> int:
	for i in Recipe.STATIONS.size():
		if at.distance_to(Layout.station_post(i)[0]) <= Recipe.REACH:
			return i
		if building != null and building.station_at(at, Recipe.STATIONS[i], Recipe.REACH) > 0:
			return i
	return -1


## M73: every station worth pointing at, [feet, Recipe.STATIONS member] (the arrival's posts, then
## the built ones within `range` of `at`).
static func stations(building: Building, at: Vector3, range_m := 120.0) -> Array:
	var out := []
	for i in Recipe.STATIONS.size():
		out.append([Layout.station_post(i)[0], Recipe.STATIONS[i]])
	if building != null:
		for id: int in building.pieces.entries:
			var entry: Pieces.Entry = building.pieces.at(id)
			var use := entry.piece().use
			if Recipe.STATIONS.has(use) and entry.transform.origin.distance_to(at) <= range_m:
				out.append([entry.transform.origin, use])
	return out


func _smithed(op: int, _cell: int) -> void:
	if op >= 0 and op < SOUNDS.size():
		Sounds.ui(self, SOUNDS[op])
