class_name SimPlayer
extends CharacterBody3D
## A player's body, movement and combat rules (PLAN §4.2, §4.5). netfox runs _rollback_tick on
## the server for every player and on the owning client for prediction and rollback
## (networked()). Movement happens in the plane of the current up vector, which follows gravity,
## so the same code walks on flat ground and around planetoids.
##
## Combat is a small state machine on `action`, counted in ticks (`action_time`) so it rolls
## back exactly. Enemy swings are checked here, in the defender's tick (_defend): when a dodge
## input arrives late, the server resimulates this player and the dodge still counts.

## Append only (a u8 on the wire). JUMP_ATTACK, CHARGE and SKILL are M48's moves; ATTACK,
## JUMP_ATTACK and SKILL swing `attack` (swinging()).
enum Action {
	NONE, ATTACK, ROLL, BLOCK, STAGGER, DEAD, DRAW, SHOOT, JUMP_ATTACK, CHARGE, SKILL, DRINK
}
## The weapon set in use (M47): SWORD is set 1 (main and off hand), CROSSBOW set 2 (the ranged
## cell, which holds any weapon). The names stay from M3, when the sets were those two weapons.
enum Weapon { SWORD, CROSSBOW }
## What a press waits for in the input buffer.
enum Queued { NOTHING, LIGHT, HEAVY, ROLL, SKILL, DRINK }

const HEIGHT := 1.8
const RADIUS := 0.4
## Collision layers: 1 world, 2 players. Players do not block each other, so the client's
## prediction needs no other players in its physics world.
const LAYER_WORLD := 1
const LAYER_PLAYERS := 2
## Enemies block players but not bolt and aim rays (those test enemies geometrically).
const LAYER_ENEMIES := 4

const GROUP := &"players"
## Bolts in flight per player: fixed slots, so they roll back with the player's state.
const MAX_BOLTS := 4
## The part of a roll (fraction of roll_time) in which the body travels. The Roll clip plants
## its feet there (PlayerView.ROLL_CLIP_TRAVEL). After it, without a direction held, the body
## brakes and stays put while the model stands up (any speed would show as gliding); with one
## held it walks on, and the view shows the walk instead of the stand-up.
const ROLL_TRAVEL := 0.7
## Braking after the travel, m/s²: stops what speed is left within two ticks.
const ROLL_BRAKE := 60.0
## The last part of the travel (fraction of it) eases from the roll speed to what comes next:
## walking along the held direction, or ROLL_END of the roll speed before the stop.
const ROLL_SLOW := 0.5
const ROLL_END := 0.25
## Highest ledge (stair riser) a grounded body walks up without jumping, in metres. The capsule's
## round bottom alone slides up only a few centimetres.
const STEP_HEIGHT := 0.45
## The rolled back state. transform covers position and orientation. netfox synchronizes it as
## SYNCED: transform and velocity as they are, the rest packed in groups (Wire.pack), one
## property each, because netfox's cost grows with the number of synced properties.
const STATE := [
	"transform",
	"velocity",
	"up",
	"ref_forward",
	"facing",
	"grounded",
	"crouched",
	"health",
	"stamina",
	"stamina_wait",
	"action",
	"action_time",
	"action_length",
	"action_dir",
	"attack",
	"swing_hits",
	"queued",
	"queued_age",
	"last_buttons",
	"invulnerable",
	"respawns",
	"weapon",
	"charge",
	"bolt_pos",
	"bolt_vel",
	"bolt_life",
	"bolt_damage",
	"main_hand",
	"off_hand",
	"ranged",
	"armor",
	"burden",
	"roll_burden",
	"guard_left",
	"skill_cooldown",
	"bolt_hits",
	"bolt_pierce",
	"status_meter",
	"status_left",
	"flask_charges",
	"flask_max",
]
const MOTION := ["up", "ref_forward", "facing", "grounded", "crouched", "action_dir"]
const COMBAT := [
	"health",
	"stamina",
	"stamina_wait",
	"action",
	"action_time",
	"action_length",
	"attack",
	"swing_hits",
	"queued",
	"queued_age",
	"last_buttons",
	"invulnerable",
	"respawns",
	"weapon",
	"charge",
	"main_hand",
	"off_hand",
	"ranged",
	"armor",
	"burden",
	"roll_burden",
	"guard_left",
	"skill_cooldown",
	"status_meter",
	"status_left",
	"flask_charges",
	"flask_max",
]
## A player bolt's types when the crossbow has none of its own.
const BOLT_SHARES: Dictionary[int, float] = {Combat.DamageType.PIERCE: 1.0}
## The worn gear combat reads (Loadout): set only by the server (Inventories), as part of COMBAT.
const GEAR := ["main_hand", "off_hand", "ranged", "armor", "burden", "flask_max"]
const BOLTS := ["bolt_pos", "bolt_vel", "bolt_life", "bolt_damage", "bolt_hits", "bolt_pierce"]
const SYNCED := ["transform", "velocity", "net_motion", "net_combat", "net_bolts"]

var peer_id := 0
var player_name := ""
## The player body picked in the menu (0 to 3, -1 = by peer id). Set before the node enters the
## tree on every peer (spawner data); not rolled back.
var body := -1
## The owning player's input; null until networked() (tests call step directly).
var controls: PlayerControls
## Turns toward -gravity over Tuning.up_turn_time.
var up := Vector3.UP
## The direction input yaw is measured from: a tangent vector carried along when up turns, so
## the camera keeps its heading while walking over a curved surface.
var ref_forward := Vector3.FORWARD
## Where the body looks (tangent), turns toward the walk direction.
var facing := Vector3.FORWARD
## Our own floor flag: CharacterBody3D's can't be restored from a server state.
var grounded := false
## M49: sneaking (Sneak.update): slower, no sprint, quieter to enemies (Mob.noise).
var crouched := false

var health := 100.0
var stamina := 100.0
## Ticks until stamina regenerates again.
var stamina_wait := 0
var action := Action.NONE
## Ticks since the action started, and how long it lasts where that is fixed (stagger).
var action_time := 0
var action_length := 0
## Roll direction (tangent).
var action_dir := Vector3.FORWARD
## Index into Combat.player_attacks() while attacking.
var attack := 0
## Bits of Enemy.index already hit by the current swing.
var swing_hits := 0
var queued := Queued.NOTHING
var queued_age := 0
## Buttons held last tick, to tell presses from holds.
var last_buttons := 0
## Ticks left in which enemy swings pass through (after being hit).
var invulnerable := 0
## Counts deaths and portal jumps, so views know to snap instead of interpolating.
var respawns := 0
var weapon := Weapon.SWORD
## How far the last bolt was drawn (0..1), for its look.
var charge := 0.0
var bolt_pos := PackedVector3Array()
var bolt_vel := PackedVector3Array()
## Ticks left in flight, 0 for a free slot.
var bolt_life := PackedInt32Array()
var bolt_damage := PackedFloat32Array()
## Bits of Enemy.index each bolt already hit, and how many more enemies it passes through
## (AttackDef.pierce) before the next one ends it.
var bolt_hits := PackedInt32Array()
var bolt_pierce := PackedInt32Array()
## Ticks left in which a heavy press is the guard counter (after a blocked hit).
var guard_left := 0
## Ticks until the weapon skill can be used again.
var skill_cooldown := 0
## Status buildup and the ticks each effect still runs (Status, M50).
var status_meter := Status.fresh()
var status_left := Status.fresh()
## M52 (Flask): charges left, and the worn flask's charges (server-set, GEAR).
var flask_charges := 3
var flask_max := 3
## Item indices (Items.IDS) of the worn main hand, off hand and crossbow, the armor total and
## the burden (Loadout). The starting kit until the server says otherwise.
var main_hand := 0
var off_hand := 0
var ranged := 0
var armor := 0
## What the worn gear does beyond the GEAR ints (M51: resist, attributes). Not synced and not
## rolled back: the server sets it after every step, the owning client from its inventory copy.
var stats := Stats.new()
## Loadout.Burden of the worn gear: set by the server like armor. Regen, delay and walking
## read it live.
var burden := 0
## The burden the roll in flight started with: everything about a roll reads this, so a gear
## swap in the middle cannot change it.
var roll_burden := 0

## The packed groups netfox synchronizes (SYNCED).
var net_motion: PackedByteArray:
	get:
		return Wire.pack(self, MOTION)
	set(value):
		Wire.unpack(self, MOTION, value)
var net_combat: PackedByteArray:
	get:
		return Wire.pack(self, COMBAT)
	set(value):
		Wire.unpack(self, COMBAT, value)
var net_bolts: PackedByteArray:
	get:
		return Wire.pack(self, BOLTS)
	set(value):
		Wire.unpack(self, BOLTS, value)


func _init() -> void:
	add_to_group(GROUP)
	main_hand = Items.index(&"sword")
	off_hand = Items.index(&"shield_wood")
	ranged = Items.index(&"crossbow")
	collision_layer = LAYER_PLAYERS
	collision_mask = LAYER_WORLD | LAYER_ENEMIES
	for i in MAX_BOLTS:
		bolt_pos.append(Vector3.ZERO)
		bolt_vel.append(Vector3.ZERO)
		bolt_life.append(0)
		bolt_damage.append(0.0)
		bolt_hits.append(0)
		bolt_pierce.append(0)
	# Long enough to follow a stair down; snapping never applies while moving up (jumps).
	floor_snap_length = STEP_HEIGHT
	floor_max_angle = deg_to_rad(50.0)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.height = HEIGHT
	capsule.radius = RADIUS
	shape.shape = capsule
	shape.position = Vector3(0.0, HEIGHT / 2.0, 0.0)
	add_child(shape)


## Makes this body a networked player: server-owned state, input owned by peer, rollback, and
## on clients interpolation between ticks. Call before adding it to the tree, on every peer.
func networked(owner_peer: int, interpolate: bool) -> void:
	peer_id = owner_peer
	name = "Player%d" % owner_peer
	set_multiplayer_authority(1)
	controls = PlayerControls.new()
	controls.name = "Controls"
	controls.set_multiplayer_authority(owner_peer)
	add_child(controls)
	var rollback := RollbackSynchronizer.new()
	rollback.name = "Rollback"
	rollback.root = self
	rollback.enable_input_broadcast = false
	for property: String in SYNCED:
		rollback.state_properties.append(":" + property)
	for property: String in PlayerControls.INPUT:
		rollback.input_properties.append("Controls:" + property)
	var schema := Wire.schema(SYNCED)
	schema.merge(Wire.schema(PlayerControls.INPUT, "Controls"))
	rollback.set_schema(schema)
	add_child(rollback)
	if interpolate:
		var interpolator := TickInterpolator.new()
		interpolator.name = "Interpolator"
		interpolator.root = self
		interpolator.properties.append(":transform")
		add_child(interpolator)


## Puts the body's feet at a point, standing along the local gravity and looking along forward.
func place(feet: Vector3, forward := Vector3.FORWARD) -> void:
	var gravity := Gravity.sample(feet)
	up = -gravity.normalized() if gravity.length_squared() > 0.000001 else Vector3.UP
	ref_forward = _tangent(forward, up)
	facing = ref_forward
	# Standing (a press right after a spawn is no jump attack); the next move corrects it.
	grounded = true
	global_transform = Transform3D(SimPlayer.frame(up, facing), feet)


func _rollback_tick(delta: float, tick: int, _is_fresh: bool) -> void:
	if EventLog.collect:
		EventLog.begin(self, tick)
	step(controls.move, controls.yaw, controls.buttons, delta, controls.pitch, controls.weapon)


## One tick of movement and combat from one input.
func step(
	move: Vector2, yaw: float, buttons: int, delta: float, pitch := 0.0, wanted_weapon := -1
) -> void:
	var t := Tuning.data()
	var gravity := Gravity.sample(global_position)
	var strength := gravity.length()
	if strength > 0.001:
		_turn_frame(-gravity / strength, minf(1.0, delta / t.up_turn_time))

	var pressed := buttons & ~last_buttons
	last_buttons = buttons
	var look_forward := ref_forward.rotated(up, yaw)
	var look_right := look_forward.cross(up)
	var wish := look_right * move.x + look_forward * move.y
	if wish.length_squared() > 1.0:
		wish = wish.normalized()
	_count_down(t)
	Status.tick_player(self, t)
	_buffer(pressed, t)
	if action == Action.NONE and wanted_weapon >= 0 and wanted_weapon != weapon:
		weapon = wanted_weapon as Weapon
		queued = Queued.NOTHING
	_advance_action(buttons, wish, look_forward, t, yaw, pitch)
	Sneak.update(self, pressed)
	var aiming := weapon_type().ranged and buttons & PlayerControls.Buttons.BLOCK != 0

	var horizontal_target := Vector3.ZERO
	var accel := t.ground_accel if grounded else t.air_accel
	match action:
		Action.NONE when aiming:
			horizontal_target = wish * t.aim_speed
			facing = look_forward
		Action.NONE:
			var sprinting := (
				buttons & PlayerControls.Buttons.SPRINT != 0
				and move.y > 0.3
				and stamina > 0.0
				and not crouched
			)
			if sprinting:
				_spend(t.sprint_stamina * delta, t)
			horizontal_target = (
				wish
				* Sneak.speed(self, t, sprinting)
				* move_scale_of(t, burden)
				* Status.walk_scale(self, t)
			)
		Action.DRINK:
			horizontal_target = wish * t.walk_speed * t.drink_move
		Action.DRAW, Action.SHOOT:
			horizontal_target = wish * t.aim_speed
			facing = look_forward
		Action.BLOCK, Action.CHARGE:
			horizontal_target = wish * t.block_speed
			facing = look_forward
		Action.JUMP_ATTACK:
			# Keeps the jump's forward speed in the air, stands still once landed.
			var def := Combat.player_attack(attack)
			if action_length == 0:
				var ahead := (velocity - up * velocity.dot(up)).dot(facing)
				horizontal_target = facing * maxf(def.lunge, ahead)
			else:
				accel = t.ground_accel
		Action.ATTACK, Action.SKILL:
			var def := Combat.player_attack(attack)
			horizontal_target = wish * t.walk_speed * weapon_type().swing_move
			if action_time < def.active_end_ticks():
				horizontal_target += facing * def.lunge
			accel = t.ground_accel
		Action.ROLL:
			# Travel, easing into what follows: walking on with a direction held, else a stop
			# while the model stands up.
			var walk_on := wish.length_squared() > 0.01
			var roll_speed := roll_speed_of(t, roll_burden)
			var after := (
				wish * t.walk_speed * move_scale_of(t, burden) * Status.walk_scale(self, t)
				if walk_on
				else action_dir * roll_speed * ROLL_END
			)
			var travel := roll_travel_ticks(t, roll_burden)
			if action_time < travel:
				var left := 1.0 - float(action_time) / travel
				var rolling := clampf(left / ROLL_SLOW, 0.0, 1.0)
				horizontal_target = after.lerp(action_dir * roll_speed, rolling)
				accel = 1000.0
			elif walk_on:
				horizontal_target = after
				accel = t.ground_accel
			else:
				accel = ROLL_BRAKE
	# A gravity well drags the body toward its center: walking out is slow, sprints and rolls
	# get away. Its pull turns into a drift speed (well_drag seconds of its acceleration).
	var pull := Gravity.pull(self, global_position)
	if pull != Vector3.ZERO and action != Action.DEAD:
		horizontal_target += (pull - up * pull.dot(up)) * t.well_drag

	var vertical := up * velocity.dot(up)
	var horizontal := velocity - vertical
	horizontal = horizontal.move_toward(horizontal_target, accel * delta)
	if grounded and action == Action.NONE and buttons & PlayerControls.Buttons.JUMP != 0:
		var pad := Layout.pad_at(global_position)
		vertical = up * (pad.speed if pad else t.jump_speed)
	vertical += gravity * delta

	velocity = horizontal + vertical
	up_direction = up
	# Set from the action each tick, not state: a `through` move passes enemies.
	collision_mask = LAYER_WORLD if _passing() else LAYER_WORLD | LAYER_ENEMIES
	var was_grounded := grounded
	var start := global_transform
	# move_and_slide assumes the physics delta, netfox ticks may differ (rollback caveats).
	velocity *= NetworkTime.physics_factor
	move_and_slide()
	velocity /= NetworkTime.physics_factor
	grounded = is_on_floor()
	# Probes with the speed the input wants: the slide has eaten the speed into the riser, and
	# the capsule's round bottom finds a floor on the edge only once it is ~0.1 m past it.
	var probe := (
		horizontal_target if horizontal_target.length() > horizontal.length() else horizontal
	)
	if was_grounded and vertical.dot(up) <= 0.0 and _step_up(start, probe * delta):
		velocity = horizontal
		grounded = true

	if action == Action.NONE and not aiming and wish.length_squared() > 0.01:
		facing = facing.slerp(wish.normalized(), minf(1.0, delta * t.turn_rate))
	facing = _tangent(facing, up)
	_orient()

	if action != Action.DEAD:
		_defend(t)
		_use_portal()
	if swinging():
		_strike(yaw, pitch, t)
	PlayerBolts.fly(self, delta, t)


## The scale of a Burden class in one of Tuning's scale arrays (never out of range).
static func _scale(scales: PackedFloat32Array, cls: int) -> float:
	return scales[clampi(cls, 0, scales.size() - 1)]


## Ticks of a roll of a Burden class.
static func roll_ticks(t: Tuning, cls := 0) -> int:
	return Combat.ticks(t.roll_time * _scale(t.roll_time_scale, cls))


## Ticks of a roll in which the body travels.
static func roll_travel_ticks(t: Tuning, cls := 0) -> int:
	return roundi(roll_ticks(t, cls) * ROLL_TRAVEL)


static func roll_speed_of(t: Tuning, cls: int) -> float:
	return t.roll_speed * _scale(t.roll_speed_scale, cls)


static func roll_stamina_of(t: Tuning, cls: int) -> float:
	return t.roll_stamina * _scale(t.roll_stamina_scale, cls)


## Multiplier on the seconds of the roll's invulnerable window.
static func iframe_scale_of(t: Tuning, cls: int) -> float:
	return _scale(t.roll_iframe_scale, cls)


## The first and last tick (action_time) of the roll's invulnerable window.
static func iframe_ticks(t: Tuning, cls: int) -> Vector2i:
	var scale := iframe_scale_of(t, cls)
	return Vector2i(
		Combat.ticks(t.roll_iframes_start * scale), Combat.ticks(t.roll_iframes_end * scale)
	)


## Ticks stamina waits after a spend.
static func delay_ticks(t: Tuning, cls: int) -> int:
	return Combat.ticks(t.stamina_delay * _scale(t.delay_scale, cls))


## Multiplier on walk and sprint speed.
static func move_scale_of(t: Tuning, cls: int) -> float:
	return _scale(t.move_scale, cls)


## The item index of the weapon set in use: the main hand for set 1, the ranged cell for set 2.
func active_item() -> int:
	return main_hand if weapon == Weapon.SWORD else ranged


## How the weapon in use fights (nothing worn swings like the sword).
func weapon_type() -> WeaponType:
	return Combat.weapon_type(active_item())


## Whether the off hand blocks: set 1 with a one-handed weapon.
func shielded() -> bool:
	return weapon == Weapon.SWORD and not weapon_type().two_handed


## The share of a hit a block stops: the off hand's with shielded(), else the weapon type's own.
func block_share() -> float:
	return Loadout.block_share(off_hand) if shielded() else weapon_type().block_share


## Ticks to a full draw of set 2's weapon (bows and crossbows are only ever worn there).
func draw_ticks() -> int:
	return Combat.ticks(Tuning.data().draw_time * Combat.weapon_type(ranged).draw_scale)


## In the roll's invulnerable window.
func dodging() -> bool:
	var window := iframe_ticks(Tuning.data(), roll_burden)
	return action == Action.ROLL and action_time >= window.x and action_time <= window.y


## Swinging `attack`: an attack, a jump attack or a skill.
func swinging() -> bool:
	return action == Action.ATTACK or action == Action.JUMP_ATTACK or action == Action.SKILL


## In the windup or active window of a `stance` skill: hits neither stagger nor push.
func in_stance() -> bool:
	return (
		action == Action.SKILL
		and Combat.player_attack(attack).stance
		and action_time < Combat.player_attack(attack).active_end_ticks()
	)


## In the windup or active window of a `through` move: the body passes enemies.
func _passing() -> bool:
	if not swinging():
		return false
	var def := Combat.player_attack(attack)
	return def.through and action_time < def.active_end_ticks()


func center() -> Vector3:
	return global_position + up * (HEIGHT / 2.0)


func _count_down(t: Tuning) -> void:
	action_time += 1
	invulnerable = maxi(0, invulnerable - 1)
	guard_left = maxi(0, guard_left - 1)
	skill_cooldown = maxi(0, skill_cooldown - 1)
	if stamina_wait > 0:
		stamina_wait -= 1
	elif (action != Action.BLOCK and action != Action.CHARGE) or stamina <= 0.0:
		var regen := t.stamina_regen * _scale(t.regen_scale, burden) * stats.regen
		regen *= Status.regen_scale(status_left, t)
		stamina = minf(max_stamina(), stamina + regen / Combat.TICKRATE)


func _spend(amount: float, t: Tuning) -> void:
	stamina = maxf(0.0, stamina - amount * stats.stamina_cost)
	stamina_wait = delay_ticks(t, burden)


func _buffer(pressed: int, t: Tuning) -> void:
	if pressed & PlayerControls.Buttons.ROLL and burden != Loadout.Burden.OVERLOADED:
		queued = Queued.ROLL
	elif pressed & PlayerControls.Buttons.ATTACK:
		queued = Queued.LIGHT
	elif pressed & PlayerControls.Buttons.HEAVY:
		queued = Queued.HEAVY
	elif pressed & PlayerControls.Buttons.SKILL:
		queued = Queued.SKILL
	elif pressed & PlayerControls.Buttons.DRINK:
		queued = Queued.DRINK
	else:
		queued_age += 1
		if queued_age > Combat.ticks(t.input_buffer):
			queued = Queued.NOTHING
		return
	queued_age = 0


## Ends finished actions and starts the buffered one when the current action allows it.
func _advance_action(
	buttons: int, wish: Vector3, look_forward: Vector3, t: Tuning, yaw: float, pitch: float
) -> void:
	if _keep_acting(buttons, look_forward, t, yaw, pitch):
		return
	# Free to act.
	if queued == Queued.ROLL and burden == Loadout.Burden.OVERLOADED:
		queued = Queued.NOTHING
	if queued == Queued.ROLL and stamina > 0.0:
		queued = Queued.NOTHING
		roll_burden = burden
		_spend(roll_stamina_of(t, burden) * stats.roll_cost, t)
		# Without a direction: where the camera looks (Valheim).
		action_dir = look_forward
		if wish.length_squared() > 0.01:
			action_dir = wish.normalized()
		facing = action_dir
		_set_action(Action.ROLL)
		if EventLog.server:
			EventLog.note("roll", {"peer": peer_id})
	elif queued == Queued.DRINK:
		Flask.start(self)
	elif queued == Queued.SKILL:
		queued = Queued.NOTHING
		var skill := weapon_type().skill
		if skill != &"" and skill_cooldown == 0 and stamina > 0.0:
			skill_cooldown = Combat.ticks(Combat.attack(skill).cooldown)
			_start_attack(Combat.player_attack_index(skill), look_forward, t, Action.SKILL)
	elif weapon_type().ranged:
		if queued == Queued.LIGHT and stamina > 0.0:
			queued = Queued.NOTHING
			_set_action(Action.DRAW)
		elif queued == Queued.HEAVY:
			queued = Queued.NOTHING
	elif (
		(queued == Queued.LIGHT or queued == Queued.HEAVY)
		and not grounded
		and weapon_type().jump != &""
	):
		if stamina > 0.0:
			var jump := Combat.player_attack_index(weapon_type().jump)
			_start_attack(jump, look_forward, t, Action.JUMP_ATTACK)
		queued = Queued.NOTHING
	elif queued == Queued.LIGHT and stamina > 0.0:
		_start_attack(Combat.player_attack_index(weapon_type().light), look_forward, t)
	elif queued == Queued.HEAVY and stamina > 0.0:
		var type := weapon_type()
		if guard_left > 0 and type.counter != &"":
			guard_left = 0
			_start_attack(Combat.player_attack_index(type.counter), look_forward, t)
		else:
			_start_attack(Combat.player_attack_index(type.heavy), look_forward, t)
	elif buttons & PlayerControls.Buttons.BLOCK and grounded:
		_set_action(Action.BLOCK)


## Runs the current action on: true while it goes on (or chained into the next swing or the
## shot), false once it ended and the player is free to start another.
##
## Rules of the M48 moves (every action has them, or the machine gets stuck states):
## - JUMP_ATTACK swings in the air (action_length 0) until it lands, then recovers for the
##   def's `landing` (action_length is set to its end); a roll cancels that recovery.
## - CHARGE: a heavy of a type with a charge_time still held Tuning.charge_tap into its windup
##   pauses there (action_time runs on) while held, up to WeaponType.charge_time, then goes on
##   from the paused windup with `charge` set to the share charged; a tap is the plain heavy.
##   A roll cancels it (the heavy's stamina is spent).
## - SKILL runs its def, then its `next` at once (no stamina, no cooldown); a roll cancels the
##   recovery of the last part.
## - DRINK (M52, Flask): the rules are Flask.start and Flask.keep.
## - A hit staggers every action but a `stance` window (in_stance), a block (_take_hit) and a
##   flinch under the armor's poise (Loadout.poise; a drink always); death ends every action.
func _keep_acting(buttons: int, look_forward: Vector3, t: Tuning, yaw: float, pitch: float) -> bool:
	var busy := true
	match action:
		Action.DEAD:
			if action_time >= Combat.ticks(t.death_time):
				_respawn(t)
		Action.STAGGER:
			busy = action_time < action_length
		Action.ROLL:
			busy = action_time < roll_ticks(t, roll_burden)
		Action.ATTACK:
			var def := Combat.player_attack(attack)
			var in_recover := action_time >= def.active_end_ticks()
			if action_time == Combat.ticks(t.charge_tap) and _charges(buttons, def):
				action = Action.CHARGE
			elif in_recover and queued == Queued.ROLL:
				busy = false
			elif in_recover and queued == Queued.LIGHT and def.next != &"":
				_start_attack(Combat.player_attack_index(def.next), look_forward, t)
			else:
				busy = action_time < def.total_ticks()
		Action.SKILL:
			var def := Combat.player_attack(attack)
			var in_recover := action_time >= def.active_end_ticks()
			if in_recover and def.next != &"":
				attack = Combat.player_attack_index(def.next)
				swing_hits = 0
				_set_action(Action.SKILL)
			elif in_recover and queued == Queued.ROLL:
				busy = false
			else:
				busy = action_time < def.total_ticks()
		Action.JUMP_ATTACK:
			var def := Combat.player_attack(attack)
			if action_length == 0 and grounded:
				action_length = (
					maxi(action_time, def.active_end_ticks()) + Combat.ticks(def.landing)
				)
			if action_length == 0:
				busy = true
			elif queued == Queued.ROLL and action_time >= def.active_end_ticks():
				busy = false
			else:
				busy = action_time < action_length
		Action.CHARGE:
			var full := Combat.ticks(weapon_type().charge_time)
			var tap := Combat.ticks(t.charge_tap)
			if queued == Queued.ROLL:
				busy = false
			elif buttons & PlayerControls.Buttons.HEAVY == 0 or action_time >= full:
				charge = clampf(float(action_time - tap) / maxi(1, full - tap), 0.0, 1.0)
				action = Action.ATTACK
				action_time = tap
		Action.DRAW:
			if queued == Queued.ROLL:
				busy = false
			elif buttons & PlayerControls.Buttons.ATTACK == 0:
				_shoot(yaw, pitch, t)
		Action.SHOOT:
			busy = action_time < Combat.ticks(t.shoot_recover)
		Action.BLOCK:
			busy = buttons & PlayerControls.Buttons.BLOCK != 0 and queued == Queued.NOTHING
		Action.DRINK:
			busy = Flask.keep(self, t)
		_:
			busy = false
	if not busy and action != Action.NONE:
		_set_action(Action.NONE)
	return busy


## Whether the swing is its type's charging heavy with the heavy button held (in the windup).
func _charges(buttons: int, def: AttackDef) -> bool:
	var type := weapon_type()
	return (
		type.charge_time > 0.0
		and buttons & PlayerControls.Buttons.HEAVY != 0
		and Combat.player_attacks()[attack] == type.heavy
		and action_time < def.windup_ticks()
	)


## Starts a swing (ATTACK, JUMP_ATTACK or SKILL), uncharged.
func _start_attack(index: int, look_forward: Vector3, t: Tuning, kind := Action.ATTACK) -> void:
	queued = Queued.NOTHING
	attack = index
	swing_hits = 0
	charge = 0.0
	_spend(Combat.player_attack(index).stamina, t)
	# Attacks go where the camera looks (Valheim), not where the body faced.
	facing = _tangent(look_forward, up)
	_set_action(kind)


func _set_action(next: Action, length := 0) -> void:
	action = next
	action_time = 0
	action_length = length


## Enemy swings landing on this player this tick: dodged, parried, blocked or taken.
func _defend(t: Tuning) -> void:
	if invulnerable > 0:
		return
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy.action == Enemy.Action.HIDDEN or not enemy.striking():
			continue
		var def := enemy.attack_def()
		var origin := enemy.strike_origin()
		if not Combat.in_arc(
			origin, enemy.facing, enemy.up, def.reach, def.arc_degrees, center(), RADIUS
		):
			continue
		if dodging():
			continue
		_take(enemy, def, t)
		return
	if not dodging():
		PlayerBolts.catch(self, t)


func _take(enemy: Enemy, def: AttackDef, t: Tuning) -> void:
	var health_before := health
	var blocking := action == Action.BLOCK
	_take_hit(enemy, def, t)
	if EventLog.server:
		EventLog.enemy_hit(self, enemy, def, health_before, blocking)


func _take_hit(enemy: Enemy, def: AttackDef, t: Tuning) -> void:
	invulnerable = Combat.ticks(t.hurt_invulnerable)
	# Share of the attack's knockback: a block stops most of it, a guard break none.
	var push := 1.0 if action != Action.BLOCK else t.block_knockback
	if in_stance():
		push = 0.0
	# Order (M46): type, then armor, then the block.
	var parts := Loadout.split(def.damage * Status.taken_scale(status_left, t), def.shares())
	if action == Action.BLOCK:
		var window := Combat.ticks(weapon_type().parry_window * stats.parry_window)
		if def.parryable and action_time <= window:
			var long := stats.has(&"parry_stagger_long")
			enemy.parry(Combat.ticks(t.parry_stagger_extra) if long else 0)
			_mutate(enemy)
			return
		Status.hit_player(self, def.buildup, 1.0 - block_share())
		var damage := Loadout.damage_taken(parts, armor, stats.resist)
		var blocked := damage * block_share()
		health -= damage - blocked
		stamina -= blocked * t.block_stamina
		stamina_wait = delay_ticks(t, burden)
		if stamina < 0.0:
			# Guard break: the rest of the hit goes through and the guard drops.
			health -= -stamina / t.block_stamina
			stamina = 0.0
			push = 1.0
			_set_action(Action.STAGGER, Combat.ticks(t.guard_break_time))
		else:
			guard_left = Combat.ticks(t.counter_window)
	else:
		Status.hit_player(self, def.buildup)
		health -= Loadout.damage_taken(parts, armor, stats.resist)
		# M49: a flinch under the armor's poise does not stagger.
		if action == Action.DRINK or (not in_stance() and def.flinch >= Loadout.poise(armor, t)):
			_set_action(Action.STAGGER, Combat.ticks(t.hurt_time))
	velocity += _tangent(global_position - enemy.global_position, up) * def.knockback * push
	if health <= 0.0:
		health = 0.0
		_set_action(Action.DEAD)


## The current swing's hits: each enemy at most once per swing, in its area `offset` ahead; a
## shot (`bolts`) fires on its first active tick instead. What a hit does: PlayerHits.melee.
func _strike(yaw: float, pitch: float, t: Tuning) -> void:
	var def := Combat.player_attack(attack)
	if action_time <= def.windup_ticks() or action_time > def.active_end_ticks():
		return
	if def.bolts > 0:
		if action_time == def.windup_ticks() + 1:
			PlayerBolts.fire(self, def, yaw, pitch, t)
		return
	if not def.melee():
		return
	var origin := center() + facing * def.offset
	for node in get_tree().get_nodes_in_group(Enemy.GROUP):
		var enemy := node as Enemy
		if enemy.action == Enemy.Action.HIDDEN:
			continue
		var bit := 1 << enemy.index
		if swing_hits & bit or not enemy.alive():
			continue
		if Combat.in_arc(
			origin, facing, up, def.reach, def.arc_degrees, enemy.center(), enemy.radius
		):
			swing_hits |= bit
			PlayerHits.melee(self, enemy, def)


## Releases the drawn bolt (PlayerBolts.shoot).
func _shoot(yaw: float, pitch: float, t: Tuning) -> void:
	PlayerBolts.shoot(self, yaw, pitch, t)


## Steps through a portal the player stands in (one with a flag only once it is set).
func _use_portal() -> void:
	var portal := Layout.portal_at(global_position)
	if portal == null or not portal.is_open(self):
		return
	velocity = Vector3.ZERO
	var arrival := Layout.arrival_point(portal, peer_id)
	_ensure_ground(arrival)
	place(arrival, portal.facing)
	respawns += 1
	queued = Queued.NOTHING
	_set_action(Action.NONE)


## A realm's ground must stand before a body does (no-op where it already does).
func _ensure_ground(point: Vector3) -> void:
	var chunks := get_tree().get_first_node_in_group(TerrainChunks.GROUP) as TerrainChunks
	if chunks:
		chunks.ensure_around(point)


## Max health with the worn gear (M51: Stats.health).
func max_health() -> float:
	return Tuning.data().max_health + stats.health


## Max stamina with gear and perks (M57: Stats.stamina).
func max_stamina() -> float:
	return Tuning.data().max_stamina + stats.stamina


## Under the last stand threshold (Stats.last_stand).
func _low() -> bool:
	return health < Tuning.data().last_stand_health * max_health()


## Life on hit (Stats.life_on_hit) heals a share of what a hit dealt.
func _leech(damage: float) -> void:
	if stats.life_on_hit > 0.0 and action != Action.DEAD:
		health = minf(max_health(), health + damage * stats.life_on_hit)


## Back at the first realm's arrival (dying sends players there).
func _respawn(_t: Tuning) -> void:
	health = max_health()
	stamina = max_stamina()
	Status.clear(status_meter, status_left)
	flask_charges = flask_max
	velocity = Vector3.ZERO
	# The shrine it last rested at (M52), else the arrival ring.
	var spawn := Shrines.respawn_point(self)
	_ensure_ground(spawn)
	place(spawn, Vector3.BACK)
	respawns += 1
	_set_action(Action.NONE)


## Tells netfox another node changed during rollback (outside rollback, e.g. tests, a no-op).
static func _mutate(target: Node) -> void:
	if NetworkRollback.is_rollback():
		NetworkRollback.mutate(target)


## Turns up by weight (0..1) of the way to target and carries ref_forward and facing along
## (parallel transport; the rotation comes from up_turn).
func _turn_frame(target: Vector3, weight: float) -> void:
	var turn := up_turn(up, target, weight, ref_forward)
	if turn == Quaternion.IDENTITY:
		return
	up = (turn * up).normalized()
	ref_forward = _tangent(turn * ref_forward, up)
	facing = _tangent(turn * facing, up)


## The rotation that turns up_vector by weight (0..1) of the way to target, identity when it
## is there already; apply it to every vector carried along (players and enemies). Axis-angle,
## because slerp and arc quaternions are undefined for opposite vectors, which happens when
## leaving the asteroid's underside; fallback is the axis then.
static func up_turn(
	up_vector: Vector3, target: Vector3, weight: float, fallback: Vector3
) -> Quaternion:
	var angle := up_vector.angle_to(target)
	if angle < 0.0001:
		return Quaternion.IDENTITY
	var axis := up_vector.cross(target)
	if axis.length_squared() < 0.000001:
		axis = fallback
	return Quaternion(axis.normalized(), angle * weight)


## Walks up a step the slide stopped at: from where the tick began, lifts by STEP_HEIGHT, moves
## the tick's horizontal motion, drops back onto a floor. Takes that only if it gets further
## than the slide did. Uses test_move only, so it replays the same in rollback.
func _step_up(start: Transform3D, motion: Vector3) -> bool:
	var wanted := motion.length()
	if wanted < 0.001:
		return false
	var slid := global_position - start.origin
	slid -= up * slid.dot(up)
	if slid.length() > wanted * 0.9:
		return false
	var hit := KinematicCollision3D.new()
	var at := start
	var lift := up * STEP_HEIGHT
	if test_move(at, lift, hit):
		lift = hit.get_travel()
	at.origin += lift
	var forward := motion
	if test_move(at, motion, hit):
		forward = hit.get_travel()
	at.origin += forward
	if not test_move(at, -lift - up * 0.05, hit):
		return false
	if hit.get_normal().dot(up) < cos(floor_max_angle):
		return false
	at.origin += hit.get_travel()
	var moved := at.origin - start.origin
	var rise := moved.dot(up)
	moved -= up * rise
	if rise < 0.02 or moved.length() <= slid.length() + 0.01:
		return false
	global_transform = at
	return true


func _orient() -> void:
	global_basis = SimPlayer.frame(up, facing)


## A basis with Y along up and -Z along forward.
static func frame(up_vector: Vector3, forward: Vector3) -> Basis:
	var z := -forward
	var x := up_vector.cross(z).normalized()
	return Basis(x, up_vector, x.cross(up_vector))


## v projected onto the plane of up_vector, normalized; any tangent if v is along up_vector.
static func _tangent(v: Vector3, up_vector: Vector3) -> Vector3:
	var t := v - up_vector * v.dot(up_vector)
	if t.length_squared() < 0.0001:
		t = up_vector.cross(Vector3.RIGHT)
		if t.length_squared() < 0.0001:
			t = up_vector.cross(Vector3.FORWARD)
	return t.normalized()
