class_name Marks
extends RefCounted
## What the party marked (M54), as this client heard it: pings for PING_SECONDS, the shared map
## pins (Net.pin_added), and the own personal pins of this world (Settings.pins under the world
## seed). The compass, minimap, map and WorldMarkers draw from here. Client only.

const PING_SECONDS := 8.0
## By Party.Mark: what a ping says and its color (one color per meaning). DOWN is the client's
## own (M56): a downed ally, a ping that lasts as long as its bleed-out clock (update).
const KIND_TITLES := ["look", "enemy", "loot", "help", "down"]
const KIND_COLORS := [
	Color(0.86, 0.8, 0.68),
	Color(0.95, 0.3, 0.22),
	Color(0.95, 0.78, 0.3),
	Color(1, 1, 1),
	Color(0.78, 0.12, 0.16),
]
const DOWN := 4
## A loot spot within this of the aim ray is the target of a loot ping.
const LOOT_REACH := 1.5
## By Party.PinIcon.
const ICON_TITLES := ["mark", "camp", "loot", "danger", "home"]
const SHARED := Color(0.95, 0.85, 0.6)
const PERSONAL := Color(0.8, 0.62, 0.45)

## Live pings: {peer, name, kind, at, enemy, left}.
var pings: Array[Dictionary] = []
## Shared pins: id -> pin (Party.pin_of form).
var shared := {}
## The world seed as the key of the personal pins.
var world_seed := ""


static func ping_text(ping: Dictionary) -> String:
	var who: String = ping["name"]
	if int(ping["kind"]) == DOWN:
		return "%s down %d s" % [who, ceili(float(ping["left"]))]
	var kind: String = KIND_TITLES[int(ping["kind"])]
	return kind if who == "" else "%s: %s" % [who, kind]


static func pin_text(pin: Dictionary) -> String:
	var label: String = pin["label"]
	return label if label != "" else ICON_TITLES[int(pin["icon"])]


## What a ping at the aim says: [Party.Mark kind, spot, enemy index (-1 for none)], empty when it
## hits nothing. The ray starts at the player's head and runs along `aim` (the camera's forward),
## not at the camera 4.5 m behind, so trunks between camera and player never catch it. An enemy
## counts by its capsule (Combat.enemy_on_segment) if nothing in the world is nearer; else the
## loot spot nearest the ray; else the ground looked at.
static func pick(me: SimPlayer, aim: Vector3, spots: Array[Vector3]) -> Array:
	var from := me.global_position + me.up * Combat.AIM_HEAD
	var to := from + aim * Party.PING_REACH
	var wall := Combat.ray(me, from, to)
	var end := to if wall.is_empty() else wall["position"] as Vector3
	var enemy := Combat.enemy_on_segment(me, from, end)
	if enemy != null:
		return [Party.Mark.ENEMY, enemy.global_position, enemy.index]
	var best := LOOT_REACH
	var spot := Vector3.ZERO
	for candidate in spots:
		var d := candidate.distance_to(
			Geometry3D.get_closest_point_to_segment(candidate, from, end)
		)
		if d < best:
			best = d
			spot = candidate
	if best < LOOT_REACH:
		return [Party.Mark.LOOT, spot, -1]
	if wall.is_empty():
		return []
	return [Party.Mark.LOOK, end, -1]


## A pin's icon centered on a point, `radius` pixels.
static func draw_icon(
	canvas: CanvasItem, at: Vector2, icon: int, color: Color, radius := 6.0
) -> void:
	var r := radius
	match icon:
		Party.PinIcon.CAMP:
			var tent := PackedVector2Array(
				[at + Vector2(0, -r), at + Vector2(r, r), at + Vector2(-r, r)]
			)
			canvas.draw_colored_polygon(tent, color)
		Party.PinIcon.LOOT:
			canvas.draw_rect(Rect2(at - Vector2(r, r) * 0.8, Vector2(r, r) * 1.6), color)
		Party.PinIcon.DANGER:
			canvas.draw_line(at + Vector2(-r, -r), at + Vector2(r, r), color, 2.5)
			canvas.draw_line(at + Vector2(-r, r), at + Vector2(r, -r), color, 2.5)
		Party.PinIcon.HOME:
			canvas.draw_rect(Rect2(at + Vector2(-r * 0.7, -r * 0.1), Vector2(r * 1.4, r)), color)
			var roof := PackedVector2Array(
				[at + Vector2(0, -r), at + Vector2(r, -r * 0.1), at + Vector2(-r, -r * 0.1)]
			)
			canvas.draw_colored_polygon(roof, color)
		_:
			draw_diamond(canvas, at, color, r)
	if icon != Party.PinIcon.DANGER:
		canvas.draw_arc(at, r + 2.0, 0.0, TAU, 16, Color(0, 0, 0, 0.6), 1.0)


## A ping: a filled diamond with a dark edge.
static func draw_diamond(canvas: CanvasItem, at: Vector2, color: Color, radius := 6.0) -> void:
	var points := PackedVector2Array(
		[
			at + Vector2(0, -radius),
			at + Vector2(radius, 0),
			at + Vector2(0, radius),
			at + Vector2(-radius, 0)
		]
	)
	canvas.draw_colored_polygon(points, color)
	points.append(points[0])
	canvas.draw_polyline(points, Color(0, 0, 0, 0.7), 1.0)


## The personal pins of this world (the list in Settings.pins, changed in place).
func personal() -> Array:
	if not Settings.pins.has(world_seed):
		Settings.pins[world_seed] = []
	return Settings.pins[world_seed]


func add_ping(peer_id: int, who: String, kind: int, at: Vector3, enemy: int) -> void:
	# One live ping per player: a new one replaces the old.
	pings = pings.filter(func(ping: Dictionary) -> bool: return ping["peer"] != peer_id)
	pings.append(
		{
			"peer": peer_id,
			"name": who,
			"kind": clampi(kind, 0, DOWN - 1),
			"at": at,
			"enemy": enemy,
			"left": PING_SECONDS
		}
	)


## Ages the pings; an enemy ping follows its enemy while it is shown. Downed players but
## `me_peer` are DOWN pings with their clock (peer -id); true when one went down since the last
## call.
func update(delta: float, tree: SceneTree, me_peer := 0) -> bool:
	for ping in pings:
		ping["left"] = float(ping["left"]) - delta
		if int(ping["enemy"]) < 0 or tree == null:
			continue
		for node in tree.get_nodes_in_group(Enemy.GROUP):
			var enemy := node as Enemy
			if enemy != null and enemy.index == int(ping["enemy"]):
				if enemy.action != Enemy.Action.HIDDEN:
					ping["at"] = enemy.global_position
				break
	pings = pings.filter(func(ping: Dictionary) -> bool: return float(ping["left"]) > 0.0)
	return _downed(tree, me_peer)


func _downed(tree: SceneTree, me_peer: int) -> bool:
	var before := {}
	for ping in pings:
		if int(ping["kind"]) == DOWN:
			before[ping["peer"]] = true
	pings = pings.filter(func(ping: Dictionary) -> bool: return int(ping["kind"]) != DOWN)
	if tree == null:
		return false
	var fresh := false
	for node in tree.get_nodes_in_group(SimPlayer.GROUP):
		var player := node as SimPlayer
		if player.action != SimPlayer.Action.DOWNED or player.peer_id == me_peer:
			continue
		var left := (player.action_length - player.action_time) / float(Combat.TICKRATE)
		(
			pings
			. append(
				{
					"peer": -player.peer_id,
					"name": player.player_name,
					"kind": DOWN,
					"at": player.global_position,
					"enemy": -1,
					"left": maxf(left, 0.0),
				}
			)
		)
		fresh = fresh or not before.has(-player.peer_id)
	return fresh


## Every pin of a realm as [pin, shared, key] (key: the shared id or the personal index).
func pins_in(realm: RealmDef) -> Array:
	var out := []
	for id: int in shared:
		if Layout.realm_at(shared[id]["at"]) == realm:
			out.append([shared[id], true, id])
	var own := personal()
	for i in own.size():
		if Layout.realm_at(own[i]["at"]) == realm:
			out.append([own[i], false, i])
	return out


## The pings of a realm.
func pings_in(realm: RealmDef) -> Array[Dictionary]:
	return pings.filter(func(ping: Dictionary) -> bool: return Layout.realm_at(ping["at"]) == realm)


## Compass entries ([direction from the realm's center, color, label]) for pings and pins.
func entries(realm: RealmDef) -> Array:
	var out := []
	for ping in pings_in(realm):
		var at: Vector3 = ping["at"]
		out.append([(at - realm.center).normalized(), KIND_COLORS[ping["kind"]], ping_text(ping)])
	for entry: Array in pins_in(realm):
		var at: Vector3 = entry[0]["at"]
		var color := SHARED if entry[1] else PERSONAL
		out.append([(at - realm.center).normalized(), color, pin_text(entry[0])])
	return out
