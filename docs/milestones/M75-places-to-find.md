# M75 Places to find

Status: Planned.

## Goal

Between the camps the realm has places worth walking to: ruins, abandoned camps, watchtowers and lone chests, seeded like the shrines. Enemies stand closer together and closer to the arrival, so a walk is a few minutes of travel, not a few minutes of nothing.

## Depends on

M74. M38's props, M23's chests and loot, M52's seeded sites as the pattern. File level detail is added by M74's last task (`docs/milestones/README.md`).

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

1. **Sites (Opus).** `PoiSite`, scatter clearing and solids, spawner rules; tests: same places on every peer, none on the boss disc or in water under several seeds, `Spawner.Solids` respects them.
2. **Looks and chests (Sonnet).** Generators, placement, chests and loot, found places on the map; screenshots.
3. **Density and close (Opus).** Spawner numbers, the load test with bots in the densest area (`--spawn` into camps, the `awake=` stat), the suite; then detail M76 and close.

## Out of scope

Dungeons (M63), elites and field bosses (M64), animals (M76), quest givers or lore stones (not planned).

## Pitfalls

- More camps means more awake enemies near a player against the pool of 20 (19 spawner slots): the load test decides the density, not the wish. Camps that do not fit in the pool must wait, never spawn.
- `Spawner.points` already costs a second in a debug build; more places and camps must not double it (it runs on a worker since M73).
