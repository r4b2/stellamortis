extends GdUnitTestSuite
## Water (M45 task 2): where it stands is a pure function of the terrain; the arrival and the boss
## site stay dry under every seed; seed 1234 has a tarn near the arrival; nothing is scattered in
## it; the view's shell covers exactly the cells with a corner under the line.

const SEEDS: Array[int] = [1234, 1, 2, 7, 42, 99]


func _realm() -> RealmDef:
	return Layout.start_realm()


## Directions on a grid of `step` meters out to `reach` meters around `center`.
func _around(center: Vector3, reach: float, step: float) -> PackedVector3Array:
	var axis := Vector3.UP if absf(center.y) < 0.9 else Vector3.RIGHT
	var east := center.cross(axis).normalized()
	var north := center.cross(east)
	var out := PackedVector3Array()
	var count := int(reach / step)
	for i in range(-count, count + 1):
		for j in range(-count, count + 1):
			var off := (east * i + north * j) * step
			if off.length() <= reach:
				out.append((center + off / _realm().radius).normalized())
	return out


func test_arrival_and_boss_site_stay_dry() -> void:
	var realm := _realm()
	for world_seed in SEEDS:
		var field := Terrain.Field.new(realm, world_seed)
		assert_float(field.water_line()).is_less_equal(realm.water_level)
		for d in _around(realm.arrival.normalized(), 20.0, 2.0):
			assert_float(field.water_depth(d)).is_equal(0.0)
		var site := BossSite.at(realm, world_seed)
		for d in _around(site.direction, BossSite.FLAT, 3.0):
			assert_float(field.water_depth(d)).is_equal(0.0)
		assert_bool(Terrain.is_water(realm, world_seed, realm.arrival.normalized())).is_false()


func test_a_tarn_near_the_arrival_deepening_inward() -> void:
	var realm := _realm()
	var field := Terrain.Field.new(realm, 1234)
	var deepest := Vector3.ZERO
	var depth := 0.0
	for d in _around(realm.arrival.normalized(), 500.0, 8.0):
		var here := field.water_depth(d)
		if here > depth:
			depth = here
			deepest = d
	assert_float(depth).is_greater(0.5)
	assert_bool(Terrain.is_water(realm, 1234, deepest)).is_true()
	# Walk out from the deepest point: the depth falls to 0 at the shore and stays 0 on land.
	var axis := deepest.cross(Vector3.UP).normalized()
	var last := depth
	var shore := false
	for k in 200:
		var d := deepest.rotated(axis, k * 0.5 / realm.radius)
		var here := field.water_depth(d)
		if here == 0.0:
			shore = true
			break
		assert_float(here).is_less_equal(last + 0.3)
		last = here
	assert_bool(shore).is_true()


func test_pure() -> void:
	var realm := _realm()
	var d := Vector3(0.3, 0.9, 0.2).normalized()
	assert_float(Terrain.water_depth(realm, 1234, d)).is_equal(Terrain.water_depth(realm, 1234, d))
	var dry := RealmDef.new()
	assert_float(Terrain.water_line(dry, 1234)).is_equal(-1000.0)


func test_nothing_scattered_in_water() -> void:
	var realm := _realm()
	var field := Terrain.Field.new(realm, 1234)
	var at := Terrain.chunk_at(realm, realm.arrival)
	var checked := 0
	for dx in range(-6, 7):
		for dy in range(-6, 7):
			var chunk := Vector3i(at.x, at.y + dx, at.z + dy)
			for point in Scatter.points(realm, 1234, chunk):
				if point.kind == Scatter.Kind.STANDING_STONE:
					continue
				assert_float(field.water_depth(point.up)).is_equal(0.0)
				checked += 1
	assert_int(checked).is_greater(100)


func test_the_shell_covers_the_wet_cells() -> void:
	var radius := 100.0
	var side := 4
	var points := PackedVector3Array()
	for b in side:
		for a in side:
			var up := Vector3(a * 0.01, 1.0, b * 0.01).normalized()
			# One low corner (a = 1, b = 1), the rest high.
			points.append(up * (radius + (-2.0 if a == 1 and b == 1 else 1.0)))
	# span 3, no margin: the cells (0,0), (1,0), (0,1), (1,1) touch the low corner.
	var arrays := WaterView.arrays(points, 3, 0, -1.0, radius)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	assert_int(verts.size()).is_equal(4 * 6)
	for v in verts:
		assert_float(v.length()).is_equal_approx(radius - 1.0, 0.0001)
	assert_array(WaterView.arrays(points, 3, 0, -3.0, radius)).is_empty()
