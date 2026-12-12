# M75 Places to find

Status: Planned (tasks 1 and 2 built 2026-12-12).

## Goal

Between the camps the realm has places worth walking to: ruins, abandoned camps, watchtowers and lone chests, seeded like the shrines. Enemies stand closer together and closer to the arrival, so a walk is a few minutes of travel, not a few minutes of nothing.

## Depends on

M74. M38's props, M23's chests and loot, M52's seeded sites as the pattern. M74's last task did not add the file level detail; task 1 traced the code and wrote it into the tasks below.

## Why

The play-test of 2026-12-11 found the world "empty, big and boring". Facts at v0.52: the Barrowlands is about 12.6 km² with up to about 210 camps (one per 60 000 m², `Spawner.CAMP_AREA`, centers at least 80 m apart, none within 120 m of the arrival), about 84 roamers, 8 shrines and one boss site. Chests stand only at camps. The `barrel`, `crate` and `cauldron` generators exist but are placed nowhere. There is nothing to find but enemies.

## Design

- `PoiSite` (`sim/poi_site.gd`, pure, cached with a mutex like `BossSite` and `ShrineSite`): seeded places per realm, kinds ruin, abandoned camp, watchtower, lone chest (data per kind and realm), kept off the boss disc, shrines, camps, gates, stations and water; a minimum gap between them.
- `Scatter.points` leaves each place's footprint clear and adds its solids, so collision stays the pure function every peer builds (raise `Scatter.VERSION` if felled keys change).
- Looks: ruin walls and a watchtower as generated kinds (`docs/STYLE.md`); abandoned camps place the unused `barrel`, `crate`, `cauldron` and a cold fire; each realm's palette.
- Lone chests through `WorldObjects` keyed by the place (like `realm:camp` chests), with a loot table per kind; some places hold a camp of their own (`Spawner`).
- Found places: walking within a radius marks them found for the world (saved in the world file, shared with the party) and draws them on the map.
- Denser and closer: lower `CAMP_AREA` and `ROAMER_AREA` (start near half), roamers allowed closer to the arrival than the 120 m camp gap, camps near paths between places.

## Tasks

1. **Sites (Opus).** As built (2026-12-12): `PoiDef` (`sim/poi_def.gd`, `data/pois/<id>.tres`: `count` per realm id, `radius` (cleared ground and the flatness probes), `max_spread`, `parts` as `{"kind", "at" (meters right, ahead), "yaw" (degrees), "size"}`), `PoiSite` (`sim/poi_site.gd`, pure, cached per realm and seed with a mutex like `ShrineSite`; `IDS` ruin, abandoned_camp, watchtower, lone_chest is the draw order; `all`, `by_key` ("realm:index"), `near_any` (meters past a place's edge), `spot(at)` (a part's direction, in the frame `ScatterShape.solids` turns points in), `key`, `distance`). Each kind draws `count` places from random directions, `ATTEMPTS` 40 tries per place, every try drawing the same numbers: kept `ARRIVAL_CLEAR` 100 m past the place's edge from the arrival (the gates `Layout.GATE_BEHIND` and stations `Layout.STATIONS` stand within 11 m of it, so none needs Layout's world seed, which workers may not have yet), off the boss disc (`BossSite.covers`), `SHRINE_GAP` 30 m past `ShrineSite.CLEAR` from every shrine, `MIN_APART` 150 m from every place before it, dry (`WATER_MARGIN` 1 m over the water or slag line at the center and 8 probes on the radius) and flat (`max_spread`). Counts: Barrowlands 8 ruins, 8 abandoned camps, 6 watchtowers, 10 lone chests; Myrkfen and Jarnfell 5, 5, 4, 6. Scatter (`Scatter.VERSION` 3): `_candidates` drops random points within a place's radius plus their body, `_places` appends each place's parts after the shrines as new `Scatter.Kind`s `RUIN_WALL`, `WATCHTOWER`, `BARREL`, `CRATE`, `CAULDRON` (`data/scatter/` shapes; not resource nodes, not trees); `Scatter.points(..., with_places)` false gives the scatter as before places. Spawner: `Spawner.Solids.new(realm, seed, places := true)` sees the parts; `_find_points` draws against `Solids(..., false)` so its stream and every camp id stay, and drops a drawn camp or roamer within `PoiSite.CAMP_CLEAR` 30 m (plus `CAMP_RADIUS`) of a place's edge, like the shrine and water drops. Stand-in models: `Generators` registers `ruin_wall` as the stone wall piece and `watchtower` as a standing stone (marked `shortcut:`); barrel, crate and cauldron use their M38 generators. No RPC or rolled back state: protocol unchanged. Tests `tests/poi_site_test.gd` (pure and cached, off the arrival, gates, stations, dummies, boss disc, shrines and water under seeds 1234, 99, 7 in every realm, apart, scatter cleared and parts standing, `Solids` blocked at every part, camps and elite chests away).
2. **Looks and chests (Sonnet).** Generators: `client/meshgen/kinds/ruin_wall.gd` (built stone, `docs/STYLE.md` "Outcrop and built stone" facets, broken top, a few fallen blocks, inside its `data/scatter/ruin_wall.tres` box 4 x 2.5 x 0.8 m) and `watchtower.gd` (a ruined stone tower inside 3.2 x 9 x 3.2 m); replace the two stand-ins in `Generators._builtins` (budget kinds in `data/style/budgets.tres` if new), add both to `meshgen_test.gd`'s fit test like `test_stone_kinds_fit_their_scatter_shape`. Abandoned camps: the cold fire (a ring of stones and ash, view only, no solid) through a new view or `ObjectsView`, at `PoiSite.position` for every `abandoned_camp`; parts already stand through `TerrainView` (kind name = generator id). Lone chests: `Looting.seed_chests` also adds one `WorldObjects.Kind.CHEST` per `lone_chest` place (and one at each ruin, behind its center via `site.spot`) with `flags.key` = `"poi:" + PoiSite.key()` so `objects.has_chest` keeps saved ones apart from `realm:camp` elite chests; a loot table per place kind (`data/loot/`, like the elite chest's), opened like any chest. A camp of its own at some places (ruins, watchtowers): a member list drawn in `Spawner._init` after `points` (a separate stream seeded per place key, so `points` and its camp ids stay), units appended after the realm's camps, members placed with `Spawner.Solids.new(realm, seed)` (places on) so nobody wakes inside a wall. Found places: a server set of place keys in `Party` or a small `net/places.gd` (a living player within a place's radius plus 20 m marks it, checked every second, not in rollback), saved in the world file (`"places"`, no version bump: an older file has none), sent at join and on change (new `Net` RPC: bump `Net.PROTOCOL_VERSION`), drawn on `MapPanel` and `Minimap` with an icon per kind (palette stone; found only). Screenshots of each kind under seed 1234 (`--spawn` from `PoiSite.all(...)[i].position`).
3. **Density and close (Opus).** `Spawner.CAMP_AREA` and `ROAMER_AREA` toward half, a roamer-only arrival gap below `ARRIVAL_CLEAR` 120 m, camps near the paths between places (a weight in `_find_points` toward the great circles between `PoiSite` neighbours, drawn without moving the stream more than the numbers do); every camp id may move here, so check `tools/scenarios/*.json` spawns and the smoke scenario. Keep `Spawner.points` under its debug-build second (measure before and after). The load test with bots in the densest area (`--spawn` into camps, the `awake=` stat) decides the numbers, then the suite; then detail M76 and close (`CLAUDE.md` "Where we are", `docs/PLAN.md` §6, `VERSION`).

## Out of scope

Dungeons (M63), elites and field bosses (M64), animals (M76), quest givers or lore stones (not planned).

## Pitfalls

- More camps means more awake enemies near a player against the pool of 20 (19 spawner slots): the load test decides the density, not the wish. Camps that do not fit in the pool must wait, never spawn.
- `Spawner.points` already costs a second in a debug build; more places and camps must not double it (it runs on a worker since M73).
