class_name Animals
extends Node
## Wild animals (M76). Made by World on every peer. Nothing here is rolled back: the server wakes
## the herds near players (Herd, counted and never ticked while asleep), moves their Animal bodies
## a few times a second, reads player swings and bolts after each rollback tick like Gathering,
## and sends each peer the awake animals near its player unreliably; clients keep the newest
## (`seen`) and AnimalsView draws them. Kills and their regrowth are saved in the world file.

## Something was sent to a peer (`method` of Net with `args`); tests listen here.
signal relayed(peer_id: int, method: StringName, args: Array)

## Server: seconds between wake and sleep checks (and regrowth).
const THINK_EVERY := 0.5
## Server: seconds per movement step.
const STEP := 0.1
## Server: seconds between two sends to each peer.
const SEND_EVERY := 0.2
## A herd wakes with its center this close to a player (m); the chunks around players reach
## TerrainChunks.LOAD_RADIUS, so its ground is there or on the way.
const WAKE := 140.0
## ...and sleeps once no player is within this of its center.
const SLEEP := 180.0
## The herd cap: awake animals (corpses too) at most, over every player. Herds wake nearest first.
const MAX_AWAKE := 40
## Each peer hears of the awake animals this close to its player.
const SEND_RADIUS := 200.0
## Client: an animal not heard of for this many seconds is gone (slept, or out of range).
const FORGET := 1.0
## Bytes per animal in a send: u16 id, u8 kind, u8 mode (HIT bit), 3 x f32 position, u8 heading.
const ENTRY := 17
const HEADER := 2
const HIT := 0x80
## A bolt passes this close to an animal's sphere to hit it (Enemy.BOLT_RADIUS).
const BOLT_REACH := 0.2


## What a client knows of one animal: the newest send.
class Seen:
	extends RefCounted
	var kind := 0
	var mode := Animal.Mode.IDLE
	var position := Vector3.ZERO
	var facing := Vector3.FORWARD
	## The send carried a hit (the view's flinch).
	var hit := false
	## Time.get_ticks_msec() of the send it came in.
	var stamp := 0


var players: Node
var chunks: TerrainChunks
var world_seed := 0
## Server only.
var net: Net
var looting: Looting
var server := false
## Debug (--debug-animals=SECONDS:MODE): that many seconds after the server started, the nearest
## herd stands in a row ahead of the first player (screenshots). MODE: graze, idle, walk, still
## (running in place), run or dead.
var debug_kill_at := 0.0
var debug_mode := "run"
## Server: herd id -> world seconds of each kill not regrown yet (saved).
var killed := {}
## Client: animal id -> Seen.
var seen := {}

var _peers := {}
## Server: herd id -> Array[Animal] of the awake herds.
var _awake := {}
var _count := 0
var _herds := {}
var _fields := {}
## Server memory: peer id -> the last counted swing's [start tick, active end tick].
var _swings := {}
## Server memory: peer id -> {bolt slot: the shot key that last hit an animal}.
var _shots := {}
var _think_left := 0.0
var _step_left := 0.0
var _send_left := 0.0
var _sequence := 0
var _heard := -1


func _init() -> void:
	name = "Animals"


## Client: follows the server's sends.
func listen(to: Net) -> void:
	to.animals_received.connect(receive)


func join(peer_id: int) -> void:
	_peers[peer_id] = true


func leave(peer_id: int) -> void:
	_peers.erase(peer_id)
	_swings.erase(peer_id)
	_shots.erase(peer_id)


## Server: the herds of every realm, by id (drawn once).
func herds() -> Dictionary:
	if _herds.is_empty():
		for realm in Layout.realms():
			for herd in Herd.all(realm, world_seed):
				_herds[herd.id] = herd
	return _herds


## Server: the awake animals (corpses too).
func awake() -> Array[Animal]:
	var list: Array[Animal] = []
	for members: Array in _awake.values():
		list.append_array(members)
	return list


func awake_count() -> int:
	return _count


func _physics_process(delta: float) -> void:
	if server:
		tick(delta)
	else:
		var now := Time.get_ticks_msec()
		for id: int in seen.keys():
			if now - (seen[id] as Seen).stamp > FORGET * 1000.0:
				seen.erase(id)


## Server: runs the timers (tests call it with whole steps).
func tick(delta: float) -> void:
	_think_left -= delta
	if _think_left <= 0.0:
		_think_left += THINK_EVERY
		think()
	_step_left -= delta
	while _step_left <= 0.0:
		_step_left += STEP
		step()
	_send_left -= delta
	if _send_left <= 0.0:
		_send_left += SEND_EVERY
		send()


## Server: kills regrow; herds near players wake, nearest first under MAX_AWAKE; far ones sleep.
func think() -> void:
	if players == null:
		return
	regrow()
	var bodies := players.get_children()
	var wanted: Array = []
	for herd: Herd in herds().values():
		var near := _nearest(herd.position, bodies)
		if _awake.has(herd.id):
			if near > SLEEP:
				sleep(herd.id)
		elif near < WAKE:
			wanted.append([near, herd])
	wanted.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for entry: Array in wanted:
		var herd: Herd = entry[1]
		var living := herd.size - (killed.get(herd.id, []) as Array).size()
		if living > 0 and _count + living <= MAX_AWAKE:
			wake(herd, living)


func wake(herd: Herd, living: int) -> void:
	var field := _field(herd.realm)
	var east := herd.direction.cross(Vector3.UP if absf(herd.direction.y) < 0.9 else Vector3.RIGHT)
	east = east.normalized()
	var north := herd.direction.cross(east)
	var members: Array[Animal] = []
	for member in living:
		var animal := Animal.new(herd, member, field)
		var angle := TAU * member / living + herd.id
		var meters := herd.def.spread * (0.4 + 0.6 * fmod(member * 0.618, 1.0))
		var offset := (east * cos(angle) + north * sin(angle)) * meters
		animal.stand(herd.direction * herd.realm.radius + offset)
		add_child(animal)
		members.append(animal)
	_awake[herd.id] = members
	_count += members.size()


func sleep(herd_id: int) -> void:
	for animal: Animal in _awake.get(herd_id, []):
		animal.queue_free()
	_count -= (_awake.get(herd_id, []) as Array).size()
	_awake.erase(herd_id)


## Debug: the nearest herd stands in a row ahead of the first player; `debug_mode` graze keeps
## them grazing, dead kills the nearest, run leaves them to flee.
func _debug_stage(player: SimPlayer) -> void:
	var nearest: Animal
	for animal in awake():
		if (
			animal.alive()
			and (
				nearest == null
				or (
					animal.global_position.distance_to(player.global_position)
					< nearest.global_position.distance_to(player.global_position)
				)
			)
		):
			nearest = animal
	if nearest == null:
		return
	debug_kill_at = 0.0
	var realm := nearest.herd.realm
	var up := (player.global_position - realm.center).normalized()
	var ahead := SimPlayer._tangent(player.facing, up)
	var side := ahead.cross(up)
	var members: Array = _awake[nearest.herd.id]
	for i in members.size():
		var animal: Animal = members[i]
		var at := (
			player.global_position
			- realm.center
			+ ahead * (9.0 + (i % 2) * 2.5)
			+ side * (i - members.size() / 2.0) * 2.2
		)
		animal.stand(at)
		animal.facing = side
		animal.transform = Transform3D(SimPlayer.frame(up, side), animal.global_position)
		if debug_mode in ["graze", "idle", "walk", "still"]:
			animal.mode = {
				"graze": Animal.Mode.GRAZE,
				"idle": Animal.Mode.IDLE,
				"walk": Animal.Mode.WALK,
				"still": Animal.Mode.FLEE,
			}[debug_mode]
			animal.frozen = true
	if debug_mode == "dead":
		nearest.take_hit(INF, player.global_position)


## Server: every awake animal moves one STEP; corpses whose time is up go.
func step() -> void:
	if players == null:
		return
	var bodies := players.get_children()
	if (
		debug_kill_at > 0.0
		and Time.get_ticks_msec() >= debug_kill_at * 1000.0
		and not bodies.is_empty()
	):
		_debug_stage(bodies[0] as SimPlayer)
	for herd_id: int in _awake.keys():
		var members: Array = _awake[herd_id]
		for animal: Animal in members.duplicate():
			if not animal.alive() and animal.dead_left <= 0.0:
				members.erase(animal)
				animal.queue_free()
				_count -= 1
				continue
			animal.step(STEP, bodies, _loaded(animal.global_position))
		if members.is_empty():
			_awake.erase(herd_id)


## Server: each joined peer hears of the awake animals near its player.
func send() -> void:
	if _count == 0 or players == null:
		return
	_sequence = (_sequence + 1) & 0xFFFF
	var all := awake()
	for peer: int in _peers:
		var player := players.get_node_or_null("Player%d" % peer) as Node3D
		if player == null:
			continue
		var near: Array[Animal] = []
		for animal in all:
			if animal.global_position.distance_to(player.global_position) < SEND_RADIUS:
				near.append(animal)
		if not near.is_empty():
			_send(peer, &"animals", [encode(_sequence, near)])
	for animal in all:
		animal.hit = false


## The send of a list of animals (ENTRY bytes each after the sequence).
static func encode(sequence: int, list: Array[Animal]) -> PackedByteArray:
	var data := PackedByteArray()
	data.resize(HEADER + list.size() * ENTRY)
	data.encode_u16(0, sequence & 0xFFFF)
	var at := HEADER
	for animal in list:
		var position := animal.global_position
		var up := (position - animal.herd.realm.center).normalized()
		data.encode_u16(at, animal.id)
		data[at + 2] = animal.herd.kind
		data[at + 3] = animal.mode | (HIT if animal.hit else 0)
		data.encode_float(at + 4, position.x)
		data.encode_float(at + 8, position.y)
		data.encode_float(at + 12, position.z)
		data[at + 16] = Animal.heading_of(animal.facing, up)
		at += ENTRY
	return data


## Client: a send from the server (an older one than the last is dropped).
func receive(data: PackedByteArray) -> void:
	if data.size() < HEADER or (data.size() - HEADER) % ENTRY != 0:
		return
	var sequence := data.decode_u16(0)
	if _heard >= 0 and (sequence - _heard) & 0xFFFF >= 0x8000:
		return
	_heard = sequence
	var now := Time.get_ticks_msec()
	for at in range(HEADER, data.size(), ENTRY):
		var position := Vector3(
			data.decode_float(at + 4), data.decode_float(at + 8), data.decode_float(at + 12)
		)
		var realm := Layout.realm_at(position)
		var mode := data[at + 3] & ~HIT
		if data[at + 2] >= Herd.IDS.size() or mode > Animal.Mode.DEAD or realm == null:
			continue
		var id := data.decode_u16(at)
		var entry: Seen = seen.get(id)
		if entry == null:
			entry = Seen.new()
			seen[id] = entry
		entry.kind = data[at + 2]
		entry.mode = mode as Animal.Mode
		entry.hit = data[at + 3] & HIT != 0
		entry.position = position
		entry.facing = Animal.facing_of(data[at + 16], (position - realm.center).normalized())
		entry.stamp = now


## Server, after each rollback tick (resimulated ones too; GameServer connects it): a melee swing
## on its first active tick and a bolt on its tick's path hit the animals they reach, once each.
func after_tick(tick: int) -> void:
	if _count == 0 or players == null:
		return
	for node in players.get_children():
		var player := node as SimPlayer
		if player == null or Downed.fallen(player):
			continue
		_swing(player, tick)
		_bolts(player, tick)


func _swing(player: SimPlayer, tick: int) -> void:
	if not player.swinging():
		return
	var def := Combat.player_attack(player.attack)
	if not def.melee() or player.action_time != def.windup_ticks() + 1:
		return
	var start := tick - player.action_time
	var last: Array = _swings.get(player.peer_id, [])
	if not last.is_empty() and start <= int(last[1]):
		return
	_swings[player.peer_id] = [start, start + def.active_end_ticks()]
	var origin := player.center() + player.facing * def.offset
	var damage := melee_damage(player, def)
	for animal in awake():
		if (
			animal.alive()
			and Combat.in_arc(
				origin,
				player.facing,
				player.up,
				def.reach,
				def.arc_degrees,
				animal.center(),
				animal.def.radius
			)
		):
			hit(animal, damage, player.global_position, player.peer_id)


## A swing's damage on an animal: the attack's parts summed, with the charge (no types: animals
## resist nothing).
static func melee_damage(player: SimPlayer, def: AttackDef) -> float:
	var total := 0.0
	var parts := Loadout.parts(def, player.active_item())
	for part: int in parts:
		total += parts[part]
	return total * lerpf(1.0, player.weapon_type().charge_damage, player.charge)


func _bolts(player: SimPlayer, tick: int) -> void:
	var slots: Dictionary = _shots.get_or_add(player.peer_id, {})
	for i in SimPlayer.MAX_BOLTS:
		if player.bolt_life[i] <= 0 or Throws.thrown(player, i):
			continue
		# bolt_life falls by one a tick, so tick + life names the shot through its flight.
		var shot := tick + player.bolt_life[i]
		if slots.get(i, -1) == shot:
			continue
		var to := player.bolt_pos[i]
		var from := to - player.bolt_vel[i] / Combat.TICKRATE
		var animal := on_segment(from, to)
		if animal == null:
			continue
		slots[i] = shot
		var ammo := Items.def(player.bolt_item[i])
		hit(animal, player.bolt_damage[i] * (ammo.damage if ammo else 1.0), from, player.peer_id)


## The living awake animal a segment passes nearest its start, null for none.
func on_segment(from: Vector3, to: Vector3) -> Animal:
	var best: Animal = null
	var best_distance := INF
	for animal in awake():
		if not animal.alive():
			continue
		var at := Geometry3D.get_closest_point_to_segment(animal.center(), from, to)
		if at.distance_to(animal.center()) > animal.def.radius + BOLT_REACH:
			continue
		if from.distance_to(at) < best_distance:
			best = animal
			best_distance = from.distance_to(at)
	return best


## Server: damage from a point by a peer. The herd runs; a kill drops the kind's drops.
func hit(animal: Animal, amount: float, from: Vector3, by: int) -> void:
	var died := animal.take_hit(amount, from)
	for mate: Animal in _awake.get(animal.herd.id, []):
		mate.scare(from)
	if died:
		_died(animal, by)


func _died(animal: Animal, by: int) -> void:
	var seconds := _seconds()
	if not killed.has(animal.herd.id):
		killed[animal.herd.id] = []
	(killed[animal.herd.id] as Array).append(seconds)
	if looting != null:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([animal.id, seconds])
		var stacks: Array = []
		for item: StringName in animal.def.drops:
			var range_of: Vector2i = animal.def.drops[item]
			var count := rng.randi_range(range_of.x, range_of.y)
			if count > 0:
				stacks.append(Inventory.Stack.new(item, count))
		var up := animal.transform.basis.y
		looting._scatter(animal.center(), up, stacks, rng.randi(), 0.4, 0.0)
	if EventLog.server:
		EventLog.emit_now("hunt", {"peer": by, "kind": String(animal.def.id)})


## Server: kills older than their kind's regrow are forgotten (the herd is whole again at its
## next wake).
func regrow() -> void:
	var seconds := _seconds()
	for herd_id: int in killed.keys():
		var herd: Herd = herds().get(herd_id)
		if herd == null:
			killed.erase(herd_id)
			continue
		var left := (killed[herd_id] as Array).filter(
			func(at: float) -> bool: return seconds - at < herd.def.regrow
		)
		if left.is_empty():
			killed.erase(herd_id)
		else:
			killed[herd_id] = left


## The world file's "animals": the draw's version and the kills by herd id.
func to_save() -> Dictionary:
	var kills := {}
	for herd_id: int in killed:
		kills[str(herd_id)] = killed[herd_id]
	return {"version": Herd.VERSION, "killed": kills}


## A loaded file's "animals"; another Herd.VERSION, or anything broken, forgets the kills.
func restore(data: Variant) -> void:
	killed.clear()
	if not data is Dictionary:
		return
	var version: Variant = (data as Dictionary).get("version")
	var kills: Variant = (data as Dictionary).get("killed")
	if not (version is int or version is float) or int(version) != Herd.VERSION:
		return
	if not kills is Dictionary:
		return
	for key: Variant in kills:
		var list: Variant = kills[key]
		if not (key is String and (key as String).is_valid_int() and list is Array):
			continue
		var seconds: Array = []
		for at: Variant in list:
			if (at is int or at is float) and is_finite(float(at)):
				seconds.append(float(at))
		if not seconds.is_empty():
			killed[(key as String).to_int()] = seconds.slice(0, Herd.MAX_SIZE)


func _loaded(at: Vector3) -> bool:
	return chunks == null or chunks.bodies.has(chunks.key_at(at))


func _field(realm: RealmDef) -> Terrain.Field:
	if not _fields.has(realm.id):
		_fields[realm.id] = Terrain.Field.new(realm, world_seed)
	return _fields[realm.id]


func _seconds() -> float:
	return looting.world_seconds if looting != null else 0.0


static func _nearest(at: Vector3, bodies: Array[Node]) -> float:
	var best := INF
	for body in bodies:
		best = minf(best, (body as Node3D).global_position.distance_to(at))
	return best


func _send(peer_id: int, method: StringName, args: Array) -> void:
	relayed.emit(peer_id, method, args)
	if net != null:
		net.callv(&"rpc_id", [peer_id, method] + args)
