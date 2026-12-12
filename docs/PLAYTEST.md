# Play-test checklist

The user plays several built milestones at once and gives all feedback in one round (decided 2026-11-14). Every task adds here what only a person playing can judge: feel, look, sound, numbers, anything not caught by tests or screenshots. Tick items off or write the verdict next to them during the play-test; settled items move out (fixes go into the next milestone, decisions into `docs/PLAN.md` §8).

How to start: the latest release from GitHub, or `python tools/dev.py` from a checkout. Solo is the main menu's Play (Solo); since M34 you start on the Barrowlands, the old realm's mobs are through the "To the old barrow" gate behind the spawn. Two players: host from the menu and join with the room code.

## M16 Frame pacing

- [ ] Settings: vsync off and a cap of 60, 120 or 144: F3 shows the frame rate holding at the cap.
- [ ] Vsync on: F3 shows the vsync note; the cap still limits below the refresh rate.
- [ ] Leave to the menu and start another game: the saved cap still applies (not stuck from the last game).

## M19 Hit feel

Knockback and flinch (task 1, numbers in `game/data/attacks/*.tres` and `game/data/tuning.tres`):

- [ ] Light hits push a mob a little and do not stop its swing; the third light and the heavy push it clearly and interrupt its windup.
- [ ] The Warden never flinches and slides only a hair.
- [ ] Getting hit pushes you back; blocking pushes you about a quarter as far; a guard break pushes fully.
- [ ] Crossbow bolts nudge and briefly flinch mobs.

Hit stop, shake, blood and sparks (task 2, numbers in `client/hit_effects.gd`, `client/camera_rig.gd`):

- [ ] Hits land: the short freeze on both the attacker and the victim reads as weight, not as lag.
- [ ] Camera shake is noticeable on heavy hits and taken hits, not sickening; the "Camera shake" slider turns it down and off.
- [ ] Blood on mobs, sparks on the Warden, splinters and sparks on your blocked shield. Blood specks may be too small (0.1 m).
- [ ] Bigger damage numbers and a stronger flash on heavy hits.
- [ ] Nothing fires twice for one hit, also with a second player and some lag.

Deaths and hit sounds (task 3, `client/enemy_view.gd`, `shaders/burn_away.gdshader`):

- [ ] A killed mob falls, lies about 2 s, then burns away from the edges with a glowing rim and rising embers (never seen on a real kill yet).
- [ ] After a wipe or the encounter reset, the mobs come back whole (no half-burnt bodies).
- [ ] Hit sounds: a thud on every hit, the blade sound only on heavy hits, a low boom on a kill, the clang on the Warden. Light hits lost the slash sound: does that still feel right?

## M20 Big round realm

Built task by task; items are added as the tasks land.

- [ ] Joining a hosted game and a solo game still work (the world seed is sent on join; protocol 15).

Streamed collision (task 3, `sim/terrain_chunks.gd`; needs the gate of task 4 to reach the realm, or `--spawn` in the realm):

- [ ] Running across the Barrowlands never shows a hitch from chunks being added (watch F3 frame time while sprinting over hills).
- [ ] You never fall through the ground, also when jumping off a ridge and landing on a slope.
- [ ] A steep hillside is not climbed like stairs: a slope near 50 degrees stops you or lets you slide, with no jerking up the slope.
- [ ] Two players in the realm see each other standing on the ground, not sunk in or floating.

Gates and places (task 4, `sim/layout.gd`, `sim/portal.gd`; protocol 16; the realm has no look until task 5, so the ground is invisible):

- [ ] The keep has two gates side by side in its south wall, "To the Barrows" and "To the Barrowlands"; stepping into the second lands you on the ground at the realm arrival and does not drop you.
- [ ] In the Barrowlands the gate home stands about 10 m behind the arrival, looks the same as the keep gates, and takes you back to the keep.
- [ ] Walking around in the Barrowlands the HUD goal line names the place, the wind sound is the Barrows wind, steps sound like grass, and nothing of the keep or the old realm is drawn.
- [ ] Gravity feels normal (9.8) on the Barrowlands ground and pulls toward the realm center, also on a hillside; leaving its reach in a jump pad-less fall is not possible to test yet.
- [ ] Two players travelling together through the gate each arrive on a different spot of the ring on the same ground.

The look (task 5, `client/terrain_view.gd`, `sim/scatter.gd`, `shaders/terrain.gdshader`, `client/graphics.gd`; the realm now has ground, forest and a moving moon):

- [ ] It reads as land, not as a ball: walk 300 m in one direction and over a hill; the ground never feels like a small planet. If it does, raise `radius` and hill height in `data/realms/barrowlands.tres` before anything else.
- [ ] The horizon is never empty or ragged: from a hilltop the far hills are there (the coarse shell), with no bright or dark seam where the near chunks end and the shell begins, and no ground flickering through the near ground (the shell hangs 4 m below).
- [ ] Fog and night: dim and cold but never black, trees and stones readable at 100 m; the moon and the banded planet in the sky move with you around the realm (the moon follows your local up, `Arena.follow_up`) and the sky never turns upside down after a long walk, also near the realm's cube-face corners.
- [ ] The big banded planet in the sky (from the old space sky) may read as sci-fi against the northern look: keep, swap for a moon or remove?
- [ ] Trees (Kenney Nature Kit, recolored) may read too cartoonish next to the characters: good enough, or look for other CC0 trees?
- [ ] Grass, heather and rock: the ground changes with height and slope (grey rock on steep ground and on the high ridges, a purple-brown heather in patches); is the heather visible at all, and does the rock read as rock?
- [ ] Scatter: pines in clumps, a pale-trunked birch fringe, boulders on steep slopes, standing stones on high flat ground and low burial mounds in the open. Tune the numbers in `Scatter` (chances, `PINE_FROM`, `SPACING`) and the sizes and colors in `TerrainView.LOOKS`: trunks look thick, foliage and bark are dark (nearly black bark), boulders are flat.
- [ ] The arrival is clear of trees (30 m) and the home gate stands in view of it.
- [ ] Scatter density and view distance per preset (F4): Low 35% density out to 120 m and ground to 250 m, Medium 60%, High and Ultra everything out to 260 and 340 m. Is each preset still a forest? Does switching preset while standing in the realm rebuild the scatter without a hitch?
- [ ] Frame time on Low and High while running through the forest and over the ridge: no hitch when chunks stream in (meshes and scatter are built on workers, 2 chunks per frame), the F3 frame time near the numbers in `docs/PLAN.md` §3.1 (measured on an RTX 4080 only: vsync-bound, GPU 1.3 to 2.4 ms on Low and High; the 1050 Ti numbers were not measured).
- [ ] Two players on the realm see the same trees and stones in the same places (the scatter is seeded, nothing is sent).

## M21 Enemy pool

Enemies follow gravity (task 1, `sim/enemy.gd`, `client/enemy_view.gd`; protocol 17; only reachable once task 4 puts enemies on the realm, or by placing one there with a test):

- [ ] An enemy standing or walking on a Barrowlands hillside stands upright along the local up, its feet on the ground, also over a ridge, and turns to follow a player round a hill without sliding sideways or sinking in.
- [ ] Seen from another client, the same enemy has the same posture (no wobble when `up` follows the gravity while it walks).
- [ ] Keep dummies, the old realm's mobs and the Warden behave as before.

Enemy kinds as data (task 2, `data/enemies/*.tres`, protocol 18; the old realm's encounter is the only place it shows until the pool exists):

- [ ] The old realm's swordsmen, archer and the Warden fight as before: chase, chop, keep distance and shoot, sweep, slam, volley, phase 2 and the well, the dummies in the keep swing and heal.
- [ ] Seen from a second client (also one that joins mid-fight), mobs and the Warden look right and carry the right health bar (none on the Warden).
- [ ] Enemy body hitboxes feel the same (the Warden is 4.2 m tall, 1.2 m wide) and enemies still flinch, slide and parry as in M19.

The pool (task 3, `World._add_pool`, protocol 19; hidden slots, 24 then and 20 after task 5; only the old realm's four are awake):

- [ ] The keep and the old realm play as before with the hidden slots in the world: swings land on every mob and the Warden once per swing, bolts hit, no new hitching on a client (F3 frame time at the keep, in the realm fight).
- [ ] A second client joining mid-fight sees the same mobs and Warden, and no stray enemy models at the world origin.

The spawner (task 4, `sim/spawner.gd`; camps and roamers on the Barrowlands):

- [ ] Walking the Barrowlands you meet something every minute or two (a camp of 3 to 6 or a lone skeleton); too many or too few: tune `Spawner.CAMP_AREA`, `ROAMER_AREA`.
- [ ] Camps wake as you come near (about 90 m: they rise from the ground over 3 s) and are gone again once you are well away (about 140 m); no enemy pops in or out in view, none stands in a tree or boulder or on a cliff, and the arrival and gates are calm.
- [ ] A camp you cleared stays empty while you stay near and comes back after about 10 minutes; leaving one mid-fight does not make the survivors vanish while you can still see them.
- [ ] Two players near the same camp see the same enemies at the same places; one who walks up later sees them already there (no flicker).
- [ ] Camps feel right: skeletons reach you one or two at a time or all at once (notice 16 m, leash 24 m), the archers are placed so they can be hunted.

The pool size (task 5, `World.POOL` 20 after the load test with bots):

- [ ] Fight a camp of 5 or 6 with a second player, then walk to a camp nearby: both stay awake and the frame time and ping (F3) stay steady; no rubberbanding in rolls and blocks while three or more camps are awake around you (the bots' load test held 29 tps with a tick loop of 60 to 90 ms, so a real fight is the check). (covered by bots, server side: tps, tick loop and corrections in `soak_30min`, `camp_party_mixed`, `boss_party_mixed_lag`; the frame time and the feel stay yours)
- [ ] With the pool full (three camps near), a fourth camp stays asleep until slots free up: it is not frozen half awake, and the camps you cleared do not make it wake with missing members.

## M33 Map

The map (task 1, `client/map_panel.gd`; hold M on the Barrowlands, the mouse is free while it is open; since M43 north is up and you can walk, see M43):

- [ ] M held on the Barrowlands shows the terrain with you in the middle as an arrow, north up; turning the camera turns only the arrow, walking moves the map, and releasing M gives the mouse back. Zoom with the wheel from about 150 m to the whole realm; the terrain image appears within a few seconds of the first opening (markers alone until then) with no frame hitch.
- [ ] The terrain matches the ground: a hill or ridge you can see in the world is light and shaded on the map in the same place and direction; the arrival gate "To the old barrow" stands 10 m behind where you arrived.
- [ ] Camps (rings with their size) and roamers (dots) match what you meet; awake enemies show colored by kind and move; hovering a marker names it (kind, slot, action, camp, distance); a second player shows as a green dot.
- [ ] In the old realm the map says "No map here". It does not pause the game: enemies keep moving while it is open.

Debug details (task 2; the wake and sleep rings always, cleared camps only in solo, as host, or on a server started with `--debug-map`):

- [ ] Two rings around every player: yellow at 90 m (camps wake) and blue at 140 m (camps sleep), matching the distances at which you see a camp's enemies appear and vanish.
- [ ] Kill a whole camp, open the map: its ring shows dimmed with a cross and hovering says "cleared, N s left" counting down from 600; after 10 minutes (or on a fresh world) it is a normal ring again and the enemies are back. On a friend's client (not host, no `--debug-map`) camps are never shown as cleared.

## M34 Start at the gate

Spawn on the realm (task 1, `sim/layout.gd`, `sim/world.gd`; protocol 23; the gate has no look until task 2, only the old stone arch):

- [ ] A fresh solo start puts you on the Barrowlands ground by the arrival, facing the two training dummies about 8 m ahead; no void, no falling, no keep.
- [ ] Hitting the dummies works as it did in the keep (the left one only takes hits, the right one swings back).
- [ ] Dying sends you back to the same spot, standing on the ground, with the dummies still there.
- [ ] Behind you, 10 m back, stands the arch "To the old barrow": walking in lands you in the old realm at the origin (mobs and Warden as before); its "Home" gates, also the portal after the Warden, lead back to the Barrowlands spawn.
- [ ] The old realm resets (mobs back, Warden hidden) once everybody has left it, also when the last player dies there.
- [ ] Two or more players join one after another: each appears on the ring around the arrival on the ground, and sees the other standing on it.
- [ ] The HUD goal line, the Discord presence ("In the Barrowlands") and the wind match the Barrowlands from the first second.

The gate's look (task 2, `Arena._arrival_look`; scatter was already clear 30 m around the arrival):

- [ ] The arrival reads as a place: a ring of standing stones (dark gray, about 2.5 m tall, no runes carved yet) around the spawn with gaps ahead (dummies) and behind (the arch), and two torches on posts with flickering light left and right just behind the spawn.
- [ ] No stone, post or torch floats above the ground or sinks into a slope, and no tree or boulder grows through the ring, the dummies or the arch.
- [ ] The stones are solid since M35 (see "M35 Scatter collision").

## M35 Scatter collision

Task 1 (`sim/scatter_shape.gd`, `data/scatter/*.tres`, `sim/terrain_chunks.gd`, `Arena.add_arrival_solids`; protocol 24). Run with `--show-collision` to see the shapes (blue wireframes, the ground too):

- [ ] Pines, birches, boulders and standing stones stop you: you cannot walk, sprint or roll through a trunk or rock, and you slide along them instead of sticking when you hit one at an angle.
- [ ] The shapes match what you see: a trunk stops you at the trunk (not at the crown, you can walk under branches), a boulder at its rock, a standing stone at the stone; no invisible walls beside them and no gaps you walk through.
- [ ] Burial mounds are low domes you can walk up and over without getting stuck.
- [ ] Crossbow bolts stop in trunks and rocks, and you cannot aim or shoot through a tree at an enemy behind it.
- [ ] The arrival's stone ring is solid: the stones stop you, the gaps between them let you through, and the two gaps ahead (dummies) and behind (arch) are open.
- [ ] The arch "To the old barrow": its two pillars are solid, the opening between them is not; walking through the middle still takes you to the old realm. The lintel is over your head (jump under it).
- [ ] Nobody spawns, respawns or arrives through a gate stuck inside a tree, rock or stone, and the dummies stand free.
- [ ] Two players in a forest (or a friend on a worse connection) walk around trees without rubberbanding at them; tree collision shows the same on every peer, also with graphics on Low (fewer trees drawn, same trees solid).
- [ ] Frame rate and the server tick (F3: tick loop, tps) look the same in the forest as on the open moor. (covered by bots, server side: tps, tick loop and corrections in `soak_30min`, `camp_party_mixed`, `boss_party_mixed_lag`; the frame time and the feel stay yours)
- [ ] Enemies chasing you slide around trunks and boulders instead of sticking: run around a tree with a skeleton behind you, then lead a camp through a forest. Note any that stay stuck, jitter at a trunk, or circle forever.
- [ ] No enemy wakes inside a tree, rock or stone (walk up to several camps; camps now stand a little differently than before M35).
- [ ] Is the forest too dense to walk and fight in? M35 task 1 found no 100 m straight line free of trees in 72 headings from one point. Note where it feels tight (pine woods?), and whether fighting a camp among trunks is fun or a chore.
- [ ] Opening the map (M) for the first time does not freeze noticeably (`Spawner.points` now takes about 1 s in a debug build).

## M22 Barrowlands bestiary and boss

Task 1 and 2 so far (`EnemyDef.guard_arc`, `AttackDef.leap`/`next`, the kinds `shield_bearer`, `berserker`, `barrow_elite`, camp recipes in `Spawner.RECIPES`; protocol 27). The map (hold M) colors each kind and shows the camps; camps now mix kinds, so walk up to a few. Numbers are first guesses, judge them by feel.

Shield bearer (helm, tower shield, 170 health, slow):
- [ ] From the front your sword and bolts barely hurt it (a fifth or so of the damage, a small guard flash, no knockback); from the side or back you deal full damage.
- [ ] Its bash telegraphs long enough to read (orange fan in front, shield arm out) and a well-timed block parries it; the parry opens it up (riposte, ember "PARRY" flash) and you can punish it.
- [ ] Circling it works: it turns slowly (turn rate 4), you can get behind it without being hit if you keep moving. Does it feel fair or does the guard make it a chore?
- [ ] A heavy attack (Q) staggers it out of its bash windup; a light attack does not.
- [ ] A camp with archers stands with the bearers in front and archers behind; the archers' bolts hit you while the bearers hold you.

Berserker (bare, two axes, war paint, 55 health, fast):
- [ ] It runs at you and hacks quickly in melee (short windup); is the hack readable at all, or too quick?
- [ ] From about 8 m and closer (but not in melee reach) it crouches and leaps: the orange fan appears where it will land, not on the berserker, and it lands as the windup ends. Rolling out of the fan avoids the hit; standing in it hurts (38).
- [ ] After a leap it stays open for a long recovery (1.7 s): you can punish it with a combo; two or three hits kill it.
- [ ] A pair of berserkers leaping together is hard but fair; they do not stack on one spot forever.
- [ ] Sounds: a high shriek on its windup (a pitched `telegraph`), a swoosh on the strike.

Barrow elite (tall, rust-iron armor, 340 health, two hits and a slam):
- [ ] It is clearly bigger than the others and its armor reads in the dark (a ruddy iron, ember eyes).
- [ ] Up close it chains a cleave into a backhand without a pause; the second hit's fan shows the moment the first ends. Can you roll the first and the second, or block through both?
- [ ] At 3 to 5 m it winds up a ground slam (full circle in front of it, 360 degrees, cannot be parried): rolling away or backing out of the circle avoids it.
- [ ] It is hard to flinch (poise 0.6: only a heavy interrupts a swing) and slides little when hit; it staggers on a parry of the cleave.
- [ ] The elite's camp (with two bearers and archers) is a real fight, not a wall: is 340 health too much or too little?
- [ ] Sounds: a deep telegraph (the giant one, pitched up a little) on each windup.

Boss site and world flag (task 3: the old hand-built realm is gone, `Net.PROTOCOL_VERSION` 28; no gate to Myrkfen yet, the flag `warden_fallen` is only read by tests and the map). Walk 450 to 800 m from the arrival to find the site (hold M: a purple ring marked "boss site"), or start with `--encounter=boss` to spawn inside it:
- [ ] The site reads as a place: a flat ground disc with a ring of eight tall standing stones around it, no trees or boulders on it, no camp within 60 m. The ground blends into the hills without a cliff or a step (walk around its edge, also a jump up the blend).
- [ ] Walking into the ring raises the Warden from the middle (3 s rise, unhittable while it rises); the boss bar and "THE WARDEN" appear. Standing just outside the ring (within 80 m) does not wake it.
- [ ] Two or three players inside the ring when it rises make it tougher (+50 percent health per extra player); a friend who arrives late does not.
- [ ] Walk away: out of 80 m of the site with everyone, it sinks back (hidden, full health) and rises again on the next visit. Dying with the whole party does the same.
- [ ] The fight on the round ground: the sweep, slam (the circle in front of it) and volley behave like on flat ground, the telegraph fan lies on the ground also when the Warden stands on a slope, the well (phase 2) drags you toward it along the ground, not into the air or the earth. The standing stones stop bolts and block the way: does the ring help (cover) or annoy (a stone in the way of a roll)?
- [ ] The Warden's fall: the boss bar goes, the HUD says it has fallen and the map's site ring turns grey. The corpse stays; nothing resets it while the server runs (restart: it is back).
- [ ] A friend who joins after the kill sees the Warden's corpse and the grey ring too.
- [ ] The site's look (task 4, client only; `--seed=1234 --encounter=boss` for a quick look): the standing stones are weathered grey rock and still show against the night on the side the moon misses; four torch posts stand between them; a mound with a brick door stands at the ring's edge (you can walk through it, it is only a picture); embers rise from the ring while the Warden is up and stop when it falls or the fight resets, with a burst as it rises. Does it read as an old barrow site, dark medieval, not a clearing with boxes? Do the site's torch lights (4 posts and the door's 2) hurt the frame rate on Medium and Low?
- [ ] Is 450 to 800 m far enough away and near enough? Is the ring easy to find on the map, and is the flat disc distinct from the ground around it?

General:
- [ ] Every kind's telegraph fan sits on the ground on slopes (no clipping into hills), and nobody leaps through a trunk.
- [ ] Camps of each recipe turn up often enough (about 40 percent plain dead, 25 percent bearers and archers, 20 percent berserkers, 15 percent elite with guards) and roamers (a lone swordsman, archer or berserker) are not too dangerous alone.
- [ ] The frame rate and the server tick (F3) hold in a camp of six, also an elite camp. (covered by bots, server side: tps, tick loop and corrections in `soak_30min`, `camp_party_mixed`, `boss_party_mixed_lag`; the frame time and the feel stay yours)

## M23 Inventory, loot and saves

Task 1 so far (items, inventory and worn gear on the server, `Net.PROTOCOL_VERSION` 29). There is no panel or loot yet, so nothing to see besides this; the real checks come with the loot and the panel (tasks 2 and 3).

- [ ] Combat feels exactly as before M23: the starting kit (sword, wooden shield, crossbow, 20 bolts) has the old numbers (a light swing, a block, a full draw deal and stop what they did). Nothing about gear shows in the HUD yet.

Task 2 (loot feel, `Net.PROTOCOL_VERSION` 30; `--debug-loot` drops a row of items ahead of you, `--debug-loot=open` also opens the elite chests):

- [ ] Loot feel (the milestone's stated goal): kills burst into drops that fly out on an arc, land with a thud and glints, bob and turn; it is worth running for and the burst is satisfying, not noisy. Verdict, and what to change (arc height, glow size, sound, how many stacks per kill).
- [ ] Rarity reads at a glance: white, green and blue glow on the ground, blue and up stand under a light beam you see from far away. Only rarity 0 to 2 items exist so far, so purple and gold are unchecked (the chest is the only gold).
- [ ] E picks up the drop the prompt names (nearest within 2.5 m, the line above the notice); materials (hide, scrap, bone, ember) lean toward you and walk into the bag within 1.2 m; "+2 Iron scrap" toasts show; a full bag says "Bag full" and the item stays.
- [ ] The elite camp's chest stands behind the camp, shut and gold-lit; E says "The guards still stand" until every member is dead, then it opens (lid, creak, embers) and bursts out 3 pieces of uncommon or better. It stays open afterwards.
- [ ] The Warden's pile is generous (5 rolls, uncommon and better) and drops once, also when the fight is lost and retried.
- [ ] Items you drop (task 3 panel, or the bot) lie 3 s before they can be taken again, so you do not pick them straight back up.
- [ ] Drops on the ground, 31 chests and the bursts do not cost frame time or server tick time (F3) in a camp.

Task 3 (inventory panel and hotbar, `Net.PROTOCOL_VERSION` 31; `--debug-bag` joins with a mixed bag and part of the kit worn, `--inventory[=CELL]` opens the panel):

- [ ] I or Tab opens the panel, the mouse is free, the world runs on behind it (enemies keep moving, you stand still); I, Tab or Esc closes it and the mouse is captured again. Esc with the panel open closes the panel, not the pause menu.
- [ ] Drag and drop moves, merges and swaps stacks, bag to gear slot and back; dropping on a wrong slot does nothing. Each move shows only after the server answers: say if the delay (try `--lag`) feels bad without prediction.
- [ ] Without the mouse: arrows move the cursor (bag grid, doll, across), Enter lifts a stack and puts it down, E equips, unequips or uses, V splits half, X drops, R sorts, F stars junk. Say which key is awkward.
- [ ] Right click or shift click equips, unequips or uses; ctrl click splits half a stack.
- [ ] Hover (or arrow to) a wearable bag item: the tooltip shows its stats, the worn item of that slot below and the differences in green (better) or red (worse). Read it for the swords, armor pieces and the two trinkets.
- [ ] Junk: F stars an item kind, the star shows on every stack of it, Sort puts starred kinds last; the stars are still there after a restart (kept in the character file since task 4).
- [ ] Hotbar: bag cells 0 to 7 at the bottom; keys 3 to 8 use cells 0 to 5 (a bandage heals 35 and is used up, wearable gear is worn). Keys 3 to 8 sit far from the left hand on WASD: say if it is awkward in a fight, or if the hotbar should be its own cells. Play-test 2026-11-18: 1 and 2 should show as the primary and secondary weapon in a bar (M42).
- [ ] Sorting, dropping and picking up in a camp: is the panel quick enough to use between fights, and is anything missing (a "drop one", a mark all junk, storing into chests)?
- [ ] The item glyphs (drawn shapes, no art yet) are readable and tell weapons from armor from materials; say if you want real icons.

Task 4 (saves and graves, `Net.PROTOCOL_VERSION` 32; `--world=NAME` keeps the world in `user://worlds/NAME.json`, without it nothing is saved; the character is always in `user://characters/<name>.json`; `%APPDATA%/Godot/app_userdata/...` on Windows):

- [ ] Character: pick things up, quit, start again with the same player name: the bag and worn gear are as you left them (also after Alt+F4 within a second of the last change, and after the host's server crashed).
- [ ] World (`--world=test --seed=1234`): kill the Warden and clear a camp, leave, start with `--world=test` again: the Warden lies dead, its gate flag is set, the camp stays empty for the rest of its 10 minutes (a few minutes later it fills again), chests you opened stay open, drops that lay on the ground are still there.
- [ ] A world file from another seed wins over `--seed` (a note is printed); delete the file to start fresh. A broken file is renamed `.bad-<time>` and the game starts a new world.
- [ ] Death leaves a grave where you fell with your whole bag in it (gear stays on you); E at the grave (within 3 m) gives it all back, "Bag full" keeps what does not fit. Someone else gets "Not your grave" for 10 minutes, then can take it. Die twice: two graves, nothing lost. Check that the grave is easy to see and find.
- [ ] A grave survives a restart of the world, and is still yours after a restart of the game (the player ID is in the character file).

Task 5 (world list; the main menu's Play replaces Solo and Host):

- [ ] Play opens the world list. With no worlds it says so; New world with a name and an empty seed starts a solo game, and the next start lists that world with its seed, size and "just now".
- [ ] A name with spaces or symbols becomes a clean file name (`My World!` is `my_world_`); a seed field with letters is refused with a note; a seed you type gives that world (compare with `--seed`).
- [ ] Continue starts the most recently saved world; Play on a row starts that one. "Play as" Host opens a room for it, a friend joins by code and is never asked for a world.
- [ ] Delete asks first and names the world; afterwards it says whether the files went to the trash (check the Recycle Bin) or were removed. Keep it cancels.
- [ ] Put garbage in a file under `user://worlds/` (`%APPDATA%/Godot/app_userdata/...`): it shows as "unreadable" with Delete only, and nothing renames it.
- [ ] Say if the world list is clear enough, or if a world needs more on its row (last boss, play time).

## M36 Mesh kit and palette

Task 1 (kit, palette, shader; nothing visible in the game yet, the gallery comes with task 2):

- [ ] Look at the Barrowlands palette (`game/data/palettes/barrowlands.tres`) once the gallery exists: muted, dark, one family with the old Kenney trees and rocks? Say which roles feel off (bark, leaf, stone are the ones other kinds copy).
- [ ] The flat shader's sRGB conversion of vertex colors: does a `stone` face look like the old boulders' gray, not washed out or too dark?

Task 2 (gallery: `python tools/godot.py -- --gallery`, or `--gallery=rock` / `--gallery=pine_young`):

- [ ] Rocks and young pines read as one family: flat facets, muted colors, no shiny or washed-out faces. Say which look wrong (the palette roles `stone`, `stone_dark`, `bark`, `needle` are used).
- [ ] The three levels of each kind (front to back: full, half, far) keep the same silhouette and size; the far level is plainly cruder but not a different object.
- [ ] The five variants of a kind differ enough (size, lean of the cuts, layer count) without looking like another species.
- [ ] Next to the 1.8 m figure a rock is knee to hip high and a young pine about 3 to 5 m: right for the Barrowlands?
- [ ] The dusk light: shadow sides still readable, faces not black; is the facet size right (visible, not noisy)?

Task 3 (cost: `python tools/godot.py -- --gallery-stress=5000 --seconds=3 --graphics=low`, then `medium`, `high`; prints `STRESS` lines; without `--seconds` it keeps running and shows the last test):

- [ ] On your machine (and on the GTX 1050 Ti if you can): the `STRESS` lines for Low, Medium and High. Send the pine full line (`frame_avg`, `gpu`) and the grass full line (20000 tufts); in the numbers I measured on an RTX 4080 they were 0.8 to 1.0 ms and 0.7 to 0.9 ms. On the 1050 Ti above about 12 ms for 5000 pines at full detail means the budgets need cutting before M37.
- [ ] Look at the stress scene (`--gallery-stress=5000`, no `--seconds`): 5000 pines in a field, flat-shaded and colored, no flicker, no shimmering shadows; the grass and rock tests after it look like their gallery selves (the scene steps through all tests, about 40 s at 3 s each).

## M37 Generated terrain and scatter

Task 2 (tree generators: `python tools/godot.py -- --gallery=pine`, also `spruce`, `birch`, `oak`, `dead_tree`, or one id such as `--gallery=oak_old`; rows front to back are full, half, far):

- [ ] Each species reads as itself as a black shape: pine bare below, flat needle pads high up; spruce a narrow full cone to the ground; birch pale and slender with a few small clumps; oak short, thick, wide with heavy limbs; dead tree bare limbs only.
- [ ] Old trees (15 to 25 m) are landmarks next to the 1.8 m figure, trunks 0.8 to 1.6 m across with root ridges; grown ones are plainly smaller, young ones sapling size.
- [ ] The three levels keep silhouette and size; the far level is cruder, not another tree. No floating limbs, no dark flipped faces.
- [ ] Dusk light: leaf and needle colors read as green and muted, not brown or black (the gallery light is warm).

Task 3 (rock, stone and cover generators: `python tools/godot.py -- --gallery=rock`, also `boulder`, `outcrop`, `standing_stone`, `mound`, `grass`, `fern`, `heather`, `bush`, `log`, `stump`, `pebble`):

- [ ] Rocks, boulders and outcrops read as chipped, flattened, sunk stone of the right size beside the 1.8 m figure (rock about 1.2 m, boulder 3 m, outcrop 8 m); the outcrop is a ridge of lumps, not a ball.
- [ ] Standing stones are 4 m slabs that narrow upward and lean a little; mounds are low turf domes with kerb stones.
- [ ] Cover reads as grass, fern, heather, bush, log and stump at 2 to 5 m (tiny in the gallery shot: judge in the world once task 4 lands); blades and fronds are one sided, so check none vanish from behind.
- [ ] Moor, fringe and wood get different cover (heather on the moor, ferns in the wood); none stands on the spawn ring or the 30 m arrival clearing, nor inside a trunk or rock.

Task 4 (terrain and the view: `client/terrain_view.gd`, `shaders/terrain.gdshader`, `client/graphics.gd`; the realm now has no textures and no Kenney models):

- [ ] The ground reads as flat-shaded faces in muted palette colors: grass, a heather purple on the moor, earth under the dark woods and on the way to steep ground, grey stone on slopes and on the high ridges. Say which is off (too purple at the arrival? too uniform? faces too visible or too flat?). Numbers: the palette roles `grass`, `heather`, `earth`, `stone` and the uniforms in `shaders/terrain.gdshader`.
- [ ] Forest: five species, young to old (spruce in the dark high wood, pines in the middle, a birch fringe, oaks on low ground, the odd dead tree on the moor); old trees are landmarks in "old wood" patches. Is it a forest (dense enough, no bald patches, no walls of identical trees)? The four variants per kind should not repeat obviously.
- [ ] Levels of detail: walking through a wood, no tree pops visibly at 40 m or 120 m (a chunk swaps whole; the 8 to 72 m ring draws both levels on purpose), and nothing flickers or shimmers where both are drawn.
- [ ] Ground cover (grass, tall grass, ferns, heather, bushes, pebbles, logs, stumps): the moor is not bare, the wood floor has ferns, nothing grows inside trunks or rocks or on the arrival ring; cover thins out toward its radius without a visible line, and blades are visible from all sides.
- [ ] Rocks, boulders, outcrops, standing stones and mounds sit in the ground (no floating, no gap on slopes) and your feet and the Warden's camps meet the same shapes: run into a trunk, a boulder, an outcrop and stand on a mound (`--show-collision` draws the shapes).
- [ ] F3 shows `scatter triangles` (debug builds): under 1.5 M on Low, 2 M on Medium and High, 2.5 M on Ultra in the thickest wood you can find. Send the number if it is over.
- [ ] Frame time on your machine (and the GTX 1050 Ti if you can) per preset in old wood and on open moor: F3 render CPU and GPU time. On the RTX 4080 the numbers are in `docs/PLAN.md` section 3.1; above about 12 ms of GPU on the 1050 Ti the cover radius (`Graphics.COVER_RADIUS`) or the scatter radius is the knob.
- [ ] Switching the preset with F4 rebuilds the trees and cover around you within a second or two, with no stall and no leftovers of the old preset. Every preset shows the same trees nearby (only how far they reach, their detail and the cover change): walk into a trunk on Low, it is drawn.
- [ ] No hitch while running across the realm (chunks stream in with up to 100 model nodes each).

## M24 Bot play-tests

Task 1 (bot brain and skills):

- [ ] Skill calibration: play one camp and the Warden yourself, then watch `--bot --bot-skill=novice|average|good|expert --bot-goal=camp` (and `--encounter=boss --bot-goal=boss`) on the same spot. Say which skill plays like you: the numbers in `game/data/bots/*.tres` (reaction, dodge and parry chances and timing errors, stamina reserve, mistake rate, press cap) are guesses until you do.
- [ ] Baselines (task 4, numbers in `docs/PLAN.md` §8): the bots say the Warden is easy for experts (a solo expert wins 10 of 10 in 45 s, four experts in 12 s) and never lost to by novice or average, and a camp of four swordsmen is no threat to anyone. Does that match you? Say which of the two feels off: the Warden's health and damage, or the camp.
- [ ] A skill bot looks like a player and not a machine: it does not stare at the target with perfect aim, it rolls and parries visibly, it backs off to get its stamina back, and a novice swings itself empty and gets hit. Say what looks wrong.

## Join stall

- [ ] Start a solo game with `--seed=1234`: no "No word from the server" on the HUD in the first 15 s, and the ping in the debug overlay (F3) stays low; other players seen moving smoothly right after joining.

## M38 Generated props and sites

- [ ] The arrival: the ring stones (10, a gap ahead and behind) read as worked standing stones, not blobs; you cannot walk through them and the walls match what you see.
- [ ] The torches at the arrival and around the boss ring: flame glows, light flickers, the iron looks like iron; nothing floats or sinks.
- [ ] The boss site: barrow mound, door jambs and lintel, torch posts; the dark doorway sits in the mound's face.
- [ ] A gate (the test gate in a debug build, or after M60): the arch looks right around the veil; you can walk through the opening and not through the pillars.
- [ ] An elite's chest: it opens with the lid swinging up on its back edge (about 0.4 s), the glow and beam go out; it looks right from the front and the side.
- [ ] Colors: stone, wood and iron are readable at night and not pinkish.
- [ ] `python tools/godot.py -- --gallery` shows every prop at three levels; say which read badly at the far level.

## M39 Generated gear

- [ ] `python tools/godot.py -- --gallery=items`: sword, runed sword, axe, shields, crossbows, helm, chain shirt and greaves each read as what they are; tier differences (runed sword's gold, iron shield's steel rim) show at a glance.
- [ ] In the hand: the sword, the round shield and the crossbow look right on your character and swing without clipping; equip the runed sword, the iron shield and the ash crossbow and the held model changes at once.
- [ ] Inventory (`I`): icons match the held models and are readable at slot size; the first open does not hitch.
- [ ] Dropped weapons and shields on the ground lie sensibly and are not tiny or huge.
- [ ] Enemies: the dead's swords look rusted, the berserker's axes dark and worn, the shield bearer's tower shield and helm fit; the Warden's helm, horns, crown, pauldrons and cape look like the old ones or better.
- [ ] No blade looks longer than the swing reaches (the sword and axe against what they hit).

## M40 Own bodies (tasks 1 to 4)

- [ ] Players: four looks by player (male A lean with short hair and beard, female A slim with long hair, male B broad with long hair and a full beard, female B with a bun) read as different people from the camera's distance; the faces are plain but not ugly.
- [ ] Animations: swings, roll, block, walk, sprint, crossbow aim and hit/death play without a bad bend at shoulders, hips or wrists; the sword stays in the hand; no model snaps back after a combo (the rubberband check).
- [ ] The dead (sunken, bone arms and shins, skull jaw), the squires, the berserker, the elites and the Warden look like what they are; the dead's flesh reads rotten, not just green; the Warden at twice the size is not a stretched sack.
- [ ] Death: bodies burn away as before (the flat burn material, embers).
- [ ] Hit flash and telegraph tints still show on the new bodies.
- [ ] Body colors: skin and hair colors are readable at night.
- [ ] Body pick: the main menu shows four turning previews (male A, male B, female A, female B) under the name; a click highlights one and the choice is still there after a restart; Solo and Host show it in game; a joiner on another machine shows as the body they picked on the host and on a third client; bots and an old settings file (no pick) start as male A.
- [ ] Training dummies: the two ahead of the arrival read as dummies (post, straw sack, target on the chest, a shield), not people; a hit flashes and sways one and plays the thud; a kill tips it over, it vanishes after about 2 s and stands up again when it rises; the telegraph tint and the fan still show when it swings.

## M41 Play-test fixes

- [ ] Shadows (task 1): press F4 through Low, Medium, High and Ultra at the arrival and in old wood at night; shade (rock faces away from the moon, under the canopy, the player's shadow) is about as bright and readable on all four, none near black. Ultra still has SSR and TAA; SSIL and SDFGI are gone on purpose.
- [ ] Trees, grass and bushes (task 3): in old wood a few giant trees stand among the old ones (up to about twice the old trees' size, trunks solid: walk into one, you stop at the trunk, not inside it); the moor and the wood edge have clearly more grass than before on every preset; bushes read as leafy bushes (dark inside, a few clumps on short stems), not rocks. Check Low is still smooth.
- [ ] Hands (task 2): the sword leaves the closed fist past the thumb (grip inside the fist, blade up when the arm is raised, not along the fingers); with the shield up (hold block) the shield's face looks out and away from the outer forearm, not at your chest; the crossbow aimed sits along the hands and points where you look. Swordsmen, berserkers (axes in both fists), shield bearers and the Warden hold their gear the same way. Idle and mid-swing both.

- [ ] Faces and hair (task 4): in the main menu body picker and in the world, all four bodies show a skin face (forehead, eyes, nose, cheeks, ears), hair only on the scalp and nape (long hair falls behind the head), the beard on the chin and jaw only (male A short, male B full); the dead (male, female) show rot-green faces with the same hair. No dark mask over the face from the front or the three-quarter view.

## M42 Loadout and equip load

Task 1 (the sim; the inventory panel's equip load line, the weapon bar and the spare starting gear come with tasks 2 and 3). Until the spares exist, reach the classes by editing a character file or `data/tuning.tres` (`equip_load_max` 20, then 10) or `--debug-bag`.

- [ ] Light is the roll you know: with the starting kit (9.0 of 25) nothing feels different from before (roll length, distance, stamina, walking).
- [ ] Medium (chain shirt and cap worn, 16.0 = 64 %): the roll is a little slower and shorter, costs more stamina, stamina comes back a little slower; noticeable, not punishing. Walking is 5 % slower.
- [ ] Heavy (`equip_load_max` 20 with the same gear): the roll is slow with a long recovery and a short invulnerable window; walking is 10 % slower; a dodge that works light fails if pressed on the light timing. The roll clip plays slower to match and the feet still plant when the body stops.
- [ ] Overloaded (`equip_load_max` 10): the roll key does nothing, attacks and blocks still start, walking and sprinting are 25 % slower, stamina comes back at 40 % after a long wait.
- [ ] Task 2 (spare gear): a new character (new name) has the cap, chain shirt, iron shield and bronze axe on the hotbar (keys 3 to 6); try each on and see the equip load change; a loaded old character has no spares and a saved one does not get them again.
- [ ] A gear swap (keys 3 to 6) in the middle of a roll does not change that roll; the next roll uses the new class.
- [ ] Walk and jog clips match the slower speed (no foot sliding) in Medium, Heavy and Overloaded.
- [ ] Task 3 (weapon bar and panel): the weapon bar left of the hotbar shows the sword and shield (set 1) and the crossbow with its bolt count (set 2, key 2); the active set is lit and follows keys 1, 2 and the wheel; the bar does not crowd the hotbar, the bars or the prompt at 1280 by 720 and 1920 by 1080. The inventory shows "Equip load x / 25" with the class (Light, Medium, Heavy, Overloaded) in its color; the bag does not change it.

## M43 Minimap, compass and map

- [ ] The compass shows N, E, S, W and ticks; turning the camera slides it; at the start you face north (the N in the middle) and the arrival marker is a few meters off (you start on the ring around it; beside or behind you, an arrow at the edge when outside the window), the boss site marker 450 to 800 m away.
- [ ] The minimap shows the ring of stones, the dummies and any awake enemy as dots around you, north up, only your arrow turns; it is hidden while M is held and comes back on release.
- [ ] Hold M and walk with WASD, Shift, Space and the roll key: you move, the camera does not turn, attack and block do nothing; releasing M gives the mouse back.
- [ ] The map keeps north up when you turn; the same hill is in the same place whichever way you face.
- [ ] Settings has a "Minimap" check box; off hides the minimap, the compass stays; it is remembered after a restart.
- [ ] At 1280 by 720 the compass, the minimap and the room code label do not overlap each other, the goal text or the boss bar.

## M44 Sky, time and weather

- [ ] Task 2 (sky and light): a whole day (30 minutes; or `--time=HOUR` at 6, 12, 19 and 0): dawn and dusk read as such and are short, noon is grey and northern but not washed out, the night is dark and still playable (ground, stones and enemies visible); torches matter at night.
- [ ] Task 2: the sun moves in small steps (0.5 degrees every few seconds): shadows do not shimmer or visibly jump; at the start of dawn (4:00) and the end of dusk (20:00) the light fades out and back while it changes between moon and sun, and nothing pops.
- [ ] Task 2: the sun rises on your right when you face north at the start (east), stands low in the south at noon, and the sky's horizon meets the fog on the ground without a seam at every hour.
- [ ] Task 3 (weather): over an hour of play (or `--weather=KIND[,STRENGTH]`), mist, drizzle, rain and gale come and go without popping; rain falls along your local down wherever you stand on the realm (walk far from the arrival and look up); the drops are visible by day and not glaring at night; no star shows through rain.
- [ ] Task 3: in mist the fog thickens but you still see a few dozen meters, and the horizon never shows at any hour or weather.
- [ ] Task 3: rain and gale sound right and are not too loud; the wind rises in a gale; clear and mist are quiet.
- [ ] Task 3: two players see the same time and weather (join a friend mid-day, compare the sky and the rain).

## M45 Living world

- [ ] Task 1 (wind): in a gale (`--weather=gale`) tree crowns, grass, ferns, heather and bushes sway along one wind, gusts roll across the land instead of everything moving in step; in clear weather they stand almost still. Nothing sways so much it looks like rubber; trunks stay put near the ground (no gap to where you collide with them).
- [ ] Task 1: grass, ferns and bushes lean away from you and from enemies and friends as you walk through them, and spring back.
- [ ] Task 1: the wind slowly changes direction over a long session (watch which way the crowns lean at the start and an hour later).
- [ ] Task 2 (water): find the tarn about 100 m from the arrival under seed 1234 (`--seed=1234 --spawn=2430,993,1825.5 --look=-100,-15`), by day, at dusk and at night (`--time=12`, `19.5`, `0`): dark, still water with a slow shimmer of facets, a pale line at the shore, the sky in it; never glaring, never brighter than the ground at night. No trees, rocks or grass stand in it.
- [ ] Task 2: walk into a tarn: the ground under shallow water shows through near the shore; standing in it looks acceptable for now (no swimming until M60).
- [ ] Task 2: walking around the realm, tarns and bog pools sit in hollows only, and the arrival and the boss site are always dry.
- [ ] Task 3 (particles): torches give off a few embers by day and night; at dawn a thin mist lies in the hollows around the tarns (`--time=5`); in a gale (`--weather=gale`) leaves blow past along the wind; under old trees by day motes drift. All of it quiet, never a snow storm. Say if mist or leaves are too faint to notice.
- [ ] Task 3 (footing): steps sound of grass on the moor, softer on leaf litter in the woods with a little dust, of stone on the arrival's ring stones and on rock, and splash with spray in a tarn.
- [ ] Task 3 (light): at noon and at midnight (`--time=12`, `0`) the facets read clean (no dirty shading in creases), edges of stones catch a faint rim of light, only fire and embers glow, and the torches light a wider pool at night with a calm flicker.

## M46 Damage types and weaknesses

- [ ] Task 2 (hit numbers): against the dead (swordsmen, archers, shield bearers, berserkers, elites), the runed sword's hits pop warm orange (weak), crossbow bolts grey (resisted); against the Warden, plain sword hits grey. The first weak or resisted hit on a kind says "weak" or "resists" above the number, once per kind per session. The colors read at a glance at fighting distance, in rain and at night.
- [ ] Task 2 (sounds): a heavy attack or the bronze axe adds a dull crunch (blunt), the runed sword a hollow falling tone (spirit); neither is too loud next to the thud. Fire, frost and poison layers exist (`tools/make_sounds.py`) but nothing deals those types yet.
- [ ] Task 3 (balance): does the right weapon feel worth switching to? The heavy attack and the bronze axe (blunt) against the dead, the runed sword (spirit) against anything, the crossbow against the dead (resisted, slower kills). The Warden resists slash (x0.75): is it still the fight it was, a bit longer?
- [ ] Task 2 (tooltips and panel): weapon tooltips list their types ("slash 70% · spirit 30%"), the Ember Ring "Resists fire 5"; after hitting the dead with a few weapons, the inventory panel lists what you learned ("Swordsman: weak to blunt, spirit; resists pierce"), and it is still there after leaving and joining again.

## M51 Rarity and rolled attributes

- [ ] Task 1 (saves): a character and a world from before M51 load with every item where it was (the Runed sword still blue); gear picked up from a kill, a chest, the Warden or a grave after M51 keeps what it rolled when it is moved, worn, taken off, dropped and picked up again, sorted, and after a restart.
- [ ] Task 2 (attributes): gear with damage, stamina cost, move speed or health attributes does what its numbers say; the health bar grows with a health piece and shrinks back (never above the new maximum) when it comes off; with lag, wearing or taking off a piece does not make the own health or stamina jump.
- [ ] Task 3 (colors): `--debug-loot` by day and at night (`--time=0`): green, teal, violet and rose read as five different rarities, from a distance too, and none looks like an ember, a gate's blue or the chest's gold. Is the rose beam of a legendary an event? Do the rare, epic and legendary chimes fit the sound set?
- [ ] Task 3 (tooltip): a rolled item's tooltip lists its attributes under the base numbers, with the worn piece's difference (green better, red worse) and the legendary effect in the rarity color; readable at a glance, not a wall of text. The pickup toast takes the rarity's color.
- [ ] Task 3 (numbers): does a rare or epic piece feel worth wearing over the starting kit? Are the legendaries (Gravebinder: life on hit; Barrow-King's Ring: stamina regen; Warden's Last Mail: last stand under 30 % health) felt in a fight? How often does the Warden drop one (weight 6 each of its table)? This answers M23's open question about the purple and gold items.

## M47 Weapon types

- [ ] Task 1 (chains): the Bronze Axe from the starting spares swings two wide, slow hits and a heavy; does it feel heavier than the sword? The Iron Greatsword (task 1 has no loot for it yet: `--debug-bag` or a saved character) takes both hands: wearing it sends the shield to the bag, and wearing a shield sends it to the bag.
- [ ] Task 1 (second set): put the axe in the ranged cell and press 2: it swings the axe chain and RMB blocks (no shield, weaker than with one; no zoom). The model still shows the crossbow until task 3.
- [ ] Task 2 (new weapons): the Iron Mace (swordsmen), Ash Spear (shield bearers), Iron Greatsword (berserkers, elites, the Warden), Twin Seaxes (elites, elite chests) and Yew Bow (archers, elite chests, the Warden) drop; each swings or shoots its own way. Do the spear's long thrusts keep the dead off, the mace's hits stagger, the seaxes' four quick cuts feel fast, the bow draw quicker and its arrows drop more than bolts? Numbers are first guesses. The models in hand and the clips come with task 3.
- [ ] Task 3 (each type feels different): swing every type at the dummies and a camp: sword, axe, mace, spear, greatsword, seaxes, bow, crossbow. Does each one read and feel like its own weapon (speed, reach, weight)? Which clips look wrong? Placeholders from UAL: the spear thrusts with `Punch_Jab` and `Sword_Attack`, the seaxes cut with `Punch_Jab`, `Punch_Cross` and `Melee_Hook`, the greatsword and axe swing the sword clips slower, the bow uses the crossbow's pistol clips.
- [ ] Task 3 (in hand): every weapon sits in the fist and points the right way at rest and mid-swing; the seaxes show one blade in each hand; the bow is held upright like a bow, not like a pistol (if not, note how it looks).
- [ ] Task 3 (second set): with a melee weapon in the ranged cell, pressing 2 shows that weapon in hand (not the crossbow), the weapon bar shows it without a bolt count, and the bot of a friend who does the same looks right from outside.
- [ ] Task 3 (two hands): a greatsword, the seaxes, the bow or the crossbow in the main hand greys the off hand cell in the inventory and the weapon bar; blocking without a shield raises the weapon (`Sword_Block` held at 0.4 s), standing and walking.
- [ ] Task 3 (tooltip): a weapon's tooltip shows its type ("Greatsword, two-handed"), reach and swing time (bows and crossbows: draw time); do the numbers help to choose?

## M48 Moves and weapon skills

- [ ] Task 1 (jump attack): jump and press LMB or Q in the air: the jump attack swings and lands into a short recovery (a roll gets out of it). Does it feel worth jumping for? Walking off a small ledge and attacking also makes it a jump attack: does that ever surprise?
- [ ] Task 1 (charge): hold Q: after 0.2 s the heavy stops in its windup and charges (you walk slowly, stamina does not come back); release or wait for the cap (sword 1.2 s): it hits up to 1.8 times as hard and staggers longer. A tap is the plain heavy, as before. Is the charge readable (no sound or glow at full charge yet)?
- [ ] Task 1 (counter): block a hit (not a parry) and press Q within 0.6 s: a quick counter that staggers hard. Does the window feel fair? A parry gives the riposte instead, never the counter.
- [ ] Task 1 (skill key): F (or mouse button 5) uses the weapon skill: the sword lunges far ahead; the mark beside the weapon bar shows F when ready and the seconds left while cooling (6 s). F still marks junk inside the inventory panel and never fires the skill there.
- [ ] Task 2 (skills): try every type's skill at the dummies and a camp: axe spinning cleave (all around), mace ground slam (all around, a step ahead), spear charging thrust (a long lunge), greatsword iron stance (takes a hit without flinching, then a wide sweep), seaxes shadow step (through the enemy to its back), bow three arrows (a fan), crossbow piercing bolt (through two enemies). Does each feel like its weapon, and are the cooldowns (5 to 10 s) and stamina costs right? Numbers are first guesses.
- [ ] Task 2 (clips): the moves borrow UAL clips: the lunge, thrust and step `Sword_Dash`, the spin `Sword_Regular_Combo` (no real spin), the slam and jump attacks `Sword_Attack`, the stance `Sword_Block`, landing `Jump_Land`, the bow and crossbow skills `Pistol_Shoot`. Which look wrong?
- [ ] Task 2 (sound and tooltip): a skill plays a swoosh under its swing; tooltips show the skill's name and cooldown ("Skill  Lunge, 6 s").
- [ ] Task 3 (bots): bot friends (average and up) use their skill early in a fight, good and expert ones counter after a block, experts charge a heavy on a staggered enemy. Does it look like a person playing, or spammy?

## M49 Poise break and backstab

- [ ] Task 1 (break): two or three heavies (sword) on a skeleton swordsman make it kneel for 2.5 s with "BROKEN" over it; lights drain it too. Is breaking too easy with a party, too hard alone? A frontal hit on the shield bearer drains only a little through its guard, the barrow elite needs more, the Warden breaks rarely and kneels 3 s; the dummies never break.
- [ ] Task 1 (critical): a heavy, a guard counter or a seax light on a kneeling enemy is a critical: "CRITICAL", a longer hit stop, a white burst, a low boom (2 times the damage, 1.5 on the Warden). Does it feel like a payoff? A sword light on a kneeling enemy is a plain hit.
- [ ] Task 1 (player poise): in helm, chain and barrow legs a berserker's hack and an archer's arrow no longer stagger you (the swordsman's chop still does); with no armor everything staggers as before. Does heavy armor feel sturdy without feeling unhittable?
- [ ] Task 2 (senses): walk up to a camp from behind: nobody turns; a sprint is heard from about 12 m ("?" over the head, it turns toward you), a walk from 6 m, a crouch from 3 m, standing still not at all; seen in front within 16 m it is "!" and chases, and calls the others within 14 m. Are the marks readable and the ranges fair?
- [ ] Task 2 (crouch): Z crouches and Z stands; crouched you walk slowly, cannot sprint, and a roll, a jump, an attack or a block stands you up. Is Z a good key (V is the inventory split)?
- [ ] Task 2 (backstab): crouch up behind an unaware (or "?") skeleton and swing: "BACKSTAB", twice the damage (3.5 times with seaxes) and it kneels, so the next heavy is a critical. With six players someone is always seen: do backstabs still matter through the break?
- [ ] Task 3 (look): the kneel (`Fixing_Kneeling`) and the crouch (`Crouch_Idle`, `Crouch_Fwd`) clips: do they read? Crouched steps are quieter.
- [ ] Task 3 (bots): bot friends hit a kneeling enemy at once with a heavy (seax bots with lights). Does it look like a person?

## M50 Status buildup

- [ ] Task 1 (buildup): fight a berserker (bleed), an archer (poison), a barrow elite (frost) and the Warden (burn): the meters under your stamina bar fill with each hit, drain when you get away, and at full the effect starts (the bar shows its seconds). Bleed takes 30% of max health at once, burn 36 over 6 s, poison 40 over 20 s, frostbite slows you and your stamina and makes hits hurt 20% more for 8 s. Too much, too little, too slow to drain (a full meter empties in about 17 s)?
- [ ] Fix (swordsmen): a skeleton swordsman's chop bleeds you after two quick hits (550 of 1000 each; bleed takes 30 of 100 health). Too harsh for the commonest enemy? It was raised because bots, who parry and roll, never bled at less.
- [ ] Task 1 (blocking): a blocked hit builds only what the shield lets through, a parry nothing. Does blocking feel like the answer to buildup?
- [ ] Task 2 (weapons): the seaxes and the spear bleed enemies (the seaxes fastest; the bow and the ash crossbow add a little per bolt). The dead bleed a little less (0.8) and never sicken, the Warden resists everything: is bleed worth building on a swordsman, or does it die first? The dummies take every status in full.
- [ ] Task 2 (look and sound): an enemy with buildup shows small colored meters under its health bar; a burning body sheds embers and crackles, frost breath rises, poison drips, bleed sprays once; bodies pulse in the status color. Burn and poison ticks pop small colored numbers without the hit flash, sound or hit stop. Readable in a camp fight, or noise? (`--debug-status=burn` and the others show each on a fresh start.)
- [ ] Task 2 (tooltips): weapons show "Bleed per hit", worn gear "Resists frost 50%" (the Warden's mail, barrow greaves, chain shirt, ember ring, bone charm).
- [ ] Task 3 (bots): good and expert bot friends back off while they burn or bleed. Does it look sensible against the Warden, or do they give up too much?

## M54 Emotes, pings and map pins

- [ ] Task 1 (wheel): hold G, move the mouse onto an emote, release: it plays at once; releasing in the middle plays nothing; while the wheel is open the player does not walk or swing, and the mouse is captured again after.
- [ ] Task 1 (emotes): each reads as its name from a friend's view: hail, point, dance, rest (a crouch), kneel, yes, no, wait. Which ones look wrong or too short (hail, yes and no play once)?
- [ ] Task 1 (cancel): walking, jumping, rolling, attacking or blocking ends any emote at once, with no hitch; an emote cannot start while moving or in the air.
- [ ] Task 1 (late join): a friend who joins while you point, dance, rest, kneel or wait sees it; one-shots are not replayed.
- [ ] Task 2 (pings): middle mouse on the ground, an enemy, a drop or chest says "look", "enemy" (the marker follows it) or "loot", with your name and the distance, for 8 s, in the world, on the compass, the minimap and the map; dead, it says "help" at your body. Is a ping seen in a fight, and does the bell cut through without annoying?
- [ ] Task 2 (pins): hold M, click the map: the editor opens and the map stays open after M is let go; typing a label walks nowhere and Esc cancels; Place puts the pin (shared: every friend sees it, also after rejoining and after a server restart; personal: only you, still there next session in this world, not in another world). Right click on a pin removes it.
- [ ] Task 2 (compass): with several pings and pins in one direction, are the compass labels readable (they overlap today)?
- [ ] Task 3 (players): a friend out of view is an arrow at the screen's edge with name and distance, and named on the map; Settings "Pings and names on screen" off hides the arrows and the ping markers (not the compass or map).

## M55 Text chat

- [ ] Task 1 (chat): Enter opens the box, typing walks and swings nowhere, Enter sends, Esc closes, and the mouse is captured again after. A friend sees the line with your name; lines fade after the set time (default 15 s) and the whole log is back with a scroll when the box is open.
- [ ] Task 1 (late join): a friend who joins later sees the last 30 lines.
- [ ] Task 1 (limits): 5 lines in a second are not all sent (4 per 5 s); a 300 character line is cut at 200; typing `[b]` shows `[b]`.
- [ ] Task 2 (emoji): `:fire:` and the picker button put emoji in a line and everyone sees them, also on Windows and macOS builds (the font is bundled). Do they read at 16 px (settings: chat text size)?
- [ ] Task 2 (system lines): joined, left, lost the connection, "NAME fell" (once per death) and "The Warden has fallen" appear in the box; Settings "Chat" off hides the box and Enter does nothing.
- [ ] Task 2 (feel): is the box too big or too faint over a fight (it is bottom left above the bars, 460 by 190)? Does Enter feel right as the key, and does a held Enter close the box at once (its auto-repeat)?

## M52 Shrines and flask

- [ ] Task 1 (rest and respawn): stand at the arrival's shrine spot (14 m right of the arrival ring, no model until task 3), press E: "Resting..." then after 3 s "Rested: you will wake here" and full health; a step or a hit in those 3 s says "Rest broken". Die: you wake beside that shrine, also after leaving and joining the world again. Is 3 s right?
- [ ] Task 2 (flask): R drinks: a short raise (0.6 s) and then +45 health and one of 3 charges gone (the bag's FLASK cell, the paper doll's bottom left); you can walk slowly while drinking, but not roll out. A hit during the raise staggers you and the charge stays. With no charges R does nothing. A rest at a shrine fills the flask and clears bleed, burn, frostbite and poison; a death fills it too. An old character gets a flask in the FLASK cell on its first join. Are 3 charges of 45 and the 0.6 s raise right?
- [ ] Task 3 (look): the arrival's shrine stands 14 m right of the arrival ring: a stepped stone base, a pillar with a dark band and a stone bowl; lit it burns with a warm flickering light and embers. Unlit shrines across the realm are dark. Do they read as shrines from afar, and is the light enough at night? Can you walk into one (it should block you)?
- [ ] Task 3 (rest look): pressing E at a shrine crouches your body (others see it too) and a bar under the prompt fills over 3 s; the prompt says "E  light the shrine" or "E  rest at the shrine".
- [ ] Task 3 (travel): rest at a shrine, hold M: lit shrines are ember triangles (ringed), unlit ones grey; click a lit one: after half a second you stand beside it. Does the ground load in time, no falling? Clicking elsewhere still places a pin.
- [ ] Task 3 (map and HUD): after a death the map shows "your grave" where you fell; "FLASK n/m" sits beside the health bar and dims at 0. Is the grave mark enough for the body run from a far shrine?

## M57 Levels, perks and sets

- [ ] Task 2 (XP): a kill gives XP to you and to a friend within 40 m, and to a friend far away who hit it; a dead friend gets none. Does a level come at a good pace (first level after about four kills, level 10 after a few hundred)? Lighting a shrine and the Warden pay everyone in the Barrowlands.
- [ ] Task 2 (grave): die with XP toward the next level: the grave holds it (the HUD marks "Your grave N XP" with the distance, also off screen), the bag too; E at the grave gives both back. Die again before that: the first grave's XP is gone, the new grave has the new amount. A grave appears even with an empty bag when it holds XP. The level never drops.
- [ ] Task 2 (cap): at level 10 the XP bar stops full until the Warden falls; then the next kill gives level 11.
- [ ] Task 3 (trees): K opens the character panel; taking a perk (a point, its prerequisites) changes what it says at once (Keen Edge: more melee damage; Tumbler: rolls cost less; Strong Back: the inventory's equip load max rises). Do the trees feel worth a point each, and are the capstones (Iron Answer: a parried foe staggers a second longer; Deadeye: every bolt passes one more foe) felt?
- [ ] Task 3 (respec): "Forget all perks" works only near the arrival's shrine and costs half a level's XP; away from it a notice says where.
- [ ] Task 3 (sets): wear the chain shirt and the iron shield: the tooltip shows "Set: Barrow-Guard 2/2" and the panel "active"; take one off and it goes. The Barrow-King's set needs three of the Warden's legendaries and the barrow greaves.
- [ ] Task 4 (level-up): the banner "LEVEL N", a chime and a gold flash with embers on you, and friends see the flash on your body. Is it too much or too little?
- [ ] Task 4 (graves look): is a grave stone easy to find where you fell, and does it read as yours?

## M56 Downed and revive

- [ ] Task 1 (down): with a friend within 40 m, lose all health: you slump to the ground instead of dying, the screen dims with "DOWN" and the seconds left (30 s), you can crawl slowly and do nothing else (no swing, roll, drink, bandage, chest or shrine). Alone you die as before. Is 30 s right, and is the crawl too slow or too fast?
- [ ] Task 1 (lift): your friend stands still beside you and holds E: a bar fills over 4 s while they kneel; letting go, a step or a hit on them starts it over. You stand with about a third of your health and 2 s in which hits pass. Is 4 s too long in a fight?
- [ ] Task 1 (danger): enemies leave a downed player alone and turn to the friend; the Warden's slam, sweep or bolts finish a downed player at once. If the last standing friend falls (or walks more than 40 m away), every downed player dies at once. Each lift in a row makes the next clock shorter (30, 24, 19 s ... never under 12 s), until a respawn or a rest at a shrine.
- [ ] Task 2 (friend's view): a downed friend has a red marker with "NAME down n s" over them, on the compass, the minimap and the map, and a low horn sounds once when they go down; the chat says "NAME is down", "NAME was lifted" or "NAME fell". Is the horn heard in a fight, and is it too grim or too loud?
- [ ] Task 2 (look): the downed lie slumped, propped on an arm, and crawl hunched (the rig has no crawl clip: does the slide look wrong?); the friend lifting kneels.
- [ ] Task 2 (bots, party fights): bot friends run to a downed player and lift them when no enemy is within 4 m (between blows). Does the Warden become too easy for a party now?

## M58 Gather and craft

- [ ] Task 1 (fell): wield the bronze axe and swing at a tree: each hit chips it, a young tree falls after a few hits, an old one needs the iron axe ("Too weak a tool" and a clang otherwise). The tree is gone for everyone, you can walk where it stood, and it is still gone after leaving and continuing the world. Does it come back after about half an hour to an hour, never on top of you?
- [ ] Task 1 (wrong tool): a sword on a tree, or an axe on a rock, says "Needs an axe" or "Needs a pickaxe" and does nothing. Rocks and boulders need a pickaxe, outcrops the iron pickaxe and give iron ore (and never grow back).
- [ ] Task 2 (feel): chips fly, a chop on wood and a crack on stone, a felled tree leans and falls over 1.6 s and sinks, a broken rock bursts; wood, stone and ore drop as loot with M23's arcs. Do the sounds and the fall feel right, and is the number of hits per tree right?
- [ ] Task 3 (stations): a workbench stands 10 m left of the arrival, a smithy (anvil, brazier with a fire) 10 m right. Are they easy to find (the ring stones hide them from the middle), and does the smithy crowd the arrival's shrine 4 m beyond it?
- [ ] Task 3 (craft): E at a station opens its panel: every recipe with its inputs, what is missing, and Make. Making takes the materials from the bag and puts the item in it ("Made X"); a full bag says "Bag full" and takes nothing. The wooden shield needs 8 wood, the iron pickaxe 4 wood and 4 iron scrap, iron scrap 2 ore at the smithy. Are the costs right for a first evening?
- [ ] Task 3 (sets): the Scrap-iron set (helm, chest, legs from the smithy) widens the parry window and resists slashes; the Bonehide set (hood, jerkin, leggings from hide and bone at the workbench) makes rolls cheaper and adds stamina. Wear three pieces: the tooltip says "Set: ... 3/3". Are the two sets worth making over the loot?

## M53 Throwables, bolt types and trinkets

Start with `--debug-belt` (a frost flask, a fire pot and a poison jar on hotbar keys 6, 7 and 8, fire bolts worn, a salve and an antidote in the bag) to try it at once.

- [ ] Task 1 (throw): a hotbar key on a pot throws it where the crosshair is, in an arc; it bursts on the first enemy or wall or on the ground. Is the arc readable, is 16 m/s with a small lift right, and is the 0.35 s wind-up too slow in a fight?
- [ ] Task 1 (burst): a fire pot (3 m) sets every enemy in it burning, a frost flask (3.5 m) freezes, a poison jar (3 m) poisons; you and your friends are never hurt. Is one pot per group worth a hotbar slot? Do the radii read from the flames and bursts?
- [ ] Task 1 (noise stone): thrown past a camp, the enemies who had not noticed you turn toward the noise ("?"), the alerted ones do not: does it open a backstab?
- [ ] Task 2 (bolts): fire, frost, barbed (bleed) and heavy bolts in the bolt slot: the hit numbers show the new types, burn, frost and bleed start after a few hits, heavy bolts make enemies flinch longer. Plain bolts are free, special ones run out one per shot (skill shots stay plain).
- [ ] Task 2 (cures): bandage ends bleeding (and heals), salve burning, warm draught frostbite, antidote poison; with nothing to cure the key does nothing and keeps the item.
- [ ] Task 2 (trinkets): Wind Charm (+25 stamina), Quick-Draught Charm (drinks 40% faster: does the drink pose keep up?), Riposte Ring (+50% on a parried foe), Ring of the Second Wind (at zero health you stand up once with 30% instead of going down; a rest or a respawn gives it back). Which is worth a slot?
- [ ] Task 3 (look and sound): the overhand throw pose, the pot spinning in flight, the shatter, the flames on the ground for a burn's length after a fire pot. Is anything too bright or too quiet?
- [ ] Task 3 (bots): bot friends with pots throw one at two or more enemies close together and cure a running status when they carry the cure.

## M59 Upgrades and runes

Start with `--debug-smith` (20 iron scrap, 10 wood, a Kaun and a Thurs rune in the bag, two sockets on the sword) to try it at once; `--debug-loot` for rolled gear.

- [ ] Task 1 (upgrade): E at the smithy lists the gear that can be raised with its level and the next level's cost. Upgrade takes the materials and the name shows "+1". The sword's hits grow 6% a level (watch the numbers on a dummy), a chest piece adds a fifth of its defense in armor per level, a shield blocks 2% more. Is a level worth its cost, and does +2 before the Warden (+4 after) feel like the right cap?
- [ ] Task 1 (runes): E at the workbench lists the gear with sockets: Set puts a rune in a free socket for free, Remove destroys it ("crumbles") unless a Rune Chisel is in the bag ("comes out whole"). A Kaun rune in a sword adds fire damage (fire numbers on hits), in armor fire resistance. Is a rune worth a socket, and is losing it on removal too harsh?
- [ ] Task 1 (sockets): loot and crafted gear roll 0 to 2 sockets by rarity (commons at most one, epics one or two, legendaries two). Do sockets come often enough to matter?
- [ ] Task 2 (salvage and reforge): Salvage at the smithy breaks a bag item into half its materials and the upgrades spent on it, plus rune dust per rune. After the Warden falls Reforge rerolls one attribute for 3 rune dust and 2 iron scrap. Is dust easy enough to come by (the dead drop it, barrow elites more), and are the two dust recipes (Thurs rune from dust and stone, Kaun rune from dust and ember) worth it?
- [ ] Task 2 (look and sound): the panels' rows (item name in its rarity color, cost against the bag, buttons greyed when it cannot be done), the anvil ring on an upgrade, the click and chime on a rune, the crack on a salvage; the tooltip shows the level, the sockets and what a rune does in weapons and in armor. Is anything hard to read or too loud?

## M60 Myrkfen

Kill the Warden first (or start a world with `--seed=1234 --spawn=-2500,803,1800` to stand on Myrkfen's arrival at once; the jotun's ring is at `--spawn=-2240.784,599.2321,2266.0`, a mixed camp near `--spawn=-1758.33,317.30,1791.08`).

- [ ] Task 1 (gate): behind the Barrowlands' arrival stands "To Myrkfen", sealed (no veil, "(sealed)") until the Warden falls; then it takes you to Myrkfen's arrival, where "To the Barrowlands" stands behind you. A downed player cannot be carried through. Is the gate easy to find?
- [ ] Task 1 (gravity): jumps float about three times as far (a sprint jump about 27 m). Is moving across the moor fun, or too floaty to fight in? Bolts fly flatter.
- [ ] Task 1 (water): the moor is shallow black water, never deeper than about a meter; wading slows you (down to 60% at 0.8 m). The arrival and the boss island stay dry. Does the slow read from the splashes, and is it too much?
- [ ] Task 1 (look): dead trees and young birches on the dry ground, reeds in the shallows and on the shore, denser fog, a green-grey palette. In one screenshot a large grey disc stood in the sky (seen from Myrkfen's arrival looking back): is it there in play (likely the other realm's far shell)? The F3 scatter count read 0.00 M there.
- [ ] Task 2 (drowned): melee dead in green-black skin with rotten blades; they leap at you from up to 11 m. Can you read the leap and roll it?
- [ ] Task 2 (bog wight): keeps 8 to 15 m away and spits a lobbed poison glob at where you stood (a mark shows where it lands): a green pool stays 5 s, slows you to half and poisons. Does the mark give you enough time?
- [ ] Task 2 (wisp): a pale floating light that comes close and bursts (360 degrees, 2.6 m, spirit and fire). It dies in the burst and gives no XP; killing it first at range does. Is the burst readable and roll-able?
- [ ] Task 3 (resin and bog iron): about half of the fen's grown dead trees have amber resin lumps (axe: wood and resin), rusty bog iron lumps lie in the shallow water (iron pickaxe: bog iron). Are they easy to spot?
- [ ] Task 3 (tier 2): once the Warden has fallen, the smithy makes the Fen-Iron set (bog iron and hide: health and poison resist) and the workbench the Resin-Hardened set (hide and resin: stamina regen and frost resist). Are the costs right?
- [ ] Task 3 (perks): every tree has two tier 2 perks that open at level 12 ("Opens at level 12" in the tooltip); the cap is 20 after the Warden. Worth the wait?
- [ ] Task 4 (jotun): a giant drowned body on the island. Close in it sweeps (200 degrees, 7 m) and churns the water around it into a slowing pool; farther out it hurls three rocks on long, high arcs that land where you stood and splash; below half health every third move is a wave that runs out along the ground from its feet: jump it. Is each move readable, is the wave's jump timing fair, and is 1100 health (plus half per extra player) right?
- [ ] Task 4 (flag): its fall says "The drowned jotun has fallen", sets `jotun_fallen` and raises the level cap to 30.

## M61 Jarnfell

Kill the jotun first (or start a world with `--seed=1234 --spawn=0,805,-2500` to stand on Jarnfell's arrival at once; the forge king's ring is at `--spawn=-413.54,645.68,-2728.70`, a mixed camp near `--spawn=-68.23,800.91,-2402.17`).

- [ ] Task 1 (gates): Myrkfen's arrival now has two gates side by side, "To the Barrowlands" 4 m left and "To Jarnfell" 4 m right, the second sealed until the jotun falls. Jarnfell's arrival has "To Myrkfen" behind you. Can you tell them apart?
- [ ] Task 1 (gravity): gravity is 18 (Barrowlands 9.8): jumps are short and low, rolls cost one and a half times the stamina, bolts drop fast. Heavy, or just tiring?
- [ ] Task 1 (slag): the low ground is glowing slag under a black crust (shallow, like Myrkfen's water: it slows like wading). Standing in it burns: 12 fire damage a second and burn buildup. The arrival and the boss ring stay dry. Does it read as "don't stand here" from far enough?
- [ ] Task 1 (look): black rock and ash, boulders on the slopes, a few burnt dead trees, no living ones, ash-grey cover; smoky sky. Too dark to fight in at night?
- [ ] Task 2 (iron brute): a big armored dead with a maul (220 health, slow smash and a 180 degree sweep). Armor takes three quarters off every hit except criticals (backstab, a broken foe) and parry ripostes: poise break it, then hit it. Do the plain hits feel like they do nothing (no own sound or number yet)?
- [ ] Task 2 (ash crawler): small fast skulls that come in packs of 4 to 6 (28 health, a bite with bleed). Does a pack feel like a swarm or like a nuisance?
- [ ] Task 2 (forge thrall): keeps 9 to 16 m away and lobs slag at where you stood: a 2 m pool that burns for 6 s (burn buildup). Is the lob mark readable on the dark ground?
- [ ] Task 3 (ore and coal): black ore veins and coal seams on the ground; they open only to the fen-iron pickaxe (tier 3, smithy, after the jotun: bog iron, resin, wood). Easy to spot?
- [ ] Task 3 (tier 3): after the jotun the smithy makes the Forgeplate set (black iron, coal, hide: fire resist and health) and the workbench the Ashcloak set (hide, coal, black iron: fire resist, cheaper rolls). Are the costs right?
- [ ] Task 3 (perks): every tree has two tier 3 perks that open at level 22; the cap is 30 after the jotun, 40 after the king.
- [ ] Task 4 (forge king): a big armored king with a hammer on the boss island (1400 health plus half per extra player, armor 0.6). Close in a two-hit hammer combo; at mid range a slam that pulls you in for 2.5 s, then a 360 degree 8 m burst that throws you out; below half health a flood of six slag lobs that leave burning pools around the ring. Can you get out of the pull before the burst? Are the pools too many?
- [ ] Task 4 (flag): its fall says "The forge king has fallen", sets `king_fallen` and raises the level cap to 40.
## M67 Base building

Any world. `--debug-build` (server, solo passes it on) gives wood, stone, hide and iron scrap at join. The `build_hall` scenario's bot lays a small hall 25 m ahead and 15 m right of the arrival.

- [ ] Task 1 (placing): B turns build mode on. LMB places the piece in hand for its cost (the prompt line shows the cost and what the bag holds), and Q takes down the piece under the crosshair for the whole cost back. Is 8 m of reach right? Is "Something is in the way" clear enough when a piece would cut into another one or into a player?
- [ ] Task 1 (snapping): a piece aimed within 1 m of another's edge, corner or middle snaps onto it and takes that piece's frame. The mouse wheel turns it in 22.5° steps on the ground and quarter turns on a snap. Do floors, walls, roofs and stairs go where you aim? Can you put stairs up to a raised floor? (A snap favours the piece's own foot, so stairs aimed at a floor's edge start there and run away from it.)
- [ ] Task 1 (round realm): a long hall stays in its first piece's frame, so its far end lifts off the curved ground (about 0.5 m over 30 m). Is that acceptable?
- [ ] Task 1 (doors and beds): E on a door opens and shuts it (an open door lets everything through, the sides too). E on a bed makes it yours ("You will wake here"). After a death you wake beside it, and also when you join this world again. It wins over the shrine you rested at. Taking it down sends you back to the shrines. Should the shrine you rested at last win instead?
- [ ] Task 1 (budget): a world holds 2000 pieces. Is that enough for a hall per player? Has anyone seen join hitches or frame drops near a large base? (Pieces come by 64 m cell as you walk, each one its own collision body.)
- [ ] Task 2 (build mode look): the ghost is the piece in see-through green or red. G held is the piece wheel (17 pieces: timber floor, wall, half wall, roof, door, stairs, beam, fence, torch; stone floor, wall, half wall, stairs; workbench, forge, chest, bed). Is the wheel readable at 17 segments? Do the timber and stone pieces read as Viking work in the realm's palette?
- [ ] Task 2 (sound and dust): two hammer knocks and wood chips when a piece is placed, a crack and stone dust when one comes down. Too loud, too quiet?
- [ ] Task 3 (stations): a built workbench or forge is a station like the arrival's (E opens its panel; upgrades work at the same level as the arrival's). The forge glows and throws embers. The chest piece stands but stores nothing yet (M68).
## M73 Play-test fixes

- [ ] Task 2 (crossbow reload): after a shot the crossbow reloads for about 1.4 s (0.3 s recover and 1.1 s reload; the bow only the 0.3 s). The crosshair ring empties, dim, while it reloads. Does the crossbow still feel worth carrying next to the bow? Is 1.1 s right?
- [ ] Task 2 (tap): a click shorter than 0.2 s (bow 0.15 s) lets the shot down instead of firing a weak bolt, and costs nothing. Does a quick shot still come out when you mean one?
- [ ] Task 2 (a shot enemy fights back): shoot a camp from 30 to 40 m. The enemy you hit and its mates within about 14 m come for you for 5 s after each hit, then go back to their posts if you stopped shooting. Do they come far enough? Does a camp across the way join when it should not?
- [ ] Task 2 (`--debug-gates`, server, solo passes it on): every realm gate is open from the start, on a client too, so the Myrkfen and Jarnfell gates can be walked through without the bosses. The world save then counts every boss as fallen: use a throwaway `--world`.
- [ ] Task 4 (rest): resting at a shrine (and the "rest" emote) sits on the ground (UAL's chair sit with the body lowered 0.45 m). Do the legs sink into the ground or float on slopes? Is kneeling (the "kneel" emote) the better rest?
- [ ] Task 4 (hail): the "hail" emote raises a hand (the start of the simple spell) instead of leaning on a rail that is not there. Does it read as a greeting?
- [ ] Task 4 (wading): in water over 0.2 m deep you walk (the walk clip at its own pace) instead of a slow jog, with a splash about every 0.9 m. Does the walk keep up with the ground speed? Too many splashes?
- [ ] Task 4 (no deep water): the Barrowlands' tarns are at most 1 m deep now, like Myrkfen and Jarnfell; nowhere do you walk on a lake bottom under water. Do the tarns still look like water (the tarn at `--seed=1234 --spawn=2430,993,1825.5`)? Old worlds forget their felled trees and stones once (`Scatter.VERSION` 2); camps that stood in a tarn are gone (the others keep their place). Under some seeds the boss site moved, and where the arrival lay low (seed 99) the water line rose from -11.5 m to -7 m, so more of that world is shallow water.
- [ ] Task 1 (stations): open a station (E at the workbench) and click or move the mouse: the cursor stays, the camera does not turn behind the panel. Same with K (character) and the piece wheel (G in build mode). Closing returns the mouse to the game. (A headless test cannot capture the mouse, so only a person can check this.)
- [ ] Task 1 (crosshair): with the sword a 2 px dot sits at the screen center (Settings: "Crosshair dot"); the crossbow keeps its ticks and ring. Is the dot visible on bright snow and dark rock? Do pings and the build ghost land where it points?
- [ ] Task 1 (hints): the key hints are one binding per line, bottom right, and "Key hints" in Settings hides them. Too long a column at 1080p?
- [ ] Task 1 (grave): the grave has no on-screen marker now; the compass shows "your grave  N m" in bone color. Enough to find it?
- [ ] Task 1 (pings): a ping starts at your head and follows the crosshair: a trunk between camera and you no longer takes it, an enemy behind scenery is pinged as an enemy, loot within 1.5 m of the aim line pings as loot.
- [ ] Task 3 (wind): the wind loop is eight decibels lower (-26 dB, a gale adds only 4) and a gale plays that one wind layer, no second loop on top. Quiet enough to talk over? Does a gale still sound like one (`--weather=gale,1`)?
- [ ] Task 3 (volume sliders): Settings has Effects, Ambience and UI sliders under Volume, saved with the master. Does each move only its own sounds (footsteps and hits, wind and rain, clicks)?
- [ ] Task 3 (shadows): the sun's shadows creep along the ground with no tick every few seconds (`--time=8`, watch a pillar's shadow for a minute). Any shimmer or crawling edges on the shadow rims, on Low and High?
- [ ] Task 3 (particles): motes, leaves (in a gale) and dawn mist spread over 70 m boxes that slide in 16 m cells, half as many and fainter. Do they read as air in the woods and no longer as a bubble around you? Any pop when the box jumps a cell? Rain follows the graphics preset (denser on High and Ultra, thinner on Low).
- [ ] Task 3 (map): the first M press shows camps at once; Barrowlands camps appear a second or so after joining the world (a worker finds them), Myrkfen's and Jarnfell's when you arrive. No frame spike on the first open.
- [ ] Task 5 (stations): a gold "Workbench 12 m" / "Smithy 12 m" label hangs over each station from 15 m (and over built ones), and the compass, minimap (gold square) and map (gold square, named) point at them from further. The E prompt still shows within 3 m. Does a new player find the workbench without being told? Too much clutter on the compass with a base of several stations (built ones show within 120 m)?
- [ ] Task 5 (hints): the key hints have two new lines, "E at a workbench or smithy: craft" and "Axe on trees, pickaxe on stone and ore (hit them)".
- [ ] Task 5 (locked recipes): at a station a recipe whose boss has not fallen shows "Needs: the Warden slain" (or the drowned jotun) in place of its materials, greyed. Is it still clear what such a recipe costs, or should the materials stay beside the reason?
- [ ] Task 5 (material tooltips): hover wood, stone, iron ore, resin, bog iron, black iron or coal in the bag: the last line names the source ("From trees and resin trees, with an axe", "From outcrops, with a pickaxe (tier 2)"). Do the names match what you saw (trees are all "trees", not pine or oak)? Which tool tier is which item is not named.

## M74 Jump slam and sheathe

- [ ] Task 1 (dive): an attack in the air ends the rise and dives (`Tuning.slam_push` 9 m/s down in the Barrowlands, faster under Myrkfen's weak pull, slower on Jarnfell). Does it feel like a slam and not a fall? Does Myrkfen still float, or now drop too hard?
- [ ] Task 1 (landing): the blow lands with the feet: nothing is hit in the air, enemies on the ground circle a little ahead of the landing spot (sword 2 m wide, 0.8 m ahead; greatsword 2.8 m) are hit and knocked outward. Does it hit what you expect? Too wide or too small for any weapon?
- [ ] Task 1 (look): the overhead clip raises the weapon over the windup, holds it through the fall and swings down after the landing (`Sword_Regular_B` to `PlayerView.SLAM_RAISE` 0.1 of the clip). Is the held pose high enough, does the blow read as hitting on the landing?
- [ ] Task 1 (feedback): every landing, hit or miss, throws dust on the circle, plays a swoosh and a thud and shakes your camera a little (others see the dust and hear it). Too much on a miss?
- [ ] Task 1 (ledge): a jump attack off a ledge or a high fall strikes after 1.5 s in the air (`Tuning.slam_air_time`) and recovers in the air. Does that ever happen where it should not?
- [ ] Task 1 (recovery): a roll cancels the landing recovery at once now (before, only after the swing's active window). Too strong?
- [ ] Task 2 (sheathe key): H puts the weapons away and draws them again (Controls `sheathe`). One-handed weapons hang at the hip (sword, axe, mace, seax pair), the shield, two-handed weapons, the spear, the bow and the crossbow on the back. Do they sit right on every body (four bodies, run and crouch)? Does a weapon cut through the back or the cape of a tall body? Is anything hanging in the wrong hand (the sword at the left hip for a right hand draw)?
- [ ] Task 2 (draw): any attack, block, aim, skill, throw or roll draws at once, and the weapons stay in hand afterwards until H. Another player sees the same, within the same frame of the swing. Is a draw that skips the hand (the weapon jumps from hip to fist) too abrupt? (A draw clip was left out: look only.)
- [ ] Task 2 (emotes): "wait", "rest", "kneel" and "dance" put the weapons away while they play and draw them when you move; "hail", "yes", "no" and "point" keep them in hand. Sit at a shrine (rest) and look at the hips and back.
- [ ] Task 2 (sync): a friend joining while you stand sheathed sees you sheathed. Pressing H twice in a second is limited (two changes per second).
- [ ] Task 2 (sound): a short click on sheathing and a blade sound on drawing (the existing `load` and `draw_sword` sounds, quiet). Too loud next to footsteps? Fine on a join, when everyone's sheathed state arrives at once?

## M75 Places to find

- [ ] Task 2 (looks): ruin walls (laid stone courses, broken tops, blocks fallen beside) and watchtowers (a tapering shaft with a ledge, a doorway, arrow slits, a broken top) read as built stone next to the standing stones and outcrops, not as boxes; the watchtower is solid and cannot be climbed. Cold fires (a ring of stones, ash, two charred logs) lie at the abandoned camps beside their barrels, crates and cauldron.
- [ ] Task 2 (chests): a lone chest stands alone in the open and opens at once; a ruin's chest stands in the middle of its walls, shut ("The guards still stand") while the ruin's camp lives. The loot is a notch above a kill's and below an elite's chest (tables `chest_lone`, `chest_ruin`). An opened chest stays opened after a save and reload.
- [ ] Task 2 (camps): some ruins (60 %) and towers (70 %) hold a camp of 3 to 5 that rises when you come within 90 m and is never inside a wall. Does a place camp plus a drawn camp nearby ever feel like too many at once (the pool holds 19)?
- [ ] Task 2 (found places): walking within 20 m of a place's edge marks it found; found places show on the map and minimap as an icon (broken wall, tent, tower, chest) in light stone, unfound ones do not show at all. A friend who joins later sees the ones already found; a reload of the world keeps them.
- [ ] Task 3 (density): camps stand about twice as close as before (Barrowlands 364 camps under seed 1234, was 177; roamers 146, was 75). Is a walk between places now a few minutes of travel with something to meet, or too crowded? With friends spread out, camps that do not fit in the pool of 19 wait: does a camp ever seem missing where the map shows one?
- [ ] Task 3 (paths): camps gather along the lines between places to find (about half of them within 100 m of such a line). Walking from one ruin or tower to the next, do you meet more camps than off the lines?
- [ ] Task 3 (arrival): camps still keep 120 m from the arrival, a lone roamer may stand 60 m away. Does arriving stay calm enough, or does a roamer walk into the stations and gates?

## M76 Wildlife

- [ ] Task 2 (herds): walking the Barrowlands, how often do you meet deer, hares or boars (115 herds, 338 animals under seed 1234; Myrkfen 40 elk herds, Jarnfell 45 ash goat herds)? Too many, too few, too close to the arrival (none within 70 m)? Do they wake before you see them (herds wake within 140 m of a player)?
- [ ] Task 2 (behavior): they wander, graze and idle near their herd's place and run when you come close (deer 30 m, hare 14 m, boar 18 m, elk 35 m, goat 25 m; crouched at half). Does fleeing look right, and do they calm down and stop at a sensible distance? Do they get stuck on trees, rocks, ruins or built walls, or walk into tarns (they should turn away; elk wade)?
- [ ] Task 2 (hunting): hit one with a melee swing: the whole herd runs, the struck one faster. Shoot one with the crossbow or bow: the bolt flies on through it (the hit only counts on the server). Kill one: raw meat and hide fall where it lies. Health: hare 10, goat 45, deer 50, boar 80, elk 120. Is the hit visible enough (task 3 added a flinch and a cry)?
- [ ] Task 2 (sync): with a friend, both see the same animals in the same places; movement looks smooth (positions come 5 times a second and are eased). A herd you hunted out stays smaller after a restart of the world until its time has passed (10 to 20 minutes of world time).
- [ ] Task 3 (view): a hit animal jerks back and cries (`animal_hit`); a killed one cries (`animal_death`), falls onto its side in half a second, lies for about 2.5 s and then burns away. The feet stand on the ground on slopes and on rock (the client puts them on its own terrain when the server's point is within 0.6 m of it).
- [ ] Task 3 (clips): the walk and run clips follow the real speed (a hurt animal's run is faster, a calm walk slower), without sliding feet. Grazing deer and elk now put their muzzle to the grass (the Graze clip bends the fore legs); does it look like grazing, not kneeling?
- [ ] Task 3 (sounds): each kind has its own call (deer bark, hare squeak when it bolts, boar grunt, elk bugle, goat bleat), made now and then while calm and when it starts to run; hooves on the run (grass step, quiet). Too loud, too rare, or do they sound like something else than animals?
- [ ] Task 3 (birds): small flocks (one to three) sit in trees near you (about one tree in 14, at most 8 flocks) and take off, flapping and climbing away from you, when you come within 14 m; that tree stays empty for 3 minutes. Do they read as birds at the distance you see them? Are there too many or too few? Do they sit on the crown, not inside the trunk or high in the air, for young, grown and old trees? No bird call yet (only a wing sound as they lift).
