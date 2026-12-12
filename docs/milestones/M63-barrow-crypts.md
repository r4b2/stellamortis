# M63 Barrow crypts

Status: Planned (file level detail written 2026-12-12 by M76 task 3).

## Goal

Some burial mounds have a door. Behind it lies a small generated crypt: a few dark rooms and corridors, the dead waiting, traps, and at the end a chest, a shrine upgrade or a mini-boss.

## Depends on

M38 (generated props and built stone), M51 (loot worth the trip), M52 (shrine upgrades as rewards), M75 (`PoiSite`/`PoiDef` places and their chests are the pattern for the entrances and the loot). M76's last task traced the code and wrote the file level detail into the tasks below. Each realm milestone can add its own kind of dungeon the same way.

## Design

- A crypt is a pure function of (realm, seed, mound): rooms and corridors on a grid, built from a handful of piece shapes, with collision from boxes on every peer, like the arrival's solids. It sits in its own pocket of space far below the realm's surface inside the same gravity zone, so the terrain above needs no holes; the mound's door is a small gate (`Portal`) down and back.
- About ten per realm, of three sizes. Enemies inside come from the same pool (the spawner treats a crypt as a camp that wakes when a player enters); a large crypt ends with a mini-boss kind.
- Traps as server objects: pressure plates with darts, a falling gate, a floor of spikes on a timer.
- Light: none but torches the players carry or light; this is where the flat look and darkness earn their keep.
- Cleared crypts are saved in the world file; their chest stays empty, enemies do not return.

## Tasks

Facts the tasks rest on (v0.54): `Portal` (`sim/portal.gd`) is a disc on the ground with `to` (the arrival ring's center), `facing`, `needs_flag`, `up`; `Layout.portals()` is a static list built in `Layout.set_world_seed` (`_gate_pair`) and `Layout.portal_at(feet)` is what `SimPlayer._use_portal` tests inside the rolled back tick, so a crypt gate is a `Portal` pair and travel predicts and rolls back for free. A realm's gravity zone is a sphere of `RealmDef.reach()` (radius + `GRAVITY_REACH`) around its center, so a point under the surface is in the same zone and `Gravity.sample` points it at the center: a crypt directly under its mound has its floor along the mound's tangent plane and its "up" is the mound's up. Terrain collision is the surface shell only (`Terrain` chunks), nothing below it. `PoiSite.IDS` is append only (the draw order; each kind's tries draw the same numbers whatever happens, so a new last kind moves no earlier place); `PoiDef.parts` stand solid `Scatter` kinds (`Scatter.VERSION` 3 now, raise it when points change); `PoiDef.chest`/`chest_at` and `camp_chance` are M75's, `Spawner.place_camps` drops a camp at a place. Players and awake enemies are `TerrainChunks` anchors; chunks load by position, so a player 150 m under the surface keeps the surface chunks above loaded (harmless, and the way out needs them).

1. **Layout and collision (Opus).**
   - `CryptDef` (`sim/crypt_def.gd`, `data/crypts/<id>.tres`, `Crypt.IDS` small, medium, large, append only): `count` per realm id (Barrowlands 6, 3, 1; Myrkfen and Jarnfell 2, 1, 1 at first), `rooms_min`/`rooms_max` (3 to 5, 5 to 8, 8 to 12), `trap_chance`, `elite` (the large one ends with a mini-boss, M64's elites are not built yet: use the Barrowlands' `barrow_elite`), `loot` table id, `camp` size.
   - `Crypt` (`sim/crypt.gd`, pure, cached per realm and seed with a mutex like `PoiSite`/`BossSite`): `all(realm, seed)` draws each kind's entrances like `PoiSite._find` (random direction, `ARRIVAL_CLEAR` from the arrival, off the boss disc, shrines, `PoiSite`s and each other, flat and dry over the entrance radius; same numbers drawn per try). Each crypt has `direction`, `entrance` (the surface point), `center` (`entrance - up * DEPTH`, `DEPTH` 150 m, 80 m for Jarnfell whose radius is 800) and `frame` (the tangent basis at the mound, yaw from the draw). The interior is `layout()` -> `Array[Piece]`, a pure function of the crypt: rooms on a 6 m grid in the frame (a random walk of rooms from the entrance room, no overlap, corridors 3 m wide and 3 m high joining a room to the one before it and sometimes to an older one for loops), every cell a box list (floor, ceiling, walls with doorways) in crypt-local meters. `connected()` and `fits()` (every box inside `HALF_SPAN` 40 m of the center, so the frame's 2 degree sag over 80 m on the smallest realm stays under 1.5 m) are tested.
   - The entrance: a new last `PoiDef` `crypt_mound` (`data/pois/crypt_mound.tres`: a `mound` part and two `standing_stone` parts; `PoiSite.IDS` gets `crypt_mound` appended and `Crypt.all` reads those sites, so the mound, the cleared ground and the min gap are M75's code; counts there are the sum of the three crypt kinds), `Scatter.VERSION` 4. A crypt's size is drawn from the site's index.
   - Collision: `CryptBodies` (`sim/crypt_bodies.gd`, a node under `Arena` next to `add_arrival_solids`) builds one `StaticBody3D` per crypt on layer 1 (world; bolts, aim rays and the camera see it) from the boxes, on every peer, only for crypts within `LOAD` 300 m of a player or the camera (built over a few frames, freed past `LOAD + 100`; pure data, so peers agree). The ceiling is a box too: terrain above is invisible from below (single sided), so the crypt must be closed or the sky shows through.
   - Gates: `Layout._crypt_gates()` appends a `Portal` pair per crypt (surface door at the mound facing the entrance, "Crypt" label, and the way up at the entry room's stair end) to `_portals`; `Portal.needs_flag` empty. Arrival rings use `Layout.ring_point(center, peer_id, up)`; `TerrainChunks.ensure_around` is not needed below (no collision chunk there), but a player arriving must wait for `CryptBodies` to have built that crypt: `Layout.arrival_point` asks `World.crypts.ensure(crypt)` first (built synchronously, once).
   - Tests: `tests/crypt_test.gd` (determinism per seed, connectivity, `fits`, no overlap of entrances with other places on three seeds, the gate round trip through `Layout.portal_at`, a player walks the entry room's floor on `FlatGround`-like boxes). Numbers into `docs/PLAN.md` §8.
2. **Spawns, traps, rewards (Opus).**
   - Enemies: `Spawner` treats a crypt as a camp that wakes when a player is inside (not within a radius: below the surface 3D distance is 150 m): `Spawner.crypt_camps(realm, seed)` (pure, by `Crypt`'s rooms: a camp of 3 to 5 `CryptDef.camp` per room past the entry room, kinds from the realm's recipes plus `barrow_elite` in the last room of a large crypt), woken by `Spawner._wake_crypts` on players whose `Crypt.containing(position)` is that crypt (a box test in the frame), freed when none is. They use the same pool: the pool holds 19, so a crypt wakes its rooms nearest the players first and the rest wait (never spawn beyond the pool, the same rule as `place_camps`). Check the surface camps above the crypt are not starved (`Spawner` counts awake per player: one player below, one above).
   - Traps (server objects, nothing rolled back, `Traps` in `net/traps.gd`, `World.traps`): a pressure plate (`Crypt` marks floor cells) that fires darts across a corridor (`Enemy`-free: a ray test every 0.1 s like `Animals.after_tick`'s hit check, damage through `SimPlayer.hit_by` or whatever `Mire.catch` uses for areas), a falling gate (a `StaticBody3D` toggled on layer 1 with a `Net` delta), a spike floor on a 4 s timer (`Mire`-like area damage). Damage goes through `Loadout.damage_taken` like the slag. Traps never kill a downed player (`Downed.fallen`).
   - Rewards: the crypt's chest through `Looting` keyed `realm:crypt:index` (like `realm:place`, M75 task 2), table `chest_crypt_<size>` in `data/loot/` (a notch above `chest_ruin`; the large one's chest holds a legendary roll chance via `LootTable.rarity`), locked ("The dead still stand") until the crypt's camp is dead; M52's shrine upgrade as a large crypt's second reward is the open question: a `Shrines` flag per crypt (`Shrines.lit` key) that raises the realm's shrine level; leave it out if it needs new rolled back state.
   - Saves: world file `"crypts"`: cleared crypt keys (`WorldSave.restore`, version 5); a cleared crypt stays empty and its chest opened (`WorldObjects` saves that already).
   - Load test: a party of 6 bots inside one large crypt and one above (`python tools/run_load_test.py` with `--spawn` below the surface; the coordinator runs it).
3. **Look, bots, close (Sonnet).**
   - Generators in `client/meshgen/kinds/`: `crypt_wall`, `crypt_floor`, `crypt_door` (budget kind `crypt_piece`, new in `data/style/budgets.tres`, roughly `building_piece`), `crypt_torch` (reuse `torch`/`brazier`), `sarcophagus`, `bone_pile`; built stone per `docs/STYLE.md` "Outcrop and built stone". `CryptView` (`client/crypt_view.gd`, a child of `World` like `PlacesView`): meshes per crypt in `LOAD` as MultiMeshes by piece kind, torches with the existing light pool; the door on the mound (`Arena` look, like the barrow door of the boss site).
   - Dark: `SkyView.update` gets an `underground` factor (the own player's height under the surface from `Terrain`) that takes ambient and fog to near black and turns the sun and moon off; `CameraRig` collision pull-in works at 3 m corridors (test with the screenshot below); players carry the torch? (not built: M68's comfort items; for now each room has wall torches and the corridors one every 12 m).
   - Sounds: drips and a low ambience loop (`tools/make_sounds.py`), trap triggers (a click, a dart, a gate crash, spikes), `Sounds.ambience` ducks the wind underground.
   - Map: crypt entrances found like M75 places (`Places`; icon a mound with a door), the crypt's rooms on the minimap when inside (optional).
   - Bots: `BotBrain` goal `crypt` (walks to the nearest entrance, goes down, clears rooms, opens the chest), scenario `crypt_party_average` (`tools/scenarios/`, expectations `kills_min`, `chests_min`, `deaths_max`); `--debug-crypt` spawns at the nearest entrance for screenshots (`--seed=1234`).
   - Play-test items in `docs/PLAYTEST.md` "M63 Crypts"; detail M64's brief; close M63 (`CLAUDE.md`, `docs/PLAN.md` §6, `VERSION`).

## Out of scope

Large multi-level dungeons. Puzzles. Digging into mounds.

## Pitfalls

- Players in a crypt and on the surface are far apart: both are terrain and enemy anchors; check the pool is not starved.
- Camera in narrow corridors: the rig needs collision pull-in that works at 2 m width.
- Bolts and aim rays use world layer 1: crypt boxes must be on it.
- Terrain is single sided: from under the ground the surface is invisible and the sun reaches the crypt unless a ceiling stops it (a shadow casting roof) and `SkyView` goes dark underground.
- A player under the surface is far from the realm's other anchors in 3D but not in `Layout.realm_at`; do not use 3D distance to the arrival or to shrines for anything that should follow the surface (map, `Places.found`, the rested shrine).
- `Layout.portals()` is a static list built at `set_world_seed`: crypt gates must be added there on every peer from the same pure `Crypt.all`, never after the first join.
