extends GdUnitTestSuite
## M50 views of statuses: the HUD's StatusBars, StatusView's meter fill and damage over time
## detection, the tooltip's status rows, and the content (every status has a source).

const K := Status.Kind


func test_bars_hide_without_statuses_and_show_buildup_and_time_left() -> void:
	var bars := auto_free(StatusBars.new()) as StatusBars
	var meters := Status.fresh()
	var left := Status.fresh()
	bars.show_for(meters, left)
	assert_bool(bars.visible).is_false()
	meters[K.POISON] = Status.FULL / 2
	left[K.BURN] = Combat.ticks(Tuning.data().burn_time) - 1
	bars.show_for(meters, left)
	assert_bool(bars.visible).is_true()
	assert_bool(bars._chips[K.BLEED].visible).is_false()
	assert_bool(bars._chips[K.POISON].visible).is_true()
	assert_float(bars._bars[K.POISON].value).is_equal_approx(0.5, 0.01)
	assert_str(bars._labels[K.POISON].text).is_equal("Poison")
	assert_str(bars._labels[K.BURN].text).is_equal("Burn %d" % ceili(Tuning.data().burn_time))
	assert_float(bars._bars[K.BURN].value).is_greater(0.95)


func test_a_dot_tick_is_seen_between_frames() -> void:
	var before := Status.fresh()
	var now := Status.fresh()
	before[K.BURN] = 32
	now[K.BURN] = 31
	assert_bool(StatusView.dot_ticked(before, now, 15)).is_false()
	now[K.BURN] = 30
	assert_bool(StatusView.dot_ticked(before, now, 15)).is_true()
	before[K.BURN] = 0
	now[K.BURN] = 0
	before[K.FROST] = 31
	now[K.FROST] = 29
	assert_bool(StatusView.dot_ticked(before, now, 15)).is_false()
	before[K.POISON] = 2
	now[K.POISON] = 0
	assert_bool(StatusView.dot_ticked(before, now, 15)).is_true()


func test_tooltip_rows_show_buildup_and_status_resist() -> void:
	var daggers := ItemTooltip.status_rows(Items.by_id(&"daggers_seax"))
	assert_int(daggers.size()).is_equal(1)
	assert_str(daggers[0]["name"]).is_equal("Bleed per hit")
	var mail := ItemTooltip.status_rows(Items.by_id(&"wardens_mail"))
	var names := mail.map(func(row: Dictionary) -> String: return row["name"])
	assert_array(names).contains(["Resists frost"])
	assert_array(ItemTooltip.status_rows(Items.by_id(&"sword"))).is_empty()


func test_every_status_has_a_source_and_bosses_resist() -> void:
	var sources := {}
	for kind_id: StringName in Combat.ENEMY_KINDS:
		var def := Combat.enemy_def(Combat.enemy_kind(kind_id))
		for id: StringName in def.attacks:
			for kind: int in Combat.attack(id).buildup:
				sources[kind] = true
	for type_id: StringName in Combat.WEAPON_TYPES:
		for id: StringName in Combat.weapon_type_by_id(type_id).attacks():
			for kind: int in Combat.attack(id).buildup:
				sources[kind] = true
	for kind in Status.COUNT:
		assert_bool(sources.has(kind)).override_failure_message(Status.NAMES[kind]).is_true()
	var warden := Combat.enemy_def(Combat.enemy_kind(&"warden"))
	for kind in Status.COUNT:
		assert_float(warden.status_resist.get(kind, 1.0)).is_less(1.0)
