# Stellamortis

Third-person coop action game in space (Godot 4.7.2, GDScript). Scope, design and architecture:
[docs/PLAN.md](docs/PLAN.md).

## Setup

Needs Python 3.12+ and git. Safe to re-run:

    python tools/setup.py

Installs gdtoolkit and pre-commit (a venv), the pinned Godot (`.godot-version`, checked against
`tools/godot-<version>.sha512`, into a per-user dir shared by all checkouts, see
`tools/install.py`), the webrtc-native GDExtension, netfox (netcode), gdUnit4 and the pre-push hook.

## Run

    python tools/godot.py                    # main menu: Solo, Host, Join by code, Settings, name
    python tools/godot.py -- --solo          # straight into solo: a local headless server, joined
    python tools/godot.py -e                 # editor
    python tools/dev.py 2 --lag=100          # headless server + 2 windowed clients through a 100 ms lag proxy
    python tools/lag_proxy.py 17778 17777 150 --jitter=20   # lag proxy on its own

Sounds come from Kenney's CC0 packs and our own synthesized ones (`python tools/make_sounds.py`
regenerates them); the volume is in Settings.

With Discord running, your Discord status shows the mode, where you are, the party size and the
time played (on Linux and macOS it needs `nc`, `ncat` or `socat` installed).

Play with friends (player host, over WebRTC through the lobby at `lobby.r4b2.de`):

    python tools/godot.py -- --host          # opens a room; the code shows top right, F2 copies it
    python tools/godot.py -- --join=CODE     # a friend joins by that code

`--lobby=ws://127.0.0.1:8080/ws` uses a local lobby instead: `cd lobby && bun src/server.ts`, or
lobby and coturn together with `docker compose -f deploy/lobby/docker-compose.local.yml up --build`
(`deploy/lobby/README.md`). `--relay-only` forces a client through the TURN relay.

Command line (after `--`, see `game/scripts/boot/main.gd`): `--server --port=N [--solo]`,
`--connect=host:port`, `--solo`, `--host`, `--join=CODE`, `--lobby=URL`, `--relay-only`, `--encounter=boss`, `--bench=N`, `--name=NAME`, `--windowed`, `--look=YAW,PITCH`, `--spawn=X,Y,Z`, `--delay=S`, `--frames=N`, `--graphics=PRESET`, `--bot-plan=shoot|combo|combo_walk`, `--bot [--expect=N] [--duration=S]`.

Controls: WASD move, mouse look, Shift sprint, Space jump, Ctrl or C roll, 1, 2 or the mouse wheel
switch weapons, Esc pause menu (Resume, Settings, Leave to menu, Quit), F3 debug overlay, F4 graphics
preset, F11 fullscreen.

- Sword and shield (1): LMB attack (press again for the combo), Q heavy attack (hold to charge;
  right after a blocked hit: a counter), RMB raises the shield (press it just before a hit lands to
  parry). F or mouse button 5: the weapon's skill (each type has its own; the mark beside the
  weapon bar shows the cooldown). An attack in the air is a jump attack.
- Crossbow (2): RMB aims over the shoulder, hold LMB to draw (the ring around the crosshair
  fills), release to shoot. Bolts fall with the gravity they fly through.
- No lock-on (Valheim style): attacks and the shield turn you to where the camera looks, rolls go
  where you move (no direction: where the camera looks).
- Party: hold G for the emote wheel (release over an emote; moving ends it), the middle mouse
  button pings what you look at (ground, enemy, loot; "help" when down or dead) for everyone. Hold M for
  the map: a click places a pin (shared with the world or your own), a right click removes one.
- Healing and shrines: R drinks the flask (3 charges; a hit during the raise wastes nothing but
  stops it). Old shrines stand across the realm, one beside the arrival: E at a shrine lights it and
  rests for 3 s (moving or a hit breaks it), which heals, fills the flask, clears statuses and makes
  it the place you wake after a death. At a lit shrine, hold M and click another lit shrine to
  travel there. The map shows the shrines and where you fell last.
- Downed and revive: in a party a fallen player goes down for 30 s instead of dying (crawl only);
  a friend holding E beside them for 4 s lifts them with a third of their health. Bleeding out,
  the Warden's blow, or the last friend falling means death.
- Building: B turns build mode on. Hold G for the piece wheel, the mouse wheel turns the piece,
  LMB places it where the green ghost stands (it snaps to pieces near where you aim), Q takes
  down the piece you look at and gives its materials back. E opens a door or makes a bed yours:
  you wake beside it after a death. A built workbench or forge works like the ones at the arrival.
- Chat: Enter opens the chat box (type, Enter sends, Esc closes; the button beside the line picks
  an emoji, `:fire:` works too). Settings can turn it off.

You start in the keep, a walled yard on a small planet. Two training squires stand north of the
spawn: the left one only takes hits, the right one
swings at you every few seconds. Its windup glows orange and draws its reach on the ground (a
filled area with a bright edge, from the first windup frame): roll
through it, block it, or parry it for a stagger and a riposte that hits 2.5 times as hard.

The gate portal at the south end of the yard leads to the Barrows, another planet. There the dead
walk in front of the barrow wall: two with rusted swords and one with a crossbow. Put all three
down and the Warden rises, a giant dead knight in black iron, with a wide sweep (roll through it),
a slam in front of it (roll out of the circle) and a fan of embers (block or strafe). Below half
health it is enraged and opens a gravity well that drags you in; sprint or roll out. When it falls
a golden portal home opens where it stood. Dying sends you back to the keep; once nobody is left
in the Barrows, they reset. The portal beside the arrival also leads home. `--encounter=boss`
starts with the mobs down.

In the Barrows, the low gravity zone (blue, east of the arrival) has a jump pad: stand on it and press Space to fly
up to the asteroid, walk all the way around it, and use the pad on its underside to come back.
The red zone to the west has high gravity.

## Check

    python tools/check.py            # lint, lobby tests, gdUnit4 tests, network test (ENet, WebRTC), smoke play-test
    python tools/check.py --tests    # lint, lobby tests, gdUnit4 only (CI job "tests")
    python tools/check.py --net      # network test and smoke play-test only (CI job "net")
    python tools/run_tests.py        # gdUnit4 alone; suites run in parallel, --jobs=N (default min(8, CPUs)), -a SUITE for one
    python tools/run_load_test.py    # 6 bots on one server: ticks per second, tick loop, kB/s (--lag=MS)
    python tools/check.py --quick    # lint only
    python tools/playtest.py smoke   # bot play-test of one scenario (tools/scenarios/NAME.json), --repeat=N
    python tools/playtest.py --suite # every scenario (soak_30min takes 30 min; --short caps each at 30 s)

`playtest.py` starts a headless server and headless bots (each through its own lag proxy), stops the
server cleanly, and writes `build/playtest/NAME/report.md` and `report.json` (fight, network, desync
check). Expectations in the scenario file fail the run (exit 1).

`STELLAMORTIS_EVENT_LOG=PATH` makes the server (PATH) and every client (PATH.<peer id>) write a JSON
line event log (hits, deaths, camps waking, stats, state hashes); `python tools/desync.py PATH
PATH.<id>` compares the state hashes of server and client.

`--screenshot=PATH` saves a PNG after a few seconds and quits, for checking visuals without
playing.

`--gallery[=ID]` opens no game: every generated model kind (`Generators.ids()`), or the one
named, stands on flat ground under dusk light, variants left to right, levels of detail (full,
half, far) front to back, a 1.8 m figure for scale. It takes `--screenshot=PATH`, `--delay=S`,
`--look=YAW,PITCH` and `--graphics=PRESET`; Esc quits. Example:
`python tools/godot.py -- --gallery --screenshot=build/gallery.png`.
`--gallery-stress=N [--seconds=S]` is its cost mode: build and commit times per kind, then N
instances per kind (4 N grass tufts) at each level through `MultiMesh`, printing average and worst
frame ms and the renderer's CPU and GPU ms per test (`STRESS` lines), uncapped; it quits when
`--seconds` or `--screenshot` is given.

## Release

Every push to `main` (except docs-only ones) runs `.github/workflows/release.yml`: `tools/check.py --tests`
and `--net` as two parallel jobs on Linux, beside `tools/export.py` on a Linux, Windows and macOS runner each (macOS: universal app, ad-hoc signed,
not notarized). The exports are kept as workflow artifacts for 1 day and published as a
GitHub Release `v<VERSION>.<patch>` with `stellamortis-<tag>-linux.zip`,
`stellamortis-<tag>-windows.zip` and `stellamortis-<tag>-macos.zip` (e.g.
`stellamortis-v0.15.3-macos.zip`). Each release's notes start with `.github/release-notes.md`
(downloads, the macOS step below), followed by GitHub's generated notes.

### macOS

The macOS zip is a universal app: it runs natively on Intel (x86_64) and Apple Silicon (arm64).
It is ad-hoc signed but not notarized, so Gatekeeper blocks the first start. Either right-click
`stellamortis.app` and choose **Open**, or remove the quarantine flag once:

```bash
xattr -dr com.apple.quarantine stellamortis.app
```

Versions: every milestone is a minor version. The commit that finishes a milestone raises
`VERSION`'s minor by one (`0.16` after M15, then `0.17` for the next one finished, in whatever
order they finish), so its release is `v0.17.0`; every push after it until the next milestone
is a patch (`v0.17.1`, `v0.17.2`, ...).

    python tools/export.py           # local export for this platform into build/<platform>/
