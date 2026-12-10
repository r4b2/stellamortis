# M52 Shrines and flask

Status: Planned (detailed to file level 2026-12-10).

## Goal

Old shrines stand across each realm. Lighting one makes it a place to rest: it refills the healing flask, becomes the respawn point, and lets the party travel between lit shrines. Healing is a few flask charges, not waiting.

## Depends on

M23 (world objects, saves, character file), M38 (the shrine's generated look). M24.

## Design

- Shrine sites are a pure function of realm and seed (like `BossSite`): about eight per realm, spread by a minimum distance, on flat ground, with a cleared disc; the arrival has one lit from the start. Lit shrines are saved in the world file.
- Resting (use key, a few seconds, interrupted by damage): flask refilled, health full, statuses cleared, respawn point set (per character, saved). Nearby cleared camps are not reset by resting.
- Travel: from a lit shrine to any other lit one in the same realm (the map panel in travel mode); uses `TerrainChunks.ensure_around` like gates. Realm gates stay the way between realms.
- Flask: a gear slot item with charges (3 at first; more through shrine upgrades found in crypts, M63). Drinking is an action with a wind-up that can be hit; charges are rolled back state on the player (one byte).
- Death: respawn at the last rested shrine instead of the arrival; the grave and body run stay.

## Tasks

Where things live (read before task 1): `BossSite` (`sim/boss_site.gd`) is the pattern for a pure seeded site (cached per realm and seed behind a mutex, judged on `Terrain.Field`); `Scatter._candidates` and `Spawner._fits` keep the arrival and the boss disc clear (`BossSite.covers`); `Layout._ring_on_ground` puts a peer on a ring around a spot; `SimPlayer._respawn` runs inside the rolled back tick on the server and on the owning client (prediction), so both must find the same spot; `SimPlayer._ensure_ground` streams the chunks there. Things outside rollback follow `Party` (`net/party.gd`): a server node, requests by RPC, `relayed` for tests, `holds` for "idle on the ground"; health set from outside rollback goes through `Inventories`' heal queue (`_heals`, applied per tick in `_apply_gear`). The world file is `WorldSave.capture`/`restore` (+ `GameServer.start`), the character file `CharacterSave` with client-only fields kept in `Settings` (`junk`, `known`, `pins` by world seed) and sent in `Net.hello`.

### 1. Sites, lighting, rest and respawn (Opus)

Nothing is rolled back: lighting, resting and the respawn shrine are server decisions sent by reliable RPC; the respawn shrine is copied to the owning client so its predicted `_respawn` lands where the server's does.

Files:

- New `scripts/sim/shrine_site.gd` (`ShrineSite`, RefCounted, pure): `realm`, `index`, `direction`, `position` (world, on the ground), `key()` = `"<realm id>:<index>"`. `static all(realm, world_seed) -> Array[ShrineSite]` (cached per realm and seed, mutex): index 0 stands `ARRIVAL_SPOT` (ahead 0, right 14 m) beside the arrival, inside its clearing and outside the stone ring; the rest are the flattest of `CANDIDATES` random directions (spread of `PROBES` heights at `PROBE_RADIUS` under `MAX_SPREAD`, dry: the lowest probe `WATER_MARGIN` over `Field.water_line()`, off the boss disc by `CLEAR`), taken flattest first while `MIN_APART` from every chosen one, up to `COUNT` 8. `static by_key(key)` (reads `Layout.current_seed()`), `static near_any(sites, direction, meters)`, `static nearest(position, meters)` (the shrine in reach of a body, for the use key), `spawn_spot(peer_id)` (a ring spot around it on the ground, `Layout.ring_point` + `ARRIVAL_LIFT`). Constants `CLEAR` 8 m (no scatter), `CAMP_CLEAR` 60 m (no camp center plus `Spawner.CAMP_RADIUS`), `REACH` 3 m (use).
- `scripts/sim/scatter.gd`: `points` fetches `ShrineSite.all` once and passes it to `_candidates`, which drops a point within `CLEAR + point.body` of a shrine (after the rolls, so the stream stays the same).
- `scripts/sim/spawner.gd`: `_find_points` drops a camp whose center is within `CAMP_CLEAR + CAMP_RADIUS` of a shrine after drawing it (refusing it in `_fits` would change the random stream and move every later camp, and with them the play-test scenarios' fixed spawns and saved camp ids).
- New `scripts/net/shrines.gd` (`Shrines`, Node, group `GROUP`, made by `World._ready` on every peer as `World.shrines`): `lit` (key -> true; index 0 of every realm counts lit from the start, `is_lit`), `rested` (peer id -> key; the server holds everyone's, a client its own), server only `resting` (peer id -> [key, seconds left, health at start]). `use(peer_id, key, now)`: the player is alive, within `REACH` (+1 m slack) and holds still (`Party.player_holds`); an unlit shrine is lit (relayed `shrine_lit` to every joined peer, a notice) and either kind starts a rest of `REST_SECONDS` 3. `advance(delta)` (from `_process` on the server): a rest breaks when the player moves, acts, dies or loses health (notice "Rest broken"); finished it heals to full (`Inventories.heal`), sets `rested` and sends `rested(key)` to the owner. `static respawn_point(player)`: the rested shrine's `spawn_spot`, else `Layout.spawn_point`. `join(peer_id, key)` (a saved key counts only if lit) sends the snapshot `shrines(lit keys, rested key)`; `leave`; `lit_to_list`/`lit_from(saved)` for the world file. `relayed` signal and `_send` like `Party`.
- `scripts/sim/sim_player.gd`: `_respawn` asks `Shrines.respawn_point(self)` instead of `Layout.spawn_point` (the only change: M48 owns the rest of the file).
- `scripts/sim/world.gd`: `var shrines: Shrines`, added in `_ready`.
- `scripts/sim/world_save.gd`: `capture(..., shrines := [])` writes `"shrines"` (lit keys, no version change); `GameServer.start` restores with `Shrines.lit_from`.
- `scripts/net/inventories.gd`: `heal(peer_id, amount)` out of the consumable branch of `use` (the queue it already has).
- `scripts/net/net.gd`: `use_shrine(key)` (any peer) / `shrine_use_requested`; `shrine_lit(key)`, `shrines(lit, rested)`, `rested(key)` (authority) with `_received` signals. `PROTOCOL_VERSION` +1.
- `scripts/net/game_server.gd`: wires `shrine_use_requested` for `_heard` peers; on hello reads the character's shrine for this world seed (`CharacterSave.shrines_of`), `join`s it and spawns there (`Shrines.respawn_point` rules; debug spawns still win); `leave` on removal; saves the lit keys.
- `scripts/client/character_save.gd`: `shrines` (world seed string -> key, like `pins`, no version change), `shrines_of`; `scripts/client/settings.gd`: `static var shrines`.
- `scripts/client/game_client.gd`: E with nothing in focus asks for the shrine in reach (`ShrineSite.nearest`); `World.shrines.listen(net)` follows `shrine_lit`, the snapshot and `rested` (the own `rested` entry), and its `rested_here` signal sets `Settings.shrines` and saves the character (`_write_character`: the file is at 1000 lines, the lint limit).
- Tests `tests/shrine_test.gd`: sites are pure and cached, `COUNT` per realm for several seeds, index 0 by the arrival, `MIN_APART`, dry, flat, off the boss disc; scatter keeps `CLEAR` and the spawner `CAMP_CLEAR`; `use` refuses far, dead and moving players, lights and relays, a rest finishes after `REST_SECONDS` and breaks on damage or moving; `respawn_point` and `_respawn` land at the rested shrine and fall back to the arrival ring; lit keys and the character's shrine round-trip, unknown keys are dropped.

Done when: the tests pass and `tools/check.py` is green. No view: task 3 draws the shrine and its light. The shrine has no collision yet (task 3 adds it as a solid on every peer, as the boss stones are: through `Scatter`).

### 2. Flask (Opus, after M48 is on `main`)

M48 rewrites `SimPlayer`'s action state machine; this task adds one action to it, so it starts from M48's code. Read M48's brief and `SimPlayer` as M48 left it first.

Files:

- `scripts/sim/sim_player.gd`: a `DRINK` action (input: a new `PlayerControls` button bit, key R unless M48 took it; only from `NONE` or walking, not while acting): wind-up `drink_windup` ticks during which a hit cancels it and wastes nothing, then heals `flask_heal` and spends a charge; walking at `drink_move` speed. `flask_charges` (u8) in `STATE` and in `COMBAT`; `flask_max` server-set like `armor` (from the worn flask item, `GEAR`). `_respawn` and a finished rest (server, through the `Inventories` per-tick hook so rollback replays it) refill it.
- `scripts/net/wire.gd`: serializers for both; `tests/wire_test.gd` passes (508 bytes).
- `scripts/sim/inventory.gd`: a `FLASK` gear cell (append to `Cell`, `CELLS` +1, `SLOT_CELL`); `ItemDef.Slot.FLASK`; `data/items/flask.tres` (3 charges, `ItemDef.charges`); `Inventory.new_character_kit` wears one; `CharacterSave` reads old files without the cell.
- `data/tuning.tres` / `scripts/sim/tuning.gd`: `flask_heal`, `drink_windup`, `drink_ticks`, `drink_move`.
- `scripts/net/shrines.gd`: a finished rest refills the flask (queued at the tick like heals).
- `scripts/net/net.gd`: `PROTOCOL_VERSION` +1.
- Tests `tests/flask_test.gd`: a drink heals and spends a charge, a hit in the wind-up cancels it, no charges no drink, rest and respawn refill, rollback replays the drink (resimulated ticks give the same health); `tests/combat_test.gd` still passes.
- `python tools/run_load_test.py` (rolled back state changed), numbers in the commit; `python tools/playtest.py --suite`.

### 3. Travel, views, bots, close (Sonnet)

Files:

- `scripts/client/meshgen/kinds/`: a `shrine` kind (a carved stone with a fire bowl, `prop_large` budget, `docs/STYLE.md`), registered in `Generators`; `Scatter` gets a `SHRINE` kind point at each `ShrineSite` (after the boss ring, like `_ring`) with a `ScatterShape` in `data/scatter/shrine.tres`, so it is solid on every peer; `ShrineSite.spawn_spot` stays outside its footprint.
- New `scripts/client/shrines_view.gd`: the fire burns on lit shrines (an `OmniLight3D` and `AmbientEffects.torch_embers`), dark on unlit ones; a prompt "E: light the shrine" / "E: rest" in reach (the HUD's interact prompt).
- Rest look: `PlayerView` plays the `Party` "rest" clip while resting (a new `Net.resting(peer, on)` relay from `Shrines`), the HUD shows the rest progress.
- Travel: `MapPanel` in travel mode while resting (lit shrines of the realm as icons; a click asks `Net.travel(key)`); `Shrines.travel(peer_id, key)` (both lit, same realm, the player resting) moves the body between ticks like a gate (`respawns` +1, `TerrainChunks.ensure_around` first), through the `Inventories` per-tick hook. Map icons: lit and unlit shrines, the grave (`docs/PLAN.md` pitfall: body runs).
- HUD flask: charges beside the health bar (`Hud`), the drink key in the controls hint.
- Bots: `BotBrain` drinks under a health share and rests at a lit shrine in reach when hurt; `tools/playtest.py` counts drinks and rests; the suite.
- Close: `README.md` controls (R drink, E rest), `docs/PLAYTEST.md` items, `docs/PLAN.md` §6 status and §8, `CLAUDE.md` "Where we are", `VERSION` minor +1, the next brief detailed. Screenshots of a lit and an unlit shrine (`--debug-shrine`: spawn beside shrine 1).

## Out of scope

Leveling at shrines. Enemies respawning on rest. Player-built travel points (M67 could add them).

## Pitfalls

- A respawn point far from the grave makes body runs long: the grave marker on the map matters.
- Travel moves a player far in one tick: bump `respawns` so views snap, as gates do.
- Sites must not land on the boss disc, camps or the arrival ring.
