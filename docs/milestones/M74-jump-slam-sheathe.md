# M74 Jump slam and sheathe

Status: built (2026-12-12, v0.54.0), play-test pending.

## Goal

A jump attack comes down hard: the player dives, the blow lands with the feet and hits around the landing spot with dust, a thud and a shake. Weapons can be put away on the back and hip, other players see it, and emotes such as wait and rest put them away by themselves.

## Depends on

M73 (play-test fixes). The two tasks are independent of each other. File level detail is added by M73's last task (`docs/milestones/README.md`); the causes below were traced at v0.52.

## Tasks

### 1. Jump slam (Opus, rolled back)

Today (`SimPlayer` `JUMP_ATTACK`, `PlayerHits.strike`): nothing pushes the player down; the strike counts from the press, so `sword_jump`'s window (0.2 to 0.35 s) hits near the top of the jump (about 1.2 s in the air in the Barrowlands, 3.4 s in Myrkfen) with the normal swing arc around a body still in the air; landing only sets the recovery (`AttackDef.landing`); five of the six jump attacks play `Sword_Attack`; hit stop and shake come only from a hit, mid-air.

- A downward push when it starts (`Tuning.slam_push`, scaled by local gravity so the fen's low pull does not float).
- The strike waits for the landing tick: the swing stays active while the player is airborne and `strike` runs once when it lands, on a ground circle a little ahead (`AttackDef` `slam_radius`, `slam_offset`), with knockback outward.
- A fallback for a jump attack that never lands soon (a ledge): the strike runs at a time cap.
- Views: an overhead clip (UAL1 or UAL2, by screenshot) held through the fall, landing dust (`HitEffects`), a thud sound and a camera shake on every landing, hit or miss.
- Bots use it as before (`BotSkill`).

Tests: `combat_test.gd`/`moves_test.gd`: the strike lands on the landing tick and not before; an enemy beside the landing spot is hit, one under the top of the jump is not; the ledge fallback. A new rolled back field goes into `STATE`, a packed group and `wire.gd`; bump `Net.PROTOCOL_VERSION`; the suite and the load test.

Files (traced at v0.52 plus M73 tasks 1 to 4, when task 1 was built):

- `scripts/sim/slam.gd` (new, `Slam`, pure rules beside `PlayerHits` because `sim_player.gd` is at 985 lines): `push_speed(t, strength)` = `slam_push * sqrt(slam_gravity / strength)`, the strength floored at a ninth of `slam_gravity` (at most three times the push); `push(p, t)` sets the falling speed along `-up` to at least that; `land(p, t)` runs after the tick's move: with `action_length` 0 and `grounded` (or `action_time` at `Tuning.slam_air_time`) it sets `action_length = action_time + landing` and calls `strike`; `center(p, def)` = feet + `facing * slam_offset`; `strike` hits every living, shown enemy not in `swing_hits` whose feet are within `SimPlayer.HEIGHT` of the circle's plane and whose body reaches into `slam_radius` (`Combat.in_arc` with 360 degrees), through `PlayerHits.melee(p, enemy, def, at)` (new `from` argument: the knockback pushes away from the circle's center; default the player) and logs `slam`.
- `scripts/sim/sim_player.gd`: `Slam.push` right after `_start_attack(..., JUMP_ATTACK)` in `_advance_action`; after the move `Slam.land` for a jump attack instead of `PlayerHits.strike` (which keeps the other swings); `_keep_acting` only waits for `action_length` (set by `Slam.land`) and lets a roll cancel the whole landing recovery.
- `scripts/sim/attack_def.gd` `slam_radius`, `slam_offset`; `data/attacks/*_jump.tres` (sword 2.0/0.8, axe 2.2/0.8, mace 2.4/0.9, greatsword 2.8/1.0, spear 1.6/1.4, daggers 1.6/0.6); `scripts/sim/tuning.gd` and `data/tuning.tres` `slam_push` 9, `slam_gravity` 9.8, `slam_air_time` 1.5.
- No new rolled back field: `action_length` (already in `COMBAT`) going from 0 to the recovery's end is the landing, so the wire and the state size are unchanged. `Net.PROTOCOL_VERSION` 58 (both sides simulate the new rule).
- `data/attacks/*_jump.tres` all play UAL2's `Sword_Regular_B` (an overhead chop: the sword is highest at 0 to 0.1 of the clip, down at 0.3; chosen by a pose sheet of `Sword_Attack`, `Sword_Regular_B`, `Sword_Regular_C` and `TreeChopping`). `scripts/client/player_view.gd`: `_jump_attack` plays the def's clip to `SLAM_RAISE` over the windup, holds it (a near-zero speed) through the fall and plays the rest over the landing recovery; `_slam()` (its own function, called from `_process`) shows each landing once: `HitEffects.Kind.DUST` (new, appended; flat 80 degree spread) on `Slam.center`, `swing_heavy` and `thud`, `CameraRig.shake(SLAM_SHAKE)` for the own player; `_sounds` skips the windup swoosh of a jump attack.
- Bots: no change. Nothing in `BotBrain`/`BotSkill` presses attack in the air; the old circle plan of `bot_plans.gd` jumps and attacks, and it slams now. A new `slam` plan (jump every 4 s from 4 s, attack 0.3 s in) is for screenshots.
- Tests: `tests/slam_test.gd` (new: moves_test is at gdlint's 20 public methods): the strike on the landing tick and not before (a fall from 3 m outlasts the windup), the circle beside the landing spot and not under the top (a dive from 8 m at 8 m/s), the air time cap off the floor's edge, `push_speed`; `moves_test.gd` checks every jump attack has a `slam_radius`.

### 2. Sheathe (Sonnet, not rolled back)

Today held props hang on `RightHand`, `LeftLowerArm` and `LeftHand` through `CharacterModel` `BoneAttachment3D`s (`GRIPS`); emotes change only the clip; there is no back or hip slot.

- Back and hip slots in `CharacterModel` (`UpperChest`, `Hips`) with a pose per hand item kind: one-handed blades and axes at the hip, two-handed weapons, the bow and the crossbow across the back, the shield on the back.
- `PlayerView` moves the props between hand and sheath slots (the same holder nodes, never rebuilt).
- A key (`Controls`, default H) toggles. The state is not rolled back: like emotes it is a party message (`Party`, rate limited, a snapshot for late joiners) and only changes the look.
- Any attack, block, aim, skill, throw or roll draws at once, read from the rolled back action on every peer, so no message is needed to draw.
- `Party.EMOTES` gets a holster column; wait, rest, sit and similar sheathe for as long as they play.
- A short draw and sheathe sound.

File level (traced for the build, 2026-12-12; the key and the message were built as written, the rest as below):

- `client/sheath.gd` (`Sheath`, new): `pose(prop, long)` gives `[bone, Transform3D]` for the four props of `PlayerView` (`sword` main hand, `shield`, `crossbow` the ranged cell, `left` the second seax); `long(type)` is two-handed except the daggers (two-handed in the sim but small), plus the spear; `draws(action)` lists the actions that draw (ATTACK, ROLL, BLOCK, DRAW, SHOOT, THROW, JUMP_ATTACK, CHARGE, SKILL); `emote_stows(emote)` reads `Party.EMOTES` column 3. Poses are in the bone's rest frame (+Y up, +Z front, +X the character's left; checked with a bone dump); a prop's long axis is +Y.
- `CharacterModel`: `stow(name, bone, at)` / `unstow(name)` / `is_stowed(name)` move the prop's existing holder node to a lazily made `BoneAttachment3D` on `UpperChest` or `Hips` and set its transform to the pose (replacing the `GRIPS` turn; the prop's own transform inside the holder is untouched); `_hands` remembers the hand slot, `set_prop` skips the grip while stowed.
- `PlayerView._sheathe()` (after `_sync_gear`, before `_pose`): `_stowed` is the key's state (`stow(on)`, set by `GameClient._on_sheathed`); `Sheath.draws(player.action)` clears it, so every peer draws on the same rolled back action with no message; `Party.EMOTES` row 3 (`stows`: dance, rest, kneel, wait) hangs the weapons for as long as the emote plays. Sound: `load` on sheathing, `draw_sword` on drawing.
- Sync: `Net.sheathe(on)` (client to server) and `Net.sheathed(peer, on)` (to everyone), `Party.want_sheathe` (joined, 2 per second) keeps `Party.stowed` for `join` (late joiners), `forget_moved` drops a peer that acted (`Sheath.draws`), `leave` erases it. Not rolled back, no new state in `SimPlayer`: protocol 58 (the RPC pair). Key `Controls` `sheathe` (H), `GameClient._toggle_sheathe`; the HUD hint list has it. Screenshots: `--sheathe` (the own player puts the weapons away once it stands), with `--debug-wield=ITEM` and `--look=0|180,-5` for back and front.
- Tests: `tests/sheathe_test.gd`.

Tests: a sheathed player who attacks shows the weapon in hand on another peer's view the same tick (view test with two `PlayerView`s); an emote with the holster flag hides the hand props; a late joiner sees a sheathed player sheathed. Screenshots of each item kind sheathed, front and back.

The last task closes the milestone and details M75's brief to file level.

## Out of scope

A draw delay or any rule that depends on being sheathed (decided 2026-12-11: look only). Worn armor on bodies.

## Pitfalls

- The slam must not make the landing tick depend on anything a peer does not have: it is the rolled back `grounded` flag only.
- In low gravity a long fall makes a long airborne swing: cap it.
- Holder nodes carry the grip rotations (`GRIPS`); moving a prop to a sheath slot must keep its own grip offset, or it hangs crooked.
