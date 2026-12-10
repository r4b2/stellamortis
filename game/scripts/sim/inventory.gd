class_name Inventory
extends RefCounted
## One player's items (M23, pure data, no nodes): a bag of 32 cells and, apart from it, 11 gear
## cells that hold what is worn, so worn gear takes no bag space. A cell number is 0 to 31 for
## the bag and 32 and up for gear (Cell). Every operation checks its arguments, because the
## intents come from clients, and returns whether it changed anything; none asserts or throws.
## The server owns one per player; clients keep a copy filled from the server's deltas.

## The gear cells, numbered after the bag.
enum Cell {
	MAIN = 32,
	OFF = 33,
	RANGED = 34,
	HELM = 35,
	CHEST = 36,
	LEGS = 37,
	CAPE = 38,
	TRINKET_A = 39,
	TRINKET_B = 40,
	BOLTS = 41,
	## M52: the healing flask (its charges are SimPlayer.flask_max).
	FLASK = 42,
}

const BAG_SIZE := 32
## M53: bag cells 0 to BELT - 1 are the hotbar's keys (Hotbar.USE_ACTIONS): what can be thrown.
const BELT := 6
const CELLS := 43

## The gear cell of each ItemDef.Slot (TRINKET: the first, see _gear_cell).
const SLOT_CELL := {
	ItemDef.Slot.MAIN: Cell.MAIN,
	ItemDef.Slot.OFF: Cell.OFF,
	ItemDef.Slot.RANGED: Cell.RANGED,
	ItemDef.Slot.HELM: Cell.HELM,
	ItemDef.Slot.CHEST: Cell.CHEST,
	ItemDef.Slot.LEGS: Cell.LEGS,
	ItemDef.Slot.CAPE: Cell.CAPE,
	ItemDef.Slot.TRINKET: Cell.TRINKET_A,
	ItemDef.Slot.BOLTS: Cell.BOLTS,
	ItemDef.Slot.FLASK: Cell.FLASK,
}

## Cells by number, null where empty.
var cells: Array[Stack] = []


func _init() -> void:
	cells.resize(CELLS)


## The kit a new character starts with, worn.
static func starting_kit() -> Inventory:
	var inventory := Inventory.new()
	inventory.cells[Cell.MAIN] = Stack.new(&"sword", 1)
	inventory.cells[Cell.OFF] = Stack.new(&"shield_wood", 1)
	inventory.cells[Cell.RANGED] = Stack.new(&"crossbow", 1)
	inventory.cells[Cell.BOLTS] = Stack.new(&"bolt", 20)
	inventory.cells[Cell.FLASK] = Stack.new(&"flask", 1)
	return inventory


## What a new character starts with: the worn kit plus four spares in bag cells 0 to 3 (hotbar
## keys 3 to 6 wear them).
static func new_character_kit() -> Inventory:
	var inventory := starting_kit()
	for id: StringName in [&"helm_leather", &"chest_chain", &"shield_iron", &"axe_bronze"]:
		inventory.add(id, 1)
	return inventory


## The inventory a joining character starts with: the saved one, else a new character's kit.
static func for_character(character: Dictionary) -> Inventory:
	if not character.get("inventory") is Dictionary:
		return new_character_kit()
	var inventory := from_dict(character["inventory"])
	# Characters from before M52 get the flask once (one they hold anywhere stays theirs).
	if inventory.at(Cell.FLASK) == null and inventory.count_of(&"flask") == 0:
		inventory.cells[Cell.FLASK] = Stack.new(&"flask", 1)
	return inventory


static func is_gear(cell: int) -> bool:
	return cell >= BAG_SIZE and cell < CELLS


static func valid(cell: int) -> bool:
	return cell >= 0 and cell < CELLS


## Whether a stack of this id may sit in a cell: any item in the bag, only the matching item in
## a gear cell; the ranged cell is the second weapon set (M47) and takes main hand weapons too.
static func fits(cell: int, id: StringName) -> bool:
	var def := Items.by_id(id)
	if def == null or not valid(cell):
		return false
	if not is_gear(cell):
		return true
	if def.slot == ItemDef.Slot.TRINKET:
		return cell == Cell.TRINKET_A or cell == Cell.TRINKET_B
	if cell == Cell.RANGED and def.slot == ItemDef.Slot.MAIN:
		return true
	return SLOT_CELL.get(def.slot, -1) == cell


func at(cell: int) -> Stack:
	return cells[cell] if valid(cell) else null


## Moves the stack in `from` to `to`: into an empty cell, merged into the same item with room, or
## swapped with what is there (a swap needs the other stack to fit `from`). A two-handed weapon
## and an off hand item are never worn together: the one already worn goes to the bag, and
## without room there nothing moves.
func move(from: int, to: int) -> bool:
	var hands := [Cell.MAIN, Cell.OFF]
	if not (from in hands or to in hands):
		return _move(from, to)
	var before := cells.duplicate()
	if not _move(from, to):
		return false
	if at(Cell.OFF) == null or not two_handed(at(Cell.MAIN)):
		return true
	# Whichever of the two arrived stays.
	if (to == Cell.MAIN or from == Cell.MAIN) and unequip(Cell.OFF):
		return true
	if (to == Cell.OFF or from == Cell.OFF) and unequip(Cell.MAIN):
		return true
	# Only stacks of one reach MAIN and OFF, never a merge, so the old array is the old state.
	cells = before
	return false


## Whether a stack is a two-handed weapon (it empties the off hand).
static func two_handed(stack: Stack) -> bool:
	return stack != null and Combat.weapon_type(Items.index(stack.id)).two_handed


func _move(from: int, to: int) -> bool:
	var moving := at(from)
	if moving == null or not valid(to) or from == to or not fits(to, moving.id):
		return false
	var target := cells[to]
	if target == null:
		cells[to] = moving
		cells[from] = null
		return true
	if target.same(moving):
		var room := Items.by_id(moving.id).stack - target.count
		if room <= 0:
			return false
		var moved := mini(room, moving.count)
		target.count += moved
		moving.count -= moved
		if moving.count <= 0:
			cells[from] = null
		return true
	if not fits(from, target.id):
		return false
	cells[from] = target
	cells[to] = moving
	return true


## Cuts `count` off a stack into the first empty bag cell.
func split(cell: int, count: int) -> bool:
	var source := at(cell)
	if source == null or count < 1 or count >= source.count:
		return false
	var free := _first_empty()
	if free < 0:
		return false
	source.count -= count
	cells[free] = source.copy(count)
	return true


## Wears the bag item in `cell`; what it replaces goes to the bag cell it freed.
func equip(cell: int) -> bool:
	var stack := at(cell)
	if stack == null or is_gear(cell):
		return false
	var target := _gear_cell(Items.by_id(stack.id))
	return target >= 0 and move(cell, target)


## Takes a worn item off into the bag (merging, else the first empty cell).
func unequip(cell: int) -> bool:
	var stack := at(cell)
	if stack == null or not is_gear(cell):
		return false
	var left := _put_in_bag(stack)
	if left == stack.count:
		return false
	if left == 0:
		cells[cell] = null
	else:
		stack.count = left
	return true


## Removes `count` of a stack and returns what was removed, null when the cell holds less.
func drop(cell: int, count: int) -> Stack:
	var stack := at(cell)
	if stack == null or count < 1 or count > stack.count:
		return null
	stack.count -= count
	var removed := stack.copy(count)
	if stack.count <= 0:
		cells[cell] = null
	return removed


## Puts plain items into the bag (stacks first, then empty cells); returns how many did not fit.
func add(id: StringName, count: int) -> int:
	return add_stack(Stack.new(id, count))


## Puts an item instance (M51: its rarity and attributes) into the bag, merging only with the
## same instance; returns how many did not fit. `stack` itself is not stored.
func add_stack(stack: Stack) -> int:
	if stack == null or not Items.has(stack.id) or stack.count < 1:
		return maxi(stack.count, 0) if stack != null else 0
	return _put_in_bag(stack)


## Takes `count` of an id out of the bag, last cells first (M58: crafting); false, taking
## nothing, when the bag holds fewer.
func take(id: StringName, count: int) -> bool:
	if count < 0 or count_of(id) < count:
		return false
	var left := count
	for cell in range(BAG_SIZE - 1, -1, -1):
		var stack := cells[cell]
		if left == 0:
			break
		if stack == null or stack.id != id:
			continue
		var taken := mini(left, stack.count)
		stack.count -= taken
		left -= taken
		if stack.count <= 0:
			cells[cell] = null
	return true


## How many of an id the bag holds.
func count_of(id: StringName) -> int:
	var total := 0
	for cell in BAG_SIZE:
		if cells[cell] != null and cells[cell].id == id:
			total += cells[cell].count
	return total


## Orders the bag by kind, rarity (high first) and id, merging stacks (full ones first). Items
## whose Items index has its bit set in `junk` (the player's star marks) go after all others.
## Items that do not stack stay the instances they are (M51).
func sort(junk := 0) -> bool:
	var before := to_dict()
	var totals := {}
	var order: Array[Stack] = []
	for cell in BAG_SIZE:
		var stack := cells[cell]
		if stack == null:
			continue
		if Items.by_id(stack.id).stack == 1:
			order.append(stack)
		else:
			totals[stack.id] = totals.get(stack.id, 0) + stack.count
	for id: StringName in totals:
		order.append(Stack.new(id, totals[id]))
	order.sort_custom(func(a: Stack, b: Stack) -> bool: return _before(a, b, junk))
	for cell in BAG_SIZE:
		cells[cell] = null
	var next := 0
	for stack in order:
		var left := stack.count
		var size := Items.by_id(stack.id).stack
		while left > 0:
			var put := mini(left, size)
			cells[next] = stack.copy(put)
			next += 1
			left -= put
	return to_dict() != before


## Moves every bag stack whose item `other` already holds into `other`'s bag (a chest's contents).
func store_matching(other: Inventory) -> bool:
	var moved := false
	for cell in BAG_SIZE:
		var stack := cells[cell]
		if stack == null or other.count_of(stack.id) == 0:
			continue
		var left := other.add_stack(stack)
		if left < stack.count:
			moved = true
			if left == 0:
				cells[cell] = null
			else:
				stack.count = left
	return moved


## {cell number: {"id", "count"}} for every filled cell: what the deltas to clients are made of.
func cell_dict() -> Dictionary:
	var result := {}
	for cell in CELLS:
		if cells[cell] != null:
			result[cell] = cells[cell].to_dict()
	return result


## The cells that differ from an earlier cell_dict(): the new value, or {} for a cleared cell.
func changes_since(old: Dictionary) -> Dictionary:
	var now := cell_dict()
	var result := {}
	for cell: int in now:
		if not old.has(cell) or old[cell] != now[cell]:
			result[cell] = now[cell]
	for cell: int in old:
		if not now.has(cell):
			result[cell] = {}
	return result


## Applies a delta from the server (a client's copy); bad entries are skipped.
func apply_cells(delta: Dictionary) -> void:
	for key: Variant in delta:
		var cell := _cell_number(key)
		if not valid(cell):
			continue
		var stack := Stack.from_variant(delta[key])
		cells[cell] = stack if stack != null and fits(cell, stack.id) else null


## The cells with string keys, as JSON keeps them (the character file, task 4).
func to_dict() -> Dictionary:
	var result := {}
	var all := cell_dict()
	for cell: int in all:
		result[str(cell)] = all[cell]
	return result


## Reads a dictionary made by to_dict() (or cell_dict()), whatever it holds: unknown items,
## counts out of range and cells that do not exist are dropped or clamped, a gear item in the
## wrong cell is dropped.
static func from_dict(data: Variant) -> Inventory:
	var inventory := Inventory.new()
	if not data is Dictionary:
		return inventory
	for key: Variant in data:
		var cell := _cell_number(key)
		var stack := Stack.from_variant(data[key])
		if valid(cell) and stack != null and fits(cell, stack.id):
			inventory.cells[cell] = stack
	return inventory


## Whether two inventories hold the same.
func same_as(other: Inventory) -> bool:
	return cell_dict() == other.cell_dict()


## Whether an item's bit is set in a junk mask (bit n: Items.IDS[n]; items past bit 62 never).
static func is_junk(junk: int, id: StringName) -> bool:
	var bit := Items.index(id)
	return bit > 0 and bit < 63 and (junk >> bit) & 1 == 1


## Order of two stacks in sort(): kind, then higher rarity, then the id, then the attributes
## (so the order of rolled items is stable).
static func _before(a: Stack, b: Stack, junk := 0) -> bool:
	var ja := is_junk(junk, a.id)
	if ja != is_junk(junk, b.id):
		return not ja
	var da := Items.by_id(a.id)
	var db := Items.by_id(b.id)
	if da.kind != db.kind:
		return da.kind < db.kind
	if a.rarity != b.rarity:
		return a.rarity > b.rarity
	if a.id != b.id:
		return String(a.id) < String(b.id)
	return str(a.attrs) < str(b.attrs)


static func _cell_number(key: Variant) -> int:
	if key is int:
		return key
	if key is String or key is StringName:
		var text := String(key)
		return text.to_int() if text.is_valid_int() else -1
	return -1


func _first_empty() -> int:
	for cell in BAG_SIZE:
		if cells[cell] == null:
			return cell
	return -1


## The gear cell an item is worn in: the free one of two trinket cells, else the first.
func _gear_cell(def: ItemDef) -> int:
	if def == null or def.slot == ItemDef.Slot.NONE:
		return -1
	if def.slot == ItemDef.Slot.TRINKET and cells[Cell.TRINKET_A] != null:
		return Cell.TRINKET_B if cells[Cell.TRINKET_B] == null else Cell.TRINKET_A
	return SLOT_CELL.get(def.slot, -1)


func _put_in_bag(item: Stack) -> int:
	var size := Items.by_id(item.id).stack
	var left := item.count
	for cell in BAG_SIZE:
		var stack := cells[cell]
		if left > 0 and stack != null and stack.same(item) and stack.count < size:
			var put := mini(left, size - stack.count)
			stack.count += put
			left -= put
	for cell in BAG_SIZE:
		if left > 0 and cells[cell] == null:
			var put := mini(left, size)
			cells[cell] = item.copy(put)
			left -= put
	return left


## One stack of one item. Gear is an instance (M51): its rarity and rolled attributes travel with
## it; items that do not roll (ItemDef.rolls) have their def's rarity and none.
class Stack:
	extends RefCounted

	var id: StringName
	var count: int
	var rarity := 0
	## Attributes id -> value, rolled (a legendary's are its def's, see attributes()).
	var attrs: Dictionary[StringName, int] = {}
	## M59: the upgrade level (Upgrades.upgradable items), the sockets and the rune ids set in
	## them (at most `sockets`).
	var level := 0
	var sockets := 0
	var runes: Array[StringName] = []

	## `item_rarity` -1 is the def's rarity.
	func _init(
		item: StringName = &"",
		amount := 0,
		item_rarity := -1,
		rolled: Dictionary[StringName, int] = {}
	) -> void:
		id = item
		count = amount
		var def := Items.by_id(item)
		rarity = item_rarity if item_rarity >= 0 else (def.rarity if def else 0)
		attrs = rolled.duplicate()

	## What the item carries: a legendary's fixed attributes, else the rolled ones plus a
	## trinket's fixed passive (M53); then what its socketed runes add (M59).
	func attributes() -> Dictionary[StringName, int]:
		var def := Items.by_id(id)
		var base := _own_attributes(def)
		if runes.is_empty():
			return base
		var all: Dictionary[StringName, int] = base.duplicate()
		for rune in runes:
			var effect := Upgrades.rune_effect(rune, def)
			for key: StringName in effect:
				all[key] = all.get(key, 0) + effect[key]
		return all

	func _own_attributes(def: ItemDef) -> Dictionary[StringName, int]:
		if def == null or def.attributes.is_empty():
			return attrs
		if def.rarity >= 4 or attrs.is_empty():
			return def.attributes
		# M53: a trinket's fixed passive on top of what it rolled.
		var both: Dictionary[StringName, int] = attrs.duplicate()
		for key: StringName in def.attributes:
			both[key] = both.get(key, 0) + def.attributes[key]
		return both

	## Whether two stacks are the same item instance (only those merge).
	func same(other: Stack) -> bool:
		return (
			other.id == id
			and other.rarity == rarity
			and other.attrs == attrs
			and other.level == level
			and other.sockets == sockets
			and other.runes == runes
		)

	## The same instance with another count.
	func copy(amount: int) -> Stack:
		var other := Stack.new(id, amount, rarity, attrs)
		other.level = level
		other.sockets = sockets
		other.runes = runes.duplicate()
		return other

	## {"id", "count"}, plus "rarity" when it is not the def's, "attrs" when rolled and M59's
	## "level", "sockets" and "runes" when set, so a plain item's dict is what it was before M51.
	func to_dict() -> Dictionary:
		var data := {"id": String(id), "count": count}
		var def := Items.by_id(id)
		if def != null and rarity != def.rarity:
			data["rarity"] = rarity
		if not attrs.is_empty():
			var saved := {}
			for key: StringName in attrs:
				saved[String(key)] = attrs[key]
			data["attrs"] = saved
		if level > 0:
			data["level"] = level
		if sockets > 0:
			data["sockets"] = sockets
		if not runes.is_empty():
			data["runes"] = Array(runes).map(func(rune: StringName) -> String: return String(rune))
		return data

	## A stack from {"id", "count", "rarity", "attrs", "level", "sockets", "runes"} of any
	## content: null for unknown items and what is not a dictionary, a count below 1 dropped and a
	## big one clamped to the item's stack size; a rarity clamped to the def's to epic and
	## attributes through Attributes.clean for items that roll, the def's rarity and none for the
	## rest; a level, sockets and known runes only for items that have them (M59).
	static func from_variant(data: Variant) -> Stack:
		if not data is Dictionary:
			return null
		var raw: Variant = (data as Dictionary).get("id")
		if not raw is String and not raw is StringName:
			return null
		var item := Items.by_id(StringName(raw))
		var amount: Variant = (data as Dictionary).get("count")
		if item == null or not (amount is int or amount is float):
			return null
		var count := int(clampf(float(amount), -1.0, 1.0e6))
		if count < 1:
			return null
		var stack := Stack.new(item.id, mini(count, item.stack))
		if item.rolls():
			var raw_rarity: Variant = (data as Dictionary).get("rarity")
			if (raw_rarity is int or raw_rarity is float) and is_finite(float(raw_rarity)):
				stack.rarity = clampi(int(clampf(float(raw_rarity), 0.0, 3.0)), item.rarity, 3)
			stack.attrs = Attributes.clean(item, stack.rarity, (data as Dictionary).get("attrs"))
		# M59: files and deltas from before have none of these: level 0, no sockets.
		if Upgrades.upgradable(item):
			stack.level = _number((data as Dictionary).get("level"), Tuning.data().upgrade_max)
		if Upgrades.socketable(item):
			stack.sockets = _number((data as Dictionary).get("sockets"), Upgrades.MAX_SOCKETS)
			var list: Variant = (data as Dictionary).get("runes")
			if list is Array:
				for rune: Variant in list:
					var ok := rune is String or rune is StringName
					if ok and stack.runes.size() < stack.sockets:
						if Upgrades.is_rune(Items.by_id(StringName(rune))):
							stack.runes.append(StringName(rune))
		return stack

	## A whole number from 0 to `high` of any value; 0 for what is not a finite number.
	static func _number(value: Variant, high: int) -> int:
		if not (value is int or value is float) or not is_finite(float(value)):
			return 0
		return clampi(int(clampf(float(value), 0.0, float(high))), 0, high)
