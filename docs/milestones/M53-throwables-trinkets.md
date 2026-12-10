# M53 Throwables, bolt types and trinkets

Status: Planned, detailed to file level (2026-12-10, after M50; re-checked against M49, M52, M56 and M57 on 2026-12-10).

## Goal

More tools on the belt: fire pots and frost flasks to throw, special bolts and arrows, cures for statuses, and two trinket slots for charms with passive effects.

## Depends on

M46, M50 (types and statuses to apply and cure), M51 (trinkets use attributes), M52 (the belt beside the flask).

## Design

- Throwables: a hotbar item thrown along the aim arc with local gravity (the bolt slots' code path, a second small projectile kind), bursting in an area on impact: fire pot (burn, lingering flames for a few seconds as a server-side area), frost flask, poison jar, a noise stone that draws unaware enemies (M49).
- Ammunition: bolts and arrows are items; plain ones are free, special ones (fire, frost, barbed for bleed, heavy for stagger) are crafted or found and chosen on the hotbar.
- Cures: bandage (bleed), salve (burn), warm draught (frost), antidote (poison): a short use action.
- Trinkets: two gear slots; each trinket is one strong passive (more stamina, a second wind once per rest, faster flask, damage after a parry). Found in chests and crypts, a few crafted.

## Tasks

Where things are after M50 (read before task 1; re-check against M49 and M52 when they land: M49 takes input bit `CROUCH` 128 and enemy awareness in flags bits 2 and 3, M52 task 2 adds the flask's `DRINK` action and the belt key). Items: `ItemDef.Kind` WEAPON, SHIELD, RANGED, ARMOR, TRINKET, MATERIAL, BOLT, CONSUMABLE; `Slot` has TRINKET and BOLTS, and `Inventory.Cell` already has `TRINKET_A`/`TRINKET_B` (39, 40) and `BOLTS` (41): two trinket slots exist since M23, and `Stats.of` sums every worn cell's `resist`, `status_resist` and attributes (`AttributeDef.Stat` DAMAGE to LAST_STAND), so trinkets need only items and new stats. The hotbar is bag cells 0 to 5 on keys 3 to 8 (`Hotbar.USE_ACTIONS`), used by the `Net.Op.USE` intent: `Inventories._use` wears gear or, for a consumable with `heal`, drops one and queues a heal for the next tick (`_heals`, applied in `_apply_gear` after every rollback step at its tick, so a resimulation gives it again). Bolts: `PlayerBolts` (`sim/player_bolts.gd`) fires into `MAX_BOLTS` 4 rolled back slots (`bolt_pos`, `bolt_vel`, `bolt_life`, `bolt_damage`, `bolt_hits`, `bolt_pierce` in `BOLTS`); a hit's type comes from the ranged item (`Loadout.shares(BOLT_SHARES, p.ranged)`) and its status from `Status.buildup(null, p.ranged)`; the bolt stack in `Cell.BOLTS` is not read by the sim (count only). Statuses (M50): `Status.build`/`hit_enemy`/`hit_player`, `Status.clear`; cures clear `status_meter` and `status_left` of one kind. `sim_player.gd` sits at gdlint's 1000 lines: new rules go into helpers (`PlayerBolts`, `Status`) with one-line calls.

Decision for the pitfall (lingering fire): no lingering area in rollback. A fire pot's burst applies a large burn buildup to every body in its radius (burn is the lingering hurt, already rolled back per body), and the flames on the ground are a view for `burn_time` seconds. A server-side area is not built.

After M52 (2026-12-10, v0.44.0; read these where they differ from the paragraph above): input bits are taken up to `DRINK` 256, so `Buttons.THROW` is 512 (the input stays a u16); `ItemDef.Kind` ends with `FLASK` (append `THROWABLE` after it) and `Slot` with `FLASK`; `Inventory.Cell.FLASK` is 42 and `CELLS` 43 (the gear loops `range(Cell.MAIN, Cell.BOLTS + 1)` in `Loadout` and `Stats` leave the flask out on purpose: no weight, no attributes); `SimPlayer.GEAR` has six ints (`flask_max` last). The heal queue in `Inventories` holds `[tick, amount, rest]` (`heal(peer, amount, rest)`, `rest(peer)`): a cure entry fits as a fourth field or its own `_cures`, applied in `_apply_heals`. The "short use action" exists: `Action.DRINK` with its rules in `Flask` (`sim/flask.gd`: `start`, `keep`, `in_windup`); a cure that should take time can reuse that action with the item index it drinks (a new rolled back u8), but instant cures like the bandage are simpler and enough for this milestone. `FLASK_SPEED`: `Flask.keep`/`in_windup` read `Tuning.drink_windup`; scale it by a new `Stats.flask_speed` (server-set like `stats`, the owner from its copy). `SECOND_WIND` "once per rest": a finished rest is `Inventories.rest` (server, at a tick): the once-per-rest flag must be rolled back (a bool in `COMBAT`, cleared by the rest entry and by `_respawn`) or the second wind cannot be predicted. `sim_player.gd` is at 991 lines and `game_client.gd` at 969: keep new rules in helpers. Protocol 49.

After M56 (2026-12-10, v0.45.0; read these where they differ from the paragraphs above): `Buttons.USE` took 512, so `Buttons.THROW` is 1024 (the input stays a u16). `SimPlayer.Action` ends with `DOWNED` (append `THROW` after it). A downed player is busy in `_keep_acting` (`Downed.keep`), so a throw, like a drink, starts only from `_advance_action`'s free branch and never while down; `Downed.fallen(p)` (DEAD or DOWNED) is the test for "out of the fight": use it where a cure or a trinket must not work on the fallen (`Inventories._use` and `_apply_heals` already skip them). A thrown pot's area that reaches a downed player passes it (only the Warden's hits finish one, `Downed.struck`). `SECOND_WIND` "once per rest": `revives` is reset by the same rest entry in `Inventories._apply_heals` and by `_respawn`, the same two places the second-wind flag clears. `sim_player.gd` is at 972 lines (`_step_up` moved to `StepUp`), `game_client.gd` at 971. Protocol 50.

After M57 (2026-12-10, v0.46.0, protocol 51; the worker's re-check, these win over everything above where they differ):

- No fifth projectile kind and no `throw_pos`/`throw_vel`/`throw_life`: a throw flies in one of the `MAX_BOLTS` bolt slots, which gain one rolled back per-slot field `bolt_item` (u8 Items index, `BOLTS`, `Wire.PackedCounters`). A slot whose item is a THROWABLE flies and bursts (`Throws.burst`); a BOLT item is the ammunition that bolt was fired with (its types, buildup, damage and flinch, read in `PlayerBolts.fly`), so a swap while a bolt flies does not change it. 0 is a plain bolt (skill shots stay plain).
- No rolled back `throw_ready` and no GEAR int `ammo`: what the player may throw and which ammunition it fires are `Stats` (not rolled back, server-set after every step, the owner from its inventory copy, like the rest of `Stats`): `Stats.throwables` (Items indices of THROWABLE stacks in hotbar cells 0 to 5) and `Stats.ammo` (the Items index of the `Cell.BOLTS` stack). A rolled back u8 `throwing` (in `COMBAT`) holds the item in hand from the press to the release. Input `throw_item` (u8, `PlayerControls.INPUT`) is passed to `SimPlayer.step` like `weapon`.
- `Action.THROW` (after `DOWNED`) and `Queued.THROW` (after `DRINK`): rules in `Throws` (`start`, `keep`): the release is at `Tuning.throw_windup`, the action ends at `Tuning.throw_time`; it moves and faces like DRAW and SHOOT.
- Consumption is server-side in `Inventories._apply_gear`: a THROW at its release tick takes one `throwing` item from the hotbar, a SHOOT at action_time 0 with special ammunition (not `bolt`) takes one from `Cell.BOLTS`, each once per tick (`_spent`: peer to the last tick), so a resimulated tick does not take again.
- The noise stone is in: `AttackDef.lure` makes its burst turn unaware enemies within `burst` SUSPICIOUS and face the point (no damage).
- `sim_player.gd` is at 979 lines: `_strike` moves to `PlayerHits.strike` first. `game_client.gd` is at 1000: `_bot_heal` moves to `client/bot/bot_items.gd` (`BotItems`), which also picks the bots' throws and cures.
- Task 2: `MAX_STAMINA` exists since M57 (`Stats.stamina`, `SimPlayer.max_stamina()`): trinkets use it. Appended stats: `PARRY_DAMAGE` (`PlayerHits.melee` scales the hit on a parried enemy by `1 + Stats.parry_damage`), `FLASK_SPEED` (`Flask` divides `drink_windup` and `drink_time` by `Stats.flask_speed`), `SECOND_WIND` (`Stats.second_wind`, the health share; a rolled back bool `second_wind` in `COMBAT` marks it used: `Downed.fall` spends it, `_respawn` and the rest entry in `Inventories._apply_heals` clear it). Cures are instant (the heal queue entry gets a fourth field, the kinds it cures). `ItemDef.flinch` (seconds added to `Tuning.bolt_flinch`) is new for `bolt_heavy`.
- Task 3: the bots' scenario needs the items: the server flag `--debug-belt` (scenario `"belt": true`) gives every joining player throwables on the hotbar, fire bolts in `Cell.BOLTS` and a cure; reports count `throws` (event `throw`) and `ammo_hits` (player hits whose attack is an ammunition id, `bolt_*`), expectations `throws_min`, `ammo_hits_min`.

### 1. Throwing and bursts (Opus)

Files:

- `scripts/sim/item_def.gd`: `Kind.THROWABLE` (appended), `throw_attack: StringName` (an `AttackDef` id: its `damage`, `types`, `buildup` and the new `AttackDef.burst` radius). `scripts/sim/attack_def.gd`: `burst` (metres; 0 = no area).
- `scripts/sim/player_controls.gd`: `Buttons.THROW` (the next free bit after M49's `CROUCH`), and input `throw_item` (u8, the Items index the client chose on the hotbar; `Wire` serializer, `PlayerControls.INPUT`). `scripts/client/game_client.gd` sets both from a hotbar key whose item is a THROWABLE (a tap throws; the aim is the crosshair, `Combat.aim_target`).
- `scripts/sim/sim_player.gd`: rolled back `throw_ready` (u8 Items index, server-set like the GEAR ints: `Inventories._apply_gear` writes the index of the first hotbar throwable matching `throw_item` with a count, 0 without); one `Action.THROW` appended (the windup is `Tuning.throw_time`, the release on its last tick); the projectile is a fifth bolt slot kind: rolled back `throw_pos`, `throw_vel`, `throw_life`, `throw_item` (one slot, in `BOLTS`). The rules live in `scripts/sim/throws.gd` (new, `Throws.start`, `release`, `fly`: gravity like bolts, ends on a wall or a body; `burst`: every living enemy within `AttackDef.burst` takes `Loadout.damage_dealt` of the attack's parts and `Status.hit_enemy` of its buildup, with `SimPlayer._mutate`; players are not hurt (no friendly fire)).
- `scripts/net/inventories.gd`: consumes the thrown item once per release tick (a `{peer: last consumed tick}` map, so a resimulated release does not consume again).
- `scripts/net/wire.gd`, `Net.PROTOCOL_VERSION`.
- `data/attacks/pot_fire.tres` (fire, burn buildup, `burst` 3), `flask_frost.tres`, `jar_poison.tres`; `data/items/` the three throwables (stack 5). Noise stone: after M49 (awareness): its burst turns unaware enemies in `Tuning.noise_reach` suspicious toward the point; without M49 leave it out.

Tests: `tests/throw_test.gd` (new): a throw needs `throw_ready`, flies with gravity, bursts on a wall and on an enemy, damages and builds on every enemy in the radius and none outside, never a player; `throw_ready` 0 throws nothing; a release resimulated twice consumes one item. `tests/wire_test.gd` (the new fields, a full player state under 508 bytes).

Done when: checks green; the coordinator runs the load test (bytes per player).

### 2. Ammunition, cures, trinkets (Sonnet)

Files:

- Ammunition: rolled back GEAR int `ammo` (u8 Items index of the worn `Cell.BOLTS` stack, `Loadout.ammo`, `SimPlayer.GEAR`, `Wire`); `PlayerBolts.fly` adds the ammo's `damage_types` share and `buildup` (`Status.buildup(null, p.ranged)` plus the ammo's) and scales by its `damage`; a swap while a bolt flies changes that bolt (accepted). Items: `bolt` (plain), `bolt_fire`, `bolt_frost`, `bolt_barbed` (bleed), `bolt_heavy` (flinch: `ItemDef.flinch`, read in `fly`). Bows take the same cell (arrows are a look on the bolt, not new items).
- Cures: `ItemDef.cures: Array[int]` (Status.Kind); `Inventories._use` queues a cure like a heal (`_cures`, applied in `_apply_gear` at its tick: `Status` meter and ticks left of that kind to 0). Items `bandage` (also bleed), `salve` (burn), `warm_draught` (frost), `antidote` (poison). A "short use action" waits for M52's `DRINK`: reuse it for cures if it is there, else they are instant like the bandage.
- Trinkets: `AttributeDef.Stat` appended: `MAX_STAMINA` (flat, `Stats.stamina` read where `Tuning.max_stamina` is), `PARRY_DAMAGE` (share after a parry: the riposte multiplier in `Enemy.take_hit` gets `+ value` through the hitter's stats), `FLASK_SPEED` (M52), `SECOND_WIND` (once per rest: needs M52's rest; leave out without it). Items in `data/items/` (charms and rings, `attributes` fixed like the legendaries) and loot tables (`data/loot/`).
- `scripts/client/item_tooltip.gd` rows (cures, ammo types).

Tests: `tests/ammo_test.gd` (a fire bolt deals fire and builds burn; the plain bolt as before), `tests/cure_test.gd` (each cure clears its kind and nothing else; applied at its tick through a resimulation), `tests/stats_test.gd` (the new stats).

Done when: checks green.

### 3. Views, bots, close (Sonnet)

Files: `scripts/client/throws_view.gd` (the flying pot or flask, a burst per kind with `HitEffects`, flames on the ground for `burn_time` after a fire pot), the hotbar shows throwables and the ready one, `PlayerView` throw pose (UAL `Throw` if it exists, else `Sword_Attack`), sounds (`tools/make_sounds.py`: a shatter, a flame whoosh); bots (`BotSkill.throws`, `cures`: throw a pot at a group of three or more, cure a running burn or bleed when they carry the cure); `tools/scenarios/*.json`; `docs/PLAYTEST.md`; the milestone close and the next brief detailed.

Done when: checks green, screenshots of each burst, the coordinator runs the suite.

## Out of scope

Traps. Bombs that break terrain or buildings. Potions that buff for minutes (meals are M69).

## Pitfalls

- A lingering fire that damages must exist identically on every peer during resimulation: either rolled back (costly) or resolved server-side with a short delay; decide and measure in task 1.
- Friendly fire is off today: areas must not hurt allies unless the user wants it.
