# M61 Jarnfell

Status: built (2026-12-11, v0.51.0), play-test pending (`docs/PLAYTEST.md`).

## Goal

The third realm, behind the jotun's gate: ash, slag and dead forges under heavy gravity. Jumps are short, rolls cost more, bolts drop fast, and the enemies are armored. It ends with the forge king and gives the tier 3 gear.

## Depends on

M60 (the second realm and every hook a realm needs). File level detail below (2026-12-11, by M60's last task, against M60 at v0.50, protocol 55).

## Design

- `RealmDef` `jarnfell`: gravity about 18 m/s². Gate open while `jotun_fallen`.
- Biome: black rock, ash fields, slag rivers that glow (the one warm color: it means damage), ruined forges and chains. Standing in slag burns (a damage zone in the sim).
- Enemies: the iron brute (heavy armor from every side, slow; only parries and heavy attacks open it), the ash crawler (weak, comes in groups of 4 to 6, the pool's cheap filler), the forge thrall (throws slag that leaves a burning area: reuses M60's ground areas).
- Resources: ore and coal; tier 3 recipes, two sets, perk tree tier 3.
- Boss: the forge king. A hammer combo, a gravity slam that pulls players in and then throws them back (reuses `Gravity.pull`, the Warden's well), and in phase 2 slag that floods parts of the arena. Sets `king_fallen`.

## Code as it is (what the tasks hook into)

- Realms: `Layout.realms()` loads `["barrowlands", "myrkfen"]`: append `"jarnfell"` (order is saved state). `RealmDef` has `title`, `boss_title`, `boss_kind`, `boss_flag`, the water shaping numbers (`water_floor`, `dry_rise`, `boss_island`; 0 is off, leave them off: Jarnfell has no water) and `gravity`. Put its `center` clear of both others (Barrowlands (2500, 0, 1800), Myrkfen (-2500, 0, 1800), radius 800 each; their `reach()` must never overlap). `Layout.set_world_seed` builds a gate pair between each realm and the next (`_gate_pair(realms[i-1], realms[i])`, the forward gate needs the earlier realm's `boss_flag`): a third realm gets "To Jarnfell" behind Myrkfen's arrival at once, but that spot already holds Myrkfen's gate back. Give `_gate_pair` a side offset per gate (Myrkfen then has two gates 10 m behind its arrival) and check `Arena._sealed`, `add_arrival_solids` and `Arena._arrival_torches` for both.
- Pool: `World.POOL` 20, one boss slot per realm before `Spawner.FIRST_SLOT` (2 now): a third realm makes it 3 and leaves 17 spawner slots; `World._add_pool` asserts it. Measure the load test after the change.
- Camps: `Spawner.CAMPS` is keyed by realm id (`[RECIPES, ROAMERS]`); add Jarnfell's tables. Crawler groups that share one camp point need a new spawn shape (several slots, one post): `Spawner._dress` places one kind per point today.
- Ground areas (M60): `GroundAreas` (`sim/ground_areas.gd`) holds an enemy's rolled back area slots (`Enemy.area_pos`/`area_life`/`area_attack`, packed after the bolts in `net_combat` only while one lasts); `AttackDef.area_time`, `area_radius`, `area_slow`, `area_dps`, `area_wave`; a lobbed shot (`AttackDef.lob`) leaves its area where it lands (`Enemy.SHOT_AREA`), a melee attack at its feet plus `offset`. `Mire.catch` (called from `SimPlayer._defend`) applies the hurt, `Mire.scale` the slow. The thrall's burning slag is an area with `area_dps` (and a burn buildup: `Status` is not applied by areas yet, add it in `Mire.catch` if the slag should set burning). `EnemyDef.area_slots` is per kind; every pool slot gets the most of any kind.
- Damage zones: the slag river is terrain, not an enemy's area. `Mire` (`sim/mire.gd`) is where wading lives (`Mire.wade_depth`, a pure function of the feet and the realm's water line): a slag burn by position belongs beside it (a pure "in slag" test from `Terrain.Field`, damage in `Mire.catch`), not in `sim_player.gd` (991 lines).
- Bosses: `EnemyDef.Behavior` has `BOSS_WARDEN` and `BOSS_JOTUN`; `EnemyDef.is_boss()` is the one "is a boss" test (phase 2, always alerted, kills the downed, HUD bar). The forge king is `BOSS_KING` with a static class like `Jotun` (`sim/jotun.gd`): add it to `is_boss()`, `Enemy._rollback_tick`, `BotBrain._wants` (`&"boss"`), `MapPanel.KIND_COLORS`. The pull reuses the Warden's well (`EnemyDef.well_attack`, `well_time`, `well_reach`, `well_pull`, `Gravity.pull`); the throw back is new (a push at the well's end). `EnemyView` adds the well only for kinds with a `well_attack`.
- Looks: `FenLooks` (`client/fen_looks.gd`) shows how a realm's kinds get their bodies and gear before `EnemyView._make_model`; make a `ForgeLooks` beside it rather than growing `enemy_view.gd`. Palette roles: a new role goes to every palette and to `docs/STYLE.md` (M60 added `resin` and `rust`).
- Scatter and nodes: `Scatter._candidates` branches by `realm.biome` (`_kind` for the Barrowlands, `_fen_kind` for `myrkfen`); add a Jarnfell branch and keep the others byte for byte (the `gathering_test` hash). New kinds append after `BOG_IRON`; `Scatter.is_tree` decides axe and fall; `ResourceNodes.def_of` maps kinds to `data/nodes/`. Coal and ore nodes are pickaxe nodes of tier 3 (`ItemDef.tool_tier` 3 tools from a tier 3 recipe).
- Tier 3: `Recipe.needs_flag` `jotun_fallen`; sets like `feniron`/`resinhide` (3 pieces, one set perk, `perk_data_test`); tier 3 perks are tree perks with `Perk.level` (M60's tier 2 opens at 12; `Levels.cap` is 10 + 10 per flag, so tier 3 at 22 needs two fallen bosses). The trees hold 12 perks each and `perk_data_test` allows 8 to 12 and caps the sums (`LIMITS`): raise both on purpose.
- Gravity: Myrkfen's 3.5 m/s² carried a sprint jump about 27 m (inside `TerrainChunks.LOAD_RADIUS` 150). At 18 m/s² check `StepUp.try`, jump heights, `Combat.aim_target` for bolts (they drop fast) and lobbed shots (`GroundAreas.lob` takes any gravity).

### Re-check (2026-12-11, v0.50, protocol 55)

The code wins where it differs; these are the choices the tasks follow.

- Realm sizes: the Barrowlands' radius is 1000 (reach 1300), Myrkfen's 800 (reach 1100). Jarnfell at center (0, 0, -2500), radius 800: about 4970 m from both, no reach overlaps. Nothing else stands near it (the old hub at the origin is gone).
- Gates: `_gate_pair` puts every gate on the arrival's back line (`GATE_BEHIND` 10 m, side 0). Side offset by index: a realm with both a way back and a way on gets the way back at `GATE_SIDE` m left and the way on at `GATE_SIDE` m right; a realm with one gate keeps it in the middle (the Barrowlands' gate and every test that walks it stay where they are). `Arena.add_arrival_solids` and `_portal` already build from `Layout.portals()` positions; the arrival torches stand 3 m behind at 5.5 m to each side, clear of gates 10 m behind at ±4 m. `portals()` order stays `[B->M, M->B, M->J, J->M]` (tests index 0 and 1).
- Slag is the realm's liquid: `RealmDef.slag` (bool) makes `water_level` a slag level. Wading depth (`Mire.wade_depth`) is reused as "in slag"; the burn is `Tuning.slag_dps` (fire) and `slag_burn` buildup per second in `Mire.catch`, nothing in `sim_player.gd`. The water shaping numbers (`water_floor`, `dry_rise`, `boss_island`) keep the slag shallow, the arrival and the boss disc dry, so "rivers" are shallow slag pools in the low ground (a true river course would need new terrain shaping: an open item). `WaterView` keys its material by realm (the shortcut comment there) and the water shader gets an emission for slag (built: no new palette role; the glow is the palette's `ember`, the meaning color of danger, and the crust is Jarnfell's `water`). Scatter and cover already skip the ground under the line; `Spawner._fits`/`_members` skip it too in a slag realm (Jarnfell only, so the other realms' streams stay).
- "Rolls cost more": `RealmDef.roll_cost` (1.0 default, Jarnfell 1.5), read through `Mire.roll_scale(feet)` on the one line in `SimPlayer` that spends roll stamina. Jumps and bolts follow the gravity already.
- Armor (`EnemyDef.armor`, 1.0 = none): in `Enemy.take_hit`, a hit that is not a `critical` (heavies, counters, daggers' lights), not on a parried STAGGER and not on a BROKEN enemy deals and drains `armor` of its damage and poise. One line beside the guard; works for bolts and throws the same way.
- Crawler packs: a lone roamer whose kind is in `Spawner.PACKS` (kind -> [min, max]) becomes a pack at its point: `PACK_MIN` to `PACK_MAX` members on a ring `PACK_RING` m around the one post, all in the roamer's camp (unit), drawn from a generator of its own so the layout stream stays. Units already take any member count (`_units`, `_wake_near` needs that many free slots).
- Area burn: `AttackDef.area_buildup` (status points per second inside an area, M60 areas had none) read in `Mire.catch` through `Status.hit_player`; the M60 areas keep none.
- The king's throw back: `King` (`sim/king.gd`) starts a 360° burst attack with a big `knockback` on the tick its well ends (player knockback from an enemy hit already exists in `SimPlayer._take_hit`). Phase 2 flood: its shot is a fan of lobbed slag (`spread_degrees` 360) that leaves long burning areas around it.
- Tier 3 tool: no `tool_tier` 3 item exists yet (the iron pickaxe is 2): a fen-iron pickaxe from a `jotun_fallen` recipe opens the tier 3 nodes.
- Trees hold 12 perks; tier 3 adds 2 per tree at level 22: `perk_data_test` allows up to 14, and its limits rise where the new perks need it.
- `bot_brain.gd` is at 996 lines: `_wants(&"boss")` reads `is_boss()` of the kind instead of naming kinds (same line count).

## Tasks

1. **Realm and biome (Sonnet).** Realm def, shaping, slag view and burn zone, scatter, light, ambience.
2. **Enemy kinds (Opus for behaviors, Sonnet for defs and looks).** Armor that only breaks on parry or heavy (`EnemyDef.armor`), groups that share one camp point, the thrall.
3. **Resources and tier 3 (Sonnet).**
4. **The forge king (Opus).** Then detail M62's brief and close the milestone.

## Out of scope

Heat as a survival stat. Mounts.

## Pitfalls

- Crawler groups fill the pool fast: check the load test with a group awake per player.
- High gravity changes `SimPlayer._step_up` and jump heights: rerun `movement_test.gd` on the realm.
- Slag glow must not break the color rule: warm glow means danger, nothing else in the realm glows warm except torches.
