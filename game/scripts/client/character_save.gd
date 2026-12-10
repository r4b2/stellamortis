class_name CharacterSave
extends RefCounted
## The character file (M23): `user://characters/<name>.json`, kept on the player's machine and
## sent with hello, so it travels between worlds and servers (the server trusts it, clamped).
## Fields: `version`, `id` (the player ID graves know it by), `name`, `inventory`
## (Inventory.to_dict), `junk` (item ids starred as junk) and, from version 2 (M46), `known`
## (enemy kind id -> names of the damage types seen it take more or less of); M57 adds level and
## perks. Version 1 files read with no known weaknesses. Version 3 (M51): items carry a rarity
## and attributes (Inventory.Stack); older files read as they are, every item its def's rarity.
## `pins` (M54, no version change): the personal map pins, world seed (a string) -> list of pins
## (Party.pin_of form): a character travels between worlds, a pin means nothing in another one.
## `shrines` (M52, no version change): world seed (a string) -> the key of the shrine it last
## rested at there (ShrineSite.key), where it respawns; the server checks the shrine is lit.
## `progress` (M57, no version change: a missing one is level 1): level, progress XP and the
## tree perks taken (progress_of cleans it, so a hand edit cannot buy perks). Version 4 (M59):
## items carry an upgrade level, sockets and runes; older files read with none.

const VERSION := 4
const FOLDER := "user://characters/"


## The file of a character (the name cleaned to `[a-z0-9_-]`).
static func path(character_name: String) -> String:
	return FOLDER + SaveFile.clean(character_name, "player") + ".json"


## The file's content as a dictionary, empty when there is none or it is unusable (a broken file
## is kept aside by SaveFile). `id` is a string and `junk` an array of known items.
static func read(character_name: String) -> Dictionary:
	var data := SaveFile.read(path(character_name), VERSION)
	if data.is_empty():
		return {}
	var player_id: Variant = data.get("id")
	data["id"] = clean_id(player_id) if player_id is String else ""
	data["inventory"] = data["inventory"] if data.get("inventory") is Dictionary else {}
	data["junk"] = junk_of(data.get("junk"))
	data["known"] = known_of(data.get("known"))
	data["pins"] = pins_of(data.get("pins"))
	data["shrines"] = shrines_of(data.get("shrines"))
	data["progress"] = progress_of(data.get("progress"))
	return data


## The character as it is written and sent.
static func make(
	player_id: String,
	character_name: String,
	inventory: Inventory,
	junk: Array[StringName],
	known := {},
	pins := {},
	shrines := {},
	progress := {}
) -> Dictionary:
	var saved_pins := {}
	for world_seed: String in pins:
		saved_pins[world_seed] = (pins[world_seed] as Array).map(Party.pin_to_save)
	return {
		"version": VERSION,
		"id": player_id,
		"name": character_name,
		"inventory": inventory.to_dict(),
		"junk": junk.map(func(id: StringName) -> String: return String(id)),
		"known": known,
		"pins": saved_pins,
		"shrines": shrines,
		"progress": progress_of(progress),
	}


static func write(
	player_id: String,
	character_name: String,
	inventory: Inventory,
	junk: Array[StringName],
	known := {},
	pins := {},
	shrines := {},
	progress := {}
) -> bool:
	var data := make(player_id, character_name, inventory, junk, known, pins, shrines, progress)
	return SaveFile.write(path(character_name), data)


## The personal pins out of a saved `pins`, whatever it holds: world seed strings to lists of
## pins (Party.pin_of), at most Party.PINS_MAX per world.
static func pins_of(saved: Variant) -> Dictionary:
	var out := {}
	if not saved is Dictionary:
		return out
	for world_seed: Variant in saved:
		if not (world_seed is String and saved[world_seed] is Array):
			continue
		var kept := []
		for entry: Variant in saved[world_seed]:
			var pin := Party.pin_of(entry)
			if not pin.is_empty() and kept.size() < Party.PINS_MAX:
				kept.append(pin)
		if not kept.is_empty():
			out[world_seed] = kept
	return out


## The respawn shrines out of a saved `shrines`, whatever it holds: world seed strings to
## "<realm>:<index>" keys (the server checks the shrine itself).
static func shrines_of(saved: Variant) -> Dictionary:
	var out := {}
	if saved is Dictionary:
		for world_seed: Variant in saved:
			var key: Variant = saved[world_seed]
			if world_seed is String and key is String and (key as String).length() <= 64:
				out[world_seed] = key
	return out


## Level, progress XP and tree perks out of a saved `progress`, whatever it holds: the level in 1
## to Levels.MAX_LEVEL, the XP in 0 to its need, known tree perks once each, at most one per level
## after the first (the server derives the points from these, so nothing can be bought).
static func progress_of(saved: Variant) -> Dictionary:
	var raw: Dictionary = saved if saved is Dictionary else {}
	var level := _int(raw.get("level"), 1, Levels.MAX_LEVEL)
	var xp := _int(raw.get("xp"), 0, Levels.data().need(level))
	var perks: Array[String] = []
	var listed: Variant = raw.get("perks")
	if listed is Array:
		for id: Variant in listed:
			var perk := Perks.by_id(StringName(id)) if id is String else null
			if perk == null or perk.tree == &"" or perks.has(id) or perks.size() >= level - 1:
				continue
			# Taken in order: a prerequisite comes before the perk that needs it.
			if perk.needs.all(func(need: StringName) -> bool: return perks.has(String(need))):
				perks.append(id)
	return {"level": level, "xp": xp, "perks": perks}


static func _int(value: Variant, low: int, high: int) -> int:
	if not (value is int or value is float) or not is_finite(float(value)):
		return low
	return clampi(int(clampf(float(value), low, high)), low, high)


## The known items out of a saved junk list, whatever the list holds.
static func junk_of(saved: Variant) -> Array[StringName]:
	var junk: Array[StringName] = []
	if saved is Array:
		for id: Variant in saved:
			if id is String and Items.has(StringName(id)) and not junk.has(StringName(id)):
				junk.append(StringName(id))
	return junk


## The known weaknesses out of a saved `known`, whatever it holds: enemy kind ids of
## Combat.ENEMY_KINDS to arrays of Combat.TYPE_NAMES, each name once.
static func known_of(saved: Variant) -> Dictionary:
	var known := {}
	if not saved is Dictionary:
		return known
	for id: Variant in saved:
		var names: Variant = saved[id]
		if not (id is String and Combat.ENEMY_KINDS.has(StringName(id)) and names is Array):
			continue
		var kept: Array[String] = []
		for type_name: Variant in names:
			if (
				type_name is String
				and Combat.TYPE_NAMES.has(StringName(type_name))
				and not kept.has(type_name)
			):
				kept.append(type_name)
		if not kept.is_empty():
			known[id] = kept
	return known


## Adds the types of a hit that this enemy kind takes more or less of (EnemyDef.resist not 1) to
## `known`; true when something was new.
static func learn(known: Dictionary, kind: int, shares: Dictionary[int, float]) -> bool:
	var id := String(Combat.ENEMY_KINDS[kind])
	var seen: Array = known.get(id, [])
	var added := false
	for type: int in shares:
		var type_name := String(Combat.TYPE_NAMES[type])
		if Combat.resist(kind, type) != 1.0 and not seen.has(type_name):
			seen.append(type_name)
			added = true
	if added:
		known[id] = seen
	return added


## A player ID as the server keeps it: at most 64 of letters, digits, "_" and "-".
static func clean_id(text: String) -> String:
	var out := ""
	for character in text.left(64):
		if character in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-":
			out += character
	return out
