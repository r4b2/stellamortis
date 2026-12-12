class_name Sounds
extends RefCounted
## Sound (PLAN §6 M14): named sounds with variants, played as positional one-shots on the node
## they come from, loops for torches, portals and the Warden's well, a 2D ambience per planet and
## UI clicks. Kenney's CC0 packs give footsteps, impacts, cloth and UI; blades/ holds recorded
## sword swings (StarNinjas, CC0) and slash hits layered from Kenney; tools/make_sounds.py
## synthesizes the rest (the twang, telegraphs, embers, hums, wind, fire). Views call
## these when the state they show changes; headless processes play nothing.

const KENNEY := "res://assets/sounds/kenney/"
const SYNTH := "res://assets/sounds/synth/"
const BLADES := "res://assets/sounds/blades/"
const BUSES := [&"Effects", &"Ambience", &"UI"]
## Level of the planet's wind on its 2D player, on top of the Ambience bus (M73: it was -18).
const WIND_DB := -26.0
## Decibels the wind gains from calm to a full gale (Weather.State.wind 1), the only wind layer
## in a gale (M73: it was 8, and the gale loop played on top).
const GALE_GAIN_DB := 4.0
## The Ambience bus sits this far below the others before its slider.
const AMBIENCE_BASE := 0.6
## Level of the rain and gale loops at full strength.
const WEATHER_DB := -14.0
## Sound name -> its files (one is picked at random each time).
static var library := {
	&"step_grass": _numbered(KENNEY + "footstep_grass_%03d.ogg", 5),
	&"step_stone": _numbered(KENNEY + "footstep_concrete_%03d.ogg", 5),
	&"splash": _numbered(SYNTH + "splash_%d.wav", 3),
	&"swing": _numbered(BLADES + "swing_%d.ogg", 4),
	&"swing_heavy": _numbered(BLADES + "swing_heavy_%d.ogg", 4),
	&"hit": _numbered(BLADES + "hit_%d.ogg", 3),
	&"thud": _numbered(KENNEY + "impactPunch_medium_%03d.ogg", 3),
	# Hit layers by damage type (M46; EnemyView.TYPE_SOUNDS): slash is `hit`.
	&"hit_blunt": [KENNEY + "impactMining_000.ogg"],
	&"hit_fire": [SYNTH + "hit_fire.wav"],
	&"hit_frost": [SYNTH + "hit_frost.wav"],
	&"hit_poison": [SYNTH + "hit_poison.wav"],
	&"hit_spirit": [SYNTH + "hit_spirit.wav"],
	&"boom": _numbered(KENNEY + "impactPunch_heavy_%03d.ogg", 3),
	&"hurt": _numbered(BLADES + "hurt_%d.ogg", 3),
	&"block": _numbered(KENNEY + "impactPlank_medium_%03d.ogg", 3),
	&"parry": [KENNEY + "impactBell_heavy_000.ogg"],
	&"clang": _numbered(KENNEY + "impactMetal_heavy_%03d.ogg", 2),
	&"fall": _numbered(KENNEY + "impactSoft_heavy_%03d.ogg", 2),
	&"bolt_hit": _numbered(KENNEY + "impactWood_light_%03d.ogg", 3),
	&"stomp": [KENNEY + "impactMining_000.ogg"],
	&"cloth": _numbered(KENNEY + "cloth%d.ogg", 4, 1),
	&"draw_sword": [KENNEY + "drawKnife1.ogg", KENNEY + "drawKnife2.ogg"],
	&"draw_bow": [KENNEY + "creak1.ogg"],
	&"load": [KENNEY + "metalClick.ogg"],
	&"twang": [SYNTH + "twang.wav"],
	&"skill": [SYNTH + "skill.wav"],
	&"shatter": [SYNTH + "shatter.wav"],
	&"flame": [SYNTH + "flame.wav"],
	&"telegraph": [SYNTH + "telegraph.wav"],
	&"telegraph_giant": [SYNTH + "telegraph_giant.wav"],
	&"ember": [SYNTH + "ember.wav"],
	&"travel": [SYNTH + "travel.wav"],
	&"whoom": [SYNTH + "whoom.wav"],
	&"ui_click": [KENNEY + "click_002.ogg"],
	&"ui_hover": [KENNEY + "select_001.ogg"],
	&"ui_start": [KENNEY + "confirmation_001.ogg"],
	&"ui_back": [KENNEY + "back_001.ogg"],
	&"ping": [SYNTH + "ping.wav"],
	&"downed": [SYNTH + "downed.wav"],
	&"portal": [SYNTH + "portal_hum.wav"],
	&"well": [SYNTH + "well.wav"],
	&"torch": [SYNTH + "torch.wav"],
	&"loot_drop": _numbered(KENNEY + "impactWood_light_%03d.ogg", 3),
	&"loot_pickup": [KENNEY + "confirmation_001.ogg"],
	# A rare, epic or legendary drop landing (M51; ObjectsView.RARITY_SOUNDS).
	&"loot_rare": [SYNTH + "loot_rare.wav"],
	&"level_up": [SYNTH + "level_up.wav"],
	&"loot_epic": [SYNTH + "loot_epic.wav"],
	&"loot_legendary": [SYNTH + "loot_legendary.wav"],
	&"chest_open": [KENNEY + "creak1.ogg"],
	&"wind_barrows": [SYNTH + "wind_barrows.wav"],
	&"rain": [SYNTH + "rain.wav"],
	&"gale": [SYNTH + "gale.wav"],
	# M58: a tool on a tree and on rock.
	&"chop": [SYNTH + "chop.wav"],
	&"crack": [SYNTH + "crack.wav"],
	&"hammer": [SYNTH + "hammer.wav"],
	&"unbuild": [SYNTH + "unbuild.wav"],
	# M59: station work on an item (CraftingView, by Net.SmithOp).
	&"upgrade": [SYNTH + "upgrade.wav"],
	&"socket": [SYNTH + "socket.wav"],
	&"salvage": [SYNTH + "salvage.wav"],
	# M76: an animal's call by kind (AnimalsView), its hit and its death.
	&"animal_deer": [SYNTH + "animal_deer.wav"],
	&"animal_hare": [SYNTH + "animal_hare.wav"],
	&"animal_boar": [SYNTH + "animal_boar.wav"],
	&"animal_elk": [SYNTH + "animal_elk.wav"],
	&"animal_ash_goat": [SYNTH + "animal_ash_goat.wav"],
	&"animal_hit": [SYNTH + "animal_hit.wav"],
	&"animal_death": [SYNTH + "animal_death.wav"],
}
static var _streams := {}


## Makes the buses (once) and sets the master volume from Settings.
static func setup() -> void:
	for bus: StringName in BUSES:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus)
			AudioServer.set_bus_send(index, &"Master")
	apply_volume()


## The master volume and each bus's slider (Settings), the Ambience bus below the others.
static func apply_volume() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(Settings.volume, 0.0001)))
	for bus: StringName in BUSES:
		var base := AMBIENCE_BASE if bus == &"Ambience" else 1.0
		var level: float = base * Settings.bus_volume[bus]
		AudioServer.set_bus_volume_db(
			AudioServer.get_bus_index(bus), linear_to_db(maxf(level, 0.0001))
		)


## A one-shot from a node, in 3D: it follows the node and frees itself when done.
static func play(at: Node3D, sound: StringName, volume_db := 0.0, pitch := 1.0) -> void:
	if _silent() or at == null or not at.is_inside_tree():
		return
	var player := AudioStreamPlayer3D.new()
	player.stream = _pick(sound)
	player.bus = &"Effects"
	player.volume_db = volume_db
	player.pitch_scale = pitch * randf_range(0.93, 1.07)
	player.unit_size = 6.0
	player.max_distance = 60.0
	player.attenuation_filter_cutoff_hz = 6000.0
	player.finished.connect(player.queue_free)
	at.add_child(player)
	player.play()


## A looping 3D sound on a node (torches, portals, the well), playing at once unless start is
## false; returns the player to start or stop.
static func loop(
	at: Node3D, sound: StringName, volume_db := 0.0, reach := 14.0, start := true
) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = _looping(sound)
	player.bus = &"Effects"
	player.volume_db = volume_db
	player.max_distance = reach
	player.unit_size = reach / 3.0
	var playing := start and not _silent()
	player.autoplay = playing
	at.add_child(player)
	if playing and player.is_inside_tree():
		player.play()
	return player


## The place's ambience on a 2D player (the wind of the Barrows and the realms).
static func ambience(player: AudioStreamPlayer, wind := 0.15) -> void:
	if _silent():
		return
	var calm := Tuning.data().calm_wind
	# The wind files peak near full scale, far too loud at 0 dB; a gale adds GALE_GAIN_DB.
	player.volume_db = WIND_DB + GALE_GAIN_DB * (wind - calm) / (1.0 - calm)
	var stream := _looping(&"wind_barrows")
	if player.stream == stream and player.playing:
		return
	player.bus = &"Ambience"
	player.stream = stream
	player.play()


## The weather's loop (M44): rain for rain and drizzle (drizzle at half), louder with strength;
## silent for clear, mist and gale (the ambience's wind is the gale's one layer, M73).
static func weather(player: AudioStreamPlayer, kind: StringName, strength: float) -> void:
	if _silent():
		return
	var sound := &""
	var level := strength
	match kind:
		&"rain":
			sound = &"rain"
		&"drizzle":
			sound = &"rain"
			level *= 0.5
	if sound == &"" or level < 0.01:
		player.stop()
		return
	player.volume_db = WEATHER_DB + linear_to_db(level)
	var stream := _looping(sound)
	if player.stream == stream and player.playing:
		return
	player.bus = &"Ambience"
	player.stream = stream
	player.play()


## A UI sound, not positional.
static func ui(from: Node, sound: StringName) -> void:
	if _silent() or from == null or not from.is_inside_tree():
		return
	var player := AudioStreamPlayer.new()
	player.stream = _pick(sound)
	player.bus = &"UI"
	player.volume_db = -6.0
	player.finished.connect(player.queue_free)
	from.get_tree().root.add_child(player)
	player.play()


static func _pick(sound: StringName) -> AudioStream:
	var files: Array = library[sound]
	var path: String = files[randi() % files.size()]
	if not _streams.has(path):
		_streams[path] = load(path)
	return _streams[path]


## The sound's first file set to loop over its whole length.
static func _looping(sound: StringName) -> AudioStream:
	var path: String = library[sound][0]
	var key := path + "#loop"
	if _streams.has(key):
		return _streams[key]
	var stream := (load(path) as AudioStreamWAV).duplicate() as AudioStreamWAV
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = int(stream.get_length() * stream.mix_rate)
	_streams[key] = stream
	return stream


static func _numbered(pattern: String, count: int, first := 0) -> Array:
	var files := []
	for i in count:
		files.append(pattern % (first + i))
	return files


static func _silent() -> bool:
	return DisplayServer.get_name() == "headless"
