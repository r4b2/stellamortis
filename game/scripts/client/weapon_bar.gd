class_name WeaponBar
extends HBoxContainer
## Weapon sets 1 and 2 beside the hotbar (M42): set 1 is the main and off hand, set 2 the ranged
## cell's weapon (M47: any type), with the bolt count when it shoots. A two-handed main greys the
## off hand. The active set (`SimPlayer.weapon`) is lit. Only shown, like the hotbar. M48: the
## skill mark after the sets shows the skill key when the weapon in use has a skill that is ready,
## the seconds left while it cools down.

const SKILL_KEY := "F"
const READY := Menus.PARCHMENT
const COOLING := Color(0.5, 0.5, 0.52)

## Slots in order: main hand, off hand, ranged.
var slots: Array[ItemSlot] = []
var skill_mark: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 4)
	var cells := [Inventory.Cell.MAIN, Inventory.Cell.OFF, Inventory.Cell.RANGED]
	var hints := ["1", "", "2"]
	for i in cells.size():
		var slot := ItemSlot.new()
		slot.cell = cells[i]
		slot.custom_minimum_size = Vector2(44.0, 44.0)
		slot.key_hint = hints[i]
		slots.append(slot)
		if i == 2:  # a wider gap between the two sets
			var gap := Control.new()
			gap.custom_minimum_size.x = 8.0
			add_child(gap)
		add_child(slot)
	skill_mark = Label.new()
	skill_mark.custom_minimum_size = Vector2(28.0, 44.0)
	skill_mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	skill_mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	skill_mark.add_theme_font_size_override("font_size", 18)
	add_child(skill_mark)


func show_inventory(inventory: Inventory) -> void:
	var main := inventory.at(Inventory.Cell.MAIN)
	slots[0].show_stack(main)
	slots[1].show_stack(inventory.at(Inventory.Cell.OFF))
	slots[1].modulate.a = 0.35 if Inventory.two_handed(main) else 1.0
	var ranged := inventory.at(Inventory.Cell.RANGED)
	var bolts := inventory.at(Inventory.Cell.BOLTS)
	if ranged != null and Combat.weapon_type(Items.index(ranged.id)).ranged:
		ranged = ranged.copy(bolts.count if bolts != null else 1)
	slots[2].show_stack(ranged)


## The skill mark: hidden without a skill, the key when ready, else whole seconds left.
func show_skill(has_skill: bool, cooldown_ticks: int) -> void:
	skill_mark.visible = has_skill
	var ready := cooldown_ticks <= 0
	skill_mark.text = SKILL_KEY if ready else "%d" % ceili(cooldown_ticks / float(Combat.TICKRATE))
	skill_mark.add_theme_color_override("font_color", READY if ready else COOLING)


## Lights set `weapon` (a SimPlayer.Weapon).
func set_active(weapon: int) -> void:
	var second := weapon == SimPlayer.Weapon.CROSSBOW
	slots[0].mark(not second, false)
	slots[1].mark(not second, false)
	slots[2].mark(second, false)
