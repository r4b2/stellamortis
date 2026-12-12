extends GdUnitTestSuite
## Places to find (M75 task 1): the sites are a pure function of the realm and the seed, kept off
## the arrival (its gates and stations), the boss disc, the shrines and water, apart from each
## other; Scatter clears their ground and stands their parts on every peer; camps keep away and
## Spawner.Solids sees the parts.

const SEEDS := [1234, 99, 7]
const SEED := 1234


func after_test() -> void:
	Layout.set_world_seed(0)


func test_sites_are_pure_and_cached() -> void:
	Layout.set_world_seed(SEED)
	for realm in Layout.realms():
		var a := PoiSite.all(realm, SEED)
		assert_bool(is_same(PoiSite.all(realm, SEED), a)).is_true()
		var again := PoiSite._find(realm, SEED)
		assert_int(again.size()).is_equal(a.size())
		for i in a.size():
			assert_vector(again[i].direction).is_equal(a[i].direction)
			assert_float(again[i].yaw).is_equal(a[i].yaw)
			assert_object(again[i].def).is_same(a[i].def)
			assert_object(PoiSite.by_key(a[i].key())).is_same(a[i])
		assert_vector(PoiSite.all(realm, 99)[0].direction).is_not_equal(a[0].direction)
	assert_object(PoiSite.by_key("nowhere:1")).is_null()
	assert_object(PoiSite.by_key("junk")).is_null()


func test_every_kind_has_places_and_known_parts() -> void:
	for def in PoiSite.defs():
		assert_str(String(def.id)).is_equal(String(PoiSite.IDS[PoiSite.defs().find(def)]))
		for realm in Layout.realms():
			assert_int(def.count.get(realm.id, 0)).is_greater(0)
		for part in def.parts:
			assert_bool(Scatter.Kind.has(String(part["kind"]).to_upper())).is_true()
			var at: Vector2 = part["at"]
			assert_float(at.length()).is_less(def.radius)
	# Under SEED every kind finds most of its places in every realm.
	for realm in Layout.realms():
		var sites := PoiSite.all(realm, SEED)
		for def in PoiSite.defs():
			var made := sites.filter(func(site: PoiSite) -> bool: return site.def == def).size()
			assert_int(made).is_greater_equal(ceili(def.count[realm.id] * 0.5))


func test_sites_keep_off_arrival_boss_shrines_and_water() -> void:
	for world_seed: int in SEEDS:
		Layout.set_world_seed(world_seed)
		for realm in Layout.realms():
			var field := Terrain.Field.new(realm, world_seed)
			var water := field.water_line()
			var shrines := ShrineSite.all(realm, world_seed)
			var sites := PoiSite.all(realm, world_seed)
			assert_int(sites.size()).is_greater(0)
			var taken: Array[Vector3] = []
			for portal in Layout.portals():
				if Layout.realm_at(portal.position) == realm:
					taken.append(portal.position)
			if realm == Layout.start_realm():
				for i in Layout.STATIONS.size():
					taken.append(Layout.station_post(i)[0])
				for i in Layout.DUMMIES.size():
					taken.append(Layout.dummy_post(i)[0])
			for site in sites:
				var reach := site.def.radius
				assert_bool(field.site.covers(site.direction, reach)).is_false()
				for spot in taken:
					assert_float(site.position.distance_to(spot)).is_greater(reach + 50.0)
				for shrine in shrines:
					var apart := shrine.distance(site.direction)
					assert_float(apart).is_greater(ShrineSite.CLEAR + reach)
				var heights := PoiSite._probe(realm, field, site.direction, reach)
				assert_float(heights.min()).is_greater_equal(water + PoiSite.WATER_MARGIN)
				assert_float(heights.max() - heights.min()).is_less_equal(site.def.max_spread)
				assert_float(field.water_depth(site.direction)).is_equal(0.0)
				for other in sites:
					if other != site:
						assert_float(site.distance(other.direction)).is_greater(
							PoiSite.MIN_APART - 0.01
						)
				taken.append(site.position)


func test_scatter_clears_the_ground_and_stands_the_parts() -> void:
	var realm := Layout.realms()[0]
	var sites := PoiSite.all(realm, SEED)
	var solids := Spawner.Solids.new(realm, SEED)
	for site in sites:
		var chunks := {Terrain.chunk_at(realm, site.direction): true}
		for part in site.def.parts:
			chunks[Terrain.chunk_at(realm, site.spot(part["at"]))] = true
		var parts := 0
		for chunk: Vector3i in chunks:
			# The same points on every call (every peer builds its collision from them).
			var again := Scatter.points(realm, SEED, chunk)
			var points := Scatter.points(realm, SEED, chunk)
			assert_int(again.size()).is_equal(points.size())
			for point in points:
				if point.kind >= Scatter.Kind.RUIN_WALL:
					if site.distance(point.up) < site.def.radius:
						parts += 1
					continue
				assert_float(site.distance(point.up)).is_greater_equal(
					site.def.radius + point.body - 0.01
				)
		assert_int(parts).is_equal(site.def.parts.size())
		# Spawner.Solids sees the parts; the camps' draw (without places) does not.
		for part in site.def.parts:
			assert_bool(solids.blocked(site.spot(part["at"]))).is_true()
	var before := Spawner.Solids.new(realm, SEED, false)
	for site in sites:
		for solid in before._solids(Terrain.chunk_at(realm, site.direction)):
			for kind in range(Scatter.Kind.RUIN_WALL, Scatter.Kind.size()):
				assert_object(solid.shape).is_not_same(ScatterShape.of_kind(kind))


func test_camps_and_chests_keep_away() -> void:
	for realm in Layout.realms():
		var sites := PoiSite.all(realm, SEED)
		for point in Spawner.points(realm, SEED):
			assert_bool(PoiSite.near_any(sites, point.up, PoiSite.CAMP_CLEAR)).is_false()
		for spot in Spawner.chests(realm, SEED):
			assert_bool(PoiSite.near_any(sites, spot.up, PoiSite.CAMP_CLEAR)).is_false()
