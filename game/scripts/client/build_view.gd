class_name BuildView
extends Node
## Build mode on the client (M67): B toggles it; G held is the piece wheel; the mouse wheel turns
## the ghost; LMB places (Net.build), Q takes down the piece under the crosshair (Net.unbuild);
## E on a door or a bed uses it (Net.use_piece). The ghost is the piece's mesh, green where the
## server should take it and red where it will not. While it is on, GameClient keeps attacks out
## of the sim. Decides nothing: the server checks every intent.

const GHOST_OK := Color(0.45, 0.85, 0.45, 0.45)
const GHOST_BAD := Color(0.9, 0.3, 0.25, 0.45)
## Meters the crosshair reaches from the camera.
const AIM_REACH := 14.0

var client: GameClient
var active := false
## PieceDef.IDS index of the piece in hand.
var piece := 0
## Turns in Pieces.GROUND_STEP steps (four make a quarter turn on a snap).
var turn := 0
## The prompt line ("" for none).
var prompt := ""
## Where the ghost stands and whether the server should take it there.
var frame := Transform3D.IDENTITY
var valid := false
var has_frame := false
## The piece under the crosshair, 0 for none.
var aimed := 0

var _ghost: MeshInstance3D
var _ghost_look := ""
var _material := StandardMaterial3D.new()
var _view: PiecesView


func _ready() -> void:
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.albedo_color = GHOST_OK
	_ghost = MeshInstance3D.new()
	_ghost.material_override = _material
	_ghost.visible = false
	add_child(_ghost)
	_view = PiecesView.new()
	_view.building = client._world.building
	add_child(_view)
	client.net.piece_placed_received.connect(func(data: Array) -> void: _view.placed(data[0]))


func toggle() -> void:
	active = not active
	_ghost.visible = false
	client._hud.notice(
		"Build mode: G pieces, wheel turns, LMB place, Q take down" if active else "Build mode off"
	)


## E: uses the door or bed under the crosshair; false when there is none.
func use() -> bool:
	var entry := client._world.building.pieces.at(aimed)
	if entry == null or not entry.piece().use in [&"door", &"bed"]:
		return false
	client.net.use_piece.rpc_id(1, aimed)
	return true


func _input(event: InputEvent) -> void:
	if client.bot or client.me == null or client._hud.chat_box.typing or client._panel.visible:
		return
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event.is_action_pressed(&"build") and captured:
		toggle()
	elif not active:
		return
	elif event.is_action(&"emote_wheel") and not event.is_echo():
		var wheel := client._hud.piece_wheel
		if event.is_pressed() and captured:
			wheel.open()
		elif not event.is_pressed() and wheel.visible:
			var picked := wheel.close()
			if picked > 0:
				piece = picked - 1
			client._grab()
	elif not captured:
		return
	elif event.is_action_pressed(&"weapon_next"):
		var button := event as InputEventMouseButton
		turn += -1 if button != null and button.button_index == MOUSE_BUTTON_WHEEL_DOWN else 1
	elif event.is_action_pressed(&"attack"):
		if has_frame and valid:
			client.net.build.rpc_id(1, String(PieceDef.IDS[piece]), frame)
	elif event.is_action_pressed(&"heavy"):
		if aimed > 0:
			client.net.unbuild.rpc_id(1, aimed)
	else:
		return
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	prompt = ""
	aimed = 0
	var camera := get_viewport().get_camera_3d()
	if client.me == null or camera == null or not client.me.is_inside_tree():
		return
	var from := camera.global_position
	var hit := Combat.ray(client.me, from, from - camera.global_basis.z * AIM_REACH)
	if not hit.is_empty():
		aimed = client._world.building.id_of(hit["collider"])
	if not active:
		var entry := client._world.building.pieces.at(aimed)
		if entry != null and entry.piece().use in [&"door", &"bed"]:
			prompt = "E  %s" % entry.piece().title.to_lower()
		return
	var def := PieceDef.at(piece)
	has_frame = not hit.is_empty()
	if has_frame:
		frame = aim(def, hit["position"], -camera.global_basis.z)
		valid = check(def, frame)
	_show_ghost(def)
	var cost := PackedStringArray()
	for item: StringName in def.cost:
		var have := client.inventory.count_of(item) if client.inventory != null else 0
		cost.append("%d %s (%d)" % [def.cost[item], Items.by_id(item).title.to_lower(), have])
	prompt = "%s  %s%s" % [def.title, ", ".join(cost), "   Q  take down" if aimed > 0 else ""]


## Where a piece goes for an aim point: snapped onto a placed piece near it, else standing on the
## aim in the local up, facing along the camera.
func aim(def: PieceDef, at: Vector3, forward: Vector3) -> Transform3D:
	var snapped: Variant = client._world.building.pieces.snap(def, at, int(round(turn / 4.0)))
	if snapped is Transform3D:
		return snapped
	var realm := Layout.realm_at(at)
	var up := (at - realm.center).normalized() if realm != null else Vector3.UP
	return Pieces.ground_frame(at, up, forward, turn)


## What the server will check, as far as this client knows: reach, overlap, materials.
func check(def: PieceDef, t: Transform3D) -> bool:
	if client.me.global_position.distance_to(t.origin) > Tuning.data().build_reach:
		return false
	if client._world.building.pieces.overlaps(def, t):
		return false
	for item: StringName in def.cost:
		if client.inventory == null or client.inventory.count_of(item) < def.cost[item]:
			return false
	return true


func _show_ghost(def: PieceDef) -> void:
	_ghost.visible = has_frame
	if not has_frame:
		return
	if _ghost_look != def.look:
		_ghost_look = def.look
		_ghost.mesh = _view.mesh_of(def.look, PiecesView.realm_id(frame.origin))
	_ghost.global_transform = frame
	_material.albedo_color = GHOST_OK if valid else GHOST_BAD
