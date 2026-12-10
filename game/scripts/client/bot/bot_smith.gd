class_name BotSmith
extends RefCounted
## The bot goal `smith` (M59): while the smithy can raise the main hand and the bag pays for it,
## walk there and upgrade it; then, with a rune in the bag and a free socket on the main hand,
## walk to the workbench and set it. Asks the server through Net.smith like a player's panel
## does (StationPanel's checks), never decides an outcome. BotBrain calls `step` from its idle.

## Seconds between two asks, so a slow answer is not asked twice.
const ASK_EVERY := 3.0

## Sends Net.smith (op, cell, arg); the own inventory copy; the world flags set.
var send: Callable
var bag: Callable
var flags: Callable
var _ask_at := 0.0


static func for_client(client: GameClient) -> BotSmith:
	var work := BotSmith.new()
	work.send = func(op: int, cell: int, arg: int) -> void:
		client.net.smith.rpc_id(1, op, cell, arg)
	work.bag = func() -> Inventory: return client.inventory
	work.flags = func() -> Array[StringName]: return client._world.flags()
	return work


## What to do next as [op, station index, arg], or [] for nothing left.
static func next(inventory: Inventory, set_flags: Array[StringName]) -> Array:
	var main := inventory.at(Inventory.Cell.MAIN)
	if main == null:
		return []
	if Upgrades.upgradable(Items.by_id(main.id)):
		if StationPanel.can_upgrade(main, inventory, set_flags):
			return [Net.SmithOp.UPGRADE, Recipe.STATIONS.find(&"smithy"), 0]
	if main.runes.size() < main.sockets:
		for cell in Inventory.BAG_SIZE:
			var held := inventory.at(cell)
			if held != null and Upgrades.is_rune(Items.by_id(held.id)):
				return [Net.SmithOp.SOCKET, Recipe.STATIONS.find(&"workbench"), cell]
	return []


## One frame: walk to the station of the next piece of work and ask for it there; with nothing
## left, stand by the workbench.
func step(brain: BotBrain, view: BotBrain.Seen, now: float) -> void:
	var work := next(bag.call(), flags.call())
	var station: int = work[1] if not work.is_empty() else Recipe.STATIONS.find(&"workbench")
	var post := Layout.station_post(station)
	if brain._go(view, post[0]) > Recipe.REACH - 1.0:
		return
	brain._wish = Vector3.ZERO
	if not work.is_empty() and now >= _ask_at:
		_ask_at = now + ASK_EVERY
		send.call(work[0], Inventory.Cell.MAIN, work[2])
