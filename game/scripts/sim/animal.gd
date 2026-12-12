class_name Animal
extends CharacterBody3D
## One wild animal on the server (M76): not rolled back, not an enemy slot, made and freed by
## Animals when its herd wakes and sleeps. It walks on the world layer (chunks, scatter solids,
## the arrival's stones, built pieces) on a layer of its own that no other body's mask holds, so a
## predicted player never meets it: players and enemies mask world and enemies, and every query
## in the game names its mask (Combat.ray, the camera arm). Clients only see what Animals sends.

enum Mode { IDLE, WALK, GRAZE, FLEE, DEAD }

## Its own collision layer (SimPlayer: 1 world, 2 players, 4 enemies).
const LAYER := 8
## Radians per second it turns toward where it goes.
const TURN := 5.0
## A walk ends this close to its target (m).
const ARRIVE := 1.5
## Seconds a calm mode lasts, at least and at most (a walk gives up at WALK_LIMIT).
const MODE_TIME := Vector2(3.0, 9.0)
const WALK_LIMIT := 20.0
## Of the calm modes picked: grazing, then idling, the rest walks.
const GRAZE_SHARE := 0.45
const IDLE_SHARE := 0.2
## Meters ahead it looks for water too deep, and the turns it tries away from it (degrees).
const WATER_LOOK := 2.5
const WATER_TURNS: Array[float] = [60.0, -60.0, 120.0, -120.0]
## Seconds a dead one is still sent (the view's fall).
const DEATH_SHOW := 4.0

var def: AnimalDef
var herd: Herd
var field: Terrain.Field
## herd id * Herd.MAX_SIZE + member.
var id := 0
var health := 1.0
var mode := Mode.IDLE
var facing := Vector3.FORWARD
## Set by a hit until the next send (the view's flinch).
var hit := false
## Debug (Animals._debug_stage): stays where it is, in its mode.
var frozen := false
## Seconds left as a corpse.
var dead_left := 0.0
var _target := Vector3.ZERO
var _mode_left := 0.0
var _scared_from := Vector3.ZERO
var _scared_left := 0.0
var _hurt_left := 0.0
var _rng := RandomNumberGenerator.new()


func _init(of_herd: Herd, member: int, ground: Terrain.Field) -> void:
	herd = of_herd
	def = of_herd.def
	field = ground
	id = of_herd.id * Herd.MAX_SIZE + member
	name = "Animal%d" % id
	health = def.health
	collision_layer = LAYER
	collision_mask = SimPlayer.LAYER_WORLD
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.6
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = def.radius
	shape.shape = sphere
	shape.position = Vector3.UP * def.radius
	add_child(shape)
	_rng.seed = hash([of_herd.id, member])
	_mode_left = _rng.randf_range(0.0, MODE_TIME.y)


## Stands it at a direction on the ground, facing a random way (before it enters the tree).
func stand(direction: Vector3) -> void:
	var up := direction.normalized()
	facing = SimPlayer._tangent(Vector3(_rng.randf() - 0.5, 0.0, _rng.randf() - 0.5), up)
	transform = Transform3D(
		SimPlayer.frame(up, facing), herd.realm.center + field.surface(up) + up * 0.1
	)


func alive() -> bool:
	return mode != Mode.DEAD


## Its middle, what swings and bolts aim at.
func center() -> Vector3:
	return global_position + transform.basis.y * def.radius


## Runs from a point for calm_time (hurt: faster, Animals scares the herd too).
func scare(from: Vector3, hurt := false) -> void:
	if not alive():
		return
	_scared_from = from
	_scared_left = def.calm_time
	if hurt:
		_hurt_left = def.calm_time
	mode = Mode.FLEE


## Takes damage from a point; true when this killed it.
func take_hit(amount: float, from: Vector3) -> bool:
	if not alive():
		return false
	health -= amount
	hit = true
	if health > 0.0:
		scare(from, true)
		return false
	mode = Mode.DEAD
	dead_left = DEATH_SHOW
	velocity = Vector3.ZERO
	return true


## One step of dt seconds: decide, turn, move. `loaded`: its chunk has collision (else it waits).
func step(dt: float, players: Array[Node], loaded: bool) -> void:
	if not alive():
		dead_left -= dt
		return
	if not loaded or frozen:
		return
	var up := (global_position - herd.realm.center).normalized()
	_think(dt, players)
	var want := Vector3.ZERO
	if mode == Mode.WALK or mode == Mode.FLEE:
		var goal := _away_from_water(_goal(up), up)
		facing = _turn(SimPlayer._tangent(facing, up), goal, up, TURN * dt)
		want = facing * speed_now()
	else:
		facing = SimPlayer._tangent(facing, up)
	velocity = want + up * velocity.dot(up) + Gravity.sample(global_position) * dt
	up_direction = up
	transform.basis = SimPlayer.frame(up, facing)
	# move_and_slide moves one physics frame: scale the velocity to the whole step.
	var scale := dt * Engine.physics_ticks_per_second
	velocity *= scale
	move_and_slide()
	velocity /= scale
	if is_on_floor():
		velocity -= up * minf(velocity.dot(up), 0.0)


func speed_now() -> float:
	if mode == Mode.FLEE:
		return def.run_speed * (def.hit_speed if _hurt_left > 0.0 else 1.0)
	return def.speed if mode == Mode.WALK else 0.0


func _think(dt: float, players: Array[Node]) -> void:
	_scared_left -= dt
	_hurt_left -= dt
	var threat := _threat(players)
	if threat != null:
		scare(threat.global_position)
	if _scared_left > 0.0:
		mode = Mode.FLEE
		return
	_mode_left -= dt
	if mode == Mode.WALK and global_position.distance_to(_target) < ARRIVE:
		_mode_left = 0.0
	if mode == Mode.FLEE or _mode_left <= 0.0:
		_pick()


## The nearest standing player close enough to scare it (a crouched one at half the radius).
func _threat(players: Array[Node]) -> SimPlayer:
	var best: SimPlayer = null
	var best_distance := INF
	for node in players:
		var player := node as SimPlayer
		if player == null or Downed.fallen(player):
			continue
		var reach := def.flee_radius * (0.5 if player.crouched else 1.0)
		var distance := player.global_position.distance_to(global_position)
		if distance < reach and distance < best_distance:
			best = player
			best_distance = distance
	return best


## A new calm mode: graze, idle, or walk to a spot within roam of the herd's center.
func _pick() -> void:
	var roll := _rng.randf()
	_mode_left = _rng.randf_range(MODE_TIME.x, MODE_TIME.y)
	if roll < GRAZE_SHARE:
		mode = Mode.GRAZE
		return
	if roll >= GRAZE_SHARE + IDLE_SHARE:
		var east := herd.direction.cross(
			Vector3.UP if absf(herd.direction.y) < 0.9 else Vector3.RIGHT
		)
		east = east.normalized()
		var north := herd.direction.cross(east)
		var angle := _rng.randf() * TAU
		var meters := sqrt(_rng.randf()) * def.roam
		var toward := (
			(herd.direction * herd.realm.radius + (east * cos(angle) + north * sin(angle)) * meters)
			. normalized()
		)
		if field.water_depth(toward) <= _depth():
			mode = Mode.WALK
			_target = herd.realm.center + field.surface(toward)
			_mode_left = WALK_LIMIT
			return
	mode = Mode.IDLE


func _goal(up: Vector3) -> Vector3:
	if mode == Mode.FLEE:
		return SimPlayer._tangent(global_position - _scared_from, up)
	return SimPlayer._tangent(_target - global_position, up)


## The goal, or the first of WATER_TURNS whose ground WATER_LOOK ahead is shallow enough.
func _away_from_water(goal: Vector3, up: Vector3) -> Vector3:
	for turn: float in [0.0] + WATER_TURNS:
		var way := goal.rotated(up, deg_to_rad(turn))
		var ahead := (global_position + way * WATER_LOOK - herd.realm.center).normalized()
		if field.water_depth(ahead) <= _depth():
			return way
	return goal


func _depth() -> float:
	return 0.0 if herd.realm.slag else def.max_depth


static func _turn(from: Vector3, to: Vector3, up: Vector3, most: float) -> Vector3:
	var angle := from.signed_angle_to(to, up)
	return from.rotated(up, clampf(angle, -most, most)).normalized()


## The tangent frame headings are measured in (the same on every peer for the same up).
static func heading_basis(up: Vector3) -> Array[Vector3]:
	var east := up.cross(Vector3.UP if absf(up.y) < 0.9 else Vector3.RIGHT).normalized()
	return [east, up.cross(east)]


## A facing as one byte around up.
static func heading_of(dir: Vector3, up: Vector3) -> int:
	var frame := heading_basis(up)
	var angle := atan2(dir.dot(frame[1]), dir.dot(frame[0]))
	return posmod(roundi(angle / TAU * 256.0), 256)


static func facing_of(heading: int, up: Vector3) -> Vector3:
	var frame := heading_basis(up)
	var angle := heading * TAU / 256.0
	return (frame[0] * cos(angle) + frame[1] * sin(angle)).normalized()
