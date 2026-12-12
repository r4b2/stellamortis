extends GdUnitTestSuite
## Places to find, looks and chests (M75 task 2): the camps some places hold (a stream of their
## own, members clear of every wall, the drawn camps' ids untouched), the chests of lone chests
## and ruins (keyed "poi:", one table per kind, guarded only when the place holds a camp) and the
## set of found places (marked by a living player near, sent once, kept in the world file).

const SEED := 1234
const PLAYER := 1

var _world: World
var _looting: Looting
var _inventories: Inventories
var _player: SimPlayer
var _notices: Array[String] = []
var _added: Array[Dictionary] = []


func before_test() -> void:
	_world = auto_free(World.new(false)) as World
	add_child(_world)
	_world.build(SEED, "test")
	_world.add_spawner()
	_player = auto_free(SimPlayer.new()) as SimPlayer
	_player.peer_id = PLAYER
	_player.name = "Player%d" % PLAYER
	_world.players.add_child(_player)
	_inventories = auto_free(Inventories.new()) as Inventories
	_inventories.net = auto_free(Net.new()) as Net
	_inventories.world = _world
	add_child(_inventories)
	_inventories.add_peer(PLAYER)
	_looting = auto_free(Looting.new()) as Looting
	_looting.world = _world
	_looting.inventories = _inventories
	_notices.clear()
	_added.clear()
	_looting.notice.connect(func(_peer: int, text: String) -> void: _notices.append(text))
	_looting.added.connect(func(_id: int, data: Dictionary) -> void: _added.append(data))
	add_child(_looting)


func after_test() -> void:
	Layout.set_world_seed(0)


func test_place_camps_stand_at_ruins_and_towers_clear_of_the_walls() -> void:
	for realm in Layout.realms():
		var camps := Spawner.place_camps(realm, SEED)
		var ids := {}
		for point in camps:
			ids[point.camp] = true
		print("place camps in %s: %d, members %d" % [realm.id, ids.size(), camps.size()])
		assert_int(camps.size()).is_greater(0)
		var again := Spawner.place_camps(realm, SEED)
		assert_int(again.size()).is_equal(camps.size())
		var solids := Spawner.Solids.new(realm, SEED)
		var sites := PoiSite.all(realm, SEED)
		for i in camps.size():
			var point := camps[i]
			assert_vector(again[i].up).is_equal(point.up)
			assert_int(again[i].kind).is_equal(point.kind)
			assert_int(point.camp).is_greater_equal(Spawner.PLACE_CAMP)
			var site := sites[point.camp - Spawner.PLACE_CAMP]
			assert_float(site.def.camp_chance).is_greater(0.0)
			var reach := Spawner.CAMP_RADIUS * 2.0 + 3.0
			assert_float(site.distance(point.up)).is_less(reach)
			assert_bool(solids.blocked(point.up)).is_false()


func test_drawn_camps_keep_their_ids() -> void:
	# Place camps are units after the realm's drawn camps; the drawn ones are what points() says.
	for realm in Layout.realms():
		var drawn := Spawner.points(realm, SEED)
		var top := 0
		for point in drawn:
			top = maxi(top, point.camp)
		assert_int(top).is_less(Spawner.PLACE_CAMP)
	var spawner := _world.spawner
	var camps := Spawner.place_camps(Layout.realms()[0], SEED)
	assert_int(spawner.unit_of("barrowlands", camps[0].camp)).is_greater_equal(0)


func test_chests_stand_at_lone_chests_and_ruins_once() -> void:
	var expected := 0
	for realm in Layout.realms():
		for site in PoiSite.all(realm, SEED):
			if site.def.chest != &"":
				expected += 1
				assert_bool(_looting.objects.has_chest("poi:" + site.key())).is_true()
			else:
				assert_bool(_looting.objects.has_chest("poi:" + site.key())).is_false()
	assert_int(expected).is_greater(0)
	var before := _looting.objects.entries.size()
	_looting.seed_chests()
	assert_int(_looting.objects.entries.size()).is_equal(before)
	assert_str(String(PoiSite.all(Layout.realms()[0], SEED)[0].def.chest)).is_equal("chest_ruin")


func test_an_unguarded_chest_opens_once_with_its_places_table() -> void:
	var realm := Layout.realms()[0]
	var site: PoiSite = null
	for candidate in PoiSite.all(realm, SEED):
		if candidate.def.id == &"lone_chest":
			site = candidate
			break
	assert_object(site).is_not_null()
	var id := _chest_of(site)
	assert_int(id).is_greater(0)
	var entry := _looting.objects.at(id)
	assert_int(int(entry.flags["camp"])).is_equal(-1)
	assert_str(String(Looting._table_of(entry))).is_equal("chest_lone")
	_world.chunks.ensure_around(entry.position)
	_player.place(entry.position + entry.up * Layout.ARRIVAL_LIFT)
	var before := _added.size()
	assert_bool(_looting.open(PLAYER, id)).is_true()
	assert_int(_added.size()).is_greater(before)
	assert_bool(_looting.open(PLAYER, id)).is_false()


func test_a_ruin_with_a_camp_keeps_its_chest_shut_until_the_guards_fall() -> void:
	var realm := Layout.realms()[0]
	var camps := Spawner.place_camps(realm, SEED)
	var site: PoiSite = null
	for candidate in PoiSite.all(realm, SEED):
		if candidate.def.id == &"ruin" and candidate.index == camps[0].camp - Spawner.PLACE_CAMP:
			site = candidate
	if site == null:
		# The first place camp is a tower's: find any ruin that has one.
		for point in camps:
			var other := PoiSite.all(realm, SEED)[point.camp - Spawner.PLACE_CAMP]
			if other.def.id == &"ruin":
				site = other
				break
	assert_object(site).is_not_null()
	var id := _chest_of(site)
	var entry := _looting.objects.at(id)
	assert_int(int(entry.flags["camp"])).is_equal(Spawner.PLACE_CAMP + site.index)
	assert_str(String(Looting._table_of(entry))).is_equal("chest_ruin")
	_world.chunks.ensure_around(entry.position)
	_player.place(entry.position + entry.up * Layout.ARRIVAL_LIFT)
	assert_bool(_looting.open(PLAYER, id)).is_false()
	assert_array(_notices).contains(["The guards still stand"])


func test_found_places_are_marked_once_and_sent() -> void:
	var realm := Layout.realms()[0]
	var site := PoiSite.all(realm, SEED)[0]
	var sent: Array = []
	var places := _world.places
	places.relayed.connect(
		func(peer: int, method: StringName, args: Array) -> void: sent.append([peer, method, args])
	)
	places.join(PLAYER)
	assert_int(sent.size()).is_equal(1)
	assert_array(sent[0][2][0]).is_empty()
	_world.chunks.ensure_around(site.position)
	_player.place(site.position + site.direction * Layout.ARRIVAL_LIFT)
	places.check()
	assert_bool(places.found.has(site.key())).is_true()
	assert_int(sent.size()).is_equal(2)
	assert_array(sent[1][2][0]).contains([site.key()])
	places.check()
	assert_int(sent.size()).is_equal(2)
	# The world file keeps it; keys that name no place are dropped.
	var back := Places.found_from(places.to_list() + ["junk", "nowhere:1", 5])
	assert_array(back.keys()).is_equal([site.key()])
	assert_dict(Places.found_from("not a list")).is_empty()


func _chest_of(site: PoiSite) -> int:
	for id: int in _looting.objects.entries:
		var entry := _looting.objects.at(id)
		if entry.kind == WorldObjects.Kind.CHEST and entry.flags.get("key") == "poi:" + site.key():
			return id
	return -1
