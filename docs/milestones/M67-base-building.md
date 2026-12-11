# M67 Base building

Status: built (2026-12-11, v0.51.0), play-test pending.

## Goal

A group builds a hall of its own on any realm: floors, walls, roofs, doors, stairs and stations, placed for materials, snapped together and saved with the world.

## Depends on

M58 (materials, recipes, stations, world objects with collision), M59 (`Upgrades.station_level`, the station panels). Runs beside M61. File level detail below (2026-12-11, against v0.50, protocol 55).

## Design

- A piece is a world object: `PieceDef` (resource: model, collision shape, snap points, cost, health) and an entry in the world (def, transform, health). Server-authoritative, deltas plus join snapshot, saved. Collision exists on every peer in loaded chunks.
- Placement: build mode shows a ghost that snaps to the snap points of nearby pieces and to the ground, aligned to the local up (pieces keep the up of where they were placed, so a hall on a round realm is built in its own tangent frame: the first piece of a structure sets the frame, later pieces snap into it). The client sends an intent; the server checks cost, reach, overlap and the budget.
- Removal returns the materials. Enemies do not attack pieces in M67.
- Stations as pieces: workbench, forge, chest, bed (sets the owner's respawn point, replacing the arrival gate).
- Budget: a piece count per world from a load test of join snapshot size, collision cost and frame time; start at 2000 and measure.
- Pieces: floor, wall, half wall, roof slope, door, stairs, beam, fence, torch. Each piece is a generator (M36's kit, `docs/STYLE.md` budget "building piece"): timber and stone variants from parameters, in the realm's palette.

## Code as it is (what the tasks hook into)

Checked against `main` at v0.50 (protocol 55, world save version 3). The code wins where it differs.

- Server-side world state outside rollback: `Gathering` (`net/gathering.gd`) is the pattern. World makes it on every peer (`World._ready`, `World.listen(net)`), and `GameServer.start` sets `net`, `server` and the save. `join`/`leave` per peer, `relayed` for tests, `_send` through `net.callv("rpc_id", ...)`. `Crafting` and `Smithing` (`net/`) are server nodes under `GameServer` that take intents (`Net.craft`, `Net.smith`) and change inventories through `Inventories.changed`/`edited`.
- World objects (`WorldObjects`, DROP, CHEST, GRAVE) have no collision and go whole in one RPC at join (`Net.objects_snapshot`). That does not hold for thousands of pieces, so pieces get their own registry and per-cell snapshot rather than a fourth `WorldObjects.Kind`.
- Collision: the world layer is `SimPlayer.LAYER_WORLD` (1). Players, enemies, bolts (`Combat.ray`) and the camera hit it, so a `StaticBody3D` per piece on that layer is all the sim needs. `tests/support/flat_ground.gd` builds such bodies.
- Stations: `Recipe.STATIONS` is `[workbench, smithy]` at `Layout.station_post(i)`. `Crafting.in_reach(player, station)` (static, used by `Crafting` and `Smithing`) and `CraftingView.station_near(at)` (client) only know the two fixed posts. `Upgrades.station_level(flags)` is 1 plus the fallen bosses.
- Respawn: `SimPlayer._respawn` calls `Shrines.respawn_point(player)` (static, inside rollback, on server and owner), and the join spawn calls `Shrines.spawn_of(shrines, peer)`. Both fall back to `Layout.spawn_point`.
- Saves: `WorldSave.capture(world, objects, seconds, pins, shrines, felled)`, `VERSION` 3. `GameServer.save_world` calls it.
- Generators: `Generators.register(id, budget_kind, callable)`. A kind is `build(rng, palette, lod)`, so bound arguments come after (`RockKind.build.bind(id)`). The budget row `building_piece` (400/160/50) exists. `tests/meshgen_test.gd` checks every registered id for budgets and palette.
- Client: `game_client.gd` is at 986 lines, so build mode goes into its own file (`client/build_view.gd`) with a few hook lines. `EmoteWheel` is the held-key wheel to reuse. `GameClient.input_scope` decides which buttons reach the sim.
- Bots: `bot_brain.gd` is at 996 lines. Goal work lives in its own class (`BotSmith`, called from the idle branch), and the build goal does the same through one shared slot.

## Decisions (2026-12-11)

- **Pieces are not world objects.** New `PieceDef` (`sim/piece_def.gd`, `data/pieces/<id>.tres`, `PieceDef.IDS` append only) and `Pieces` (`sim/pieces.gd`, pure like `WorldObjects`): id to `Entry` (def index, `Transform3D`, health, flags), an index by cell (`CELL` 64 m cubes in world space), `snap`, `ground_frame`, `overlaps` (oriented boxes, separating axes, each box shrunk by `SHRINK` so faces that touch at a snap do not count), `to_dict`/`from_dict`, `to_net`.
- **One box per piece.** `PieceDef.size`, `center` (in the tilted frame) and `tilt` (degrees the box rises toward +Z: roof and stairs are ramps). The collision shape and the overlap test use the same box. A door is a wall-sized piece whose box turns off while it is open (shortcut: no jambs).
- **Snap.** A snap point of the ghost meets a snap point of a placed piece within `Pieces.SNAP_RANGE` of the aim. The ghost takes that piece's basis, turned by the player's quarter turns around its up, so a structure keeps the frame of its first piece. Candidates that do not overlap come first, then the nearest. With nothing in range, the ghost stands on the aim point in the local up (from the realm's center), turned in 22.5° steps from the camera's heading.
- **Server checks, client snaps.** `Net.build(piece, transform)` carries the transform. The server re-checks reach (`Tuning.build_reach` plus slack), a realm under it, the budget (`Tuning.piece_budget` 2000 per world), overlap with pieces and players' bodies, and the cost, which it takes from the bag. It does not re-run the snap.
- **Remove and refund.** `Net.unbuild(id)` within reach gives back the whole cost. What the bag cannot take drops as M23 drops.
- **Streaming.** Every `SEND_EVERY` 0.5 s the server sends each peer the pieces of the cells around its player that it has not had yet (`Net.pieces`, at most `BATCH` 100 per call). Placed, removed and changed pieces go to every peer at once. A client never forgets a cell (shortcut), so its collision grows with what it has visited.
- **Collision on every peer**, for every piece it knows. Placing under a predicted player costs one correction (pitfall below).
- **Stations as pieces.** Workbench and forge (station `smithy`) count for `Crafting.in_reach` and `CraftingView` like the fixed posts (`Building.station_near`). `Upgrades.station_level` stays as it is: a built forge works at the same level as the arrival's, and station extensions are an open item.
- **The chest piece** is placed and drawn in M67. Storing things in it is M68's (its brief).
- **Bed.** E on a bed makes it the user's (flag `owner` = player ID; that owner's old bed is freed). `Shrines.respawn_point` and `Shrines.spawn_of` ask `Building.bed_spot` first: an owned bed that stands wins over the rested shrine. The owner hears its bed at join and on change (`Net.bed`).
- **Save.** `WorldSave.VERSION` 4, key `"pieces"` (`Pieces.to_dict`). Older files have none.
- **Build mode.** B toggles it. G held is the piece wheel (`EmoteWheel` with titles). The mouse wheel turns the ghost, LMB places, Q removes the aimed piece. While it is on, attack, heavy, block and skill do not reach the sim (`input_scope` drops to WALK). The ghost is the piece's mesh in a see-through green or red. The cost goes on the prompt line.
- **Bots.** Goal `build` (`client/bot/bot_build.gd`): joins with materials (`--debug-build`), lays a small hall from the first floor's frame through `Pieces.snap`, then claims the bed. Events `place`, `unplace`, `bed`. Scenario `build_hall` with `placed_min` and `beds_min`.

## Tasks (file level)

1. **Pieces in the world (Opus).** New `sim/piece_def.gd` and `data/pieces/*.tres`, `sim/pieces.gd`, and `net/building.gd`, a `Building` node made by World on every peer. It holds `pieces`, one `StaticBody3D` per piece, `beds`, and the per-peer sent cells. Server: `place`, `remove`, `use` (door, bed), `stream`, `join(peer, player_id)`, `leave`. Client: `listen`. Static helpers: `of(node)`, `station_near`, `bed_spot`. Also `net/net.gd` (`build`, `unbuild`, `use_piece`, `pieces`, `piece_placed`, `piece_removed`, `piece_changed`, `bed`; `PROTOCOL_VERSION` 56), `net/game_server.gd` (wiring, join and leave, save, `--debug-build`), `scripts/boot/main.gd` (the flag), `sim/world.gd`, `sim/world_save.gd` (version 4), `net/shrines.gd` (bed first), `net/crafting.gd` (`in_reach` asks `Building.station_near`), `sim/tuning.gd` and `data/tuning.tres` (`piece_budget`, `build_reach`, appended). Tests `tests/building_test.gd`: place and snap, reject overlap, reach, budget and missing materials; remove and refund; a world file round trip; a late joiner gets the pieces by cell; a player stands on a placed floor through re-simulated ticks; door and bed; a built workbench is a station.
2. **Build mode (Sonnet).** `client/build_view.gd` (toggle, ghost, aim with `Combat.ray`, snap, turn, place and remove intents, the prompt with the cost, the piece wheel), `client/pieces_view.gd` (a mesh per piece from its generator, door leaf, torch light, hammer and break sounds, dust from `HitEffects`), `client/meshgen/kinds/piece.gd` (`PieceKind.build(rng, palette, lod, shape, material)`, timber and stone), `client/emote_wheel.gd` (titles), `client/hud.gd` (`piece_wheel`), `client/controls.gd` (`build` on B), `client/game_client.gd` (hook lines), `tools/make_sounds.py` (`hammer`, `unbuild`). Tests: `meshgen_test` covers the new ids; `tests/build_view_test.gd` for the ghost's snap and color.
3. **Stations, bed and close (Sonnet).** Station pieces (workbench, forge, chest, bed) with their looks. E on a built station opens M58's panel, E on a bed claims it, E on a door opens it (`CraftingView`, `BuildView.use`). The bot goal `build` (`client/bot/bot_build.gd`, one slot in `BotBrain` shared with `smith`), `tools/playtest.py` (`placed`, `removed`, `beds`; `build`), and scenario `tools/scenarios/build_hall.json`. Then detail M69's brief, and close the milestone: VERSION 0.51, `CLAUDE.md`, PLAN §6 and §8, `docs/PLAYTEST.md`.

## Tasks (goals)

1. **Pieces in the world (Opus).** `PieceDef`, placement and removal on the server, snap and overlap rules, collision per chunk, deltas, snapshot (chunked if large), save, the budget. Tests: place, snap, reject overlap, remove and refund, restart, late joiner, a player standing on a placed floor through a rollback.
2. **Build mode (Sonnet).** The piece wheel, ghost preview (green or red), rotation, snapping feedback, hammer sounds, dust.
3. **Stations and bed (Sonnet).** Station pieces reuse M58's panels; bed respawn in `SimPlayer._respawn`'s spawn choice (a server decision). Then detail M69's brief and close the milestone.

## Out of scope

Structural integrity, raids on bases, terrain editing, decay.

## Pitfalls

- Placing a floor under a predicted player is a collision change outside rollback, like felling a tree (M58): accept one correction.
- Flat pieces on a sphere: a structure's frame is fixed by its first piece, so a very long hall lifts off the ground at its ends. That is acceptable at 1000 m radius (0.5 m over 30 m); do not bend pieces.
- Snapshot size: thousands of pieces must not go through one RPC packet. Send by chunk as the player's chunks load.
