extends GdUnitTestSuite
## Wild animals on the server (M76 task 2): herds are a pure function of the seed, placed off the
## arrival, the boss disc and deep water; the animal body is on a layer no player or enemy masks;
## two peers decode the same herd from the server's sends; a struck animal runs (faster) with its
## herd; a bolt kills a hare once and it drops meat; kills survive a world file and regrow; the
## herd cap holds and herds sleep far from players.

const SEED := 1234
const PEER := 5
const OTHER := 6

var _world: World
var _realm: RealmDef
var _animals: Animals
var _player: SimPlayer
var _looting: Looting
var _sent: Array = []


func before_test() -> void:
	_realm = Layout.realms()[0]
	_world = auto_free(World.new(false)) as World
	add_child(_world)
	_world.build(SEED, "t")
	_animals = _world.animals
	_looting = auto_free(Looting.new()) as Looting
	_looting.world = _world
	_animals.looting = _looting
	# The timers stay off (server false): each test runs think, step and send itself.
	_player = _add_player(PEER)
	_sent.clear()
	_animals.relayed.connect(
		func(id: int, method: StringName, args: Array) -> void: _sent.append([id, method, args])
	)
	_animals.join(PEER)


func after_test() -> void:
	Layout.set_world_seed(0)


func _add_player(peer: int) -> SimPlayer:
	var player := SimPlayer.new()
	player.name = "Player%d" % peer
	player.peer_id = peer
	_world.players.add_child(player)
	return player


## The Barrowlands herd of a kind nearest the arrival.
func _herd(kind: StringName) -> Herd:
	var arrival := _realm.arrival.normalized()
	var best: Herd = null
	for herd in Herd.all(_realm, SEED):
		if herd.def.id != kind:
			continue
		if best == null or herd.direction.dot(arrival) > best.direction.dot(arrival):
			best = herd
	return best


## Stands the player `meters` from a point on the ground (toward the realm's arrival side).
func _stand_near(at: Vector3, meters: float) -> void:
	var up := (at - _realm.center).normalized()
	var away := SimPlayer._tangent(Vector3.FORWARD, up)
	var spot := (at - _realm.center + away * meters).normalized()
	_player.place(Terrain.surface(_realm, SEED, spot), -away)


## Wakes a herd with the player `meters` from its center, its ground built.
func _wake(herd: Herd, meters: float) -> Array:
	_world.chunks.ensure_around(herd.position, 60.0)
	_stand_near(herd.position, meters)
	_animals.think()
	return _animals.awake().filter(func(a: Animal) -> bool: return a.herd == herd)


func test_herds_are_pure_and_placed() -> void:
	var text := ""
	for realm in Layout.realms():
		var herds := Herd.all(realm, SEED)
		assert_bool(herds == Herd.all(realm, SEED)).is_true()
		var field := Terrain.Field.new(realm, SEED)
		var wanted := 0
		var animals := 0
		for def in Herd.defs():
			wanted += def.herds.get(realm.id, 0)
		assert_int(herds.size()).is_greater(int(wanted * 0.9))
		var ids := {}
		for herd in herds:
			animals += herd.size
			assert_bool(ids.has(herd.id)).is_false()
			ids[herd.id] = true
			assert_int(herd.size).is_between(herd.def.herd_min, herd.def.herd_max)
			var from_arrival := herd.direction.angle_to(realm.arrival.normalized()) * realm.radius
			assert_float(from_arrival).is_greater(Herd.ARRIVAL_CLEAR)
			assert_bool(field.site.covers(herd.direction)).is_false()
			var depth := 0.0 if realm.slag else herd.def.max_depth
			assert_float(field.water_depth(herd.direction)).is_less_equal(depth)
			for other in herds:
				if other != herd:
					assert_float(herd.distance(other.direction)).is_greater(Herd.MIN_APART - 0.01)
		text += "%s %d herds %d animals; " % [realm.id, herds.size(), animals]
	print("Herds under seed %d: %s" % [SEED, text])


func test_animals_meet_no_player_or_enemy_body() -> void:
	var animal := _wake(_herd(&"deer"), 60.0)[0] as Animal
	assert_int(animal.collision_layer).is_equal(Animal.LAYER)
	assert_int(animal.collision_mask).is_equal(SimPlayer.LAYER_WORLD)
	var walkers := SimPlayer.LAYER_WORLD | SimPlayer.LAYER_PLAYERS | SimPlayer.LAYER_ENEMIES
	assert_int(Animal.LAYER & walkers).is_equal(0)
	assert_int(_player.collision_mask & Animal.LAYER).is_equal(0)
	var enemy := _world.pool_slot(5)
	assert_int(enemy.collision_mask & Animal.LAYER).is_equal(0)


func test_two_peers_see_the_same_herd() -> void:
	var herd := _herd(&"deer")
	var awake := _wake(herd, 60.0)
	assert_int(awake.size()).is_equal(herd.size)
	var other := _add_player(OTHER)
	other.place(_player.global_position + _player.ref_forward * 3.0, Vector3.BACK)
	_animals.join(OTHER)
	for n in 5:
		_animals.step()
	_sent.clear()
	_animals.send()
	var clients := {PEER: Animals.new(), OTHER: Animals.new()}
	for entry: Array in _sent:
		assert_str(String(entry[1])).is_equal("animals")
		(clients[entry[0]] as Animals).receive(entry[2][0])
	var a: Animals = clients[PEER]
	var b: Animals = clients[OTHER]
	var near := _animals.awake().filter(
		func(x: Animal) -> bool:
			return x.global_position.distance_to(_player.global_position) < Animals.SEND_RADIUS
	)
	assert_int(a.seen.size()).is_equal(near.size())
	assert_array(a.seen.keys()).contains_exactly_in_any_order(b.seen.keys())
	for animal: Animal in awake:
		var seen: Animals.Seen = a.seen[animal.id]
		assert_int(seen.kind).is_equal(Herd.IDS.find(&"deer"))
		assert_vector(seen.position).is_equal(animal.global_position)
		assert_vector((b.seen[animal.id] as Animals.Seen).position).is_equal(seen.position)
		assert_float(seen.facing.angle_to(animal.facing)).is_less(0.05)
	# An older send arriving late is dropped.
	var before := (a.seen[awake[0].id] as Animals.Seen).position
	_animals.step()
	a.receive(Animals.encode(0, [awake[0]] as Array[Animal]))
	assert_vector((a.seen[awake[0].id] as Animals.Seen).position).is_equal(before)
	for client: Animals in clients.values():
		client.free()


func test_a_struck_animal_runs_with_its_herd() -> void:
	var herd := _herd(&"deer")
	var awake := _wake(herd, 60.0)
	await get_tree().physics_frame
	var animal: Animal = awake[0]
	var up := (animal.global_position - _realm.center).normalized()
	var away := SimPlayer._tangent(Vector3.FORWARD, up)
	_player.place(animal.global_position - away * (animal.def.radius + 1.0), away)
	_player.main_hand = Items.index(&"axe_bronze")
	_player.weapon = SimPlayer.Weapon.SWORD
	_player.attack = Combat.player_attack_index(&"axe_1")
	var def := Combat.player_attack(_player.attack)
	_player.action = SimPlayer.Action.ATTACK
	_player.action_time = def.windup_ticks() + 1
	_animals.after_tick(100)
	_animals.after_tick(100)
	var damage := Animals.melee_damage(_player, def)
	assert_float(damage).is_greater(0.0)
	assert_float(animal.health).is_equal_approx(animal.def.health - damage, 0.01)
	assert_int(animal.mode).is_equal(Animal.Mode.FLEE)
	assert_float(animal.speed_now()).is_equal_approx(
		animal.def.run_speed * animal.def.hit_speed, 0.01
	)
	for mate: Animal in awake:
		assert_int(mate.mode).is_equal(Animal.Mode.FLEE)
	_player.action = SimPlayer.Action.NONE
	var start := animal.global_position
	for n in 10:
		_animals.step()
	var moved := animal.global_position - start
	moved -= up * moved.dot(up)
	assert_float(moved.length()).is_greater(animal.def.run_speed * 0.5)
	assert_float(moved.dot(away)).is_greater(0.0)
	# It ran on the chunk's collision, not through it.
	var ground := Terrain.surface(
		_realm, SEED, (animal.global_position - _realm.center).normalized()
	)
	assert_float(animal.global_position.distance_to(ground)).is_less(0.6)
	assert_bool(animal.is_on_floor()).is_true()


func test_a_bolt_kills_a_hare_once_and_it_drops_meat() -> void:
	var herd := _herd(&"hare")
	var hare: Animal = _wake(herd, 40.0)[0]
	var up := (hare.global_position - _realm.center).normalized()
	var way := SimPlayer._tangent(hare.global_position - _player.global_position, up)
	_player.bolt_life[0] = 60
	_player.bolt_pos[0] = hare.center() + way * 0.3
	_player.bolt_vel[0] = way * 40.0
	_player.bolt_damage[0] = 20.0
	_player.bolt_item[0] = 0
	_animals.after_tick(300)
	assert_bool(hare.alive()).is_false()
	assert_array(_animals.killed[herd.id]).has_size(1)
	# A replay of the same tick names the same shot.
	_animals.after_tick(300)
	assert_array(_animals.killed[herd.id]).has_size(1)
	var items := {}
	for entry: WorldObjects.Entry in _looting.objects.entries.values():
		items[entry.stack().id] = items.get(entry.stack().id, 0) + entry.stack().count
	assert_int(items.get(&"meat_raw", 0)).is_greater_equal(1)
	assert_int(items.get(&"hide", 0)).is_greater_equal(1)
	# The corpse goes after DEATH_SHOW, and the herd wakes one short until it regrows.
	for n in ceili(Animal.DEATH_SHOW / Animals.STEP) + 1:
		_animals.step()
	assert_bool(is_instance_valid(hare) and not hare.is_queued_for_deletion()).is_false()


func test_kills_are_saved_and_regrow() -> void:
	var herd := _herd(&"boar")
	_looting.world_seconds = 100.0
	_animals.hit(_wake(herd, 60.0)[0], 1000.0, _player.global_position, PEER)
	var saved: Variant = JSON.parse_string(JSON.stringify(_animals.to_save()))
	var loaded := Animals.new()
	loaded.world_seed = SEED
	loaded.looting = _looting
	loaded.restore(saved)
	assert_array(loaded.killed[herd.id]).contains_exactly([100.0])
	loaded.regrow()
	assert_bool(loaded.killed.has(herd.id)).is_true()
	_looting.world_seconds = 100.0 + herd.def.regrow + 1.0
	loaded.regrow()
	assert_bool(loaded.killed.has(herd.id)).is_false()
	(saved as Dictionary)["version"] = Herd.VERSION + 1
	loaded.restore(saved)
	assert_bool(loaded.killed.is_empty()).is_true()
	loaded.restore("broken")
	assert_bool(loaded.killed.is_empty()).is_true()
	loaded.free()


func test_the_cap_holds_and_far_herds_sleep() -> void:
	var herds := Herd.all(_realm, SEED)
	for i in 24:
		var player := _player if i == 0 else _add_player(100 + i)
		player.place(herds[i * 4].position, Vector3.BACK)
	_animals.think()
	assert_int(_animals.awake_count()).is_greater(Animals.MAX_AWAKE / 2)
	assert_int(_animals.awake_count()).is_less_equal(Animals.MAX_AWAKE)
	assert_int(_animals.awake_count()).is_equal(_animals.get_child_count())
	for node in _world.players.get_children():
		(node as SimPlayer).place(Terrain.surface(_realm, SEED, _realm.arrival), Vector3.BACK)
	_animals.think()
	for herd in herds:
		if herd.position.distance_to(_player.global_position) < Animals.SLEEP:
			continue
		assert_bool(_animals.awake().any(func(a: Animal) -> bool: return a.herd == herd)).is_false()
