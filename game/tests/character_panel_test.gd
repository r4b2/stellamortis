extends GdUnitTestSuite
## The character panel and the level-up (M57 task 4): how a perk shows, set lines and tooltip
## rows, the panel's head from the progress, and the HUD banner when the level rises.

const C := Inventory.Cell
const P := CharacterPanel.Look

var _saved := {}


func before_test() -> void:
	_saved = Settings.progress


func after_test() -> void:
	Settings.progress = _saved


func test_a_perk_shows_taken_open_or_locked() -> void:
	var edge := Perks.by_id(&"warrior_edge")
	var honed := Perks.by_id(&"warrior_honed")
	var none: Array[StringName] = []
	var taken: Array[StringName] = [&"warrior_edge"]
	assert_int(CharacterPanel.look_of(edge, none, 1)).is_equal(P.OPEN)
	assert_int(CharacterPanel.look_of(edge, none, 0)).is_equal(P.LOCKED)
	assert_int(CharacterPanel.look_of(honed, none, 3)).is_equal(P.LOCKED)
	assert_int(CharacterPanel.look_of(honed, taken, 1)).is_equal(P.OPEN)
	assert_int(CharacterPanel.look_of(edge, taken, 0)).is_equal(P.TAKEN)
	assert_str(CharacterPanel.tooltip(honed)).contains("Needs: %s" % edge.title)
	# M60: tier 2 stays locked below its level.
	var sinew := Perks.by_id(&"warrior_sinew")
	assert_int(CharacterPanel.look_of(sinew, none, 5, sinew.level - 1)).is_equal(P.LOCKED)
	assert_int(CharacterPanel.look_of(sinew, none, 5, sinew.level)).is_equal(P.OPEN)
	assert_str(CharacterPanel.tooltip(sinew)).contains("Opens at level")


func test_set_lines_and_tooltip_rows_count_the_worn_pieces() -> void:
	var inv := Inventory.starting_kit()
	assert_array(CharacterPanel.set_lines(inv)).is_equal(["No set worn"])
	inv.cells[C.CHEST] = Inventory.Stack.new(&"chest_chain", 1)
	var guard := SetDef.by_id(&"barrow_guard")
	assert_str(CharacterPanel.set_lines(inv)[0]).is_equal("%s  1/2" % guard.title)
	var rows := ItemTooltip.perk_rows(Items.by_id(&"chest_chain"), inv)
	assert_str(rows[0]).is_equal("Set: %s  1/2" % guard.title)
	inv.cells[C.OFF] = Inventory.Stack.new(&"shield_iron", 1)
	assert_str(CharacterPanel.set_lines(inv)[0]).contains("active: Barrow-Guard")
	assert_array(ItemTooltip.perk_rows(Items.by_id(&"sword"), inv)).is_empty()


func test_the_panel_shows_the_progress() -> void:
	Settings.progress = {"level": 3, "xp": 40, "perks": ["warrior_edge"]}
	var panel := auto_free(CharacterPanel.new()) as CharacterPanel
	add_child(panel)
	panel.refresh()
	assert_str(panel._head.text).contains("Level 3")
	assert_str(panel._head.text).contains("1 point to spend")
	assert_int(panel._trees.get_child_count()).is_equal(Perks.TREES.size())
	assert_bool(panel._respec.disabled).is_false()


func test_the_banner_rises_with_the_level_only() -> void:
	Settings.progress = {"level": 2, "xp": 0, "perks": []}
	var hud := auto_free(Hud.new()) as Hud
	add_child(hud)
	hud._show_level(0.1)
	assert_bool(hud._banner.visible).is_false()
	Settings.progress = {"level": 3, "xp": 5, "perks": []}
	hud._show_level(0.1)
	assert_bool(hud._banner.visible).is_true()
	assert_str(hud._banner.text).is_equal("LEVEL 3")
	assert_float(hud._xp.value).is_equal(5.0)
	hud._show_level(Hud.BANNER_TIME)
	assert_bool(hud._banner.visible).is_false()
