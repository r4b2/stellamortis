class_name ShrinesView
extends Node
## The shrines as the client sees them (M52 task 3): a fire with a flickering light and embers in
## the bowl of every lit shrine (the stone itself is a Scatter point, drawn by TerrainView), the
## E prompt in reach, players resting (the "rest" emote, the HUD's rest bar for the own one), the
## map's travel mode at a lit shrine and the own grave on the map. A child of GameClient.

## The fire's light.
const LIGHT := Color(1.0, 0.62, 0.3)

var world: World
var hud: Hud
var map: MapPanel
var net: Net
## The prompt for the shrine in reach, "" for none (GameClient shows it when no drop is nearer).
var prompt := ""

## Key -> the fire's root (shown while lit).
var _fires := {}
var _built := false
var _fire_material: ShaderMaterial
var _flame: Mesh
## Seconds the own rest has run, -1 when not resting.
var _rest_time := -1.0
var _respawns := -1


func _ready() -> void:
	world.shrines.rest_changed.connect(_on_rest_changed)
	world.shrines.rested_here.connect(func(_key: String) -> void: _rest_time = -1.0)
	map.travel_wanted.connect(func(key: String) -> void: net.travel.rpc_id(1, key))


func _process(delta: float) -> void:
	var me := (
		world.player(multiplayer.get_unique_id()) if multiplayer.has_multiplayer_peer() else null
	)
	prompt = ""
	map.travel = false
	hud.rest = -1.0
	if me == null:
		return
	if not _built and world.world_seed != 0 and DisplayServer.get_name() != "headless":
		_build()
	for key: String in _fires:
		(_fires[key] as Node3D).visible = world.shrines.is_lit(key)
	_watch_death(me)
	var site := ShrineSite.nearest(me.global_position)
	if site != null and me.action != SimPlayer.Action.DEAD:
		var lit := world.shrines.is_lit(site.key())
		prompt = "E  rest at the shrine" if lit else "E  light the shrine"
		map.travel = lit
	if _rest_time >= 0.0:
		_rest_time += delta
		hud.rest = clampf(_rest_time / Shrines.REST_SECONDS, 0.0, 1.0)
		if not Party.player_holds(me):
			_rest_time = -1.0


## The rest emote's index in Party.EMOTES.
static func rest_emote() -> int:
	for i in Party.EMOTES.size():
		if Party.EMOTES[i][0] == "rest":
			return i
	return 0


func _on_rest_changed(peer_id: int, on: bool) -> void:
	var body := world.player(peer_id)
	var view := body.get_node_or_null("View") as PlayerView if body != null else null
	if view != null:
		view.play_emote(rest_emote() if on else 0)
	if peer_id == multiplayer.get_unique_id():
		_rest_time = 0.0 if on else -1.0


## The own grave stands where the own player died last (Graves keeps it on the server).
func _watch_death(me: SimPlayer) -> void:
	if me.action == SimPlayer.Action.DEAD and me.respawns != _respawns:
		_respawns = me.respawns
		map.grave = me.global_position


## A fire for every shrine of every realm, hidden until lit (a client's world seed never
## changes).
func _build() -> void:
	_built = true
	_fire_material = MeshKit.material().duplicate() as ShaderMaterial
	_fire_material.set_shader_parameter("glow", 8.0)
	_flame = Generators.build("torch_flame", 0, Palette.of(Layout.start_realm().id))[0]
	for realm in Layout.realms():
		for site in ShrineSite.all(realm, world.world_seed):
			var place := world.arena.places.get(Layout.place_at(site.position)) as Node3D
			if place == null:
				continue
			var root := Node3D.new()
			root.position = site.position
			root.basis = SimPlayer.frame(
				site.direction, SimPlayer._tangent(Vector3.FORWARD, site.direction)
			)
			root.visible = false
			place.add_child(root)
			var flame := MeshInstance3D.new()
			flame.mesh = _flame
			flame.material_override = _fire_material
			flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			flame.position = ShrineKind.FLAME_AT
			flame.scale = Vector3.ONE * 1.6
			root.add_child(flame)
			root.add_child(AmbientEffects.torch_embers(ShrineKind.FLAME_AT))
			var light := OmniLight3D.new()
			light.light_color = LIGHT
			light.omni_range = 11.0
			light.omni_attenuation = 1.25
			light.position = ShrineKind.FLAME_AT + Vector3(0, 0.6, 0)
			root.add_child(light)
			world.arena.flicker(light)
			Sounds.loop(root, &"torch", -12.0, 12.0)
			_fires[site.key()] = root
