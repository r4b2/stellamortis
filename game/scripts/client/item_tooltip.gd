class_name ItemTooltip
extends PanelContainer
## What an item is (M23): name in its rarity color, kind and slot, its stats, its attributes
## (M51), weight, and for a bag item that can be worn, the same against the worn item of its slot
## with the differences in green (better) and red (worse). `rows` and `attribute_rows` are the
## data, the node only prints them.

const GOOD := Color(0.45, 0.85, 0.4)
const BAD := Color(0.9, 0.35, 0.3)
const RARITIES: Array[String] = ["Common", "Uncommon", "Rare", "Epic", "Legendary"]
const KINDS: Array[String] = [
	"Weapon",
	"Shield",
	"Crossbow",
	"Armor",
	"Trinket",
	"Material",
	"Bolts",
	"Consumable",
	"Flask",
	"Throwable",
	"Rune",
]
const SLOTS: Array[String] = [
	"",
	"Main hand",
	"Off hand",
	"Ranged",
	"Helm",
	"Chest",
	"Legs",
	"Cape",
	"Trinket",
	"Bolts",
	"Flask"
]

var _text: RichTextLabel


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.05, 0.043, 0.04, 0.97)
	box.border_color = Color(Menus.PARCHMENT, 0.3)
	box.set_border_width_all(1)
	box.set_content_margin_all(10)
	add_theme_stylebox_override("panel", box)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.add_theme_font_size_override("normal_font_size", 17)
	_text.add_theme_font_size_override("bold_font_size", 20)
	_text.add_theme_font_override("bold_font", Menus.title_font())
	add_child(_text)
	visible = false


## Shows `stack`, compared with `worn` (the stack in the gear cell of its slot, may be null).
func show_item(
	stack: Inventory.Stack, worn: Inventory.Stack, compare: bool, wearing: Inventory = null
) -> void:
	var def := Items.by_id(stack.id)
	var color := ItemDef.RARITY_COLORS[stack.rarity].to_html(false)
	var text := "[b][color=#%s]%s[/color][/b]\n" % [color, StationPanel.item_name(stack)]
	text += "[color=#9a927f]%s %s" % [RARITIES[stack.rarity], KINDS[def.kind]]
	if def.slot != ItemDef.Slot.NONE:
		text += " · %s" % SLOTS[def.slot]
	text += "[/color]\n"
	var other := Items.by_id(worn.id) if worn != null and compare else null
	var all := rows(def, other)
	# Attributes go between the stats and the weight, which stays last.
	var weight: Dictionary = all.pop_back()
	all.append_array(attribute_rows(stack, worn if compare else null))
	all.append_array(socket_rows(stack))
	all.append(weight)
	for row in all:
		var line := ("%s  %s" % [row["name"], row["value"]]).strip_edges()
		if row.get("legendary", false):
			line = "[color=#%s]%s[/color]" % [color, line]
		text += line
		if row["diff"] != "":
			text += (
				"  [color=#%s]%s[/color]"
				% [(GOOD if row["better"] else BAD).to_html(false), row["diff"]]
			)
		text += "\n"
	for line in perk_rows(def, wearing):
		text += "[color=#%s]%s[/color]\n" % [CharacterPanel.GOLD.to_html(false), line]
	var source := source_text(stack.id)
	if source != "":
		text += "[color=#9a927f]%s[/color]\n" % source
	if stack.count > 1:
		text += (
			"[color=#9a927f]%d held, %.1f together[/color]\n"
			% [stack.count, def.weight * stack.count]
		)
	if compare:
		text += (
			"[color=#9a927f]%s[/color]"
			% ("Worn: %s" % other.title if other != null else "Nothing worn there")
		)
	_text.text = text.strip_edges()
	size = Vector2.ZERO
	visible = true


## M73: where a material comes from, "From trees and resin trees, with an axe", from the NodeDefs
## that drop it; "" for an item no node drops.
static func source_text(item: StringName) -> String:
	var sources: Array[String] = []
	var tool := &""
	var tier := 99
	for kind in range(Scatter.Kind.COAL_SEAM + 1):
		var def := ResourceNodes.def_of(kind)
		if def == null or not def.drops.has(item):
			continue
		if not sources.has(def.source):
			sources.append(def.source)
		tool = def.tool
		tier = mini(tier, def.tier)
	if sources.is_empty():
		return ""
	var head := ", ".join(sources.slice(0, -1)) + (" and " if sources.size() > 1 else "")
	var needs := "an axe" if tool == &"axe" else "a %s" % tool
	return (
		"From %s%s, with %s%s" % [head, sources[-1], needs, " (tier %d)" % tier if tier > 1 else ""]
	)


## M57: the perks an item grants while worn, and its set: name, pieces worn of needed (in
## `wearing`, the owner's inventory) and the set's perks.
static func perk_rows(def: ItemDef, wearing: Inventory) -> Array[String]:
	var lines: Array[String] = []
	for id in def.perks:
		var perk := Perks.by_id(id)
		if perk != null:
			lines.append("%s: %s" % [perk.title, perk.text])
	var gear_set := SetDef.by_id(def.set_id)
	if gear_set != null:
		var worn: int = Stats.sets(wearing).get(def.set_id, 0) if wearing != null else 0
		lines.append("Set: %s  %d/%d" % [gear_set.title, worn, gear_set.pieces])
		for id in gear_set.perks:
			var perk := Perks.by_id(id)
			lines.append("  %s: %s" % [perk.title, perk.text])
	return lines


## The stat rows of an item: {name, value, diff, better}; `diff` is "" without a worn item to
## compare or when equal. Weight is last and never compared (lighter is not a goal).
static func rows(def: ItemDef, worn: ItemDef) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var stats := [
		[
			"Damage",
			def.damage,
			worn.damage if worn else 0.0,
			"x%.2f",
			(
				def.damage != 1.0
				or def.kind in [ItemDef.Kind.WEAPON, ItemDef.Kind.RANGED, ItemDef.Kind.BOLT]
			)
		],
		["Defense", def.defense, worn.defense if worn else 0.0, "%.0f", def.defense > 0.0],
		["Stamina", def.stamina, worn.stamina if worn else 0.0, "%+.0f", def.stamina != 0.0],
		["Heals", def.heal, 0.0, "%.0f", def.heal > 0.0],
	]
	for stat: Array in stats:
		if not stat[4]:
			continue
		var diff := ""
		var delta: float = stat[1] - stat[2]
		var better := delta > 0.0
		if worn != null and absf(delta) > 0.001:
			diff = ("%+.2f" if stat[0] == "Damage" else "%+.0f") % delta
		result.append({"name": stat[0], "value": stat[3] % stat[1], "diff": diff, "better": better})
	result.append_array(weapon_rows(def))
	result.append_array(type_rows(def))
	result.append_array(status_rows(def))
	result.append_array(use_rows(def))
	result.append({"name": "Weight", "value": "%.1f" % def.weight, "diff": "", "better": false})
	return result


## M51: one row per attribute the item carries ("+8% damage"), and with a worn stack to compare,
## the difference per attribute (one the worn item has and this one lacks shows at 0). A higher
## value is always better (stamina cost counts the share saved). Legendary effects are flagged.
static func attribute_rows(stack: Inventory.Stack, worn: Inventory.Stack) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var mine := stack.attributes()
	var theirs: Dictionary[StringName, int] = {}
	if worn != null:
		theirs = worn.attributes()
	var ids: Array[StringName] = []
	for id: StringName in Attributes.IDS:
		if mine.has(id) or theirs.has(id):
			ids.append(id)
	for id in ids:
		var attribute := Attributes.by_id(id)
		var value: int = mine.get(id, 0)
		var delta: int = value - theirs.get(id, 0)
		(
			result
			. append(
				{
					"name": attribute.title % value,
					"value": "",
					"diff": "%+d" % delta if worn != null and delta != 0 else "",
					"better": delta > 0,
					"legendary": attribute.legendary,
				}
			)
		)
	return result


## M59: the sockets of an instance ("Sockets  Kaun Rune, empty"), what a rune does in each kind
## of item, and an upgradable item's level out of the most. The runes' attributes are already
## in attribute_rows (Stack.attributes).
static func socket_rows(stack: Inventory.Stack) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var def := Items.by_id(stack.id)
	if Upgrades.upgradable(def):
		var level := "%d/%d" % [stack.level, Tuning.data().upgrade_max]
		result.append({"name": "Level", "value": level, "diff": "", "better": false})
	if Upgrades.is_rune(def):
		var sides := [["In weapons", def.rune_weapon], ["In armor", def.rune_armor]]
		for side: Array in sides:
			var parts: Array[String] = []
			for id: StringName in side[1]:
				parts.append(Attributes.by_id(id).title % side[1][id])
			result.append({"name": side[0], "value": ", ".join(parts), "diff": "", "better": false})
	if stack.sockets == 0:
		return result
	var names: Array[String] = []
	for socket in stack.sockets:
		var set_rune := socket < stack.runes.size()
		names.append(Items.by_id(stack.runes[socket]).title if set_rune else "empty")
	result.append({"name": "Sockets", "value": ", ".join(names), "diff": "", "better": false})
	return result


## M47: a weapon's type ("Mace", "Greatsword, two-handed"), the first swing's reach and length,
## or a ranged weapon's full draw. Never compared.
static func weapon_rows(def: ItemDef) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if def.kind != ItemDef.Kind.WEAPON and def.kind != ItemDef.Kind.RANGED:
		return result
	var type := Combat.weapon_type(Items.index(def.id))
	var type_name := type.resource_path.get_file().get_basename().capitalize()
	if type.two_handed and not type.ranged:
		type_name += ", two-handed"
	result.append({"name": "Weapon", "value": type_name, "diff": "", "better": false})
	if type.ranged:
		var draw := Tuning.data().draw_time * type.draw_scale
		result.append({"name": "Draw", "value": "%.1f s" % draw, "diff": "", "better": false})
		result.append_array(_skill_row(type))
		return result
	var swing := Combat.attack(type.light)
	var reach := "%.1f m" % swing.reach
	var speed := "%.2f s" % (swing.windup + swing.active + swing.recover)
	result.append({"name": "Reach", "value": reach, "diff": "", "better": false})
	result.append({"name": "Swing", "value": speed, "diff": "", "better": false})
	result.append_array(_skill_row(type))
	return result


## M48: the type's weapon skill and its cooldown ("Skill  Lunge, 6 s"), none without one.
static func _skill_row(type: WeaponType) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if type.skill != &"":
		var value := "%s, %d s" % [type.skill_name, roundi(Combat.attack(type.skill).cooldown)]
		rows.append({"name": "Skill", "value": value, "diff": "", "better": false})
	return rows


## M46: a weapon's damage types ("Types  slash 70% · spirit 30%"; without its own, what its
## attacks deal: slash for blades, pierce for crossbows) and a "Resists <type>" row per worn
## resistance. Never compared.
static func type_rows(def: ItemDef) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var shares := def.damage_types
	if shares.is_empty() and def.kind == ItemDef.Kind.WEAPON:
		# The type's first swing (M47): a mace is blunt, a spear pierces.
		shares = Combat.attack(Combat.weapon_type(Items.index(def.id)).light).shares()
	elif shares.is_empty() and def.kind == ItemDef.Kind.RANGED:
		shares = SimPlayer.BOLT_SHARES
	if not shares.is_empty():
		var parts: Array[String] = []
		for type: int in shares:
			parts.append("%s %d%%" % [Combat.TYPE_NAMES[type], roundi(shares[type] * 100.0)])
		result.append({"name": "Types", "value": " · ".join(parts), "diff": "", "better": false})
	for type: int in def.resist:
		var row_name := "Resists %s" % Combat.TYPE_NAMES[type]
		result.append(
			{"name": row_name, "value": "%.0f" % def.resist[type], "diff": "", "better": false}
		)
	return result


## M53: what a cure ends, a bolt's extra flinch, and a throwable's burst (radius, damage, types
## and buildup of its attack).
static func use_rows(def: ItemDef) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var rows_of := []
	if not def.cures.is_empty():
		var names: Array[String] = []
		for kind in def.cures:
			names.append(String(Status.NAMES[kind]).capitalize())
		rows_of.append(["Cures", ", ".join(names)])
	if def.flinch > 0.0:
		rows_of.append(["Flinch", "+%.2f s" % def.flinch])
	var burst := Combat.attack(def.throw_attack) if def.throw_attack != &"" else null
	if burst != null:
		rows_of.append(["Burst", "%.1f m" % burst.burst])
		if burst.lure:
			rows_of.append(["Draws", "the unaware"])
		else:
			rows_of.append(["Damage", "%.0f" % burst.damage])
		var parts: Array[String] = []
		for type: int in burst.types:
			parts.append("%s %d%%" % [Combat.TYPE_NAMES[type], roundi(burst.types[type] * 100.0)])
		if not parts.is_empty():
			rows_of.append(["Types", " · ".join(parts)])
		for kind: int in burst.buildup:
			rows_of.append(
				["%s" % String(Status.NAMES[kind]).capitalize(), "%.0f" % burst.buildup[kind]]
			)
	for row: Array in rows_of:
		result.append({"name": row[0], "value": row[1], "diff": "", "better": false})
	return result


## M50: the status a weapon builds per hit (its light swing's and its own buildup; a ranged
## item's own per bolt) and the share of buildup worn gear stops.
static func status_rows(def: ItemDef) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var index := Items.index(def.id)
	var points := def.buildup
	if def.kind == ItemDef.Kind.WEAPON:
		points = Status.buildup(Combat.attack(Combat.weapon_type(index).light), index)
	for kind: int in points:
		var row_name := "%s per hit" % String(Status.NAMES[kind]).capitalize()
		result.append(
			{"name": row_name, "value": "%.0f" % points[kind], "diff": "", "better": false}
		)
	for kind: int in def.status_resist:
		var row_name := "Resists %s" % Status.NAMES[kind]
		var value := "%d%%" % roundi(def.status_resist[kind] * 100.0)
		result.append({"name": row_name, "value": value, "diff": "", "better": false})
	return result
