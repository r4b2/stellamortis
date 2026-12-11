# M74 Jump slam and sheathe

Status: Planned.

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

### 2. Sheathe (Sonnet, not rolled back)

Today held props hang on `RightHand`, `LeftLowerArm` and `LeftHand` through `CharacterModel` `BoneAttachment3D`s (`GRIPS`); emotes change only the clip; there is no back or hip slot.

- Back and hip slots in `CharacterModel` (`UpperChest`, `Hips`) with a pose per hand item kind: one-handed blades and axes at the hip, two-handed weapons, the bow and the crossbow across the back, the shield on the back.
- `PlayerView` moves the props between hand and sheath slots (the same holder nodes, never rebuilt).
- A key (`Controls`, default H) toggles. The state is not rolled back: like emotes it is a party message (`Party`, rate limited, a snapshot for late joiners) and only changes the look.
- Any attack, block, aim, skill, throw or roll draws at once, read from the rolled back action on every peer, so no message is needed to draw.
- `Party.EMOTES` gets a holster column; wait, rest, sit and similar sheathe for as long as they play.
- A short draw and sheathe sound.

Tests: a sheathed player who attacks shows the weapon in hand on another peer's view the same tick (view test with two `PlayerView`s); an emote with the holster flag hides the hand props; a late joiner sees a sheathed player sheathed. Screenshots of each item kind sheathed, front and back.

The last task closes the milestone and details M75's brief to file level.

## Out of scope

A draw delay or any rule that depends on being sheathed (decided 2026-12-11: look only). Worn armor on bodies.

## Pitfalls

- The slam must not make the landing tick depend on anything a peer does not have: it is the rolled back `grounded` flag only.
- In low gravity a long fall makes a long airborne swing: cap it.
- Holder nodes carry the grip rotations (`GRIPS`); moving a prop to a sheath slot must keep its own grip offset, or it hangs crooked.
