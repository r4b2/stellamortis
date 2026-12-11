class_name Building
extends Node
## Built pieces (M67). Made by World on every peer: `pieces` (Pieces) and a StaticBody3D on the
## world layer for every piece this peer knows, so players, enemies and bolts meet them like the
## ground. Nothing here is rolled back: the server checks a client's intent (Net.build, unbuild,
## use_piece), changes the registry and the bag and tells every peer by reliable RPC; a peer gets
## the pieces of the cells around its player as it walks (`stream`), never the whole world at once.

## Something was sent to a peer (`method` of Net with `args`); tests listen here.
signal relayed(peer_id: int, method: StringName, args: Array)
## A piece came, changed (`there` true) or went (views).
signal changed(id: int, there: bool)

const GROUP := &"building"
## Seconds between two looks at which cells each peer still needs.
const SEND_EVERY := 0.5
## Pieces per Net.pieces call.
const BATCH := 100
## Meters the server allows over the reach (the client's view of its body lags).
const REACH_SLACK := 1.0
## A new piece's box keeps this far from a player's body (m; the capsule's radius).
const BODY_MARGIN := 0.4
## A bed's sleeper wakes this far to its side (m).
const BED_SIDE := 1.2

var pieces := Pieces.new()
var players: Node
## Server only.
var net: Net
var inventories: Inventories
var looting: Looting
var server := false
## Peer id -> its bed's piece id (the server knows every joined peer's, a client its own).
var beds := {}

## Piece id -> StaticBody3D.
var _bodies := {}
## Server: peer id -> player ID (bed owners are player IDs, so a bed outlives a session).
var _peers := {}
## Server: peer id -> {cell: true} sent.
var _sent := {}
var _since := 0.0


func _init() -> void:
	name = "Building"
	add_to_group(GROUP)


## The Building of the tree a node is in, null outside one.
static func of(node: Node) -> Building:
	if node == null or not node.is_inside_tree():
		return null
	return node.get_tree().get_first_node_in_group(GROUP) as Building


## Client: follows the server's piece messages.
func listen(to: Net) -> void:
	to.pieces_received.connect(
		func(list: Array) -> void:
			for data: Variant in list:
				_add_net(data)
	)
	to.piece_placed_received.connect(_add_net)
	to.piece_removed_received.connect(_drop)
	to.piece_changed_received.connect(_set_flags)
	to.bed_received.connect(
		func(id: int) -> void:
			var me := multiplayer.get_unique_id()
			if id > 0:
				beds[me] = id
			else:
				beds.erase(me)
	)


## Server: the pieces of a loaded world file.
func restore(from: Pieces) -> void:
	for id: int in _bodies.keys():
		_drop(id)
	pieces = from
	for id: int in pieces.entries:
		_build_body(id)


## Server: a peer joins (with the player ID its bed is kept under); its bed is found and told.
func join(peer_id: int, player_id: String) -> void:
	_peers[peer_id] = player_id
	_sent[peer_id] = {}
	beds.erase(peer_id)
	for id: int in pieces.entries:
		var entry := pieces.at(id)
		if player_id != "" and entry.flags.get("owner", "") == player_id:
			beds[peer_id] = id
	_send(peer_id, &"bed", [beds.get(peer_id, 0)])
	stream()


func leave(peer_id: int) -> void:
	_peers.erase(peer_id)
	_sent.erase(peer_id)
	beds.erase(peer_id)


func _process(delta: float) -> void:
	if not server:
		return
	_since += delta
	if _since >= SEND_EVERY:
		_since = 0.0
		stream()


## Server: every peer gets the pieces of the cells around its player it has not had yet.
func stream() -> void:
	for peer: int in _peers:
		var player := _player(peer)
		if player == null:
			continue
		var middle := Pieces.cell_of(player.global_position)
		var sent: Dictionary = _sent[peer]
		for x in range(-1, 2):
			for y in range(-1, 2):
				for z in range(-1, 2):
					var cell := middle + Vector3i(x, y, z)
					if sent.has(cell):
						continue
					sent[cell] = true
					var list: Array = []
					for id in pieces.in_cell(cell):
						list.append(pieces.to_net(id))
						if list.size() >= BATCH:
							_send(peer, &"pieces", [list])
							list = []
					if not list.is_empty():
						_send(peer, &"pieces", [list])


## Server: a peer places a piece; its id, or 0 (with a notice when the player should know why)
## when it is out of reach, off any realm, over the budget, in the way or not paid for.
func place(peer_id: int, piece_id: StringName, wanted: Transform3D) -> int:
	var def := PieceDef.by_id(piece_id)
	var player := _player(peer_id)
	var inv := inventories.inventory(peer_id) if inventories != null else null
	var frame: Variant = Pieces.clean(wanted)
	if def == null or player == null or inv == null or frame == null or Downed.fallen(player):
		return 0
	var t: Transform3D = frame
	var refusal := _refusal(def, t, player, inv)
	if refusal != "":
		if refusal != "-":
			_send(peer_id, &"notice", [refusal])
		return 0
	var before := inv.cell_dict()
	for item: StringName in def.cost:
		inv.take(item, def.cost[item])
	inventories.changed.emit(peer_id, inv.changes_since(before))
	var id := pieces.add(PieceDef.IDS.find(piece_id), t)
	_build_body(id)
	_tell_all(&"piece_placed", [pieces.to_net(id)])
	if EventLog.server:
		EventLog.emit_now("place", {"peer": peer_id, "piece": String(piece_id), "id": id})
	return id


## Why a piece may not go there: "" when it may, "-" for no notice (out of reach, off a realm).
func _refusal(def: PieceDef, t: Transform3D, player: SimPlayer, inv: Inventory) -> String:
	if player.global_position.distance_to(t.origin) > _reach() or Layout.realm_at(t.origin) == null:
		return "-"
	if pieces.size() >= Tuning.data().piece_budget:
		return "This world holds no more pieces"
	if pieces.overlaps(def, t) or _in_someone(def, t):
		return "Something is in the way"
	for item: StringName in def.cost:
		if inv.count_of(item) < def.cost[item]:
			return "Missing materials"
	return ""


## Server: a peer takes a piece down and gets its whole cost back (what the bag cannot take
## drops at its feet); false when it is gone or out of reach.
func remove(peer_id: int, id: int) -> bool:
	var entry := pieces.at(id)
	var player := _player(peer_id)
	if entry == null or player == null or Downed.fallen(player):
		return false
	if player.global_position.distance_to(entry.transform.origin) > _reach():
		return false
	var def := entry.piece()
	var inv := inventories.inventory(peer_id)
	if inv != null:
		var before := inv.cell_dict()
		var spilled: Array = []
		for item: StringName in def.cost:
			var left := inv.add(item, def.cost[item])
			if left > 0:
				spilled.append(Inventory.Stack.new(item, left))
		inventories.changed.emit(peer_id, inv.changes_since(before))
		if not spilled.is_empty() and looting != null:
			looting._scatter(player.global_position, player.up, spilled, id, 0.3, 0.0)
	_free_bed(id)
	_drop(id)
	_tell_all(&"piece_removed", [id])
	if EventLog.server:
		EventLog.emit_now("unplace", {"peer": peer_id, "piece": String(def.id), "id": id})
	return true


## Server: E on a piece: a door opens or shuts, a bed becomes the user's. False for anything else
## (stations open their panel on the client) or out of reach.
func use(peer_id: int, id: int) -> bool:
	var entry := pieces.at(id)
	var player := _player(peer_id)
	if entry == null or player == null or Downed.fallen(player):
		return false
	if player.global_position.distance_to(entry.transform.origin) > _reach():
		return false
	match entry.piece().use:
		&"door":
			return _use_door(peer_id, id, entry)
		&"bed":
			return _use_bed(peer_id, id)
	return false


func _use_door(peer_id: int, id: int, entry: Pieces.Entry) -> bool:
	var open: bool = not entry.flags.get("open", false)
	if not open and _in_someone(entry.piece(), entry.transform):
		_send(peer_id, &"notice", ["Someone stands in the door"])
		return false
	_change(id, {"open": open})
	return true


## A bed becomes the user's; that owner's other bed is free again.
func _use_bed(peer_id: int, id: int) -> bool:
	var owner: String = _peers.get(peer_id, "")
	if owner == "":
		return false
	for other: int in pieces.entries:
		if other != id and pieces.at(other).flags.get("owner", "") == owner:
			_change(other, {})
	_free_bed(id)
	_change(id, {"owner": owner})
	beds[peer_id] = id
	_send(peer_id, &"bed", [id])
	_send(peer_id, &"notice", ["You will wake here"])
	if EventLog.server:
		EventLog.emit_now("bed", {"peer": peer_id, "id": id})
	return true


## The id of a station piece (Recipe.STATIONS member) within reach of a point, 0 for none.
func station_at(at: Vector3, station: StringName, reach: float) -> int:
	for id in pieces.near(at, reach):
		if pieces.at(id).piece().use == station:
			return id
	return 0


## Whether a built station of that kind stands within Recipe.REACH (plus slack) of a point.
static func station_near(node: Node, at: Vector3, station: StringName, slack := 0.0) -> bool:
	var building := of(node)
	return building != null and building.station_at(at, station, Recipe.REACH + slack) > 0


## Where a player wakes at its bed, null without one (called inside the rolled back tick, like
## Shrines.respawn_point).
static func bed_spot(player: SimPlayer) -> Variant:
	return spot_of(of(player), player.peer_id)


static func spot_of(building: Building, peer_id: int) -> Variant:
	if building == null:
		return null
	var entry := building.pieces.at(building.beds.get(peer_id, 0))
	if entry == null:
		return null
	var t := entry.transform
	return t.origin + t.basis.x * BED_SIDE + t.basis.y * Layout.ARRIVAL_LIFT


## The piece id of a body (a ray's collider), 0 when it is no piece.
func id_of(body: Object) -> int:
	return (
		body.get_meta(&"piece", 0)
		if body is StaticBody3D and _bodies.has(body.get_meta(&"piece", 0))
		else 0
	)


func _reach() -> float:
	return Tuning.data().build_reach + REACH_SLACK


## Whether a piece at `t` would cut into a player's body.
func _in_someone(def: PieceDef, t: Transform3D) -> bool:
	if players == null:
		return false
	var box := Pieces.box_of(def, t)
	var half := def.size * 0.5
	for node in players.get_children():
		var body := node as SimPlayer
		if body == null:
			continue
		for height: float in [0.5, SimPlayer.HEIGHT - 0.5]:
			var point := body.global_position + body.up * height
			if Pieces.box_holds(box, half, point, BODY_MARGIN):
				return true
	return false


## Frees the bed `id` of its owner (on removal or a new claim).
func _free_bed(id: int) -> void:
	for peer: int in beds.keys():
		if beds[peer] == id:
			beds.erase(peer)
			_send(peer, &"bed", [0])


func _change(id: int, flags: Dictionary) -> void:
	_set_flags(id, flags)
	_tell_all(&"piece_changed", [id, flags])


func _set_flags(id: int, flags: Dictionary) -> void:
	var entry := pieces.at(id)
	if entry == null:
		return
	entry.flags = flags
	var body: StaticBody3D = _bodies.get(id)
	if body != null:
		(body.get_child(0) as CollisionShape3D).disabled = flags.get("open", false)
	changed.emit(id, true)


func _add_net(data: Variant) -> void:
	if pieces.add_net(data):
		_build_body((data as Array)[0])


func _build_body(id: int) -> void:
	var entry := pieces.at(id)
	if _bodies.has(id):
		(_bodies[id] as Node).free()
	var def := entry.piece()
	var body := StaticBody3D.new()
	body.collision_layer = SimPlayer.LAYER_WORLD
	body.collision_mask = 0
	body.transform = entry.transform
	body.set_meta(&"piece", id)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = def.size
	shape.shape = box
	shape.transform = def.box_frame()
	shape.disabled = entry.flags.get("open", false)
	body.add_child(shape)
	add_child(body)
	_bodies[id] = body
	changed.emit(id, true)


func _drop(id: int) -> void:
	pieces.remove(id)
	var body: Node = _bodies.get(id)
	if body != null:
		_bodies.erase(id)
		body.free()
	changed.emit(id, false)


func _player(peer_id: int) -> SimPlayer:
	return players.get_node_or_null("Player%d" % peer_id) as SimPlayer if players != null else null


func _tell_all(method: StringName, args: Array) -> void:
	for peer: int in _peers:
		_send(peer, method, args)


func _send(peer_id: int, method: StringName, args: Array) -> void:
	relayed.emit(peer_id, method, args)
	if net != null:
		net.callv(&"rpc_id", [peer_id, method] + args)
