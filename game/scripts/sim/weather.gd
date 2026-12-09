class_name Weather
extends RefCounted
## Weather (M44): a pure function of (realm, world seed, world seconds), so every peer sees the
## same sky from the synced world time alone. Time is cut into spells of Tuning.weather_spell
## seconds; each spell draws one kind from the realm's table (RealmDef.weather, weighted) that
## fades in and out over Tuning.weather_fade of the spell at each end, so spells meet at calm.
## View only in M44: nothing in the sim reads it.

## The kinds the effects know. Append only (ash and still fog come with later realms).
const KINDS: Array[StringName] = [&"clear", &"mist", &"drizzle", &"rain", &"gale"]


class State:
	extends RefCounted
	var kind := &"clear"
	## 0 to 1: how much of the kind there is now (always 0 when clear).
	var strength := 0.0
	## 0 to 1: how hard the wind blows (M45's sway reads it).
	var wind := 0.0


static func at(realm: RealmDef, world_seed: int, world_seconds: float) -> State:
	var t := Tuning.data()
	var spells := world_seconds / t.weather_spell
	var spell := floori(spells)
	var into := spells - spell
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(world_seed, realm.seed_salt, spell))
	var kind := _pick(realm.weather, rng.randf())
	var fade := smoothstep(0.0, t.weather_fade, into) * smoothstep(0.0, t.weather_fade, 1.0 - into)
	return make(kind, lerpf(t.weather_peak_min, 1.0, rng.randf()) * fade)


## Where the wind blows to (M45): a yaw in radians in the walker's local frame (0 along the
## frame's forward), one per spell, turning smoothly from one spell's into the next over the
## whole spell, so it never turns faster than half a turn per spell.
static func wind_direction(realm: RealmDef, world_seed: int, world_seconds: float) -> float:
	var spells := world_seconds / Tuning.data().weather_spell
	var spell := floori(spells)
	var from := _wind_yaw(realm, world_seed, spell)
	var to := _wind_yaw(realm, world_seed, spell + 1)
	return lerp_angle(from, to, smoothstep(0.0, 1.0, spells - spell))


static func _wind_yaw(realm: RealmDef, world_seed: int, spell: int) -> float:
	# Its own stream, so the weather's draws in `at` stay as they were.
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector4i(world_seed, realm.seed_salt, spell, 45))
	return rng.randf_range(-PI, PI)


## A weather of that kind and strength, its wind from Tuning (also --weather's pinned one).
static func make(kind: StringName, strength: float) -> State:
	var t := Tuning.data()
	var state := State.new()
	state.kind = kind
	state.strength = 0.0 if kind == &"clear" else clampf(strength, 0.0, 1.0)
	var wind: float = t.weather_wind.get(kind, t.calm_wind)
	state.wind = lerpf(t.calm_wind, wind, state.strength)
	return state


## The kind a roll in [0, 1) lands on, by weight; clear for an empty table.
static func _pick(table: Dictionary[StringName, float], roll: float) -> StringName:
	var total := 0.0
	for weight: float in table.values():
		total += weight
	roll *= total
	for kind: StringName in table:
		roll -= table[kind]
		if roll < 0.0:
			return kind
	return &"clear"
