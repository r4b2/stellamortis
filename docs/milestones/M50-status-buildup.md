# M50 Status buildup

Status: Built (2026-12-10, v0.43.0), play-test pending.

## Goal

Bleed, burn, frostbite and poison build up with each hit and trigger when the bar fills: a burst of blood damage, fire over time, a slow that cuts stamina, health draining away. On players and on enemies.

## Depends on

M46 (types cause the matching status). M24.

## Design

- Four statuses, each with a meter per body: buildup from attacks (`AttackDef` parts carry a buildup amount), decay when not fed, a trigger at full, resistance per body (`EnemyDef`, player gear).
  - Bleed (slash, pierce): at full, a burst of a share of max health. Burn (fire): damage over time, spreads no further. Frostbite (frost): slower movement and stamina regain, and more damage taken while it lasts. Poison: slow drain for long.
- State: per body four meters and the active effects' remaining ticks. Rolled back, so they go into `STATE`, the packed groups and `wire.gd`; quantize meters to a byte each.
- Bosses resist most; each realm's enemies bring their own (Myrkfen poison, Jarnfell burn, Skyshards frost), which is why this comes before the realms.
- View: meters near the health bar (own) and over a target once it has buildup, a tint and particles on an affected body, icons with a timer.

## Tasks

Where things are after M48 (read before task 1): damage is typed (M46: `Combat.DamageType` SLASH, BLUNT, PIERCE, FIRE, FROST, POISON, SPIRIT; `AttackDef.types`/`shares()`, `ItemDef.damage_types`, `Loadout.split`/`parts`/`damage_dealt`/`damage_taken`, `EnemyDef.resist` multipliers by type). `Stats` (M51, `sim/stats.gd`) is the worn gear's effect beyond the rolled back ints: not rolled back, set by the server after each step and by the owner from its inventory copy. Players take enemy swings and bolts in `SimPlayer._take_hit` (one path for both, `PlayerBolts.catch` calls `_take`), hit enemies in `SimPlayer._strike` and `PlayerBolts.fly` through `Enemy.take_hit(amount, from, knockback, flinch)`, which applies riposte and guard and returns the damage dealt. Player stamina regenerates in `SimPlayer._count_down`; walking scales by `move_scale_of(t, burden) * stats.move` (two places in `step`, walking and the roll's walk-on). Enemies walk through `Enemy._walk(wish, speed, delta)` (Mob and Warden pass `def.speed`). Player state travels in `net_combat` (`Wire.pack` of `COMBAT`); enemy state in `Enemy._pack_state`, packed by hand (flags byte: bit 0 `parried`, bit 1 a leap; M49 takes bits 2 and 3 for awareness and adds a varuint `poise_left`). A hidden slot is its action byte alone. `sim_player.gd` is at about 980 of gdlint's 1000 lines: the status rules live in `sim/status.gd`, `sim_player.gd` only calls them. M49 is built beside this and owns the action state machine: statuses add no actions and leave `_advance_action`/`_keep_acting` alone.

Numbers. Meters are ints from 0 to `Status.FULL`, so nothing accumulates in floats. (Planned as 255, one byte each; built as 1000 after the first suite: whole points of decay per tick on a 255 scale drained faster than any attack refilled it, and no status ever triggered. A meter travels as a varuint, 1 or 2 bytes, nothing when 0.) Buildup and decay are points of that scale. Damage over time is a fixed amount every `status_period` ticks, counted from the effect's ticks left, so a resimulated tick deals the same.

### 1. Meters and effects (Opus)

Files:

- `scripts/sim/status.gd` (new, `class_name Status`, pure static helpers): `enum Kind { BLEED, BURN, FROST, POISON }` (append only: data keys on the index), `COUNT` 4, `FULL` (1000), `NAMES`. Body-agnostic rules on two `PackedInt32Array`s of `COUNT` (`meters`, `left`): `fresh()` (zeros), `clear(meters, left)`, `build(meters, left, kind, points) -> bool` (no buildup while that effect runs; at `FULL` the meter empties and the effect starts for its time; true on a trigger), `tick(meters, left, t) -> float` (counts effects down, deals burn and poison every `status_period`, meters without a running effect decay by `status_decay`; returns the damage of the tick), `burst(max_health, t)` (bleed: `bleed_share` of max health, at most `bleed_cap`), `move_scale(left, t)`/`regen_scale`/`taken_scale` (frostbite's slow, stamina regain and extra damage taken, 1.0 without it), `buildup(def: AttackDef, item_index)` (an attack's `buildup` plus its weapon item's, by kind). Body glue: `hit_player(p, buildup, scale)` (times `p.stats.status_resist`), `hit_enemy(e, buildup)` (times `e.def.status_resist`), `tick_player(p, t)`, `tick_enemy(e, t)` (damage, death: players `DEAD` like `_take_hit`, enemies `DOWN`), each trigger noted in the event log on the server (`status`: who, kind).
- `scripts/sim/attack_def.gd`: `buildup: Dictionary[int, float]` (Status.Kind to points per hit; enemy attacks and player attacks alike).
- `scripts/sim/item_def.gd`: `buildup` (a weapon's points per hit, added to its attacks' and its bolts'), `status_resist` (Status.Kind to the share of buildup it stops).
- `scripts/sim/enemy_def.gd`: `status_resist` (Status.Kind to a buildup multiplier: 1.0 when absent, 0 immune).
- `scripts/sim/stats.gd`: `status_resist` (Status.Kind to a buildup multiplier, `1 - sum` of the worn `ItemDef.status_resist`, never under 0), filled in `Stats.of`.
- `scripts/sim/tuning.gd`, `data/tuning.tres`: group "Status": `status_decay` (points per tick), `status_period` (seconds between damage over time ticks), `bleed_share`, `bleed_cap`, `bleed_time` (how long bleed shows, for views and bots), `burn_time`, `burn_damage`, `frost_time`, `frost_move`, `frost_regen`, `frost_taken`, `poison_time`, `poison_damage`.
- `scripts/sim/sim_player.gd`: rolled back `status_meter`, `status_left` in `STATE` and `COMBAT`; `step` calls `Status.tick_player` after `_count_down`; regen and both walk speeds read `Status.regen_scale`/`move_scale`; `_take_hit` scales the hit by `Status.taken_scale` and builds the attack's buildup (a block lets `1 - block_share()` through, a parry none); `_strike` builds `Status.buildup(def, active_item())` on an enemy it damaged; `_respawn` clears.
- `scripts/sim/player_bolts.gd`: `fly` builds the ranged item's `buildup` on an enemy a bolt damaged.
- `scripts/sim/enemy.gd`: rolled back `status_meter`, `status_left` in `STATE`; `_pack_state` sets flags bit 4 when any is non-zero and then appends both (Wire's status encoding), `_unpack_state` reads them or clears; `_rollback_tick` calls `Status.tick_enemy` while alive and not rising; `take_hit` scales by `Status.taken_scale`; `_walk` scales speed by `Status.move_scale`; `reset` and `wake` clear. Hidden slots stay one byte.
- `scripts/net/wire.gd`: `Statuses` serializer for `status_meter` and `status_left`: a byte with a bit per non-zero entry, then those entries as varuints (a body without statuses costs one byte per array).
- `Net.PROTOCOL_VERSION`.

Tests: `tests/status_test.gd` (new): buildup fills, triggers at full and empties; no buildup while the effect runs; decay; burn and poison deal the same total over their time, in whole steps; bleed's burst and its cap; frostbite's move, regen and damage taken scales; a player hit by an attack with buildup builds it (blocked less, parried none, gear resist less); a player's strike builds on an enemy with the weapon's buildup and the kind's resist (immune 0); damage over time kills a player (`DEAD`) and an enemy (`DOWN`); respawn, `reset` and `wake` clear. `tests/wire_test.gd`: player and enemy statuses round-trip through `net_combat`, a slot without statuses packs no extra byte, a hidden slot is still one byte, every kind with full statuses under 508 bytes.

Done when: checks green. The coordinator runs the load test with the pool full and reports the bytes per player and per enemy.

Built 2026-12-10 as planned. Also: enemies call `EventLog.begin` in their tick (a status started or a damage over time kill is noted there), a status start is a `status` event (`who` peer or `enemy` index, `status` name), a damage over time death a `death` with attack `status`, a kill a `kill` with `by` 0. Bytes: a player without statuses +2, an enemy without +0, a hidden slot 1 byte.

### 2. Content and views (Sonnet)

Files:

- Data: `buildup` on `data/attacks/` (daggers and the spear's thrusts bleed, the berserker's hack bleeds, the archer's shot and the barrow elite build frost (barrow cold), the Warden's volley burns) and on items (`daggers_seax` bleed, `ring_ember`'s set or a new ember weapon burn: pick from what exists); `status_resist` on `data/enemies/` (the dead do not bleed or sicken: bleed and poison low or 0; the Warden resists all, poison 0; dummies take all, so they show it) and on worn items (`wardens_mail` frost, leather burn); first numbers in `data/tuning.tres`.
- `scripts/client/status_bars.gd` (new, `StatusBars`, a `Control`): four small bars in the status colors, a meter's fill while it builds and the effect's seconds left while it runs (the icon with a timer), hidden when all are zero. `scripts/client/hud.gd` puts one under the stamina bar for the own player.
- `scripts/client/enemy_view.gd`: small 3D meters under the health bar once an enemy has buildup (same billboard shader as `_add_bar`), a tint while an effect runs (`CharacterModel.tint` or the flat shader's color), particles (`client/status_effects.gd`, new: burn embers, frost breath, poison drip, a bleed spray at the trigger; pooled, on players and enemies; `PlayerView` uses it too).
- Sounds: one per trigger (bleed spatter, ignite, frost crack, poison hiss) synthesized in `tools/make_sounds.py`, burn crackle as a loop while it runs (`Sounds.loop`), names in `Sounds.library`.
- `scripts/client/item_tooltip.gd`: buildup and status resist rows.
- Colors: bleed blood red, burn ember, frost pale ice, poison bile green, kept apart from the rarity, gate and gold colors (`docs/STYLE.md`).
- `--debug-status=KIND` (server) starts every player and the dummies with that effect running, for screenshots.

Tests: `tests/status_bars_test.gd` (bars hidden without statuses, a building meter shows its fill, a running effect shows its seconds); `tests/item_tooltip_test.gd` rows.

Done when: checks green, screenshots of each effect on a dummy and on the own player with the HUD bars, play-test items written.

Built 2026-12-10, where it differs: no new sounds (the triggers reuse M46's `hit_fire`, `hit_frost`, `hit_poison` and `hit` for bleed, the burn loop is the `torch` crackle); particles are two new `HitEffects.Kind`s (`FROST`, `POISON`; burn uses `EMBERS`, bleed `BLOOD`) puffed every 0.4 s by `StatusView`; the tint is the model's `flash` in the status color; a burn or poison tick pops a small colored number and skips the hit flash, sound and hit stop (`StatusView.dot_ticked`). Items: `daggers_seax`, `bow_yew`, `crossbow_ash` build bleed; `wardens_mail`, `legs_barrow`, `chest_chain`, `ring_ember`, `charm_bone` resist. Tests are in `tests/status_view_test.gd` (bars, damage over time detection, tooltip rows, every status has a source, the Warden resists all). Screenshots wait for the coordinator (the heavy lock).

### 3. Bots and close (Sonnet)

Files: `scripts/client/bot/bot_skill.gd` (`minds_status`), `data/bots/*.tres`, `scripts/client/bot/bot_brain.gd` (a bot burning or bleeding backs off through `_back_away` until it ends, frostbitten it rolls less), `tools/playtest.py` (counts `status` events per kind in the report), `tools/scenarios/*.json` expectations, `docs/PLAYTEST.md`, the milestone close (`docs/milestones/README.md`) and the next brief detailed (whichever of M53 or M56 comes next by then).

Done when: checks green; the coordinator runs `python tools/playtest.py --suite` and the load test.

Built 2026-12-10: `BotSkill.minds_status` (good, expert) makes `BotBrain._recovering` true while burning or bleeding (frostbite changes nothing for bots); `tools/playtest.py` reports statuses started per kind and checks `statuses_min` (first set to 1 in `boss_party_expert`, removed again: expert bots take 0 to 2 Warden hits a fight). After the coordinator's first suite (no status anywhere, decay too fast): `FULL` 1000 and decay 1 per tick, buildup numbers rescaled (the swordsmen's chop bleeds 550: bots take 3 to 7 chops a camp run, and less never bled one), the scenario key `wield` (the server's `--debug-wield`) and `camp_party_daggers` (two novices with the seaxes; `--repeat=3` on M49: enemy bleed 3 to 4, player bleed 3 to 4 a run, no desync) with `enemy_statuses_min` and `player_statuses_min`. The next brief detailed: M53.

## Out of scope

Cures as items (M53 adds them). Status on world objects. Madness, sleep and other exotic statuses.

## Pitfalls

- Eight more bytes per body times 20 pool slots: measure the snapshot size; hidden enemies must still pack to 1 byte.
- Damage over time must tick inside rollback and be deterministic: integer amounts per tick, no floats accumulating.
- Bleed's burst on a boss with huge health needs a cap.
