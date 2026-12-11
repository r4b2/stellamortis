# M62 Skyshards

Status: planned.

## Goal

The fourth realm, behind the forge king's gate: a broken land hanging in the night sky. Many small rocks, each with its own pull, joined by launch stones. This is the one place that is meant to feel small and strange underfoot; it brings back the PoC's asteroid and jump pads as a whole realm.

## Depends on

M61. File level detail below (2026-12-11, by M61's last task, against M61 at v0.51, protocol 56).

## Design

- Not a `Terrain` sphere: a seeded cluster of 15 to 25 shards (radius 15 to 60 m, point gravity each, as the PoC's asteroid: `GravityZone.sphere`, `Layout.pad_at`, `JumpPad`), spread over a few hundred metres. `ShardField.shards(seed)` and `ShardField.pads(seed)` are pure functions; pads come in pairs that are tested to land (a simulated launch per pair at generation, as `tests/asteroid_test.gd` does by hand).
- Shards are small enough to build whole at load: displaced spheres with collision, no streaming.
- Biome: pale rock, frost, old runestones, the launch stones as carved rings that glow blue (the gate color: travel).
- Enemies: sentries (ranged, hold a shard and shoot across the gap: bolts bend through two gravity fields), frost draugr (melee, pull players off balance at the edge), and flyers if a Blender-scripted model in the game's look (`docs/STYLE.md`, like M40's bodies) holds up (a flyer needs movement outside `_walk`: decide in the brief detail whether it is worth it).
- Resources: sky iron; tier 4 recipes and sets.
- Boss: fought across three shards. It leaps between them, and the players follow by pad; one shard breaks away in phase 2.

## Code as it is (what the tasks hook into)

- Realms: `Layout.realms()` loads `["barrowlands", "myrkfen", "jarnfell"]` (append only: node keys, encounters and shrines go by the index). Every `RealmDef` is a `Terrain` sphere, and these loop over `Layout.realms()` assuming one: `World` (`_add_pool`, `_post_bosses`, the pinned chunks in `build`), `TerrainChunks` (collision streaming), `TerrainView` (ground, scatter, water), `Arena` (places, arrival looks, site looks), `Spawner` (`points`), `Gathering`, `ShrineSite`/`ShrinesView`, `BossSite`. The Skyshards are not a sphere: give `RealmDef` a flag (`shards := true`) and make each of those skip a shard realm (or ask a `ShardField` instead), rather than a second list of places. Its `center` and `radius` then only bound the field for `realm_at`/`place_at` and the gate; put it clear of the other three (Barrowlands (2500, 0, 1800) r 1000, Myrkfen (-2500, 0, 1800) r 800, Jarnfell (0, 0, -2500) r 800; `reach()` is radius + 300).
- Gravity: `Layout.gravity_zones()` makes one sphere per realm from `RealmDef.gravity`; `Gravity.sample` takes the highest `priority` zone that contains the point. A shard realm's own sphere should pull nothing (gravity 0, or no zone) and each shard adds `GravityZone.sphere` zones with priorities by size (smaller first), built with the seed like the gates.
- Jump pads: `Layout._pads` is empty, `JumpPad.at(where, normal, speed)`; `SimPlayer.step` launches from `Layout.pad_at` on a jump (rolled back already; `tests/asteroid_test.gd` flies two pads it builds itself). Build them in `Layout.set_world_seed` next to the gates (`_gate_pair`), so every peer and every test has them.
- Gates: `Layout._gate_pair(from, to)` by realm index; a middle realm stands its way back `GATE_SIDE` m left and its way on right (M61). Appending the Skyshards moves Jarnfell's way back 4 m left and adds "To the Skyshards" 4 m right, needing `king_fallen`. The arrival is `Layout.arrival_spot`/`_ring_on_ground`, both `Terrain.surface`: a shard realm needs its own arrival on the arrival shard.
- Pool: one boss slot per realm before `Spawner.FIRST_SLOT` (3 now, `World._add_pool` asserts it): a fourth realm makes 4 and leaves 16 spawner slots. Every slot carries the most area slots of any kind (6, the forge king's) and bolt slots (10, the Warden's). Measure the load test.
- Enemies: `Enemy._walk` follows `Gravity.sample` (point gravity works, as players do on the test asteroid); `Mob` leashes to the post by distance (`EnemyDef.leash`), which on a small shard can be across the gap: leash to the shard. Bolts aim with the gravity at the muzzle (`Enemy._fire`), so shots across two fields bend and miss: aim by stepping the arc (as `AreasView` finds a lob's landing) or accept it as the look. Leaps (`AttackDef.leap`) move along the ground (`_leap_velocity`): a boss leap between shards is a new ballistic move.
- Looks and data patterns: a realm's enemy looks go in their own file (`FenLooks`, `ForgeLooks`; `EnemyView` concatenates their answers), camps per realm in `Spawner.CAMPS` (and `PACKS` for groups at one post), nodes in `ResourceNodes.def_of` with `Scatter.Kind`s appended after `COAL_SEAM` (a shard realm has no `Scatter.points`: its nodes need a key scheme of their own, `Gathering` keys by chunk), a palette per realm (`data/palettes/<id>.tres`, glows use existing meaning colors: `gate` blue for the launch stones).
- Tier 4: recipes `needs_flag` `king_fallen`; tier 4 nodes want a `tool_tier` 4 tool (a black-iron pickaxe from a `king_fallen` recipe; M61 made the tier 3 fen-iron one); tier 4 perks are tree perks at level 32 (`Levels.cap` is 10 + 10 per flag, three bosses make 40). The trees hold 14 perks each: `perk_data_test` allows 8 to 14.
- Liquids: `RealmDef.slag` (M61) and `water_level`: a shard realm has neither. Falling between shards needs the kill depth rule of the pitfalls (a rolled back respawn like `SimPlayer._respawn`).
- File sizes: `sim_player.gd` 991, `bot_brain.gd` 996, `game_client.gd` 986 lines (gdlint caps at 1000): shard and pad rules go in helpers.

## Tasks

1. **Shard field generator (Opus).** Shards, gravity zones, pads with landing proof, collision, arrival, spawn points on shards. Tests: every pad pair lands; walking around every shard works; same seed, same field.
2. **Look (Sonnet).** Shard meshes and materials, launch stones, sky.
3. **Enemies (Opus for behaviors, Sonnet for defs and looks).**
4. **Resources and tier 4 (Sonnet).**
5. **The boss (Opus).** Then detail M67's brief and close the milestone.

## Out of scope

Free flight for players. Moving shards outside the boss fight.

## Pitfalls

- Enemies must stay on their shard: leash to the shard, never path across gaps.
- A player falling between shards needs a rule: the nearest shard's gravity reaches far enough that they always land somewhere; a kill depth below the field respawns them.
- Overlapping gravity spheres use zone priority (`Gravity.sample` takes the highest priority zone): give nearer or smaller shards a clear order so the pull never flips each tick at a border.
