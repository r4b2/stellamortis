extends GdUnitTestSuite
## M61 Jarnfell, the third realm: heavy gravity, shallow slag in the low ground that burns
## whoever stands in it (a pure function of the feet, like wading), the arrival and the boss
## disc dry, dearer rolls, the gates of a realm in the middle of the chain, and its own scatter
## and camps that keep out of the slag.

const SEEDS: Array[int] = [1234, 7, 99991]
const DELTA := 1.0 / 30.0


func after_test() -> void:
	Layout.set_world_seed(0)


func _jarn() -> RealmDef:
	return Layout.realm_by_id("jarnfell")


## A direction of Jarnfell with at least this much slag over the ground.
func _slag_at(field: Terrain.Field, depth: float) -> Vector3:
	for d in Terrain.sample_directions(4000):
		if field.water_depth(d) > depth:
			return d
	return Vector3.ZERO


func test_the_realms_are_apart_and_jarnfell_pulls_hard() -> void:
	var jarn := _jarn()
	assert_object(jarn).is_not_null()
	assert_int(Layout.realms().find(jarn)).is_equal(2)
	for other in Layout.realms():
		if other != jarn:
			assert_float(other.center.distance_to(jarn.center)).is_greater(
				other.reach() + jarn.reach()
			)
	assert_float(jarn.gravity).is_greater(Layout.realms()[0].gravity * 1.5)
	assert_str(jarn.boss_flag).is_equal("king_fallen")
	assert_bool(jarn.slag).is_true()
	assert_bool(Layout.realm_by_id("myrkfen").slag).is_false()
	assert_int(Spawner.FIRST_SLOT).is_greater_equal(Layout.realms().size())


func test_the_gates_of_the_middle_realm_stand_apart() -> void:
	Layout.set_world_seed(SEEDS[0])
	var gates := Layout.portals()
	assert_int(gates.size()).is_equal(4)
	# The Barrowlands' gate stays in the middle, behind its arrival.
	var home := Layout.realms()[0]
	var middle: Vector3 = Layout.arrival_spot(home, -Layout.GATE_BEHIND, 0.0)[0]
	assert_vector(gates[0].position).is_equal_approx(middle, Vector3.ONE * 0.001)
	# Myrkfen holds the way back and the way on, apart and both on its ground.
	assert_str(Layout.place_at(gates[1].position)).is_equal("myrkfen")
	assert_str(Layout.place_at(gates[2].position)).is_equal("myrkfen")
	var apart := gates[1].position.distance_to(gates[2].position)
	assert_float(apart).is_between(Layout.GATE_SIDE * 1.8, Layout.GATE_SIDE * 2.2)
	assert_str(gates[2].realm).is_equal("jarnfell")
	assert_str(gates[2].needs_flag).is_equal("jotun_fallen")
	assert_str(Layout.place_at(gates[3].position)).is_equal("jarnfell")
	assert_str(gates[3].realm).is_equal("myrkfen")
	assert_str(gates[3].needs_flag).is_equal("")
	for gate in gates:
		var there := Layout.arrival_point(gate, 1)
		assert_str(Layout.place_at(there)).is_equal(gate.realm)
		assert_object(Layout.portal_at(there)).is_null()


func test_the_slag_is_shallow_and_the_arrival_and_boss_disc_dry() -> void:
	var jarn := _jarn()
	for world_seed in SEEDS:
		var field := Terrain.Field.new(jarn, world_seed)
		assert_float(field.water_line()).is_equal_approx(jarn.water_level, 0.001)
		assert_float(field.height(jarn.arrival)).is_greater(field.water_line() + 1.0)
		assert_float(field.site.level).is_greater(field.water_line() + 1.0)
		var wet := 0
		var directions := Terrain.sample_directions(2000)
		for d in directions:
			var depth := field.water_depth(d)
			assert_float(depth).is_less_equal(jarn.water_floor + 0.001)
			if depth > 0.0:
				wet += 1
		# Slag in the low ground, most of the realm dry rock.
		assert_float(float(wet) / directions.size()).is_between(0.05, 0.4)


func test_slag_burns_and_rolls_cost_more() -> void:
	var jarn := _jarn()
	var world := auto_free(World.new(false)) as World
	add_child(world)
	world.build(SEEDS[0], "test")
	world.chunks.anchors = func() -> Array: return []
	var t := Tuning.data()
	var field := Terrain.Field.new(jarn, SEEDS[0])
	var slag := _slag_at(field, 0.3)
	assert_vector(slag).is_not_equal(Vector3.ZERO)
	var feet := jarn.center + field.surface(slag)
	assert_bool(Mire.in_slag(feet)).is_true()
	assert_bool(Mire.in_slag(jarn.center + field.surface(jarn.arrival))).is_false()
	# The fen's water is not slag.
	var fen := Layout.realm_by_id("myrkfen")
	var fen_field := Terrain.Field.new(fen, SEEDS[0])
	var water := _slag_at(fen_field, 0.3)
	assert_bool(Mire.in_slag(fen.center + fen_field.surface(water))).is_false()
	var player := SimPlayer.new()
	player.peer_id = 1
	world.players.add_child(player)
	player.global_position = feet
	var before := player.health
	for i in Combat.TICKRATE:
		Mire.catch(player, t)
	# A second in it: about slag_dps (armor and resists aside) and burn building up.
	assert_float(before - player.health).is_between(t.slag_dps * 0.3, t.slag_dps * 1.01)
	assert_int(player.status_meter[Status.Kind.BURN]).is_greater(0)
	# Out of it, nothing.
	player.global_position = jarn.center + field.surface(jarn.arrival)
	var dry := player.health
	Mire.catch(player, t)
	assert_float(player.health).is_equal(dry)
	assert_float(Mire.roll_scale(player.global_position)).is_equal(jarn.roll_cost)
	assert_float(jarn.roll_cost).is_greater(1.0)
	var home := Layout.realms()[0]
	assert_float(Mire.roll_scale(Terrain.surface(home, SEEDS[0], home.arrival))).is_equal(1.0)


func test_jarnfell_has_its_own_scatter_and_nothing_in_the_slag() -> void:
	var jarn := _jarn()
	var field := Terrain.Field.new(jarn, SEEDS[0])
	var seen := {}
	var arrival := Terrain.chunk_at(jarn, jarn.arrival)
	for dx in range(-4, 5):
		for dy in range(-4, 5):
			var chunk := Vector3i(arrival.x, arrival.y + dx, arrival.z + dy)
			for point in Scatter.points(jarn, SEEDS[0], chunk):
				seen[point.kind] = true
				assert_float(field.water_depth(point.up)).is_equal(0.0)
	assert_bool(seen.has(Scatter.Kind.BOULDER)).is_true()
	for species: Scatter.Species in [
		Scatter.Species.PINE, Scatter.Species.SPRUCE, Scatter.Species.BIRCH, Scatter.Species.OAK
	]:
		for age: Scatter.Age in [Scatter.Age.YOUNG, Scatter.Age.GROWN, Scatter.Age.OLD]:
			assert_bool(seen.has(Scatter.tree(species, age))).is_false()


func test_camps_keep_out_of_the_slag() -> void:
	var jarn := _jarn()
	var field := Terrain.Field.new(jarn, SEEDS[0])
	var found := Spawner.points(jarn, SEEDS[0])
	assert_int(found.size()).is_greater(50)
	for point in found:
		assert_float(field.water_depth(point.up)).is_equal(0.0)


## Heavy gravity: a jump on Jarnfell's ground rises about jump_speed^2 / 2g (half the
## Barrowlands'), and the walker still lands and walks on.
func test_jumps_are_short_under_heavy_gravity() -> void:
	var jarn := _jarn()
	var world := auto_free(World.new(false)) as World
	add_child(world)
	world.build(SEEDS[0], "test")
	world.chunks.anchors = func() -> Array: return []
	var feet := Terrain.surface(jarn, SEEDS[0], jarn.arrival)
	world.chunks.ensure_around(feet, 30.0)
	var player := SimPlayer.new()
	player.peer_id = 1
	world.players.add_child(player)
	player.place(feet + jarn.arrival.normalized() * 0.1)
	for i in 10:
		await get_tree().physics_frame
		player.step(Vector2.ZERO, 0.0, 0, DELTA)
	var ground := player.global_position.distance_to(jarn.center)
	var highest := ground
	for i in 45:
		await get_tree().physics_frame
		var buttons: int = PlayerControls.Buttons.JUMP if i == 0 else 0
		player.step(Vector2(0, 1), 0.0, buttons, DELTA)
		highest = maxf(highest, player.global_position.distance_to(jarn.center))
	var t := Tuning.data()
	var expected := t.jump_speed * t.jump_speed / (2.0 * jarn.gravity)
	assert_float(highest - ground).is_between(expected * 0.6, expected * 1.4)
	assert_bool(player.grounded).is_true()


## M61 task 3: black iron veins by the slag and coal seams, tier 3 pickaxe nodes: the iron
## pickaxe bounces off them, the fen-iron one (a jotun_fallen recipe) cuts them; two sets, and
## two tier 3 perks per tree that open only once two bosses have raised the cap.
func test_ore_and_coal_open_to_the_tier_three_pickaxe() -> void:
	var jarn := _jarn()
	var found := {}
	var arrival := Terrain.chunk_at(jarn, jarn.arrival)
	for dx in range(-6, 7):
		for dy in range(-6, 7):
			var chunk := Vector3i(arrival.x, arrival.y + dx, arrival.z + dy)
			for point in Scatter.points(jarn, SEEDS[0], chunk):
				found[point.kind] = point
	assert_bool(found.has(Scatter.Kind.ORE_VEIN)).is_true()
	assert_bool(found.has(Scatter.Kind.COAL_SEAM)).is_true()
	var iron := Items.by_id(&"pickaxe_iron")
	var fen := Items.by_id(&"pickaxe_fen")
	for kind: int in [Scatter.Kind.ORE_VEIN, Scatter.Kind.COAL_SEAM]:
		var point: Scatter.Point = found[kind]
		assert_bool(Scatter.is_tree(kind)).is_false()
		assert_int(ResourceNodes.def_of(kind).tier).is_equal(3)
		assert_float(ResourceNodes.hit_of(point, iron, 1.0)).is_equal(0.0)
		assert_float(ResourceNodes.hit_of(point, fen, 1.0)).is_greater(0.0)
	assert_bool(ResourceNodes.def_of(Scatter.Kind.ORE_VEIN).drops.has(&"black_iron")).is_true()
	assert_bool(ResourceNodes.def_of(Scatter.Kind.COAL_SEAM).drops.has(&"coal")).is_true()
	assert_str(String(Recipe.by_id(&"pickaxe_fen").needs_flag)).is_equal("jotun_fallen")
	for id in [&"helm_forge", &"chest_forge", &"legs_forge", &"hood_ash", &"jerkin_ash"]:
		assert_str(String(Recipe.by_id(id).needs_flag)).is_equal("jotun_fallen")
		assert_object(SetDef.by_id(Items.by_id(id).set_id)).is_not_null()
	var levels := Levels.data()
	for tree in Perks.TREES:
		var tier_three := Perks.of_tree(tree).filter(func(p: Perk) -> bool: return p.level > 12)
		assert_int(tier_three.size()).is_equal(2)
		for perk: Perk in tier_three:
			assert_int(perk.level).is_greater(levels.cap(1))
			assert_int(perk.level).is_less_equal(levels.cap(2))
