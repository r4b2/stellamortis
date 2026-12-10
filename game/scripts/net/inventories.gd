class_name Inventories
extends Node
## The server's inventories, one per player (M23). Clients send intents (Net.inventory_intent),
## this applies them to the player's Inventory and answers with the cells that changed; the
## inventory itself is not rolled back. What combat reads from it (Loadout: the worn weapons and
## the armor total) is written to the SimPlayer after every rollback step, because a state
## written before the tick loop would be overwritten by netfox restoring the recorded one; set
## in after_process_tick it is recorded for the next tick, and set again (same value) in a
## resimulated tick it keeps what an earlier equip changed.

## Cells of a player's inventory that changed (GameServer sends them as Net.inventory_changed).
signal changed(peer_id: int, cells: Dictionary)
## A stack a player dropped (Looting puts it on the ground in front of the player).
signal dropped(peer_id: int, stack: Inventory.Stack)

## Intents a player may send per second; more are dropped.
const MAX_INTENTS_PER_SECOND := 30

var net: Net
var world: World

var _inventories := {}
## Peer id -> [main_hand, off_hand, ranged, armor, burden, flask], from Loadout.of at the last
## change.
var _gear := {}
## Peer to the Stats of what it wears and its perks (server only, put on the player with the
## gear), and peer to its tree perks (M57, set by Leveling).
var _stats := {}
var _perks := {}
## Peer id -> the player ID (a string that outlives the connection: graves know their owner by it).
var _ids := {}
## Peer id -> [second, intents counted in it].
var _rate := {}
## Peer id -> [[tick, health, rest, cures], ...]: heals still to be written at their tick (see
## _apply_gear); a rest (M52) also fills the flask and clears statuses, cures (M53, Status.Kind)
## end theirs.
var _heals := {}
## Peer id -> [tick, feet]: a travel between shrines (M52) puts the body there at that tick.
var _moves := {}
## Peer id -> [last tick a throw took its item, last tick a shot took special ammunition] (M53),
## so a resimulated tick takes nothing more.
var _spent := {}


func _ready() -> void:
	net.inventory_intent_received.connect(_on_intent)
	NetworkRollback.after_process_tick.connect(_apply_gear)


## Makes the inventory of a joining player: the character it brought, else the starting kit.
func add_peer(peer_id: int, inventory := Inventory.starting_kit(), player_id := "") -> void:
	_inventories[peer_id] = inventory
	_ids[peer_id] = player_id
	_restat(peer_id)


## Adds an item instance to a player's bag (a pickup); returns how many did not fit.
func give(peer_id: int, stack: Inventory.Stack) -> int:
	var inv: Inventory = _inventories.get(peer_id)
	if inv == null:
		return stack.count
	var before := inv.cell_dict()
	var left := inv.add_stack(stack)
	var delta := inv.changes_since(before)
	if not delta.is_empty():
		changed.emit(peer_id, delta)
	return left


func remove_peer(peer_id: int) -> void:
	_inventories.erase(peer_id)
	_ids.erase(peer_id)
	_gear.erase(peer_id)
	_stats.erase(peer_id)
	_perks.erase(peer_id)
	_rate.erase(peer_id)
	_heals.erase(peer_id)
	_moves.erase(peer_id)
	_spent.erase(peer_id)


func inventory(peer_id: int) -> Inventory:
	return _inventories.get(peer_id)


## The peers that have an inventory.
func peers() -> Array:
	return _inventories.keys()


## The player ID a peer joined with ("" for none).
func player_id(peer_id: int) -> String:
	return _ids.get(peer_id, "")


## Takes everything out of a player's bag (worn gear stays on) and returns it as a new
## Inventory; a death puts it in a grave. The player's cells are told the bag is empty.
func empty_bag(peer_id: int) -> Inventory:
	var bag := Inventory.new()
	var inv: Inventory = _inventories.get(peer_id)
	if inv == null:
		return bag
	var before := inv.cell_dict()
	for cell in Inventory.BAG_SIZE:
		bag.cells[cell] = inv.cells[cell]
		inv.cells[cell] = null
	var delta := inv.changes_since(before)
	if not delta.is_empty():
		changed.emit(peer_id, delta)
	return bag


## M59: a player's inventory was changed in place (Smithing): the stats again, and the cells
## that differ from `before` (an earlier cell_dict) to the client.
func edited(peer_id: int, before: Dictionary) -> void:
	var inv: Inventory = _inventories.get(peer_id)
	if inv == null:
		return
	_restat(peer_id)
	var delta := inv.changes_since(before)
	if not delta.is_empty():
		changed.emit(peer_id, delta)


## The whole inventory of a player, for its snapshot (Net.inventory_snapshot).
func snapshot(peer_id: int) -> Dictionary:
	return _inventories[peer_id].cell_dict() if _inventories.has(peer_id) else {}


## Applies one intent for a player; returns whether it changed anything. Everything a client
## sends is checked here (Inventory checks the cells and counts).
func apply(peer_id: int, op: int, a: int, b: int) -> bool:
	var inv: Inventory = _inventories.get(peer_id)
	if inv == null or world.player(peer_id) == null:
		return false
	var before := inv.cell_dict()
	var done := false
	match op:
		Net.Op.MOVE:
			done = inv.move(a, b)
		Net.Op.SPLIT:
			done = inv.split(a, b)
		Net.Op.EQUIP:
			done = inv.equip(a)
		Net.Op.UNEQUIP:
			done = inv.unequip(a)
		Net.Op.DROP:
			var removed := inv.drop(a, b)
			done = removed != null
			if done:
				dropped.emit(peer_id, removed)
		Net.Op.SORT:
			done = inv.sort(a)
		Net.Op.USE:
			done = _use(peer_id, inv, a)
		Net.Op.STORE_MATCHING:
			# A chest or grave to store into comes with the world objects (M23 task 2).
			done = false
	if done:
		_restat(peer_id)
		var delta := inv.changes_since(before)
		if not delta.is_empty():
			changed.emit(peer_id, delta)
	return done


## A consumable heals or cures (and is used up) when there is something to heal or cure;
## anything wearable is worn (like EQUIP).
func _use(peer_id: int, inv: Inventory, cell: int) -> bool:
	var stack := inv.at(cell)
	var player := world.player(peer_id)
	if stack == null or Downed.fallen(player):
		return false
	var def := Items.by_id(stack.id)
	if def.kind != ItemDef.Kind.CONSUMABLE:
		return inv.equip(cell)
	var heals := def.heal > 0.0 and player.health < player.max_health()
	var cures := def.cures.any(
		func(kind: int) -> bool: return player.status_meter[kind] + player.status_left[kind] > 0
	)
	if not heals and not cures:
		return false
	inv.drop(cell, 1)
	heal(peer_id, def.heal, false, def.cures)
	if cures and EventLog.server:
		EventLog.emit_now("cure", {"peer": peer_id, "item": def.id})
	return true


## Heals a player by amount from the next tick on (capped at its maximum; rollback replays it),
## and ends the statuses in `cures`.
func heal(peer_id: int, amount: float, rest := false, cures: Array[int] = []) -> void:
	var list: Array = _heals.get(peer_id, [])
	list.append([NetworkTime.tick + 1, amount, rest, cures])
	_heals[peer_id] = list


## A finished rest at a shrine (M52): full health, a full flask and no statuses from the next
## tick on, the same way as a heal.
func rest(peer_id: int) -> void:
	heal(peer_id, INF, true)


## Puts a player's feet at a point `delay` ticks from now, the way a gate does (views snap on
## `respawns`); rollback replays it like a heal.
func move(peer_id: int, feet: Vector3, delay: int) -> void:
	_moves[peer_id] = [NetworkTime.tick + delay, feet]


func _on_intent(peer_id: int, op: int, a: int, b: int) -> void:
	var now := floori(Time.get_ticks_msec() / 1000.0)
	var rate: Array = _rate.get(peer_id, [now, 0])
	if rate[0] != now:
		rate = [now, 0]
	rate[1] += 1
	_rate[peer_id] = rate
	if rate[1] <= MAX_INTENTS_PER_SECOND:
		apply(peer_id, op, a, b)


## A player's tree perks changed (Leveling): its stats follow from the next tick on.
func set_perks(peer_id: int, perks: Array[StringName]) -> void:
	_perks[peer_id] = perks.duplicate()
	if _inventories.has(peer_id):
		_restat(peer_id)


## The perks a peer's stats count (the client's copy computes the same from Net.progress).
func perks(peer_id: int) -> Array[StringName]:
	var list: Array[StringName] = []
	list.assign(_perks.get(peer_id, []))
	return list


## Stats and the rolled back gear ints from the inventory and perks (the carry perks move the
## burden).
func _restat(peer_id: int) -> void:
	var inv: Inventory = _inventories[peer_id]
	var stats := Stats.of(inv, perks(peer_id))
	_stats[peer_id] = stats
	var loadout := Loadout.of(inv, stats.carry)
	var ints: Array[int] = [
		loadout.main_hand,
		loadout.off_hand,
		loadout.ranged,
		loadout.armor,
		loadout.burden,
		loadout.flask,
	]
	_gear[peer_id] = ints


## After every rollback step, before netfox records the tick: the players wear what their
## inventory says. A few integer compares per player.
func _apply_gear(tick: int) -> void:
	_apply_heals(tick)
	_apply_moves(tick)
	_spend_throws(tick)
	for peer_id: int in _gear:
		var player := world.player(peer_id)
		if player == null:
			continue
		player.stats = _stats.get(peer_id, player.stats)
		# Taking off a health piece never leaves more than the new maximum.
		player.health = minf(player.health, player.max_health())
		player.stamina = minf(player.stamina, player.max_stamina())
		var ints: Array[int] = _gear[peer_id]
		if (
			player.main_hand != ints[0]
			or player.off_hand != ints[1]
			or player.ranged != ints[2]
			or player.armor != ints[3]
			or player.burden != ints[4]
		):
			player.main_hand = ints[0]
			player.off_hand = ints[1]
			player.ranged = ints[2]
			player.armor = ints[3]
			player.burden = ints[4]
		# A flask taken off takes its charges along; a new one fills at the next rest.
		player.flask_max = ints[5]
		player.flask_charges = mini(player.flask_charges, player.flask_max)


## A heal belongs to the tick it was asked in: applied there every time that tick runs, so a
## resimulation (which restores older health first) gives it again. Old ones are forgotten.
func _apply_heals(tick: int) -> void:
	for peer_id: int in _heals:
		var player := world.player(peer_id)
		var list: Array = _heals[peer_id]
		for i in range(list.size() - 1, -1, -1):
			if list[i][0] < tick - 60:
				list.remove_at(i)
			elif list[i][0] == tick and player != null and not Downed.fallen(player):
				player.health = minf(player.health + list[i][1], player.max_health())
				if list[i][2]:
					player.flask_charges = player.flask_max
					player.revives = 0
					player.second_wind = false
					Status.clear(player.status_meter, player.status_left)
				for kind: int in list[i][3]:
					player.status_meter[kind] = 0
					player.status_left[kind] = 0


## A throw at its release tick takes its item from the first hotbar cell holding it, a special
## bolt one at its shot. Resimulations with late input run the release again, also at other
## ticks, so a take counts only a whole action after the last one (no real throw or shot comes
## sooner).
func _spend_throws(tick: int) -> void:
	var t := Tuning.data()
	var release := Throws.release_tick(t)
	for peer_id: int in _inventories:
		var player := world.player(peer_id)
		if player == null:
			continue
		var spent: Array = _spent.get(peer_id, [-100000, -100000])
		_spent[peer_id] = spent
		var inv: Inventory = _inventories[peer_id]
		if player.action == SimPlayer.Action.THROW and player.action_time == release:
			if tick - spent[0] >= Combat.ticks(t.throw_time):
				spent[0] = tick
				var item := Items.def(player.throwing)
				for cell in Inventory.BELT:
					var stack := inv.at(cell)
					if item != null and stack != null and stack.id == item.id:
						_take(peer_id, inv, cell)
						break
		# A drawn shot with special ammunition (plain bolts are free) takes one.
		var ammo := inv.at(Inventory.Cell.BOLTS)
		if (
			player.action == SimPlayer.Action.SHOOT
			and player.action_time == 0
			and tick - spent[1] > Combat.ticks(t.shoot_recover)
			and ammo != null
			and ammo.id != &"bolt"
		):
			spent[1] = tick
			_take(peer_id, inv, Inventory.Cell.BOLTS)


func _take(peer_id: int, inv: Inventory, cell: int) -> void:
	var before := inv.cell_dict()
	inv.drop(cell, 1)
	_restat(peer_id)
	changed.emit(peer_id, inv.changes_since(before))


func _apply_moves(tick: int) -> void:
	for peer_id: int in _moves.keys():
		var entry: Array = _moves[peer_id]
		var player := world.player(peer_id)
		if entry[0] < tick - 60:
			_moves.erase(peer_id)
		elif entry[0] == tick and player != null and not Downed.fallen(player):
			var feet: Vector3 = entry[1]
			player.velocity = Vector3.ZERO
			player._ensure_ground(feet)
			player.place(feet, Vector3.BACK)
			player.respawns += 1
			player.queued = SimPlayer.Queued.NOTHING
			player._set_action(SimPlayer.Action.NONE)
