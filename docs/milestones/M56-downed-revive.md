# M56 Downed and revive

Status: Planned (detailed to file level 2026-12-10, after M55; re-checked against M52 and decided against the code on 2026-12-10).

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

Decided against the code (2026-12-10, first commit of the milestone; this replaces the first draft's `downed_time`, `grace`, `revive_tick` and `SimPlayer.targetable()`):

- `scripts/sim/downed.gd` (`Downed`, beside `Flask`/`Sneak`) holds every rule; `sim_player.gd` only calls it. To make room (991 of gdlint's 1000 lines, and M53 needs room too) `SimPlayer._step_up` moves to `scripts/sim/step_up.gd` (`StepUp.try`) unchanged.
- `scripts/sim/sim_player.gd`: `Action.DOWNED` appended after `DRINK`. The bleed-out clock is the action's own: `_set_action(DOWNED, ticks)` puts it in `action_length`, `action_time` counts up (no `downed_time`). The grace after a revive is `invulnerable` (enemy swings and bolts pass; no `grace`). New rolled back fields, both in `STATE` and `COMBAT` with a `net/wire.gd` serializer: `revives` (u8: revives since the last respawn or rest; each makes the next bleed-out `Tuning.revive_shrink` times shorter, down to `revive_floor`) and `revive_progress` (counter, on the **reviver**: ticks it has held the use key beside a downed player). The progress lives with the player whose input drives it, so it resets in the reviver's own tick (let go, moving, an action, a hit) and only the lift itself touches the other player (`_mutate`). Input bit `Buttons.USE` 512 (the `interact` key, E; read in `GameClient._read_controls` in the FULL scope).
- Going down: `Downed.fall(p)` replaces the `health <= 0` lines at the end of `_take_hit` and `Status._hurt_player` (burn, poison and bleed ticks): `DOWNED` with statuses cleared when another standing player (not `DEAD`/`DOWNED`) is within `Tuning.downed_ally_range`, else `DEAD`. Downed: health 0, no action (`_keep_acting` stays busy), a crawl at `Tuning.downed_move` of the walk speed, no jump; `Downed.keep` turns it `DEAD` when the clock runs out or when no standing player is within range any more (the wipe: within a tick for all of them, whichever order the players tick in).
- Hits on a downed player (`SimPlayer._take`, which `_defend` and `PlayerBolts.catch` both call): the Warden's (`EnemyDef.Behavior.BOSS_WARDEN`) kill, everything else passes. While a standing player is near, a downed one is never a target: `Downed.fallen(p)` (DEAD or DOWNED) replaces the `action == DEAD` tests in `Enemy.nearest_player` (Mob, Warden, dummies) and `Mob.sense`, `Status.hit_player`/`tick_player` and the server's `Inventories._use` (no bandage), `_apply_heals` and `_apply_moves` (a travel or heal asked just before falling does not stand a downed player up). `Encounter._living_within` and `Spawner._players` keep counting a downed player (the fight does not reset while one waits for a lift); unchanged.
- Revive: `Downed.revive(p, buttons, wish, t)` after `_advance_action` in the reviver's step: with `USE` held, action NONE, no move input and a `DOWNED` player within `Tuning.revive_range`, `revive_progress` grows; at `Tuning.revive_time` the target stands (`Downed.lift`: health `revive_health` of `max_health()`, `invulnerable` for `revive_grace`, `revives` + 1, action NONE, flask charges as they were). A hit on the reviver (`Downed.struck`) resets its progress.
- `_respawn` and a finished rest (`Inventories._apply_heals`) reset `revives`.
- Graves (`net/graves.gd`) stay as they are: made on `DEAD` (a bleed-out too), nothing on a revive.
- Events: `EventLog.enemy_hit` notes "downed" instead of "death" when the hit felled into `DOWNED`; `Downed` notes "death" (bled out, finished, wipe) and "revive". `Party.announce` says "NAME is down", "NAME was lifted" and "NAME fell" (`_dead` becomes `_fallen`, the last action seen per peer).
- `data/tuning.tres` (`Tuning`): `downed_ally_range` 40, `downed_time` 30, `downed_move` 0.25, `revive_range` 2, `revive_time` 4, `revive_health` 0.35, `revive_grace` 2, `revive_shrink` 0.8, `revive_floor` 0.4. `Net.PROTOCOL_VERSION` +1.
- Tests: `tests/downed_test.gd` (alone: dies; with an ally: downed; the clock runs out: dead; a Warden hit while downed: dead, a mob's passes; a revive after the time: stands with the health and grace; letting go resets the hold; the second revive's clock is shorter; a wipe kills every downed player; enemies skip the downed while an ally stands; a status tick fells into `DOWNED`), `tests/wire_test.gd` (new fields), `tests/encounter_test.gd` (a downed player keeps the fight from resetting). Run `python tools/run_load_test.py` (rolled back state changed) and put the numbers in the commit.

### 2. Views, bots, close (Sonnet)

Files:

- `scripts/client/player_view.gd`: a `DOWNED` pose (`Death` clip held at its last third, or a crawl loop from `Crouch_Fwd` if UAL has one; check the clips), the reviver kneels (`Fixing_Kneeling` looped while `revive_progress` grows); `scripts/client/hud.gd`: dimmed screen and the bleed-out timer for the own player, a progress ring for the one reviving; `client/world_markers.gd` and `client/compass.gd` (`Compass.markers` extra) and `Minimap`/`MapPanel`: a marker with the timer over a downed ally (`Marks`, new kind beside the pings), a short call sound (`tools/make_sounds.py`, listed in `docs/RESOURCES.md`).
- `scripts/client/bot/bot_brain.gd` and `data/bots/*.tres`: a bot walks to a downed ally and holds the use key when no enemy is within `BotSkill` safety range; the party scenarios in `tools/scenarios/` expect fewer deaths; update their numbers after the suite run (`docs/PLAN.md` §8), and the boss's health scaling per player in the ring if the suite says party fights got too easy.
- Close: `docs/PLAYTEST.md`, `docs/PLAN.md` §6 and §8, `README.md` (the use key revives), `CLAUDE.md` "Where we are", `VERSION` minor +1, the next brief detailed.

## Out of scope

Revive items. Carrying downed players. Spectating after death.

## Pitfalls

- Revive progress is shared between two players' rollback ticks: it lives on the reviver, and the reviver changes the downed player's state only inside its own tick (the lift) and calls `_mutate`, as with enemies.
- A client predicts only its own player: the lift and a wipe read the other players' last known state there, so the server's correction may land a tick later. Nothing else depends on it.
- Party fights get easier: the boss's health scaling for the players in the ring may need a step up; let the suite say so.
