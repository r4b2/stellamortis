extends GdUnitTestSuite
## Every synchronized property has a compact serializer (Wire), values survive a round trip,
## the packed groups (net_*) cover the whole rolled back state, and a player's full state fits
## netfox's 508 byte packet limit.

const PACKET_LIMIT := 508


func _all_properties() -> Array:
	return SimPlayer.STATE + PlayerControls.INPUT + Enemy.STATE + Encounter.STATE


func test_every_synchronized_property_has_a_serializer() -> void:
	for property: String in _all_properties():
		assert_bool(Wire.has(property)).override_failure_message(property).is_true()


func _encoded_size(node: Object, properties: Array) -> int:
	var buffer := StreamPeerBuffer.new()
	for property: String in properties:
		Wire.serializer(property).encode(node.get(property), buffer)
	return buffer.get_size()


func _round_trip(node: Object, properties: Array) -> void:
	var buffer := StreamPeerBuffer.new()
	for property: String in properties:
		Wire.serializer(property).encode(node.get(property), buffer)
	buffer.seek(0)
	for property: String in properties:
		var back: Variant = Wire.serializer(property).decode(buffer)
		var value: Variant = node.get(property)
		if value is float:
			assert_float(back).override_failure_message(property).is_equal_approx(value, 0.001)
		else:
			assert_that(back).override_failure_message(property).is_equal(value)


func test_player_state_round_trips_and_fits_a_packet() -> void:
	var player := auto_free(SimPlayer.new()) as SimPlayer
	player.transform = Transform3D(Basis.from_euler(Vector3(0.1, 2.0, -0.3)), Vector3(40, 68.1, -3))
	player.velocity = Vector3(1.5, -9.8, 0.25)
	player.health = 63.5
	player.action_time = 4000
	player.swing_hits = 0b100101
	player.bolt_pos[2] = Vector3(1, 2, 3)
	player.bolt_life[2] = 90
	player.bolt_damage[2] = 37.25
	player.armor = 200
	player.burden = 3
	player.roll_burden = 2
	player.guard_left = 18
	player.skill_cooldown = 540
	player.bolt_hits[1] = (1 << 21) | (1 << 30) | 5
	player.bolt_pierce[1] = 2
	player.crouched = true
	player.action = SimPlayer.Action.DOWNED
	player.revives = 200
	player.revive_progress = 119
	_round_trip(player, SimPlayer.STATE)
	var size := _encoded_size(player, SimPlayer.SYNCED)
	# Headroom for netfox's tick, identity reference and size prefix.
	assert_int(size).is_less(PACKET_LIMIT - 32)
	var other := auto_free(SimPlayer.new()) as SimPlayer
	Wire.unpack(other, SimPlayer.COMBAT, Wire.pack(player, SimPlayer.COMBAT))
	assert_int(other.burden).is_equal(3)
	assert_int(other.roll_burden).is_equal(2)
	assert_int(other.skill_cooldown).is_equal(540)
	assert_int(other.action).is_equal(SimPlayer.Action.DOWNED)
	assert_int(other.revives).is_equal(200)
	assert_int(other.revive_progress).is_equal(119)
	var bolts := auto_free(SimPlayer.new()) as SimPlayer
	Wire.unpack(bolts, SimPlayer.BOLTS, Wire.pack(player, SimPlayer.BOLTS))
	assert_int(bolts.bolt_hits[1]).is_equal((1 << 21) | (1 << 30) | 5)
	assert_int(bolts.bolt_pierce[1]).is_equal(2)


func test_every_enemy_kind_round_trips_and_fits_a_packet() -> void:
	# The biggest slot: every kind's state, with the boss's ten bolts.
	for kind in Combat.ENEMY_KINDS.size():
		var enemy := auto_free(Enemy.new()) as Enemy
		enemy.kind = kind
		enemy.make_bolts(10)
		enemy.bolt_pos[7] = Vector3(-4, 1.5, 30)
		enemy.bolt_life[7] = 120
		enemy.well_time = 150
		enemy.combo = 9
		enemy.poise_left = 500
		enemy.max_health = 1350.0
		for i in Status.COUNT:
			enemy.status_meter[i] = Status.FULL
			enemy.status_left[i] = 900
		_round_trip(enemy, Enemy.STATE)
		assert_int(_encoded_size(enemy, Enemy.STATE)).is_less(PACKET_LIMIT - 32)


func test_packed_fields_restore_an_enemy_kind() -> void:
	var fields := Enemy.STATE.filter(func(f: String) -> bool: return f != "transform")
	var enemy := auto_free(Enemy.new()) as Enemy
	enemy.kind = Combat.enemy_kind(&"warden")
	enemy.health = 12.5
	enemy.combo = 3
	var other := auto_free(Enemy.new()) as Enemy
	Wire.unpack(other, fields, Wire.pack(enemy, fields))
	assert_int(other.kind).is_equal(Combat.enemy_kind(&"warden"))
	assert_object(other.def).is_same(enemy.def)
	assert_float(other.radius).is_equal(enemy.def.radius)
	assert_float(other.health).is_equal(12.5)
	assert_int(other.combo).is_equal(3)


func test_packed_groups_cover_the_player_state() -> void:
	var grouped := ["transform", "velocity"] + SimPlayer.MOTION + SimPlayer.COMBAT + SimPlayer.BOLTS
	grouped.sort()
	var state := SimPlayer.STATE.duplicate()
	state.sort()
	assert_array(grouped).is_equal(state)


func test_packed_groups_restore_the_player() -> void:
	var player := auto_free(SimPlayer.new()) as SimPlayer
	player.up = Vector3(0, 0, 1)
	player.health = 12.5
	player.action = SimPlayer.Action.ROLL
	player.action_time = 300
	player.bolt_life[1] = 44
	var motion := player.net_motion
	var combat := player.net_combat
	var bolts := player.net_bolts
	var other := auto_free(SimPlayer.new()) as SimPlayer
	other.net_motion = motion
	other.net_combat = combat
	other.net_bolts = bolts
	assert_vector(other.up).is_equal(Vector3(0, 0, 1))
	assert_float(other.health).is_equal(12.5)
	assert_int(other.action).is_equal(SimPlayer.Action.ROLL)
	assert_int(other.action_time).is_equal(300)
	assert_int(other.bolt_life[1]).is_equal(44)


func test_the_gear_ints_are_one_byte_each_in_the_combat_group() -> void:
	for field: String in SimPlayer.GEAR:
		assert_bool(Wire.has(field)).override_failure_message(field).is_true()
		assert_bool(SimPlayer.COMBAT.has(field)).override_failure_message(field).is_true()
		assert_bool(SimPlayer.STATE.has(field)).override_failure_message(field).is_true()
		assert_int(_encoded_size(auto_free(SimPlayer.new()), [field])).is_equal(1)
	var player := auto_free(SimPlayer.new()) as SimPlayer
	player.main_hand = Items.index(&"sword_runed")
	player.off_hand = Items.index(&"shield_iron")
	player.ranged = Items.index(&"crossbow_ash")
	player.armor = 255
	player.burden = Loadout.Burden.HEAVY
	var other := auto_free(SimPlayer.new()) as SimPlayer
	Wire.unpack(other, SimPlayer.COMBAT, Wire.pack(player, SimPlayer.COMBAT))
	for field: String in SimPlayer.GEAR:
		assert_int(other.get(field)).override_failure_message(field).is_equal(player.get(field))


func test_swing_hits_is_a_32_bit_mask() -> void:
	var player := auto_free(SimPlayer.new()) as SimPlayer
	player.swing_hits = (1 << 25) | (1 << 16) | 1
	_round_trip(player, ["swing_hits"])
	var other := auto_free(SimPlayer.new()) as SimPlayer
	Wire.unpack(other, SimPlayer.COMBAT, Wire.pack(player, SimPlayer.COMBAT))
	assert_int(other.swing_hits).is_equal(player.swing_hits)


func test_hidden_slot_is_one_byte_and_wakes_from_full_state() -> void:
	var slot := auto_free(Enemy.new()) as Enemy
	slot.make_bolts(10)
	slot.action = Enemy.Action.HIDDEN
	assert_int(slot.net_combat.size()).is_equal(1)
	slot.kind = Combat.enemy_kind(&"warden")
	slot.become(slot.kind, Transform3D.IDENTITY, Enemy.Action.IDLE)
	slot.health = 321.0
	var other := auto_free(Enemy.new()) as Enemy
	other.make_bolts(10)
	other.action = Enemy.Action.HIDDEN
	other.net_combat = slot.net_combat
	assert_int(other.kind).is_equal(slot.kind)
	assert_float(other.health).is_equal(321.0)
	assert_int(other.action).is_equal(Enemy.Action.IDLE)
	# Hidden again: only the action travels, the slot hides.
	slot.action = Enemy.Action.HIDDEN
	other.net_combat = slot.net_combat
	assert_int(other.action).is_equal(Enemy.Action.HIDDEN)


func test_net_combat_carries_every_rolled_back_field_but_the_bolts() -> void:
	var slot := auto_free(Enemy.new()) as Enemy
	slot.kind = Combat.enemy_kind(&"warden")
	slot.transform = Transform3D(Basis.from_euler(Vector3(0.2, 1.1, -0.4)), Vector3(5, -6, 7))
	slot.action = Enemy.Action.STAGGER
	slot.up = Vector3(0, 0, 1)
	slot.facing = Vector3(1, 0, 0)
	slot.health = 321.5
	slot.max_health = 1350.0
	slot.action_time = 300
	slot.parried = true
	slot.quiet_time = 5
	slot.flinch_time = 20000
	slot.well_time = 128
	slot.combo = 127
	slot.poise_left = 20000
	slot.awareness = Enemy.Awareness.SUSPICIOUS
	slot.velocity = Vector3(1, 2, 3)
	slot.attack = 2
	var other := auto_free(Enemy.new()) as Enemy
	other.net_combat = slot.net_combat
	for field: String in Enemy.STATE:
		if field in Enemy.BOLTS:
			continue
		var value: Variant = slot.get(field)
		if value is float:
			assert_float(other.get(field)).override_failure_message(field).is_equal(value)
		else:
			assert_that(other.get(field)).override_failure_message(field).is_equal(value)


func test_enemy_bolts_travel_only_when_in_flight() -> void:
	var slot := auto_free(Enemy.new()) as Enemy
	slot.kind = Combat.enemy_kind(&"warden")
	slot.make_bolts(10)
	assert_int(slot._pack_bolts().size()).is_equal(1)
	slot.bolt_pos[7] = Vector3(-4, 1.5, 30)
	slot.bolt_vel[7] = Vector3(1, 2, 3)
	slot.bolt_life[7] = 120
	slot.bolt_pos[3] = Vector3(9, 8, 7)
	slot.bolt_life[3] = 5
	var bytes := slot._pack_bolts()
	assert_int(bytes.size()).is_equal(1 + 2 * 26)
	var other := auto_free(Enemy.new()) as Enemy
	other.kind = slot.kind
	other.make_bolts(10)
	other.bolt_life[0] = 50
	other._unpack_bolts(bytes)
	assert_int(other.bolt_life[0]).is_equal(0)
	assert_int(other.bolt_life[7]).is_equal(120)
	assert_int(other.bolt_life[3]).is_equal(5)
	assert_vector(other.bolt_pos[7]).is_equal(Vector3(-4, 1.5, 30))
	assert_vector(other.bolt_vel[7]).is_equal(Vector3(1, 2, 3))
	assert_vector(other.bolt_pos[3]).is_equal(Vector3(9, 8, 7))


func test_statuses_travel_in_net_combat_and_cost_a_byte_each_when_clear() -> void:
	var player := auto_free(SimPlayer.new()) as SimPlayer
	assert_int(_encoded_size(player, ["status_meter", "status_left"])).is_equal(2)
	player.status_meter[Status.Kind.FROST] = 200
	player.status_left[Status.Kind.POISON] = 900
	var other := auto_free(SimPlayer.new()) as SimPlayer
	other.net_combat = player.net_combat
	assert_array(other.status_meter).is_equal(player.status_meter)
	assert_array(other.status_left).is_equal(player.status_left)


func test_an_enemy_without_statuses_packs_no_extra_byte() -> void:
	var slot := auto_free(Enemy.new()) as Enemy
	slot.kind = Combat.enemy_kind(&"swordsman")
	var clear := slot._pack_state().size()
	slot.status_meter[Status.Kind.BLEED] = 120
	slot.status_left[Status.Kind.BURN] = 170
	assert_int(slot._pack_state().size()).is_equal(clear + 5)
	var other := auto_free(Enemy.new()) as Enemy
	other.net_combat = slot.net_combat
	assert_array(other.status_meter).is_equal(slot.status_meter)
	assert_array(other.status_left).is_equal(slot.status_left)
	slot.status_meter.fill(0)
	slot.status_left.fill(0)
	other.net_combat = slot.net_combat
	assert_bool(Status.any(other.status_meter, other.status_left)).is_false()
	slot.action = Enemy.Action.HIDDEN
	slot.status_meter[Status.Kind.BLEED] = 120
	assert_int(slot.net_combat.size()).is_equal(1)
