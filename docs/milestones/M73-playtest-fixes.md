# M73 Play-test fixes

Status: built (2026-12-12, v0.53.0), play-test pending.

## Goal

What the play-test of 2026-12-11 (v0.50) found wrong gets fixed before anything new: the stations can be used with the mouse, the crossbow reloads, a shot enemy fights back, the sun and the particles stop giving away the camera and the clock, the wind is quieter, and a new player finds the workbench and knows what it wants.

## Depends on

M67 (built, v0.52). The five tasks are independent of each other and touch different files; they can run side by side. Causes were traced in the code at v0.52 (line numbers from then).

## Tasks

### 1. HUD and input (Sonnet)

Files: `scripts/client/game_client.gd`, `scripts/client/hud.gd` (`HINT`, `Crosshair`), `scripts/client/marks.gd`, `scripts/client/world_markers.gd`, `scripts/client/compass.gd` callers, `scripts/client/settings.gd`, `scripts/client/settings_panel.gd`.

Steps:

- **Cursor at stations.** `StationPanel.open()` makes the mouse visible, but `GameClient._unhandled_input` has no `_hud.covering()` guard (station, character panel, piece wheel): the catch-all mouse press (about line 977) captures the mouse again and the mouse look (about line 923) turns the camera behind the panel. Guard both with `not _hud.covering()`, like `_pause`/`_panel`/the emote wheel. Check the K panel and the piece wheel too.
- **Crosshair dot.** The `Crosshair` (`hud.gd`, shown only with the crossbow) gets a `dot` mode: a 2 px dot at the screen center whenever `Settings.crosshair` is on and the crossbow ring is not shown. The ping ray and `BuildView` aim through that point.
- **Key hints.** `HINT` packs several bindings per line; write one binding per line, keep the label as a member and show it only while `Settings.hints` is on (default on). Both settings follow `Settings.marks` (static var, load, save) and get a check box in `SettingsPanel`.
- **Own grave.** Drop the on-screen grave marker (`WorldMarkers._draw_grave`); put the own grave into `Compass.markers`' `extra` (bone color, "your grave") from `ObjectsView.own_grave()`; the map keeps its grave mark. The grave's ring stays.
- **Pings.** `ping()` casts from the camera, which sits 4.5 m behind the player, so anything between camera and player is hit first, enemies are hit by their physics capsule, and loot has no collider. Cast from the player's head along the camera's aim (the point under the screen center), take enemies by `Combat.enemy_on_segment`, and pick the loot nearest the ray segment. Move `ping()` into `Marks` while at it: `game_client.gd` is near gdlint's 1000 lines.

Tests: a station open plus a mouse press keeps `Input.mouse_mode` visible (`tests/` with the panel opened by hand); `Settings` round-trips `crosshair` and `hints`; the ping picks an enemy behind a tree trunk on the camera's side and not the trunk.

Done when: screenshots of the dot, the hints in rows and hidden, the compass with the grave; checks green.

### 2. Combat (Opus)

Files: `scripts/sim/weapon_type.gd`, `data/weapons/crossbow.tres`, `data/weapons/bow.tres`, `scripts/sim/sim_player.gd` (`SHOOT`, `DRAW`), `scripts/sim/mob.gd`, `scripts/boot/main.gd`, `scripts/net/game_server.gd`.

Steps:

- **Crossbow reload.** Today a shot waits only `Tuning.shoot_recover` 0.3 s and a one-tick draw fires (10.8 damage), about three shots a second. Add `WeaponType.reload` (crossbow about 1.1 s, bow 0) to the `SHOOT` wait, and a minimum draw (`WeaponType.min_draw`) below which a release cancels instead of firing. The HUD's charge ring shows the reload. Bots (`BotSkill`, `BotBrain` ranged) wait for it.
- **A shot enemy fights back.** `Enemy.take_hit` sets `ALERTED`, but `Mob._target` only looks within `notice` (16 m) and the leash (24 m), so a shooter farther away is no target, and `Mob.tick` drops `ALERTED` to `SUSPICIOUS` on the same tick when the enemy stands at its post (about line 47). Use the rolled back `quiet_time` as "hit recently" (about 5 s, `EnemyDef` or `Tuning`): while it lasts, `_target` searches out to the shooter (twice the leash or the bolt's origin), the leash check and the calm-down branch are skipped, and camp mates within `call_radius` are alerted at once (not only every `Mob.SENSE_EVERY`). Bosses are unchanged.
- **`--debug-gates`.** For testing, every realm gate open from the start: `main.gd` passes the flag to the server, which calls `Encounter.restore_cleared()` on every encounter right after `WorldSave.restore` (about line 139 of `game_server.gd`), before any player joins, so every peer sees the gates open (opening them on the server only would rubber-band travel). The bosses count as fallen and the world save keeps that: use a throwaway world. Add it to `CLAUDE.md` "Boot".

Tests: `ranged_test.gd` (no second bolt before the reload; a tap does not fire); a new mob test: a bolt from 40 m makes a camp chase the shooter and its mates join; `--debug-gates` opens the Myrkfen and Jarnfell gates on a client. `python tools/playtest.py --suite`, numbers in `docs/PLAN.md` §8. No new rolled back state (`quiet_time` exists), so no protocol bump unless a field is added.

### 3. Look and sound (Sonnet)

Files: `scripts/client/sky_view.gd`, `scripts/client/ambient_effects.gd`, `scripts/client/weather_view.gd`, `scripts/client/sounds.gd`, `scripts/client/settings.gd`, `scripts/client/settings_panel.gd`, `scripts/client/map_panel.gd`, the world load in `game_client.gd`.

Steps:

- **Shadows tick.** `SkyView.light_basis` snaps the sun to `SUN_STEP` 0.5°, about every 3 s of a 1800 s day: the shadows jump like a clock hand. The snap is there against cascade shimmer. Try much smaller steps (0.02° to 0.05°) and check shimmer on Low and High with a `--frames` burst at `--time=` dawn and noon; if steps of any size shimmer, keep the motion and soften the shadow (`shadow_blur`, normal bias) instead.
- **Particles.** `AmbientEffects` moves its emitters to the camera every frame, so motes (±14 m, 60), leaves (±12 m, 90) and mist spawn only around the player and read as a bubble that follows. Snap the emitter positions to a coarse world grid (about 16 m), widen the boxes (motes about 35 m), halve the motes and leaves and lower their alpha. Rain (`WeatherView`, 6000 drops in ±22 m) scales by the graphics preset like the other emitters.
- **Wind.** `Sounds.ambience` plays the wind loop at `WIND_DB` -18 plus up to `GALE_GAIN_DB` 8, and `Sounds.weather` adds a gale loop on top. Lower both (about -26 and 4) and play one wind layer in a gale. Add volume sliders per bus (Effects, Ambience, UI) to `Settings` and `SettingsPanel`, applied in `Sounds.apply_volume` with the master.
- **Map hitch.** The first open of the big map runs `Spawner.points` for the camp markers on the main thread (`MapPanel._follow`). Start it on `WorkerThreadPool` when the world is built (its cache is locked already) and draw the camps once it is done.

Done when: before and after `--frames` bursts of the shadows; screenshots of the particles near and far; the first map open shows no spike in F3's frame graph (frame times in the commit message); play-test items for the wind and the sliders.

### 4. Poses and water (Opus)

Files: `scripts/net/party.gd` (`EMOTES`), `scripts/client/player_view.gd` (`_locomotion`, `_footsteps`), `scripts/client/shrines_view.gd`, `data/realms/barrowlands.tres`, `scripts/sim/realm_def.gd`, terrain and boss site tests.

Steps:

- **Rest.** The rest emote is `Crouch_Idle` (UAL's sit wants a chair). Sit on the ground: `Sitting_Idle_Loop` with the model lowered by the chair's height while it plays, or `Fixing_Kneeling` held; pick by screenshot.
- **Hail.** `Idle_Rail_Call` leans on a rail that is not there. Swap the clip (`Interact`, `Yes` or a part of `Spell_Simple_Enter` through `play_timed`); `emote_test.gd` checks the clip exists.
- **Wading.** In water `PlayerView._locomotion` plays the jog in slow motion. Loop `Walk` while `Mire.wade_depth` of the feet is over about 0.2 m, at the walk clip's own speed, and splash more often.
- **No swimming (decided 2026-12-11).** The Barrowlands has `water_level` -7 and no `water_floor`, so the tarns are deep and players walk on their bottom under water. Give it a `water_floor` like Myrkfen (1.0) and Jarnfell (0.8), so every realm's water is only waded. `Terrain.Field._wet` already handles it; check that the arrival, the boss disc, shrines, camps and gates stay dry under several seeds and that collision stays the same on every peer. The `realm_def.gd` comment says swimming is not built: make it say it is not planned.

Tests: `boss_site_test.gd`, the terrain and spawner tests under seeds 1234 and two others; a test that no Barrowlands point is deeper than `water_floor` plus a margin. Screenshots of the rest, hail and wading; the tarn (`--seed=1234 --spawn=2430,993,1825.5 --look=-100,-15`) before and after.

### 5. Crafting onboarding (Sonnet)

Files: `scripts/client/crafting_view.gd`, `scripts/client/station_panel.gd`, `scripts/client/item_tooltip.gd`, `scripts/client/hud.gd` (`HINT`, after task 1 or merged with it), compass, minimap and map markers (`Compass.markers` extra, `Minimap`, `MapPanel`).

Steps: the player did not know how to craft. The prompt "E  the workbench" shows only within `Recipe.REACH` 3 m, nothing points at the stations, and nothing says where materials come from.

- Workbench and smithy (and built stations of M67 near the player) on the compass, minimap and map.
- A name label over each station from about 15 m, the E prompt within reach as now.
- A crafting and gathering line in the hints ("E at a station: craft", "Axe on trees, pickaxe on stone and ore").
- Locked recipe rows say why ("Needs: the Warden slain", from the recipe's flag).
- Material tooltips name their source (`ItemTooltip`: from the `NodeDef`s that drop it: "From pine and oak, with an axe").

Tests: the tooltip source text for wood, stone and iron ore; a locked recipe's reason. Screenshots of the station labels and the tooltip.

The last task to land closes the milestone (`docs/milestones/README.md`) and details M74's brief to file level.

## Out of scope

Swimming (decided against). Sheathing weapons and holstering during emotes (M74). The jump attack (M74). A tutorial or a recipe book.

## Pitfalls

- The sun snap was added against shadow shimmer: judge the fix by moving frames, not by one screenshot.
- Particles snapped to a grid jump when the grid cell changes if the emitter restarts: move the emitter, never restart it.
- The enemy alert change touches every camp: run the suite and compare `camp_party_*` rates with §8 before pushing.
- `water_floor` changes the ground for existing worlds; nothing is saved per terrain point, but felled nodes are keyed by scatter index per chunk (`Scatter.VERSION`): if the scatter of wet chunks changes, raise `Scatter.VERSION` or check that felled keys stay valid.
- `game_client.gd` is near gdlint's 1000 lines: move code out, never in.
