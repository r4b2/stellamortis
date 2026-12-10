class_name CraftingView
extends Node
## The stations on the client (M58): the E prompt in reach of the workbench or the smithy and
## their panel (Hud.station, StationPanel), kept on the inventory the server last confirmed.
## GameClient asks `use` on E; the panel sends Net.craft and Net.smith (M59), whose work sounds
## here when the server says it was done.

## The sound of each Net.SmithOp.
const SOUNDS: Array[StringName] = [&"upgrade", &"socket", &"salvage", &"salvage", &"upgrade"]

var client: GameClient
## The prompt for the station in reach, "" for none (GameClient shows it).
var prompt := ""


func _ready() -> void:
	var panel := client._hud.station
	panel.net = client.net
	panel.closed.connect(client._grab)
	client.inventory_updated.connect(func() -> void: panel.show_for(client.inventory))
	client.net.smithed_received.connect(_smithed)


func _process(_delta: float) -> void:
	var at := station_near(client.me.global_position) if client.me != null else -1
	var open := client._hud.station.visible
	prompt = "E  the %s" % Recipe.STATIONS[at] if at >= 0 and not open else ""


## E: opens the panel of the station in reach; false when none is.
func use() -> bool:
	var at := station_near(client.me.global_position) if client.me != null else -1
	if at < 0:
		return false
	var panel := client._hud.station
	panel.flags = client._world.flags()
	panel.show_for(client.inventory)
	panel.open(Recipe.STATIONS[at])
	return true


## The station (Recipe.STATIONS index) a point is within Recipe.REACH of, -1 for none.
static func station_near(at: Vector3) -> int:
	for i in Recipe.STATIONS.size():
		if at.distance_to(Layout.station_post(i)[0]) <= Recipe.REACH:
			return i
	return -1


func _smithed(op: int, _cell: int) -> void:
	if op >= 0 and op < SOUNDS.size():
		Sounds.ui(self, SOUNDS[op])
