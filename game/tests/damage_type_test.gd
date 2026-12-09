extends GdUnitTestSuite
## Damage types (M46 task 1): parts, resist multipliers and the fixed order type, armor, block
## (players) or type, guard and riposte (enemies).

const T := Combat.DamageType

var _world: Node3D


func before_test() -> void:
	_world = auto_free(Node3D.new()) as Node3D
	add_child(_world)
	FlatGround.add(_world)


func _sum(parts: Dictionary[int, float]) -> float:
	var total := 0.0
	for amount: float in parts.values():
		total += amount
	return total


func test_parts_sum_to_the_attack_damage() -> void:
	var sword := Items.index(&"sword")
	for id: StringName in Combat.weapon_type_by_id(&"sword").attacks():
		var def := Combat.attack(id)
		var parts := Loadout.parts(def, sword)
		assert_float(_sum(parts)).is_equal_approx(def.damage * Loadout.damage_scale(sword), 0.001)
	var runed := Items.index(&"sword_runed")
	var heavy := Combat.attack(&"heavy")
	var parts := Loadout.parts(heavy, runed)
	assert_float(_sum(parts)).is_equal_approx(heavy.damage * Loadout.damage_scale(runed), 0.001)
	# The weapon's types replace the attack's.
	assert_bool(parts.has(T.SPIRIT)).is_true()
	assert_bool(parts.has(T.BLUNT)).is_false()


func test_empty_types_keep_the_old_numbers() -> void:
	var swing := AttackDef.new()
	assert_dict(swing.shares()).is_equal({T.SLASH: 1.0})
	swing.bolts = 3
	assert_dict(swing.shares()).is_equal({T.PIERCE: 1.0})
	# The dummy resists nothing: a plain sword swing deals what it did before M46.
	var light := Combat.attack(&"light_1")
	var dealt := Loadout.damage_dealt(
		Loadout.parts(light, Items.index(&"sword")), Combat.enemy_kind(&"dummy")
	)
	assert_float(dealt).is_equal(light.damage)
	var one: Dictionary[int, float] = {T.SLASH: 20.0}
	assert_float(Loadout.damage_taken(one, 6)).is_equal(14.0)


func test_weak_resisted_and_immune() -> void:
	var dead := Combat.enemy_kind(&"swordsman")
	var blunt: Dictionary[int, float] = {T.BLUNT: 10.0}
	var pierce: Dictionary[int, float] = {T.PIERCE: 10.0}
	var slash: Dictionary[int, float] = {T.SLASH: 10.0}
	assert_float(Loadout.damage_dealt(blunt, dead)).is_equal_approx(13.0, 0.001)
	assert_float(Loadout.damage_dealt(pierce, dead)).is_equal_approx(7.0, 0.001)
	assert_float(Loadout.damage_dealt(slash, dead)).is_equal(10.0)
	assert_int(Combat.outcome(Combat.resist(dead, T.BLUNT))).is_equal(Combat.Outcome.WEAK)
	assert_int(Combat.outcome(Combat.resist(dead, T.PIERCE))).is_equal(Combat.Outcome.RESISTED)
	assert_int(Combat.outcome(Combat.resist(dead, T.SLASH))).is_equal(Combat.Outcome.NORMAL)
	assert_int(Combat.outcome(0.0)).is_equal(Combat.Outcome.IMMUNE)
	var warden := Combat.enemy_kind(&"warden")
	assert_float(Loadout.damage_dealt(slash, warden)).is_equal_approx(7.5, 0.001)


func test_no_starting_enemy_is_immune_to_the_starting_kit() -> void:
	var sword := Loadout.parts(Combat.attack(&"light_1"), Items.index(&"sword"))
	var bolt := Loadout.split(10.0, Loadout.shares(SimPlayer.BOLT_SHARES, Items.index(&"crossbow")))
	for kind in range(1, Combat.ENEMY_KINDS.size()):
		assert_float(Loadout.damage_dealt(sword, kind)).is_greater(0.0)
		assert_float(Loadout.damage_dealt(bolt, kind)).is_greater(0.0)


func test_worn_resist_comes_off_its_type_only() -> void:
	var inventory := Inventory.new()
	inventory.add(&"ring_ember", 1)
	assert_bool(inventory.equip(0)).is_true()
	var worn := Stats.of(inventory).resist
	assert_float(worn.get(T.FIRE, 0.0)).is_equal(5.0)
	var fire: Dictionary[int, float] = {T.FIRE: 20.0}
	var slash: Dictionary[int, float] = {T.SLASH: 20.0}
	assert_float(Loadout.damage_taken(fire, 0, worn)).is_equal(15.0)
	assert_float(Loadout.damage_taken(slash, 0, worn)).is_equal(20.0)
	# Never under a quarter of a part.
	assert_float(Loadout.damage_taken(fire, 255, worn)).is_equal(5.0)


## A player blocking a two-type hit: type split, then armor (by share, worn resist on its type),
## then the block. 50 = slash 30 + blunt 20; armor 10 takes 6 and 4, worn blunt 4 more: 36 left.
func test_player_order_type_armor_block() -> void:
	var t := Tuning.data()
	var player := SimPlayer.new()
	_world.add_child(player)
	player.place(Vector3.ZERO)
	var enemy := Enemy.new()
	enemy.kind = Combat.enemy_kind(&"swordsman")
	_world.add_child(enemy)
	enemy.global_position = Vector3(0, 0, -2)
	var hit := AttackDef.new()
	hit.damage = 50.0
	hit.types = {T.SLASH: 0.6, T.BLUNT: 0.4}
	player.armor = 10
	player.stats.resist = {T.BLUNT: 4.0}
	player.action = SimPlayer.Action.BLOCK
	player.action_time = Combat.ticks(t.parry_window) + 5
	player.stamina = t.max_stamina
	var before := player.health
	player._take_hit(enemy, hit, t)
	var taken := 36.0 * (1.0 - Loadout.block_share(player.off_hand))
	assert_float(before - player.health).is_equal_approx(taken, 0.001)


## An enemy: the type multiplier first, then the riposte on a parried stagger.
func test_enemy_order_type_then_riposte() -> void:
	var enemy := Enemy.new()
	enemy.kind = Combat.enemy_kind(&"swordsman")
	_world.add_child(enemy)
	enemy.reset(Enemy.Action.IDLE)
	enemy.parry()
	var blunt: Dictionary[int, float] = {T.BLUNT: 10.0}
	var dealt := enemy.take_hit(Loadout.damage_dealt(blunt, enemy.kind), Vector3(0, 0, 3))
	assert_float(dealt).is_equal_approx(13.0 * enemy.def.riposte, 0.001)


## The view (task 2): hit numbers by outcome, gold on a riposte, the tooltip's type rows and the
## panel's known weaknesses.
func test_outcomes_have_their_colors_and_words() -> void:
	var weak := EnemyView.number_color(Combat.Outcome.WEAK, false)
	var normal := EnemyView.number_color(Combat.Outcome.NORMAL, false)
	var resisted := EnemyView.number_color(Combat.Outcome.RESISTED, false)
	assert_that(normal).is_equal(Color.WHITE)
	assert_bool(weak.r > weak.b and weak != normal).is_true()
	assert_float(resisted.s).is_less(0.05)
	assert_float(resisted.v).is_less(normal.v)
	assert_that(EnemyView.number_color(Combat.Outcome.WEAK, true)).is_equal(EnemyView.RIPOSTE_COLOR)
	assert_str(EnemyView.OUTCOME_WORDS[Combat.Outcome.IMMUNE]).is_equal("immune")
	assert_int(EnemyView.TYPE_SOUNDS.size()).is_equal(Combat.TYPE_NAMES.size())
	for sound: StringName in EnemyView.TYPE_SOUNDS:
		assert_bool(sound == &"" or Sounds.library.has(sound)).is_true()


func test_tooltip_and_panel_show_types() -> void:
	var runed := ItemTooltip.type_rows(Items.by_id(&"sword_runed"))
	assert_str(runed[0]["value"]).is_equal("slash 70% · spirit 30%")
	var mace := ItemTooltip.type_rows(Items.by_id(&"mace_iron"))
	assert_str(mace[0]["value"]).is_equal("blunt 100%")
	var great := ItemTooltip.weapon_rows(Items.by_id(&"greatsword"))
	assert_str(great[0]["value"]).is_equal("Greatsword, two-handed")
	assert_str(great[1]["value"]).is_equal("%.1f m" % Combat.attack(&"greatsword_1").reach)
	var yew := ItemTooltip.weapon_rows(Items.by_id(&"bow_yew"))
	assert_str(yew[0]["value"]).is_equal("Bow")
	assert_str(yew[1]["name"]).is_equal("Draw")
	var bow := ItemTooltip.type_rows(Items.by_id(&"crossbow"))
	assert_str(bow[0]["value"]).is_equal("pierce 100%")
	var ring := ItemTooltip.type_rows(Items.by_id(&"ring_ember"))
	assert_str(ring[0]["name"]).is_equal("Resists fire")
	assert_array(ItemTooltip.type_rows(Items.by_id(&"hide"))).is_empty()
	var text := InventoryPanel.known_text({"swordsman": ["blunt", "pierce"], "warden": ["slash"]})
	assert_str(text).is_equal("Swordsman: weak to blunt; resists pierce\nWarden: resists slash")
