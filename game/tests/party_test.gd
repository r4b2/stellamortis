extends GdUnitTestSuite
## Pings and pins (M54 task 2): the rate limiter, the text cleaner, what Party accepts and relays
## for pings and shared pins, pins out of hostile files, the compass entries and where an
## off-screen marker sticks.

const DELTA := 1.0 / 30.0
const PEER := 5

var _party: Party
var _player: SimPlayer
var _sent: Array = []


func before_test() -> void:
	var world := auto_free(Node3D.new()) as Node3D
	add_child(world)
	FlatGround.add(world)
	var players := Node3D.new()
	world.add_child(players)
	_player = SimPlayer.new()
	_player.name = "Player%d" % PEER
	players.add_child(_player)
	_player.place(Vector3.ZERO)
	await get_tree().physics_frame
	_party = auto_free(Party.new()) as Party
	_party.players = players
	_sent.clear()
	_party.relayed.connect(
		func(id: int, method: StringName, args: Array) -> void: _sent.append([id, method, args])
	)
	_party.join(PEER)


func test_limiter_counts_per_key_and_window() -> void:
	var limiter := Party.Limiter.new()
	for i in 3:
		assert_bool(limiter.allow("a", 3, 5000, 1000 + i)).is_true()
	assert_bool(limiter.allow("a", 3, 5000, 1100)).is_false()
	assert_bool(limiter.allow("b", 3, 5000, 1100)).is_true()
	assert_bool(limiter.allow("a", 3, 5000, 6000)).is_true()
	limiter.forget("a")
	assert_bool(limiter.allow("a", 3, 5000, 6001)).is_true()


func test_clean_text_strips_control_characters_and_cuts() -> void:
	assert_str(Party.clean_text("  old\ncamp\t\u0007 ", 24)).is_equal("oldcamp")
	assert_str(Party.clean_text("abcdefghij", 4)).is_equal("abcd")
	assert_str(Party.clean_text("\n\n", 24)).is_equal("")
	assert_str(Party.clean_text("[b]bold[/b]", 24)).is_equal("[b]bold[/b]")


func test_a_ping_in_reach_is_relayed_to_everyone() -> void:
	var at := Vector3(20, 0, 0)
	assert_bool(_party.want_mark(PEER, Party.Mark.LOOK, at, -1, 1000)).is_true()
	assert_array(_sent).is_equal([[PEER, &"marked", [PEER, Party.Mark.LOOK, at, -1]]])


func test_pings_out_of_reach_range_or_rate_are_refused() -> void:
	var far := Vector3(Party.PING_REACH + 5.0, 0, 0)
	assert_bool(_party.want_mark(PEER, Party.Mark.LOOK, far, -1, 1000)).is_false()
	assert_bool(_party.want_mark(PEER, Party.Mark.size(), Vector3.ZERO, -1, 1000)).is_false()
	assert_bool(_party.want_mark(PEER, -1, Vector3.ZERO, -1, 1000)).is_false()
	assert_bool(_party.want_mark(PEER, Party.Mark.ENEMY, Vector3.ZERO, 999, 1000)).is_false()
	assert_bool(_party.want_mark(PEER + 1, Party.Mark.LOOK, Vector3.ZERO, -1, 1000)).is_false()
	var nan := Vector3(NAN, 0, 0)
	assert_bool(_party.want_mark(PEER, Party.Mark.LOOK, nan, -1, 1000)).is_false()
	for i in Party.PING_RATE:
		assert_bool(_party.want_mark(PEER, Party.Mark.LOOK, Vector3.ZERO, -1, 1000 + i)).is_true()
	assert_bool(_party.want_mark(PEER, Party.Mark.LOOK, Vector3.ZERO, -1, 1500)).is_false()
	var later := 1000 + Party.PING_WINDOW_MS
	assert_bool(_party.want_mark(PEER, Party.Mark.LOOK, Vector3.ZERO, -1, later)).is_true()


func test_shared_pins_are_cleaned_capped_and_sent_to_late_joiners() -> void:
	var at := Vector3(1, 2, 3)
	var id := _party.want_pin(PEER, at, Party.PinIcon.CAMP, "old\ncamp of the dead men", "Ana", 0)
	assert_int(id).is_greater(0)
	assert_str(_party.pins[id]["label"]).is_equal("oldcamp of the dead men")
	assert_int(_party.want_pin(PEER, at, Party.PinIcon.size(), "", "Ana", 5000)).is_equal(0)
	_sent.clear()
	_party.join(9)
	assert_array(_sent).is_equal([[9, &"pin_added", [id, _party.pins[id]]]])
	assert_bool(_party.drop_pin(PEER, id)).is_true()
	assert_bool(_party.drop_pin(PEER, id)).is_false()
	for i in Party.PINS_MAX:
		_party.pins[1000 + i] = Party.pin_of({"at": at, "icon": 0})
	assert_int(_party.want_pin(PEER, at, 0, "", "Ana", 99000)).is_equal(0)


func test_pins_survive_json_and_bad_entries_are_dropped() -> void:
	_party.want_pin(PEER, Vector3(1.5, 2, 3), Party.PinIcon.HOME, "home", "Ana", 0)
	var text := JSON.stringify(_party.pins_to_list())
	var back := Party.pins_from(JSON.parse_string(text))
	assert_int(back.size()).is_equal(1)
	assert_vector(back[1]["at"]).is_equal(Vector3(1.5, 2, 3))
	assert_str(back[1]["label"]).is_equal("home")
	var hostile := [
		{"at": [1, 2], "icon": 0},
		{"at": [1, 2, "x"], "icon": 0},
		{"at": [1, 2, 3], "icon": 99},
		{"at": [1, 2, 3], "icon": 1, "label": 7, "by": ["x"]},
		"pin",
	]
	var kept := Party.pins_from(hostile)
	assert_int(kept.size()).is_equal(1)
	assert_str(kept[1]["label"]).is_equal("")
	assert_dict(Party.pins_from("garbage")).is_empty()


func test_compass_takes_extra_entries_from_marks() -> void:
	var realm := Layout.start_realm()
	var marks := Marks.new()
	marks.world_seed = "test"
	var at := realm.center + realm.arrival.normalized().rotated(Vector3.RIGHT, 0.05) * realm.radius
	marks.add_ping(2, "Ana", Party.Mark.ENEMY, at, -1)
	marks.shared[3] = Party.pin_of({"at": at, "icon": Party.PinIcon.CAMP, "label": "camp"})
	var extra := marks.entries(realm)
	assert_int(extra.size()).is_equal(2)
	assert_str(extra[0][2]).is_equal("Ana: enemy")
	assert_str(extra[1][2]).is_equal("camp")
	var list := Compass.markers(realm, 1234, false, extra)
	assert_int(list.size()).is_equal(2 + Layout.portals().size() + 2)
	marks.update(Marks.PING_SECONDS + 0.1, null)
	assert_array(marks.pings).is_empty()
	Settings.pins.erase("test")


## M56: a downed ally is a DOWN ping with its clock while it is down; the own player is not.
func test_a_downed_ally_is_a_down_ping() -> void:
	var marks := Marks.new()
	var ally := auto_free(SimPlayer.new()) as SimPlayer
	ally.peer_id = 7
	ally.player_name = "Bo"
	add_child(ally)
	ally.action = SimPlayer.Action.DOWNED
	ally.action_length = Combat.ticks(20.0)
	assert_bool(marks.update(0.1, get_tree(), 1)).is_true()
	assert_int(marks.pings.size()).is_equal(1)
	assert_str(Marks.ping_text(marks.pings[0])).is_equal("Bo down 20 s")
	assert_bool(marks.update(0.1, get_tree(), 1)).is_false()
	assert_bool(marks.update(0.1, get_tree(), 7)).is_false()
	assert_array(marks.pings).is_empty()
	ally.action = SimPlayer.Action.NONE
	marks.update(0.1, get_tree(), 1)
	assert_array(marks.pings).is_empty()
	remove_child(ally)


func test_edge_point_keeps_markers_on_screen() -> void:
	var rect := Rect2(0, 0, 1000, 600)
	var m := WorldMarkers.MARGIN
	assert_vector(WorldMarkers.edge_point(Vector2(300, 200), false, rect)).is_equal_approx(
		Vector2(300, 200), Vector2(0.01, 0.01)
	)
	assert_vector(WorldMarkers.edge_point(Vector2(2000, 300), false, rect)).is_equal_approx(
		Vector2(1000 - m, 300), Vector2(0.01, 0.01)
	)
	assert_vector(WorldMarkers.edge_point(Vector2(500, -900), false, rect)).is_equal_approx(
		Vector2(500, m), Vector2(0.01, 0.01)
	)
	# Behind the camera a point projects mirrored: right of the middle means left.
	assert_vector(WorldMarkers.edge_point(Vector2(600, 300), true, rect)).is_equal_approx(
		Vector2(m, 300), Vector2(0.01, 0.01)
	)
	assert_vector(WorldMarkers.edge_point(Vector2(500, 300), true, rect)).is_equal_approx(
		Vector2(500, 600 - m), Vector2(0.01, 0.01)
	)


func test_players_out_of_view_get_an_edge_arrow() -> void:
	var rect := Rect2(0, 0, 1000, 600)
	assert_bool(WorldMarkers.out_of_view(Vector2(500, 300), false, rect)).is_false()
	assert_bool(WorldMarkers.out_of_view(Vector2(500, 300), true, rect)).is_true()
	assert_bool(WorldMarkers.out_of_view(Vector2(1200, 300), false, rect)).is_true()
	assert_bool(WorldMarkers.out_of_view(Vector2(5, 300), false, rect)).is_true()


func _said() -> Array:
	return _sent.filter(func(entry: Array) -> bool: return entry[1] == &"said")


func test_chat_is_cleaned_cut_and_relayed() -> void:
	var long := "x".repeat(Party.CHAT_MAX + 50)
	assert_bool(_party.want_say(PEER, "Ask", "  hi\n\t there\u0007 ", 1000)).is_true()
	assert_bool(_party.want_say(PEER, "Ask", long, 1001)).is_true()
	var said := _said()
	assert_array(said[0]).is_equal([PEER, &"said", ["Ask", "hi there"]])
	assert_int((said[1][2][1] as String).length()).is_equal(Party.CHAT_MAX)


func test_chat_refuses_empty_unjoined_and_too_fast() -> void:
	assert_bool(_party.want_say(PEER, "Ask", " \n\t", 1000)).is_false()
	assert_bool(_party.want_say(PEER + 1, "Ask", "hi", 1000)).is_false()
	for i in Party.CHAT_RATE:
		assert_bool(_party.want_say(PEER, "Ask", "line %d" % i, 1000 + i)).is_true()
	assert_bool(_party.want_say(PEER, "Ask", "too many", 1500)).is_false()
	assert_bool(_party.want_say(PEER, "Ask", "later", 1000 + Party.CHAT_WINDOW_MS)).is_true()
	assert_int(_party.lines.size()).is_equal(Party.CHAT_RATE + 1)


func test_a_late_joiner_gets_the_last_kept_lines_in_order() -> void:
	for i in Party.CHAT_KEEP + 5:
		_party.say("Ask", "line %d" % i)
	assert_int(_party.lines.size()).is_equal(Party.CHAT_KEEP)
	_sent.clear()
	_party.join(PEER + 1)
	var said := _said()
	assert_int(said.size()).is_equal(Party.CHAT_KEEP)
	assert_str(said[0][2][1]).is_equal("line 5")
	assert_str(said[Party.CHAT_KEEP - 1][2][1]).is_equal("line %d" % (Party.CHAT_KEEP + 4))
	assert_int(said[0][0]).is_equal(PEER + 1)


## M56: down, lifted, and down then fallen, each said once.
func test_down_and_lifted_are_announced() -> void:
	_party.names = {PEER: "Ask"}
	_sent.clear()
	_player.action = SimPlayer.Action.DOWNED
	_party.announce()
	_party.announce()
	_player.action = SimPlayer.Action.NONE
	_party.announce()
	_player.action = SimPlayer.Action.DOWNED
	_party.announce()
	_player.action = SimPlayer.Action.DEAD
	_party.announce()
	var texts := _said().map(func(m: Array) -> String: return m[2][1])
	assert_array(texts).is_equal(["Ask is down", "Ask was lifted", "Ask is down", "Ask fell"])


func test_a_death_is_announced_once_and_a_boss_fall_once() -> void:
	_party.names = {PEER: "Ask"}
	var fight := auto_free(Encounter.new()) as Encounter
	_party.encounters = [fight]
	_sent.clear()
	_party.announce()
	assert_array(_said()).is_empty()
	_player.action = SimPlayer.Action.DEAD
	_party.announce()
	_party.announce()
	assert_array(_said()).is_equal([[PEER, &"said", ["", "Ask fell"]]])
	_player.action = SimPlayer.Action.NONE
	_party.announce()
	_player.action = SimPlayer.Action.DEAD
	_party.announce()
	assert_int(_said().size()).is_equal(2)
	# A cleared fight announces only after it was seen running (a loaded world starts cleared).
	fight.phase = Encounter.Phase.CLEARED
	_party.announce()
	assert_int(_said().size()).is_equal(2)
	fight.phase = Encounter.Phase.BOSS
	_party.announce()
	fight.phase = Encounter.Phase.CLEARED
	_party.announce()
	_party.announce()
	assert_str(_said()[2][2][1]).is_equal("The Warden has fallen")
	assert_int(_said().size()).is_equal(3)


func test_a_system_line_skips_its_subject_and_is_kept() -> void:
	_party.join(PEER + 1)
	_sent.clear()
	_party.say("", "Ask joined", 1000, PEER)
	assert_array(_said()).is_equal([[PEER + 1, &"said", ["", "Ask joined"]]])
	assert_int(_party.lines.size()).is_equal(1)
