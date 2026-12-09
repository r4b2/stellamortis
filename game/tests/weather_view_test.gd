extends GdUnitTestSuite
## The weather's view (M44 task 3): fog with mist, the rain's axis, a pinned weather.


func test_mist_never_thins_the_fog_nor_passes_the_cap() -> void:
	var palette := Palette.of(Layout.start_realm().id)
	var mist: float = palette.sky_numbers["fog_density_mist"]
	var day := Tuning.data().day_length
	for i in 96:
		var hour_density: float = SkyView.blend(palette, day * i / 96.0)["fog_density"]
		for kind in Weather.KINDS:
			for strength: float in [0.0, 0.3, 0.7, 1.0]:
				var state := Weather.make(kind, strength)
				var boost := state.strength if state.kind == &"mist" else 0.0
				var density := SkyView.fog_density(hour_density, mist, boost)
				assert_float(density).is_greater_equal(hour_density)
				assert_float(density).is_less_equal(SkyView.FOG_CAP)
	# Full mist is thicker than any hour's own fog.
	assert_float(SkyView.fog_density(0.007, mist, 1.0)).is_greater(0.007)


func test_rain_falls_along_the_local_down() -> void:
	var realm := Layout.start_realm()
	for direction: Vector3 in [realm.arrival, Vector3(1, 0.2, 0.3).normalized()]:
		var up := direction.normalized()
		var basis := WeatherView.rain_basis(up)
		assert_float(basis.y.distance_to(up)).is_less(0.0001)
		assert_float(absf(basis.determinant() - 1.0)).is_less(0.0001)


func test_a_pinned_weather_wins() -> void:
	var realm := Layout.start_realm()
	var pinned := WeatherView.current(realm, 1234, 500.0, [&"gale", 0.5])
	assert_str(pinned.kind).is_equal("gale")
	assert_float(pinned.strength).is_equal(0.5)
	assert_float(pinned.wind).is_greater(Tuning.data().calm_wind)
	var free := WeatherView.current(realm, 1234, 500.0, null)
	assert_str(free.kind).is_equal(Weather.at(realm, 1234, 500.0).kind)
	assert_str(WeatherView.current(null, 1234, 500.0, null).kind).is_equal("clear")


func test_only_rain_and_drizzle_make_drops() -> void:
	assert_float(WeatherView.rain_ratio(Weather.make(&"rain", 0.8))).is_equal(0.8)
	assert_float(WeatherView.rain_ratio(Weather.make(&"drizzle", 1.0))).is_equal(
		WeatherView.DRIZZLE_SHARE
	)
	for kind: StringName in [&"clear", &"mist", &"gale"]:
		assert_float(WeatherView.rain_ratio(Weather.make(kind, 1.0))).is_equal(0.0)
