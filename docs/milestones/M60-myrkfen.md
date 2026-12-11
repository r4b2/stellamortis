# M60 Myrkfen

Status: built 2026-12-11 (v0.50.0, protocol 55), play-test pending.

## Goal

The second realm, behind the Warden's gate: a drowned moor under low gravity. Long floating jumps, fog, black water, dead trees, and enemies built around the gravity. It ends with the drowned jotun and gives the tier 2 gear.

## Depends on

M58 (gear tier 1, recipes, resource nodes). File level detail below (2026-12-10).

## Design

- `RealmDef` `myrkfen`: gravity about 3.5 m/s² (jumps carry 3 times as far, bolts fly flat), its own seed salt, biome and arrival. Gate open while `warden_fallen`.
- Biome: low ground under shallow black water (wading slows; deep pools are not swimmable yet: they are avoided by terrain shaping), reed, dead birches, hanging fog, pale lights. Water is a view plus a slow zone in the sim (`Terrain.height` below a water level).
- Enemies: the leaping drowned (melee, long low-gravity leaps: uses M22's leap), the bog wight (ranged, lobbed spit that leaves a slowing pool for a few seconds), the wisp (floats toward a player and bursts; kill it at range or roll away). Camps mix them. The wisp is particles and a light around a small generated core (`docs/STYLE.md`); the drowned and the wight are M40 bodies with their own parameters and gear. The realm gets its own palette (`data/palettes/myrkfen.tres`), tree and cover generators (M37's kit) and M45's water.
- Resources: resin (dead trees), bog iron (nodes in the water). Tier 2 recipes, two sets, perk tree tier 2 (unlocks with the level cap).
- Boss: the drowned jotun, a giant (Warden scale or larger) at a boss site on an island. Hurls rocks on long arcs that leave no safe standing still, a wading sweep, and in phase 2 a wave that must be jumped (low gravity makes it a long jump). Sets `jotun_fallen`.

## Code as it is (what the tasks hook into)

Detailed on 2026-12-10 by M58's last task, against main at M58 (v0.47, protocol 52). Re-checked on 2026-12-11 against main at M53 (v0.48, protocol 53; M53, M56, M57, M58 built): the corrections are folded in below and listed under "Re-check". The code wins where it differs.

- Realms: `RealmDef` (`sim/realm_def.gd`, `data/realms/barrowlands.tres`): `id`, `center`, `radius`, `gravity`, `seed_salt`, `biome` (read by nothing yet), `arrival`, `north_pole`, `weather`, `boss_flag`, `water_level`, and the height shape (`moor_*`, `hill_*`, `ridge_*`). `Layout.realms()` loads only Barrowlands: append `myrkfen` (order is part of saves: `ResourceNodes` keys carry the realm's index, `Spawner`/`Encounter` go by it), give it a `center` far enough that the two `reach()` never overlap. `Layout.gravity_zones()` already makes one zone per realm from `RealmDef.gravity`.
- Gate: `Layout.portals()` is empty (`_portals`, cleared with the seed); `Portal` has `needs_flag`, `realm`, `to`, `facing`, `up`; `Layout.portal_at`, `arrival_point`; `Arena.add_seeded_portals` and `add_arrival_solids` build what `portals()` returns; `SimPlayer._use_portal` (rolled back, bumps `respawns`). Add the Barrowlands gate "To Myrkfen" (`needs_flag` `warden_fallen`) and the way back at Myrkfen's arrival, from `Layout.arrival_spot` like `station_post`, clear of the stations (±10 m right) and the shrine (14 m right).
- Terrain and water: `Terrain` (`sim/terrain.gd`) is pure in (realm, seed, direction); `Terrain.Field.water_line`/`water_depth`, `Terrain.is_water` exist (M45) and the sim does not read them: the wading slow belongs in `SimPlayer.step`'s move scale (a `Tuning` number, no new rolled back field: it is a pure function of the position). `sim_player.gd` is at about 975 lines: put the rule in a small helper like `StepUp`/`Sneak`. `WaterView` (`client/water_view.gd`) draws any realm with a `water_level`; `ARRIVAL_DRY` keeps the arrival dry.
- Scatter: `Scatter._kind` reads height, slope and forest noise with Barrowlands constants; `biome` picks nothing. Myrkfen needs a biome branch (reed, dead birches, the pale lights) that leaves the Barrowlands branch byte for byte the same (the `gathering_test` hash and `Scatter.VERSION` 1 guard it: a changed Barrowlands list forgets every saved felled node). New `Scatter.Kind`s are appended after `SHRINE`; `ResourceNodes.def_of(kind)` maps kinds to `NodeDef`s (trees by `kind % 3` only below `Kind.ROCK`: append resin trees and bog iron explicitly). Each new solid kind needs `data/scatter/<kind>.tres` and a generator (`Generators._builtins`).
- Look: `Palette.of(realm.id)` loads `data/palettes/<id>.tres` (`TerrainView`, `SkyView` follow the realm; `Arena`, `ObjectsView`, `ShrinesView`, `Gear.REALM`, `ItemIcons.REALM` use the first realm's palette). `SkyView` takes fog and light per realm and phase.
- Enemies: `EnemyDef.Behavior` NONE, DUMMY, MELEE, RANGED, BOSS_WARDEN; `AttackDef.leap` (melee leaps, landing as the windup ends) and `bolts` (shots in the shooter's bolt slots, `Enemy.make_bolts`, `_fire`, `_fly_bolts`); a lobbed shot and a ground area are new: an area is a fixed slot set on `Enemy` (`STATE`, `net_bolts`, `wire.gd`, `tests/wire_test.gd`, the 508 byte cap). `Mob.sense`/`sees`/`noise` (M49), statuses (`Status`, M50: a slowing pool can be FROST buildup or a move scale of its own), `Spawner.RECIPES` is one table for every realm: make it per realm (`RealmDef` or a table keyed by id).
- Pool and bosses: `World.POOL` 20, `Spawner.FIRST_SLOT` 1 with `assert(Layout.realms().size() <= Spawner.FIRST_SLOT)` in `World._add_pool`: a second realm needs `FIRST_SLOT` 2, which leaves 18 spawner slots (the load test held only 20 slots in M21: measure again). `Encounter` is per realm already (`World.encounters`, `Encounter.of(node, realm_id)`), `BossSite.at(realm, seed)` is pure; the jotun is a new `Behavior` with its own static class like `Warden`.
- Gathering (M58): `NodeDef` (`data/nodes/`), `ResourceNodes`, `Gathering` (server hits, felled diff, regrowth), `Recipe` (`data/recipes/`, `Recipe.IDS` append only, `needs_flag`), `Crafting`, stations only at the Barrowlands arrival (`Layout.STATIONS`). Tier 2 recipes use `needs_flag` `jotun_fallen` or `warden_fallen`; tier 2 tools are `ItemDef.tool_tier` 3 for nodes of tier 3.
- Levels and perks (M57): `Levels.cap` is 10 plus 10 per world flag; perk tree tier 2 is more `Perk`s in the existing trees with a level requirement.

### Re-check (2026-12-11, v0.48, protocol 53)

- `sim_player.gd` is at 991 lines and `game_client.gd` at 986: the wading rule, the area check and any portal rule go in helpers (one call each in `SimPlayer.step`/`_defend`).
- Gates: nobody fills `Layout._portals`; `Layout.set_world_seed` clears it. Build the gate pair there (after the seed is set), so every peer and every test that sets a seed has them; tests that add their own gate behind the arrival (`scatter_collision_test`) must use the real one. `SimPlayer._use_portal` runs for every action but DEAD: a DOWNED player (M56) must not pass (`Downed.fallen`).
- Bosses: `World._add_pool`, `World._post_bosses` and `Encounter.restore_cleared` hard-code the kind `&"warden"`: a realm names its boss kind (`RealmDef.boss_kind`). `Behavior.BOSS_WARDEN` is tested as "is a boss" in `Enemy.phase_2`/`_start_unaware`, `Downed.struck`, `EnemyView` and `BotBrain`: make that one helper (`EnemyDef.is_boss()`) before adding the jotun's behavior.
- Water shaping: `Field.water_line` drops under the lowest ground around the arrival and the boss disc. On a wet realm a low arrival or a boss site on a bog floor would dry the whole realm, and nothing bounds the depth. Myrkfen needs three shape numbers on `RealmDef` that are off for the Barrowlands (its `Terrain.fingerprint` must not move): a floor (ground never lies deeper than that under `water_level`), a rise that keeps the arrival above water, and a lift that makes the boss disc an island.
- Scatter: `ScatterShape.of_kind` loads `data/scatter/<kind>.tres` for every `Scatter.Kind` (a non-solid kind has `solid = false`), and `TerrainView` generates every kind for every realm (a second realm doubles the client's kit work at load). `_candidates` drops every point under the water line: bog iron in the water needs a Myrkfen exception. Reeds are ground cover (`GroundCover`, view only), not scatter.
- Enemy state: `net_combat` is `_pack_state()` then `_pack_bolts()`, and `_unpack_bolts` reads the rest. Area slots go after the bolts (`_unpack_bolts` returns its length), with `Wire.PackedVectors`/`PackedCounters` serializers like the bolts.
- Scenarios reach Myrkfen with `--spawn` at a Myrkfen camp (no world flag needed); the gate itself is covered by tests.

## Tasks (file level)

1. **Realm and biome (Opus for the wading rule, Sonnet for the rest).** `data/realms/myrkfen.tres` (gravity 3.5, `water_level`, `biome` `myrkfen`, `boss_flag` `jotun_fallen`, weather), `Layout.realms()`, the gate pair in `Layout.portals()` and `Arena`, `Spawner.FIRST_SLOT` 2, the wading move scale (a helper beside `SimPlayer.step`, `Tuning`), the Myrkfen branch of `Scatter._kind` (Barrowlands unchanged, the hash test), new scatter kinds with shapes and generators, `data/palettes/myrkfen.tres`, `SkyView` fog. Tests: the gate opens only with the flag; wading slows on every peer the same; the Barrowlands scatter hash is unchanged; Myrkfen's arrival and boss disc are dry. Screenshots of the arrival and the moor.
2. **Enemy kinds (Opus for behaviors, Sonnet for defs and looks).** As above: lobbed shots, the rolled back ground area slots, the wisp's burst, defs, attacks, looks (`EnemyView`, M40 bodies), sounds, `Spawner.RECIPES` per realm. Tests for each behavior; the load test with `FIRST_SLOT` 2.
3. **Resources and tier 2 (Sonnet).** Resin trees and bog iron (`Scatter.Kind`, `ResourceNodes.def_of`, `data/nodes/`), items, recipes with `needs_flag`, two sets with set perks (`perk_data_test`), perk tree tier 2.
4. **The drowned jotun (Opus).** As above. Then detail M61's brief and close the milestone.

## Tasks (goals)

1. **Realm and biome (Sonnet).** `RealmDef`, terrain shaping parameters for the biome, water view and wading zone (the zone is sim: Opus reviews it), scatter, fog and light, ambience. Screenshots.
2. **Enemy kinds (Opus for behaviors, Sonnet for defs and looks).** Lobbed shots that leave a ground area (enemy bolt slots plus a rolled back area slot), the wisp's burst, defs, attacks, looks, sounds, camp recipes. Tests for each behavior.
3. **Resources and tier 2 (Sonnet).** Nodes, items, recipes, two sets with set perks, perk tree tier 2.
4. **The drowned jotun (Opus).** Boss behavior, site, health scaling, tests like `encounter_test.gd` (each move, phase 2, the flag, the gate). Then detail M61's brief and close the milestone.

## Out of scope

Swimming and boats. Weather.

## Pitfalls

- Low gravity changes every arc: enemy bolts aim with `Gravity.sample` already; check lobbed shots and leaps land where the telegraph says.
- Ground areas left by shots are rolled back state: fixed slots, like bolts, never spawned nodes.
- Players can jump very far: `TerrainChunks.LOAD_RADIUS` must still cover a sprint jump.
