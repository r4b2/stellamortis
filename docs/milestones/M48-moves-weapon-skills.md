# M48 Moves and weapon skills

Status: Built (2026-12-10, v0.41.0), play-test pending.

## Goal

More to do with a weapon in hand: a jump attack, a charged heavy, a guard counter after a block, and one special skill per weapon type on its own key. Fights have more decisions than light, heavy, block, roll.

## Depends on

M47 (weapon types). M24.

## Design

- Jump attack: attack while airborne is its own `AttackDef` per type, with a landing recovery.
- Charged heavy: holding the heavy key charges up to a cap for more damage and stagger; released early it is the normal heavy. The charge time is `action_time`, no new state.
- Guard counter: after a successful block (not parry) a heavy within a short window is a fast counter with high stagger.
- Weapon skill (new input bit `SKILL`): one per type, costs stamina and has a cooldown. Sword: lunge. Axe: spinning cleave. Mace: ground slam that staggers around. Spear: charging thrust. Greatsword: a stance that takes a hit without flinching, then a sweep. Daggers: quick step through the enemy. Bow: a three-arrow spread. Crossbow: a piercing bolt.
- Cooldown is one new rolled back value on the player (ticks left); it goes into `STATE`, a packed group and `net/wire.gd`.

## Tasks

Where moves live after M47 (read before task 1): `SimPlayer.Action` is `{ NONE, ATTACK, ROLL, BLOCK, STAGGER, DEAD, DRAW, SHOOT }` (`u8` on the wire, append only); `_advance_action` starts the buffered press (`Queued` LIGHT, HEAVY, ROLL) from the active set's `WeaponType` (`SimPlayer.weapon_type()`: `light`, `heavy`), `_keep_acting` follows `AttackDef.next`; `_strike` hits from `center()` along `facing` (it ignores `AttackDef.offset`, which only enemies use); `_take_hit` handles block, parry (`WeaponType.parry_window`) and stagger; bolts are 4 slots (`bolt_pos`, `bolt_vel`, `bolt_life`, `bolt_damage`) that end on the first enemy. `SimPlayer.attack` is an index into `Combat.player_attacks()` (every attack named by a `data/weapons/*.tres`, sorted; a new attack only needs to be named by a type to be on the wire). `SimPlayer.charge` (f32, rolled back) is the last bolt's draw. `PlayerControls.Buttons` uses 6 of the 16 bits of `buttons` (`u16` in `net/wire.gd`): room for `SKILL`. Attacks start in the air today (no grounded check). Bots: `BotBrain._melee` reads the worn type's `light`/`heavy`, `_swing` its chain.

### 1. Moves (Opus)

Files:

- `scripts/sim/weapon_type.gd`: `jump`, `counter`, `skill` (AttackDef ids; empty = the move is not there, e.g. ranged types have no jump), `charge_time` (seconds to a full charge, 0 = no charge), `charge_damage` and `charge_flinch` (multipliers at a full charge). `attacks()` includes the new ids so they join `Combat.player_attacks()`.
- `scripts/sim/attack_def.gd`: `landing` (seconds of recovery after a jump attack lands), `cooldown` (skills, seconds), `stance` (bool: hits during its windup and active do not stagger or interrupt), `through` (bool: the body passes through enemies, collision mask without `LAYER_ENEMIES`, set each tick from the action, not state), `pierce` (shots: enemies a bolt passes before it ends). Player `bolts` > 0 makes the strike a shot (`spread_degrees`, `bolt_speed`), like enemies.
- `scripts/sim/sim_player.gd`: actions appended `JUMP_ATTACK`, `CHARGE`, `SKILL` (append only). An attack press while `not grounded` starts `type.jump` (lands: `landing` of recovery, then free). Holding the heavy button with `charge_time > 0` is `CHARGE` (walk at `block_speed`, stamina waits); release (or the cap) starts the heavy with `charge` set to the share charged (`charge` is reused: 0 for a plain heavy, so no new state), and `_strike` scales damage and flinch by it. Guard counter: a hit blocked (not parried) sets `guard_left` (new rolled back ticks, `counter`), and a heavy press while it is above 0 starts `type.counter` instead of the heavy. `SKILL` press: `type.skill` when `skill_cooldown` (new rolled back ticks, `counter`) is 0, which it sets to the def's cooldown. `_strike` centers the area at `center() + facing * def.offset` (the mace's slam). A skill with `bolts` fires them from the player's free bolt slots in its strike tick (bow spread); a `pierce` bolt needs a per-slot hit mask (`bolt_hits`, `PackedInt32Array` of 4, its own serializer in `net/wire.gd`, in `BOLTS`) so it hits each enemy once. Every new action gets its rules written next to `_keep_acting`: a roll cancels CHARGE and the recovery of SKILL and JUMP_ATTACK; a stagger interrupts all but a `stance` window; death ends all.
- `scripts/sim/player_controls.gd`: `Buttons.SKILL = 64`; `scripts/client/controls.gd`: `skill` on F and mouse button 5 (`MOUSE_BUTTON_XBUTTON2`; F is only `inv_junk` inside the inventory panel), `scripts/client/game_client.gd` maps it into `buttons`.
- `scripts/net/wire.gd`: serializers for `guard_left`, `skill_cooldown` (`counter`), `bolt_hits`; `SimPlayer.STATE`, `COMBAT` (`guard_left`, `skill_cooldown`) and `BOLTS` (`bolt_hits`).
- `data/attacks/`: one jump, counter and skill attack for the sword (first numbers); `data/weapons/sword.tres` names them. The other types get theirs in task 2.
- `Net.PROTOCOL_VERSION`.

Tests: `tests/moves_test.gd` (new): a jump attack starts only airborne and lands into its recovery; a charged heavy at full charge deals `charge_damage` times the heavy, released early the plain heavy; a heavy within the guard window after a block is the counter, after it the heavy; a parry opens no counter window; the skill starts, sets the cooldown and is refused while it runs; a stance skill takes a dummy's hit without a stagger; a `through` dash ends on the far side of a dummy; `_strike` honors `offset`. `tests/wire_test.gd` (new fields, state under 508 bytes). `tests/combat_test.gd`, `tests/weapon_type_test.gd` unchanged. `python tools/run_load_test.py` holds 29 tps.

Done when: checks green, the load test holds, `--suite --short` runs.

Built 2026-12-10, where it differs from the plan above: (1) the charge is a pause of the heavy, not a separate start: a heavy of a type with `charge_time` still held `Tuning.charge_tap` (0.2 s) into its windup turns into `CHARGE` (action_time runs on), and the release (or the cap) goes on from the paused windup with `charge` set to the share charged from the tap to `charge_time`; a tap starts the heavy at once as before (no extra tick, so `combat_test` stays unchanged). (2) A bolt's passes left are their own rolled back `bolt_pierce` (`PackedInt32Array` of 4, u8 each, in `BOLTS`) beside the hit mask `bolt_hits` (u32 each): together 5 + 17 bytes more per player state. (3) `SimPlayer.place` sets `grounded` (a press right after a spawn was a jump attack). (4) `sim_player.gd` passed gdlint's 1000 lines: the player's bolts (`_shoot`'s body, skill shots, flight and enemy bolts reaching the player) moved to `PlayerBolts` (`sim/player_bolts.gd`), the hit and kill log to `EventLog.player_hit`. (5) `Tuning.counter_window` 0.6 s is the guard counter window. `Combat.enemy_on_segment` takes the bits to skip. Protocol 44.

### 2. Skills content and views (Sonnet)

Files: `data/attacks/` the jump, counter and skill of every type (sword lunge; axe spin, `arc_degrees` 360; mace slam, `offset` and 360; spear charging thrust, long `lunge`; greatsword `stance` then a sweep (the skill's `next`); daggers step, `through`; bow three arrows, `bolts` 3 and `spread_degrees`; crossbow `pierce` 2), `data/weapons/*.tres` (ids, `charge_time`, `charge_damage`, `charge_flinch`), `client/player_view.gd` (clips per move: `AttackDef.animation`; `Jump_Start`/`Jump_Land` around the jump attack; the charge holds the heavy clip's windup frame), `client/hud.gd` (a cooldown mark beside the weapon bar, `client/weapon_bar.gd`), `client/settings_panel.gd` (the skill key shown with the others), `client/item_tooltip.gd` (`weapon_rows`: the skill's name), sounds in `Sounds.library` (`tools/make_sounds.py` for new swooshes), `docs/PLAYTEST.md`.

Tests: `tests/moves_test.gd` per type: every type's skill resolves and its cooldown is positive; `tests/weapon_bar_test.gd` the cooldown mark; `tests/weapon_type_test.gd` the new ids are in `player_attacks()` (still under 256).

Done when: checks green, a screenshot of every skill mid-move (`--bot-plan` or a scripted bot), play-test items written.

Built 2026-12-10: jump, counter and skill attacks of every type in `data/attacks/` (`<type>_jump`, `<type>_counter`, `<type>_skill`, `greatsword_sweep` after the stance; first numbers), `WeaponType.skill_name`, charges on every melee type; bows and crossbows have only the skill. `PlayerView` poses the skill like an attack, the jump attack in the air then `Jump_Land` over the landing, the charge holds the heavy's windup where it paused; a `skill` swoosh (`tools/make_sounds.py`), `twang` for skill shots. `WeaponBar.show_skill` (the mark after set 2: F, or the seconds left), `ItemTooltip` "Skill" row. The settings panel lists no keys at all, so the skill key went into the HUD's hint (`Hud.HINT`) instead. Screenshots: `--debug-wield=ITEM` (players wield ITEM; solo passes it on) with `--bot --bot-plan=skill` (or `skill_ranged` for set 2), which presses the skill at 12, 24 and 36 s: `--seed=1234 --look=25,-8 --delay=35.8 --frames=10`.

### 3. Bots and close (Sonnet)

Files: `client/bot/bot_skill.gd` (`uses_skill`, `uses_charge`, `uses_counter`), `data/bots/*.tres`, `client/bot/bot_brain.gd` (a skill when the foe is open and the cooldown is 0, a counter after its own block, charge against a staggered foe), `tools/scenarios/*.json` expectations, `docs/PLAYTEST.md`, the milestone close (`docs/milestones/README.md`) and M49's brief to file level.

Done when: checks green, `python tools/playtest.py --suite` (the coordinator runs it) passes with the new expectations.

Built 2026-12-10: `BotSkill.uses_skill` (average, good, expert), `uses_counter` (good, expert), `uses_charge` (expert). `BotBrain._wants_skill` (ready, affordable, the foe not winding up or striking: "staggered or recovering" was almost never true in a camp, 0 skills in a run), `_counters` (checked in `_think` right after evading: after a block the brain was recovering and never reached `_melee`), `_wants_charge` (a staggered foe: the heavy is held to a full charge). Ranged bots use the bow's or crossbow's skill instead of a draw. `_swing` links a chain only for light presses. `tools/playtest.py` counts `move_hits` and checks `move_hits_min`. `tests/bot_brain_test.gd`: experts use the skill in their duels; a good bot counters in a guard window the test opens (bots that open with the skill win early and seldom block, so 20 duels did not always show a counter). M49's brief is detailed to file level.

## Out of scope

Skills that can be swapped between weapons. Combo trees. Mounted combat.

## Pitfalls

- `buttons` is a `u16` with 6 bits used (2026-12-09): `SKILL` fits; check `PlayerControls.Buttons` again before adding it.
- A step through an enemy (daggers) moves a body through another: do it as a short dash with enemy collision off, inside the player's own tick.
- Every new action needs its flinch, block and roll-cancel rules written down, or the state machine gets stuck states.
