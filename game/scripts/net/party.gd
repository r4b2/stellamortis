class_name Party
extends Node
## Party messages (M54): emotes, pings and shared map pins; chat (M55) goes through here too.
## Server only and outside rollback: a client asks by RPC, this node checks and relays
## to every joined peer by reliable RPC, and a late joiner gets what still stands (join).

## Something was sent to a peer (`method` of Net with `args`); tests listen here.
signal relayed(peer_id: int, method: StringName, args: Array)

## What a ping points at, from what the pinger's camera ray hit (GameClient.ping).
enum Mark { LOOK, ENEMY, LOOT, HELP }
## A map pin's icon (Marks draws them).
enum PinIcon { MARK, CAMP, LOOT, DANGER, HOME }

## Ground speed (m/s) under which a player counts as standing (PlayerView's idle speed).
const STILL_SPEED := 0.4
## [title, clip, loops, stows]; index 0 is no emote. Loops last until the player moves and are sent
## to late joiners, one-shots play once. `stows` (M74): the weapons hang on the back and hips while
## it plays (PlayerView, Sheath). UAL has no wave, cheer or bow clip, and its sit is on a
## chair: "rest" sits with the model lowered (PlayerView.SIT_DROP, M73), and "hail" raises a
## hand (its rail call leaned on a missing rail). Every clip is checked to exist (emote_test.gd).
const EMOTES := [
	["", &"", false, false],
	["hail", &"Spell_Simple_Enter", false, false],
	["point", &"Spell_Simple_Idle", true, false],
	["dance", &"Dance", true, true],
	["rest", &"Sitting_Idle", true, true],
	["kneel", &"Fixing_Kneeling", true, true],
	["yes", &"Yes", false, false],
	["no", &"Idle_No", false, false],
	["wait", &"Idle_FoldArms", true, true],
]
## At most this many emotes per peer in EMOTE_WINDOW_MS.
const EMOTE_RATE := 2
const EMOTE_WINDOW_MS := 1000
## Seconds between checks whether an emote still holds.
const CHECK_EVERY := 0.1
## Meters from the pinger a ping may be; pings per peer in PING_WINDOW_MS.
const PING_REACH := 250.0
const PING_RATE := 3
const PING_WINDOW_MS := 5000
## The highest enemy index a ping may follow (Enemy.index fits the 32 bit swing_hits).
const ENEMY_MAX := 63
## Shared pins per world, characters in a pin label; pins per peer in PIN_WINDOW_MS.
const PINS_MAX := 100
const LABEL_MAX := 24
const PIN_RATE := 1
const PIN_WINDOW_MS := 1000
## Characters in a chat line, lines a late joiner gets, lines per peer in CHAT_WINDOW_MS.
const CHAT_MAX := 200
const CHAT_KEEP := 30
const CHAT_RATE := 4
const CHAT_WINDOW_MS := 5000

var net: Net
## The players node of the World (children "Player<peer id>").
var players: Node
## Peer id -> the emote it plays now (only while its player holds still).
var emotes := {}
## M74: the peers whose weapons are put away by the key (they draw by any attack: forget_moved).
var stowed := {}
## Peer id -> name (GameServer's dictionary), for the system lines.
var names := {}
## The realms' boss fights (World.encounters): "The Warden has fallen" when one is cleared
## (RealmDef.boss_title).
var encounters: Array[Encounter] = []
## Shared map pins: id -> pin (pin_of form); saved in the world file.
var pins := {}
## The last CHAT_KEEP chat lines, oldest first: {who, text, at_ms}; `who` "" is a system line.
var lines: Array[Dictionary] = []

var _peers := {}
## The last DEAD or DOWNED action seen per peer (announce).
var _fallen := {}
var _fighting := {}
var _limiter := Limiter.new()
var _check := 0.0
var _next_pin := 1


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


## Text from a player as others may see it: control characters (newlines and tabs too) out,
## edges trimmed, at most max_length characters. M55's chat lines use it too.
static func clean_text(text: String, max_length: int) -> String:
	var out := ""
	for character in text:
		if character.unicode_at(0) >= 32 and character.unicode_at(0) != 127:
			out += character
	return out.strip_edges().left(max_length).strip_edges()


## A pin out of whatever a file or a peer sent: {at: Vector3, icon, label, by}, or {} when it is
## not one. `at` may be a Vector3 or an array of three numbers (JSON).
static func pin_of(saved: Variant) -> Dictionary:
	if not saved is Dictionary:
		return {}
	var at: Variant = saved.get("at")
	if at is Array and (at as Array).size() == 3:
		var parts: Array = at
		if parts.all(func(v: Variant) -> bool: return v is float or v is int):
			at = Vector3(float(parts[0]), float(parts[1]), float(parts[2]))
	if not at is Vector3 or not (at as Vector3).is_finite():
		return {}
	var icon: Variant = saved.get("icon")
	if not (icon is int or icon is float) or int(icon) < 0 or int(icon) >= PinIcon.size():
		return {}
	var label: Variant = saved.get("label", "")
	var by: Variant = saved.get("by", "")
	return {
		"at": at,
		"icon": int(icon),
		"label": clean_text(label if label is String else "", LABEL_MAX),
		"by": clean_text(by if by is String else "", LABEL_MAX),
	}


## A pin as JSON keeps it (at as an array).
static func pin_to_save(pin: Dictionary) -> Dictionary:
	var at: Vector3 = pin["at"]
	return {"at": [at.x, at.y, at.z], "icon": pin["icon"], "label": pin["label"], "by": pin["by"]}


## The shared pins of a world file (a list), keyed by new ids from 1; bad entries are dropped.
static func pins_from(saved: Variant) -> Dictionary:
	var out := {}
	if saved is Array:
		for entry: Variant in saved:
			var pin := pin_of(entry)
			if not pin.is_empty() and out.size() < PINS_MAX:
				out[out.size() + 1] = pin
	return out


func _init() -> void:
	name = "Party"


## A peer finished joining: it gets the looping emotes standing now.
func join(peer_id: int) -> void:
	_peers[peer_id] = true
	for other: int in emotes:
		if loops(emotes[other]):
			_send(peer_id, &"emoted", [other, emotes[other]])
	for other: int in stowed:
		_send(peer_id, &"sheathed", [other, true])
	for id: int in pins:
		_send(peer_id, &"pin_added", [id, pins[id]])
	for line in lines:
		_send(peer_id, &"said", [line["who"], line["text"]])


func leave(peer_id: int) -> void:
	_peers.erase(peer_id)
	emotes.erase(peer_id)
	stowed.erase(peer_id)
	_fallen.erase(peer_id)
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


## A peer puts its weapons away or draws them (M74, look only): refused unless it is joined and
## not asking too often. Relayed to everyone, kept for late joiners while they hang away.
func want_sheathe(peer_id: int, on: bool, now_ms := Time.get_ticks_msec()) -> bool:
	if not _peers.has(peer_id) or _player(peer_id) == null:
		return false
	if not _limiter.allow("%d:sheathe" % peer_id, EMOTE_RATE, EMOTE_WINDOW_MS, now_ms):
		return false
	if on:
		stowed[peer_id] = true
	else:
		stowed.erase(peer_id)
	relay(&"sheathed", [peer_id, on])
	return true


## A peer pings a spot (kind Mark, the enemy index it follows or -1): refused unless the kind
## is real, the spot is within PING_REACH of its player and it is not pinging too often.
func want_mark(
	peer_id: int, kind: int, at: Vector3, enemy: int, now_ms := Time.get_ticks_msec()
) -> bool:
	if not _peers.has(peer_id) or kind < 0 or kind >= Mark.size() or not at.is_finite():
		return false
	if enemy < -1 or enemy > ENEMY_MAX:
		return false
	var player := _player(peer_id)
	if player == null or player.global_position.distance_to(at) > PING_REACH:
		return false
	if not _limiter.allow("%d:mark" % peer_id, PING_RATE, PING_WINDOW_MS, now_ms):
		return false
	relay(&"marked", [peer_id, kind, at, enemy])
	EventLog.emit_now("ping", {"peer": peer_id, "kind": kind, "at": at, "enemy": enemy})
	return true


## A peer puts a shared pin on the map; the label is cleaned, the count capped.
func want_pin(
	peer_id: int, at: Vector3, icon: int, label: String, by: String, now_ms := Time.get_ticks_msec()
) -> int:
	if not _peers.has(peer_id) or pins.size() >= PINS_MAX:
		return 0
	var pin := pin_of({"at": at, "icon": icon, "label": label, "by": by})
	if pin.is_empty():
		return 0
	if not _limiter.allow("%d:pin" % peer_id, PIN_RATE, PIN_WINDOW_MS, now_ms):
		return 0
	while pins.has(_next_pin):
		_next_pin += 1
	var id := _next_pin
	pins[id] = pin
	relay(&"pin_added", [id, pin])
	return id


## A peer says something (`who` is its name): refused unless it is joined, the cleaned text is
## not empty and it is not talking too often. Relayed and kept for late joiners; the log gets the
## length, never the text.
func want_say(peer_id: int, who: String, text: String, now_ms := Time.get_ticks_msec()) -> bool:
	if not _peers.has(peer_id):
		return false
	var clean := clean_text(text, CHAT_MAX)
	if clean == "":
		return false
	if not _limiter.allow("%d:say" % peer_id, CHAT_RATE, CHAT_WINDOW_MS, now_ms):
		return false
	say(who, clean, now_ms)
	EventLog.emit_now("say", {"peer": peer_id, "length": clean.length()})
	return true


## A line to everyone but `except` (already clean; `who` "" for a system line), kept for late
## joiners.
func say(who: String, text: String, now_ms := Time.get_ticks_msec(), except := 0) -> void:
	lines.append({"who": who, "text": text, "at_ms": now_ms})
	if lines.size() > CHAT_KEEP:
		lines.pop_front()
	for id: int in _peers:
		if id != except:
			_send(id, &"said", [who, text])


## System lines for what just happened: a player went down, was lifted or fell (once each), a
## boss fight was won.
func announce() -> void:
	for id: int in _peers:
		var player := _player(id)
		var who: String = names.get(id, "A player")
		var was: int = _fallen.get(id, SimPlayer.Action.NONE)
		var now := (
			player.action if player != null and Downed.fallen(player) else SimPlayer.Action.NONE
		)
		if now == was:
			continue
		if now == SimPlayer.Action.DOWNED:
			say("", "%s is down" % who)
		elif now == SimPlayer.Action.DEAD:
			say("", "%s fell" % who)
		elif was == SimPlayer.Action.DOWNED:
			say("", "%s was lifted" % who)
		if now == SimPlayer.Action.NONE:
			_fallen.erase(id)
		else:
			_fallen[id] = now
	for fight in encounters:
		if fight.phase == Encounter.Phase.BOSS:
			_fighting[fight] = true
		elif fight.phase == Encounter.Phase.CLEARED and _fighting.has(fight):
			_fighting.erase(fight)
			var title := fight.realm.boss_title if fight.realm != null else "the Warden"
			say("", "%s has fallen" % (title.left(1).to_upper() + title.substr(1)))


## Anyone may take a shared pin away (friends only, like the rest of the game).
func drop_pin(peer_id: int, id: int) -> bool:
	if not _peers.has(peer_id) or not pins.has(id):
		return false
	pins.erase(id)
	relay(&"pin_removed", [id])
	return true


## The shared pins as the world file keeps them.
func pins_to_list() -> Array:
	var out := []
	for id: int in pins:
		out.append(pin_to_save(pins[id]))
	return out


## Forgets the emotes of players that moved, acted or left (views stop them on their own), and
## the put away weapons of players that drew them (their views drew them on that action).
func forget_moved() -> void:
	for id: int in stowed.keys():
		var drawn := _player(id)
		if drawn == null or Sheath.draws(drawn.action):
			stowed.erase(id)
	for id: int in emotes.keys():
		var player := _player(id)
		if player == null or not player_holds(player):
			emotes.erase(id)


func _physics_process(delta: float) -> void:
	_check += delta
	if _check >= CHECK_EVERY:
		_check = 0.0
		forget_moved()
		announce()


func _player(peer_id: int) -> SimPlayer:
	if players == null:
		return null
	return players.get_node_or_null("Player%d" % peer_id) as SimPlayer


func _send(peer_id: int, method: StringName, args: Array) -> void:
	relayed.emit(peer_id, method, args)
	if net != null:
		net.callv(&"rpc_id", [peer_id, method] + args)
