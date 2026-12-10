# M56 Downed and revive

Status: Planned (detailed to file level 2026-12-10, after M55; re-checked against M52 on 2026-12-10).

## Goal

In a party a fallen player is not dead at once: they go down, can crawl, and an ally can pull them up within a short time. Alone, death is as before.

## Depends on

M24 (bots measure what it does to boss difficulty). After M52 (flask) so revive health and flask rules fit.

## Design

- At zero health with a living ally within range, a player enters `DOWNED` (a rolled back action) with a bleed-out timer; otherwise they die as today. Downed players crawl slowly, cannot act, and enemies lose interest in them unless no one else is near.
- Revive: an ally holds the use key next to them for a few seconds (interrupted by damage or moving); the revived player stands with part of their health and a short grace. Each revive in a fight shortens the next bleed-out.
- Bleed-out or a hit by a boss's area while downed is death: grave, XP drop and respawn as today.
- A wipe (everyone downed) kills all at once.
- View: a marker and timer over the downed ally, on the compass and map, a call sound; the downed player's screen is dimmed with the timer.

## Tasks

Where things live today (2026-12-10, after M55; M48 and M52 change `sim_player.gd` beside it, so re-read it first). `SimPlayer.Action` is `NONE, ATTACK, ROLL, BLOCK, STAGGER, DEAD, DRAW, SHOOT` (append `DOWNED` last: the enum is a u8 on the wire and `Action` values are compared by number nowhere else, but check `wire.gd` and `tests/wire_test.gd`). The hit path is `SimPlayer._take_hit`: at the end `health <= 0.0` sets `health = 0` and `_set_action(Action.DEAD)`; `_keep_acting` runs `Action.DEAD` for `Tuning.death_time` and then `_respawn(t)` (health and stamina refilled, `place(Layout.spawn_point)`, `respawns += 1`). Enemies pick targets through `Enemy.nearest_player(range)` (`sim/enemy.gd`, skips `DEAD`), `Mob._target` and `Warden` use it; `Encounter._living_within(meters)` counts players not `DEAD` (the raise and reset rules); `Spawner` counts non-dead players to wake camps (`spawner.gd` near `_living`). Deaths are noted by `EventLog.note("death", ...)` in `_defend`; graves come from `Graves` keyed on `respawns`; `Party.announce()` (M55) says "NAME fell" when `action` becomes `DEAD`. The use key is `interact` (E; `GameClient.interact()` picks objects), the HUD's `Hud.notice`/`_dead` label show the death text, `Marks`/`WorldMarkers`/`Compass.markers(..., extra)` (M54) draw markers for other players.

After M52 (2026-12-10, v0.44.0; read these where they differ from the paragraph above): `SimPlayer.Action` is `NONE, ATTACK, ROLL, BLOCK, STAGGER, DEAD, DRAW, SHOOT, JUMP_ATTACK, CHARGE, SKILL, DRINK`: append `DOWNED` after `DRINK`. `_respawn` places at `Shrines.respawn_point(self)` (the last rested shrine, else the arrival ring) and fills the flask (`flask_charges = flask_max`); a bleed-out goes through it unchanged. A drink starts only from `_advance_action`'s free branch (`Flask.start`), so a `DOWNED` that keeps `_keep_acting` busy never drinks; a revive keeps the flask charges as they were. Any hit staggers a `DRINK`; the downed path replaces the `health <= 0` lines at the end of `_take_hit`, and the death event is now `EventLog.enemy_hit` (`net/event_log.gd`), which notes "death" when health reaches 0: note "downed" there instead when the player goes down. Shrines: `Shrines.use` and `Shrines.travel` need `Party.player_holds` (action `NONE`), so a downed player can neither rest nor travel; `Shrines.advance` breaks a rest on a hit (`invulnerable > 0`) or when the player stops holding still, which covers going down. Input bits are taken up to `DRINK` 256: `Buttons.USE` is 512 (or 1024 if M53's `THROW` lands first); the input stays a u16. `sim_player.gd` is at 991 lines: the downed and revive rules go into a helper beside `Flask`/`Sneak` (e.g. `sim/downed.gd`) with one-line calls. Protocol 49.

### 1. Downed in the sim (Opus)

Files:

- `scripts/sim/sim_player.gd`: `Action.DOWNED` appended; rolled back `downed_time` (ticks left until bleed-out, set when going down), `revive_progress` (ticks the nearest ally has held the use key, 0 when nobody does) and `grace` (ticks of invulnerability after a revive), all in `STATE` and in the `COMBAT` group (`net/wire.gd` serializers; `tests/wire_test.gd` fails otherwise; a full state must still fit 508 bytes) and `Buttons.USE` if the use key is not an input bit yet (`PlayerControls`: protocol and input change). At the end of `_take_hit` (and any other health loss to zero) go `DOWNED` instead of `DEAD` when `Party`-style "an ally" exists: another living (not `DEAD`/`DOWNED`) player within `Tuning.downed_ally_range` (about 40 m) in the same realm; else `DEAD` as today. Downed: no `_start_attack`, no block, no roll, `move_scale` 0.25 (a crawl), cannot be knocked into the air, `Tuning.downed_time` (about 30 s) counts down in `_keep_acting`; at 0 it becomes `DEAD` (the same path as a death: `_set_action(Action.DEAD)`). Boss area hits and bolts on a downed player kill at once: `_defend`/`_catch_bolts` treat `DOWNED` as `DEAD` for any hit with `Enemy.is_boss` (or damage over a tuning threshold) and ignore other enemies' hits while any ally is alive within range.
- Revive: in the reviver's own `_rollback_tick`, while `interact` is held, standing (action NONE) and within `Tuning.revive_range` (2 m) of a `DOWNED` player, increment that player's `revive_progress` and call `_mutate(downed)` (the pitfall below); moving, being hit or letting go ends it (the downed player's `revive_progress` resets in its own tick when no reviver advanced it that tick: store the tick in a rolled back `revive_tick` or reset it from the reviver's side, pick one in the first commit and test both). At `Tuning.revive_time` (about 4 s) the target stands: `health = revive_health * max_health()` (about 0.35), `grace` for `Tuning.revive_grace` (2 s), `action` NONE, `downed_time` cleared; `revives` (rolled back, per player, reset by `_respawn`) counts revives in this fight and shortens the next `downed_time` (multiplier `Tuning.revive_shrink` 0.8 per revive, floor 0.4).
- `scripts/sim/enemy.gd` (`nearest_player`), `sim/mob.gd` (`_target`), `sim/warden.gd`, `sim/encounter.gd` (`_living_within`), `sim/spawner.gd`: one helper `SimPlayer.targetable()` (not `DEAD`, not `DOWNED` unless nobody else is) replaces the `action == DEAD` tests; `Encounter` counts a downed player as living for the reset rule only while an ally is up; a wipe (nobody up in `REACH`) turns every `DOWNED` player into `DEAD` at once (`SimPlayer` checks in its tick: downed and no other player up within range means it dies, which makes the wipe happen on every client the same tick).
- `scripts/sim/graves.gd`/`net/graves.gd`: a grave is made on `DEAD` as before (downed then bled out also); nothing for a revive. `Party.announce` adds "NAME is down" on `DOWNED` and "NAME was lifted" on the revive (`_dead` becomes a state dict).
- `data/tuning.tres` (`Tuning`): `downed_ally_range`, `downed_time`, `revive_range`, `revive_time`, `revive_health`, `revive_grace`, `revive_shrink`. `Net.PROTOCOL_VERSION` +1.
- Tests: `tests/downed_test.gd` (alone: dies; with an ally: downed; the clock runs out: dead; a boss hit while downed: dead; a revive after the time: stands with the health and grace; a break in the hold resets it; the second revive's clock is shorter; a wipe kills all downed players the same tick; enemies skip the downed while an ally stands), `tests/wire_test.gd` (new fields), `tests/encounter_test.gd` (reset rule). Run `python tools/run_load_test.py` (rolled back state changed) and put the numbers in the commit.

### 2. Views, bots, close (Sonnet)

Files:

- `scripts/client/player_view.gd`: a `DOWNED` pose (`Death` clip held at its last third, or a crawl loop from `Crouch_Fwd` if UAL has one; check the clips), the reviver kneels (`Fixing_Kneeling` looped while `revive_progress` grows); `scripts/client/hud.gd`: dimmed screen and the bleed-out timer for the own player, a progress ring for the one reviving; `client/world_markers.gd` and `client/compass.gd` (`Compass.markers` extra) and `Minimap`/`MapPanel`: a marker with the timer over a downed ally (`Marks`, new kind beside the pings), a short call sound (`tools/make_sounds.py`, listed in `docs/RESOURCES.md`).
- `scripts/client/bot/bot_brain.gd` and `data/bots/*.tres`: a bot walks to a downed ally and holds the use key when no enemy is within `BotSkill` safety range; the party scenarios in `tools/scenarios/` expect fewer deaths; update their numbers after the suite run (`docs/PLAN.md` §8), and the boss's health scaling per player in the ring if the suite says party fights got too easy.
- Close: `docs/PLAYTEST.md`, `docs/PLAN.md` §6 and §8, `README.md` (the use key revives), `CLAUDE.md` "Where we are", `VERSION` minor +1, the next brief detailed.

## Out of scope

Revive items. Carrying downed players. Spectating after death.

## Pitfalls

- Revive progress is shared between two players' rollback ticks: the reviver changes the downed player's state only inside its own tick and calls `_mutate`, as with enemies.
- Party fights get easier: the boss's health scaling for the players in the ring may need a step up; let the suite say so.
