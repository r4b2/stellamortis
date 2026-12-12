class_name GameServer
extends Node
## The authoritative game (PLAN §4.1): solo, host and dedicated all run this. netfox runs the
## tick loop (NetworkEvents starts it with the server) and rolls players back when late input
## arrives; this node admits players and spawns them once their clock is in sync.
##
## Players reach it over ENet by address, or, with a lobby URL, over WebRTC by room code
## (player host, PLAN §4.7): then the server opens the room and keeps it open while it runs, so
## friends can join any time.

## Players in one game. netfox's server-side rollback (GDScript) holds 30 ticks per second
## with 6 on one core; 8 and more fell behind for good (PLAN M7, §8).
const MAX_PLAYERS := 6
## A solo server exits when its player leaves, or if nobody joined within this many seconds.
const SOLO_JOIN_TIMEOUT := 20.0
## The same through a lobby room, which takes longer to set up.
const ROOM_JOIN_TIMEOUT := 60.0
## Seconds before opening a new room after the lobby was lost.
const LOBBY_RETRY := 10.0
## Seconds without a ping from a player before it is dropped. Clients ping every second; a
## crashed one or one that lost its network would otherwise stand there until ENet or WebRTC
## time out (up to 30 s). Generous, so a client's long first frame (shader compiles) is no drop.
const SILENT_DROP := 10.0
## Seconds between world autosaves; a crash loses at most this much of the world.
const AUTOSAVE := 300.0
## A player's character is sent at most this often (seconds).
const CHARACTER_EVERY := 1.0
## Seconds between world time updates to the clients (Net.world_time).
const WORLD_TIME_EVERY := 10.0

var net: Net
var solo := false
## Debug: answer every client's debug map request (--debug-map); else only the host's.
var debug_map := false
## The address the ENet server listens on: "*" is every interface. Solo and the test tools
## use 127.0.0.1, so the operating system's firewall has nothing to ask about.
var bind_ip := "*"
## Debug: where players spawn instead of the ring around the arrival gate (--spawn=x,y,z).
var spawn_at: Variant = null
## Debug: more spawn points (--spawn=x,y,z;x,y,z), handed out to players in turn (load test).
var spawn_list: Array[Vector3] = []
## The seed the world is generated from (--seed=N, random without) and its name (--world).
var world_seed := randi()
## An empty name means no world file: nothing is loaded or saved (tests, quick games). With a
## name, `user://worlds/<name>.json` continues the world and is written every AUTOSAVE seconds
## and on every normal exit.
var world_name := ""
## Debug: players spawn inside the ring of the first realm's boss site, so the Warden rises at
## once (--encounter=boss).
var spawn_at_boss := false
## Debug (--debug-loot): a row of items ahead of every joining player; "open" also opens the
## chests after two seconds.
var debug_loot := ""
## Debug (--debug-bag): joining players get a mixed bag and the gear is worn in part.
var debug_bag := false
## Debug (--debug-belt, M53): joining players carry throwables in hotbar cells 3 to 5, fire bolts
## and a few cures.
var debug_belt := false
## Debug (--debug-smith, M59): joining players carry iron scrap, wood and two runes, and their
## main hand has two sockets (the `smith` bot goal, screenshots of the station panels).
var debug_smith := false
## Debug (--debug-build, M67): joining players carry wood, stone, hide and iron scrap (the `build`
## bot goal, screenshots of build mode).
var debug_build := false
## Debug (--debug-level=N): joining players reach level N and take the first perks they can.
var debug_level := 0
## Debug (--debug-wield=ITEM): joining players wield ITEM (set 1, or set 2 when it shoots), for
## screenshots of a weapon's moves (M48).
var debug_wield: StringName = &""
## Debug (--debug-shrine[=lit]): players spawn 6 m before the first realm's shrine 1, facing it;
## "lit" lights it first (screenshots of M52).
var debug_shrine := ""
## Debug (--debug-marks): shared pins around the arrival and pings every 6 s (screenshots).
var debug_marks := false
## Debug (--debug-chat): a few chat lines from "debug" at join (screenshots).
var debug_chat := false
## Debug (--debug-status=KIND, M50): every body keeps that Status.Kind running and the other
## meters half full (screenshots); -1 off.
var debug_status := -1
## Debug (--debug-gates, M73): every boss counts as fallen from the start, so every realm gate is
## open (the world save keeps that: use a throwaway world).
var debug_gates := false
## Debug (--debug-animals=SECONDS, M76): an animal dies that long after the server started.
var debug_animals := 0.0
var debug_animals_mode := "run"
## Opens a room in this lobby and takes players over WebRTC instead of ENet.
var lobby_url := ""
## Where the room code goes once the room is open ("!reason" if it can't be), for the host's
## client that spawned this server.
var room_file := ""
## The lobby room code, "" without one.
var room := ""
var _rtc: WebRTCMultiplayerPeer

var _world: World
var _inventories: Inventories
var _leveling: Leveling
var _looting: Looting
var _graves: Graves
var _party: Party
## Peer id -> true for inventories changed since their character was sent.
var _character_dirty := {}
## Peer id -> Time.get_ticks_msec() of the last character sent.
var _character_sent := {}
var _spawned := 0
var _names := {}
## Peer ids whose client has built the world (Net.world_ready).
var _built := {}
## Peer id -> Time.get_ticks_msec() of its last ping, for players in the world.
var _heard := {}
var _ever_joined := false
## The first player that joined: the host of a hosted game, the only one when solo.
var _host_id := 0
var _started_ms := 0
var _loop_began := 0
## A file whose appearance makes the server quit (tools/playtest.py), from STELLAMORTIS_STOP_FILE.
var _stop_file := OS.get_environment("STELLAMORTIS_STOP_FILE")
var _stats_ticks := 0
var _stats_ms := 0.0
var _stats_sum_ms := 0.0
var _stats_loops := 0
var _stats_at := 0
## Ticks netfox resimulated in rollback, summed over the second (debug builds only).
var _stats_rollback_ticks := 0
var _profile: RollbackProfile


func _init() -> void:
	name = "Game"


func start(port: int) -> void:
	_world = World.new(false)
	add_child(_world)
	var saved := {}
	if world_name != "":
		saved = WorldSave.read(world_name)
	if not saved.is_empty():
		if int(saved["seed"]) != world_seed:
			print("World %s continues with its saved seed %d" % [world_name, int(saved["seed"])])
		world_seed = int(saved["seed"])
	_world.build(world_seed, world_name)
	_world.add_spawner()
	if not saved.is_empty():
		WorldSave.restore(saved, _world)
	if debug_gates:
		_world.clear_encounters()
	_inventories = Inventories.new()
	_inventories.net = net
	_inventories.world = _world
	_inventories.changed.connect(
		func(id: int, cells: Dictionary) -> void:
			net.inventory_changed.rpc_id(id, cells)
			_character_dirty[id] = true
	)
	add_child(_inventories)
	_leveling = Leveling.new()
	_leveling.world = _world
	_leveling.inventories = _inventories
	_leveling.changed.connect(
		func(id: int) -> void:
			var now := _leveling.progress(id)
			net.progress.rpc_id(id, now["level"], now["xp"], now["perks"])
			_character_dirty[id] = true
	)
	_leveling.leveled.connect(
		func(id: int, level: int) -> void:
			for peer: int in _heard:
				net.leveled.rpc_id(peer, id, level)
	)
	_world.spawner.killed.connect(_leveling.on_kill)
	_leveling.notice.connect(func(id: int, text: String) -> void: net.notice.rpc_id(id, text))
	net.perk_intent_received.connect(
		func(id: int, op: int, perk: String) -> void:
			if _heard.has(id):
				_leveling.want(id, op, perk)
	)
	add_child(_leveling)
	_looting = Looting.new()
	_looting.world = _world
	_looting.inventories = _inventories
	_looting.leveling = _leveling
	if not saved.is_empty():
		_looting.objects = WorldObjects.from_dict(saved.get("objects"))
		_looting.world_seconds = WorldSave.seconds_of(saved)
	_looting.added.connect(
		func(object_id: int, data: Dictionary) -> void:
			for id: int in _heard:
				net.object_added.rpc_id(id, object_id, data)
	)
	_looting.removed.connect(
		func(object_id: int, by: int) -> void:
			for id: int in _heard:
				net.object_removed.rpc_id(id, object_id, by)
	)
	_looting.updated.connect(
		func(object_id: int, data: Dictionary) -> void:
			for id: int in _heard:
				net.object_updated.rpc_id(id, object_id, data)
	)
	_looting.toast.connect(
		func(id: int, item: StringName, count: int, rarity: int) -> void:
			net.item_toast.rpc_id(id, String(item), count, rarity)
	)
	_looting.notice.connect(func(id: int, text: String) -> void: net.notice.rpc_id(id, text))
	add_child(_looting)
	_graves = Graves.new()
	_graves.world = _world
	_graves.inventories = _inventories
	_graves.looting = _looting
	_graves.leveling = _leveling
	add_child(_graves)
	_party = Party.new()
	_party.net = net
	_party.players = _world.players
	_party.names = _names
	_party.encounters = _world.encounters
	if not saved.is_empty():
		_party.pins = Party.pins_from(saved.get("pins"))
	add_child(_party)
	_world.shrines.net = net
	_world.shrines.inventories = _inventories
	_world.shrines.lighted.connect(_leveling.on_lit)
	_world.shrines.server = true
	if not saved.is_empty():
		_world.shrines.lit = Shrines.lit_from(saved.get("shrines"))
	_world.places.net = net
	_world.places.server = true
	if not saved.is_empty():
		_world.places.found = Places.found_from(saved.get("places"))
	_world.gathering.net = net
	_world.gathering.looting = _looting
	_world.gathering.server = true
	WorldSave.restore_nodes(saved, _world.gathering)
	NetworkRollback.after_process_tick.connect(_world.gathering.after_tick)
	_add_building(saved)
	_add_animals(saved)
	var crafting := Crafting.new()
	crafting.world = _world
	crafting.inventories = _inventories
	crafting.notice.connect(func(id: int, text: String) -> void: net.notice.rpc_id(id, text))
	add_child(crafting)
	net.craft_requested.connect(
		func(id: int, recipe_id: String) -> void:
			if _heard.has(id):
				crafting.craft(id, StringName(recipe_id))
	)
	var smithing := Smithing.new()
	smithing.world = _world
	smithing.inventories = _inventories
	smithing.notice.connect(func(id: int, text: String) -> void: net.notice.rpc_id(id, text))
	smithing.smithed.connect(
		func(id: int, op: int, cell: int) -> void: net.smithed.rpc_id(id, op, cell)
	)
	add_child(smithing)
	net.smith_requested.connect(
		func(id: int, op: int, cell: int, arg: int) -> void:
			if _heard.has(id):
				smithing.smith(id, op, cell, arg)
	)
	if debug_marks:
		_debug_marks()
	if debug_status >= 0:
		NetworkRollback.after_process_tick.connect(_debug_status)
	if Downed.debug_alone:
		NetworkRollback.after_process_tick.connect(_debug_downed)
	if world_name != "":
		var timer := Timer.new()
		timer.wait_time = AUTOSAVE
		timer.autostart = true
		timer.timeout.connect(save_world)
		add_child(timer)
	var clock := Timer.new()
	clock.wait_time = WORLD_TIME_EVERY
	clock.autostart = true
	clock.timeout.connect(
		func() -> void:
			for id: int in _names:
				net.world_time.rpc_id(id, _looting.world_seconds)
	)
	add_child(clock)
	net.pickup_requested.connect(
		func(id: int, object_id: int) -> void:
			if _heard.has(id):
				_looting.pickup(id, object_id)
	)
	net.emote_requested.connect(
		func(id: int, emote: int) -> void:
			if _heard.has(id):
				_party.want_emote(id, emote)
	)
	net.sheathe_requested.connect(
		func(id: int, on: bool) -> void:
			if _heard.has(id):
				_party.want_sheathe(id, on)
	)
	net.mark_requested.connect(
		func(id: int, kind: int, at: Vector3, enemy: int) -> void:
			if _heard.has(id):
				_party.want_mark(id, kind, at, enemy)
	)
	net.pin_add_requested.connect(
		func(id: int, at: Vector3, icon: int, label: String) -> void:
			if _heard.has(id):
				_party.want_pin(id, at, icon, label, _names[id])
	)
	net.pin_remove_requested.connect(
		func(id: int, pin_id: int) -> void:
			if _heard.has(id):
				_party.drop_pin(id, pin_id)
	)
	net.say_requested.connect(
		func(id: int, text: String) -> void:
			if _heard.has(id):
				_party.want_say(id, _names[id], text)
	)
	net.shrine_use_requested.connect(
		func(id: int, key: String) -> void:
			if _heard.has(id):
				_world.shrines.use(id, key)
	)
	net.travel_requested.connect(
		func(id: int, key: String) -> void:
			if _heard.has(id):
				_world.shrines.travel(id, key)
	)
	net.open_object_requested.connect(
		func(id: int, object_id: int) -> void:
			if _heard.has(id):
				_looting.open(id, object_id)
	)
	if lobby_url != "":
		_rtc = WebRTCMultiplayerPeer.new()
		var rtc_err := _rtc.create_server()
		if rtc_err != OK:
			_room_failed("WebRTC is not available (%s)" % error_string(rtc_err))
			return
		multiplayer.multiplayer_peer = _rtc
		_open_room()
	else:
		var peer := ENetMultiplayerPeer.new()
		# Room for a few more connections than players, so the ones over get told why.
		peer.set_bind_ip(bind_ip)
		var err := peer.create_server(port, MAX_PLAYERS + 2)
		if err != OK:
			push_error("Could not open port %d: %s" % [port, error_string(err)])
			_quit(1)
			return
		multiplayer.multiplayer_peer = peer
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.peer_connected.connect(
		func(id: int) -> void: Net.keep_throttle_open(multiplayer.multiplayer_peer, id)
	)
	net.hello_received.connect(_on_hello)
	net.pinged.connect(_on_ping)
	net.cleared_camps_requested.connect(_on_cleared_camps_requested)
	net.world_ready_received.connect(
		func(id: int) -> void:
			if _names.has(id):
				_built[id] = true
	)
	NetworkTime.before_tick_loop.connect(func() -> void: _loop_began = Time.get_ticks_usec())
	NetworkTime.after_tick_loop.connect(_track_stats)
	NetworkTime.on_tick.connect(func(_delta: float, _tick: int) -> void: _stats_ticks += 1)
	_started_ms = Time.get_ticks_msec()
	_stats_at = _started_ms
	EventLog.open(OS.get_environment("STELLAMORTIS_EVENT_LOG"), true)
	if OS.has_environment("STELLAMORTIS_SERVER_STATS"):
		_profile = RollbackProfile.new()
		_profile.attach()
	if lobby_url == "":
		print("Server listening on port %d%s" % [port, " (solo)" if solo else ""])


## Connects to the lobby and opens a room for the WebRTC peer.
func _open_room() -> void:
	var lobby := LobbyClient.new()
	add_child(lobby)
	lobby.room_opened.connect(
		func(code: String) -> void:
			room = code
			print("Room %s" % code)
			_write_room_file(code)
			for id: int in _names:
				net.room.rpc_id(id, code)
	)
	lobby.failed.connect(
		func(reason: String) -> void:
			lobby.queue_free()
			if room == "":
				_room_failed(reason)
				return
			# Players already in stay connected; new ones need the new code.
			push_warning("Lost the lobby (%s), new room in %d s" % [reason, LOBBY_RETRY])
			room = ""
			get_tree().create_timer(LOBBY_RETRY).timeout.connect(_open_room)
	)
	lobby.host(lobby_url, _rtc)


## The first room could not be opened: nobody can join, so give up.
func _room_failed(reason: String) -> void:
	push_error("Cannot open a room: %s" % reason)
	_write_room_file("!" + reason)
	get_tree().quit(1)


func _write_room_file(text: String) -> void:
	if room_file == "":
		return
	var file := FileAccess.open(room_file, FileAccess.WRITE)
	if file:
		file.store_string(text)


## Writes the world file (nothing without a world name).
func save_world() -> void:
	if world_name == "" or _world == null or _looting == null:
		return
	var data := WorldSave.capture(
		_world,
		_looting.objects,
		_looting.world_seconds,
		_party.pins_to_list(),
		_world.shrines.lit_to_list(),
		_world.gathering.felled,
		_world.building.pieces
	)
	data["places"] = _world.places.to_list()
	data["animals"] = _world.animals.to_save()
	if not WorldSave.write(world_name, data):
		push_error("Could not save world %s" % world_name)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		save_world()
		EventLog.close()


## Quits after saving the world.
func _quit(code := 0) -> void:
	save_world()
	EventLog.close()
	get_tree().quit(code)


## Sends a player's character to its client.
func _send_character(id: int) -> void:
	var inv := _inventories.inventory(id)
	if inv == null:
		return
	_character_dirty.erase(id)
	_character_sent[id] = Time.get_ticks_msec()
	var data := {
		"id": _inventories.player_id(id),
		"name": _names.get(id, ""),
		"inventory": inv.to_dict(),
		"progress": _leveling.progress(id),
	}
	net.character.rpc_id(id, data)


func _process(_delta: float) -> void:
	_drop_silent()
	# tools/playtest.py stops the server cleanly (a kill would lose the event log's last 2 s).
	if _stop_file != "" and Engine.get_process_frames() % 30 == 0:
		if FileAccess.file_exists(_stop_file):
			_quit()
	var now := Time.get_ticks_msec()
	for id: int in _character_dirty.keys():
		if _heard.has(id) and now - _character_sent.get(id, 0) >= CHARACTER_EVERY * 1000:
			_send_character(id)
	var wait := ROOM_JOIN_TIMEOUT if lobby_url != "" else SOLO_JOIN_TIMEOUT
	if solo and not _ever_joined and Time.get_ticks_msec() - _started_ms > wait * 1000:
		print("Nobody joined, exiting")
		_quit()


func _track_stats() -> void:
	var took := (Time.get_ticks_usec() - _loop_began) / 1000.0
	_stats_ms = maxf(_stats_ms, took)
	_stats_sum_ms += took
	_stats_loops += 1
	if NetworkPerformance.is_enabled():
		_stats_rollback_ticks += NetworkPerformance.get_rollback_ticks()
	var now := Time.get_ticks_msec()
	if now - _stats_at < 1000:
		return
	var average := _stats_sum_ms / maxi(_stats_loops, 1)
	var seconds := (now - _stats_at) / 1000.0
	var tps := _stats_ticks / seconds
	var out_kbps := 0.0
	var in_kbps := 0.0
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet and enet.host and not _names.is_empty():
		var sent := enet.host.pop_statistic(ENetConnection.HOST_TOTAL_SENT_DATA)
		var received := enet.host.pop_statistic(ENetConnection.HOST_TOTAL_RECEIVED_DATA)
		out_kbps = sent / 1000.0 / seconds / _names.size()
		in_kbps = received / 1000.0 / seconds / _names.size()
	if not _names.is_empty():
		net.server_stats.rpc(tps, _stats_ms, average, out_kbps)
	if EventLog.server:
		(
			EventLog
			. emit_now(
				"stats",
				{
					"players": _names.size(),
					"tps": snappedf(tps, 0.1),
					"tick_avg_ms": snappedf(average, 0.01),
					"tick_max_ms": snappedf(_stats_ms, 0.01),
					"resim_ticks":
					snappedf(float(_stats_rollback_ticks) / maxi(_stats_loops, 1), 0.1),
					"out_kbps": snappedf(out_kbps, 0.01),
					"in_kbps": snappedf(in_kbps, 0.01),
					"awake": _awake_slots(),
				}
			)
		)
	if OS.has_environment("STELLAMORTIS_SERVER_STATS"):
		# One parseable line per second (tools/run_load_test.py reads it).
		print(
			(
				(
					"stats players=%d tps=%.1f tick_avg_ms=%.2f tick_max_ms=%.2f resim_ticks=%.1f"
					+ " out_kbps_per_player=%.2f in_kbps_per_player=%.2f awake=%d %s"
				)
				% [
					_names.size(),
					tps,
					average,
					_stats_ms,
					float(_stats_rollback_ticks) / maxi(_stats_loops, 1),
					out_kbps,
					in_kbps,
					_awake_slots(),
					_profile.take(),
				]
			)
		)
	_stats_rollback_ticks = 0
	_stats_ticks = 0
	_stats_ms = 0.0
	_stats_sum_ms = 0.0
	_stats_loops = 0
	_stats_at = now


func _on_hello(
	id: int, version: int, player_name: String, character: Dictionary, player_id: String, pick: int
) -> void:
	if version != Net.PROTOCOL_VERSION:
		net.reject.rpc_id(id, "Game version %d, server runs %d" % [version, Net.PROTOCOL_VERSION])
		return
	if _names.has(id):
		return
	if _names.size() >= MAX_PLAYERS:
		net.reject.rpc_id(id, "The game is full (%d players)" % MAX_PLAYERS)
		return
	_names[id] = player_name.substr(0, 24)
	_ever_joined = true
	if _host_id == 0:
		_host_id = id
	if room != "":
		net.room.rpc_id(id, room)
	# The client builds the world from the seed before anything is spawned for it.
	net.world_time.rpc_id(id, _looting.world_seconds)
	net.world.rpc_id(id, world_seed, world_name)
	while not _built.has(id):
		await net.world_ready_received
		if not _names.has(id):
			return
	# netfox needs the client's clock in sync before it can take part in rollback.
	while not NetworkTime.is_client_synced(id):
		await NetworkTime.after_client_sync
		if not _names.has(id):
			return
	# The shrine this character last rested at in this world (M52), when it is lit here.
	var debug_site: ShrineSite = null
	if debug_shrine != "":
		debug_site = ShrineSite.all(Layout.start_realm(), world_seed)[1]
		if debug_shrine == "lit":
			_world.shrines.lit[debug_site.key()] = true
	var shrine: Variant = CharacterSave.shrines_of(character.get("shrines")).get(str(world_seed))
	_world.shrines.join(id, shrine if shrine is String else "")
	_world.places.join(id)
	_world.gathering.join(id)
	_world.animals.join(id)
	# M67: an owned bed is where the player wakes (Shrines.spawn_of asks Building first).
	_world.building.join(id, CharacterSave.clean_id(player_id))
	var at := Shrines.spawn_of(_world.shrines, id)
	if not spawn_list.is_empty():
		at = spawn_list[_spawned % spawn_list.size()]
		_spawned += 1
	if spawn_at is Vector3:
		at = spawn_at
	if spawn_at_boss:
		at = _world.encounter.site.ring_spot(id)
	if debug_site != null:
		var ahead := SimPlayer._tangent(Vector3.BACK, debug_site.direction)
		var toward := (debug_site.position - ahead * 6.0 - debug_site.realm.center).normalized()
		at = Terrain.surface(debug_site.realm, world_seed, toward) + toward * Layout.ARRIVAL_LIFT
	# The ground under the spawn stands before the body does (a debug spawn may be elsewhere).
	_world.chunks.ensure_around(at)
	# What cannot be read as an inventory starts as a new character (kit plus spares).
	var inventory := Inventory.for_character(character)
	if debug_bag:
		inventory = _debug_inventory()
	if debug_belt:
		inventory.cells[3] = Inventory.Stack.new(&"flask_frost", 5)
		inventory.cells[4] = Inventory.Stack.new(&"pot_fire", 5)
		inventory.cells[5] = Inventory.Stack.new(&"jar_poison", 5)
		inventory.cells[6] = Inventory.Stack.new(&"salve", 3)
		inventory.cells[7] = Inventory.Stack.new(&"antidote", 3)
		inventory.cells[Inventory.Cell.BOLTS] = Inventory.Stack.new(&"bolt_fire", 30)
	if debug_smith:
		_debug_smith(inventory)
	if debug_build:
		for entry: Array in [[&"wood", 120], [&"stone", 40], [&"hide", 8], [&"iron_scrap", 10]]:
			inventory.add(entry[0], entry[1])
	if debug_wield != &"" and Items.by_id(debug_wield) != null:
		var ranged := Items.by_id(debug_wield).slot == ItemDef.Slot.RANGED
		var cell := Inventory.Cell.RANGED if ranged else Inventory.Cell.MAIN
		inventory.cells[cell] = Inventory.Stack.new(debug_wield, 1)
		if Combat.weapon_type(Items.index(debug_wield)).two_handed and not ranged:
			inventory.cells[Inventory.Cell.OFF] = null
	_inventories.add_peer(id, inventory, CharacterSave.clean_id(player_id))
	_leveling.add_peer(id, CharacterSave.progress_of(character.get("progress")))
	if debug_level > 1:
		_leveling.debug_raise(id, debug_level)
	_world.spawn_player(id, _names[id], at, clampi(pick, -1, Gear.PLAYER_BODIES.size() - 1))
	net.inventory_snapshot.rpc_id(id, _inventories.snapshot(id))
	var progress := _leveling.progress(id)
	net.progress.rpc_id(id, progress["level"], progress["xp"], progress["perks"])
	net.objects_snapshot.rpc_id(id, _looting.snapshot())
	_heard[id] = Time.get_ticks_msec()
	_party.join(id)
	if debug_chat:
		for line: Array in [
			["debug", Emoji.expand("Torches lit at the gate :fire:")],
			["debug", Emoji.expand("Bring the crossbow, the Warden is near :skull: :sword:")],
			["", "debug fell"],
			["debug", Emoji.expand("Healing is thin :potion: share it :heart:")],
		]:
			net.said.rpc_id(id, line[0], line[1])
	print("%s joined (%d)" % [_names[id], id])
	EventLog.emit_now("join", {"peer": id, "name": _names[id], "at": at})
	if debug_loot != "":
		var body := _world.player(id)
		_looting.debug_pile(body.global_position, body.up, SimPlayer._tangent(body.facing, body.up))
		if debug_loot == "open":
			get_tree().create_timer(2.0).timeout.connect(_looting.debug_open_chests)
	_tell_others(id, "%s joined" % _names[id])


## Three shared pins around the arrival, and every 6 s a ground ping and one on a dummy, said by
## the first player (screenshots).
func _debug_marks() -> void:
	var realm := Layout.start_realm()
	for entry: Array in [
		[40.0, 10.0, Party.PinIcon.CAMP, "old camp"],
		[-30.0, 25.0, Party.PinIcon.DANGER, ""],
		[15.0, -45.0, Party.PinIcon.HOME, "home"]
	]:
		var at: Vector3 = Layout.arrival_spot(realm, entry[0], entry[1])[0]
		_party.pins[_party.pins.size() + 1] = Party.pin_of(
			{"at": at, "icon": entry[2], "label": entry[3], "by": "debug"}
		)
	var timer := Timer.new()
	timer.wait_time = 6.0
	timer.autostart = true
	timer.timeout.connect(
		func() -> void:
			if _host_id == 0:
				return
			var ground: Vector3 = Layout.arrival_spot(realm, 5.0, -4.0)[0]
			_party.relay(&"marked", [_host_id, Party.Mark.LOOK, ground, -1])
			_party.relay(&"marked", [-1, Party.Mark.ENEMY, Layout.dummy_post(1)[0], 1])
	)
	add_child(timer)


## A bag with a bit of everything and a few worn pieces (screenshots).
func _debug_inventory() -> Inventory:
	var inventory := Inventory.starting_kit()
	for entry: Array in [
		[&"bandage", 6],
		[&"sword_runed", 1],
		[&"axe_bronze", 1],
		[&"shield_iron", 1],
		[&"helm_leather", 1],
		[&"chest_chain", 1],
		[&"legs_barrow", 1],
		[&"ring_ember", 1],
		[&"charm_bone", 1],
		[&"crossbow_ash", 1],
		[&"greatsword", 1],
		[&"mace_iron", 1],
		[&"spear_ash", 1],
		[&"daggers_seax", 1],
		[&"bow_yew", 1],
		[&"hide", 14],
		[&"iron_scrap", 33],
		[&"bone", 9],
		[&"ember", 2],
		[&"bolt", 12],
	]:
		inventory.add(entry[0], entry[1])
	for stack in Looting.debug_stacks():
		inventory.add_stack(stack)
	inventory.equip(3)
	inventory.equip(4)
	return inventory


func _on_cleared_camps_requested(id: int, realm_id: String) -> void:
	if _heard.has(id) and (debug_map or (solo and id == _host_id)):
		net.cleared_camps.rpc_id(
			id, _world.spawner.cleared_camps(StringName(realm_id), NetworkTime.tick)
		)


func _on_ping(id: int, sent: int) -> void:
	if _heard.has(id):
		_heard[id] = Time.get_ticks_msec()
	net.pong.rpc_id(id, sent)


## Drops players that went quiet (SILENT_DROP); peer_disconnected then finds them gone.
func _drop_silent() -> void:
	var now := Time.get_ticks_msec()
	for id: int in _heard.keys():
		if now - _heard[id] > SILENT_DROP * 1000:
			print("%s went silent (%d)" % [_names.get(id, "?"), id])
			EventLog.emit_now("leave", {"peer": id, "name": _names.get(id, "?"), "why": "silent"})
			_send_character(id)
			_heard.erase(id)
			_party.leave(id)
			_tell_others(id, "%s lost the connection" % _names.get(id, "A player"))
			_names.erase(id)
			_remove_player(id)
			multiplayer.multiplayer_peer.disconnect_peer(id)


## A HUD line and a chat line for every player in the world but this one.
func _tell_others(id: int, text: String) -> void:
	_party.say("", text, Time.get_ticks_msec(), id)
	for other: int in _heard:
		if other != id:
			net.notice.rpc_id(other, text)


func _on_peer_disconnected(id: int) -> void:
	if not _names.has(id):
		return
	_party.leave(id)
	print("%s left (%d)" % [_names[id], id])
	EventLog.emit_now("leave", {"peer": id, "name": _names[id], "why": "left"})
	if _heard.has(id):
		_heard.erase(id)
		_tell_others(id, "%s left" % _names[id])
	_names.erase(id)
	_remove_player(id)


func _remove_player(id: int) -> void:
	_built.erase(id)
	_world.shrines.leave(id)
	_world.places.leave(id)
	_world.gathering.leave(id)
	_world.animals.leave(id)
	_world.building.leave(id)
	_inventories.remove_peer(id)
	_leveling.remove_peer(id)
	_character_dirty.erase(id)
	_character_sent.erase(id)
	var player := _world.player(id)
	if player:
		player.queue_free()
	if solo and _names.is_empty():
		_quit()


## Pool slots that are awake (not hidden), for the stats line.
func _awake_slots() -> int:
	var awake := 0
	for i in World.POOL:
		awake += int(_world.pool_slot(i).action != Enemy.Action.HIDDEN)
	return awake


## --debug-downed (M56): fells every standing player (screenshots of the downed look).
func _debug_downed(_tick: int) -> void:
	for node in get_tree().get_nodes_in_group(SimPlayer.GROUP):
		var player := node as SimPlayer
		if player.action == SimPlayer.Action.NONE and player.invulnerable == 0:
			Downed.fall(player)


## --debug-status: after every rollback step (before netfox records it), like Inventories.
func _debug_status(_tick: int) -> void:
	var bodies := get_tree().get_nodes_in_group(SimPlayer.GROUP)
	bodies.append_array(get_tree().get_nodes_in_group(Enemy.GROUP))
	for body in bodies:
		var meters: PackedInt32Array = body.get("status_meter")
		var left: PackedInt32Array = body.get("status_left")
		for kind in Status.COUNT:
			if kind != debug_status:
				meters[kind] = Status.FULL / 2
		if left[debug_status] < Combat.TICKRATE:
			left[debug_status] = Status.ticks_of(debug_status, Tuning.data())


## --debug-smith: materials for the smithy's first levels, two runes, sockets on the main hand.
func _debug_smith(inventory: Inventory) -> void:
	inventory.add(&"iron_scrap", 20)
	inventory.add(&"wood", 10)
	inventory.add(&"rune_fire", 1)
	inventory.add(&"rune_stone", 1)
	var main := inventory.at(Inventory.Cell.MAIN)
	if main != null and Upgrades.socketable(Items.by_id(main.id)):
		main.sockets = Upgrades.MAX_SOCKETS


## M67: built pieces, from the world file, and the intents that change them.
func _add_building(saved: Dictionary) -> void:
	var building := _world.building
	building.net = net
	building.inventories = _inventories
	building.looting = _looting
	building.server = true
	building.restore(Pieces.from_dict(saved.get("pieces")))
	net.build_requested.connect(
		func(id: int, piece_id: String, at: Transform3D) -> void:
			if _heard.has(id):
				building.place(id, StringName(piece_id), at)
	)
	net.unbuild_requested.connect(
		func(id: int, piece: int) -> void:
			if _heard.has(id):
				building.remove(id, piece)
	)
	net.use_piece_requested.connect(
		func(id: int, piece: int) -> void:
			if _heard.has(id):
				building.use(id, piece)
	)


## M76: the wild animals run on the server (Animals), their kills kept in the world file.
func _add_animals(saved: Dictionary) -> void:
	var animals := _world.animals
	animals.net = net
	animals.looting = _looting
	animals.server = true
	animals.debug_kill_at = debug_animals
	animals.debug_mode = debug_animals_mode
	animals.restore(saved.get("animals"))
	NetworkRollback.after_process_tick.connect(animals.after_tick)
