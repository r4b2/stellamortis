extends GdUnitTestSuite
## M74 slam on the real streamed realm collision: a dive started at or just over the ground (a
## falling body's attack press) lands on the ground and never goes through it. The spot is where
## a bot fell through in the soak of 2026-12-12: that fall began in a roll, not in the slam.

const DELTA := 1.0 / 30.0
const SEED := 1234
const B := PlayerControls.Buttons
## The soak bot's last spot on the ground (tick 48060).
const SPOT := Vector3(2852.97, 930.53, 1930.68)
## How far below the height function the feet may be: triangles cut the curve between vertices.
const BELOW := 0.3

var _realm: RealmDef
var _field: Terrain.Field
var _chunks: TerrainChunks
var _player: SimPlayer


func before_test() -> void:
	_realm = Layout.realms()[0]
	_field = Terrain.Field.new(_realm, SEED)
	_chunks = auto_free(TerrainChunks.new(SEED)) as TerrainChunks
	_chunks.anchors = func() -> Array: return [_player]
	add_child(_chunks)


func after_test() -> void:
	if _player != null:
		_player.free()


func _over() -> float:
	var local := _player.global_position - _realm.center
	return local.length() - (_realm.radius + _field.height(local.normalized()))


## A slam pressed with the body `lift` m over the ground and not grounded, walking along
## forward. Returns the lowest height over the ground; the slam must have landed.
func _dive(forward: Vector3, lift: float) -> float:
	if _player != null:
		_player.free()
	_player = SimPlayer.new()
	add_child(_player)
	var up := (SPOT - _realm.center).normalized()
	var feet := _realm.center + _field.surface(up) + up * (0.05 + lift)
	_chunks.ensure_around(feet)
	_player.place(feet, forward)
	_player.grounded = false
	var lowest := INF
	var landed := false
	for i in 40:
		if i % 6 == 0:
			await get_tree().physics_frame
		_player.step(Vector2(0, 1), 0.0, B.ATTACK if i == 0 else 0, DELTA)
		lowest = minf(lowest, _over())
		landed = landed or (_player.action == SimPlayer.Action.JUMP_ATTACK and _player.grounded)
	assert_bool(landed).override_failure_message("never landed").is_true()
	return lowest


func test_a_slam_at_the_ground_lands_on_it() -> void:
	var up := (SPOT - _realm.center).normalized()
	var east := up.cross(Vector3.RIGHT).normalized()
	for h in 8:
		var forward := east.rotated(up, TAU * h / 8.0)
		for lift: float in [0.0, 0.1, 0.5]:
			var lowest := await _dive(forward, lift)
			(
				assert_float(lowest)
				. override_failure_message(
					"heading %d, lift %.1f: %.2f m under the ground" % [h, lift, -lowest]
				)
				. is_greater(-BELOW)
			)
