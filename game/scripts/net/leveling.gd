class_name Leveling
extends Node
## Levels, XP and perks on the server (M57), one entry per player, next to Inventories. Not
## rolled back: kills (Spawner.killed, once per enemy), shrines lit (Shrines.lighted) and the
## Warden pay here, a death takes the progress XP for the grave (Graves), and the perks go to
## Inventories, which turns them into Stats. Every change is told to the owner (`changed`:
## GameServer sends Net.progress and marks the character to be saved).

## A player's level, XP or perks changed.
signal changed(peer_id: int)
## A player reached a new level (GameServer tells everyone: the view glows).
signal leveled(peer_id: int, level: int)

var world: World
var inventories: Inventories

## Peer id -> level, progress XP toward the next level, tree perks taken.
var _level := {}
var _xp := {}
var _perks := {}


## A joining player with its saved progress (CharacterSave.progress_of: already clamped).
func add_peer(peer_id: int, saved: Dictionary) -> void:
	_level[peer_id] = int(saved.get("level", 1))
	_xp[peer_id] = int(saved.get("xp", 0))
	var list: Array[StringName] = []
	list.assign(saved.get("perks", []))
	_perks[peer_id] = list
	inventories.set_perks(peer_id, list)


func remove_peer(peer_id: int) -> void:
	_level.erase(peer_id)
	_xp.erase(peer_id)
	_perks.erase(peer_id)


func level(peer_id: int) -> int:
	return _level.get(peer_id, 1)


func xp(peer_id: int) -> int:
	return _xp.get(peer_id, 0)


func perks(peer_id: int) -> Array[StringName]:
	var list: Array[StringName] = []
	list.assign(_perks.get(peer_id, []))
	return list


## Points left to spend: one per level after the first, one per perk.
func points(peer_id: int) -> int:
	return level(peer_id) - 1 - perks(peer_id).size()


## What the character file keeps and Net.progress sends.
func progress(peer_id: int) -> Dictionary:
	var ids := perks(peer_id).map(func(id: StringName) -> String: return String(id))
	return {"level": level(peer_id), "xp": xp(peer_id), "perks": ids}


## The level cap in this world (Levels.cap of the fallen bosses).
func cap() -> int:
	return Levels.data().cap(world.flags().size())


## Gives XP to a player (capped by the world's flags).
func give(peer_id: int, amount: int) -> void:
	if not _level.has(peer_id) or amount <= 0:
		return
	var before := level(peer_id)
	var after := Levels.data().gain(before, xp(peer_id), amount, cap())
	_level[peer_id] = after.x
	_xp[peer_id] = after.y
	changed.emit(peer_id)
	if after.x > before:
		leveled.emit(peer_id, after.x)
		if EventLog.server:
			EventLog.emit_now("level", {"peer": peer_id, "level": after.x})


## A death: the progress XP leaves the player (it goes into the grave); returns it.
func drop(peer_id: int) -> int:
	var lost := xp(peer_id)
	if lost > 0:
		_xp[peer_id] = 0
		changed.emit(peer_id)
	return lost


## An enemy fell (Spawner.killed, once): its XP to every living player within share_radius and
## to every living player who damaged it; a boss pays everyone in its realm.
func on_kill(enemy: Enemy, boss: bool) -> void:
	var amount := enemy.def.xp
	if amount <= 0:
		return
	var realm := Layout.realm_at(enemy.global_position)
	var radius := Levels.data().share_radius
	for peer_id: int in _level:
		var player := world.player(peer_id)
		if player == null:
			continue
		if boss:
			if Layout.realm_at(player.global_position) == realm:
				give(peer_id, amount)
			continue
		var near := player.global_position.distance_to(enemy.global_position) <= radius
		if player.action != SimPlayer.Action.DEAD and (near or enemy.damagers.has(peer_id)):
			give(peer_id, amount)


## A shrine was lit for the first time (a discovery): everyone in its realm.
func on_lit(_peer_id: int, key: String) -> void:
	var site := ShrineSite.by_key(key)
	if site == null:
		return
	for peer_id: int in _level:
		var player := world.player(peer_id)
		if player != null and Layout.realm_at(player.global_position) == site.realm:
			give(peer_id, Levels.data().shrine_xp)
