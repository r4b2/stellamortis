# M59 Upgrades and runes

Status: built (2026-12-10, v0.49.0), play-test pending.

## Goal

Gear grows with the player: the smithy raises an item's level with materials, and runes found in the world are set into sockets for extra effects. A good find stays useful for longer.

## Depends on

M58 (materials, stations, recipes), M51 (item instances and attributes). File level detail below (2026-12-10).

## Design

- Upgrade level on the item instance (0 to 4 per tier): each level raises base damage or armor by a fixed share and costs rising amounts of that tier's materials; done at the smithy. The cap rises with the station's level.
- Sockets: an item rolls 0 to 2 sockets by rarity. Runes are items: a damage type added to a weapon, resistance on armor, a small utility effect. Setting a rune is free at the workbench; removing one destroys it unless a rare tool is used.
- Rerolling one attribute at a cost, at a later station level.
- Salvage: breaking an item returns part of its materials and its runes' dust.
- All of it is server-side inventory work; nothing new is rolled back.

## Code as it is (what the tasks hook into)

Checked on 2026-12-10 against main at M53 (v0.48, protocol 53). The code wins where it differs.

- Item instances: `Inventory.Stack` (`sim/inventory.gd`) has `id`, `count`, `rarity`, `attrs`; `same` (only same instances merge), `copy`, `to_dict` (plain items keep their pre-M51 dict), `from_variant` (cleans everything a file or delta says: rarity and `Attributes.clean` only for `ItemDef.rolls()` items). Deltas (`cell_dict`/`changes_since`/`apply_cells`), world objects (drops, graves) and both save files go through `to_dict`/`from_variant`, so a new instance field travels everywhere once those two carry it. `Stack.attributes()` is what everything reads (`Stats.of`, `Loadout.armor_attributes`, `ItemTooltip.attribute_rows`): a legendary's fixed ones, else the rolled ones plus a trinket's passive.
- Saves: `CharacterSave.VERSION` 3, `WorldSave.VERSION` 2 (`SaveFile.read(path, newest)` keeps a newer file aside, older ones read as they are).
- What combat reads: the rolled back gear ints (`Loadout.of`: item indices, `armor` from the worn `ItemDef.defense` plus ARMOR attributes, `burden`, `flask`) and the unsynced `Stats` (`Stats.of(inventory, perks)`: the server's in `Inventories._restat`, put on the player in `_apply_gear`; the owner's from its copy in `GameClient`). Weapon damage scales by `ItemDef.damage` through the item index (`Loadout.damage_scale`) and by `Stats.melee_scale`/`ranged_scale` (the DAMAGE attribute, by weapon set). A block stops `Loadout.block_share(off_hand)` (`SimPlayer.block_share`, `sim_player.gd` at 991 lines).
- Rolls: `LootTable.roll` rolls rarity and `Attributes.roll` for each gear stack after all picks; `Looting.debug_stacks`; crafting (`Crafting.craft`) adds plain stacks (`Inventory.add`).
- Stations: `Recipe.STATIONS` workbench and smithy at `Layout.station_post` beside the arrival; `Crafting` (server, `Net.craft`, reach `Recipe.REACH` + `REACH_SLACK`, `inventories.changed`), `StationPanel` (one row per recipe), `CraftingView` (the E prompt, opens the panel). No station has a level; `World.flags()` lists the boss flags set.
- Content: materials wood, stone (no recipe uses it yet), iron_ore, iron_scrap, hide, bone, ember; crafter tree (`data/perks/crafter_*`), no crafting effect yet.
- Bots: `BotBrain` (990 lines) goal `gather` crafts at the workbench through a `craft` callable; `tools/playtest.py` counts `fell`/`craft` events; `GameServer` debug flags (`--debug-wield`, `--debug-belt`) shape the joining inventory.

## Decisions (2026-12-10)

- Instance fields: `Stack.level` (0 to `Tuning.upgrade_max` 4), `Stack.sockets` (0 to `Upgrades.MAX_SOCKETS` 2) and `Stack.runes` (rune item ids, at most `sockets`). `to_dict` writes them only when set, so older files and plain items keep their dicts; `from_variant` cleans them (only for items that can carry them). Both save versions go up by one (character 4, world 3) so an older game keeps a newer file aside; older files read with level 0 and no sockets.
- Upgradable: an item with an `ItemDef.upgrade` cost (materials of the first level; level n+1 costs n+1 times it). Legendaries get none (the suite's top end, the pitfall). Effect: weapons and ranged weapons `Tuning.upgrade_damage` percent per level into the set's damage (`Stats`, like a DAMAGE attribute of that cell); armor pieces `ItemDef.defense` times `Tuning.upgrade_armor` per level into the rolled back `armor` total (`Loadout.of`, a float sum before rounding); shields `Tuning.upgrade_block` per level on the block share (`Stats.block`, `Loadout.block_share(off_hand, bonus)`).
- Station level: there is no building yet (M67), so a station's level is 1 plus the boss flags set (`Upgrades.station_level(flags)`). The upgrade cap is `Tuning.upgrade_per_station` (2) per station level, at most `upgrade_max`; reroll needs `Tuning.reroll_station_level` (2: after the Warden).
- Runes are items of a new `ItemDef.Kind.RUNE` in `data/items/rune_*.tres` (not a `data/runes/` folder: they stack, drop and sort like items) with two attribute dicts, `rune_weapon` (weapons, ranged) and `rune_armor` (armor, shields): fire, frost and spirit damage or resistance, stone (damage percent or armor), wind (stamina cost or move speed). `Stack.attributes()` adds the socketed runes' side for its kind, so `Stats`, `Loadout` and the tooltip read them without change.
- Sockets roll with the instance: `Upgrades.roll_sockets(def, rarity, rng)` in `Tuning.socket_low`/`socket_high` per rarity (legendaries too), after the attributes (so a seed's attributes stay); crafted gear rolls its sockets at rarity 0.
- One RPC for all station work on an item: `Net.smith(op, cell, arg)` with `Net.SmithOp` UPGRADE, SOCKET (arg: the bag cell of the rune), UNSOCKET (arg: the socket), SALVAGE, REROLL (arg: the `Attributes.IDS` index replaced); the server answers with the cells and `Net.smithed(op)` (the owner's sound). A new server node `Smithing` (`net/smithing.gd`) beside `Crafting`, the same reach rule; it works on any cell (worn ones too) except SALVAGE (bag only), and restats the player through `Inventories.edited`.
- Unsocketing destroys the rune unless the bag holds a `rune_chisel` (rare loot from barrow elites and the Warden), which is kept.
- Salvage: half (rounded down) of the item's materials (its recipe's inputs, or twice its upgrade cost when no recipe makes it) plus the upgrade materials spent, at least one of each; `Tuning.salvage_dust` `rune_dust` per socketed rune. Dust makes runes at the workbench (`rune_stone` from dust and stone: stone gets its first use, `rune_fire` from dust and ember).
- Reroll: `Tuning.reroll_cost` materials; the attribute is replaced by a fresh roll among those the item can carry and does not have (`Attributes.reroll`), the value in its rarity's range.

## Tasks (file level)

1. **Instances, upgrades and sockets (Opus).** `sim/upgrades.gd` (`Upgrades`, pure: `upgradable`, `socketable`, `cost(def, level)`, `cap(flags)`, `station_level`, `damage`/`armor`/`block` bonus of a stack, `roll_sockets`, `rune_effect(rune, def)`, `salvage(stack)`), `Inventory.Stack` (`level`, `sockets`, `runes`, `same`, `copy`, `to_dict`, `from_variant`, `attributes`), `ItemDef` (`upgrade`, `rune_weapon`, `rune_armor`, `Kind.RUNE`), `Tuning` "Upgrades", `Stats` (`block`, the upgrade damage), `Loadout.of`/`block_share`, `SimPlayer.block_share` (one line), `LootTable.roll` and `Crafting` roll sockets, `Inventories.edited`, `net/smithing.gd`, `Net.smith`/`smithed`/`SmithOp`, `GameServer` wiring, save versions; upgrade costs on the tier 1 gear and the rune items (built here rather than in task 2, so the tests can set them: `rune_fire`, `rune_frost`, `rune_spirit`, `rune_stone`, `rune_wind`, `rune_dust`, `rune_chisel`, `Items.IDS` append only); tests `tests/upgrade_test.gd` (cost and cap, each op at the station and refused out of reach or without materials, the combat numbers move, a stack with every field round-trips the character and world file and a delta, an old file reads at level 0).
2. **Runes, salvage, reroll and views (Sonnet).** Loot table entries, the two rune recipes, `StationPanel` sections (smithy: the gear with level, cost, Upgrade, Reroll per attribute, Salvage; workbench: sockets with Set and Remove), `ItemTooltip` rows (level in the title, sockets), `upgrade`/`socket`/`salvage` sounds (`tools/make_sounds.py`), `docs/PLAYTEST.md`. Runes have no look of their own (no `ItemIcons` entry: their slot draws the glyph, `docs/PLAN.md` §8).
3. **Bots and close (Sonnet).** `--debug-smith` (materials, a rune and a socketed sword at join), bot goal `smith` in `client/bot/bot_smith.gd` (to the smithy, upgrade the main hand to the cap, to the workbench, set the rune), events `upgrade`/`socket`/`salvage`/`reroll`, `tools/playtest.py` counts, scenario `tools/scenarios/smith_runes.json` with `upgraded_min` and `socketed_min`; `tests/smith_view_test.gd` (panels, tooltip, rune loot, `BotSmith.next`); PLAN §6 and §8, `CLAUDE.md`, `VERSION` 0.49, protocol 54.

## Out of scope

Enchanting with random outcomes that can destroy items. Rune words. Station building and station levels of their own (M67). A crafter perk for cheaper upgrades.

## Pitfalls

- Every instance field must survive the character file round trip and old files.
- Upgrades multiply with rarity and perks: let the M24 suite check the top end does not trivialize bosses.
- `Stats` is not recorded by rollback (M51's open item 3): an upgrade of a worn weapon changes the numbers of a resimulated tick, like an equip. Station work happens standing at a station, out of a fight.
- Adding loot entries changes the seeded picks of those tables: tests that pin a seed's pile must be checked.
