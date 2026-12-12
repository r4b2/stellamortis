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
signal sheathe_requested(peer_id: int, on: bool)
signal mark_requested(peer_id: int, kind: int, at: Vector3, enemy: int)
signal pin_add_requested(peer_id: int, at: Vector3, icon: int, label: String)
signal pin_remove_requested(peer_id: int, id: int)
signal say_requested(peer_id: int, text: String)
signal shrine_use_requested(peer_id: int, key: String)
signal travel_requested(peer_id: int, key: String)
signal perk_intent_received(peer_id: int, op: int, id: String)
signal craft_requested(peer_id: int, recipe_id: String)
signal smith_requested(peer_id: int, op: int, cell: int, arg: int)
signal build_requested(peer_id: int, piece_id: String, at: Transform3D)
signal unbuild_requested(peer_id: int, id: int)
signal use_piece_requested(peer_id: int, id: int)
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
signal sheathed_received(peer_id: int, on: bool)
signal marked_received(peer_id: int, kind: int, at: Vector3, enemy: int)
signal pin_added_received(id: int, data: Dictionary)
signal pin_removed_received(id: int)
signal said_received(who: String, text: String)
signal shrine_lit_received(key: String)
signal places_received(keys: Array)
signal shrines_received(lit: Array, rested: String)
signal rested_received(key: String)
signal resting_received(peer_id: int, on: bool)
signal travelling_received(key: String)
signal progress_received(level: int, xp: int, perks: Array)
signal leveled_received(peer_id: int, level: int)
signal nodes_received(list: Array)
signal node_felled_received(key: Vector4i, index: int)
signal node_regrown_received(key: Vector4i, index: int)
signal node_hit_received(key: Vector4i, index: int, bounced: bool)
signal smithed_received(op: int, cell: int)
signal pieces_received(list: Array)
signal piece_placed_received(data: Array)
signal piece_removed_received(id: int)
signal piece_changed_received(id: int, flags: Dictionary)
signal bed_received(id: int)
signal animals_received(data: PackedByteArray)

## What a client asks of its inventory (inventory_intent). Append only.
enum Op { MOVE, SPLIT, EQUIP, UNEQUIP, DROP, SORT, STORE_MATCHING, USE }
## What a client asks of its perks (perk_intent, M57). Append only.
enum PerkOp { SPEND, RESPEC }
## Work on one item at a station (smith, M59). Append only.
enum SmithOp { UPGRADE, SOCKET, UNSOCKET, SALVAGE, REROLL }

## Bump on any change to the RPCs here or to what netfox synchronizes (SimPlayer.STATE,
## PlayerControls) or to what both sides simulate (Layout, Gravity, Tuning).
const PROTOCOL_VERSION := 60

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


## The own level, progress XP and tree perks (M57), at join and after every change (Leveling).
@rpc("authority", "reliable")
func progress(level: int, xp: int, perks: Array) -> void:
	progress_received.emit(level, xp, perks)


## A client takes a tree perk (SPEND, id) or gives every point back (RESPEC); the server checks
## it (Leveling.want) and answers with progress, or a notice.
@rpc("any_peer", "reliable")
func perk_intent(op: int, id: String) -> void:
	perk_intent_received.emit(multiplayer.get_remote_sender_id(), op, id.left(64))


## A player reached a level (everyone: its view glows).
@rpc("authority", "reliable")
func leveled(peer_id: int, level: int) -> void:
	leveled_received.emit(peer_id, level)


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


## A client puts its weapons away or draws them (M74, look only); Party decides.
@rpc("any_peer", "reliable")
func sheathe(on: bool) -> void:
	sheathe_requested.emit(multiplayer.get_remote_sender_id(), on)


## A player's weapons hang away or are in hand (to everyone, and the standing ones to a late
## joiner); every view draws them by itself on any attack (Sheath.draws).
@rpc("authority", "reliable")
func sheathed(peer_id: int, on: bool) -> void:
	sheathed_received.emit(peer_id, on)


## A client pings a spot (Party.Mark kind, the enemy index it follows or -1). Not `ping`: that is
## the latency check above.
@rpc("any_peer", "reliable")
func mark(kind: int, at: Vector3, enemy: int) -> void:
	mark_requested.emit(multiplayer.get_remote_sender_id(), kind, at, enemy)


## A ping everyone shows for a few seconds (not sent to late joiners).
@rpc("authority", "reliable")
func marked(peer_id: int, kind: int, at: Vector3, enemy: int) -> void:
	marked_received.emit(peer_id, kind, at, enemy)


## A client puts a shared pin on the map (Party.PinIcon, a label the server cleans).
@rpc("any_peer", "reliable")
func pin_add(at: Vector3, icon: int, label: String) -> void:
	pin_add_requested.emit(multiplayer.get_remote_sender_id(), at, icon, label)


@rpc("any_peer", "reliable")
func pin_remove(id: int) -> void:
	pin_remove_requested.emit(multiplayer.get_remote_sender_id(), id)


## A shared pin (Party.pin_of form), to everyone and every pin to a late joiner.
@rpc("authority", "reliable")
func pin_added(id: int, data: Dictionary) -> void:
	pin_added_received.emit(id, data)


@rpc("authority", "reliable")
func pin_removed(id: int) -> void:
	pin_removed_received.emit(id)


## A client says something to the world (Party.want_say cleans and limits it).
@rpc("any_peer", "reliable")
func say(text: String) -> void:
	say_requested.emit(multiplayer.get_remote_sender_id(), text)


## A chat line to everyone, and the kept ones to a late joiner; `who` "" is a system line.
@rpc("authority", "reliable")
func said(who: String, text: String) -> void:
	said_received.emit(who, text)


## M52: a client uses the shrine in reach (ShrineSite.key); Shrines.use decides.
@rpc("any_peer", "reliable")
func use_shrine(key: String) -> void:
	shrine_use_requested.emit(multiplayer.get_remote_sender_id(), key)


## M75: places to find that were found, to everyone (the whole set at join).
@rpc("authority", "reliable")
func places(keys: Array) -> void:
	places_received.emit(keys)


## A shrine was lit, to everyone.
@rpc("authority", "reliable")
func shrine_lit(key: String) -> void:
	shrine_lit_received.emit(key)


## At join: the lit shrines (the arrivals' are implied) and the one this player rests at ("").
@rpc("authority", "reliable")
func shrines(lit: Array, rested_key: String) -> void:
	shrines_received.emit(lit, rested_key)


## The own player finished a rest: it respawns at this shrine from now on.
@rpc("authority", "reliable")
func rested(key: String) -> void:
	rested_received.emit(key)


## A player started (true) or broke (false) a rest, to everyone (its view rests).
@rpc("authority", "reliable")
func resting(peer_id: int, on: bool) -> void:
	resting_received.emit(peer_id, on)


## A client at a lit shrine asks to travel to the lit shrine `key` (the map in travel mode).
@rpc("any_peer", "reliable")
func travel(key: String) -> void:
	travel_requested.emit(multiplayer.get_remote_sender_id(), key)


## The own player travels to `key` in Shrines.TRAVEL_TICKS: stream the ground there now.
@rpc("authority", "reliable")
func travelling(key: String) -> void:
	travelling_received.emit(key)


## ENet slows a connection down (and drops its unreliable packets, which is all of netfox's state
## and our pings) for 5 s whenever a round trip comes in slower than usual, and a frame that
## takes 100 ms is enough: a client building its world made pings and state vanish for 5 s. The
## game never needs that, so a peer's throttle is set not to fall (deceleration 0).
static func keep_throttle_open(peer: MultiplayerPeer, id: int) -> void:
	if peer is ENetMultiplayerPeer:
		var link := (peer as ENetMultiplayerPeer).get_peer(id)
		if link != null:
			link.throttle_configure(5000, 2, 0)


## M58: at join, the felled nodes of the world (ResourceNodes.to_list).
@rpc("authority", "reliable")
func nodes(list: Array) -> void:
	nodes_received.emit(list)


## A node fell (chunk key, index in its Scatter.points), to everyone.
@rpc("authority", "reliable")
func node_felled(key: Vector4i, index: int) -> void:
	node_felled_received.emit(key, index)


## A felled node stands again, to everyone.
@rpc("authority", "reliable")
func node_regrown(key: Vector4i, index: int) -> void:
	node_regrown_received.emit(key, index)


## A tool struck a node (chips and a sound; `bounced`: too weak or the wrong tool).
@rpc("authority", "unreliable")
func node_hit(key: Vector4i, index: int, bounced: bool) -> void:
	node_hit_received.emit(key, index, bounced)


## M58: a client at a station makes a recipe (Recipe id); Crafting.craft decides.
@rpc("any_peer", "reliable")
func craft(recipe_id: String) -> void:
	craft_requested.emit(multiplayer.get_remote_sender_id(), recipe_id.left(64))


## M59: a client at a station works on the item in `cell` (SmithOp; `arg` by op: the rune's bag
## cell, the socket, the Attributes.IDS index to reroll); Smithing.smith decides.
@rpc("any_peer", "reliable")
func smith(op: int, cell: int, arg: int) -> void:
	smith_requested.emit(multiplayer.get_remote_sender_id(), op, cell, arg)


## M59: the work the owner asked for was done (its sound; the cells come as inventory_changed).
@rpc("authority", "reliable")
func smithed(op: int, cell: int) -> void:
	smithed_received.emit(op, cell)


## M67: a client places a piece (PieceDef id) at a frame its build mode snapped; Building.place
## decides.
@rpc("any_peer", "reliable")
func build(piece_id: String, at: Transform3D) -> void:
	build_requested.emit(multiplayer.get_remote_sender_id(), piece_id.left(64), at)


## M67: a client takes a piece down (Building.remove).
@rpc("any_peer", "reliable")
func unbuild(id: int) -> void:
	unbuild_requested.emit(multiplayer.get_remote_sender_id(), id)


## M67: E on a piece: a door, a bed (Building.use).
@rpc("any_peer", "reliable")
func use_piece(id: int) -> void:
	use_piece_requested.emit(multiplayer.get_remote_sender_id(), id)


## M67: the pieces of a cell the player came near (Pieces.to_net each).
@rpc("authority", "reliable")
func pieces(list: Array) -> void:
	pieces_received.emit(list)


## A piece was placed, to everyone.
@rpc("authority", "reliable")
func piece_placed(data: Array) -> void:
	piece_placed_received.emit(data)


## A piece was taken down, to everyone.
@rpc("authority", "reliable")
func piece_removed(id: int) -> void:
	piece_removed_received.emit(id)


## A piece's flags changed (a door, a bed's owner), to everyone.
@rpc("authority", "reliable")
func piece_changed(id: int, flags: Dictionary) -> void:
	piece_changed_received.emit(id, flags)


## The own bed's piece id (0: none), at join and when it changes.
@rpc("authority", "reliable")
func bed(id: int) -> void:
	bed_received.emit(id)


## M76: the awake animals near the own player (Animals.encode), a few times a second.
@rpc("authority", "unreliable")
func animals(data: PackedByteArray) -> void:
	animals_received.emit(data)
