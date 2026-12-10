# M58 Gather and craft

Status: built (2026-12-10, v0.47.0), play-test pending.

## Goal

The land gives materials and the smithy turns them into gear. A player fells trees, breaks rock and ore, and crafts the Barrowlands tier, including two armor sets, which is what the next realm asks for.

## Depends on

M23 (items, world objects for drops, saves), M57 (set perks, crafter tree, `Stats.gather`), M20's `Scatter.points`. File level detail below (2026-12-10).

## Design

- Resource nodes are world objects derived from the seed (`Scatter.points`, the same function the client used for visuals in M20): the world stores only what differs from the seed (felled, mined, regrowing with a time). Their collision already exists from M35 (built with the terrain chunks from `Scatter.points`); M58 removes a felled or mined node's shape.
- Hitting a node is a server decision from the player's swing (the sim tells the server which node a swing with a tool reached; node health is not rolled back). A felled tree falls, breaks into logs as drops, and regrows after a long time; ore veins do not regrow.
- Tools are weapons with a `tool` kind and tier: axe (wood), pickaxe (stone, ore). A tool too weak for a node bounces off with a clear sound.
- `Recipe` (resource): station, inputs, output, required flag. Stations: the workbench and the smithy next to the arrival gate (the keep is gone, M34). Crafting takes materials from the bag and from chests within a few metres. Upgrades raise an item's level for more materials.
- Tier 1: sword, axe, shield, crossbow, bolts, a heavy set (iron scrap: defense, a set perk around blocking) and a light set (leather and bone: stamina, a set perk around rolling).

## Code as it is (what the tasks hook into)

Detailed on 2026-12-10 by M57's last task, against main at M57 (the code wins where it differs).

- Scatter: `Scatter.points(realm, world_seed, chunk: Vector3i) -> Array[Scatter.Point]` (`sim/scatter.gd`, pure, cached per chunk): `Point.kind` (`Scatter.Kind`, 20 solid kinds plus `STANDING_STONE` and M52's `SHRINE`), `position`, `up`, `yaw`, `size`, `rank`, `room`, `body`; species and age in `Kind` (pine, spruce, birch, oak, dead; young, grown, old). A node's stable key is (realm id, chunk, index in that chunk's list): the list's order is the seed's, so it never changes as long as `Scatter.points` does not (hash it in a test, as M52 did for the shrine patch).
- Collision: `TerrainChunks` (`sim/terrain_chunks.gd`) builds each chunk's body on workers (`Job.run`: `ScatterShape.solids(Scatter.points(...))`) and adds it in `_add_body(key, job)` on the main thread; shapes come from `data/scatter/<kind>.tres` (`ScatterShape`). A felled node's shape is the one to leave out: filter the job's solids by the world's diff (a `Callable` or a shared dictionary the chunk job reads under a mutex) and rebuild the chunk's body when a node falls.
- Visuals: `TerrainView` (`client/terrain_view.gd`) packs instances per (chunk, kind, variant, level) on workers (`TerrainView.pack`) into `MultiMeshInstance3D`s; hide a felled one by setting its instance transform to a zero basis (`MultiMesh.set_instance_transform`), keyed by the same (chunk, index).
- World objects and saves: `WorldObjects` (`sim/world_objects.gd`, DROP, CHEST, GRAVE; `Entry.flags` saved and sent), `Looting` (`net/looting.gd`, server: `world_seconds`, drops with arcs `_scatter`, `toast`), `WorldSave` (`sim/world_save.gd`, `VERSION` 2, `capture`/`restore`; `pins` and `shrines` were added without a version change). The node diff list is one more key there (`"nodes"`: key to felled world second), not world objects (thousands of entries would bloat the snapshot): send it whole at join (`Net`, like `Net.shrines`) and as deltas.
- Hits: a player's melee swing is `PlayerHits.melee` inside its own rollback tick against enemies only (`Combat.in_arc`). Tool hits on nodes are not rolled back: the server checks the swing after the tick (`NetworkRollback.after_process_tick`, as `Inventories._apply_gear` and `Graves._watch` do) by the player's `action`, `action_time` and `attack` (the strike tick of `AttackDef`), once per swing (remember the swing by `respawns` and the action start tick).
- Items and weapons: `ItemDef` (`Items.IDS` append only; `kind`, `slot`, `weapon_type`, `look`/`look_params`; M57's `perks` and `set_id`), `WeaponType` (`data/weapons/*.tres`, `Combat.WEAPON_TYPES`; `axe` exists as a weapon). A tool is an `ItemDef.tool` (`&"axe"` or `&"pickaxe"`) with `tool_tier`; the pickaxe needs a `WeaponType` and a gear generator (`client/meshgen/kinds/gear/`, `GearKit`).
- Gathering speed: `Stats.gather` (M57, crafter tree, 1.0 plus perks) multiplies a tool hit's damage to a node. Carry: `Stats.carry` already moves the burden.
- Sets: `SetDef` (`data/sets/`, `SetDef.IDS`), `ItemDef.set_id`, set perks are `Perk`s with no tree (`data/perks/`, `Perks.IDS`); `Stats.sets(inventory)` counts worn pieces; `ItemTooltip.perk_rows` and `CharacterPanel.set_lines` show them. M58's heavy and light sets are two more `SetDef`s with a perk each (blocking: `parry_window` or `resist_*`; rolling: `roll_cost`), checked by `tests/perk_data_test.gd`.
- Stations: none exist. The arrival is built by `Arena._arrival_look` and `Arena.add_arrival_solids` (stones, torches) and the generated props of M38 (`anvil`, `weapon_stand`, `cauldron` are registered, not placed): a workbench and a smithy are two more generated props beside the arrival, interacted with by E like a shrine (`ShrineSite.nearest` and `GameClient.interact` are the pattern).
- Crafting UI: `InventoryPanel` (`client/inventory_panel.gd`) and `CharacterPanel` (`client/character_panel.gd`) are the patterns for a panel with intents; `Net.inventory_intent` with a new `Op` (append only) or a `Net.craft(recipe)` RPC; `Inventory.count_of`, `add`, `drop` for the materials; `Looting.objects` chests for "nearby chests".
- Game client: `game_client.gd` is at the 1000 line lint limit: put the station prompt and panel wiring into their own files.

## Checked against the code (2026-12-10, main at v0.46, protocol 51)

Where the code differs from the notes above, the code wins and this is how M58 is built:

- `Scatter.points` is not cached: every chunk job calls it. `TerrainChunks` keeps each built chunk's points (`TerrainChunks.points`, key to the list) so the server's tool hit test reads them without a new call; `TerrainView` already keeps them in its `Entry.points`.
- Collision: `ScatterShape.Solid` carries its point's `index`; `TerrainChunks._add_body` builds every solid and sets a felled one's `CollisionShape3D.disabled` (no rebuild of the chunk body); `TerrainChunks.refell(key)` turns them on or off when the diff changes, regrowth turns the shape back on.
- Visuals: a felled instance is not hidden by a zero basis (instances are grouped by kind and variant, the index in a group is not the point's): `TerrainView` re-packs that chunk's kept points without the felled ones (`TerrainView.pack(..., skip)`, variants counted from every point so no other tree changes its variant) and swaps the chunk's scatter node.
- Nearby chests: no chest stores things yet (the elite camps' chests are loot that is rolled when opened; storage chests come with M68), so crafting takes from the bag only; chests as a source wait for M68 (`docs/PLAN.md` §8).
- Upgrades (an item's level for more materials) are M59's (its brief: upgrade levels, sockets); M58 crafts only.
- Ore: `Scatter.Kind` has no ore vein, and a new kind would move every point. Outcrops are the ore rocks: stone and iron ore, tier 2, never regrow. Ore to iron scrap is one smithy recipe.
- The pickaxe swings like the axe: `ItemDef.weapon_type` `axe` (no new `WeaponType`, no new attacks, so `Combat.player_attacks()` keeps its indices); it gets its own `pickaxe` gear generator.
- Tool hits: the server checks after each rollback step (`NetworkRollback.after_process_tick`) at the first active tick of a melee swing; a resimulated tick may move a swing's start by a tick, so a peer's new swing must start after the last one's active end to count.
- Stations: `Layout.station_post(index)` puts the workbench and the smithy beside the arrival (like `dummy_post`); their solids go into `Arena.add_arrival_solids`, their looks are a new `workbench` generator and the registered `anvil` plus a `brazier` for the forge.
- Bots: `--debug-wield=axe_bronze` gives the axe, a new bot goal `gather` fells trees with it, walks the wood to the workbench and crafts; events `fell` and `craft` in the server log; scenario `tools/scenarios/gather_craft.json` expects `felled_min` and `crafted_min`.
- `game_client.gd` is at 1000 lines: the station prompt, panel and RPC wiring go into `client/crafting_view.gd`.

## Tasks (file level)

1. **Resource nodes (Opus).** New `sim/resource_nodes.gd` (`ResourceNodes`: `def_of(kind)`, `health_of(point)`, `tool_hits(def, item, stats)`, the diff by chunk and its JSON list), `sim/node_def.gd` and `data/nodes/*.tres` (tree_young, tree_grown, tree_old, rock, boulder, outcrop: tool, tier, health, drops, regrow seconds), `net/gathering.gd` (on every peer like `Shrines`: the diff `felled` chunk key to {index: world second}; server: tool hits after each rollback step, node health in server memory, drops through `Looting._scatter`, regrowth by `Looting.world_seconds`, never inside a player), `sim/scatter_shape.gd` (`Solid.index`), `sim/terrain_chunks.gd` (`points`, felled shapes disabled, `refell`), `net/net.gd` (`nodes`, `node_felled`, `node_regrown`, `node_hit`; `PROTOCOL_VERSION`), `net/game_server.gd`, `sim/world_save.gd` (`nodes` with `Scatter.VERSION`: a world saved under another scatter forgets its felled nodes). Tests `tests/gathering_test.gd`: the same seed gives the same keys on two peers; a felled tree stays felled after a world file round trip and for a late joiner's snapshot; its collision is gone after the change and back after regrowth; a hit replayed by rollback counts once.
2. **Tools and gathering feel (Sonnet).** `ItemDef.tool`, `tool_tier`; `axe_bronze` becomes a tier 1 axe; `data/items/axe_iron.tres`, `pickaxe_iron.tres`, materials `wood`, `stone`, `iron_ore`; a `pickaxe` gear generator; chips (`HitEffects`), chop, crack and bounce sounds (`tools/make_sounds.py`), the tree leaning and falling (a short-lived node in `TerrainView`), logs and stones as drops; the bounce of a weak tool (sound and a notice to the one who swung).
3. **Recipes and stations (Sonnet).** New `sim/recipe.gd` (`Recipe`: station, inputs, output, count, `needs_flag`; `Recipe.IDS`), `data/recipes/`, `net/crafting.gd` (server: in reach of the station, the flag, takes the inputs from the bag), `Net.craft`, `client/station_panel.gd` and `client/crafting_view.gd`, the workbench and smithy at the arrival (`Layout.station_post`, `Arena`, generators), tier 1 items with both sets (`data/sets/`, set perks in `data/perks/`, `Perks.IDS`, `SetDef.IDS`); the bot goal `gather` and the `gather_craft` scenario; `tests/crafting_test.gd`. Then detail M60's brief and close the milestone.

## Tasks (goals)

1. **Resource nodes (Opus).** Nodes in the sim from `Scatter.points` (their collision is M35's), the world's diff list, deltas and join snapshot, save and regrowth, tool hits. Tests: same seed gives the same nodes on two peers; a felled tree stays felled after a restart and for a late joiner; a player cannot walk through a tree; rollback replay near a node is deterministic.
2. **Tools and gathering feel (Sonnet).** Axe and pickaxe (attack defs, clips), chop and crack sounds, chips flying, the tree leaning and falling, logs and stones as drops (M23's loot feel), the bounce for weak tools.
3. **Recipes and stations (Sonnet).** `Recipe` data, the station panels (what you can make, what is missing, craft and upgrade), nearby chests as a source, tier 1 with both sets and their set perks. Then detail M60's brief and close the milestone.

## Out of scope

Placing stations in the world (M67). Farming and cooking (M69). Smelting chains (ore to bar is one recipe for now).

## Pitfalls

- A node's collision disappearing is a world change outside rollback: the owner may be predicted against a tree the server has already felled. Remove the collision on the tick the delta is applied and accept one small correction; never put nodes into rollback.
- Thousands of nodes: collision only inside loaded chunks; visuals stay `MultiMeshInstance3D`, with felled instances hidden by index.
- The seeded scatter is now gameplay: changing `Scatter.points` breaks saved worlds. Version it, and keep the old function for old saves or bump the save version on purpose.
