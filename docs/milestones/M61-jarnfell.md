# M61 Jarnfell

Status: planned.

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
