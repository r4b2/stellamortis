# M45 Living world

Status: Built (2026-12-09, v0.35.0), play-test pending.

## Goal

The world moves and breathes: trees and grass sway in the wind, water lies in the low ground, embers, motes and mist drift, and the light is tuned so the faceted look is moody instead of plain. This is the polish pass that makes the generated world feel finished.

## Depends on

M37 (scatter and ground cover), M44 (wind strength and direction, sky and light). M60 (Myrkfen) needs this milestone's water.

## Design

- **Wind sway** in `shaders/flat.gdshader`'s vertex function (the hook M36 left): displacement grows with height above the instance's base and with a per-vertex sway weight stored by the generators (trunk 0, limbs low, crown and blades high), phased by world position so a gust travels. Strength and direction come from `Weather` as global shader uniforms. No CPU work per instance.
- **Grass** bends away from players and enemies near the camera: positions of the nearest few bodies as a small uniform array.
- **Water** (`shaders/water.gdshader`, `scripts/client/water_view.gd`): flat-shaded, slowly moving facets, dark with a pale rim where it meets the ground (depth fade), reflections from the sky color only. Where water stands is a pure function of the terrain (below a realm's `water_level`, data in `RealmDef`), so the sim can use it later; in this milestone it is look only and the Barrowlands gets a few tarns and bog pools.
- **Ambient particles** per place and weather, pooled like `HitEffects`: embers at torches and the boss site, motes in old wood, low mist in hollows at dawn, leaves in a gale. The play-test of 2026-11-18 asked for basic particles: build these first in task 3.
- **Light pass:** rim light from the sky on faceted shapes, torch flicker and reach, shadow softness and SSAO strength chosen for flat shading (SSAO on facets can look dirty), fog color from the palette per phase, the glow threshold so only meaning colors bloom. Per `Graphics` preset; measured on the 1050 Ti.
- **Footing:** dust or splash puffs under feet by ground role, and footstep sounds by ground role (`Sounds`), now that the ground knows its role.

## Tasks

What M44 left for this milestone (built 2026-12-09): `Weather.at(realm, seed, seconds).wind` (0 to 1, calm 0.15, gale 1.0) is written every frame by `WeatherView.update` to the global shader uniform `wind` (`project.godot` `[shader_globals]`, a float). There is no wind direction yet. `SkyView.blend` gives the palette's fog color per phase (`Palette.sky` `fog_<phase>`), which the light pass reuses. `shaders/flat.gdshader` has a placeholder sway (per-material `wind_strength`, always 0, displacement by `VERTEX.y`) that task 1 replaces.

### 1. Wind and grass (Sonnet)

Files:

- `scripts/sim/weather.gd`: `static func wind_direction(realm, world_seed, world_seconds) -> float` (a yaw in radians in the walker's local frame, turning slowly from the same spells as `at`, pure, tested like `at`); `scripts/client/weather_view.gd` writes it as a second global, `wind_dir` (`project.godot` `[shader_globals]`, a vec3 in world space: the yaw turned into the player's tangent plane with `SimPlayer.frame`).
- `scripts/client/meshgen/mesh_kit.gd`: sway weights in `Mesh.ARRAY_TEX_UV` (x = weight 0 to 1; absent arrays read as 0, so every kind that does not set it stays still). A helper `MeshKit.sway(arrays, from_height, to_height)` sets the weight from height in the model (0 below `from_height`, 1 at `to_height`); `MeshKit.merge` and the level-of-detail code carry the UVs along (today they copy VERTEX, NORMAL and COLOR only: lines ~74 to 76 and ~409 to 421).
- The generators in `scripts/client/meshgen/kinds/` call `MeshKit.sway`: trees (pine, spruce, birch, oak, dead: trunk 0 below 3 m, crown high), grass, ferns, heather and bushes (blades and fronds high). Rocks, stones, logs, stumps, props and gear set nothing.
- `shaders/flat.gdshader`: `global uniform float wind; global uniform vec3 wind_dir;`; the vertex function moves `VERTEX` along `wind_dir` (in model space: `inverse(mat3(MODEL_MATRIX)) * wind_dir`) by `UV.x * wind * amplitude * sin(TIME * speed + phase)`, where the phase comes from the instance's world position (`MODEL_MATRIX[3].xyz`; MultiMesh instances have no per-instance uniform). The `wind_strength`/`wind_speed` material uniforms go. `flat_burn.gdshader` gets the same vertex code (dying models are not scatter, but keep them alike).
- Grass bends from bodies: `global uniform mat4 benders` (built: Godot has no array globals; each column xyz position, w radius) set by `GameClient` from the own player and the three nearest other players or awake enemies; only blades (`UV.x` > 0) within the radius bend away.

Tests (`tests/meshgen_test.gd`): every tree kind's vertices below 3 m have weight 0; grass, fern and heather have weights above 0; a kind with no sway (rock) has none or all 0; merging keeps the UVs. `tests/daylight_test.gd`: `wind_direction` is pure and changes slowly (no step over a few degrees per second).

Done when: checks green; a frame-time comparison on Ultra at the arrival with `--weather=gale` and `--weather=clear` (`STELLAMORTIS_FRAME_STATS=5`) within 1 ms; a short `--frames=10` burst shows trees and grass moving in a gale and still in calm; trunks do not leave their collision (`--show-collision`).

### 2. Water (Opus)

Files:

- `scripts/sim/realm_def.gd`: `@export var water_level := -1000.0` (meters from the sea-level radius; below the lowest ground means no water), set in `data/realms/barrowlands.tres` so a few hollows fill (find the value from the height distribution of `Terrain.height` over `Terrain.sample_directions`; a tarn or two in the first 500 m from the arrival, none at the arrival or the boss site).
- `scripts/sim/terrain.gd`: `static func is_water(realm, world_seed, direction) -> bool` and `water_depth(...) -> float` (pure; `Terrain.height` against `water_level`); the sim does not call them yet (M60 will).
- New `scripts/client/water_view.gd`: per terrain chunk (`TerrainChunks` streams the collision, `TerrainView` the look: hang it on the view side next to `TerrainView`'s chunk builds), the shell at `radius + water_level` cut to the cells where the ground is below it, built on workers like `TerrainView.pack`, one `MeshInstance3D` per chunk with water.
- New `shaders/water.gdshader`: flat facets moving slowly (vertex, by `TIME` and world position), dark color from the palette (a new role `water` in `scripts/client/palette.gd` `ROLES` and `data/palettes/barrowlands.tres`), a pale rim by depth fade, the sky's color as the only reflection, no screen-space refraction.
- `scripts/sim/scatter.gd`/`client/ground_cover.gd`: no trees, rocks or grass in water (a check of `Terrain.is_water` where points are made; `Scatter.points` is pure, so its test numbers change: update them in the same commit).

Tests (`tests/terrain_test.gd` or a new `tests/water_test.gd`): `is_water` is false at the arrival and at the boss site for seed 1234 and a few others; true at some point within 500 m for seed 1234; depth is 0 at the shore and grows inward; no scatter point stands in water.

Done when: checks green; screenshots of a tarn by day, at dusk and at night on Low and Ultra; frame time within 1 ms of before.

### 3. Particles, light, footing, close (Sonnet)

Files:

- New `scripts/client/ambient_effects.gd`: pooled `GPUParticles3D` like `HitEffects` (`scripts/client/hit_effects.gd`, `POOL`): embers at torches (`Arena._torches`) and the boss site (the M22 embers stay), motes under old trees, low mist in hollows at dawn (`Daylight.phase` DAWN), leaves in a gale (`WeatherView.state`). Build these first (the play-test of 2026-11-18 asked for them).
- The light pass: `scripts/client/sky_view.gd` (rim light from the sky color, fog per phase already there), `scripts/client/graphics.gd` (SSAO strength, shadow softness, glow threshold per preset), `scripts/sim/arena.gd` (torch energy, reach and flicker). Before and after screenshots at noon and midnight on Low and Ultra, with frame times.
- Footing: `scripts/client/player_view.gd` (`step_grass` at ~212 today): the ground role under the feet (grass, stone, earth, water from task 2) picks the footstep sound and a dust or splash puff from `AmbientEffects`.
- Close: `docs/PLAYTEST.md` (M45 items), `CLAUDE.md` "Where we are", `docs/PLAN.md` §6 and §8, `VERSION` minor +1, this file's Status, and the next brief's file level detail (M46).

Tests: `tests/ambient_effects_test.gd`: pools never grow past their size; the footing role at a few known spots (grass at the arrival ring's edge, stone on a ring stone's base).

Done when: checks green; the screenshots and frame times above; play-test items written.

## As built

The code is right where this brief differs: the sway code lives in `shaders/sway.gdshaderinc` (included by both flat shaders); `WaterView` is a builder the chunk jobs of `TerrainView` call (one grid of points for ground and water), not a node of its own; the water line is `min(water_level, ground around the arrival and the boss disc minus 0.5 m)`, so a seed with a low arrival has less water; a sun of real size (soft shadow edges) was tried and dropped (2.4 ms GPU on Ultra). Numbers and open items: `docs/PLAN.md` §8.

## Out of scope

Swimming, wading speed and anything else water does to the sim (M60). Fire spreading, destructible scatter. Volumetric clouds. Footprints.

## Pitfalls

- Sway moves vertices, not collision. Trunks must not sway where a player can see the gap to the collision cylinder: weight 0 below 3 m.
- `MultiMesh` instances have no per-instance uniforms without custom data: the phase comes from world position in the shader.
- Water on a round realm follows the sphere: the water surface is a shell at `radius + water_level`, not a plane.
- Every effect here is tempting to overdo. The art direction is muted: when in doubt, less.
