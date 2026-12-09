# gdlint: ignore=max-public-methods
class_name Net
extends Node
## Our own RPCs, at /root/Main/Net on server and client so they line up. Movement state and
## input go through netfox (RollbackSynchronizer on each SimPlayer), not through here.

# Server side.
signal hello_received(
	peer_id: int,
	version: int,
	player_name: String,
	character: Dictionary,
	player_id: String,
	body: int
)
signal pinged(peer_id: int, sent_ms: int)
signal world_ready_received(peer_id: int)
signal inventory_intent_received(peer_id: int, op: int, a: int, b: int)
signal emote_requested(peer_id: int, emote: int)
# Client side.
signal rejected(reason: String)
signal ponged(sent_ms: int)
signal server_stats_received(tps: float, tick_ms: float, tick_avg_ms: float, out_kbps: float)
signal character_received(data: Dictionary)
signal world_received(world_seed: int, world_name: String)
signal world_time_received(seconds: float)
signal room_received(code: String)
signal notice_received(text: String)
signal cleared_camps_requested(peer_id: int, realm_id: String)
signal cleared_camps_received(cleared: Dictionary)
signal inventory_snapshot_received(data: Dictionary)
signal inventory_changed_received(cells: Dictionary)
signal pickup_requested(peer_id: int, object_id: int)
signal open_object_requested(peer_id: int, object_id: int)
signal objects_snapshot_received(all: Dictionary)
signal object_added_received(id: int, data: Dictionary)
signal object_removed_received(id: int, by: int)
signal object_updated_received(id: int, data: Dictionary)
signal item_toast_received(item_id: String, count: int, rarity: int)
signal emoted_received(peer_id: int, emote: int)

## What a client asks of its inventory (inventory_intent). Append only.
enum Op { MOVE, SPLIT, EQUIP, UNEQUIP, DROP, SORT, STORE_MATCHING, USE }

## Bump on any change to the RPCs here or to what netfox synchronizes (SimPlayer.STATE,
## PlayerControls) or to what both sides simulate (Layout, Gravity, Tuning).
const PROTOCOL_VERSION := 42

## The first thing a client says. `character` is its character file (CharacterSave.to_net, empty
## for a new player) and `player_id` the ID graves know it by; the server trusts both but reads
## them with clamping (Inventory.from_dict), so a broken file starts as the starting kit. `body`
## is the player body picked in the menu (0 to 3; -1 = by peer id, bots).
@rpc("any_peer", "reliable")
func hello(
	version: int, player_name: String, character: Dictionary, player_id: String, body: int
) -> void:
	hello_received.emit(
		multiplayer.get_remote_sender_id(), version, player_name, character, player_id, body
	)


@rpc("authority", "reliable")
func reject(reason: String) -> void:
	rejected.emit(reason)


@rpc("any_peer", "unreliable")
func ping(sent_ms: int) -> void:
	pinged.emit(multiplayer.get_remote_sender_id(), sent_ms)


@rpc("authority", "unreliable")
func pong(sent_ms: int) -> void:
	ponged.emit(sent_ms)


@rpc("authority", "unreliable")
## out_kbps: kB per second the server sends to each player (ENet only, 0 over WebRTC).
func server_stats(tps: float, tick_ms: float, tick_avg_ms: float, out_kbps: float) -> void:
	server_stats_received.emit(tps, tick_ms, tick_avg_ms, out_kbps)


## The player's character as the server holds it (`id`, `name`, `inventory`), after inventory
## changes (at most once a second); the client writes its character file from it.
@rpc("authority", "reliable")
func character(data: Dictionary) -> void:
	character_received.emit(data)


## The world to build, sent on joining before anything else is spawned. The client builds it
## (World.build), then answers world_ready; only then does the server spawn its player.
@rpc("authority", "reliable")
func world(world_seed: int, world_name: String) -> void:
	world_received.emit(world_seed, world_name)


## World seconds as the server counts them (Looting.world_seconds), on joining and every
## GameServer.WORLD_TIME_EVERY s; the client runs its own copy on between (time of day, weather).
@rpc("authority", "reliable")
func world_time(seconds: float) -> void:
	world_time_received.emit(seconds)


@rpc("any_peer", "reliable")
func world_ready() -> void:
	world_ready_received.emit(multiplayer.get_remote_sender_id())


## Player host: the lobby room code friends join with, on joining and whenever it changes.
@rpc("authority", "reliable")
func room(code: String) -> void:
	room_received.emit(code)


## A line for every player's HUD ("Ana joined", "Ana lost the connection").
@rpc("authority", "reliable")
func notice(text: String) -> void:
	notice_received.emit(text)


## Debug map (M33): a client asks which camps of a realm are cleared; the server answers
## (camp id -> seconds left) only to the host or with --debug-map, else not at all.
@rpc("any_peer", "unreliable")
func request_cleared_camps(realm_id: String) -> void:
	cleared_camps_requested.emit(multiplayer.get_remote_sender_id(), realm_id)


@rpc("authority", "unreliable")
func cleared_camps(cleared: Dictionary) -> void:
	cleared_camps_received.emit(cleared)


## A client wants to change its inventory: a and b are cell numbers (Inventory.Cell) or a count,
## by op (MOVE from to, SPLIT cell count, EQUIP cell, UNEQUIP cell, DROP cell count, SORT
## junk-mask (bit n set: Items.IDS[n] sorts last), STORE_MATCHING, USE cell: a consumable's
## effect, or equip). The server checks everything and answers with inventory_changed.
@rpc("any_peer", "reliable")
func inventory_intent(op: int, a: int, b: int) -> void:
	inventory_intent_received.emit(multiplayer.get_remote_sender_id(), op, a, b)


## The own inventory, whole, once after the player spawned (Inventory.cell_dict()).
@rpc("authority", "reliable")
func inventory_snapshot(data: Dictionary) -> void:
	inventory_snapshot_received.emit(data)


## The cells of the own inventory that changed (Inventory.changes_since()): cell number to
## {"id", "count"}, or {} for an emptied cell.
@rpc("authority", "reliable")
func inventory_changed(cells: Dictionary) -> void:
	inventory_changed_received.emit(cells)


## A client picks up the drop it points at (key E); the server checks the reach, adds to the
## inventory (inventory_changed), removes the object and says item_toast.
@rpc("any_peer", "reliable")
func pickup(object_id: int) -> void:
	pickup_requested.emit(multiplayer.get_remote_sender_id(), object_id)


## A client opens the chest it points at (key E): the server checks the reach and that the
## camp that guards it is clear, then the chest gives its loot as drops.
@rpc("any_peer", "reliable")
func open_object(object_id: int) -> void:
	open_object_requested.emit(multiplayer.get_remote_sender_id(), object_id)


## Every world object (WorldObjects.snapshot()), once after the player spawned.
@rpc("authority", "reliable")
func objects_snapshot(all: Dictionary) -> void:
	objects_snapshot_received.emit(all)


## A new world object (WorldObjects.Entry.to_net()); "from" is where its arc starts, only here.
@rpc("authority", "reliable")
func object_added(id: int, data: Dictionary) -> void:
	object_added_received.emit(id, data)


## An object is gone: `by` is the peer that took it, 0 when it expired.
@rpc("authority", "reliable")
func object_removed(id: int, by: int) -> void:
	object_removed_received.emit(id, by)


## An object changed (a chest opened, a drop's count).
@rpc("authority", "reliable")
func object_updated(id: int, data: Dictionary) -> void:
	object_updated_received.emit(id, data)


## What the own pickup gave: shown as "+2 Iron scrap"; `rarity` is the instance's (M51).
@rpc("authority", "reliable")
func item_toast(item_id: String, count: int, rarity: int) -> void:
	item_toast_received.emit(item_id, count, rarity)


## A client wants its player to play an emote (index into Party.EMOTES); Party decides.
@rpc("any_peer", "reliable")
func emote(id: int) -> void:
	emote_requested.emit(multiplayer.get_remote_sender_id(), id)


## A player plays an emote (to everyone, and the standing loops to a late joiner); every view
## stops it by itself when that player moves or acts (Party.player_holds).
@rpc("authority", "reliable")
func emoted(peer_id: int, id: int) -> void:
	emoted_received.emit(peer_id, id)


## ENet slows a connection down (and drops its unreliable packets, which is all of netfox's state
## and our pings) for 5 s whenever a round trip comes in slower than usual, and a frame that
## takes 100 ms is enough: a client building its world made pings and state vanish for 5 s. The
## game never needs that, so a peer's throttle is set not to fall (deceleration 0).
static func keep_throttle_open(peer: MultiplayerPeer, id: int) -> void:
	if peer is ENetMultiplayerPeer:
		var link := (peer as ENetMultiplayerPeer).get_peer(id)
		if link != null:
			link.throttle_configure(5000, 2, 0)
