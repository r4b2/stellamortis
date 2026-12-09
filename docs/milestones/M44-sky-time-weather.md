# M44 Sky, time and weather

Status: Built (2026-12-09, v0.34.0), play-test pending.

## Goal

The world has a day: dawn, grey noon, dusk and a long night, with weather that drifts in and out per realm (mist, rain, wind; ash and still fog later). Light and sky follow the realm's palette, so the flat look holds at every hour.

## Depends on

M36 (palette), M37 (the ground and scatter the light falls on). World time exists since M23 (`WorldSave.world_seconds`).

## Design

- Time of day is a pure function of world time: `Daylight.at(world_seconds) -> phase` with a day of `Tuning` length (starting value 30 minutes, night a third of it). The server sends `world_seconds` at join and every 10 s (a reliable RPC in `net/net.gd`; protocol bump); clients advance it locally between. It is not rolled back and never decides anything in the sim in this milestone.
- Weather is a pure function too: `Weather.at(realm, world_seed, world_seconds) -> Weather.State` (`kind`, `strength`, `wind`), so every peer sees the same sky without syncing more than the time. Time is cut into spells (`Tuning.weather_spell` 600 s); each spell draws one kind from the realm's weighted table (`RealmDef.weather`, a `Dictionary[StringName, float]`) and fades in and out over `Tuning.weather_fade` of the spell at each end, so two spells meet at calm and nothing jumps. The Barrowlands has clear 4, mist 3, drizzle 2, rain 1.5, gale 1.
- `SkyView` (`scripts/client/sky_view.gd`; not `Sky`, a native class) owns the sun and moon lights, the sky shader's uniforms, fog and ambient light, and blends between palette entries per phase (`Palette` gains `sky_*`, `sun_*`, `fog_*` per phase). `Arena`'s environment setup moves into it.
- Effects are view-only: rain and drizzle as `GPUParticles3D` around the camera along local gravity, mist as fog density and distance, gale as the wind strength M45 reads. Sounds: rain and wind loops on the Ambience bus (`Sounds.ambience`).
- Nights must stay playable: a floor on ambient light, and torches matter. A setting for night brightness is not added unless the play-test asks.
- `--time=HOUR` and `--weather=KIND` boot flags pin both for screenshots.

## Tasks

### 1. Time and weather functions, sync (Opus) - built 2026-12-09

Built:

- `scripts/sim/daylight.gd` (`Daylight`, pure): `hour(world_seconds)` (0 to 24, world second 0 is `Tuning.day_start_hour` 8, so a new world starts in the morning), `phase()` (`Daylight.Phase` NIGHT, DAWN, DAY, DUSK), `progress()` (0 to 1 through the current phase), `light()` (0 at night, 1 by day, ramps through dawn and dusk). Night is `Tuning.night_share` (a third) around midnight, dawn and dusk `Tuning.twilight_hours` (1.5) each: night 20 to 4, dawn 4 to 5.5, day 5.5 to 18.5, dusk 18.5 to 20.
- `scripts/sim/weather.gd` (`Weather`, pure): `at(realm, world_seed, world_seconds) -> Weather.State`, `Weather.KINDS` (append only). Clear always has strength 0; `wind` is `Tuning.calm_wind` (0.15) blended to `Tuning.weather_wind[kind]` (mist 0.05, drizzle 0.3, rain 0.5, gale 1.0) by strength. A spell's peak strength is drawn in `Tuning.weather_peak_min` (0.5) to 1. A realm with an empty table is always clear.
- `RealmDef.weather`; `Tuning` groups "Daylight" and "Weather" in `data/tuning.tres`.
- `Net.world_time(seconds)` (reliable, protocol 36): `GameServer` sends `Looting.world_seconds` right before `Net.world` on join and every `GameServer.WORLD_TIME_EVERY` (10 s) to every player. `GameClient.world_seconds` takes it and runs on with `_process` delta between; `GameClient.world_time_heard`. A bot does not pass `_check_bot` before it heard the time (the network test covers the RPC).
- Tests `tests/daylight_test.gd`: start hour and period, night is a third, phase order, light without jumps, a joiner's clock against the server's, same inputs same weather, kinds from the realm's table (all of them show over 400 spells), weather fades (no step over 0.02 per second, spells meet at calm), seeds differ, an empty table is clear.

### 2. Sky and light (Sonnet) - built 2026-12-09

Built as below, with these details: `SkyView.update(point, world_seconds, delta)` replaces `Arena.follow_up` (`GameClient._process` calls `_world.arena.sky.update`, `Arena.sky` is null headless); `Arena._add_environment` only makes the `SkyView` and keeps `environment` and `sun` as its. The sun's path is set by `SkyView.SUN_TILT` (55 degrees from the zenith toward the south), stops at `SUN_MAX_ANGLE` (80 degrees from noon) so it never lights from below, and the light fades out over `SWITCH_HOURS` (0.25 h) each side of the switch between moon and sun (`SkyView.switch_fade`). `Daylight.bounds()` is public for it. Day entries are muted (ambient 1.25, sun 1.8, `ambient_floor` 1.2). Frame times (`STELLAMORTIS_FRAME_STATS=5`, the arrival, 1280 by 720, GTX 1050 Ti): Ultra 18.2 ms at noon, 19.2 ms at midnight (21.1 ms before the change at night); Low 15.6 and 15.9 ms. Screenshot runs need `--delay=40` now and then: the join took longer than 25 s in half of the runs.


Files:

- New `scripts/client/sky_view.gd` (`SkyView`, a `Node`; client only, made by `Arena._add_environment` when `visual`). Moves in from `scripts/sim/arena.gd`: the light, the sky material and the `Environment` (`_add_environment`'s body), `follow_up` and its constants (`MOON_LIGHT`, `MOON_ROTATION`, `PLANET_DIRECTION`, `MOON_FOLLOW`). `Arena.environment` and `Arena.sun` stay as references to `SkyView`'s, so `scripts/client/graphics.gd` (lines ~70 and ~107) does not change. `Arena.follow_up` forwards to it or `GameClient._process` calls it directly (one caller).
- One `DirectionalLight3D` is the sun by day and the moon by night (two directional lights with shadows cost too much): its direction comes from `Daylight.hour` (the sun's path in the walker's local frame, as `follow_up` builds it today; at night the moon's fixed `MOON_ROTATION`), and changes over at the darkest point of dawn and dusk, where `Daylight.light` is 0, so the jump is never seen. Its direction moves in steps of `SkyView.SUN_STEP` (0.5 degrees; Pitfalls: cascades shimmer).
- `scripts/client/palette.gd`: `@export var sky: Dictionary = {}` of `"<key>_<phase>"` (phase `night`, `dawn`, `day`, `dusk`) to a Color for the keys `sky_top`, `sky_horizon`, `sun`, `ambient`, `fog`, and `@export var sky_numbers: Dictionary = {}` of `"<key>_<phase>"` to a float for `sun_energy`, `ambient_energy`, `fog_density`; plus `ambient_floor` (night stays playable). Today's numbers in `_add_environment` are the `night` entries, so night looks as it does now. Values in `data/palettes/barrowlands.tres`: grey northern day, cold blue night, a short dim amber at dawn and dusk (amber is not a meaning color here, keep it dull).
- `static func SkyView.blend(palette, world_seconds) -> Dictionary` (pure): NIGHT and DAY take their entries; DAWN goes night to dawn to day by `Daylight.progress` (dawn's entry at 0.5), DUSK day to dusk to night. `SkyView.update(world_seconds)` applies it to the light, the shader, ambient and fog.
- `shaders/space_sky.gdshader`: `uniform float day` (0 to 1, `Daylight.light`), `uniform vec3 sky_top` and `sky_horizon`; stars and nebula fade out by day into the sky gradient; the moon-planet stays, faint by day.
- `scripts/client/game_client.gd`: calls `SkyView.update(world_seconds)` every frame. `var time_pin: Variant = null` (an hour): when set, `world_seconds` is `Daylight.seconds_at(hour)` and server updates are ignored. `scripts/boot/main.gd`: `--time=HOUR` (solo passes nothing on: it is the client's view). `Daylight.seconds_at(hour) -> float` (the first world second with that hour) is added in `scripts/sim/daylight.gd` with a test.

Tests `tests/sky_test.gd`: the palette has every sky key for every phase; `blend` is continuous over a day (steps of `day_length / 2400`, no color channel moves more than 0.05 per step); `ambient_energy` never under `ambient_floor`; `Daylight.seconds_at(h)` gives back `h`.

Done when: checks green; screenshots `--seed=1234 --time=H --screenshot=PATH` at 6, 12, 19 and 0 on `--graphics=low` and `--graphics=ultra` (eight); frame time at noon and midnight within noise of today's (`STELLAMORTIS_FRAME_STATS=5`).

### 3. Weather effects and sound, close (Sonnet) - built 2026-12-09

Built as below, with these details: `Weather.make(kind, strength)` builds a state (also the pinned one; `Weather.at` uses it). `WeatherView.update(point, up, world_seed, world_seconds, eye, sky)` runs from `GameClient._process` before `SkyView.update`; `current`, `rain_ratio` and `rain_basis` are its pure parts. Drops: 6000 at full rain (`RAIN_AMOUNT`), boxes of 2 by 60 cm, lit per vertex (unshaded ones glared white at night), `local_coords` off so they keep falling where they started. `SkyView.fog_density(hour, mist, boost)` clamps to at least the hour's density (thinner fog would show the curve) and at most `FOG_CAP` 0.04; the palette's `fog_density_mist` is 0.03. `SkyView.overcast` (the weather's strength) fades stars and nebula (gone from 0.6): rain under a starry sky looked wrong. `Sounds.ambience(player, wind)` raises the wind loop by up to `GALE_GAIN_DB` 8 dB; `Sounds.weather` plays `rain` (drizzle at half) or `gale` at `WEATHER_DB` -14. The gale has no look of its own until M45 reads the `wind` global. Frame times on Ultra at the arrival: clear 18.2 ms at noon; rain 17.8 ms at noon, 18.0 ms at midnight; mist 17.8 and 17.6 ms.


Files:

- New `scripts/client/weather_view.gd` (`WeatherView`, a `Node3D` child of `GameClient`, not made headless): each frame `Weather.at(realm, world seed, GameClient.world_seconds)` for the realm the player is in (`Layout.realm_at`). Rain and drizzle: one `GPUParticles3D` that follows the camera, its basis from the player's `up` (not world down), `amount_ratio` from strength (drizzle at a third), `cast_shadow` off. Mist: `SkyView` gets a `fog_boost` (0 to 1) that raises fog density toward the palette's `fog_density_mist`, never past `SkyView.FOG_CAP` (the horizon must not show, §4.8). Gale and every kind: `RenderingServer.global_shader_parameter_set(&"wind", wind)`, declared in `project.godot` `[shader_globals]`, for M45.
- `tools/make_sounds.py`: `rain` and `gale` loops in `game/assets/sounds/synth/` (synthesized, no new third-party files). `scripts/client/sounds.gd`: `Sounds.weather(player, kind, strength)` on a second `AudioStreamPlayer` on the Ambience bus, volume by strength (silent when clear or mist); the wind loop of `Sounds.ambience` gets louder with `wind`.
- `scripts/boot/main.gd` and `GameClient`: `--weather=KIND[,STRENGTH]` (`weather_pin`) pins the view's weather for screenshots.
- `docs/PLAYTEST.md` (M44 items), `CLAUDE.md` "Where we are", `docs/PLAN.md` §6 and §8, `VERSION` minor +1, this file's Status, and the file level detail of `docs/milestones/M45-living-world.md`.

Tests `tests/weather_view_test.gd`: the fog density `SkyView` applies stays at or under `FOG_CAP` for every kind, strength and hour; the rain emitter's axis is the given `up` on a round realm (two ups, two axes); a pinned weather wins over `Weather.at`.

Done when: checks green; screenshots of each kind at noon and at night (`--weather=KIND --time=H`); the frame time with rain on Ultra within 1 ms of clear.

Play-test items for `docs/PLAYTEST.md` under "M44 Sky, time and weather" (task 3 writes them, tasks 2 and 3 add what they could not judge):

- [ ] A whole day (30 minutes) on the moor: dawn and dusk read as such, noon is grey and northern, the night is dark but you see the ground and enemies; torches matter at night.
- [ ] The sun and the moon move without jumps; shadows do not shimmer as the sun moves.
- [ ] Mist, drizzle, rain and gale come and go without popping; rain falls along your local down wherever you stand on the realm; the horizon never shows in mist.
- [ ] Rain and gale sound right and are not too loud; clear weather is quiet.
- [ ] Two players see the same time and weather (join a friend mid-day).

## Out of scope

Weather or darkness that changes gameplay (wet, cold, enemies by night): later, if wanted, as sim rules. Seasons. Clouds as geometry. Other realms' weather tables (their milestones add data).

## Pitfalls

- `Sky` and `Environment` are native classes: no `class_name` or `enum` of ours may take those names.

- Rain falls along local gravity, not world down: on a round realm the camera's `up` decides.
- Fog already hides the realm's curve (§4.8); weather must never lower fog so far that the horizon shows.
- Shadows from a moving sun make cascades shimmer on flat-shaded ground: step the sun in small jumps and measure.
- A solo server pauses world time when it exits; clients must take the server's time, never their own clock.
