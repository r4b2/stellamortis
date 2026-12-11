class_name Crafting
extends Node
## Crafting at the stations by the arrival (M58). Server only and outside rollback, like
## Inventories: a client asks (Net.craft), this checks reach, the world flag and the materials,
## takes the inputs from the bag and puts the output in, and Inventories' `changed` carries the
## cells to the client. Nearby chests as a source wait for storage chests (M68).

signal notice(peer_id: int, text: String)
## A recipe was made (tests and the event log).
signal crafted(peer_id: int, recipe_id: StringName)

## Meters of reach the server allows over Recipe.REACH (the client's view of its body lags).
const REACH_SLACK := 1.0

var world: World
var inventories: Inventories
## Rolls the sockets of crafted gear (M59).
var rng := RandomNumberGenerator.new()


## A peer makes a recipe once: false (with a notice) when it is not in reach, the flag is not
## set, materials are missing or the bag cannot take the output.
func craft(peer_id: int, recipe_id: StringName) -> bool:
	var recipe := Recipe.by_id(recipe_id)
	var player := world.player(peer_id)
	var inv := inventories.inventory(peer_id)
	if recipe == null or player == null or inv == null or Downed.fallen(player):
		return false
	if not in_reach(player, recipe.station):
		return false
	if recipe.needs_flag != &"" and not world.flags().has(recipe.needs_flag):
		notice.emit(peer_id, "Not yet: the realm's lord still stands")
		return false
	if not recipe.missing(inv).is_empty():
		notice.emit(peer_id, "Missing materials")
		return false
	var before := inv.cell_dict()
	for item: StringName in recipe.inputs:
		inv.take(item, recipe.inputs[item])
	# M59: crafted gear rolls its sockets like loot of its rarity.
	var made := Inventory.Stack.new(recipe.output, recipe.count)
	made.sockets = Upgrades.roll_sockets(Items.by_id(recipe.output), made.rarity, rng)
	if inv.add_stack(made) > 0:
		var undo := {}
		for cell: int in inv.changes_since(before):
			undo[cell] = before.get(cell, {})
		inv.apply_cells(undo)
		notice.emit(peer_id, "Bag full")
		return false
	inventories.changed.emit(peer_id, inv.changes_since(before))
	notice.emit(peer_id, "Made %s" % Items.by_id(recipe.output).title)
	crafted.emit(peer_id, recipe_id)
	if EventLog.server:
		EventLog.emit_now("craft", {"peer": peer_id, "recipe": String(recipe_id)})
	return true


## Whether a player stands within reach of a station (Recipe.STATIONS member), with the slack:
## the one by the arrival or a built one (M67).
static func in_reach(player: SimPlayer, station: StringName) -> bool:
	var post := Layout.station_post(Recipe.STATIONS.find(station))
	if player.global_position.distance_to(post[0]) <= Recipe.REACH + REACH_SLACK:
		return true
	return Building.station_near(player, player.global_position, station, REACH_SLACK)
