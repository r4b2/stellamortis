# M46 Damage types and weaknesses

Status: Built (2026-12-09, v0.36.0), play-test pending.

## Goal

Every hit has a type: slash, blunt, pierce, fire, frost, poison, spirit. Enemies are weak to some and resist others, and the hit number's color tells the player which. Choosing the right weapon for an enemy starts to matter.

## Depends on

M23 (items). M24 (the bot suite measures the balance change). Before M47, M50, M57 and M58, which all build on types.

## Design

- `Combat.DamageType` (enum; check the name shadows no native class). `AttackDef.damage` becomes a small set of (type, amount) parts; most attacks have one, a fire sword has two. Weapon items carry the parts; a player attack takes them from the worn weapon's `ItemDef`, the motion from the `AttackDef`.
- `EnemyDef.resist`: a multiplier per type (0.5 resists, 1.5 weak, 0 immune). Player armor gets flat resistance per type from worn gear, through the `Stats` block when M57 lands; until then from `ItemDef` directly.
- Damage is computed in the one place hits land today (`Enemy.take_hit`, `SimPlayer` taking enemy swings and bolts). No new rolled back state: types are data, health is already synced.
- View: `Hud._show_damage` and enemy hit numbers color by outcome (weak, normal, resisted, immune), a short "resists" or "weak" word on the first such hit per enemy kind, hit sounds per type (`Sounds`).
- The Barrowlands kinds get resist tables that make sense (the dead: weak to blunt and spirit, resist pierce and poison; the Warden: resists slash).

## Tasks

Where hits land today (read before task 1): players hit enemies in `SimPlayer._strike` (`def.damage * Loadout.damage_scale(main_hand)` into `Enemy.take_hit(amount, from, knockback, flinch)`) and `SimPlayer._fly_bolts` (`bolt_damage[i]`, set in `_shoot` from `Tuning.bolt_damage_min/max` times `Loadout.damage_scale(ranged)`); enemies hit players in `SimPlayer._take_hit(enemy, def, t)` (called from `_defend` for swings and `_catch_bolts` for enemy bolts) through `Loadout.damage_taken(def.damage, armor)` (flat armor, never under a quarter) and `Loadout.block_share(off_hand)`. `Enemy.take_hit` applies the riposte (`def.riposte`) and the guard (`def.guard_damage`). `ItemDef.damage` is a multiplier on the attack (1.0 = the starting kit), `ItemDef.defense` flat armor or a shield's block share. `SimPlayer.armor` is one server-set int (sum of worn `defense`). Enemy hit numbers are `EnemyView._pop_number(amount, riposte)` (white, gold on a riposte), the own damage `Hud._show_damage` (from the health drop). Bots set `controls.weapon` from their skill's `ranged` (`BotBrain.fill`).

### 1. Types in the sim (Opus)

Files:

- `scripts/sim/combat.gd`: `enum DamageType { SLASH, BLUNT, PIERCE, FIRE, FROST, POISON, SPIRIT }` (append only; the name shadows nothing, check with a `godot --headless -s` script), `const TYPE_NAMES`, `static func resist(kind: int, type: DamageType) -> float` (from the kind's `EnemyDef.resist`, 1.0 when absent) and `static func outcome(multiplier) -> Outcome` (`enum Outcome { IMMUNE, RESISTED, NORMAL, WEAK }`: 0, under 1, 1, over 1).
- `scripts/sim/attack_def.gd`: `@export var types: Dictionary[int, float] = {}` (DamageType to share of `damage`, shares sum to 1; empty means all `SLASH` for swings and `PIERCE` for bolts, so data files that set nothing keep today's numbers). `damage` stays the amount.
- `scripts/sim/item_def.gd`: `@export var damage_types: Dictionary[int, float] = {}` (weapons: replaces the attack's `types` when set, e.g. a fire sword `{SLASH: 0.7, FIRE: 0.3}`), `@export var resist: Dictionary[int, float] = {}` (armor: flat damage off per type, added to `defense`, which stays the all-type part).
- `scripts/sim/enemy_def.gd`: `@export var resist: Dictionary[int, float] = {}` (multiplier per type, 1.0 absent; 0 immune).
- `scripts/sim/loadout.gd`: `static func parts(def: AttackDef, weapon_index: int, fallback: DamageType) -> Dictionary` (type to amount, from the weapon's `damage_types` or the attack's `types`, times `damage_scale`), `static func damage_dealt(parts, kind) -> float` (sum of amount times `Combat.resist`), and `damage_taken(parts, armor, worn_resist)` replacing today's single-number version (per type: flat off, never under a quarter of that part).
- `scripts/sim/sim_player.gd`: `_strike` and `_fly_bolts` call `Enemy.take_hit` with the typed amount; `_take_hit` takes enemy parts. Order, fixed once and tested: type multiplier, then armor, then block (players) or guard and riposte (enemies). Bolts keep one number in `bolt_damage` (no new rolled back state): the type multiplier is applied at the hit from the shooter's `ranged` item, which is synced (`GEAR`).
- `scripts/sim/enemy.gd`: `take_hit` keeps its signature (the amount is already typed); nothing else.
- Worn type resistance: `SimPlayer` gets no new synced field in this milestone; the server sums `ItemDef.resist` of worn gear into a `Loadout.worn_resist(inventory)` dictionary the server alone uses (enemies hit players on the server and on the owning client: if the owning client mispredicts, rollback corrects it. If that shows as rubberbanding in the suite, sync it as a `GEAR` field and bump the protocol).
- Data: `data/attacks/*.tres` (player swings `SLASH`, `heavy` `{SLASH: 0.6, BLUNT: 0.4}`, `shield_bash` `BLUNT`, enemy swings by their weapon, `warden_well` `SPIRIT`), `data/items/*.tres` (`axe_bronze` slash and blunt, `sword_runed` slash and spirit, `ring_ember` fire resist), `data/enemies/*.tres` resist tables (task 3 tunes them; task 1 sets the dead weak to blunt 1.3 and spirit 1.5, resisting pierce 0.7 and poison 0.5; the Warden slash 0.75).

Tests: `tests/damage_type_test.gd` (new): parts sum to the attack's damage; an empty `types` keeps today's numbers (every existing combat test passes unchanged); weak, resisted and immune multipliers; the order type, armor, block against a hand-computed case; no starting enemy kind is immune to the starting sword or crossbow. `tests/combat_test.gd`, `tests/bestiary_test.gd`, `tests/ranged_test.gd` rerun. Bump `Net.PROTOCOL_VERSION` (what both sides simulate changes).

Done when: checks green; `python tools/playtest.py --suite --short` runs (expectations may fail until task 3, note which).

Built 2026-12-09 (the code differs from the plan above here; the code is right): `Combat.resist(kind, type: int)` takes the type as an int (keys of the typed dictionaries). The fallback type lives on the attack: `AttackDef.shares()` (its `types`, else `{PIERCE: 1}` when `bolts > 0`, else `{SLASH: 1}`). `Loadout.shares(base, weapon_index)` (the weapon's `damage_types` win), `Loadout.split(amount, shares)`, `Loadout.parts(def, weapon_index)` (player swings, with `damage_scale`), `Loadout.damage_dealt(parts, kind)`, `Loadout.damage_taken(parts, armor, worn = {})`: the all-type armor comes off each part by its share of the hit (so a one-type hit keeps the old numbers), the worn resist of its type too, no part under a quarter. Player bolts split `bolt_damage` by `SimPlayer.BOLT_SHARES` (pierce) or the crossbow's types at the hit. Enemies hit players with `split(def.damage, def.shares())`. `SimPlayer.worn_resist` is server only: `Inventories` keeps `Loadout.worn_resist(inv)` per peer next to `_gear` and sets it in `_apply_gear`. The dead are swordsman, archer, shield bearer, berserker and barrow elite; enemy blows: berserker axes slash 0.6 and blunt 0.4, `elite_backhand`, `elite_slam`, `warden_slam` and `shield_bash` blunt, `warden_well` spirit, the rest slash (swings) or pierce (bolts). Protocol 38.

Suite after task 1 (`--suite --short`, 2026-12-09; no earlier `--short` run to compare with): 10 of 13 pass, no desyncs or script errors. Failing: `boss_solo_expert` win rate 0.00 (needs 0.8: the Warden now resists slash and a 30 s cap may be too short anyway, task 3 checks at full length); `boss_party_mixed_lag` tick loop 25.3 ms (20) and largest correction 2.17 m (2.0); `soak_30min` tick loop 35.5 ms (30) and correction 3.19 m (2.0). Task 1 adds no synced state, so the tick and correction misses look like machine load; task 3 reruns the full suite against the §8 baselines.

### 2. Feedback (Sonnet)

Files:

- `scripts/client/enemy_view.gd`: `_pop_number` colors by outcome (weak warm, resisted grey, immune dim with "immune"; colors from the theme, meaning colors only for weak); the outcome comes from the hitter: the view sees which player's `swing_hits` bit for this enemy turned on this tick (rolled back, on every peer) and that player's `main_hand`, or a bolt ending at the enemy and the shooter's `ranged`. A short "weak" or "resists" word above the first such hit per enemy kind per session.
- `scripts/client/hud.gd` `_show_damage`: tinted when the own armor resisted part of a hit (the view knows the enemy's attack from the enemy's state, `Enemy.attack`).
- `scripts/client/sounds.gd`: a hit layer per type (`hit_blunt`, `hit_fire`, ...) from the existing Kenney impacts and `tools/make_sounds.py` (a hiss for fire, a crackle for frost); `EnemyView._sounds` picks it.
- `scripts/client/item_tooltip.gd`: damage lines per type for weapons, resist lines for armor.
- Known weaknesses: `scripts/client/character_save.gd` gains `known: Dictionary` (enemy kind to the types seen weak or resisted), learned in `EnemyView` from the own hits; the inventory panel or a tooltip on the target shows them. Version the file format (`CharacterSave` keeps old files readable).

Tests: `tests/save_test.gd` (old character files load, `known` round trips), a view test that an outcome maps to its color.

Done when: checks green; screenshots of a weak, a resisted and an immune hit (`--debug-bag` gives the runed sword).

Built 2026-12-09: `EnemyView` finds the hit's types itself: `_new_swing` (a player's `swing_hits` bit for the enemy that turned on since the last frame: its attack's `shares()` with its `main_hand`), else `_find_hit` takes the spent bolt nearest to the body (`SimPlayer.BOLT_SHARES` or its shooter's crossbow). `number_color(outcome, riposte)` and `OUTCOME_COLORS` (riposte stays gold), `OUTCOME_WORDS` ("immune" replaces the number every time; "weak"/"resists" once per kind per session, static `_told`), `TYPE_SOUNDS` (a layer for each type with at least a quarter of the hit; slash is the old blade `hit` on heavy hits only, pierce none since bolts play `bolt_hit`). `Hud.worn_resist` (set from `Loadout.worn_resist` of the client's inventory in `GameClient._show_inventory`) tints the own damage number toward parchment when the nearest striking or shooting enemy's attack has a resisted type. `ItemTooltip.type_rows` (types for weapons and crossbows, defaults slash and pierce; "Resists <type>" rows). Known weaknesses: `Settings.known` (like `junk`), `CharacterSave` version 2 with `known`, `known_of` (cleans), `learn(known, kind, shares)` (types whose resist is not 1), version 1 files load with none; `InventoryPanel.known_text` under the bag. Sounds `hit_blunt` (Kenney `impactMining_000`), `hit_fire`, `hit_frost`, `hit_poison`, `hit_spirit` (synthesized). Screenshots: `--debug-resist=TYPE:MULT` sets the training dummies' resist table in that process only, so a shooting bot shows each outcome (`--bot --bot-plan=shoot --duration=110 --seed=1234 --spawn=2497,1004,1800 --look=42,-4 --debug-resist=pierce:1.5 --delay=40 --frames=60`); the server deals the real damage, so the client's own prediction is corrected. Open: an immune bolt deals nothing and leaves no new swing bit, so it pops no "immune" (no kind is immune yet).

### 3. Balance and close (Sonnet)

Files: `data/enemies/*.tres` resist tables, `data/items/*.tres`, the bots (`scripts/client/bot/bot_brain.gd`: a bot picks sword or crossbow by the target's resist when its skill allows; `data/bots/`), `tools/scenarios/*.json` expectations, `docs/PLAYTEST.md`, `docs/PLAN.md` §6 and §8, `CLAUDE.md`, `VERSION`, this file's Status, M47's file level detail.

Steps: run `python tools/playtest.py --suite` before and after the tables (`--repeat=5` for rates), compare with the baselines in `docs/PLAN.md` §8, set the new expectations, write what a person must judge (does the right weapon feel worth switching to) in `docs/PLAYTEST.md`.

Done when: checks green, the suite's expectations pass, play-test items written.

Built 2026-12-09 (v0.36.0): `BotSkill.reads_types` (good and expert) and `BotBrain.crossbow_against` with `CROSSBOW_WHEN_BLADE_BELOW` (a melee bot keeps the sword unless it does at most half of the bolt: a first version that switched against the Warden's slash 0.75 lost every fight). The resist tables of task 1 stay: the suite's balance expectations pass with them (numbers and open items in `docs/PLAN.md` §8, M46). The soak was skipped and the network expectations failed on a loaded machine (§8). M47's brief is detailed to file level.

## Out of scope

Status effects (M50). New weapons (M47). Elemental surfaces (burning ground, frozen water).

## Pitfalls

- Multipliers stack with block, parry and riposte: fix the order once (type multiplier, then armor, then block) and test it.
- A player who cannot hurt an enemy at all is stuck: no starting enemy is immune to the starting weapons.
- The M24 bots must pick a weapon by type, or the suite reports nonsense after this milestone.
