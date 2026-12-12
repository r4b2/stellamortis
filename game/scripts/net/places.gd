class_name Places
extends Node
## The places to find (M75) a party has walked up to: a set of PoiSite keys for the world. Made
## by World on every peer. Nothing here is rolled back: the server marks a place when a living
## player comes within its radius plus REACH, once a second, tells every peer the new keys by
## reliable RPC (and the whole set at join), and the world file keeps it ("places", no version
## change: an older file has none). A client keeps the set for the map and minimap.

## Something was sent to a peer (`method` of Net with `args`); tests listen here.
signal relayed(peer_id: int, method: StringName, args: Array)

## Meters past a place's edge (PoiDef.radius) a player finds it from.
const REACH := 20.0
const PERIOD := 1.0

var net: Net
var players: Node
var server := false
## Place key -> true.
var found := {}

var _peers := {}
var _since := 0.0


func _init() -> void:
	name = "Places"


func _process(delta: float) -> void:
	if not server:
		return
	_since += delta
	if _since >= PERIOD:
		_since = 0.0
		check()


## Client: follows the server's list.
func listen(to: Net) -> void:
	to.places_received.connect(
		func(keys: Array) -> void:
			for key: Variant in keys:
				if key is String:
					found[key] = true
	)


## Server: a peer joins and gets what is found.
func join(peer_id: int) -> void:
	_peers[peer_id] = true
	_send(peer_id, to_list())


func leave(peer_id: int) -> void:
	_peers.erase(peer_id)


## Server: marks the places a living player stands near and tells everyone the new ones.
func check() -> void:
	if players == null:
		return
	var fresh: Array = []
	for node in players.get_children():
		var player := node as SimPlayer
		if player == null or Downed.fallen(player):
			continue
		var realm := Layout.realm_at(player.global_position)
		if realm == null:
			continue
		for site in PoiSite.all(realm, Layout.current_seed()):
			var key := site.key()
			if found.has(key):
				continue
			if player.global_position.distance_to(site.position) <= site.def.radius + REACH:
				found[key] = true
				fresh.append(key)
	if fresh.is_empty():
		return
	for id: int in _peers:
		_send(id, fresh)


## The set as a sorted list of keys (the world file's "places").
func to_list() -> Array:
	var keys := found.keys()
	keys.sort()
	return keys


## The keys a world file holds, as a set: strings that name a place of the world only.
static func found_from(saved: Variant) -> Dictionary:
	var keys := {}
	if saved is Array:
		for key: Variant in saved:
			if key is String and PoiSite.by_key(key) != null:
				keys[key] = true
	return keys


func _send(peer_id: int, keys: Array) -> void:
	relayed.emit(peer_id, &"places", [keys])
	if net != null:
		net.places.rpc_id(peer_id, keys)
