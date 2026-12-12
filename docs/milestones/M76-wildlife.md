# M76 Wildlife

Status: Built (2026-12-12, v0.55.0), play-test pending.

## Goal

The realms are alive: deer, hares and boars graze and run from players, birds lift from the trees, and every realm has its own beasts. Hunting them gives meat and hide. They never fight.

## Depends on

M75. M23 (items, drops), M58 (`Gathering`'s server-side hit check as the pattern), M36 and M40 (the generated look, Blender-scripted bodies). M75's last task had not run when task 2 started; task 2 traced the code and wrote the file level detail into tasks 2 and 3 below. M70 (livestock) builds on this milestone: the actor, wild herds, fleeing and hunting move here from M70 (decided 2026-12-11); taming, pens, breeding and products stay there.

## Design

- Models first, in the game's own look (`docs/STYLE.md`, `docs/PLAN.md` §4.8): Blender-scripted like M40's bodies (`tools/make_bodies.py` or a sibling), simply rigged, with walk, run, graze and idle clips from the same script. No third-party models. Kinds: Barrowlands deer, hare, boar; Myrkfen and Jarnfell one or two kinds each, from their palettes. A kind that does not hold up as a model is dropped, not replaced with a download.
- Animals are not enemies: out of rollback and out of the enemy pool. The server moves them (wander, graze, flee from players within a radius, faster when hit) at a low rate in loaded chunks and sends positions unreliably; clients interpolate. They collide with terrain and solids, never with bodies, on their own physics layer.
- `AnimalDef` (`data/animals/`): model, clips, speed, run speed, health, flee radius, drops; M70 adds feed, products and breeding to the same resource.
- Herds from the seed per realm (meadows, forest edges), a few per region, regrowing slowly by world time; they sleep far from players (counted, never ticked).
- Hunting: the server checks player melee swings and player bolts against animals after the rollback step, like `Gathering` checks nodes; a kill drops meat and hide through `Looting`. Items `meat_raw`, `hide` (used by later recipes and M69's cooking).
- Birds: view-only flocks that sit in trees and lift when a player comes near (client only, no sync, no drops).
- Calls and footsteps; hit and death reactions that fit the look.

## Tasks

1. **Models (Sonnet, needs Blender).** Bodies, rigs and clips for the kinds; `--check` in `tools/check.py`; gallery screenshots.
2. **Animals on the server (Opus).** Nothing rolled back, no enemy slot.
   - `AnimalDef` (`sim/animal_def.gd`, `data/animals/<id>.tres`; `Herd.IDS` deer, hare, boar, elk, ash_goat is the draw order and the kind byte on the wire): `herds` per realm id, `herd_min`/`herd_max`, `spread` (members around the center at wake), `roam` (wander targets around the center), `speed`, `run_speed`, `hit_speed` (run multiplier while hurt), `health`, `flee_radius` (halved for a crouched player), `calm_time`, `radius` (the body sphere), `max_depth` (water it walks in; slag never), `drops` (item id -> Vector2i min, max), `regrow` (world seconds before a lost member is back). Kinds per realm: Barrowlands deer, hare, boar; Myrkfen elk (wades); Jarnfell ash_goat.
   - `Herd` (`sim/herd.gd`, pure, cached per realm and seed with a mutex like `PoiSite`): `all(realm, seed)` draws each kind's herds from random directions, `ATTEMPTS` tries each, every try drawing the same numbers: `ARRIVAL_CLEAR` from the arrival, off the boss disc, `MIN_APART` from every herd before it, ground no deeper than the kind's `max_depth` (0 in a slag realm). `id` is global (`realm index * PER_REALM + index`); an animal's id is `herd id * MAX_SIZE + member` (u16 on the wire). `VERSION` names the draw in the world file.
   - `Animal` (`sim/animal.gd`, `CharacterBody3D`, server only): its own layer `SimPlayer.LAYER_ANIMALS` 8, mask `LAYER_WORLD` only, so it walks on chunks, scatter solids, the arrival's stones and built pieces, and no player or enemy body (their masks are world and enemies) ever meets it; every physics query in the game sets a mask (`Combat.ray` world only, camera world only), check that stays true. `Mode` IDLE, WALK, GRAZE, FLEE, DEAD; `step(dt, players)`: flee from the nearest standing player within `flee_radius` for `calm_time`, else wander, graze and idle by timers around the herd center; `move_and_slide` along `up` with `Gravity.sample`, scaled to the step; frozen while its chunk has no collision (`TerrainChunks.bodies`); turns away from water deeper than `max_depth`.
   - `Animals` (`net/animals.gd`, `World.animals` on every peer). Server: every `THINK_EVERY` 0.5 s herds whose center is within `WAKE` of a player wake nearest first while the awake animals stay under `MAX_AWAKE` (the herd cap), herds with no player within `SLEEP` free their bodies (counted, never ticked); every `STEP` 0.1 s each awake animal steps; every `SEND_EVERY` 0.2 s each joined peer gets `Net.animals` (unreliable) with the awake animals within `SEND_RADIUS` of its player (`encode`: u16 sequence, then per animal u16 id, u8 kind, u8 mode with the hit bit, 3 x f32 position, u8 heading in the tangent frame of `heading_basis`, 17 bytes). `after_tick` (after each rollback tick, resimulated ones too, like `Gathering`): a melee swing on its first active tick hits the animals in its arc once per swing (`Combat.in_arc`, damage `Loadout.parts` summed with the charge), a player bolt hits the first animal on its tick's segment once per shot (keyed by peer, slot and `tick + bolt_life`; the rolled back bolt flies on). A hit scares the herd away from the hitter and the hurt one runs at `hit_speed`; a kill drops the def's `drops` through `Looting._scatter`, keeps the body `DEAD` for `DEATH_SHOW` and records the kill with the world second. A herd wakes with `size - kills` members; a kill older than `regrow` is forgotten (`regrow()`). Saved in the world file as `"animals"` (`to_save`/`restore`: `Herd.VERSION` and herd id -> kill seconds; another version forgets them). Client: `listen(net)` decodes into `seen` (id -> kind, mode, position, facing, stamp), drops older sequences, forgets ids not heard for `FORGET` 1 s.
   - `AnimalsView` (`client/animals_view.gd`, under `World` on visual peers): an `AnimalModel` per seen id, lerped from where it stood to the newest position over one send interval, Idle/Walk/Run/Graze by mode; dead ones lie still until forgotten (task 3 gives them a fall).
   - Items: `meat_raw` (appended to `Items.IDS`); `hide` exists.
   - `GameServer._add_animals(saved)`: wiring, `join`/`leave`, `after_process_tick`, the save. The load test puts bots among herds with `--spawn` at `Herd.all(...)` positions (the herd cap is what it measures).
   - Tests `tests/animals_test.gd`: herds pure and cached, apart, off the arrival and boss disc, dry; the animal body's layer and mask; two peers decode the same herd from the server's packets; a hit animal flees faster than it walked; a bolt kills a hare and meat lies on the ground; a kill is saved and regrows; the cap holds.
3. **Views, birds and close (Sonnet).** `client/animals_view.gd` grows into the real view: a fall and fade on DEAD (like `EnemyView._burn` or a tilt onto the side), a flinch on the hit bit, foot planting on the client's ground (`Looting.ground` style `Terrain.Field.surface` when the own chunks are not there), clip speed by distance moved. Grazing deer and elk cannot reach the ground (M73 open item (3)): fix the Graze clip in `tools/make_animals.py` or lower the head in the view. Birds: `client/birds.gd`, view-only flocks perched on the tree points of `TerrainView`'s chunks near the camera, lifting when the own player comes within a radius; a generated bird kind (`client/meshgen/kinds/`, `docs/STYLE.md`) or a Blender body. Sounds in `Sounds.library` (calls per kind, footsteps on the run, a hit and a death; `tools/make_sounds.py` or Kenney CC0, `docs/RESOURCES.md`). Play-test items in `docs/PLAYTEST.md` "M76 Wildlife"; detail M63's brief; close M76 (`CLAUDE.md` "Where we are", `docs/PLAN.md` §6, `VERSION`).

## Out of scope

Taming, pens, breeding, products (M70). Animals that attack. Mounts.

## Pitfalls

- A server-moved body that touches a predicted player is a desync: their own layer, ignored by bodies, from the first commit.
- Hit checks run on the server only; the client shows a hit when the server says so (an animal's flinch may lag a little behind the swing, like resource nodes).
- Herds are cheap only if they sleep.
