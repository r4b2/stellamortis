class_name PlayerView
extends Node3D
## A player's look (PLAN §4.5, §3.2): a ranger (Gear.ranger) with sword and round shield or the
## crossbow, posed from the player's rolled back state every frame,
## with its bolts, a hit flash and, for others, a name.

## Per second, how fast the model turns to the body's facing (exponential). The sim snaps the
## facing when an attack or roll starts; turning the model over a few frames keeps that from
## looking like a jump.
const TURN_FOLLOW := 25.0
## Ground speed (m/s) at which UAL's Walk clip plays at its own pace.
const WALK_CLIP_SPEED := 1.8
## Where in UAL1's Roll clip the feet plant (its root motion twin Roll_RM stops moving there);
## the rest of the clip stands up in place. tests/character_model_test.gd checks the number.
const ROLL_CLIP_TRAVEL := 0.6
## M56: where in Death01 a downed body stops falling (slumped, propped on an arm).
const DOWNED_HOLD := 0.35
## M73: UAL's sit is on a chair; on the ground the model sinks by the seat's height while it plays.
const SIT_CLIP := &"Sitting_Idle"
const SIT_DROP := 0.45
## M73: in water deeper than this (m, Mire.wade_depth) a player wades: the walk clip at its own
## pace instead of a slowed jog, and a splash every WADE_STRIDE meters instead of every STRIDE.
const WADE_WALK := 0.2
const STRIDE := 1.7
const WADE_STRIDE := 0.9
## M74 slam: where in the jump attacks' overhead clip (Sword_Regular_B) the sword is highest; the
## clip plays to here over the windup, holds through the fall and swings down after the landing.
const SLAM_RAISE := 0.1
## Camera shake (CameraRig trauma) of the own slam's landing, hit or miss.
const SLAM_SHAKE := 0.35

var player: SimPlayer
var _model: CharacterModel
var _last_health := -1.0
## Hit stop: seconds left of the held pose; swing_hits bits already counted.
var _hold := 0.0
var _counted_hits := 0
var _turned := Quaternion.IDENTITY
var _respawns := -1
## Sounds: the state last frame, and distance walked since the last footstep.
var _heard_action := -1
var _heard_time := 0
var _heard_attack := -1
var _heard_weapon := -1
var _heard_respawns := -1
var _heard_rise := 0.0
var _stride := 0.0
## The worn main hand, off hand and set 2 item indices and the set in use the props were built
## for.
var _worn := Vector4i(-1, -1, -1, -1)
var _last_feet := Vector3.ZERO
## The emote shown (index into Party.EMOTES, 0 none) and for how long.
var _emote := 0
var _emote_time := 0.0
## M74: the weapons hang away because of the key (Net.sheathed); an emote with `stows` does it
## too, while it plays. `_away` is what the props show now.
var _stowed := false
var _away := false
var _status := StatusView.new(false)
## M74: the current jump attack's landing was shown (_slam).
var _slam_shown := false


func _init(of: SimPlayer, show_name: bool) -> void:
	player = of
	name = "View"
	_model = (
		Gear
		. ranger(
			player.peer_id,
			{
				"sword": ["RightHand", Node3D.new()],
				"shield": ["LeftLowerArm", Node3D.new()],
				"crossbow": ["RightHand", Node3D.new()],
				# The second blade of a pair of daggers (M47).
				"left": ["LeftHand", Node3D.new()],
			},
			player.body
		)
	)
	add_child(_model)
	add_child(_status)
	add_child(BoltsView.new(player))
	add_child(ThrowsView.new(player))
	if show_name:
		var label := Label3D.new()
		label.text = player.player_name
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.position.y = SimPlayer.HEIGHT + 0.45
		label.font_size = 48
		label.pixel_size = 0.005
		label.outline_size = 12
		add_child(label)


func _process(delta: float) -> void:
	visible = Arena.shows(player.global_position)
	_turn(delta)
	var shown := visible and player.action != SimPlayer.Action.DEAD
	var tint := _status.show_state(player.status_meter, player.status_left, delta, shown)
	if tint.a > 0.0:
		_model.flash(tint, 0.3)
	if _status.ticked:
		# Burn and poison ticks are no hits: no flash, hurt sound or hit stop.
		_last_health = player.health
	if _last_health >= 0.0 and player.health < _last_health:
		_model.flash(Color(1, 0.15, 0.1, 0.35), 0.15)
		var blocked := player.action == SimPlayer.Action.BLOCK
		Sounds.play(self, &"block" if blocked else &"hurt")
		_taken(_last_health - player.health, blocked)
	_last_health = player.health
	_dealt()
	_slam()
	_sounds(delta)
	_sync_gear()
	_emote_time += delta
	if _emote != 0 and not Party.player_holds(player):
		_emote = 0
	# Set 1 is the main and off hand, set 2 the ranged cell's weapon, whatever its type.
	var second := player.weapon == SimPlayer.Weapon.CROSSBOW
	_model.show_prop("sword", not second)
	_model.show_prop("shield", not second)
	_model.show_prop("crossbow", second)
	_sheathe()
	if _hold > 0.0:
		_hold -= delta
	else:
		_pose()


## Net.leveled (bound to the world): the leveled player's body glows, if it is in view.
static func glow(peer_id: int, _level: int, world: World) -> void:
	var body := world.player(peer_id)
	if body != null and body.has_node("View"):
		(body.get_node("View") as PlayerView).level_up()


## A new level (M57, Net.leveled): a gold flash, embers rising and the chime.
func level_up() -> void:
	_model.flash(Color(1.0, 0.78, 0.35, 0.55), 1.2)
	HitEffects.burst(self, player.global_position + player.up, player.up, HitEffects.Kind.EMBERS)
	Sounds.play(self, &"level_up")


## M74: the weapons hang away (Net.sheathed) or are in hand; any attack draws them at once.
func stow(on: bool) -> void:
	_stowed = on


func stowed() -> bool:
	return _stowed


## Moves the held props between the hands and the back and hips (CharacterModel.stow, Sheath.pose)
## when the state changes, with a sound. Look only: nothing here reaches the sim.
func _sheathe() -> void:
	if Sheath.draws(player.action):
		_stowed = false
	var away := player.action != SimPlayer.Action.DEAD and (_stowed or Sheath.emote_stows(_emote))
	var long := Sheath.long(Combat.weapon_type(player.main_hand))
	for prop: String in ["sword", "shield", "crossbow", "left"]:
		if not away:
			_model.unstow(prop)
			continue
		var pose := Sheath.pose(prop, long)
		_model.stow(prop, pose[0], pose[1])
	if away != _away and visible and _heard_respawns >= 0:
		Sounds.play(self, &"load" if away else &"draw_sword", -6.0)
	_away = away


## Rebuilds the held props whenever a worn item changes (the indices are rolled back state, so
## this runs on every change, not once).
func _sync_gear() -> void:
	var now := Vector4i(player.main_hand, player.off_hand, player.ranged, player.weapon)
	if now == _worn:
		return
	_worn = now
	_model.set_prop("sword", _gear_of(now.x))
	_model.set_prop("shield", _gear_of(now.y))
	_model.set_prop("crossbow", _gear_of(now.z))
	var pair := player.weapon_type() == Combat.weapon_type_by_id(&"daggers")
	_model.set_prop("left", _gear_of(player.active_item()) if pair else null)


static func _gear_of(item_index: int) -> Node3D:
	var def := Items.def(item_index)
	return Gear.of_item(def) if def != null and def.look != &"" else null


## A hit on this player, seen in the health (a respawn refills it and never counts): hold the
## pose, kick the camera if it is ours, throw blood, or splinters and sparks off the shield.
func _taken(lost: float, blocked: bool) -> void:
	_hold = HitEffects.stop_time(lost)
	_model.freeze()
	_model.punch(0.02, 0.12)
	if _local():
		CameraRig.shake(HitEffects.shake_strength(lost * (4.0 if blocked else 1.0)))
	if not visible:
		return
	var flat := player.velocity - player.up * player.velocity.dot(player.up)
	var away := flat.normalized() if flat.length() > 0.5 else player.up
	var at := player.global_position + player.up * SimPlayer.HEIGHT * 0.6
	if blocked:
		HitEffects.burst(self, at, away + player.up * 0.4, HitEffects.Kind.WOOD)
		HitEffects.burst(self, at, away + player.up * 0.4, HitEffects.Kind.SPARKS)
	else:
		HitEffects.burst(self, at, away + player.up * 0.4, HitEffects.Kind.BLOOD)


## A swing of this player landing, seen as a new bit in swing_hits (cleared when the next swing
## starts, so the bits are compared to what was counted): hold the pose and kick the camera.
func _dealt() -> void:
	var fresh := player.swing_hits & ~_counted_hits
	_counted_hits = player.swing_hits
	if fresh == 0 or not player.swinging():
		return
	var damage := Combat.player_attack(player.attack).damage
	_hold = maxf(_hold, HitEffects.stop_time(damage))
	_model.freeze()
	if _local():
		CameraRig.shake(HitEffects.shake_strength(damage))


func _local() -> bool:
	return player.peer_id == multiplayer.get_unique_id()


## The model's rotation follows the body's with a short lag (global, so the body's own turn
## is what gets smoothed); a respawn snaps it.
func _turn(delta: float) -> void:
	var body := player.global_basis.get_rotation_quaternion()
	if _respawns != player.respawns:
		_respawns = player.respawns
		_turned = body
	_turned = _turned.slerp(body, 1.0 - exp(-TURN_FOLLOW * delta)).normalized()
	_model.quaternion = body.inverse() * _turned


## Sounds for what changed since last frame: swings when the blade moves, rolls, shield up, the
## crossbow, weapon switches, death, portals and respawns, pad launches, footsteps.
func _sounds(delta: float) -> void:
	var action := player.action
	var time := player.action_time
	var fresh := (
		action != _heard_action
		or time < _heard_time
		or (player.swinging() and player.attack != _heard_attack)
	)
	var a := SimPlayer.Action
	# A slam's swoosh comes with its landing (_slam).
	if player.swinging() and action != a.JUMP_ATTACK:
		var def := Combat.player_attack(player.attack)
		var windup := def.windup_ticks()
		if (fresh and time >= windup) or (not fresh and _heard_time < windup and time >= windup):
			var heavy := Combat.player_attacks()[player.attack] == player.weapon_type().heavy
			if def.bolts > 0:
				Sounds.play(self, &"twang")
			elif def.melee():
				Sounds.play(self, &"swing_heavy" if heavy or player.charge > 0.0 else &"swing")
			if action == a.SKILL:
				Sounds.play(self, &"skill", -3.0)
	elif fresh:
		match action:
			a.ROLL:
				Sounds.play(self, &"cloth", 2.0)
			a.BLOCK, a.CHARGE:
				Sounds.play(self, &"cloth", -6.0)
			a.DRAW:
				Sounds.play(self, &"draw_bow")
			a.SHOOT:
				Sounds.play(self, &"twang")
			a.DEAD, a.DOWNED:
				Sounds.play(self, &"fall")
	if _heard_weapon >= 0 and player.weapon != _heard_weapon:
		var blade := not player.weapon_type().ranged
		Sounds.play(self, &"draw_sword" if blade else &"load", -4.0)
	if _heard_respawns >= 0 and player.respawns != _heard_respawns:
		Sounds.play(self, &"travel")
	var rise := player.velocity.dot(player.up)
	if rise > 9.0 and _heard_rise < 4.0:
		Sounds.play(self, &"whoom")
	_footsteps(delta)
	_heard_action = action
	_heard_time = time
	_heard_attack = player.attack
	_heard_weapon = player.weapon
	_heard_respawns = player.respawns
	_heard_rise = rise


## A step every stride walked on the ground, by what is underfoot (AmbientEffects.footing, M45):
## grass, earth (softer), stone, or a splash in water with a puff of spray or dust.
func _footsteps(_delta: float) -> void:
	var feet := player.global_position
	var moved := feet.distance_to(_last_feet)
	_last_feet = feet
	var walking := player.action == SimPlayer.Action.NONE or player.action == SimPlayer.Action.BLOCK
	if not player.grounded or not walking or moved > 2.0:
		return
	_stride += moved
	if _stride < (WADE_STRIDE if Mire.wade_depth(feet) > 0.0 else STRIDE):
		return
	_stride = 0.0
	# M49: crouched steps are quieter (as enemies hear them, Mob.noise).
	var hush := -8.0 if player.crouched else 0.0
	var realm := Layout.realm_at(feet)
	if realm == null:
		Sounds.play(self, &"step_stone", -8.0 + hush)
		return
	match AmbientEffects.footing(realm, Layout.current_seed(), feet):
		AmbientEffects.Ground.WATER:
			Sounds.play(self, &"splash", -6.0 + hush)
			AmbientEffects.puff(self, feet, player.up, AmbientEffects.Puff.SPLASH)
		AmbientEffects.Ground.STONE:
			Sounds.play(self, &"step_stone", -9.0 + hush)
		AmbientEffects.Ground.EARTH:
			Sounds.play(self, &"step_grass", -8.0 + hush, 0.85)
			AmbientEffects.puff(self, feet, player.up, AmbientEffects.Puff.DUST)
		_:
			Sounds.play(self, &"step_grass", -8.0 + hush)


func _pose() -> void:
	_model.position = Vector3.ZERO
	var t := Tuning.data()
	var time := player.action_time + NetworkTime.tick_factor
	match player.action:
		SimPlayer.Action.ATTACK, SimPlayer.Action.SKILL:
			var def := Combat.player_attack(player.attack)
			_model.play_timed(def.animation, time / def.total_ticks(), def.total_ticks() / 30.0)
		SimPlayer.Action.JUMP_ATTACK:
			_jump_attack(time)
		SimPlayer.Action.CHARGE:
			# The heavy's windup held where the charge paused it (SimPlayer CHARGE).
			var def := Combat.player_attack(player.attack)
			var held := Combat.ticks(t.charge_tap) / float(def.total_ticks())
			_model.play_timed(def.animation, held, def.total_ticks() / 30.0)
		SimPlayer.Action.ROLL:
			# The clip travels for ROLL_CLIP_TRAVEL of its length and then stands up in place;
			# the body travels for SimPlayer.ROLL_TRAVEL of the roll. Each part of the clip is
			# stretched over its part of the roll, so the feet plant when the body stops.
			var roll_time := t.roll_time * t.roll_time_scale[player.roll_burden]
			var progress := time / SimPlayer.roll_ticks(t, player.roll_burden)
			var travel := SimPlayer.ROLL_TRAVEL
			if progress < travel:
				_model.play_timed(
					&"Roll",
					progress / travel * ROLL_CLIP_TRAVEL,
					roll_time * travel / ROLL_CLIP_TRAVEL
				)
			elif _ground_speed() > 0.4:
				# Walking on out of the roll: straight into the walk, no stand-up.
				_locomotion(t)
			else:
				_model.play_timed(
					&"Roll",
					(
						ROLL_CLIP_TRAVEL
						+ (progress - travel) / (1.0 - travel) * (1.0 - ROLL_CLIP_TRAVEL)
					),
					roll_time * (1.0 - travel) / (1.0 - ROLL_CLIP_TRAVEL)
				)
		SimPlayer.Action.BLOCK:
			var type := player.weapon_type()
			if player.shielded() and player.off_hand != 0:
				_guarded(&"Idle_Shield", &"Walk_Shield")
			elif type.block_hold < 0.0:
				_guarded(type.block_clip, StringName("Walk_" + type.block_clip))
			else:
				var held := StringName("Hold_" + type.block_clip)
				_model.mix(held, type.idle_clip, type.block_clip, type.block_hold)
				var walking := StringName("Walk_" + held)
				_model.mix(walking, &"Walk", type.block_clip, type.block_hold)
				_guarded(held, walking)
		SimPlayer.Action.DRAW:
			_guarded(&"Pistol_Aim_Neutral", &"Walk_Aim")
		SimPlayer.Action.SHOOT:
			var ticks := Combat.ticks(t.shoot_recover)
			_model.play_timed(&"Pistol_Shoot", time / ticks * 0.6, t.shoot_recover / 0.6)
		SimPlayer.Action.THROW:
			var throw_time := Tuning.data().throw_time
			_model.play_timed(&"OverhandThrow", time / Combat.ticks(throw_time), throw_time)
		SimPlayer.Action.STAGGER:
			var length := maxi(player.action_length, 1)
			_model.play_timed(&"Hit_Chest", time / length, length / 30.0)
		SimPlayer.Action.DEAD:
			_model.play_timed(&"Death01", time / 36.0, 1.2)
		SimPlayer.Action.DOWNED:
			# M56: the death fall held on the knees, a low hunched crawl when moving (UAL has
			# no crawl clip).
			var crawl := t.walk_speed * t.downed_move
			if _ground_speed() < 0.2:
				_model.play_timed(&"Death01", minf(time / 36.0, DOWNED_HOLD), 1.2)
			else:
				_model.loop(&"Crouch_Fwd", _ground_speed() / crawl * 0.5)
		_:
			_locomotion(t)


## A jump attack (M74, a slam): the overhead clip up to SLAM_RAISE over the windup, held there
## through the fall, then the blow over the landing recovery (action_length is its end once
## landed).
func _jump_attack(time: float) -> void:
	var def := Combat.player_attack(player.attack)
	if player.action_length == 0:
		var windup := maxi(def.windup_ticks(), 1)
		var raised := time >= windup
		var length := 1000.0 if raised else windup / 30.0 / SLAM_RAISE
		_model.play_timed(def.animation, minf(time / windup, 1.0) * SLAM_RAISE, length)
		return
	var landing := maxi(Combat.ticks(def.landing), 1)
	var since := clampf((time - (player.action_length - landing)) / landing, 0.0, 1.0)
	_model.play_timed(
		def.animation, lerpf(SLAM_RAISE, 1.0, since), landing / 30.0 / (1.0 - SLAM_RAISE)
	)


## M74: a slam's landing, hit or miss, once per jump attack: dust on the circle it hits, a thud
## and, for the own player, a camera shake.
func _slam() -> void:
	if player.action != SimPlayer.Action.JUMP_ATTACK or player.action_length == 0:
		_slam_shown = false
		return
	if _slam_shown:
		return
	_slam_shown = true
	if not visible:
		return
	var at := Slam.center(player, Combat.player_attack(player.attack))
	HitEffects.burst(self, at, player.up, HitEffects.Kind.DUST)
	Sounds.play(self, &"swing_heavy")
	Sounds.play(self, &"thud")
	if _local():
		CameraRig.shake(SLAM_SHAKE)


## Holding a pose (shield up, crossbow drawn): the upper body keeps it, the legs walk when the
## body moves (CharacterModel.mix).
func _guarded(upper: StringName, walking: StringName) -> void:
	var speed := _ground_speed()
	if speed < 0.4:
		_model.loop(upper)
	else:
		_model.loop(_model.mix(walking, &"Walk", upper), speed / WALK_CLIP_SPEED)


func _ground_speed() -> float:
	var flat := player.velocity - player.up * player.velocity.dot(player.up)
	return flat.length()


func _locomotion(t: Tuning) -> void:
	if not player.grounded:
		_model.loop(&"Jump")
		return
	var speed := _ground_speed()
	var scale := SimPlayer.move_scale_of(t, player.burden)
	var walk := t.walk_speed * scale
	var sprint := t.sprint_speed * scale
	if player.crouched:
		# M49: sneaking.
		if speed < 0.4:
			_model.loop(&"Crouch_Idle")
		else:
			_model.loop(&"Crouch_Fwd", speed / (t.crouch_speed * scale))
		return
	if speed < 0.4:
		if player.revive_progress > 0:
			# M56: kneeling over a downed ally while lifting it.
			_model.loop(&"Fixing_Kneeling")
			return
		if _emote != 0 and _pose_emote():
			return
		_model.loop(player.weapon_type().idle_clip)
	elif Mire.wade_depth(player.global_position) > WADE_WALK:
		_model.loop(&"Walk", speed / WALK_CLIP_SPEED)
	elif speed < (walk + sprint) / 2.0:
		_model.loop(&"Jog_Fwd", speed / walk * 0.8)
	else:
		_model.loop(&"Sprint", speed / sprint * 1.1)


## Starts an emote (Net.emoted); it ends when the player moves or acts, a one-shot after its clip.
func play_emote(emote: int) -> void:
	_emote = emote if emote > 0 and emote < Party.EMOTES.size() else 0
	_emote_time = 0.0


func playing_emote() -> int:
	return _emote


## Poses the emote; false once a one-shot is over (or its clip is missing).
func _pose_emote() -> bool:
	var row: Array = Party.EMOTES[_emote]
	var clip: StringName = row[1]
	if not _model.animation.has_animation(clip):
		_emote = 0
		return false
	if row[2]:
		_model.loop(clip)
		if clip == SIT_CLIP:
			_model.position = Vector3.DOWN * SIT_DROP
		return true
	var length := _model.animation.get_animation(clip).length
	if _emote_time >= length:
		_emote = 0
		return false
	_model.play_timed(clip, _emote_time / length, length)
	return true
