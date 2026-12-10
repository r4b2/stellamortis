class_name Gathering
extends Node
## Felling trees and breaking rock (M58). Made by World on every peer: `felled` (the world's diff
## from the seed, ResourceNodes) is shared with TerrainChunks, which turns a felled node's shape
## off. Nothing here is rolled back: the server reads each tool swing after the rollback step,
## keeps the nodes' health in memory, decides the fall and the regrowth and tells clients by
## reliable RPC, with a snapshot at join.

## Something was sent to a peer (`method` of Net with `args`); tests listen here.
signal relayed(peer_id: int, method: StringName, args: Array)
## Client: a node fell or stood again (views re-pack the chunk; `fell` plays the fall).
signal changed(key: Vector4i, index: int, fell: bool)
## Client: a tool struck a node (chips and a sound; `bounced`: the tool was too weak).
signal struck(key: Vector4i, index: int, bounced: bool)

const GROUP := &"gathering"
## Seconds between two regrowth checks on the server.
const REGROW_EVERY := 5.0
## A node does not stand up again with a player this close to its body (m).
const REGROW_CLEAR := 1.5
## Meters around a swing whose chunks are searched.
const SEARCH := 8.0

## Chunk key -> {point index: world second it fell}. Mutated in place (TerrainChunks shares it).
var felled := {}
var chunks: TerrainChunks
## Server only.
var net: Net
var players: Node
var looting: Looting
var server := false

var _peers := {}
## Server memory: chunk key -> {index: hit points left} of nodes struck but standing.
var _health := {}
## Server memory: peer id -> the last counted swing's [start tick, active end tick].
var _swings := {}
var _since := 0.0


func _init() -> void:
	name = "Gathering"
	add_to_group(GROUP)


## Client: follows the server's node messages.
func listen(to: Net) -> void:
	to.nodes_received.connect(func(list: Array) -> void: restore(list))
	to.node_felled_received.connect(
		func(key: Vector4i, index: int) -> void: _mark(key, index, true, 0.0)
	)
	to.node_regrown_received.connect(
		func(key: Vector4i, index: int) -> void: _mark(key, index, false, 0.0)
	)
	to.node_hit_received.connect(
		func(key: Vector4i, index: int, bounced: bool) -> void: struck.emit(key, index, bounced)
	)


## Replaces the diff with a saved or sent list (ResourceNodes.to_list).
func restore(list: Variant) -> void:
	var before := felled.keys()
	felled.clear()
	felled.merge(ResourceNodes.from_list(list))
	for key: Vector4i in before + felled.keys():
		if chunks != null:
			chunks.refell(key)
		changed.emit(key, -1, false)


## Server: a joining peer gets the whole diff.
func join(peer_id: int) -> void:
	_peers[peer_id] = true
	_send(peer_id, &"nodes", [ResourceNodes.to_list(felled)])


func leave(peer_id: int) -> void:
	_peers.erase(peer_id)
	_swings.erase(peer_id)


## Server, after each rollback tick (resimulated ones too; GameServer connects it): a melee
## swing of a tool on its first active tick strikes the nearest node in its arc, once per swing.
func after_tick(tick: int) -> void:
	if players == null or chunks == null:
		return
	for node in players.get_children():
		var player := node as SimPlayer
		if player == null or not player.swinging() or Downed.fallen(player):
			continue
		var def := Combat.player_attack(player.attack)
		if not def.melee() or player.action_time != def.windup_ticks() + 1:
			continue
		var item := Items.def(player.active_item())
		if item == null or item.tool == &"":
			continue
		var start := tick - player.action_time
		var last: Array = _swings.get(player.peer_id, [])
		if not last.is_empty() and start <= int(last[1]):
			continue
		_swings[player.peer_id] = [start, start + def.active_end_ticks()]
		swing(player, def, item)


## Server: one tool swing; returns what it struck ([key, index], or [] for nothing).
func swing(player: SimPlayer, def: AttackDef, item: ItemDef) -> Array:
	var realm := Layout.realm_at(player.global_position)
	if realm == null:
		return []
	var near := {}
	for key: Vector4i in TerrainChunks.around(player.global_position, SEARCH):
		if chunks.points.has(key):
			near[key] = chunks.points[key]
	var origin := player.center() + player.facing * def.offset - realm.center
	var found := ResourceNodes.struck(
		near, felled, origin, player.facing, player.up, def.reach, def.arc_degrees
	)
	if found.is_empty():
		return found
	var key: Vector4i = found[0]
	var index: int = found[1]
	var point: Scatter.Point = chunks.points[key][index]
	var hit := ResourceNodes.hit_of(point, item, player.stats.gather)
	for peer: int in _peers:
		_send(peer, &"node_hit", [key, index, hit <= 0.0])
	if hit <= 0.0:
		var node_def := ResourceNodes.def_of(point.kind)
		var needs := "an axe" if node_def.tool == &"axe" else "a pickaxe"
		var text := "Too weak a tool" if item.tool == node_def.tool else "Needs %s" % needs
		_send(player.peer_id, &"notice", [text])
		return found
	if not _health.has(key):
		_health[key] = {}
	var left: float = _health[key].get(index, ResourceNodes.health_of(point)) - hit
	_health[key][index] = left
	if left <= 0.0:
		fell(key, index, player.peer_id)
	return found


## Server: a node falls: its shape goes, everyone hears, its drops burst out.
func fell(key: Vector4i, index: int, by: int) -> void:
	var point: Scatter.Point = chunks.points[key][index]
	var realm: RealmDef = Layout.realms()[key.x]
	var seconds := looting.world_seconds if looting != null else 0.0
	(_health.get(key, {}) as Dictionary).erase(index)
	_mark(key, index, true, seconds)
	for peer: int in _peers:
		_send(peer, &"node_felled", [key, index])
	if looting != null:
		var stacks: Array = []
		var drops := ResourceNodes.drops_of(point)
		for id: StringName in drops:
			stacks.append(Inventory.Stack.new(id, drops[id]))
		var spot := realm.center + point.position + point.up * 0.3
		looting._scatter(spot, point.up, stacks, hash([key, index, seconds]), 0.6, 0.0)
	if EventLog.server:
		EventLog.emit_now("fell", {"peer": by, "kind": Scatter.Kind.keys()[point.kind]})


func _process(delta: float) -> void:
	if not server:
		return
	_since += delta
	if _since >= REGROW_EVERY:
		_since = 0.0
		regrow()


## Server: felled nodes in loaded chunks whose time has come stand again (none on a player).
func regrow() -> void:
	var seconds := looting.world_seconds if looting != null else 0.0
	for key: Vector4i in felled.keys():
		var list: Array = chunks.points.get(key, [])
		if list.is_empty():
			continue
		var realm: RealmDef = Layout.realms()[key.x]
		for index: int in (felled[key] as Dictionary).keys():
			var point: Scatter.Point = list[index]
			var def := ResourceNodes.def_of(point.kind)
			if def.regrow <= 0.0 or seconds - float(felled[key][index]) < def.regrow:
				continue
			if _someone_near(realm.center + point.position, point.body + REGROW_CLEAR):
				continue
			_mark(key, index, false, 0.0)
			for peer: int in _peers:
				_send(peer, &"node_regrown", [key, index])


func _someone_near(at: Vector3, reach: float) -> bool:
	for node in players.get_children():
		if (node as Node3D).global_position.distance_to(at) < reach:
			return true
	return false


func _mark(key: Vector4i, index: int, down: bool, seconds: float) -> void:
	if down:
		if not felled.has(key):
			felled[key] = {}
		felled[key][index] = seconds
	elif felled.has(key):
		(felled[key] as Dictionary).erase(index)
		if (felled[key] as Dictionary).is_empty():
			felled.erase(key)
	if chunks != null:
		chunks.refell(key)
	changed.emit(key, index, down)


func _send(peer_id: int, method: StringName, args: Array) -> void:
	relayed.emit(peer_id, method, args)
	if net != null:
		net.callv(&"rpc_id", [peer_id, method] + args)
