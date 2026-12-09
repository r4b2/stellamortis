extends GdUnitTestSuite
## Time of day and weather (M44 task 1): pure functions of the synced world time.

const STEPS := 2400


func test_world_starts_at_the_start_hour_and_the_day_repeats() -> void:
	var t := Tuning.data()
	assert_float(Daylight.hour(0.0)).is_equal_approx(t.day_start_hour, 0.0001)
	assert_float(Daylight.hour(t.day_length)).is_equal_approx(t.day_start_hour, 0.001)
	var half := fposmod(t.day_start_hour + 12.0, 24.0)
	assert_float(Daylight.hour(t.day_length * 0.5)).is_equal_approx(half, 0.001)


func test_night_is_a_third_of_the_day() -> void:
	var night := 0
	for i in STEPS:
		if Daylight.phase(_at(i)) == Daylight.Phase.NIGHT:
			night += 1
	assert_float(float(night) / STEPS).is_equal_approx(1.0 / 3.0, 0.01)


func test_phases_come_in_order() -> void:
	var seen: Array[Daylight.Phase] = []
	for i in STEPS:
		var now := Daylight.phase(_at(i))
		if seen.is_empty() or seen[-1] != now:
			seen.append(now)
	# From a morning start: day, dusk, night, dawn, day again.
	var order := [
		Daylight.Phase.DAY,
		Daylight.Phase.DUSK,
		Daylight.Phase.NIGHT,
		Daylight.Phase.DAWN,
		Daylight.Phase.DAY,
	]
	assert_array(seen).is_equal(order)


func test_light_rises_and_falls_without_jumps() -> void:
	var last := Daylight.light(_at(0))
	for i in range(1, STEPS):
		var now := Daylight.light(_at(i))
		assert_float(absf(now - last)).is_less(0.05)
		last = now
	var t := Tuning.data()
	var noon := (12.0 - t.day_start_hour) / 24.0 * t.day_length
	var midnight := (24.0 - t.day_start_hour) / 24.0 * t.day_length
	assert_float(Daylight.light(noon)).is_equal(1.0)
	assert_float(Daylight.light(midnight)).is_equal(0.0)


func test_a_joiner_mid_day_gets_the_same_hour_as_the_server() -> void:
	# The server's clock runs on its frames; a joiner takes its seconds and runs on its own
	# frames until the next resync (Net.world_time every GameServer.WORLD_TIME_EVERY s).
	var server := 0.0
	for i in 20000:
		server += 1.0 / 30.0 + (0.004 if i % 7 == 0 else 0.0)
	var joiner := server
	for i in int(GameServer.WORLD_TIME_EVERY * 144.0):
		joiner += 1.0 / 144.0
	server += GameServer.WORLD_TIME_EVERY
	assert_float(Daylight.hour(joiner)).is_equal_approx(Daylight.hour(server), 0.001)
	assert_int(Daylight.phase(joiner)).is_equal(Daylight.phase(server))


func test_same_inputs_give_the_same_weather() -> void:
	var realm := Layout.start_realm()
	for seconds: float in [0.0, 123.4, 4567.8, 99999.0]:
		var a := Weather.at(realm, 1234, seconds)
		var b := Weather.at(realm, 1234, seconds)
		assert_str(a.kind).is_equal(b.kind)
		assert_float(a.strength).is_equal(b.strength)
		assert_float(a.wind).is_equal(b.wind)


func test_weather_kinds_come_from_the_realm_table() -> void:
	var realm := Layout.start_realm()
	for kind: StringName in realm.weather:
		assert_bool(Weather.KINDS.has(kind)).is_true()
	var spell := Tuning.data().weather_spell
	var seen := {}
	for i in 400:
		seen[Weather.at(realm, 1234, (i + 0.5) * spell).kind] = true
	assert_array(seen.keys()).contains_exactly_in_any_order(realm.weather.keys())


func test_weather_fades_in_and_out() -> void:
	var realm := Layout.start_realm()
	var spell := Tuning.data().weather_spell
	var last := Weather.at(realm, 7, 0.0)
	for second in int(spell * 6.0):
		var now := Weather.at(realm, 7, float(second))
		assert_float(now.strength).is_between(0.0, 1.0)
		assert_float(absf(now.strength - last.strength)).is_less(0.02)
		assert_float(absf(now.wind - last.wind)).is_less(0.02)
		last = now
	# Spells meet at calm.
	assert_float(Weather.at(realm, 7, spell * 3.0).strength).is_less(0.001)


func test_wind_direction_is_pure_and_turns_slowly() -> void:
	var realm := Layout.start_realm()
	var spell := Tuning.data().weather_spell
	assert_float(Weather.wind_direction(realm, 1234, 777.0)).is_equal(
		Weather.wind_direction(realm, 1234, 777.0)
	)
	var last := Weather.wind_direction(realm, 1234, 0.0)
	var turned := 0.0
	for second in int(spell * 4.0):
		var now := Weather.wind_direction(realm, 1234, float(second))
		var step := absf(angle_difference(last, now))
		assert_float(step).is_less(deg_to_rad(3.0))
		turned += step
		last = now
	# It does turn.
	assert_float(turned).is_greater(0.5)


func test_seeds_give_different_weather() -> void:
	var realm := Layout.start_realm()
	var spell := Tuning.data().weather_spell
	var a := []
	var b := []
	for i in 50:
		a.append(Weather.at(realm, 1, (i + 0.5) * spell).kind)
		b.append(Weather.at(realm, 2, (i + 0.5) * spell).kind)
	assert_array(a).is_not_equal(b)


func test_a_realm_without_weather_is_clear_and_calm() -> void:
	var state := Weather.at(RealmDef.new(), 1234, 500.0)
	assert_str(state.kind).is_equal("clear")
	assert_float(state.strength).is_equal(0.0)
	assert_float(state.wind).is_equal(Tuning.data().calm_wind)


static func _at(i: int) -> float:
	return Tuning.data().day_length * i / STEPS
