class_name Shrines
extends Node
## Lit shrines, resting and the respawn shrine (M52). Made by World on every peer, so the rolled
## back `SimPlayer._respawn` finds the same shrine on the server and on the owning client.
## Nothing here is rolled back: the server decides (use, advance) and tells clients by reliable
## RPC, with a snapshot at join; a client keeps the lit keys (views, task 3) and its own rested
## shrine. Where the shrines stand is ShrineSite (pure).

## Something was sent to a peer (`method` of Net with `args`); tests listen here.
signal relayed(peer_id: int, method: StringName, args: Array)
## Client: the own player finished a rest at this shrine (the character file keeps it).
signal rested_here(key: String)
## Client: a player started (true) or broke (false) a rest (ShrinesView poses it).
signal rest_changed(peer_id: int, on: bool)
## Server: a player lit a shrine (M57: a discovery pays XP).
signal lighted(peer_id: int, key: String)

const GROUP := &"shrines"
## Seconds a rest takes; moving, acting, dying or a hit breaks it.
const REST_SECONDS := 3.0
## Meters of reach the server allows over ShrineSite.REACH (the client's view of its body lags).
const REACH_SLACK := 1.0
## Ticks between the travel answer and the move: the client streams the ground there first.
const TRAVEL_TICKS := 15

var net: Net
## The players node of the World (children "Player<peer id>").
var players: Node
## Server only: rests go through its per-tick queue (rollback replays them).
var inventories: Inventories
## Server only: runs rests in _process.
var server := false
## Key -> true for every lit shrine beyond the arrivals' (index 0, lit from the start).
var lit := {}
## Peer id -> key of the shrine it last rested at (a client knows only its own).
var rested := {}
## Server only: peer id -> [key, seconds left].
var resting := {}

var _peers := {}


func _init() -> void:
	name = "Shrines"
	add_to_group(GROUP)


## Where a player (re)spawns: beside its bed (M67), else the ring around the shrine it last rested
## at, else the ring around the first realm's arrival. Called inside the rolled back tick
## (SimPlayer._respawn).
static func respawn_point(player: SimPlayer) -> Vector3:
	var bed: Variant = Building.bed_spot(player)
	if bed is Vector3:
		return bed
	var shrines: Shrines = null
	if player.is_inside_tree():
		shrines = player.get_tree().get_first_node_in_group(GROUP) as Shrines
	return spawn_of(shrines, player.peer_id)


## The same for a peer id (the join spawn, before its body exists); shrines may be null.
static func spawn_of(shrines: Shrines, peer_id: int) -> Vector3:
	var bed: Variant = Building.spot_of(Building.of(shrines), peer_id)
	if bed is Vector3:
		return bed
	if shrines != null:
		var site := ShrineSite.by_key(String(shrines.rested.get(peer_id, "")))
		if site != null:
			return site.spawn_spot(peer_id)
	return Layout.spawn_point(peer_id)


func is_lit(key: String) -> bool:
	var site := ShrineSite.by_key(key)
	return site != null and (site.index == 0 or lit.has(key))


## Client: follows the server's shrine messages (the own peer id is read when they come: this
## is wired before the connection exists).
func listen(to: Net) -> void:
	to.shrine_lit_received.connect(func(key: String) -> void: lit[key] = true)
	to.shrines_received.connect(
		func(keys: Array, key: String) -> void:
			lit = lit_from(keys)
			rested.erase(multiplayer.get_unique_id())
			if key != "":
				rested[multiplayer.get_unique_id()] = key
	)
	to.rested_received.connect(
		func(key: String) -> void:
			rested[multiplayer.get_unique_id()] = key
			rested_here.emit(key)
	)
	to.resting_received.connect(
		func(peer_id: int, on: bool) -> void: rest_changed.emit(peer_id, on)
	)
	to.travelling_received.connect(
		func(key: String) -> void:
			var site := ShrineSite.by_key(key)
			var chunks := get_tree().get_first_node_in_group(TerrainChunks.GROUP) as TerrainChunks
			if site != null and chunks != null:
				chunks.ensure_around(site.spawn_spot(multiplayer.get_unique_id()))
	)


## Server: a player joins with the shrine its character last rested at in this world ("" for
## none; one that is not lit here is forgotten) and gets the lit keys and its shrine.
func join(peer_id: int, saved_key := "") -> void:
	_peers[peer_id] = true
	if is_lit(saved_key):
		rested[peer_id] = saved_key
	_send(peer_id, &"shrines", [lit_to_list(), String(rested.get(peer_id, ""))])


func leave(peer_id: int) -> void:
	_peers.erase(peer_id)
	rested.erase(peer_id)
	resting.erase(peer_id)


## Server: a peer uses the shrine `key` (the E key in reach). Refused unless it is joined, alive,
## holding still and in reach; an unlit shrine is lit for everyone, then the rest starts.
func use(peer_id: int, key: String) -> bool:
	var site := ShrineSite.by_key(key)
	var player := _player(peer_id)
	if site == null or player == null or not _peers.has(peer_id) or resting.has(peer_id):
		return false
	if player.action == SimPlayer.Action.DEAD or not Party.player_holds(player):
		return false
	if player.global_position.distance_to(site.position) > ShrineSite.REACH + REACH_SLACK:
		return false
	if not is_lit(key):
		lit[key] = true
		lighted.emit(peer_id, key)
		for id: int in _peers:
			_send(id, &"shrine_lit", [key])
		_send(peer_id, &"notice", ["Shrine lit"])
	resting[peer_id] = [key, REST_SECONDS]
	for id: int in _peers:
		_send(id, &"resting", [peer_id, true])
	return true


## Server: a peer at a lit shrine travels to the lit shrine `key` of the same realm (the map in
## travel mode, during or after a rest). Told first, moved TRAVEL_TICKS later.
func travel(peer_id: int, key: String) -> bool:
	var to := ShrineSite.by_key(key)
	var player := _player(peer_id)
	if to == null or player == null or not _peers.has(peer_id) or not is_lit(key):
		return false
	if player.action == SimPlayer.Action.DEAD or not Party.player_holds(player):
		return false
	var from := ShrineSite.nearest(player.global_position, ShrineSite.REACH + REACH_SLACK)
	if from == null or from == to or from.realm != to.realm or not is_lit(from.key()):
		return false
	resting.erase(peer_id)
	_send(peer_id, &"travelling", [key])
	if inventories != null:
		inventories.move(peer_id, to.spawn_spot(peer_id), TRAVEL_TICKS)
	if EventLog.server:
		EventLog.emit_now("travel", {"peer": peer_id, "shrine": key})
	return true


## Server: rests go on by delta seconds; one that holds to the end heals, fills the flask, clears
## statuses and sets the shrine. A hit breaks it (damage over time does not: it is cleared).
func advance(delta: float) -> void:
	for peer_id: int in resting.keys():
		var rest: Array = resting[peer_id]
		var player := _player(peer_id)
		if player == null:
			resting.erase(peer_id)
			continue
		if (
			player.action == SimPlayer.Action.DEAD
			or not Party.player_holds(player)
			or player.invulnerable > 0
		):
			resting.erase(peer_id)
			_send(peer_id, &"notice", ["Rest broken"])
			for id: int in _peers:
				_send(id, &"resting", [peer_id, false])
			continue
		rest[1] = float(rest[1]) - delta
		if float(rest[1]) > 0.0:
			continue
		resting.erase(peer_id)
		rested[peer_id] = rest[0]
		if inventories != null:
			inventories.rest(peer_id)
		_send(peer_id, &"rested", [rest[0]])
		_send(peer_id, &"notice", ["Rested: you will wake here (M: travel)"])
		if EventLog.server:
			EventLog.emit_now("rest", {"peer": peer_id, "shrine": rest[0]})


func _process(delta: float) -> void:
	if server:
		advance(delta)


## The lit keys for the world file and the join snapshot (the arrivals' are implied).
func lit_to_list() -> Array:
	var keys := lit.keys()
	keys.sort()
	return keys


## The lit keys out of a saved list, whatever it holds: only keys of shrines in this world.
static func lit_from(saved: Variant) -> Dictionary:
	var out := {}
	if saved is Array:
		for key: Variant in saved:
			if key is String and ShrineSite.by_key(key) != null:
				out[key] = true
	return out


func _player(peer_id: int) -> SimPlayer:
	if players == null:
		return null
	return players.get_node_or_null("Player%d" % peer_id) as SimPlayer


func _send(peer_id: int, method: StringName, args: Array) -> void:
	relayed.emit(peer_id, method, args)
	if net != null:
		net.callv(&"rpc_id", [peer_id, method] + args)
