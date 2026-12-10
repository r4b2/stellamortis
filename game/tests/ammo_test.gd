extends GdUnitTestSuite
## Ammunition (M53 task 2): the worn bolt stack rides with each bolt (SimPlayer.bolt_item); a
## fire bolt deals fire and builds burn, a heavy bolt hits harder, the plain bolt is as before.

const DELTA := 1.0 / 30.0
const C := Inventory.Cell

var _world: Node3D
var _player: SimPlayer
var _target: Enemy


func before_test() -> void:
	_world = auto_free(Node3D.new()) as Node3D
	add_child(_world)
	FlatGround.add(_world)
	_player = SimPlayer.new()
	_world.add_child(_player)
	_player.place(Vector3.ZERO)
	_target = Enemy.new()
	_target.kind = Combat.enemy_kind(&"swordsman")
	_target.index = 2
	_target.passive = true
	_world.add_child(_target)
	_target.global_transform = Transform3D(
		SimPlayer.frame(Vector3.UP, Vector3.BACK), Vector3(0, 0, -6)
	)


func _wear(ammo: StringName) -> void:
	var inv := Inventory.starting_kit()
	inv.cells[C.BOLTS] = Inventory.Stack.new(ammo, 10)
	_player.stats = Stats.of(inv)


## Fires one bolt at the target's chest; returns the damage it took.
func _fire() -> float:
	var t := Tuning.data()
	var before := _target.health
	_player.weapon = SimPlayer.Weapon.CROSSBOW
	_player._set_action(SimPlayer.Action.DRAW)
	_player.action_time = _player.draw_ticks()
	PlayerBolts.shoot(_player, 0.0, 0.0, t)
	for i in 20:
		await get_tree().physics_frame
		PlayerBolts.fly(_player, DELTA, t)
	return before - _target.health


func test_the_worn_ammunition_rides_with_the_bolt() -> void:
	_wear(&"bolt_fire")
	assert_int(_player.stats.ammo).is_equal(Items.index(&"bolt_fire"))
	PlayerBolts.shoot(_player, 0.0, 0.0, Tuning.data())
	assert_int(_player.bolt_item[0]).is_equal(Items.index(&"bolt_fire"))
	# Skill shots are plain.
	PlayerBolts.launch(_player, 1, Vector3.ZERO, Vector3.FORWARD, Tuning.data())
	assert_int(_player.bolt_item[1]).is_equal(0)


func test_a_fire_bolt_deals_fire_and_builds_burn() -> void:
	_wear(&"bolt")
	var plain := await _fire()
	assert_float(plain).is_greater(0.0)
	assert_int(_target.status_meter[Status.Kind.BURN]).is_equal(0)
	_target.health = _target.max_health
	_wear(&"bolt_fire")
	var fire := await _fire()
	assert_float(fire).is_greater(0.0)
	# Swordsmen resist pierce (0.7) but not fire: half of it fire deals more.
	assert_float(fire).is_greater(plain)
	var burn := _target.status_meter[Status.Kind.BURN] + _target.status_left[Status.Kind.BURN]
	assert_int(burn).is_greater(0)


func test_a_heavy_bolt_hits_harder() -> void:
	_wear(&"bolt")
	var plain := await _fire()
	_target.health = _target.max_health
	_wear(&"bolt_heavy")
	var heavy := await _fire()
	assert_float(heavy).is_equal_approx(plain * Items.by_id(&"bolt_heavy").damage, 0.01)
