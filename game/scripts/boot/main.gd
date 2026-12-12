extends Node
## Entry point. Picks the role from the user args (after `--`):
##   --server --port=N [--solo]     headless game server; --solo: exits with its player
##     [--bind=IP]                  listen on that address only (default: every interface;
##                                  --solo: 127.0.0.1, so no firewall prompt)
##     [--spawn=X,Y,Z[;X,Y,Z]]      debug: spawn players there (several: in turn; a solo client
##                                  passes it on)
##     [--debug-map]                debug: answer every client's map request for cleared camps
##                                  (else only the host's; a solo client passes it on)
##     [--debug-loot[=open]]        debug: a row of items ahead of each player; =open also opens
##                                  the elite chests (a solo client passes it on)
##     [--debug-wield=ITEM]         debug: players wield ITEM (set 2 when it shoots; solo passes
##                                  it on; screenshots of a weapon's moves)
##     [--debug-bag]                debug: a mixed bag and part of the gear worn at join (solo
##                                  passes it on)
##     [--debug-belt]               debug: throwables on the hotbar, fire bolts and cures at join
##                                  (M53 play-tests and screenshots; solo passes it on)
##     [--debug-smith]              debug: materials, runes and a socketed main hand at join
##                                  (M59: the smith bot goal; solo passes it on)
##     [--debug-build]              debug: wood, stone, hide and iron scrap at join (M67: the build
##                                  bot goal; solo passes it on)
##     [--debug-level=N]            debug: players join at level N with a few perks and half the
##                                  XP to the next (solo passes it on)
##     [--debug-marks]              debug: three shared map pins around the arrival and pings on
##                                  the ground and a dummy every 6 s (solo passes it on)
##     [--debug-chat]               debug: a few chat lines from "debug", with emoji and a system
##                                  line, sent to each player at join (solo passes it on)
##     [--debug-animals=S:MODE]     debug: S seconds after the server started the nearest herd
##                                  stands ahead of the first player: MODE graze, idle, walk,
##                                  still, run or dead (solo passes it on)
##     [--debug-gates]              debug: every boss counts as fallen, so every realm gate is
##                                  open from the start; saved with the world (solo passes it on)
##     [--debug-status=KIND]        debug: every body keeps bleed, burn, frost or poison running,
##                                  the other meters half full (solo passes it on)
##     [--debug-shrine[=lit]]       debug: spawn 6 m before shrine 1 of the first realm, facing
##                                  it; =lit lights it (solo passes it on)
##     [--debug-downed]             debug: every standing player goes down at once and never
##                                  wipes alone (Downed.debug_alone; solo passes it on)
##     [--debug-fell=SECONDS]       debug (server): every SECONDS one player in turn goes down if
##                                  an ally stands near (Downed.debug_fell; play-tests)
##     [--encounter=boss]           debug: spawn inside the boss site's ring, the Warden rises
##                                  (a solo client passes it on)
##     [--seed=N] [--world=NAME]    the world's seed (random without) and name (solo and host
##                                  clients pass them on)
##     [--lobby=URL [--room-file=PATH]]   instead of the port: open a room in this lobby and
##                                  take players over WebRTC; the code goes to PATH
##   --connect=host:port            client joining a running server over ENet
##   --host                         spawns a local server with a lobby room and joins it by code
##   --join=CODE                    client joining a lobby room over WebRTC
##   --lobby=URL                    lobby for --host and --join (LobbyClient.DEFAULT_URL)
##     [--relay-only]               debug: connect through the TURN relay only
##   --bot [--expect=N]             headless test client (see GameClient._check_bot)
##     [--bot-plan=shoot|combo|combo_walk|skill|skill_ranged|set2|walk|slam]
##                                  shoot: fire the crossbow where
##                                  --look points; combo: chain sword combos there (combo_walk:
##                                  while walking and sweeping the camera); skill: the weapon
##                                  skill at 12, 24, 36 s (skill_ranged: of set 2, aimed); walk:
##                                  walk along --look (wading screenshots); set2: stand with
##                                  set 2 in use; slam: a jump attack every 4 s from 4 s on (M74);
##                                  STELLAMORTIS_SNAP_LOG=1 prints the own player's rollback jumps
##     [--bot-skill=novice|average|good|expert]   play like a person of that skill (data/bots/)
##       instead of a plan: [--bot-goal=camp|boss|roam|dummy|follow|gather|smith] (default camp)
##       [--bot-seed=N] (its randomness) [--bot-role=ranged] (the crossbow instead of the sword)
##     [--duration=SECS]
##   --solo                         solo: spawns a local --solo server and joins it
##   --name=NAME                    player name (instead of the saved one)
##   --windowed                     start in a window instead of fullscreen (or the saved mode)
##   --screenshot=PATH              save a PNG of the screen after a few seconds, then quit
##     [--delay=SECONDS]            how long to wait first (default 4)
##     [--frames=N]                 take N, 50 ms apart (PATH_0.png, PATH_1.png, ...)
##   --graphics=low|medium|high|ultra   graphics preset for this run (not saved)
##   --vsync=on|off                 vsync for this run (not saved; does not start a game)
##   --max-fps=N                    frame rate cap for this run (0 unlimited; not saved)
##   --no-grab                      leave the mouse free until a click in the window (testing;
##                                  every --screenshot run does this)
##   --map[=METERS|full]            open the map at the start and keep it open (METERS across,
##                                  default 600; for screenshots)
##   --chat[=picker]                open the chat box a second after the start (with the emoji
##                                  picker for =picker), for screenshots
##   --inventory[=CELL]             open the inventory panel a second after the start, the
##                                  cursor on CELL (default 0; for screenshots)
##   --emote=NAME|wheel             the own player plays the emote NAME (Party.EMOTES) once it
##                                  stands, or the emote wheel opens (for screenshots)
##   --sheathe                      the own player puts the weapons away once it stands (M74, for
##                                  screenshots)
##   --menu-shot=PATH [--worlds]    save a PNG of the main menu (with --worlds: of the world list)
##                                  after a second, then quit (for screenshots)
##   --gallery=animals[:KIND]       the M76 animals in profile, a column per clip
##   --gallery[=ID]                 no game: every generated model kind (or the one named) on flat
##                                  ground, variants left to right, levels of detail front to
##                                  back (with --screenshot, --look, --graphics, --delay)
##   --gallery-stress=N [--seconds=S] the gallery's cost mode: N instances per kind through
##                                  MultiMesh at each level, build and commit times, frame
##                                  times per test (S seconds each); quits when --seconds or
##                                  --screenshot is given
##   --show-collision               draw the collision shapes (debug; the ground too)
##   --debug-resist=TYPE:MULT[,...] the training dummies' resist table in this process only
##                                  (pierce:0 immune): its hit numbers show that outcome while a
##                                  solo server deals the real damage (screenshots of M46)
##   --debug-poise                  every kind but the dummies breaks at the first hit and kneels
##                                  600 s, in this process and the solo server (screenshots of M49)
##   --look=YAW,PITCH               start the camera there (degrees, yaw 0 looks along -Z)
##   --time=HOUR                    the view's time of day stands at HOUR (0 to 24; screenshots)
##   --weather=KIND[,STRENGTH]      the view's weather stands at KIND (Weather.KINDS) and STRENGTH
##                                  (0 to 1, default 1; screenshots)
##   --bench=N                      time N simulated players and the enemies per tick, then quit
##   (none of the above)            the main menu (MainMenu); --spawn, --encounter, --look and
##                                  --screenshot without a role mean solo, as before M11

const DEFAULT_PORT := 17777
## Seconds the host waits for its server to open a room: only the cutoff for a dead server.
## World building grows with every realm (20 s timed out under load with three realms).
const ROOM_TIMEOUT := 60.0

## Flags that start a game right away instead of the menu.
const DIRECT := [
	"connect", "join", "host", "bot", "solo", "screenshot", "spawn", "encounter", "look", "gallery"
]

var _args := {}
var _server_pid := 0
var _client: GameClient
var _menu: MainMenu
## `--world`/`--seed` of the world picked in the menu, for the spawned server.
var _menu_world := PackedStringArray()
## Discord Rich Presence, for players only (not bots, servers or screenshots).
var _presence: Presence

@onready var _net: Net = $Net


func _ready() -> void:
	_args = parse_args(OS.get_cmdline_user_args())
	Downed.debug_alone = _args.has("debug-downed")
	ItemIcons.warm(self)
	if _args.has("debug-resist"):
		_debug_resist(_args["debug-resist"])
	if _args.has("debug-poise"):
		for kind in Combat.ENEMY_KINDS.size():
			var def := Combat.enemy_def(kind)
			if def.poise_max > 0:
				def.poise_max = 1
				def.broken_time = 600.0
	if _args.has("bench"):
		var bench := Bench.new()
		bench.players = int(_args["bench"])
		add_child(bench)
		return
	if _args.has("server"):
		var server := GameServer.new()
		server.net = _net
		server.solo = _args.has("solo")
		server.debug_map = _args.has("debug-map")
		# A solo server only ever has its own client, on this machine.
		server.bind_ip = _args.get("bind", "127.0.0.1" if server.solo else "*")
		if _args.has("spawn"):
			for spot in (_args["spawn"] as String).split(";"):
				var p := spot.split(",")
				server.spawn_list.append(Vector3(float(p[0]), float(p[1]), float(p[2])))
			if server.spawn_list.size() == 1:
				server.spawn_at = server.spawn_list.pop_back()
		if _args.has("seed"):
			server.world_seed = int(_args["seed"])
		server.world_name = _args.get("world", server.world_name)
		server.spawn_at_boss = _args.get("encounter", "") == "boss"
		server.debug_loot = _args.get("debug-loot", "") if _args.has("debug-loot") else ""
		if _args.has("debug-loot") and server.debug_loot == "":
			server.debug_loot = "pile"
		server.debug_bag = _args.has("debug-bag")
		server.debug_belt = _args.has("debug-belt")
		server.debug_smith = _args.has("debug-smith")
		server.debug_build = _args.has("debug-build")
		server.debug_level = int(_args.get("debug-level", "0"))
		server.debug_wield = StringName(_args.get("debug-wield", ""))
		server.debug_marks = _args.has("debug-marks")
		if _args.has("debug-shrine"):
			server.debug_shrine = "lit" if _args["debug-shrine"] == "lit" else "dark"
		server.debug_chat = _args.has("debug-chat")
		server.debug_gates = _args.has("debug-gates")
		var staged := String(_args.get("debug-animals", "0")).split(":")
		server.debug_animals = float(staged[0])
		server.debug_animals_mode = staged[1] if staged.size() > 1 else "run"
		server.debug_status = Status.NAMES.find(StringName(_args.get("debug-status", "")))
		Downed.debug_fell = Combat.ticks(float(_args.get("debug-fell", "0")))
		server.lobby_url = _args.get("lobby", "")
		server.room_file = _args.get("room-file", "")
		add_child(server)
		server.start(int(_args.get("port", DEFAULT_PORT)))
		return
	Controls.setup()
	get_tree().debug_collisions_hint = _args.has("show-collision")
	var gallery := _args.has("gallery") or _args.has("gallery-stress")
	if not _args.has("bot") and not _args.has("screenshot") and not gallery:
		_presence = Presence.new()
		add_child(_presence)
	Settings.load_saved()
	Graphics.load_saved()
	Sounds.setup()
	if _args.has("vsync"):
		Settings.vsync_flag = 1 if _args["vsync"] in ["on", "true", "1"] else 0
	if _args.has("max-fps"):
		Settings.max_fps_flag = maxi(int(_args["max-fps"]), 0)
	if DisplayServer.get_name() != "headless":
		Settings.apply_pacing()
	elif Settings.max_fps_flag >= 0:
		Engine.max_fps = Settings.max_fps_flag  # headless bots of a big party (tools/playtest.py)
	if not _args.has("windowed") and not _args.has("bot") and not OS.is_debug_build():
		Settings.apply_window(get_window())
	if gallery:
		_show_gallery()
		return
	for flag: String in DIRECT:
		if _args.has(flag):
			_start(_direct_mode())
			return
	_show_menu("")
	if _args.has("menu-shot"):
		if _args.has("worlds"):
			_menu.show_worlds()
		await get_tree().create_timer(1.0).timeout
		get_viewport().get_texture().get_image().save_png(_args["menu-shot"])
		get_tree().quit()


func _show_gallery() -> void:
	var gallery := Gallery.new()
	gallery.only = _args.get("gallery", "")
	gallery.stress = int(_args.get("gallery-stress", "0"))
	gallery.seconds = float(_args.get("seconds", "2"))
	gallery.quit_when_done = _args.has("seconds") or _args.has("screenshot")
	gallery.graphics = _args.get("graphics", "")
	gallery.screenshot_path = _args.get("screenshot", "")
	gallery.screenshot_delay = float(_args.get("delay", "2"))
	if _args.has("look"):
		var parts := (_args["look"] as String).split(",")
		gallery.look = Vector2(float(parts[0]), float(parts[1]) if parts.size() > 1 else -12.0)
	add_child(gallery)


## The mode the command line asks for.
func _direct_mode() -> String:
	for mode: String in ["connect", "join", "host"]:
		if _args.has(mode):
			return mode
	return "solo"


func _show_menu(message: String) -> void:
	_close_menu()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_menu = MainMenu.new()
	_menu.message = message
	_menu.chosen.connect(_start)
	add_child(_menu)


func _close_menu() -> void:
	if _menu:
		_menu.queue_free()
		_menu = null


## Starts a game: "solo", "host", "join" (code from the menu or --join) or "connect". From the
## menu, solo and host come with the world picked (and the seed of a new one).
func _start(mode: String, code := "", world_name := "", seed_text := "") -> void:
	_menu_world = PackedStringArray()
	if world_name != "":
		_menu_world.append("--world=" + world_name)
		if seed_text != "":
			_menu_world.append("--seed=" + seed_text)
	var client := GameClient.new()
	client.net = _net
	client.bot = _args.has("bot")
	client.bot_expect = int(_args.get("expect", "1"))
	client.bot_duration = float(_args.get("duration", "5"))
	client.bot_plan = _args.get("bot-plan", "")
	client.bot_skill = _args.get("bot-skill", "")
	client.bot_goal = _args.get("bot-goal", "camp")
	client.bot_seed = int(_args.get("bot-seed", "0"))
	client.bot_role = _args.get("bot-role", "")
	client.player_name = _args.get("name", Settings.player_name)
	client.screenshot_path = _args.get("screenshot", "")
	client.screenshot_delay = float(_args.get("delay", "4"))
	client.screenshot_frames = int(_args.get("frames", "1"))
	client.graphics = _args.get("graphics", "")
	client.relay_only = _args.has("relay-only")
	client.no_grab = _args.has("no-grab") or client.screenshot_path != ""
	if _args.has("map"):
		client.map_start = _args["map"] if _args["map"] != "" else "600"
	client.inventory_start = _args.has("inventory")
	client.character_start = _args.has("character")
	client.chat_start = _args.get("chat", "") if _args.has("chat") else ""
	if _args.has("chat") and client.chat_start == "":
		client.chat_start = "open"
	client.emote_start = _args.get("emote", "")
	client.sheathe_start = _args.has("sheathe")
	client.inventory_cursor = int(_args["inventory"]) if _args.get("inventory", "") != "" else 0
	client.hosting = mode == "host"
	client.mode = mode
	if _args.has("time"):
		client.time_pin = float(_args["time"])
	if _args.has("weather"):
		var parts := (_args["weather"] as String).split(",")
		client.weather_pin = [StringName(parts[0]), float(parts[1]) if parts.size() > 1 else 1.0]
	if _args.has("look"):
		var parts := (_args["look"] as String).split(",")
		client.look = Vector2(float(parts[0]), float(parts[1]) if parts.size() > 1 else -15.0)
	client.left.connect(_on_left)
	if _menu:
		# The menu stays on top until the player is in: a failed join returns to it at once.
		var steps := {
			"solo": "Starting...", "host": "Opening a room...", "join": "Joining room %s..." % code
		}
		_menu.joining(steps.get(mode, "Connecting..."))
		_menu.cancelled.connect(_on_left.bind(""))
		client.entered.connect(_close_menu)
	_client = client
	add_child(client)
	match mode:
		"connect":
			var parts: PackedStringArray = (_args["connect"] as String).rsplit(":", true, 1)
			client.join(parts[0], int(parts[1]) if parts.size() > 1 else DEFAULT_PORT)
		"join":
			client.join_room(_lobby_url(), code if code != "" else _args["join"])
		"host":
			_host(client)
		_:
			var port := _free_port()
			var server_args: PackedStringArray = ["--solo", "--port=%d" % port]
			server_args.append_array(_debug_args())
			_server_pid = _spawn_server(server_args)
			# The server needs a moment to open its port; ENet retries the connect meanwhile.
			client.join("127.0.0.1", port)


## Starts a local server that opens a lobby room, waits for its code and joins it like any
## friend would: in player host everyone, the host too, uses WebRTC (one peer type per
## MultiplayerAPI).
func _host(client: GameClient) -> void:
	var lobby := _lobby_url()
	var room_file := OS.get_user_data_dir().path_join("host_room_%d.txt" % OS.get_process_id())
	DirAccess.remove_absolute(room_file)
	var server_args: PackedStringArray = ["--solo", "--lobby=" + lobby, "--room-file=" + room_file]
	server_args.append_array(_debug_args())
	_server_pid = _spawn_server(server_args)
	var waited := 0.0
	while waited < ROOM_TIMEOUT:
		await get_tree().create_timer(0.2).timeout
		waited += 0.2
		# Left to the menu meanwhile.
		if client != _client:
			return
		var text := FileAccess.get_file_as_string(room_file).strip_edges()
		if text.begins_with("!"):
			_on_left("Could not open a room: " + text.substr(1))
			return
		if text != "":
			DirAccess.remove_absolute(room_file)
			print("Hosting room ", text)
			client.join_room(lobby, text)
			return
	_on_left("The local server did not open a room")


## --debug-resist: replaces the dummy's EnemyDef.resist in this process (views only).
static func _debug_resist(text: String) -> void:
	var table: Dictionary[int, float] = {}
	for pair in text.split(","):
		var parts := pair.split(":")
		var type := Combat.TYPE_NAMES.find(StringName(parts[0]))
		if type >= 0 and parts.size() == 2:
			table[type] = float(parts[1])
	Combat.enemy_def(Combat.enemy_kind(&"dummy")).resist = table


## Debug args a client passes on to the server it spawns.
func _debug_args() -> PackedStringArray:
	var passed := PackedStringArray()
	for key: String in [
		"spawn",
		"encounter",
		"seed",
		"world",
		"debug-map",
		"debug-poise",
		"debug-loot",
		"debug-bag",
		"debug-belt",
		"debug-smith",
		"debug-build",
		"debug-level",
		"debug-marks",
		"debug-chat",
		"debug-gates",
		"debug-animals",
		"debug-wield",
		"debug-status",
		"debug-shrine",
		"debug-downed",
	]:
		if _args.has(key):
			passed.append("--%s=%s" % [key, _args[key]])
	if not _menu_world.is_empty():
		var kept := PackedStringArray()
		for arg in passed:
			if not (arg.begins_with("--world=") or arg.begins_with("--seed=")):
				kept.append(arg)
		kept.append_array(_menu_world)
		passed = kept
	return passed


func _lobby_url() -> String:
	return _args.get("lobby", LobbyClient.DEFAULT_URL)


## The game ended: bots quit (exit 2 on failure), players go back to the menu with the
## reason ("" when they left themselves).
func _on_left(reason: String) -> void:
	print("Left the game: ", reason)
	if _args.has("bot"):
		get_tree().quit(2)
		return
	_back_to_menu.call_deferred(reason)


func _back_to_menu(reason: String) -> void:
	if _client == null:
		return
	var client := _client
	_client = null
	await client.leave()
	NetworkTime.stop()
	remove_child(client)
	client.free()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_stop_server()
	_show_menu(reason)


func _stop_server() -> void:
	if _server_pid > 0:
		OS.kill(_server_pid)
		_server_pid = 0


func _process(delta: float) -> void:
	if _presence:
		_presence.follow(_client, delta)


func _exit_tree() -> void:
	_stop_server()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_fullscreen"):
		Settings.fullscreen = get_window().mode != Window.MODE_FULLSCREEN
		Settings.apply_window(get_window())
		Settings.save()


## "--key=value" → {key: value}, "--flag" → {flag: ""}.
static func parse_args(user_args: PackedStringArray) -> Dictionary:
	var args := {}
	for arg in user_args:
		var parts := arg.trim_prefix("--").split("=", true, 1)
		args[parts[0]] = parts[1] if parts.size() > 1 else ""
	return args


## Starts this same executable as a headless server. Returns its pid.
func _spawn_server(server_args: PackedStringArray) -> int:
	var cmd: PackedStringArray = ["--headless"]
	# From source the executable is the Godot binary, which needs the project path.
	if not OS.has_feature("template"):
		cmd.append_array(["--path", ProjectSettings.globalize_path("res://")])
	cmd.append_array(["--", "--server"])
	cmd.append_array(server_args)
	return OS.create_process(OS.get_executable_path(), cmd)


func _free_port() -> int:
	var udp := PacketPeerUDP.new()
	for i in 20:
		var port := randi_range(20000, 60000)
		if udp.bind(port, "127.0.0.1") == OK:
			udp.close()
			return port
	return DEFAULT_PORT
