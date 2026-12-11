extends GdUnitTestSuite
## Ambient effects (M45 task 3): the puff pools stay at their size, and the footing under known
## spots of the Barrowlands under seed 1234.

const SEED := 1234


func _realm() -> RealmDef:
	return Layout.start_realm()


func test_puff_pools_never_grow() -> void:
	var made := {}
	for i in AmbientEffects.POOL * 5:
		for kind: AmbientEffects.Puff in [AmbientEffects.Puff.DUST, AmbientEffects.Puff.SPLASH]:
			made[AmbientEffects._take(self, kind)] = true
	assert_int(made.size()).is_equal(AmbientEffects.POOL * 2)
	for kind: AmbientEffects.Puff in [AmbientEffects.Puff.DUST, AmbientEffects.Puff.SPLASH]:
		assert_int((AmbientEffects._pool[kind] as Array).size()).is_equal(AmbientEffects.POOL)
	for node: GPUParticles3D in made:
		node.queue_free()
	AmbientEffects._pool.clear()
	AmbientEffects._next.clear()


func test_grass_at_the_arrival_ring() -> void:
	var realm := _realm()
	var spot := _ground(realm, Arena.STONE_RING + 2.5, 0.0)
	assert_int(AmbientEffects.footing(realm, SEED, spot)).is_equal(AmbientEffects.Ground.GRASS)


func test_stone_on_a_ring_stone() -> void:
	var realm := _realm()
	var angle := TAU / Arena.STONE_COUNT
	var spot := _ground(realm, cos(angle) * Arena.STONE_RING, sin(angle) * Arena.STONE_RING)
	var up := (spot - realm.center).normalized()
	# Standing on the stone's base, a meter over the ground.
	assert_int(AmbientEffects.footing(realm, SEED, spot + up)).is_equal(AmbientEffects.Ground.STONE)


func test_water_in_a_tarn() -> void:
	var realm := _realm()
	var field := Terrain.Field.new(realm, SEED)
	# The tarn of the play-test notes, about 117 m from the arrival.
	var direction := (Vector3(2391.511, 986.267, 1839.451) - realm.center).normalized()
	# M73: at most the realm's water_floor deep.
	assert_float(field.water_depth(direction)).is_greater(0.5)
	var bottom := realm.center + field.surface(direction)
	assert_int(AmbientEffects.footing(realm, SEED, bottom)).is_equal(AmbientEffects.Ground.WATER)


func _ground(realm: RealmDef, x: float, z: float) -> Vector3:
	Layout.set_world_seed(SEED)
	return Layout.arrival_spot(realm, x, z)[0]
