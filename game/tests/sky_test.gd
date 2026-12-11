extends GdUnitTestSuite
## The sky and its light by time of day (M44 task 2): SkyView's pure parts.

const STEPS := 2400


func test_the_palette_has_every_sky_entry() -> void:
	var palette := Palette.of(Layout.start_realm().id)
	for phase in SkyView.PHASES:
		for key in SkyView.COLORS:
			(
				assert_bool(palette.sky.has(key + "_" + phase))
				. override_failure_message("no sky entry %s_%s" % [key, phase])
				. is_true()
			)
		for key in SkyView.NUMBERS:
			assert_bool(palette.sky_numbers.has(key + "_" + phase)).is_true()
		var ambient: float = palette.sky_numbers["ambient_energy_" + phase]
		assert_float(ambient).is_greater_equal(palette.sky_numbers["ambient_floor"])


func test_the_sky_blends_without_jumps() -> void:
	var palette := Palette.of(Layout.start_realm().id)
	var day := Tuning.data().day_length
	var last := SkyView.blend(palette, 0.0)
	for i in range(1, STEPS + 1):
		var look := SkyView.blend(palette, day * i / STEPS)
		for key in SkyView.COLORS:
			var a: Color = last[key]
			var b: Color = look[key]
			var step := maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b)))
			assert_float(step).override_failure_message("%s jumps at step %d" % [key, i]).is_less(
				0.05
			)
		assert_float(absf(look["sun_energy"] - last["sun_energy"])).is_less(0.1)
		assert_float(absf(look["fog_density"] - last["fog_density"])).is_less(0.0005)
		assert_float(look["ambient_energy"]).is_greater_equal(palette.sky_numbers["ambient_floor"])
		last = look


func test_seconds_at_gives_back_the_hour() -> void:
	for at_hour: float in [0.0, 5.0, 8.0, 12.0, 19.0, 23.5]:
		assert_float(Daylight.hour(Daylight.seconds_at(at_hour))).is_equal_approx(at_hour, 0.001)


func test_the_light_always_comes_from_above() -> void:
	for i in STEPS:
		var hour := 24.0 * i / STEPS
		# The light shines along its -Z: down means toward -Y in the local frame.
		var shines := -SkyView.light_basis(hour).z
		assert_float(shines.y).override_failure_message("light from below at %f" % hour).is_less(
			-0.05
		)


func test_the_sun_rises_east_and_stands_south_at_noon() -> void:
	var toward_noon := SkyView.light_basis(12.0).z
	assert_float(toward_noon.z).is_less(0.0)
	assert_float(absf(toward_noon.x)).is_less(0.01)
	# Local -X is east (Layout.north is +Z here, east = north x up).
	assert_float(SkyView.light_basis(6.0).z.x).is_less(0.0)
	assert_float(SkyView.light_basis(18.0).z.x).is_greater(0.0)


func test_the_light_fades_out_where_sun_and_moon_switch() -> void:
	var bounds := Daylight.bounds()
	assert_float(SkyView.switch_fade(bounds[0])).is_equal_approx(0.0, 0.0001)
	assert_float(SkyView.switch_fade(bounds[3])).is_equal_approx(0.0, 0.0001)
	assert_float(SkyView.switch_fade(12.0)).is_equal(1.0)
	assert_float(SkyView.switch_fade(0.0)).is_equal(1.0)


## M73: the sun moves in steps too small to tick (it was 0.5 degrees, a clock hand every 3 s).
func test_the_sun_moves_in_fine_steps() -> void:
	var hour := 6.0
	while hour < 18.0:
		var step := SkyView.light_basis(hour).z.angle_to(SkyView.light_basis(hour + 0.005).z)
		# 0.005 h is 0.06 degrees of the sun's path: at most three steps of SUN_STEP.
		assert_float(rad_to_deg(step)).is_less(SkyView.SUN_STEP * 3.0 + 0.01)
		hour += 0.37
