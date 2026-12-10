extends GdUnitTestSuite
## Shrines (M52 task 1): the sites are a pure function of the realm and the seed, flat, dry,
## spread and off the boss disc, with scatter and camps kept away; Shrines lights, rests and
## breaks rests; a rested player respawns at its shrine; lit keys and the character's shrine
## round-trip.

const SEEDS := [1234, 99, 7]
const SEED := 1234
const PEER := 5

var _shrines: Shrines
var _player: SimPlayer
var _sent: Array = []


func _realm() -> RealmDef:
	return Layout.realms()[0]


func before_test() -> void:
	Layout.set_world_seed(SEED)
	var players := auto_free(Node3D.new()) as Node3D
	add_child(players)
	_player = SimPlayer.new()
	_player.name = "Player%d" % PEER
	_player.peer_id = PEER
	players.add_child(_player)
	_shrines = auto_free(Shrines.new()) as Shrines
	_shrines.players = players
	add_child(_shrines)
	_sent.clear()
	_shrines.relayed.connect(
		func(id: int, method: StringName, args: Array) -> void: _sent.append([id, method, args])
	)
	_shrines.join(PEER)


func after_test() -> void:
	Layout.set_world_seed(0)


## Stands the player still on the ground at a point (Party.player_holds).
func _stand(at: Vector3) -> void:
	_player.place(at)
	_player.velocity = Vector3.ZERO
	_player.grounded = true
	_player.action = SimPlayer.Action.NONE
	_player.invulnerable = 0
	_player.health = _player.max_health()


func _site(index: int) -> ShrineSite:
	return ShrineSite.all(_realm(), SEED)[index]


func _methods() -> Array:
	return _sent.map(func(entry: Array) -> StringName: return entry[1])


func test_sites_are_pure_and_cached() -> void:
	var a := ShrineSite.all(_realm(), SEED)
	assert_bool(is_same(ShrineSite.all(_realm(), SEED), a)).is_true()
	var again := ShrineSite._find(_realm(), SEED)
	for i in a.size():
		assert_vector(again[i].direction).is_equal(a[i].direction)
		assert_str(a[i].key()).is_equal("%s:%d" % [_realm().id, i])
		assert_object(ShrineSite.by_key(a[i].key())).is_same(a[i])
	assert_vector(ShrineSite.all(_realm(), 99)[1].direction).is_not_equal(a[1].direction)
	assert_object(ShrineSite.by_key("nowhere:1")).is_null()
	assert_object(ShrineSite.by_key("%s:%d" % [_realm().id, ShrineSite.COUNT])).is_null()
	assert_object(ShrineSite.by_key("junk")).is_null()


func test_sites_are_spread_flat_dry_and_off_the_boss_disc() -> void:
	for world_seed: int in SEEDS:
		var sites := ShrineSite.all(_realm(), world_seed)
		assert_int(sites.size()).is_equal(ShrineSite.COUNT)
		var field := Terrain.Field.new(_realm(), world_seed)
		for i in sites.size():
			var site := sites[i]
			assert_bool(field.site.covers(site.direction, ShrineSite.CLEAR)).is_false()
			assert_float(field.height(site.direction)).is_greater(field.water_line())
			for j in range(i + 1, sites.size()):
				var apart := site.distance(sites[j].direction)
				assert_float(apart).is_greater_equal(ShrineSite.MIN_APART - 0.01)
			if i > 0:
				var heights := ShrineSite._probe(_realm(), field, site.direction)
				assert_float(heights.max() - heights.min()).is_less_equal(ShrineSite.MAX_SPREAD)


func test_the_first_stands_beside_the_arrival() -> void:
	var spot: Array = Layout.arrival_spot(
		_realm(), ShrineSite.ARRIVAL_SPOT.x, ShrineSite.ARRIVAL_SPOT.y
	)
	assert_float(_site(0).position.distance_to(spot[0])).is_less(0.05)
	assert_bool(_shrines.is_lit(_site(0).key())).is_true()
	assert_bool(_shrines.is_lit(_site(1).key())).is_false()


func test_scatter_keeps_the_disc_clear_around_the_shrine_stone() -> void:
	for index in [0, 1, 2]:
		var site := _site(index)
		var chunk := Terrain.chunk_at(_realm(), site.direction)
		var stones := 0
		for point in Scatter.points(_realm(), SEED, chunk):
			if point.kind == Scatter.Kind.SHRINE:
				stones += 1
				assert_vector(point.position + _realm().center).is_equal_approx(
					site.position, Vector3.ONE * 0.01
				)
				continue
			var meters := site.distance(point.up)
			assert_float(meters).is_greater_equal(ShrineSite.CLEAR + point.body - 0.01)
		# Solid on every peer (TerrainChunks builds bodies from the points), with room to stand.
		assert_int(stones).is_equal(1)
		var shape := ScatterShape.of_kind(Scatter.Kind.SHRINE)
		var reach := shape.footprint(shape.size) + SimPlayer.RADIUS
		assert_float(reach).is_less(Layout.SPAWN_RADIUS)
		assert_float(reach).is_less(ShrineSite.REACH)
	# The camps' fit test leaves the shrines out (the stream must not change).
	var solids := Spawner.Solids.new(_realm(), SEED)
	for solid in solids._solids(Terrain.chunk_at(_realm(), _site(1).direction)):
		assert_object(solid.shape).is_not_same(ScatterShape.of_kind(Scatter.Kind.SHRINE))


func test_camps_keep_away() -> void:
	var sites := ShrineSite.all(_realm(), SEED)
	for point in Spawner.points(_realm(), SEED):
		var up := (point.position - _realm().center).normalized()
		assert_bool(ShrineSite.near_any(sites, up, ShrineSite.CAMP_CLEAR)).is_false()


func test_nearest_finds_a_shrine_in_reach_only() -> void:
	var site := _site(1)
	assert_object(ShrineSite.nearest(site.position + site.direction * 1.0)).is_same(site)
	var away := SimPlayer._tangent(Vector3.FORWARD, site.direction)
	assert_object(ShrineSite.nearest(site.position + away * (ShrineSite.REACH + 2.0))).is_null()


func test_use_lights_and_rests() -> void:
	var site := _site(1)
	_stand(site.position)
	assert_bool(_shrines.use(PEER, site.key())).is_true()
	assert_bool(_shrines.is_lit(site.key())).is_true()
	assert_array(_sent).contains([[PEER, &"shrine_lit", [site.key()]]])
	assert_array(_sent).contains([[PEER, &"resting", [PEER, true]]])
	# A second press while resting does nothing.
	assert_bool(_shrines.use(PEER, site.key())).is_false()
	_shrines.advance(Shrines.REST_SECONDS - 0.5)
	assert_bool(_shrines.rested.has(PEER)).is_false()
	_shrines.advance(1.0)
	assert_str(String(_shrines.rested[PEER])).is_equal(site.key())
	assert_array(_sent).contains([[PEER, &"rested", [site.key()]]])
	assert_bool(_shrines.resting.is_empty()).is_true()
	assert_array(_shrines.lit_to_list()).is_equal([site.key()])


func test_use_refuses_far_moving_dead_and_strangers() -> void:
	var site := _site(1)
	var away := SimPlayer._tangent(Vector3.FORWARD, site.direction)
	_stand(site.position + away * (ShrineSite.REACH + Shrines.REACH_SLACK + 1.0))
	assert_bool(_shrines.use(PEER, site.key())).is_false()
	_stand(site.position)
	_player.velocity = away * 3.0
	assert_bool(_shrines.use(PEER, site.key())).is_false()
	_stand(site.position)
	_player.action = SimPlayer.Action.DEAD
	assert_bool(_shrines.use(PEER, site.key())).is_false()
	_stand(site.position)
	assert_bool(_shrines.use(PEER + 1, site.key())).is_false()
	assert_bool(_shrines.use(PEER, "nowhere:0")).is_false()
	assert_bool(_shrines.is_lit(site.key())).is_false()
	assert_array(_methods()).not_contains([&"shrine_lit"])


func test_a_hit_or_a_step_breaks_the_rest() -> void:
	var site := _site(0)
	_stand(site.position)
	assert_bool(_shrines.use(PEER, site.key())).is_true()
	# A hit (any hit sets invulnerable); damage over time alone does not break it.
	_player.invulnerable = 5
	_shrines.advance(Shrines.REST_SECONDS + 1.0)
	assert_bool(_shrines.rested.has(PEER)).is_false()
	assert_array(_sent).contains([[PEER, &"notice", ["Rest broken"]]])
	assert_array(_sent).contains([[PEER, &"resting", [PEER, false]]])
	_stand(site.position)
	assert_bool(_shrines.use(PEER, site.key())).is_true()
	_player.velocity = SimPlayer._tangent(Vector3.FORWARD, site.direction) * 3.0
	_shrines.advance(Shrines.REST_SECONDS + 1.0)
	assert_bool(_shrines.rested.has(PEER)).is_false()


func test_respawns_at_the_rested_shrine_else_the_arrival() -> void:
	assert_vector(Shrines.respawn_point(_player)).is_equal(Layout.spawn_point(PEER))
	var site := _site(2)
	_shrines.lit[site.key()] = true
	_shrines.rested[PEER] = site.key()
	var spot := Shrines.respawn_point(_player)
	assert_vector(spot).is_equal(site.spawn_spot(PEER))
	assert_float(spot.distance_to(site.position)).is_less(Layout.SPAWN_RADIUS + 0.5)
	_player._respawn(Tuning.data())
	assert_float(_player.global_position.distance_to(spot)).is_less(0.01)
	assert_float(_player.health).is_equal(_player.max_health())


func test_join_keeps_only_a_lit_saved_shrine() -> void:
	var site := _site(3)
	_shrines.join(PEER + 1, site.key())
	assert_bool(_shrines.rested.has(PEER + 1)).is_false()
	assert_array(_sent).contains([[PEER + 1, &"shrines", [[], ""]]])
	_shrines.lit[site.key()] = true
	_shrines.join(PEER + 2, site.key())
	assert_str(String(_shrines.rested[PEER + 2])).is_equal(site.key())
	assert_vector(Shrines.spawn_of(_shrines, PEER + 2)).is_equal(site.spawn_spot(PEER + 2))
	_shrines.leave(PEER + 2)
	assert_bool(_shrines.rested.has(PEER + 2)).is_false()


func test_lit_keys_and_the_characters_shrine_round_trip() -> void:
	var keys := [_site(1).key(), _site(4).key()]
	var lit := Shrines.lit_from(keys + ["nowhere:2", 7, "%s:99" % _realm().id])
	assert_array(lit.keys()).contains_exactly_in_any_order(keys)
	assert_dict(Shrines.lit_from("junk")).is_empty()
	var saved := {"1234": _site(1).key(), "99": 5, 3: "x"}
	assert_dict(CharacterSave.shrines_of(saved)).is_equal({"1234": _site(1).key()})
	var data := CharacterSave.make(
		"id", "ana", Inventory.new(), [] as Array[StringName], {}, {}, {"1234": _site(1).key()}
	)
	var text := JSON.parse_string(JSON.stringify(data)) as Dictionary
	assert_dict(CharacterSave.shrines_of(text.get("shrines"))).is_equal({"1234": _site(1).key()})


func test_a_client_follows_the_servers_messages() -> void:
	var net := auto_free(Net.new()) as Net
	var client := auto_free(Shrines.new()) as Shrines
	add_child(client)
	client.listen(net)
	var heard: Array[String] = []
	client.rested_here.connect(func(key: String) -> void: heard.append(key))
	var me := client.multiplayer.get_unique_id()
	net.shrines_received.emit([_site(1).key()], _site(1).key())
	assert_bool(client.is_lit(_site(1).key())).is_true()
	assert_str(String(client.rested[me])).is_equal(_site(1).key())
	net.shrine_lit_received.emit(_site(2).key())
	net.rested_received.emit(_site(2).key())
	assert_bool(client.is_lit(_site(2).key())).is_true()
	assert_str(String(client.rested[me])).is_equal(_site(2).key())
	assert_array(heard).is_equal([_site(2).key()])


func test_travel_between_lit_shrines_of_a_realm() -> void:
	var home := _site(0)
	var far := _site(2)
	_stand(home.position + SimPlayer._tangent(Vector3.FORWARD, home.direction) * 2.0)
	# Unlit, the same shrine, a stranger, a key of nowhere: refused.
	assert_bool(_shrines.travel(PEER, far.key())).is_false()
	assert_bool(_shrines.travel(PEER, home.key())).is_false()
	assert_bool(_shrines.travel(PEER + 1, far.key())).is_false()
	assert_bool(_shrines.travel(PEER, "nowhere:1")).is_false()
	_shrines.lit[far.key()] = true
	# Away from a lit shrine: refused.
	_stand(_site(3).position)
	assert_bool(_shrines.travel(PEER, far.key())).is_false()
	_stand(home.position + SimPlayer._tangent(Vector3.FORWARD, home.direction) * 2.0)
	assert_bool(_shrines.travel(PEER, far.key())).is_true()
	assert_array(_sent).contains([[PEER, &"travelling", [far.key()]]])


## The move a travel queues lands at its tick like a gate: feet there, respawns bumped, still.
func test_a_queued_move_lands_at_its_tick() -> void:
	var world := auto_free(World.new(false)) as World
	add_child(world)
	var body := SimPlayer.new()
	body.name = "Player3"
	body.peer_id = 3
	world.players.add_child(body)
	var inventories := auto_free(Inventories.new()) as Inventories
	inventories.net = auto_free(Net.new()) as Net
	inventories.world = world
	add_child(inventories)
	inventories.add_peer(3)
	var feet := _site(0).spawn_spot(3)
	inventories.move(3, feet, 2)
	var tick := NetworkTime.tick + 2
	inventories._apply_gear(tick - 1)
	assert_int(body.respawns).is_equal(0)
	body.velocity = Vector3.ONE
	inventories._apply_gear(tick)
	assert_float(body.global_position.distance_to(feet)).is_less(0.01)
	assert_int(body.respawns).is_equal(1)
	assert_vector(body.velocity).is_equal(Vector3.ZERO)
	# A resimulated tick restores older state; the move is made again.
	body.global_position = Vector3.ZERO
	inventories._apply_gear(tick)
	assert_float(body.global_position.distance_to(feet)).is_less(0.01)


func test_views_rest_with_the_rest_emote() -> void:
	assert_str(String(Party.EMOTES[ShrinesView.rest_emote()][0])).is_equal("rest")
	var net := auto_free(Net.new()) as Net
	var client := auto_free(Shrines.new()) as Shrines
	add_child(client)
	client.listen(net)
	var changes: Array = []
	client.rest_changed.connect(func(id: int, on: bool) -> void: changes.append([id, on]))
	net.resting_received.emit(4, true)
	net.resting_received.emit(4, false)
	assert_array(changes).is_equal([[4, true], [4, false]])
