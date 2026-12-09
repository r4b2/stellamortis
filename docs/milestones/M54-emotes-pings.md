# M54 Emotes, pings and map pins

Status: Planned (detailed to file level 2026-12-09, after M46).

## Goal

Players can talk without words: hail, point, dance, rest, kneel, nod, shake the head or wait on an emote wheel; ping a spot or an enemy so the party sees a marker; put pins on the map that everyone in the world shares, or keep a personal set.

## Depends on

M33 and M43 (map, minimap, compass). Independent of the combat milestones (M47 to M53 run beside it): nothing here touches `SimPlayer`'s state machine, `PlayerControls` or rolled back state.

## Design

- Nothing here is rolled back (`docs/milestones/README.md`: things that are not combat stay out of rollback). The client asks by reliable RPC, the server decides and tells every player, and a late joiner gets what still stands when it joins. No input bit, no new input property, no new field in `SimPlayer.STATE`, so no load test is needed; `Net.PROTOCOL_VERSION` rises with every task that adds RPCs.
- One server node, `Party` (`net/party.gd`), owns every party message: emotes, pings, pins, and from M55 chat lines. It keeps the peers that joined, a rate limiter per peer and kind, the text cleaner, and sends the join snapshot. M55 adds its RPCs to the same node and reuses `Party.clean_text`, `Party.Limiter` and `Party.relay`.
- Emotes: hold G for a wheel of eight; release over one to play it. The server accepts it only while the player stands idle on the ground (`SimPlayer.Action.NONE`, `grounded`, ground speed under `Party.STILL_SPEED` 0.4 m/s, alive) and tells everyone; every view cancels the emote itself as soon as the player it shows moves, jumps or acts (the same test on state that every peer already has), and the server forgets it on the same test. Looping emotes (point, dance, rest, kneel, wait) are sent to late joiners; one-shots are not.
  - UAL has no wave, cheer or bow clip (the brief's first list): the eight are the clips that exist in `UAL1.glb`/`UAL2.glb`, checked 2026-12-09: hail `Idle_Rail_Call`, point `Spell_Simple_Idle` (held), dance `Dance`, rest `Crouch_Idle` (UAL's `Sitting_Idle` sits on a chair and floats without one; task 1 found it), kneel `Fixing_Kneeling`, yes `Yes`, no `Idle_No`, wait `Idle_FoldArms`. Spare clips if one reads wrong in a screenshot: `Idle_Talking`, `Consume`.
  - The brief's "sitting regains stamina a little faster" is dropped: stamina is rolled back (`SimPlayer.stamina`), so a sitting bonus would need a rolled back flag in `SimPlayer.STATE` while M47 rewrites that state machine, and standing still already refills 100 stamina in about 3 s (`stamina_regen` 35/s after 0.8 s), so the bonus would not be felt. Resting buffs belong to M52 (shrines) and M68 (comfort); noted in `docs/PLAN.md` §8.
- Pings: the middle mouse button (unbound since M10) puts a marker where the camera looks. The client casts the ray (world and enemy layers, `Party.PING_REACH` 250 m) and picks the kind: `ENEMY` on an enemy (the marker follows it), `LOOT` within 1.5 m of a drop or chest (`ObjectsView.spots()`), `HELP` when the pinger is dead (at its own body; bots do this on death, task 3), else `LOOK`. The server checks the rate (3 per 5 s per peer), the kind and that the spot is within reach of the player, and relays it to everyone. Shown for `PING_SECONDS` 8 s in the world (a screen marker with name, kind and distance), on the compass, the minimap and the map, with a sound. Pings are not sent to late joiners.
- Map pins: a left click on the open map places a pin there and opens a small editor (icon, label of at most `Party.LABEL_MAX` 24 characters, shared or personal); the map stays open while the editor is, and the game reads no movement input meanwhile. A right click on a pin removes it. Shared pins go through the server (rate 1 per s per peer, at most `Party.PINS_MAX` 100 per world), are saved in the world file and sent to late joiners; anyone can remove a shared pin (friends only, like the rest of the game). Personal pins stay on the client, in the character file keyed by the world seed (a character travels between worlds; a pin means nothing in another one). Pins show on the map, the minimap and the compass, not in the world.
- Other players: the map writes their names next to their dots (today only on hover), and a player out of view is an arrow at the screen edge with the name and distance (the `Label3D` over their head stays for players in view).
- Keys (`Controls.KEYS`/`MOUSE`): `emote_wheel` G, `ping` the middle mouse button. M48's skill key and M66's power key must pick others. There is no key rebinding in the game (the brief's "settings for keys" contradicts the code: keys are one list in `Controls`); a rebinding panel would serve M48, M54 and M66 alike and is noted in §8, not built here.

## Tasks

Where things live today (read before task 1): RPCs are methods of `Net` (`net/net.gd`) with a signal each; the server side is wired in `GameServer.start` and `_on_hello` (`net/game_server.gd`; `_heard` is the dict of peers that finished joining; `_tell_others` sends a notice to the others; `Looting`, `Graves`, `Inventories` are server nodes it creates and hands `net` and `world`); the client side in `GameClient._ready` (`client/game_client.gd`). `Net.ping`/`pong` already exist (the latency check): the ping RPCs here are called `mark`/`marked`. `GameClient.input_scope(captured, map_open, other_open)` decides what `_read_controls` reads (the map is held with M and lets the player walk); `_unhandled_input` routes keys. Views: `World.player(peer_id)` is the `SimPlayer`, its `PlayerView` is the child `View` (`World._spawn_player` adds it); `PlayerView._pose` matches on `player.action` and falls to `_locomotion`, which loops `Sword_Idle`/`Pistol_Idle` under 0.4 m/s; `CharacterModel.loop`/`play_timed` play clips. `Compass.markers(realm, seed, boss_fallen)` (the M43 note says pings add entries there), `Minimap._draw`, `MapPanel._draw_players` (names only in `_hits` for hover). Saves: `WorldSave.capture(world, objects, world_seconds)`/`read` (`sim/world_save.gd`) and `CharacterSave.make`/`write`/`read` (`client/character_save.gd`; client-only fields like `junk` and `known` live in `Settings` and are written with every `write`). `EventLog.emit_now(kind, fields)` writes server events.

### 1. Emotes (Sonnet)

Files:

- New `scripts/net/party.gd` (`Party`, a `Node` under `GameServer`, server only): `net: Net`, `world: World`; `join(peer_id)` (sends the looping emotes standing now with `Net.emoted`), `leave(peer_id)`; `relay(method: StringName, args: Array)` calls `net.rpc_id(id, method, ...)` for every joined peer; `class Limiter` (`allow(key, now_ms) -> bool`: at most `count` per `window_ms`, per key `"peer:kind"`; tested); `const EMOTES` (array of `[title, clip, loop]`, index 0 is "none"); `static func holds(action: int, grounded: bool, ground_speed: float) -> bool` (the one test for "idle on the ground"; views use it too); `want_emote(peer_id, emote)`: checks the id, `holds` on the player's state and the limiter (2 per s), stores it, `relay(&"emoted", [peer_id, emote])`; `_physics_process` at 10 Hz forgets emotes whose player no longer `holds`.
- `scripts/net/net.gd`: `emote(id)` (`any_peer`, reliable) with `emote_requested(peer_id, id)`; `emoted(peer_id, id)` (`authority`, reliable) with `emoted_received`. `PROTOCOL_VERSION` +1.
- `scripts/net/game_server.gd`: make `_party` beside `_looting`; `net.emote_requested` -> `_party.want_emote` (only `_heard` peers); `_party.join(id)` after `objects_snapshot` in `_on_hello`, `_party.leave(id)` in `_on_peer_disconnected`.
- New `scripts/client/emote_wheel.gd` (`EmoteWheel`, a `Control` on the HUD layer): eight segments with the titles, the one under the mouse lit; `static func pick(offset: Vector2, dead_zone: float) -> int` (segment by angle, 0 at the top going clockwise, -1 inside the dead zone; tested); `open()` shows it and warps the mouse to its center, `close() -> int` hides it and returns the pick.
- `scripts/client/controls.gd`: `emote_wheel` G.
- `scripts/client/game_client.gd`: G pressed opens the wheel (mouse free), released closes it and sends `net.emote.rpc_id(1, pick + 1)` when a segment was picked, then grabs the mouse again; the wheel counts as `other_open` in `input_scope` (no walking while choosing: the emote would cancel at once); `net.emoted_received` sets `PlayerView.emote` of that player.
- `scripts/client/player_view.gd`: `emote` (index into `Party.EMOTES`) and the seconds since it began; in `_locomotion`'s idle branch it plays the emote instead of the idle clip (one-shots with `play_timed`, loops with `loop`); it clears `emote` as soon as `Party.holds` is false for the player it shows.
- `scripts/boot/main.gd`: `--emote=NAME` (screenshots: the own player sends that emote once it stands; `--emote=wheel` opens the wheel instead).

Tests: new `tests/emote_test.gd`: `EmoteWheel.pick` for each segment and the dead zone; `Party.holds` for each action, airborne and walking; `Party.want_emote` on a player standing on `FlatGround` (accepted), while attacking (refused), with an id out of range (refused), twice within the limit window (second refused); an accepted rest is forgotten once the player walks; `join` sends loops only; every clip of `Party.EMOTES` exists in the UAL libraries (`CharacterModel`'s, skipped headless if they do not load).

Screenshots: each emote from the front (`--seed=1234 --emote=NAME --look=180,-6 --delay=8 --screenshot=PATH`), the wheel (`--emote=wheel`).

Done when: checks green, the screenshots show each clip reads as what its title says (swap in a spare clip when not), play-test items written (does the wheel feel quick, do emotes cancel cleanly when walking off).

### 2. Pings and pins (Sonnet)

Files:

- `scripts/net/party.gd`: `enum Mark { LOOK, ENEMY, LOOT, HELP }`, `enum PinIcon { MARK, CAMP, LOOT, DANGER, HOME }` (check neither shadows a native class); `want_mark(peer_id, kind, at: Vector3, enemy: int)`: kind in range, `at` finite and within `PING_REACH` of the player, `enemy` -1 or a valid index, limiter 3 per 5 s; relays `marked(peer_id, kind, at, enemy)` and writes `EventLog.emit_now("ping", ...)`; `pins: Dictionary` (id -> `{at, icon, label, by}`), `want_pin(peer_id, at, icon, label)` (limiter 1 per s, `PINS_MAX`, icon in range, label through `clean_text`) relays `pin_added`; `drop_pin(peer_id, id)` relays `pin_removed`; `join` also sends every pin; `static func clean_text(text: String, max_length: int) -> String` (strips control characters, `\n` and `\t` included, and edges; cuts to `max_length`; M55 reuses it); `pins_to_list()`, `static func pins_from(saved: Variant) -> Dictionary` (reads with clamping, drops what is not a pin).
- `scripts/net/net.gd`: `mark(kind, at, enemy)`, `marked(peer_id, kind, at, enemy)`, `pin_add(at, icon, label)`, `pin_remove(id)`, `pin_added(id, data)`, `pin_removed(id)`, each with its signal. `PROTOCOL_VERSION` +1.
- `scripts/net/game_server.gd`: wire the requests to `_party` (`_heard` peers only); `save_world` passes `_party.pins_to_list()`; `start` restores `_party.pins = Party.pins_from(saved.get("pins"))`.
- `scripts/sim/world_save.gd`: `capture(world, objects, world_seconds, pins := [])` writes `"pins"`; no `VERSION` change (an old file reads with no pins; an older game reading a new file ignores the key).
- `scripts/client/character_save.gd`: `make`/`write` take `pins` (world seed as a string -> list of pins, the same dicts as shared pins), `read` cleans them (`pins_of`); no `VERSION` change, for the same reason. `scripts/client/settings.gd`: `static var pins := {}` beside `junk` and `known`; `GameClient._say_hello` loads it, every `CharacterSave.write` call passes it.
- New `scripts/client/marks.gd` (`Marks`, `RefCounted`, client only): the pings heard (with expiry; an `ENEMY` ping follows its enemy node), the shared pins and the personal pins of this world; `entries(realm) -> Array` in `Compass.markers`' form `[direction, color, label]`, `pins_in(realm)`, `pings_in(realm)`, `draw_icon`/`draw_diamond` shared by the map, minimap and screen markers. Pins in memory are `Party.pin_of` dicts (`at` a `Vector3`), in files `Party.pin_to_save` (`at` an array). Colors by kind (`LOOK` parchment, `ENEMY` the hit red of the HUD, `LOOT` gold, `HELP` white) and by icon; one color per meaning (README theme rule).
- `scripts/client/compass.gd`: `marks: Marks`; `_draw` adds `marks.entries(realm)` to `markers(...)`. `scripts/client/minimap.gd`: draws pings and pins (pins as their icon, stuck to the rim like the rest). `scripts/client/map_panel.gd`: draws pins with their icon and label and the pings; left click opens `PinEditor` at the clicked direction (`unproject`), right click on a pin within `HOVER_RADIUS` removes it; the panel only emits `pin_wanted(at, icon, label, shared)`, `pin_dropped(shared, key)` and `editor_closed`, and `GameClient` sends (`net.pin_add`/`pin_remove`) or saves (`Settings.pins` and a character write); `editing` while the editor is open.
- New `scripts/client/pin_editor.gd` (`PinEditor`, a `PanelContainer` in `Menus.theme()`): icon buttons, a `LineEdit` (`max_length` `Party.LABEL_MAX`), a "Shared" check box (on by default), Place and Cancel; Enter places, Esc cancels; signal `placed(icon, label, shared)`.
- New `scripts/client/world_markers.gd` (`WorldMarkers`, a `Control` on the HUD): each ping as a diamond in its color where it is on screen (clamped to the edge with an arrow when off screen or behind the camera, `Camera3D.is_position_behind`/`unproject_position`), with "name: kind, N m"; `static func edge_point(screen_pos, behind, rect) -> Vector2` (tested).
- `scripts/client/game_client.gd`: `ping` key -> the ray (`PhysicsRayQueryParameters3D` from the camera along its forward, mask `SimPlayer.LAYER_WORLD | SimPlayer.LAYER_ENEMIES`, 250 m), the kind as in Design, `net.mark.rpc_id(1, ...)`; `net.marked_received` -> `_marks.add_ping`, a sound; pin RPCs -> `_marks`; the map stays open while `_map.editing` (M released does not close it) and `editing` counts as `other_open` in `input_scope` (typing W must not walk; the `LineEdit` keeps the keys from `_unhandled_input`).
- `scripts/client/sounds.gd` and `tools/make_sounds.py`: a short horn or bell `ping` sound (synth, recorded under the synth row of `docs/RESOURCES.md`), played by `Sounds.ui`.
- `scripts/boot/main.gd`: `--debug-marks` (server: three shared pins around the spawn and a `LOOK` ping at the dummies every 6 s, for screenshots; solo passes it on).

Tests: new `tests/party_test.gd`: `Limiter` (3 in 5 s pass, the 4th fails, passes again after the window, keys apart); `clean_text` (control characters, newlines, length, empty); `want_mark` refuses out of reach, out of range kinds and bad enemy indices; `want_pin` caps at `PINS_MAX` and cleans the label; `pins_from` with junk input; `tests/save_test.gd`: world file round trip with pins, a file without pins, a character file with personal pins keyed by seed; `WorldMarkers.edge_point` in front, behind and off each edge; `tests/compass_test.gd`: `markers` with extra entries.

Screenshots: a ping on an enemy and one on the ground (`--seed=1234 --debug-marks --delay=10`), the map with pins and the editor open (`--map --debug-marks`), the compass and minimap with both.

Done when: checks green, screenshots, play-test items (is a ping seen in a fight, does the sound cut through, can a pin be placed and named without walking off).

### 3. Players on screen, bots and close (Sonnet)

Files:

- `scripts/client/map_panel.gd`: other players' names beside their dots. `scripts/client/world_markers.gd`: players not in view as an arrow at the screen edge with name and distance (`World.players`, skipping the own player and those in view).
- `scripts/client/settings.gd`, `scripts/client/settings_panel.gd`: `Settings.marks` (show pings and player names on screen, on by default) beside `minimap`.
- `scripts/client/game_client.gd` (bots): a bot sends a `HELP` ping where it died, once per death (`me.respawns` tells deaths apart); the server's event log has it (`ping`), and `tools/playtest.py` counts pings by kind in the report.
- `README.md` controls (G emotes, middle mouse ping, click on the map pins), `docs/PLAYTEST.md` M54 items, `docs/PLAN.md` §6 status and §8 open items, `CLAUDE.md` "Where we are", `VERSION` minor +1, and the M55 brief detailed to file level (it reuses `Party`, `clean_text`, `Limiter`, `relay`, the join snapshot and the `other_open` input rule of the pin editor).

Tests: `tests/party_test.gd` adds the edge markers for players; the network test (`tools/run_network_test.py`) still passes (bots now send a ping on death).

Screenshots: two players, one out of view (`--server` with a headless `--bot` and a windowed `--connect` client, as `tools/run_network_test.py` starts them).

Done when: checks green, the milestone closes as `docs/milestones/README.md` says.

## Out of scope

Voice chat. Emotes with gameplay effects (the sitting stamina bonus is dropped, see Design). Key rebinding. Pins in the 3D world. Parties smaller than the world (everyone in a world is the party).

## Pitfalls

- `Net.ping` is the latency check: the ping RPCs are `mark`/`marked`, never a second `ping`.
- An emote must never reach rolled back state or the action machine: M47 to M49 rewrite `SimPlayer` in parallel. Views cancel by reading state, the server forgets by the same `Party.holds`.
- Pin labels and (in M55) chat are player text shown to others: `clean_text` on the server before storing or relaying, drawn with `draw_string` or a plain `Label`, never a `RichTextLabel` with BBCode.
- The map is held with M: the pin editor must keep it open and take the keyboard, and typing must not walk (`input_scope`), the M55 pitfall in small.
- A late joiner gets loops and pins (`Party.join`), not one-shot emotes or pings: they would replay stale.
- UAL clips are named in `Party.EMOTES`: a test checks each exists, so a renamed clip fails in checks, not in play.
