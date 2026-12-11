class_name BotBuild
extends RefCounted
## The bot goal `build` (M67): lays a small hall beside the arrival like a player in build mode,
## through the same rules (Pieces.ground_frame for the first floor, Pieces.snap for the rest): two
## floors, walls, a door, a workbench and a bed; puts up a beam and takes it down again; then
## claims the bed. Asks the server (Net.build, unbuild, use_piece) and moves on when the piece
## stands, never decides an outcome. BotBrain calls `step` from its idle.

## Seconds between two asks, so a slow answer is not asked twice.
const ASK_EVERY := 2.0
## Asks for one piece before the bot gives it up.
const TRIES := 4
## Where the hall goes: meters ahead of and right of the arrival.
const SITE := Vector2(25.0, 15.0)
## Where the bot stands while it builds, in the first floor's frame (behind the back wall).
const STAND := Vector3(0, 0, -3.5)
## The hall: [piece, aim in the first floor's frame, quarter turns]; the first is laid on the
## ground; `beam_wood` is taken down again after it stands.
const PLAN: Array = [
	[&"floor_wood", Vector3.ZERO, 0],
	[&"floor_wood", Vector3(1.2, 0, 0), 0],
	[&"wall_wood", Vector3(0, 0.1, -0.9), 0],
	[&"wall_wood", Vector3(2, 0.1, -0.9), 0],
	[&"wall_wood", Vector3(-0.9, 0.1, 0), 1],
	[&"door_wood", Vector3(0, 0.1, 0.9), 0],
	[&"wall_wood", Vector3(2, 0.1, 0.9), 0],
	[&"workbench", Vector3(2, 0, 0), 0],
	[&"bed", Vector3(0, 0, 0), 0],
	[&"beam_wood", Vector3(3, 0, -1), 0],
]

var build: Callable
var unbuild: Callable
var use: Callable
var building: Callable
## The own peer id.
var peer := 0
var _step := 0
var _tries := 0
var _ask_at := 0.0
var _origin := Transform3D.IDENTITY
## The current step's frame once found (a snap moves on once its piece stands there).
var _target: Variant = null


static func for_client(client: GameClient) -> BotBuild:
	var work := BotBuild.new()
	work.build = func(id: StringName, at: Transform3D) -> void:
		client.net.build.rpc_id(1, String(id), at)
	work.unbuild = func(id: int) -> void: client.net.unbuild.rpc_id(1, id)
	work.use = func(id: int) -> void: client.net.use_piece.rpc_id(1, id)
	work.building = func() -> Building: return client._world.building
	work.peer = client.multiplayer.get_unique_id()
	var spot := Layout.arrival_spot(Layout.start_realm(), SITE.x, SITE.y)
	work._origin = Pieces.ground_frame(
		spot[0], spot[1], SimPlayer._tangent(Vector3.BACK, spot[1]), 0
	)
	return work


## Where step `i` of the plan goes, null while the piece it snaps to is not there yet.
func target(pieces: Pieces, i: int) -> Variant:
	var def := PieceDef.by_id(PLAN[i][0])
	if i == 0:
		return _origin
	return pieces.snap(def, _origin * (PLAN[i][1] as Vector3), PLAN[i][2])


## The id of a piece of a kind standing at a frame (within 5 cm), 0 for none.
static func standing(pieces: Pieces, piece: StringName, at: Transform3D) -> int:
	var def := PieceDef.IDS.find(piece)
	for id in pieces.near(at.origin, 0.05):
		if pieces.at(id).def == def:
			return id
	return 0


## One frame: walk to the stand and ask for the next piece; then claim the bed.
func step(brain: BotBrain, view: BotBrain.Seen, now: float) -> void:
	if brain._go(view, _origin * STAND) > 1.5:
		return
	brain._wish = Vector3.ZERO
	if now < _ask_at:
		return
	var pieces: Pieces = (building.call() as Building).pieces
	if _step < PLAN.size():
		_place(pieces, now)
		return
	var bed := 0
	for id in pieces.near(_origin.origin, 4.0):
		if pieces.at(id).piece().id == &"bed":
			bed = id
	var beds: Dictionary = (building.call() as Building).beds
	if bed > 0 and beds.get(peer, 0) != bed:
		_ask_at = now + ASK_EVERY
		use.call(bed)


func _place(pieces: Pieces, now: float) -> void:
	var piece: StringName = PLAN[_step][0]
	if _target == null:
		_target = target(pieces, _step)
	var at: Variant = _target
	var there := standing(pieces, piece, at) if at is Transform3D else 0
	# The beam comes down once it stands; anything else stands and is done.
	if there > 0 and piece == &"beam_wood":
		unbuild.call(there)
	if there > 0 or _tries >= TRIES:
		_step += 1
		_tries = 0
		_target = null
		return
	_ask_at = now + ASK_EVERY
	_tries += 1
	if at is Transform3D:
		build.call(piece, at)
