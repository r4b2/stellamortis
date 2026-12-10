# M55 Text chat

Status: Built (2026-12-10, v0.40.0), play-test pending.

## Goal

A chat box for the party, with emoji. Enter opens it, messages fade after a while, and the log scrolls back.

## Depends on

M54 (shares the party message RPC path: the server node `Party` in `net/party.gd` with `relay`, `Limiter`, `clean_text` and the join snapshot; chat adds its RPCs there). Independent of combat.

## Design

- A reliable RPC through the server: sender, text (limited length, control characters stripped), time. The server relays to everyone in the world and keeps the last messages for late joiners.
- Emoji: typed as `:name:` with a small picker; drawn from one open emoji font (Noto Emoji, SIL OFL: record it in `docs/RESOURCES.md`) so they look the same on every platform.
- System lines in the same box: joined, left, died (and to what), boss fallen, shrine lit.
- While the box is open the game takes no movement input; Esc closes it.
- Settings: chat on or off, fade time (5 to 60 s) and text size (14 to 22).

## Tasks

Where things live (M54 built them; read before task 1): `Party` (`net/party.gd`, a server node under `GameServer`) owns every party message: `join(peer_id)` sends the join snapshot (looping emotes, shared pins), `leave`, `relay(method, args)` calls `net.rpc_id` for every joined peer and emits `relayed` (tests listen to it instead of a network), `Limiter.allow(key, count, window_ms, now_ms)` per `"peer:kind"`, `static clean_text(text, max_length)` (drops control characters, strips, cuts), `_physics_process` at 10 Hz. `GameServer` wires each `Net` request signal to `_party` for `_heard` peers only and passes `_names[id]` where a name is needed (see `pin_add`). `Net` (`net/net.gd`): one method and one signal per RPC, `PROTOCOL_VERSION` +1 per task that adds RPCs. Client: `GameClient.input_scope(captured, map_open, other_open)`; `other_open` (pause, inventory, emote wheel, the map's pin editor) means no movement input, and the pin editor (`client/pin_editor.gd`) is the pattern for a text field that takes the keyboard: a `LineEdit` with focus, `_input` catches Esc, and the map's `editor_closed` signal hands the mouse back. `Hud.notice(text)` is today's one-line notice (joins, leaves, "Bag full"); `GameServer._tell_others` and `Looting.notice` send it with `Net.notice`.

### 1. Chat (Sonnet)

Built 2026-12-10. As built: `ChatBox.bind(net)` wires `sent`/`said_received` (keeps `game_client.gd` under the 1000 line lint limit); `Settings.chat`, `chat_fade` and `chat_size` came with this task; the box's line input is `_field` (a `_input` variable would shadow the callback).

Files:

- `scripts/net/party.gd`: `const CHAT_MAX := 200` (characters), `CHAT_KEEP := 30` (lines a late joiner gets), rate 4 per 5 s per peer; `var lines: Array[Dictionary]` (`{who, text, at_ms}`, at most `CHAT_KEEP`); `want_say(peer_id, who, text, now_ms) -> bool` (joined, `clean_text(text, CHAT_MAX)` not empty, limiter) relays `said` [`who`, text] and logs `EventLog.emit_now("say", {peer, length})` (not the text); `join` also sends the kept lines with `said`.
- `scripts/net/net.gd`: `say(text: String)` (`any_peer`, reliable) with `say_requested(peer_id, text)`; `said(who: String, text: String)` (`authority`, reliable) with `said_received`. `PROTOCOL_VERSION` +1.
- `scripts/net/game_server.gd`: `net.say_requested` -> `_party.want_say(id, _names[id], text, Time.get_ticks_msec())` for `_heard` peers.
- New `scripts/client/chat_box.gd` (`ChatBox`, a `Control` on the HUD, bottom left above the bars): a `VBoxContainer` of plain `Label`s (never a `RichTextLabel`: player text is untrusted), the newest at the bottom, each fading after `Settings.chat_fade` seconds; `open()` shows a `LineEdit` (max `Party.CHAT_MAX`) with focus and every kept line unfaded, with a `ScrollContainer` to scroll back; Enter sends and closes, Esc closes (handled in `_input` and marked handled, like `PinEditor`); signals `sent(text)`, `closed`; `add(who, text)`, `add_system(text)` (other color, no name).
- `scripts/client/controls.gd`: `chat` Enter (`KEY_ENTER`, `KEY_KP_ENTER`).
- `scripts/client/hud.gd`: `chat_box: ChatBox`; the controls hint gets "Enter chat".
- `scripts/client/game_client.gd`: Enter (mouse captured, nothing else open, alive or dead) opens the chat box and frees the mouse; `chat_box.sent` -> `net.say.rpc_id(1, text)`; `closed` grabs the mouse again; `net.said_received` -> `chat_box.add`; `_hud.chat_box.typing` joins `other_open` in `input_scope`; `Net.notice` stays the short notice (bag full, grave locked).
- Tests: `tests/party_test.gd` (length cut, control characters, empty text refused, rate, a late joiner gets the last `CHAT_KEEP` lines in order), `tests/chat_box_test.gd` (lines fade and stay in the scroll back; a `[b]` in text shows as typed).

### 2. Emoji, system lines and close (Sonnet)

Built 2026-12-10. As built: the subset font is 26 KB (47 emoji of `Emoji.TABLE`, instanced at weight 400 from the 1.9 MB variable font); `Menus.body_font()` is Alegreya with Noto Emoji as fallback; system lines go through `Party.say("", text, now, except)` (kept for late joiners, the subject is skipped), not through `Net.notice` (that stays the HUD line); `Party.announce()` runs at 10 Hz (death once per death, the Warden once after a fight was seen running); screenshots flags `--debug-chat` (server) and `--chat[=picker]` (client).

Files:

- Font: Noto Emoji (the monochrome one, SIL OFL; not Noto Color Emoji, which is about 10 MB of bitmaps) in `game/assets/fonts/`, subset to the picker's emoji if `fonttools` is at hand (check the export size before and after), recorded in `docs/RESOURCES.md`; `Menus.theme(hud)` adds it as a fallback of the HUD's Alegreya so a `Label` draws emoji inline.
- `scripts/client/emoji.gd` (`Emoji`, static): a table of about 40 `:name:` -> character; `static func expand(text) -> String` (unknown names stay as typed; tested). Expanded on the sender's client before `net.say`, so the server stores and relays plain characters and `clean_text` stays the only filter.
- `scripts/client/chat_box.gd`: a picker button beside the `LineEdit` (a grid of the table's emoji, a click inserts the character).
- System lines: `Net.notice` texts from `_tell_others` (joined, left, lost the connection) go to `chat_box.add_system` as well as `Hud.notice`; `Party._physics_process` adds "NAME fell" when a player's `action` becomes `DEAD` and "The Warden has fallen" when an `Encounter` reaches `CLEARED` (both relayed as a new `Net.said` with `who` empty = system, and kept for late joiners). The killer is not named: `SimPlayer` keeps no last attacker outside the rolled back `EventLog` notes, and adding one to `STATE` is not worth a chat line (open item in `docs/PLAN.md` §8). Shrine lines come with M52.
- `scripts/client/settings.gd`, `scripts/client/settings_panel.gd`: `chat` (on/off; off hides the box, Enter does nothing), `chat_fade` (5 to 60 s, default 15), `chat_size` (14 to 22, default 16).
- `README.md` controls (Enter chat), `docs/PLAYTEST.md` items, `docs/PLAN.md` §6 status and §8, `CLAUDE.md` "Where we are", `VERSION` minor +1, the next brief detailed.

Tests: `tests/emoji_test.gd`; `tests/party_test.gd` adds the system lines (a player set `DEAD` gets one line, not one per check). Screenshots: the box open with a few lines, emoji and a system line (`--debug-chat` for the server: a few lines from "debug" at join, as `--debug-marks` does for pins).


## Out of scope

Whispers and channels. Chat history saved to disk. Moderation tools.

## Pitfalls

- Input focus: a typed key must never also swing the sword; check with the pause menu's handling.
- A color emoji font is large: vendor only what is needed and check the export size.
- Text from other players is untrusted: no BBCode from chat in a `RichTextLabel`.
