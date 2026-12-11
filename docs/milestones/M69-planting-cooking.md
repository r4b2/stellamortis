# M69 Planting and cooking

Status: planned.

## Goal

A base feeds its people. Players till fields beside their hall, sow seeds found in the realms, harvest what grows and cook it into meals that raise health and stamina for a while, so a trip into a hard realm starts at the hearth.

## Depends on

M67 (pieces, fields stand inside a base), M58 (gathering, recipes, stations), M57 (`Stats`, which meals feed), M23 (items, food as items, saves). File level detail below (2026-12-11, by M67's last task, against M67 at v0.51).

## Design

- World time: the world file keeps `world_time` (seconds the server has run in this world). Growth, cooking and everything later (M70, M71) counts in world time, never wall clock: a world left alone does not grow, and nothing jumps when the host's clock changes.
- Seeds: found as loot and by gathering wild plants (M58's resource nodes get wild barley, flax and turnips in the Barrowlands). Each realm adds crops of its own that only grow on that realm's soil: Myrkfen bog onions and cloudberries, Jarnfell ash root, the Skyshards' sky thistle. A crop is `CropDef` (resource: seed item, realm, grow time, stages with a model each, yield range, harvest tool if any).
- Fields: a cultivator tool turns ground into tilled soil (a world object on a grid that follows the local up, like M67's pieces), only within a base (near a bed or workbench). Planting puts a crop on a free soil cell. Crops are world objects: server-authoritative, deltas plus join snapshot, saved as (cell, crop, planted at). The stage is computed from `world_time - planted_at`, so a chunk that was not loaded catches up when it loads and no tick runs for crops.
- Harvest: a use on a ripe crop (server decision) drops its yield as M23 drops; a share of seeds comes back. No watering, weeds or seasons.
- Cooking: stations as M67 pieces: the cooking fire (roast meat and roots, instant) and the cauldron and the oven (meals from recipes, take world time to finish, keep a small queue: the start of M71's station queues). Recipes are M58's `Recipe` with a station.
- Food: three meal slots per player. Eating (an inventory action, server decision) puts a meal in a free slot; each meal adds max health, max stamina and regen for its duration, fading over its last third, through the `Stats` block of M57. The same meal cannot fill two slots. The HUD shows the slots and their time left. Meals come in tiers that follow the realms.
- Flax also makes linen and rope for M58's light armor and M67's pieces.

## Code as it is (what the tasks hook into)

Written by M67's last task against the code at M67 (v0.51, protocol 56, world save version 4). The code wins where it differs.

- **World time exists.** `Looting.world_seconds` counts the seconds the server has run in this world. It is saved as `"world_seconds"` (`WorldSave.capture`, `seconds_of`). `Net.world_time` sends it at join, before `Net.world`, and every 10 s; `GameClient.world_seconds` runs on between. M44's `Daylight` and `Weather` already read it. M69 adds no new clock: growth and cooking read `Looting.world_seconds` on the server and `GameClient.world_seconds` on clients.
- **Pieces** (M67): `PieceDef` (`data/pieces/`, `PieceDef.IDS` append only) and `Pieces` (`sim/pieces.gd`: `add`, `near`, `snap`, `ground_frame`, `overlaps`, `to_dict`/`from_dict`, cells of 64 m). `Building` (`net/building.gd`, on every peer under World) streams pieces by cell (`Net.pieces`), sends deltas (`piece_placed`, `piece_removed`, `piece_changed` with a piece's flags), and saves them under `"pieces"`. A piece's `flags` dictionary is saved and sent, which is room for small state such as a crop and its sowing time. `PieceDef.use` names what E does (`Building.use`).
- **Stations as pieces:** `PieceDef.use` with a `Recipe.STATIONS` member makes a built piece a station (`Building.station_at`, `Crafting.in_reach`, `CraftingView.station_near`). A cooking fire, cauldron and oven are three more stations: append them to `Recipe.STATIONS` (the fixed arrival posts are by index, so no arrival post is needed for a new one: `Layout.station_post` is only read for the first two). The workbench and forge are built at `PieceDef` ids `workbench` and `forge`.
- **"Within a base":** a bed or workbench piece near a point is `Building.pieces.near(point, r)` filtered by `PieceDef.use`.
- **Items:** `ItemDef.Kind` has no food yet. `Inventory` cells and `Net.inventory_intent` `Op.USE` (bandages, cures) are how a bag item is used on the server (`Inventories`).
- **Stats:** `Stats.of(inventory, perks)` is computed on the server (`Inventories._apply_gear`) and by the owner. Max health is `SimPlayer.max_health()`. M57 warns that both must change on the same tick.
- **Views:** `PiecesView` (`client/pieces_view.gd`) draws one node per piece, which will not scale to fields. Crops need `MultiMeshInstance3D` per crop and stage, as `TerrainView` does for scatter.

## Tasks (file level)

1. **Crops and fields (Opus).** Tilled soil is a piece: `PieceDef` `soil` (2 m, flat, snaps on a 2 m grid, cost none, `use` `&"soil"`), placed only by the cultivator (an `ItemDef.tool` `cultivator`) through `Building.place`, and only within 20 m of a bed or workbench piece. A crop is the soil's flags (`crop`: `CropDef` id, `sown`: world second). New: `sim/crop_def.gd` and `data/crops/`, `sim/crops.gd` (pure: `stage(def, sown, now)`, `ripe`), `net/farming.gd` (server: `sow(peer, piece, seed_cell)`, `harvest(peer, piece)` through `Building._change` and `Looting._scatter`; a crop of another realm's soil is refused). No ticking: the stage is computed wherever it is shown. Tests `tests/farming_test.gd`: ripe after its grow time of world time and not before; a world file round trip keeps sowing times; a late joiner's stage matches; wrong realm and no base are refused.
2. **Food in Stats (Opus).** `ItemDef.Kind.FOOD` (appended), `ItemDef.meal` (max health, max stamina, regen, seconds). Meal slots go in the character file (`CharacterSave` version bump, `Settings`), are eaten through `Op.USE` on the server, and feed `Stats.of` through a `meals` argument that both server and owner apply at the same tick (`Net.progress`-style message with the tick). Tests: a meal raises max health and stamina; the same meal twice is refused; it fades over its last third and ends on time; the owner and the server agree under lag (network test bot).
3. **Field and kitchen look (Sonnet).** A `FieldsView` with MultiMesh per (crop, stage), generators `crop_<id>_<stage>` (`building_piece` or `fern_heather_bush` budget), the soil piece's look, cooking fire, cauldron and oven pieces (stations in `Recipe.STATIONS`), smoke, a bubbling loop, sow and harvest sounds, and the meal slots on the HUD.
4. **Crops and recipes as data (Sonnet).** Barrowlands crops (wild barley, flax, turnip as gathering nodes or loot), meals as `Recipe`s at the new stations, the numbers. Then detail M70's brief and close the milestone.

## Tasks (goals)

1. **World time, crops and fields (Opus).** `world_time` in the world file and in the hello snapshot, `CropDef`, tilled soil and crops as world objects, the cultivator, sow and harvest decisions, growth by world time, catch-up on chunk load, save. Tests: a crop is ripe after its grow time of world time and not before; a restart keeps growth; a late joiner sees the same stage; a crop of one realm will not take on another's soil; no tilling outside a base.
2. **Food in Stats (Opus).** Meal slots in the character file, eating on the server, the fade, `Stats` recompute when a meal is eaten or ends, max health above the base without healing for free. Tests: a meal raises max health and stamina; two of the same meal are refused; it fades and ends on time; owner and server agree under lag (network test bot).
3. **Field and kitchen look (Sonnet).** Crop stage models (generators per crop and stage, M36's kit and `docs/STYLE.md`), tilled soil decal, sowing and harvest sounds and particles, the cooking fire, cauldron and oven pieces with smoke and a bubbling loop, the meal slot HUD.
4. **Crops and recipes as data (Sonnet).** Barrowlands crops and meals, the wild plants as resource nodes, numbers small enough that food matters but does not replace gear. Then detail M70's brief and close the milestone.

## Out of scope

Watering, weeds, seasons, rot. Animals (M70). Automated harvest and long station queues (M71). Hunger that hurts.

## Pitfalls

- Max health from food changes a value the sim reads every tick: the owner must apply the new `Stats` on the same tick as the server, as M57 warns, or every hit is corrected.
- Thousands of crop cells: draw them with `MultiMeshInstance3D` per crop and stage, no node per crop; no collision for crops.
- World time must be saved and sent with the snapshot before any crop is shown, or a joining client draws every field as seeds for a moment.
