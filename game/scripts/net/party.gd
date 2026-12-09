class_name Party
extends Node
## Party messages (M54): emotes now; pings and map pins (M54 task 2) and chat (M55) go through
## here too. Server only and outside rollback: a client asks by RPC, this node checks and relays
## to every joined peer by reliable RPC, and a late joiner gets what still stands (join).

## Something was sent to a peer (`method` of Net with `args`); tests listen here.
signal relayed(peer_id: int, method: StringName, args: Array)

## Ground speed (m/s) under which a player counts as standing (PlayerView's idle speed).
const STILL_SPEED := 0.4
## [title, clip, loops]; index 0 is no emote. Loops last until the player moves and are sent to
## late joiners, one-shots play once. UAL has no wave, cheer or bow clip, and its sit is on a
## chair (floats without one): "rest" crouches. Every clip is checked to exist (emote_test.gd).
const EMOTES := [
	["", &"", false],
	["hail", &"Idle_Rail_Call", false],
	["point", &"Spell_Simple_Idle", true],
	["dance", &"Dance", true],
	["rest", &"Crouch_Idle", true],
	["kneel", &"Fixing_Kneeling", true],
	["yes", &"Yes", false],
	["no", &"Idle_No", false],
	["wait", &"Idle_FoldArms", true],
]
## At most this many emotes per peer in EMOTE_WINDOW_MS.
const EMOTE_RATE := 2
const EMOTE_WINDOW_MS := 1000
## Seconds between checks whether an emote still holds.
const CHECK_EVERY := 0.1

var net: Net
## The players node of the World (children "Player<peer id>").
var players: Node
## Peer id -> the emote it plays now (only while its player holds still).
var emotes := {}

var _peers := {}
var _limiter := Limiter.new()
var _check := 0.0


## Allows at most `count` events per key within `window_ms`.
class Limiter:
	extends RefCounted
	var _times := {}

	func allow(key: String, count: int, window_ms: int, now_ms: int) -> bool:
		var times: Array = _times.get(key, [])
		while not times.is_empty() and now_ms - int(times[0]) >= window_ms:
			times.pop_front()
		if times.size() >= count:
			_times[key] = times
			return false
		times.append(now_ms)
		_times[key] = times
		return true

	func forget(prefix: String) -> void:
		for key: String in _times.keys():
			if key.begins_with(prefix):
				_times.erase(key)


## Whether a player stands idle on the ground: the one test for an emote to start and to last,
## on the server and in every view.
static func holds(action: int, grounded: bool, ground_speed: float) -> bool:
	return action == SimPlayer.Action.NONE and grounded and ground_speed < STILL_SPEED


static func player_holds(player: SimPlayer) -> bool:
	var flat := player.velocity - player.up * player.velocity.dot(player.up)
	return holds(player.action, player.grounded, flat.length())


static func loops(emote: int) -> bool:
	return emote > 0 and emote < EMOTES.size() and EMOTES[emote][2]


func _init() -> void:
	name = "Party"


## A peer finished joining: it gets the looping emotes standing now.
func join(peer_id: int) -> void:
	_peers[peer_id] = true
	for other: int in emotes:
		if loops(emotes[other]):
			_send(peer_id, &"emoted", [other, emotes[other]])


func leave(peer_id: int) -> void:
	_peers.erase(peer_id)
	emotes.erase(peer_id)
	_limiter.forget("%d:" % peer_id)


## Sends Net.<method>(args...) to every joined peer.
func relay(method: StringName, args: Array) -> void:
	for id: int in _peers:
		_send(id, method, args)


## A peer asks to play an emote: refused unless it is joined, the id is real, its player holds
## still and it is not asking too often.
func want_emote(peer_id: int, emote: int, now_ms := Time.get_ticks_msec()) -> bool:
	if not _peers.has(peer_id) or emote < 1 or emote >= EMOTES.size():
		return false
	var player := _player(peer_id)
	if player == null or not player_holds(player):
		return false
	if not _limiter.allow("%d:emote" % peer_id, EMOTE_RATE, EMOTE_WINDOW_MS, now_ms):
		return false
	emotes[peer_id] = emote
	relay(&"emoted", [peer_id, emote])
	return true


## Forgets the emotes of players that moved, acted or left (views stop them on their own).
func forget_moved() -> void:
	for id: int in emotes.keys():
		var player := _player(id)
		if player == null or not player_holds(player):
			emotes.erase(id)


func _physics_process(delta: float) -> void:
	_check += delta
	if _check >= CHECK_EVERY:
		_check = 0.0
		forget_moved()


func _player(peer_id: int) -> SimPlayer:
	if players == null:
		return null
	return players.get_node_or_null("Player%d" % peer_id) as SimPlayer


func _send(peer_id: int, method: StringName, args: Array) -> void:
	relayed.emit(peer_id, method, args)
	if net != null:
		net.callv(&"rpc_id", [peer_id, method] + args)
