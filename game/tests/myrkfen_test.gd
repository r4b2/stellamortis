extends GdUnitTestSuite
## M60 Myrkfen, the second realm: a wet realm whose water is shallow everywhere, whose arrival and
## boss disc stay dry under every seed, wading that slows by depth (a pure function of the feet,
## so every peer agrees), the gate pair built with the seed, and the fen's own scatter and cover.

const SEEDS: Array[int] = [1234, 7, 99991]


func after_test() -> void:
	Layout.set_world_seed(0)


func _fen() -> RealmDef:
	return Layout.realm_by_id("myrkfen")


func test_the_realms_are_apart_and_myrkfen_pulls_light() -> void:
	var home := Layout.realms()[0]
	var fen := _fen()
	assert_object(fen).is_not_null()
	assert_int(Layout.realms().find(fen)).is_equal(1)
	assert_float(home.center.distance_to(fen.center)).is_greater(home.reach() + fen.reach())
	assert_float(fen.gravity).is_less(home.gravity / 2.0)
	assert_str(fen.boss_flag).is_equal("jotun_fallen")
	assert_int(Spawner.FIRST_SLOT).is_greater_equal(Layout.realms().size())


func test_the_water_is_shallow_and_the_arrival_and_island_dry() -> void:
	var fen := _fen()
	for world_seed in SEEDS:
		var field := Terrain.Field.new(fen, world_seed)
		# Neither the arrival nor the boss disc drags the water line down.
		assert_float(field.water_line()).is_equal_approx(fen.water_level, 0.001)
		assert_float(field.height(fen.arrival)).is_greater(field.water_line() + 1.0)
		assert_float(field.site.level).is_greater(field.water_line() + 1.0)
		var wet := 0
		var directions := Terrain.sample_directions(2000)
		for d in directions:
			var depth := field.water_depth(d)
			assert_float(depth).is_less_equal(fen.water_floor + 0.001)
			if depth > 0.0:
				wet += 1
		# A fen: a good share under water, not all of it.
		assert_float(float(wet) / directions.size()).is_between(0.15, 0.75)


func test_the_barrowlands_ground_is_untouched() -> void:
	# The fen's shaping numbers are off for the Barrowlands (terrain_test pins its fingerprint).
	var home := Layout.realms()[0]
	assert_float(home.water_floor).is_equal(0.0)
	assert_float(home.boss_island).is_equal(0.0)
	assert_str(home.boss_kind).is_equal("warden")


func test_wading_slows_by_depth() -> void:
	var fen := _fen()
	Layout.set_world_seed(SEEDS[0])
	var t := Tuning.data()
	var field := Terrain.Field.new(fen, SEEDS[0])
	var deep := Vector3.ZERO
	for d in Terrain.sample_directions(4000):
		if field.water_depth(d) > t.wade_depth:
			deep = d
			break
	assert_vector(deep).is_not_equal(Vector3.ZERO)
	var feet := fen.center + field.surface(deep)
	assert_float(Mire.wade_depth(feet)).is_greater(t.wade_depth)
	assert_float(Mire.scale_at(Mire.wade_depth(feet), t)).is_equal_approx(t.wade_slow, 0.001)
	# Half as deep, half the slow; out of the water and in the Barrowlands' dry ground, none.
	var half := t.wade_depth / 2.0
	assert_float(Mire.scale_at(half, t)).is_equal_approx(lerpf(1.0, t.wade_slow, 0.5), 0.001)
	assert_float(Mire.wade_depth(fen.center + field.surface(fen.arrival))).is_equal(0.0)
	assert_float(Mire.wade_depth(feet + deep * 3.0)).is_equal(0.0)
	var home := Layout.realms()[0]
	var arrival := Terrain.surface(home, SEEDS[0], home.arrival)
	assert_float(Mire.wade_depth(arrival)).is_equal(0.0)


func test_the_gates_come_with_the_seed() -> void:
	Layout.set_world_seed(SEEDS[0])
	# M61: Jarnfell's pair follows (jarnfell_test).
	var gates := Layout.portals().slice(0, 2)
	assert_int(Layout.portals().size()).is_equal(4)
	assert_str(Layout.place_at(gates[0].position)).is_equal("barrowlands")
	assert_str(gates[0].needs_flag).is_equal("warden_fallen")
	assert_str(Layout.place_at(gates[1].position)).is_equal("myrkfen")
	assert_str(gates[1].needs_flag).is_equal("")
	# Arrivals land on the ring around the arrival, away from the gate they came by.
	for gate in gates:
		var there := Layout.arrival_point(gate, 1)
		assert_str(Layout.place_at(there)).is_equal(gate.realm)
		assert_object(Layout.portal_at(there)).is_null()
	Layout.set_world_seed(SEEDS[1])
	assert_int(Layout.portals().size()).is_equal(4)


func test_the_fen_has_its_own_scatter() -> void:
	var fen := _fen()
	var seen := {}
	var arrival := Terrain.chunk_at(fen, fen.arrival)
	for dx in range(-3, 4):
		for dy in range(-3, 4):
			var chunk := Vector3i(arrival.x, arrival.y + dx, arrival.z + dy)
			for point in Scatter.points(fen, SEEDS[0], chunk):
				seen[point.kind] = true
	assert_bool(seen.has(Scatter.tree(Scatter.Species.DEAD_TREE, Scatter.Age.GROWN))).is_true()
	for species: Scatter.Species in [Scatter.Species.PINE, Scatter.Species.SPRUCE]:
		for age: Scatter.Age in [Scatter.Age.YOUNG, Scatter.Age.GROWN, Scatter.Age.OLD]:
			assert_bool(seen.has(Scatter.tree(species, age))).is_false()


## M60 task 3: resin trees on the fen's dry ground and bog iron in its shallow water, both
## resource nodes; the Barrowlands have neither.
func test_resin_trees_and_bog_iron_are_fen_nodes() -> void:
	var fen := _fen()
	var field := Terrain.Field.new(fen, SEEDS[0])
	var found := {}
	var arrival := Terrain.chunk_at(fen, fen.arrival)
	for dx in range(-6, 7):
		for dy in range(-6, 7):
			var chunk := Vector3i(arrival.x, arrival.y + dx, arrival.z + dy)
			for point in Scatter.points(fen, SEEDS[0], chunk):
				if point.kind == Scatter.Kind.BOG_IRON:
					var depth := field.water_line() - (point.position.length() - fen.radius)
					assert_float(depth).is_between(0.0, Scatter.FEN_IRON_DEPTH + 0.01)
				found[point.kind] = true
	assert_bool(found.has(Scatter.Kind.RESIN_TREE)).is_true()
	assert_bool(found.has(Scatter.Kind.BOG_IRON)).is_true()
	assert_bool(Scatter.is_tree(Scatter.Kind.RESIN_TREE)).is_true()
	assert_bool(Scatter.is_tree(Scatter.Kind.BOG_IRON)).is_false()
	var resin := ResourceNodes.def_of(Scatter.Kind.RESIN_TREE)
	assert_str(String(resin.tool)).is_equal("axe")
	assert_bool(resin.drops.has(&"resin")).is_true()
	var iron := ResourceNodes.def_of(Scatter.Kind.BOG_IRON)
	assert_str(String(iron.tool)).is_equal("pickaxe")
	assert_bool(iron.drops.has(&"bog_iron")).is_true()
	var barrows := Layout.realms()[0]
	var home := Terrain.chunk_at(barrows, barrows.arrival)
	for dx in range(-3, 4):
		for point in Scatter.points(barrows, SEEDS[0], home + Vector3i(0, dx, 0)):
			assert_bool(point.kind < Scatter.Kind.RESIN_TREE).is_true()
	# Tier 2 gear waits for the Warden.
	for id in [&"helm_fen", &"chest_fen", &"jerkin_resin"]:
		assert_str(String(Recipe.by_id(id).needs_flag)).is_equal("warden_fallen")
