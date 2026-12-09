# M47 Weapon types

Status: Built (2026-12-09, v0.39.0), play-test pending.

## Goal

Weapons differ by how they fight, not only by numbers: sword, axe, mace, spear, greatsword, daggers and bow each have their own attack chain, reach, speed and stamina cost. A player finds the type that suits them.

## Depends on

M46 (types give each weapon its damage). M39 (gear generators draw the new weapons). M24.

## Design

- `WeaponType` data (`data/weapons/<type>.tres`): the light chain (a list of `AttackDef` ids, linked by `next` as enemy combos already are), the heavy, block strength, parry window, move speed while swinging, the UAL clips.
  - Sword: balanced three-hit chain. Axe: two wide slow hits, high damage. Mace: blunt, short reach, high stagger. Spear: long thrusts in a narrow arc, keeps enemies away. Greatsword: two-handed, slow sweeps, no shield. Daggers: fast four-hit chain, short reach, bonus from behind (M49). Bow: faster than the crossbow, weaker, arcs more.
- `SimPlayer` looks the chain up by the worn weapon's type instead of `Combat.PLAYER_ATTACKS`; `SimPlayer.weapon` (sword or crossbow today) becomes "melee or ranged slot", the type comes from the item id that is already rolled back.
- Two-handed weapons empty the off hand; the inventory shows it.
- Two weapon sets (play-test 2026-11-18): set 1 is main and off hand, set 2 takes any weapon (two-handed, bow, crossbow) instead of only the crossbow; keys 1 and 2 switch; M42's weapon bar shows both. `SimPlayer.ranged` becomes the second set's item.
- Enemies can use the same types (`EnemyDef` names a weapon type or keeps its own attacks).

## Tasks

Where weapons live today (read before task 1): `SimPlayer.weapon` is `Weapon { SWORD, CROSSBOW }` from `PlayerControls.weapon` (input, in `PlayerControls.INPUT`), rolled back in `SimPlayer.STATE` and `COMBAT`. Light attacks start at `_start_attack(0, ...)` and chain through `AttackDef.next` looked up with `Combat.PLAYER_ATTACKS.find(def.next)` in `_keep_acting`; the heavy is `HEAVY_ATTACK` (3). `SimPlayer.attack` is a `u8` index into `Combat.PLAYER_ATTACKS` (`net/wire.gd`). `Loadout.parts(def, main_hand)` already takes the weapon's types (M46) and `damage_scale`. Generators exist for `sword`, `axe`, `greatsword`, `crossbow` and the shields (`client/meshgen/kinds/gear/`, registered in `Generators._builtins`); mace, spear, daggers and bow do not. UAL clips (UAL1 and UAL2): `Sword_Attack`, `Sword_Regular_A/B/C` (and `_Rec`), `Sword_Regular_Combo`, `Sword_Dash_RM`, `Melee_Hook`, `Punch_Jab`, `Punch_Cross`, `OverhandThrow`, `TreeChopping_Loop`, `Shield_Dash_RM`, `Pistol_*`, `Spell_Simple_*`: no spear, two-handed, dagger or bow clips (pitfall below).

### 1. Chains by type (Opus)

Files:

- New `scripts/sim/weapon_type.gd` (`WeaponType`, not `Weapon`: that is `SimPlayer.Weapon`; check the name shadows no native class): `light: StringName` (first attack id, the chain follows `next`), `heavy: StringName`, `two_handed: bool`, `ranged: bool`, `block_share: float`, `parry_window: float`, `swing_move: float` (walk scale while attacking), `idle_clip`, `block_clip`. Files `data/weapons/<id>.tres`: `sword` (today's numbers: `light_1`, `heavy`), `axe`, `mace`, `spear`, `greatsword`, `daggers`, `crossbow` (ranged), `bow` (ranged).
- `scripts/sim/item_def.gd`: `@export var weapon_type: StringName` (weapons, crossbows and bows; empty = `sword` for `Slot.MAIN`, `crossbow` for `Slot.RANGED`).
- `scripts/sim/combat.gd`: `PLAYER_ATTACKS` becomes every player attack id of every type, built from the weapon files in a fixed order (sorted ids), so `SimPlayer.attack` stays one `u8` index (at most 255 attacks: assert it); `Combat.weapon_type(item_index) -> WeaponType`.
- `scripts/sim/sim_player.gd`: `_start_attack` takes the first light and the heavy from the weapon type of the item in the active set (`main_hand` for set 1, `ranged` for set 2); `HEAVY_ATTACK` goes away; `_keep_acting` follows `next` as today. `weapon` keeps two values but means set 1 or set 2; set 2 may hold a melee weapon (two weapon sets, play-test 2026-11-18). A ranged type keeps today's `DRAW`/`SHOOT` (bow numbers from its `WeaponType`, crossbow from `Tuning` as today). Block uses the type's `block_share` with a two-handed weapon (no shield), `Loadout.block_share(off_hand)` otherwise.
- `scripts/sim/inventory.gd`: equipping a two-handed weapon in `MAIN` moves the off hand to the bag (and equipping a shield with a two-handed main moves the weapon); `Cell.RANGED` accepts any weapon item (set 2). Server-side, in `Inventory.equip`/`move`, tested in `tests/weapon_type_test.gd` (inventory_test is at the lint limit of 20 tests).
- `scripts/sim/loadout.gd`: nothing new beyond the set 2 item feeding `parts` when set 2 is a melee weapon.
- `Net.PROTOCOL_VERSION` (the attack table changes).

Tests: `tests/weapon_type_test.gd` (new): each type's chain length and that every `next` resolves; `PLAYER_ATTACKS` order is stable and under 256; a two-handed equip empties the off hand; set 2 with an axe swings the axe chain; `tests/combat_test.gd`, `tests/gear_test.gd` and `tests/damage_type_test.gd` pass unchanged with the sword (today's numbers). `python tools/run_load_test.py` still holds 29 tps.

Done when: checks green, the load test holds, `--suite --short` runs.

As built (task 1): `PLAYER_ATTACKS` became `Combat.player_attacks()` (cached, sorted; `Combat.player_attack_index(id)`), types are listed in `Combat.WEAPON_TYPES`; `WeaponType` has `draw_scale`, `shot_speed`, `shot_damage`, `shot_stamina` (scales on Tuning's crossbow numbers; the crossbow is 1) and `attacks()`/`chain_length()`; `SimPlayer.active_item()`, `weapon_type()`, `block_share()` (the shield only with set 1 and a one-handed main), `draw_ticks()` (shots always come from set 2); the parry window is the type's. Daggers are two-handed (a pair). Placeholder attacks for every type exist (`axe_1`, `mace_heavy`, ...) and one item, `greatsword`; task 2 tunes them. `combat_test` asserted the raw index 2 for `light_3`: it now asks `player_attack_index`.

### 2. Content (Sonnet)

Files: `data/attacks/` (each type's chain and heavy, `types` by M46: axe slash and blunt, mace blunt, spear pierce, daggers pierce and slash, greatsword slash), `data/weapons/*.tres` numbers, `data/items/` one or two items per type (`weapon_type`, `look`, `look_params`), `data/loot/*.tres`, new generators `client/meshgen/kinds/gear/mace.gd`, `spear.gd`, `daggers.gd`, `bow.gd` by `docs/STYLE.md` and `GearKit` (hand gear origin at the grip along +Y; length matches the attack's `reach`), registered in `Generators._builtins`; `ItemIcons` renders them; `docs/STYLE.md` budgets if a new budget kind is needed.

Tests: `tests/meshgen_test.gd` budgets for the new kinds; `tests/weapon_type_test.gd` checks each item's `look` exists and its reach matches the model length within 10 %.

Done when: checks green, `--gallery=items` screenshot with every type.

As built (task 2): items `mace_iron`, `spear_ash`, `daggers_seax` (rarity 1), `bow_yew` (rarity 1) and task 1's `greatsword`; the `daggers` look is one blade (the view puts one in each hand); `GearKit.length(look, params)` replaces the per-look match in `gear_look_test`; reach is checked as 1.3 m plus the model's length within 10 % of the type's first light swing. The elite chest takes only uncommon or better, so the seaxes and the bow are its new entries.

### 3. Views and bots (Sonnet)

Files: `client/player_view.gd` (idle, block and attack clips by `WeaponType`; `AttackDef.animation` per attack; a clip played at another speed where UAL has none), `client/character_model.gd` `GRIPS` for the new props, `client/weapon_bar.gd` (two sets, set 2 any weapon), `client/inventory_panel.gd` (a two-handed main greys the off hand cell), `client/item_tooltip.gd` (type name, reach, speed), `client/bot/bot_brain.gd` (reach and chain length from the worn type instead of the sword's; `crossbow_against` from M46 compares the two sets' types), `tools/scenarios/*.json` expectations, `docs/PLAYTEST.md`.

Done when: checks green, the full suite's expectations pass (`--repeat=5` on the camp and Warden scenarios), screenshots of each type mid-swing, play-test items written (does each type feel different, which clips look wrong).

As built (task 3): the view keeps the three prop slots (`sword` = main hand, `shield` = off hand, `crossbow` = set 2's item, whatever type) and adds `left` (the second seax); a block without a shield holds `WeaponType.block_clip` frozen at `block_hold` seconds (`CharacterModel.mix(..., upper_at)`; ranged types loop their aim pose, `block_hold` -1); `SimPlayer.shielded()`; `Inventory.two_handed` is public and greys the off hand in `InventoryPanel` and `WeaponBar`; `ItemTooltip.weapon_rows` (type, reach and swing time, or draw time); `BotBrain` takes reach, chain, heavy, parry window and draw time from the type of the set it fights with (`_type()`), scales `combo_length` by `chain_length() / 3`, and compares the two sets with `_type_multiplier` (bolts for ranged types, the first swing for melee). No scenario expectations changed: bots wear the starting kit (sword, shield, crossbow), whose type numbers are today's.

## Out of scope

Special moves and weapon skills (M48). Magic staves. Dual wielding two different weapons.

## Pitfalls

- UAL has sword, shield, punch and zombie clips and no spear, two-handed, dagger or bow ones (list in Tasks): spear thrusts can use `Punch_Jab` or `Sword_Attack`, the greatsword `Sword_Regular_*` slower, daggers `Punch_Jab`/`Punch_Cross` and `Melee_Hook`, the bow `Spell_Simple_*` or `Pistol_*`; check how each reads in a screenshot before keeping it.
- M46's bots switch to the crossbow against kinds that resist slash: with set 2 holding any weapon, `BotBrain.crossbow_against` must compare the two sets, not sword and crossbow.
- Reach and arc are sim truth; the generated weapon's length must match (M39's pitfall).
- Every `AttackDef` id is state on the wire: adding many attacks must not widen the synced field.
