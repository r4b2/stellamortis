class_name GameClient
extends Node3D
## A player's side of the game (PLAN §4.3). netfox predicts the own player from its input and
## rolls it back on server state, and interpolates every player between ticks; this node fills
## the input, follows the own player with the camera and runs the bot and screenshot modes.
## It reaches the server over ENet by address (solo, --connect) or over WebRTC by lobby room
## code (player host, PLAN §4.7).

signal left(reason: String)
## The own player is in the world (the main menu waits for it).
signal entered
## The own inventory changed (the snapshot or a delta from the server).
signal inventory_updated

## Which input `_read_controls` reads (see input_scope).
enum InputScope { NONE, WALK, FULL }

## Seconds without a word from the server before the HUD warns, and before giving up.
const SILENT_WARN := 2.0
const SILENT_LEAVE := 8.0
## Grass, ferns and bushes lean away from bodies within this many meters (M45, `benders`).
const BEND_RADIUS := 0.9
## Other bodies farther than this from the own player bend nothing.
const BEND_REACH := 30.0
## Meters from a drop or chest within which a ping says "loot" (M54).
const LOOT_PING_REACH := 1.5

var net: Net
var player_name := "player"
var bot := false
## Bot: players (itself included) it has to see move before it may pass.
var bot_expect := 1
## Bot: seconds to run at least.
var bot_duration := 5.0
## Bot: "" walks and runs through everything; "shoot" stands, aims where the camera looks and
## fires full draws (screenshots).
var bot_plan := ""
## Bot: a skill of data/bots/ (novice, average, good, expert) plays like a person instead of a
## plan, towards the goal (camp, boss, roam, dummy, follow); its randomness comes from bot_seed;
## the role "ranged" fights with the crossbow.
var bot_skill := ""
var bot_goal := "camp"
var bot_seed := 0
var bot_role := ""
## Saves a PNG of the screen here after screenshot_delay seconds, then quits (visual checks).
var screenshot_path := ""
var screenshot_delay := 4.0
## How many screenshots, 50 ms apart (PATH gets _0, _1, ... before .png when more than one).
var screenshot_frames := 1
## A preset name for this run only (--graphics), "" for the saved one.
var graphics := ""
## Camera yaw and pitch in degrees to start with (screenshots), null for the default.
var look: Variant = null
## Opens the map at the start and keeps it open (--map): "" no, "full" the whole realm, else the
## meters across.
var map_start := ""
## Opens the inventory panel a second after the start (--inventory).
var inventory_start := false
var chat_start := ""
## The cell the panel's cursor starts on when opened by --inventory.
var inventory_cursor := 0
## An emote title the own player plays once it stands, or "wheel" to open the wheel (--emote,
## screenshots).
var emote_start := ""
## Leaves the mouse free until a click in the window (--no-grab, and every --screenshot run).
var no_grab := false

var me: SimPlayer
## The own inventory as the server last said (read only: the panel shows it, intents change it).
var inventory := Inventory.new()
var ping_ms := 0
var server_tps := 0.0
var server_tick_ms := 0.0
var server_tick_avg_ms := 0.0
var server_out_kbps := 0.0
## Player host: the room code friends join with, "" without one.
var room := ""
## World seconds (time of day, weather): the server's (Net.world_time), run on locally between.
## Never the client's own clock: a solo server's time stands still while nobody plays.
var world_seconds := 0.0
## The server has said the world time at least once.
var world_time_heard := false
## An hour the view's time of day stands at (--time, screenshots), null to follow the server.
var time_pin: Variant = null
## [kind, strength] the view's weather stands at (--weather, screenshots), null to follow it.
var weather_pin: Variant = null
## Over WebRTC: the lobby that set up the connection.
var lobby: LobbyClient
## Debug: only relay ICE candidates (LobbyClient.relay_only).
var relay_only := false
## This client opened the room it joins (--host or Host in the menu): when the server goes, it
## is not "the host left".
var hosting := false
## How the game was started: "solo", "host", "join" or "connect" (Presence shows it).
var mode := "solo"

var _world: World
var _rig: CameraRig
## Set by leave(): the disconnect that follows is ours, not a lost server.
var _leaving := false
## When the server was last heard from (pong or stats), 0 before the first. A server that
## crashed or a host that lost its network sends nothing, and ENet or WebRTC take up to 30 s to
## notice: after SILENT_WARN the HUD says so, after SILENT_LEAVE the game ends.
var _heard_ms := 0
var _overlay: DebugOverlay
var _hud: Hud
var _pause: PauseMenu
var _map: MapPanel
## Whether the server's snapshot arrived: before it the character file must not be written.
var _have_inventory := false
var _panel: InventoryPanel
var _objects: ObjectsView
## The planet's wind (Sounds.ambience).
var _ambience: AudioStreamPlayer
var _weather: WeatherView
var _ambient: AmbientEffects
var _started_ms := 0
## The weapon picked with 1, 2 or the wheel (SimPlayer.Weapon).
var _wanted_weapon := 0
## Bot: peer id -> where it first saw that player; ids it saw move are in _seen_moved.
var _first_seen := {}
## Debug (STELLAMORTIS_SNAP_LOG=1): prints when the own player jumps between ticks.
var _snap_log := OS.get_environment("STELLAMORTIS_SNAP_LOG") == "1"
var _snap_tick := -1
var _snap_at := Vector3.ZERO
## Event log: input changes and corrections since the last per-second line.
var _inputs := 0
var _snaps := 0
var _last_buttons := 0
var _last_move := Vector2.ZERO
var _seen_moved := {}
## Bot: where it first stood, and whether it has been 4 m away from there since (a respawn
## near the spawn must not undo that).
var _bot_start: Variant = null
var _bot_moved := false
## Bot: how far its inventory exercise got (take the shield off, put it on again).
var _bot_gear_step := 0
var _brain: BotBrain
## Pings and pins heard (M54).
var _marks := Marks.new()
## Bot: the death (SimPlayer.respawns) it last pinged "help" for.
var _helped := -1
## --emote: seconds the own player has stood still so far.
var _emote_wait := 0.0


func _init() -> void:
	name = "Game"


func _ready() -> void:
	_world = World.new(true)
	add_child(_world)
	_world.player_spawned.connect(_on_player_spawned)
	Graphics.load_saved()
	if graphics != "":
		Graphics.preset = maxi(0, Graphics.NAMES.find(graphics.capitalize())) as Graphics.Preset
	Graphics.apply(get_viewport(), _world.arena)
	_rig = CameraRig.new()
	add_child(_rig)
	_hud = Hud.new()
	add_child(_hud)
	_objects = ObjectsView.new()
	_objects.world = _world
	add_child(_objects)
	_overlay = DebugOverlay.new()
	_overlay.client = self
	add_child(_overlay)
	_ambience = AudioStreamPlayer.new()
	add_child(_ambience)
	_weather = WeatherView.new()
	_weather.pin = weather_pin
	add_child(_weather)
	_ambient = AmbientEffects.new()
	add_child(_ambient)
	_map = MapPanel.new()
	_map.world = _world
	_map.camera = _rig.camera
	_hud.minimap.camera = _rig.camera
	_hud.minimap.world = _world
	_hud.compass.camera = _rig.camera
	_hud.compass.world = _world
	_hud.compass.marks = _marks
	_hud.minimap.marks = _marks
	_hud.world_markers.marks = _marks
	_hud.world_markers.camera = _rig.camera
	_hud.world_markers.players = _world.players
	_map.marks = _marks
	_map.pin_wanted.connect(_place_pin)
	_map.pin_dropped.connect(_drop_pin)
	_map.editor_closed.connect(
		func() -> void:
			if map_start == "" and not Input.is_action_pressed(&"map"):
				_map.visible = false
				_grab()
	)
	var map_layer := CanvasLayer.new()
	map_layer.layer = 5
	map_layer.add_child(_map)
	add_child(map_layer)
	_panel = InventoryPanel.new()
	_panel.visible = false
	_panel.junk_changed.connect(save_character)
	_panel.intent_sent.connect(func(op: int, a: int, b: int) -> void: send_intent(op, a, b))
	var panel_layer := CanvasLayer.new()
	panel_layer.layer = 6
	panel_layer.add_child(_panel)
	add_child(panel_layer)
	_pause = PauseMenu.new()
	_pause.on_graphics = func() -> void: Graphics.apply(get_viewport(), _world.arena)
	_pause.resumed.connect(_resume)
	_pause.left_game.connect(_leave_to_menu)
	add_child(_pause)
	net.rejected.connect(func(reason: String) -> void: left.emit(reason))
	net.world_received.connect(
		func(world_seed: int, world_name: String) -> void:
			_world.build(world_seed, world_name)
			_marks.world_seed = str(world_seed)
			net.world_ready.rpc_id(1)
	)
	net.cleared_camps_received.connect(func(cleared: Dictionary) -> void: _map.cleared = cleared)
	net.room_received.connect(func(code: String) -> void: room = code)
	net.world_time_received.connect(
		func(seconds: float) -> void:
			world_seconds = seconds
			world_time_heard = true
	)
	net.ponged.connect(
		func(sent: int) -> void:
			ping_ms = Time.get_ticks_msec() - sent
			_heard_ms = Time.get_ticks_msec()
	)
	net.inventory_snapshot_received.connect(
		func(data: Dictionary) -> void:
			inventory = Inventory.from_dict(data)
			_have_inventory = true
			_show_inventory()
	)
	net.inventory_changed_received.connect(
		func(cells: Dictionary) -> void:
			inventory.apply_cells(cells)
			_show_inventory()
	)
	net.character_received.connect(
		func(data: Dictionary) -> void: _write_character(Inventory.from_dict(data.get("inventory")))
	)
	net.notice_received.connect(func(text: String) -> void: _hud.notice(text))
	net.emoted_received.connect(_on_emoted)
	net.marked_received.connect(_on_marked)
	net.pin_added_received.connect(
		func(id: int, data: Dictionary) -> void:
			var pin := Party.pin_of(data)
			if not pin.is_empty():
				_marks.shared[id] = pin
	)
	net.pin_removed_received.connect(func(id: int) -> void: _marks.shared.erase(id))
	_hud.chat_box.bind(net)
	_hud.chat_box.closed.connect(_grab)
	_world.shrines.listen(net)
	_world.shrines.rested_here.connect(
		func(key: String) -> void:
			Settings.shrines[str(_world.world_seed)] = key
			save_character()
	)
	net.objects_snapshot_received.connect(func(all: Dictionary) -> void: _objects.snapshot(all))
	net.object_added_received.connect(
		func(id: int, data: Dictionary) -> void: _objects.add(id, data)
	)
	net.object_removed_received.connect(func(id: int, by: int) -> void: _objects.remove(id, by))
	net.object_updated_received.connect(
		func(id: int, data: Dictionary) -> void: _objects.update(id, data)
	)
	net.item_toast_received.connect(
		func(item_id: String, count: int, rarity: int) -> void:
			var def := Items.by_id(StringName(item_id))
			if def != null:
				var color := ItemDef.RARITY_COLORS[clampi(rarity, 0, 4)]
				_hud.notice("+%d %s" % [count, def.title], color)
	)
	net.server_stats_received.connect(
		func(tps: float, tick_ms: float, tick_avg_ms: float, out_kbps: float) -> void:
			server_tps = tps
			server_tick_ms = tick_ms
			server_tick_avg_ms = tick_avg_ms
			server_out_kbps = out_kbps
			_heard_ms = Time.get_ticks_msec()
	)
	var timer := Timer.new()
	timer.wait_time = 1.0
	timer.autostart = true
	timer.timeout.connect(_each_second)
	add_child(timer)
	_started_ms = Time.get_ticks_msec()
	if screenshot_path != "":
		_take_screenshot.call_deferred()


func join(host: String, port: int) -> void:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(host, port)
	if err != OK:
		left.emit("Could not connect: %s" % error_string(err))
		return
	multiplayer.multiplayer_peer = peer
	_watch_connection()


## Joins a lobby room by code, over WebRTC.
func join_room(lobby_url: String, code: String) -> void:
	room = code.strip_edges().to_upper()
	lobby = LobbyClient.new()
	lobby.relay_only = relay_only
	add_child(lobby)
	lobby.peer_created.connect(
		func(peer: WebRTCMultiplayerPeer) -> void: multiplayer.multiplayer_peer = peer
	)
	lobby.failed.connect(
		func(reason: String) -> void:
			push_error(reason)
			var path := lobby.log.path_shown() if lobby.log else ""
			left.emit(reason if path == "" else "%s (details: %s)" % [reason, path])
	)
	_watch_connection()
	lobby.join(lobby_url, room)


## The first message: the character file (empty for a new player) and the player ID. The ID in
## the file wins, so a character keeps its graves when settings.cfg is new.
func _say_hello() -> void:
	Settings.ensure_player_id()
	# Bots start as a new character every run: a file left by an earlier run (dead, gear moved)
	# would make the run depend on it (the network test waited forever for a lost shield).
	var character := {} if bot else CharacterSave.read(player_name)
	if character.is_empty():
		Settings.junk = []
		Settings.known = {}
		Settings.pins = {}
		Settings.shrines = {}
	else:
		Settings.junk = character["junk"]
		Settings.known = character["known"]
		Settings.pins = character["pins"]
		Settings.shrines = character["shrines"]
		if character["id"] != "":
			Settings.player_id = character["id"]
	var body := -1 if bot else Settings.body
	net.hello.rpc_id(1, Net.PROTOCOL_VERSION, player_name, character, Settings.player_id, body)


## Writes the character file from the inventory the server last confirmed (and the junk list).
func save_character() -> void:
	if _have_inventory and Settings.player_id != "":
		_write_character(inventory)


func _write_character(inv: Inventory) -> void:
	var shrines := Settings.shrines
	CharacterSave.write(
		Settings.player_id, player_name, inv, Settings.junk, Settings.known, Settings.pins, shrines
	)


func _watch_connection() -> void:
	multiplayer.connected_to_server.connect(_say_hello)
	multiplayer.connected_to_server.connect(
		func() -> void: Net.keep_throttle_open(multiplayer.multiplayer_peer, 1)
	)
	multiplayer.connection_failed.connect(func() -> void: left.emit("Could not reach the server"))
	multiplayer.server_disconnected.connect(
		func() -> void:
			if not _leaving:
				_heard_ms = 0
				left.emit("The host left" if lobby and not hosting else "The server closed")
	)


## Disconnects cleanly and waits a moment, so the server drops the peer before it would send
## to a closed connection (it logged "Unable to send packet" when a client just quit).
func leave() -> void:
	var peer := multiplayer.multiplayer_peer
	if peer == null or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	_leaving = true
	# No more input packets onto the closing connection.
	NetworkTime.stop()
	if peer is ENetMultiplayerPeer:
		(peer as ENetMultiplayerPeer).get_peer(1).peer_disconnect_later()
	else:
		peer.close()
	await get_tree().create_timer(0.3).timeout


## Captures the mouse for play, unless no_grab keeps it free (a click still captures it).
func _grab() -> void:
	if not no_grab:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## Pause menu: back into the game.
func _resume() -> void:
	_pause.visible = false
	_grab()


## Pause menu: disconnects and hands back to the main menu (an empty reason).
func _leave_to_menu() -> void:
	await leave()
	left.emit("")


## Signals of the persistent Net node and the MultiplayerAPI still point at this client's
## lambdas; drop them, so a later game doesn't call into a freed one.
func _exit_tree() -> void:
	save_character()
	EventLog.close()
	for source: Object in [net, multiplayer]:
		if source == null:
			continue
		for info in source.get_signal_list():
			for connection in source.get_signal_connection_list(info.name):
				var callable: Callable = connection.callable
				if callable.get_object() == self:
					source.disconnect(info.name, callable)


func player_count() -> int:
	return _world.players.get_child_count()


func _on_player_spawned(player: SimPlayer) -> void:
	if player.peer_id != multiplayer.get_unique_id():
		_first_seen[player.peer_id] = player.global_position
		return
	me = player
	if not EventLog.is_open():
		EventLog.open(OS.get_environment("STELLAMORTIS_EVENT_LOG"), false, player.peer_id)
	_objects.me = me
	_map.me = me
	_hud.minimap.me = me
	_hud.world_markers.me = me
	_hud.compass.me = me
	_hud.player = me
	me.stats = Stats.of(inventory)
	me.controls.reader = _bot_controls if bot else _read_controls
	if bot and bot_skill != "":
		_brain = _make_brain()
	_rig.target = me
	if look is Vector2:
		_rig.yaw = deg_to_rad((look as Vector2).x)
		_rig.pitch = deg_to_rad((look as Vector2).y)
	if not bot and not _pause.visible:
		_grab()
	if inventory_start:
		get_tree().create_timer(1.0).timeout.connect(_open_inventory)
	if chat_start != "":
		get_tree().create_timer(1.0).timeout.connect(_hud.chat_box.demo.bind(chat_start))
	if map_start != "":
		_map.span = INF if map_start == "full" else float(map_start)
		_map.visible = true
	entered.emit()


func _make_brain() -> BotBrain:
	var skill := load("res://data/bots/%s.tres" % bot_skill) as BotSkill
	if skill == null:
		push_error("No bot skill %s in res://data/bots/" % bot_skill)
		get_tree().quit(2)
	var brain := BotBrain.new(skill, StringName(bot_goal), bot_seed)
	brain.me = me
	brain.drops = _objects.spots
	brain.heal = _bot_heal
	return brain


## Eats the first bandage in the bag (the bot's answer to low health).
func _bot_heal() -> void:
	for cell in Inventory.BAG_SIZE:
		var stack := inventory.at(cell)
		var def := Items.by_id(stack.id) if stack else null
		if def != null and def.kind == ItemDef.Kind.CONSUMABLE and def.heal > 0.0:
			send_intent(Net.Op.USE, cell)
			return


## A player plays an emote (Net.emoted): its view shows it until the player moves or acts.
func _on_emoted(peer_id: int, emote: int) -> void:
	var body := _world.player(peer_id)
	var view := body.get_node_or_null("View") as PlayerView if body != null else null
	if view != null:
		view.play_emote(emote)


## A ping from anyone (Net.marked): shown for Marks.PING_SECONDS, with a sound.
func _on_marked(peer_id: int, kind: int, at: Vector3, enemy: int) -> void:
	var body := _world.player(peer_id)
	_marks.add_ping(peer_id, body.player_name if body != null else "", kind, at, enemy)
	Sounds.ui(self, &"ping")


## The ping key: the camera's ray picks the spot and the kind (an enemy, near a drop or chest,
## the own body when dead, else the ground looked at); the server decides and relays.
func ping() -> void:
	if me.action == SimPlayer.Action.DEAD:
		net.mark.rpc_id(1, Party.Mark.HELP, me.global_position, -1)
		return
	var from := _rig.camera.global_position
	var query := PhysicsRayQueryParameters3D.create(
		from,
		from - _rig.camera.global_basis.z * Party.PING_REACH,
		SimPlayer.LAYER_WORLD | SimPlayer.LAYER_ENEMIES
	)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	var enemy := hit["collider"] as Enemy
	if enemy != null:
		net.mark.rpc_id(1, Party.Mark.ENEMY, enemy.global_position, enemy.index)
		return
	var at: Vector3 = hit["position"]
	var kind := Party.Mark.LOOK
	for spot in _objects.spots():
		if spot.distance_to(at) < LOOT_PING_REACH:
			kind = Party.Mark.LOOT
			at = spot
	net.mark.rpc_id(1, kind, at, -1)


## The map's editor placed a pin: shared ones go to the server, personal ones into the
## character file.
func _place_pin(at: Vector3, icon: int, label: String, shared: bool) -> void:
	if shared:
		net.pin_add.rpc_id(1, at, icon, label)
		return
	var own := _marks.personal()
	if own.size() < Party.PINS_MAX:
		own.append(Party.pin_of({"at": at, "icon": icon, "label": label, "by": player_name}))
		save_character()


func _drop_pin(shared: bool, key: int) -> void:
	if shared:
		net.pin_remove.rpc_id(1, key)
		return
	var own := _marks.personal()
	if key >= 0 and key < own.size():
		own.remove_at(key)
		save_character()


## --emote: once the own player stands still, opens the wheel, or sends the emote named again
## whenever it is not playing (a one-shot is on screen whenever the screenshot falls).
func _start_emote() -> void:
	if emote_start == "" or me == null:
		return
	if _emote_wait < 3.0 or not Party.player_holds(me):
		_emote_wait = _emote_wait + get_process_delta_time() if Party.player_holds(me) else 0.0
		return
	_emote_wait = 3.0
	if emote_start == "wheel":
		_hud.emote_wheel.open()
		emote_start = ""
		return
	var view := me.get_node_or_null("View") as PlayerView
	if view != null and view.playing_emote() == 0:
		for i in Party.EMOTES.size():
			if Party.EMOTES[i][0] == emote_start:
				net.emote.rpc_id(1, i)


## Asks the server to change the own inventory; the answer comes as a delta.
func send_intent(op: Net.Op, a := 0, b := 0) -> void:
	net.inventory_intent.rpc_id(1, op, a, b)


## Tells the panel and the hotbar what the server last said.
func _show_inventory() -> void:
	_panel.show_inventory(inventory)
	_hud.hotbar.show_inventory(inventory)
	_hud.weapon_bar.show_inventory(inventory)
	var stats := Stats.of(inventory)
	_hud.worn_resist = stats.resist
	if me != null:
		me.stats = stats
	inventory_updated.emit()


## I or Tab: the panel over the game with the mouse free; the game runs on behind it.
func _open_inventory() -> void:
	_panel.visible = true
	_panel.show_inventory(inventory)
	_panel.set_cursor(maxi(_panel.cursor, 0) if inventory_cursor < 0 else inventory_cursor)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _close_inventory() -> void:
	_panel.visible = false
	_panel.held = -1
	_panel.set_cursor(_panel.cursor)
	_grab()


## E: takes the drop or opens the chest in reach, else lights or rests at the shrine in reach
## (the server decides; a toast, a delta or a notice answers).
func interact() -> void:
	if _objects.focus_id < 0:
		var shrine := ShrineSite.nearest(me.global_position) if me != null else null
		if shrine != null:
			net.use_shrine.rpc_id(1, shrine.key())
		return
	if _objects.focus_is_chest:
		net.open_object.rpc_id(1, _objects.focus_id)
	else:
		net.pickup.rpc_id(1, _objects.focus_id)


## Which input is read: NONE (mouse free, a menu or panel has it), WALK (the big map is open: move,
## jump, sprint and roll, never attack, heavy or block) or FULL (mouse captured).
static func input_scope(captured: bool, map_open: bool, other_open: bool) -> int:
	if captured:
		return InputScope.FULL
	if map_open and not other_open:
		return InputScope.WALK
	return InputScope.NONE


func _read_controls(controls: PlayerControls) -> void:
	controls.yaw = _rig.yaw
	controls.pitch = _rig.pitch
	controls.weapon = _wanted_weapon
	controls.move = Vector2.ZERO
	controls.buttons = 0
	var scope := input_scope(
		Input.mouse_mode == Input.MOUSE_MODE_CAPTURED,
		_map.visible,
		(
			_pause.visible
			or _panel.visible
			or _hud.emote_wheel.visible
			or _map.editing
			or _hud.chat_box.typing
		)
	)
	if scope == InputScope.NONE:
		return
	controls.move = Input.get_vector(&"move_left", &"move_right", &"move_back", &"move_forward")
	var held := {
		&"jump": PlayerControls.Buttons.JUMP,
		&"sprint": PlayerControls.Buttons.SPRINT,
		&"roll": PlayerControls.Buttons.ROLL,
	}
	if scope == InputScope.FULL:
		held[&"attack"] = PlayerControls.Buttons.ATTACK
		held[&"heavy"] = PlayerControls.Buttons.HEAVY
		held[&"block"] = PlayerControls.Buttons.BLOCK
		held[&"skill"] = PlayerControls.Buttons.SKILL
	for action: StringName in held:
		if Input.is_action_pressed(action):
			controls.buttons |= held[action]


## A bot's input: a BotBrain of its skill plays like a person, else a plan of BotPlans walks and
## fights on a script (the network test exercises combat and rollback with it).
func _bot_controls(controls: PlayerControls) -> void:
	var seconds := (Time.get_ticks_msec() - _started_ms) / 1000.0
	if _brain != null:
		_brain.fill(controls, seconds)
		return
	BotPlans.fill(bot_plan, controls, seconds, _rig.yaw, _rig.pitch, me.peer_id)
	_rig.aiming = bot_plan == "shoot"


func _process(delta: float) -> void:
	world_seconds = Daylight.seconds_at(time_pin) if time_pin != null else world_seconds + delta
	_hud.room = room
	_hud.minimap.map_open = _map.visible
	_hud.compass.visible = not _map.visible
	var covered := _pause.visible or _map.visible or _panel.visible
	_hud.prompt = _objects.prompt if not covered else ""
	_hud.prompt_color = _objects.prompt_color
	_watch_silence()
	_start_emote()
	_marks.update(delta, get_tree())
	if bot and me != null and me.action == SimPlayer.Action.DEAD and me.respawns != _helped:
		# Where a bot died shows for the party and in the play-test reports (event "ping").
		_helped = me.respawns
		ping()
	if (_snap_log or EventLog.collect) and me != null:
		_log_snaps()
	if me != null:
		var place := Layout.place_at(me.global_position)
		_world.arena.show_place(place)
		var sky := _world.arena.sky
		_weather.update(
			me.global_position,
			me.up,
			_world.world_seed,
			world_seconds,
			_rig.camera.global_position,
			sky
		)
		if sky != null:
			sky.update(me.global_position, world_seconds, delta)
		Sounds.ambience(_ambience, _weather.state.wind)
		_ambient.update(
			me.global_position,
			me.up,
			_world.world_seed,
			world_seconds,
			_rig.camera.global_position,
			_weather
		)
		_set_benders()
	if me != null and not bot:
		_rig.aiming = (
			me.weapon_type().ranged
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
			and (Input.is_action_pressed(&"block") or me.action == SimPlayer.Action.DRAW)
		)


## The `benders` shader global (sway.gdshaderinc): the own player and the three nearest other
## players or living enemies, as columns (position, radius; radius 0 = unused).
func _set_benders() -> void:
	var origin := me.global_position
	var near: Array[Vector3] = []
	for node in _world.players.get_children():
		if node != me and node is Node3D:
			near.append((node as Node3D).global_position)
	for node in get_tree().get_nodes_in_group(&"enemies"):
		if (node as Enemy).alive():
			near.append((node as Enemy).global_position)
	near.sort_custom(
		func(a: Vector3, b: Vector3) -> bool:
			return a.distance_squared_to(origin) < b.distance_squared_to(origin)
	)
	var columns: Array[Vector4] = [Vector4(origin.x, origin.y, origin.z, BEND_RADIUS)]
	for at in near:
		if columns.size() == 4 or at.distance_to(origin) > BEND_REACH:
			break
		columns.append(Vector4(at.x, at.y, at.z, BEND_RADIUS))
	while columns.size() < 4:
		columns.append(Vector4.ZERO)
	RenderingServer.global_shader_parameter_set(
		&"benders", Projection(columns[0], columns[1], columns[2], columns[3])
	)


## Warns, then leaves, when the server has gone quiet (see _heard_ms).
func _watch_silence() -> void:
	if _heard_ms == 0 or _leaving:
		_hud.warning = ""
		return
	var silent := (Time.get_ticks_msec() - _heard_ms) / 1000.0
	var who := "the host" if lobby and not hosting else "the server"
	if silent >= SILENT_LEAVE:
		_heard_ms = 0
		left.emit("Lost the connection to %s" % who)
	elif silent >= SILENT_WARN:
		_hud.warning = "No word from %s for %d s ..." % [who, int(silent)]
	else:
		_hud.warning = ""


## Prints the own player's moves between ticks that are longer than its speed allows (rollback
## corrections), with the action it is in.
func _log_snaps() -> void:
	if NetworkTime.tick == _snap_tick:
		return
	var at := me.global_position
	if _snap_tick >= 0:
		var ticks := maxi(1, NetworkTime.tick - _snap_tick)
		var moved := at.distance_to(_snap_at)
		var allowed := (me.velocity.length() + 1.0) * ticks / 30.0 + 0.05
		var buttons := me.controls.buttons
		var move := me.controls.move
		if buttons != _last_buttons or move != _last_move:
			_inputs += 1
		_last_buttons = buttons
		_last_move = move
		if moved > allowed and EventLog.collect:
			_snaps += 1
			EventLog.emit_now(
				"snap", {"peer": me.peer_id, "m": snappedf(moved, 0.01), "ticks": ticks}
			)
		if moved > allowed and _snap_log:
			print(
				(
					"snap %.2f m over %d ticks, action %d time %d attack %d health %.0f tick %d"
					% [
						moved,
						ticks,
						me.action,
						me.action_time,
						me.attack,
						me.health,
						NetworkTime.tick
					]
				)
			)
	_snap_tick = NetworkTime.tick
	_snap_at = at


func _each_second() -> void:
	if me != null:
		net.ping.rpc_id(1, Time.get_ticks_msec())
		if EventLog.collect:
			EventLog.emit_now(
				"client", {"peer": me.peer_id, "ping": ping_ms, "inputs": _inputs, "snaps": _snaps}
			)
			_inputs = 0
			_snaps = 0
	if _map.visible and _map.realm_id() != "":
		net.request_cleared_camps.rpc_id(1, _map.realm_id())
	if bot:
		if _brain != null:
			var no_sword := inventory.at(Inventory.Cell.MAIN) == null
			_brain.ranged = (
				bot_role == "ranged" or (no_sword and inventory.at(Inventory.Cell.RANGED) != null)
			)
		interact()
		_bot_gear()
		_check_bot()


## Exercises the inventory over the network: once its snapshot is in, takes the shield off and
## puts it on again, a second apart (the gear ints then change in rolled back state twice).
func _bot_gear() -> void:
	if me == null or inventory.at(Inventory.Cell.MAIN) == null:
		return
	if _bot_gear_step == 0:
		send_intent(Net.Op.UNEQUIP, Inventory.Cell.OFF)
		_bot_gear_step = 1
	elif _bot_gear_step == 1:
		# The shield lands in the first empty bag cell (after a new character's spares).
		for cell in Inventory.BAG_SIZE:
			var stack := inventory.at(cell)
			if stack != null and stack.id == &"shield_wood":
				send_intent(Net.Op.EQUIP, cell)
				_bot_gear_step = 2
				break


## Passes once it ran bot_duration, moved itself and saw every other expected player move.
func _check_bot() -> void:
	for id: int in _first_seen:
		var other := _world.player(id)
		if other and other.global_position.distance_to(_first_seen[id]) > 2.0:
			_seen_moved[id] = true
	var seconds := (Time.get_ticks_msec() - _started_ms) / 1000.0
	if me != null:
		if _bot_start == null:
			_bot_start = me.global_position
		elif me.global_position.distance_to(_bot_start) >= 4.0:
			_bot_moved = true
	# Standing plans (combo, shoot) only have to last.
	var standing := bot_plan == "combo" or bot_plan == "shoot"
	if seconds < bot_duration or not (_bot_moved or standing):
		return
	# The inventory exercise went through: the shield is back on. The world time came.
	if not world_time_heard or _bot_gear_step < 2 or inventory.at(Inventory.Cell.OFF) == null:
		return
	if _seen_moved.size() + 1 < bot_expect:
		return
	# A hosting bot's server goes with it: it stays until the others left, or they would lose
	# the host before their own checks passed (the friend joins seconds later under load).
	if hosting and _world.players.get_child_count() > 1:
		return
	print("%s: saw %d others move, ping %d ms" % [player_name, _seen_moved.size(), ping_ms])
	await leave()
	get_tree().quit(0)


func _take_screenshot() -> void:
	_overlay.visible = true
	await get_tree().create_timer(screenshot_delay).timeout
	await _frame_stats()
	for i in screenshot_frames:
		await RenderingServer.frame_post_draw
		var path := screenshot_path
		if screenshot_frames > 1:
			path = screenshot_path.get_basename() + "_%d.png" % i
		get_viewport().get_texture().get_image().save_png(path)
		print("Saved ", path)
		await get_tree().create_timer(0.05).timeout
	get_tree().quit()


## STELLAMORTIS_FRAME_STATS=SECONDS: before the screenshot, measure that long with vsync and the
## frame cap off and print the average and worst frame time, the renderer's CPU and GPU time,
## draw calls, the visible scatter triangles (debug builds) and the primitives rendered.
func _frame_stats() -> void:
	var seconds := float(OS.get_environment("STELLAMORTIS_FRAME_STATS"))
	if seconds <= 0.0:
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var vp := get_viewport().get_viewport_rid()
	await get_tree().create_timer(1.0).timeout
	var frames := 0
	var worst := 0.0
	var cpu := 0.0
	var gpu := 0.0
	var calls := 0.0
	var prims := 0.0
	var tris := 0.0
	var start := Time.get_ticks_usec()
	var last := start
	while last - start < int(seconds * 1.0e6):
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
		frames += 1
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
		calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		tris += TerrainView.visible_triangles
	var n := float(maxi(frames, 1))
	print(
		(
			(
				"FRAMES preset=%s frame_avg=%.2f worst=%.2f fps=%.0f render_cpu=%.2f gpu=%.2f"
				+ " draw_calls=%.0f primitives=%.2fM scatter_tris=%.2fM"
			)
			% [
				Graphics.NAMES[Graphics.preset],
				(last - start) / 1000.0 / n,
				worst,
				n / ((last - start) / 1.0e6),
				cpu / n,
				gpu / n,
				calls / n,
				prims / n / 1.0e6,
				tris / n / 1.0e6,
			]
		)
	)


func _unhandled_input(event: InputEvent) -> void:
	if bot or _hud.chat_box.typing:
		return
	var motion := event as InputEventMouseMotion
	if motion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_rig.look(motion.screen_relative)
	elif event.is_action_pressed(&"pause") and _panel.visible:
		_close_inventory()
	elif event.is_action_pressed(&"pause") and me != null:
		if _pause.visible:
			_pause.back()
		else:
			_pause.room = room
			_pause.open()
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event.is_action(&"map") and not event.is_echo() and me != null and map_start == "":
		# Held: the mouse is free for hover and zoom while it is open (walking goes on: input_scope).
		# The pin editor keeps it open until it closes (editor_closed).
		_map.visible = (event.is_pressed() or _map.editing) and not _pause.visible
		if _map.visible:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			_grab()
	elif event.is_action_pressed(&"inventory") and me != null and not _pause.visible:
		if _panel.visible:
			_close_inventory()
		elif not _map.visible:
			_open_inventory()
	elif _pause.visible:
		return
	elif Hotbar.cell_for(event) >= 0:
		send_intent(Net.Op.USE, Hotbar.cell_for(event))
	elif _panel.visible:
		_panel.handle_event(event)
	elif event.is_action(&"emote_wheel") and not event.is_echo() and me != null:
		# Held: the mouse picks a segment; releasing plays it.
		if event.is_pressed() and not _map.visible:
			_hud.emote_wheel.open()
		elif not event.is_pressed() and _hud.emote_wheel.visible:
			var emote := _hud.emote_wheel.close()
			if emote > 0:
				net.emote.rpc_id(1, emote)
			_grab()
	elif _hud.emote_wheel.visible:
		return
	elif event.is_action_pressed(&"chat") and me != null and not _map.visible:
		# The input takes the keyboard (ChatBox); `closed` grabs the mouse again.
		if _hud.chat_box.open():
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif (
		event.is_action_pressed(&"ping")
		and me != null
		and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	):
		ping()
	elif event is InputEventMouseButton and event.is_pressed() and me != null:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed(&"interact"):
		interact()
	elif event.is_action_pressed(&"weapon_1"):
		_wanted_weapon = SimPlayer.Weapon.SWORD
	elif event.is_action_pressed(&"weapon_2"):
		_wanted_weapon = SimPlayer.Weapon.CROSSBOW
	elif event.is_action_pressed(&"weapon_next"):
		_wanted_weapon = 1 - _wanted_weapon
	elif event.is_action_pressed(&"graphics"):
		Graphics.cycle(get_viewport(), _world.arena)
	elif event.is_action_pressed(&"copy_room") and room != "":
		DisplayServer.clipboard_set(room)
		_hud.notice("Room code %s copied" % room)
	elif event.is_action_pressed(&"toggle_debug"):
		_overlay.visible = not _overlay.visible
