extends GdUnitTestSuite
## Sheathe (M74 task 2): which slot each weapon type hangs in, that an attack draws and an emote
## puts away (in two views of one player), what Party relays and a late joiner gets.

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
	_player.peer_id = PEER
	players.add_child(_player)
	_player.place(Vector3.ZERO)
	for i in 10:
		await get_tree().physics_frame
		_player.step(Vector2.ZERO, 0.0, 0, DELTA)
	_player.main_hand = Items.index(&"sword")
	_player.off_hand = Items.index(&"shield_wood")
	_party = auto_free(Party.new()) as Party
	_party.players = players
	_sent.clear()
	_party.relayed.connect(
		func(id: int, method: StringName, args: Array) -> void: _sent.append([id, method, args])
	)
	_party.join(PEER)


func _view() -> PlayerView:
	var view := auto_free(PlayerView.new(_player, false)) as PlayerView
	add_child(view)
	return view


func _model(view: PlayerView) -> CharacterModel:
	return view._model


func _slot(prop: String, item: StringName) -> StringName:
	var long := Sheath.long(Combat.weapon_type(Items.index(item)))
	return Sheath.pose(prop, long)[0]


func test_each_weapon_type_hangs_in_its_slot() -> void:
	assert_str(_slot("sword", &"sword")).is_equal(Sheath.HIP)
	assert_str(_slot("sword", &"axe_iron")).is_equal(Sheath.HIP)
	assert_str(_slot("sword", &"mace_iron")).is_equal(Sheath.HIP)
	assert_str(_slot("sword", &"daggers_seax")).is_equal(Sheath.HIP)
	assert_str(_slot("left", &"daggers_seax")).is_equal(Sheath.HIP)
	assert_str(_slot("sword", &"greatsword")).is_equal(Sheath.BACK)
	assert_str(_slot("sword", &"spear_ash")).is_equal(Sheath.BACK)
	assert_str(_slot("shield", &"sword")).is_equal(Sheath.BACK)
	# Bows and crossbows are always in the ranged cell, whatever the main hand holds.
	assert_str(_slot("crossbow", &"sword")).is_equal(Sheath.BACK)


func test_a_stowed_player_shows_the_props_on_the_body_and_an_attack_draws_them() -> void:
	var view := _view()
	var other := _view()
	view.stow(true)
	other.stow(true)
	view._process(DELTA)
	other._process(DELTA)
	for v in [view, other]:
		assert_bool(_model(v).is_stowed("sword")).is_true()
		assert_bool(_model(v).is_stowed("shield")).is_true()
		var holder := (_model(v).props["sword"] as Node3D).get_parent()
		assert_str((holder.get_parent() as BoneAttachment3D).bone_name).is_equal(Sheath.HIP)
	# The attack is rolled back state every peer has: both views draw in the same frame.
	_player.action = SimPlayer.Action.ATTACK
	view._process(DELTA)
	other._process(DELTA)
	for v in [view, other]:
		assert_bool(_model(v).is_stowed("sword")).is_false()
		assert_bool(v.stowed()).is_false()
		var holder := (_model(v).props["sword"] as Node3D).get_parent()
		assert_str((holder.get_parent() as BoneAttachment3D).bone_name).is_equal("RightHand")
	# After the swing the weapons stay in hand until the key puts them away again.
	_player.action = SimPlayer.Action.NONE
	view._process(DELTA)
	assert_bool(_model(view).is_stowed("sword")).is_false()


func test_every_drawing_action_draws() -> void:
	for name_of: String in ["ATTACK", "ROLL", "BLOCK", "DRAW", "SHOOT", "THROW", "JUMP_ATTACK"]:
		assert_bool(Sheath.draws(SimPlayer.Action[name_of])).is_true()
	assert_bool(Sheath.draws(SimPlayer.Action.NONE)).is_false()
	assert_bool(Sheath.draws(SimPlayer.Action.DEAD)).is_false()


func test_an_emote_with_the_holster_flag_stows_while_it_plays() -> void:
	var view := _view()
	view.play_emote(_emote("wait"))
	view._process(DELTA)
	assert_bool(_model(view).is_stowed("sword")).is_true()
	# It stands only for the emote: the key was never pressed.
	assert_bool(view.stowed()).is_false()
	view.play_emote(0)
	view._process(DELTA)
	assert_bool(_model(view).is_stowed("sword")).is_false()
	view.play_emote(_emote("yes"))
	view._process(DELTA)
	assert_bool(_model(view).is_stowed("sword")).is_false()


func test_emotes_that_sit_or_wait_stow() -> void:
	for title: String in ["rest", "wait", "kneel", "dance"]:
		assert_bool(Sheath.emote_stows(_emote(title))).is_true()
	for title: String in ["hail", "yes", "no", "point"]:
		assert_bool(Sheath.emote_stows(_emote(title))).is_false()
	assert_bool(Sheath.emote_stows(0)).is_false()


func test_drawing_again_puts_the_holder_back_with_its_grip() -> void:
	var view := _view()
	var hand: Transform3D = (_model(view).props["sword"] as Node3D).get_parent().transform
	view.stow(true)
	view._process(DELTA)
	assert_bool((_model(view).props["sword"] as Node3D).get_parent().transform == hand).is_false()
	view.stow(false)
	view._process(DELTA)
	assert_bool((_model(view).props["sword"] as Node3D).get_parent().transform == hand).is_true()


func test_party_relays_keeps_for_late_joiners_and_forgets_on_an_attack() -> void:
	assert_bool(_party.want_sheathe(PEER, true, 1000)).is_true()
	assert_array(_sent).contains([[PEER, &"sheathed", [PEER, true]]])
	_sent.clear()
	_party.join(9)
	assert_array(_sent).is_equal([[9, &"sheathed", [PEER, true]]])
	_player.action = SimPlayer.Action.ROLL
	_party.forget_moved()
	assert_bool(_party.stowed.has(PEER)).is_false()
	assert_bool(_party.want_sheathe(PEER, true, 2000)).is_true()
	assert_bool(_party.want_sheathe(PEER, false, 2100)).is_true()
	assert_bool(_party.stowed.has(PEER)).is_false()
	# Strangers and floods are refused.
	assert_bool(_party.want_sheathe(77, true, 3000)).is_false()
	assert_bool(_party.want_sheathe(PEER, true, 4000)).is_true()
	assert_bool(_party.want_sheathe(PEER, false, 4001)).is_true()
	assert_bool(_party.want_sheathe(PEER, true, 4002)).is_false()
	_party.leave(PEER)
	assert_bool(_party.stowed.has(PEER)).is_false()


func _emote(title: String) -> int:
	for i in Party.EMOTES.size():
		if Party.EMOTES[i][0] == title:
			return i
	return -1
