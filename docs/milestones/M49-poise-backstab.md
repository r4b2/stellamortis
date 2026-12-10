# M49 Poise break and backstab

Status: Built (2026-12-10, v0.42.0), play-test pending.

## Goal

Pressure pays off: an enemy whose poise breaks kneels and takes a critical hit. Careful players are rewarded too: crouch, come from behind unseen, and the first strike hits hard.

## Depends on

M19 (poise, flinch), M47 (stagger per weapon type). M24.

## Design

- Poise break: a poise meter that drains (new: M19's `EnemyDef.poise` is only the flinch threshold, see below). At zero the enemy enters `BROKEN` for a short time; a heavy or a dagger light on a broken enemy is a critical (a damage multiplier, its own clip, a longer hit stop). Poise recovers after a pause. Bosses break too, more rarely.
- Players have poise as well: heavy armor and the greatsword stance resist flinching; a broken player is staggered, not executed.
- Sneak: a crouch toggle (slower, lower capsule not needed). Enemies get senses: a vision cone and range, hearing by the player's move speed, both as data in `EnemyDef`. An unaware enemy shows no mark; an alerted one turns and wakes its camp.
- Backstab: a hit from behind on an unaware enemy multiplies damage (more with daggers) and breaks poise.
- Awareness is rolled back state on the enemy (one small value in `Enemy.net_combat`, packed by hand).

## Tasks

Where things are after M48 (read before task 1): `Enemy.Action` is `{ IDLE, WINDUP, STRIKE, RECOVER, STAGGER, DOWN, HIDDEN, RISE, FLINCH, GUARD }` (append only; `action` is the first byte of `Enemy._pack_state`, which packs every enemy field by hand: four bytes `action`, `kind`, `attack`, flags (bit 0 `parried`, bit 1 a leap), seven vectors, `health` and `max_health`, then the varuints `action_time`, `quiet_time`, `flinch_time`, `well_time`, `combo`; a new field goes into `STATE`, `_pack_state` and `_unpack_state`, and `tests/wire_test.gd` checks it). `EnemyDef.poise` (seconds) is not a meter: `Enemy.take_hit(amount, from, knockback, flinch)` interrupts a swing only with a `flinch` at least as long; nothing drains. `quiet_time` already counts ticks since the last hit. Players: `SimPlayer._strike` scales a charged heavy's damage and flinch (`charge`, `WeaponType.charge_damage`/`charge_flinch`), `SimPlayer.in_stance()` (the greatsword's `stance` skill) already keeps a hit from staggering, `Action` has `JUMP_ATTACK`, `CHARGE`, `SKILL` and the input `buttons` (u16) uses 7 bits (`SKILL` = 64). `sim_player.gd` is at about 980 of gdlint's 1000 lines: put new player rules in a helper (as M48 did with `PlayerBolts`), not in it.

### 1. Poise break and criticals (Opus)

Files:

- `scripts/sim/enemy_def.gd`: `poise_max` (points; 0 never breaks: the dummies), `poise_delay` (s without a hit before it refills) and `poise_regen` (points per s), `broken_time` (s kneeling), `critical` (damage multiplier on a broken enemy). `poise` stays the flinch threshold.
- `scripts/sim/attack_def.gd`: `poise_damage` (points a player's hit takes; 0 = its `damage`), `criticals` (bool: the hit is a critical on a broken enemy: heavies, counters, the daggers' lights).
- `scripts/sim/enemy.gd`: `Action.BROKEN` appended; rolled back `poise_left` (int points, a sixth varuint in `_pack_state`); `take_hit(..., poise_hit := 0.0, critical := false)` drains it, at 0 enters `BROKEN` for `broken_time` (no swing, no turn) and refills to `poise_max` when it rises; a hit on `BROKEN` with `critical` multiplies by `def.critical`; refills by `poise_regen` once `quiet_time` passes `poise_delay`; `reset`/`wake` fill it.
- `scripts/sim/sim_player.gd` (or a helper): `_strike` passes `poise_damage` (scaled by the charge like flinch, by `Stats` later) and `def.criticals`; bolts pass a share (`Tuning.bolt_poise`).
- Player poise: hits whose `flinch` is under `Loadout.poise(armor)` (a new pure function of the armor total, numbers in `Tuning`) do not stagger the player; a stance always holds. A "broken" player is only the stagger it has today.
- `data/enemies/*.tres` first numbers (the dead break in two or three heavies, the Warden rarely, the dummies never); `Net.PROTOCOL_VERSION`.

Tests: `tests/poise_test.gd` (new): poise drains by `poise_damage` and breaks at 0; `BROKEN` ends after `broken_time` and poise refills; it refills after `poise_delay` without hits; a heavy on a broken enemy deals `critical` times, a sword light does not, a daggers light does; the dummies never break. `tests/wire_test.gd` (enemy state with `poise_left`, every kind under 508 bytes). `tests/combat_test.gd`, `tests/bestiary_test.gd` unchanged. Load test.

### 2. Senses and sneak (Opus)

Files:

- `scripts/sim/enemy_def.gd`: `sight` (m), `sight_arc` (degrees), `hearing` (m at walking speed; sprinting doubles it, crouching halves it), `call_radius` (m: an alerted enemy alerts others of its realm within it).
- `scripts/sim/enemy.gd`: rolled back awareness `UNAWARE`, `SUSPICIOUS`, `ALERTED` in bits 2 and 3 of the flags byte (no new byte); `wake` and `become` start unaware (camps still wake whole at `Spawner.WAKE` 90 m: unaware is a state after waking).
- `scripts/sim/mob.gd`: `_target` only chases once alerted; senses run every 6th `action_time` tick and only against players within `maxf(sight, hearing)` (deterministic: no frame counters, no randomness); suspicious turns toward the noise and becomes alerted when it sees the player; alerting is geometric (`call_radius`), because camp membership is `Spawner` memory that is not rolled back. Bosses (`Warden`) are always alerted.
- `scripts/sim/sim_player.gd` (or a helper) and `scripts/sim/player_controls.gd`: `Buttons.CROUCH = 128` (a toggle on the press), rolled back `crouched` (bool, in `MOTION`, `net/wire.gd`), walking at `Tuning.crouch_speed`, no sprint; a roll, a jump or an attack stands up.
- Backstab: a melee hit from behind (within `Tuning.backstab_arc` of the enemy's back) on an unaware enemy multiplies by `Tuning.backstab` (`WeaponType.backstab` for the daggers) and empties its poise.
- `scripts/client/controls.gd` (a crouch key: Z; V is `inv_split`), `scripts/client/game_client.gd` maps it.

Tests: `tests/senses_test.gd` (new): an enemy does not see a player behind it, sees one in its cone and range, hears a sprint farther than a crouch, alerts others within `call_radius`; a backstab on an unaware enemy multiplies and breaks poise, the same hit on an alerted one does not. Load test with the senses on (vision is the cost to watch).

### 3. Views, bots, close (Sonnet)

Files: `client/enemy_view.gd` (`BROKEN` kneels: UAL has `Fixing_Kneeling` and `Crouch_Idle`; the awareness mark over the head, none when unaware, "?" suspicious, "!" alerted, palette colors), `client/hit_effects.gd` (a critical: longer hit stop, its own burst), `client/player_view.gd` (crouch: `Crouch_Idle`, `Crouch_Fwd`), sounds (a critical thud; footsteps quieter crouched), `client/bot/bot_brain.gd` (a heavy or a daggers light on a broken foe; bots stay standing), `data/bots/*.tres`, `tools/scenarios/*.json`, `docs/PLAYTEST.md`, the milestone close and M50's brief to file level.

Done when: checks green, `python tools/playtest.py --suite` (the coordinator) passes, screenshots of a broken enemy and the marks.

## As built

- Task 1: `EnemyDef.poise_max`/`poise_delay`/`poise_regen`/`broken_time`/`critical`, `AttackDef.poise_damage`/`criticals`/`poise_hit()`, `Enemy.Action.BROKEN`, rolled back `poise_left` (the sixth varuint), `Enemy._break`/`_end_broken`/`_regen_poise` (whole points from `quiet_time` alone), `take_hit(..., poise_hit, critical)` (a guarded hit drains `guard_damage` of its poise; the breaking hit does not flinch or push; a flinch never ends `BROKEN`). The player's hit moved to `PlayerHits.melee` (`sim/player_hits.gd`); bolts drain `Tuning.bolt_poise` of their damage. Player poise: `Loadout.poise(armor, t)` = armor times `Tuning.armor_poise` (0.04 s per point); enemy attacks got `flinch` numbers for it (light ones 0.15 to 0.3, slams 0.8 to 1.0). `criticals` on `heavy`, every `*_heavy`, every `*_counter` and `daggers_1` to `4`.
- Task 2: `Enemy.Awareness` (`UNAWARE`, `SUSPICIOUS`, `ALERTED`) in bits 2 and 3 of the flags byte; `Mob.sense` (every `Mob.SENSE_EVERY` 6th tick of an action), `Mob.sees`, `Mob.noise`; an alerted neighbour is pulled, not pushed (the listener checks alerted enemies within their `call_radius` on its own sense tick: no enemy changes another); a hit alerts; back at its post with no target an alerted mob calms to suspicious; dummies are never backstabbed (they never break); the Warden starts alerted (`Enemy._start_unaware`). Crouch: `Buttons.CROUCH` 128 on Z, rolled back `crouched` in `MOTION`, `Sneak` (`sim/sneak.gd`: toggle, any action or a jump stands up, `Tuning.crouch_speed`). Backstab in `PlayerHits.backstab`: not alerted (unaware or suspicious, see `docs/PLAN.md` §8) and within `Tuning.backstab_arc` of its back; `Tuning.backstab` 2, `WeaponType.backstab` 3.5 for the daggers; the poise drain is the whole meter.
- Task 3: `EnemyView` kneels (`Fixing_Kneeling`) while `BROKEN`, pops "BROKEN" or "BACKSTAB", a critical holds `HitEffects.STOP_CRITICAL`, bursts `HitEffects.Kind.CRITICAL`, pops "CRITICAL"; the awareness mark (`?` gold, `!` ember, none unaware or on the boss); `PlayerView` crouches (`Crouch_Idle`, `Crouch_Fwd`) with quieter steps; bots punish a broken foe at once with a heavy (a light where it criticals); `EventLog.player_hit` `broken`, `tools/playtest.py` `broken_hits` (and `broken_hits_min`, not used by a scenario yet); `--debug-poise` for screenshots.

## Out of scope

Stealth kills that skip the fight. Light and shadow affecting sight. Distraction items.

## Pitfalls

- Camps wake as a whole today (`Spawner` wake at 90 m): "unaware" is a state after waking, not sleeping.
- Vision checks per enemy per tick cost: check on a few ticks' interval and only against players within range.
- With six players someone is always seen: backstab must still matter through poise breaks.
