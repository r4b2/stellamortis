# M76 Wildlife

Status: Planned.

## Goal

The realms are alive: deer, hares and boars graze and run from players, birds lift from the trees, and every realm has its own beasts. Hunting them gives meat and hide. They never fight.

## Depends on

M75. M23 (items, drops), M58 (`Gathering`'s server-side hit check as the pattern), M36 and M40 (the generated look, Blender-scripted bodies). File level detail is added by M75's last task. M70 (livestock) builds on this milestone: the actor, wild herds, fleeing and hunting move here from M70 (decided 2026-12-11); taming, pens, breeding and products stay there.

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
2. **Animals on the server (Opus).** The actor, sync and interpolation, herds from the seed, flee, sleep, the hit check for swings and bolts, drops, saves of the regrowth; tests: two peers see the same herd; a hit animal flees; a bolt kills one and drops meat; the load test with the herd cap near 6 players holds 29 tps.
3. **Views, birds and close (Sonnet).** Animal views, flocks, sounds, the play-test items; detail M63's brief and close.

## Out of scope

Taming, pens, breeding, products (M70). Animals that attack. Mounts.

## Pitfalls

- A server-moved body that touches a predicted player is a desync: their own layer, ignored by bodies, from the first commit.
- Hit checks run on the server only; the client shows a hit when the server says so (an animal's flinch may lag a little behind the swing, like resource nodes).
- Herds are cheap only if they sleep.
