class_name Smithing
extends Node
## Work on one item at the stations (M59), server only and outside rollback like Crafting: the
## smithy upgrades, salvages and rerolls, the workbench sets and removes runes. A client asks
## (Net.smith), this checks reach, the item, the station's level and the materials, changes the
## instance in place and Inventories.edited restats the player and sends the cells; the owner
## also hears Net.smithed for its sound.

signal notice(peer_id: int, text: String)
## A piece of work was done (Net.SmithOp; tests, the owner's sound and the event log).
signal smithed(peer_id: int, op: int, cell: int)

const EVENTS: Array[String] = ["upgrade", "socket", "unsocket", "salvage", "reroll"]

var world: World
var inventories: Inventories
## Rerolls (seeded in tests).
var rng := RandomNumberGenerator.new()


## One piece of work on the item in `cell`; `arg` is the rune's bag cell (SOCKET), the socket
## (UNSOCKET) or the Attributes.IDS index replaced (REROLL). False, changing nothing, when it
## cannot be done (with a notice when the player should know why).
func smith(peer_id: int, op: int, cell: int, arg: int) -> bool:
	var player := world.player(peer_id)
	var inv := inventories.inventory(peer_id)
	if player == null or inv == null or Downed.fallen(player) or inv.at(cell) == null:
		return false
	var at_bench := op == Net.SmithOp.SOCKET or op == Net.SmithOp.UNSOCKET
	if not Crafting.in_reach(player, &"workbench" if at_bench else &"smithy"):
		return false
	var before := inv.cell_dict()
	var done := false
	match op:
		Net.SmithOp.UPGRADE:
			done = _upgrade(peer_id, inv, cell)
		Net.SmithOp.SOCKET:
			done = _socket(peer_id, inv, cell, arg)
		Net.SmithOp.UNSOCKET:
			done = _unsocket(peer_id, inv, cell, arg)
		Net.SmithOp.SALVAGE:
			done = _salvage(peer_id, inv, cell, before)
		Net.SmithOp.REROLL:
			done = _reroll(peer_id, inv, cell, arg)
	if not done:
		return false
	inventories.edited(peer_id, before)
	smithed.emit(peer_id, op, cell)
	if EventLog.server:
		EventLog.emit_now(EVENTS[op], {"peer": peer_id, "cell": cell})
	return true


func _upgrade(peer_id: int, inv: Inventory, cell: int) -> bool:
	var stack := inv.at(cell)
	var def := Items.by_id(stack.id)
	if not Upgrades.upgradable(def):
		notice.emit(peer_id, "%s cannot be upgraded" % def.title)
		return false
	var flags := world.flags()
	if stack.level >= Upgrades.cap(flags):
		var most := stack.level >= Tuning.data().upgrade_max
		notice.emit(peer_id, "As good as it gets" if most else "The forge can do no more yet")
		return false
	if not _pay(peer_id, inv, Upgrades.cost(def, stack.level)):
		return false
	stack.level += 1
	notice.emit(peer_id, "%s +%d" % [def.title, stack.level])
	return true


func _socket(peer_id: int, inv: Inventory, cell: int, rune_cell: int) -> bool:
	var stack := inv.at(cell)
	var rune := inv.at(rune_cell) if not Inventory.is_gear(rune_cell) else null
	if rune == null or not Upgrades.is_rune(Items.by_id(rune.id)):
		return false
	if stack.runes.size() >= stack.sockets:
		notice.emit(peer_id, "No free socket")
		return false
	inv.drop(rune_cell, 1)
	stack.runes.append(rune.id)
	notice.emit(peer_id, "%s set" % Items.by_id(rune.id).title)
	return true


## Out of its socket: whole into the bag with the chisel (a full bag refuses), else it crumbles.
func _unsocket(peer_id: int, inv: Inventory, cell: int, socket: int) -> bool:
	var stack := inv.at(cell)
	if socket < 0 or socket >= stack.runes.size():
		return false
	var rune := stack.runes[socket]
	if inv.count_of(Upgrades.CHISEL) > 0:
		if inv.add(rune, 1) > 0:
			notice.emit(peer_id, "Bag full")
			return false
		notice.emit(peer_id, "%s comes out whole" % Items.by_id(rune).title)
	else:
		notice.emit(peer_id, "%s crumbles" % Items.by_id(rune).title)
	stack.runes.remove_at(socket)
	return true


## A bag item breaks into Upgrades.salvage; all of it fits or nothing happens.
func _salvage(peer_id: int, inv: Inventory, cell: int, before: Dictionary) -> bool:
	var stack := inv.at(cell)
	var def := Items.by_id(stack.id)
	if Inventory.is_gear(cell) or not (Upgrades.upgradable(def) or Upgrades.socketable(def)):
		return false
	var parts := Upgrades.salvage(stack)
	inv.cells[cell] = null
	for item: StringName in parts:
		if inv.add(item, parts[item]) > 0:
			var undo := {}
			for changed: int in inv.changes_since(before):
				undo[changed] = before.get(changed, {})
			inv.apply_cells(undo)
			notice.emit(peer_id, "Bag full")
			return false
	notice.emit(peer_id, "%s broken down" % def.title)
	return true


func _reroll(peer_id: int, inv: Inventory, cell: int, attribute: int) -> bool:
	var stack := inv.at(cell)
	var def := Items.by_id(stack.id)
	var t := Tuning.data()
	if attribute < 0 or attribute >= Attributes.IDS.size() or not def.rolls():
		return false
	var id := Attributes.IDS[attribute]
	if not stack.attrs.has(id):
		return false
	if Upgrades.station_level(world.flags()) < t.reroll_station_level:
		notice.emit(peer_id, "Not yet: the realm's lord still stands")
		return false
	if not _pay(peer_id, inv, t.reroll_cost):
		return false
	stack.attrs = Attributes.reroll(def, stack.rarity, stack.attrs, id, rng)
	notice.emit(peer_id, "%s reforged" % def.title)
	return true


## Takes `needs` from the bag; false (with a notice) when it lacks any.
func _pay(peer_id: int, inv: Inventory, needs: Dictionary[StringName, int]) -> bool:
	if not Upgrades.missing(needs, inv).is_empty():
		notice.emit(peer_id, "Missing materials")
		return false
	for item: StringName in needs:
		inv.take(item, needs[item])
	return true
