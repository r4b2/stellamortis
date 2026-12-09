extends GdUnitTestSuite
## Emotes (M54 task 1): the wheel's segments, when a player holds still, what Party accepts,
## forgets and sends a late joiner, and that every emote clip exists in the UAL libraries.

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
	for i in 10:
		await get_tree().physics_frame
		_player.step(Vector2.ZERO, 0.0, 0, DELTA)
	_party = auto_free(Party.new()) as Party
	_party.players = players
	_sent.clear()
	_party.relayed.connect(
		func(id: int, method: StringName, args: Array) -> void: _sent.append([id, method, args])
	)
	_party.join(PEER)


func _index(title: String) -> int:
	for i in Party.EMOTES.size():
		if Party.EMOTES[i][0] == title:
			return i
	return -1


func test_wheel_picks_segments_clockwise_from_the_top() -> void:
	assert_int(EmoteWheel.pick(Vector2(0, -100))).is_equal(0)
	assert_int(EmoteWheel.pick(Vector2(80, -80))).is_equal(1)
	assert_int(EmoteWheel.pick(Vector2(100, 0))).is_equal(2)
	assert_int(EmoteWheel.pick(Vector2(0, 100))).is_equal(4)
	assert_int(EmoteWheel.pick(Vector2(-100, 0))).is_equal(6)
	assert_int(EmoteWheel.pick(Vector2(-80, -80))).is_equal(7)
	# Just left of straight up is still the top segment.
	assert_int(EmoteWheel.pick(Vector2(-10, -100))).is_equal(0)
	assert_int(EmoteWheel.pick(Vector2(10, 10))).is_equal(-1)
	assert_int(Party.EMOTES.size()).is_equal(EmoteWheel.SEGMENTS + 1)


func test_holds_only_idle_on_the_ground() -> void:
	assert_bool(Party.holds(SimPlayer.Action.NONE, true, 0.0)).is_true()
	assert_bool(Party.holds(SimPlayer.Action.NONE, false, 0.0)).is_false()
	assert_bool(Party.holds(SimPlayer.Action.NONE, true, 1.0)).is_false()
	for action: int in SimPlayer.Action.values():
		if action != SimPlayer.Action.NONE:
			assert_bool(Party.holds(action, true, 0.0)).is_false()


func test_accepts_a_standing_player_and_tells_everyone() -> void:
	assert_bool(Party.player_holds(_player)).is_true()
	assert_bool(_party.want_emote(PEER, _index("rest"), 1000)).is_true()
	assert_int(_party.emotes[PEER]).is_equal(_index("rest"))
	assert_array(_sent).contains([[PEER, &"emoted", [PEER, _index("rest")]]])


func test_refuses_acting_unknown_and_strangers() -> void:
	assert_bool(_party.want_emote(PEER, 0, 1000)).is_false()
	assert_bool(_party.want_emote(PEER, Party.EMOTES.size(), 1000)).is_false()
	assert_bool(_party.want_emote(PEER + 1, 1, 1000)).is_false()
	_player.action = SimPlayer.Action.ATTACK
	assert_bool(_party.want_emote(PEER, 1, 1000)).is_false()
	assert_array(_sent).is_empty()


func test_limits_the_rate() -> void:
	assert_bool(_party.want_emote(PEER, 1, 1000)).is_true()
	assert_bool(_party.want_emote(PEER, 2, 1100)).is_true()
	assert_bool(_party.want_emote(PEER, 3, 1200)).is_false()
	assert_bool(_party.want_emote(PEER, 3, 2000)).is_true()


func test_forgets_an_emote_once_the_player_walks() -> void:
	_party.want_emote(PEER, _index("rest"), 1000)
	_party.forget_moved()
	assert_bool(_party.emotes.has(PEER)).is_true()
	_player.velocity = Vector3(2, 0, 0)
	_party.forget_moved()
	assert_bool(_party.emotes.has(PEER)).is_false()


func test_a_late_joiner_gets_loops_only() -> void:
	_party.emotes = {PEER: _index("dance"), PEER + 1: _index("yes")}
	_party.join(9)
	assert_array(_sent).is_equal([[9, &"emoted", [PEER, _index("dance")]]])
	_party.leave(PEER)
	assert_bool(_party.emotes.has(PEER)).is_false()


func test_every_emote_clip_exists() -> void:
	var clips := {}
	for path in [CharacterModel.HUMAN, CharacterModel.HUMAN_EXTRA]:
		var scene := (load(path) as PackedScene).instantiate()
		var player := scene.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		for clip in player.get_animation_list():
			clips[clip] = true
		scene.free()
	for i in range(1, Party.EMOTES.size()):
		var row: Array = Party.EMOTES[i]
		assert_bool(clips.has(row[1])).override_failure_message("missing %s" % row[1]).is_true()
