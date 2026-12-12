"""Synthesizes the sounds no CC0 pack had (PLAN §6 M14): a crossbow twang, the
telegraph cue, embers, the portal hum and travel shimmer, the gravity well rumble, a jump pad
whoom, and ambience loops (wind for the keep and the Barrows, torch crackle; M44: rain and a
gale; M45: splashes underfoot; M46: hit layers for fire, frost, poison and spirit; M54: the
ping, a small bell; M56: the downed horn; M53: a pot shattering, a flame whoosh; M76: animal calls). Standard library
only; the output is checked in, so run this only to change a sound:

    python tools/make_sounds.py

Writes 22.05 kHz mono 16-bit WAV files to game/assets/sounds/synth/. Fixed seeds, so the result
is the same on every run.
"""

import math
import random
import struct
import wave
from pathlib import Path

from _common import GAME

RATE = 22050
OUT = GAME / "assets" / "sounds" / "synth"


def write(name: str, samples: list[float]) -> None:
    peak = max(1e-9, max(abs(s) for s in samples))
    gain = 0.9 / peak
    path = OUT / f"{name}.wav"
    with wave.open(str(path), "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(RATE)
        out.writeframes(b"".join(struct.pack("<h", int(s * gain * 32767)) for s in samples))
    print(path.relative_to(GAME.parent), f"{len(samples) / RATE:.2f} s")


def envelope(t: float, length: float, attack: float, release: float) -> float:
    if t < attack:
        return t / attack
    if t > length - release:
        return max(0.0, (length - t) / release)
    return 1.0


class Filter:
    """A state-variable filter: low, band and high pass from one cutoff and resonance."""

    def __init__(self) -> None:
        self.low = 0.0
        self.band = 0.0

    def step(self, x: float, cutoff: float, q: float = 0.7) -> tuple[float, float, float]:
        f = 2.0 * math.sin(math.pi * min(cutoff, RATE / 6) / RATE)
        self.low += f * self.band
        high = x - self.low - self.band / q
        self.band += f * high
        return self.low, self.band, high



def twang(seed: int) -> list[float]:
    """Karplus-Strong string with a wooden knock: the crossbow's release."""
    rng = random.Random(seed)
    period = int(RATE / 110)
    buf = [rng.uniform(-1, 1) for _ in range(period)]
    out = []
    for i in range(int(0.45 * RATE)):
        s = buf[i % period]
        buf[i % period] = 0.5 * (s + buf[(i + 1) % period]) * 0.996
        knock = math.exp(-i / 200) * rng.uniform(-1, 1) * 0.6
        out.append(s * math.exp(-i / (0.2 * RATE)) + knock)
    return out


def telegraph(seed: int, length: float, base: float) -> list[float]:
    """A low rising growl with breath: an enemy winding up."""
    rng = random.Random(seed)
    band = Filter()
    out = []
    phase = 0.0
    for i in range(int(length * RATE)):
        t = i / RATE
        p = t / length
        freq = base * (1.0 + 0.6 * p)
        phase += 2 * math.pi * freq / RATE
        tone = math.sin(phase) * 0.6 + math.sin(phase * 2.01) * 0.25 + math.sin(phase * 0.5) * 0.3
        _, breath, _ = band.step(rng.uniform(-1, 1), 300 + 900 * p, 1.5)
        out.append((tone * 0.7 + breath * 0.8) * envelope(t, length, 0.08, 0.12) * (0.4 + 0.6 * p))
    return out


def ember(seed: int) -> list[float]:
    """A short fiery hiss with a crackle: an ember leaving the dead's hand."""
    rng = random.Random(seed)
    band = Filter()
    out = []
    length = 0.35
    for i in range(int(length * RATE)):
        t = i / RATE
        _, _, high = band.step(rng.uniform(-1, 1), 2500 - 1500 * t / length, 0.8)
        crack = rng.uniform(-1, 1) if rng.random() < 0.004 else 0.0
        out.append((high * 0.6 + crack) * envelope(t, length, 0.01, 0.25))
    return out


def hum(seed: int, length: float, base: float, shimmer: float) -> list[float]:
    """A loopable low hum with a slow beat and airy shimmer: portals. Whole cycles, so it loops."""
    rng = random.Random(seed)
    band = Filter()
    out = []
    for i in range(int(length * RATE)):
        t = i / RATE
        beat = 0.75 + 0.25 * math.sin(2 * math.pi * t * 2 / length)
        tone = math.sin(2 * math.pi * base * t) + 0.5 * math.sin(2 * math.pi * base * 1.5 * t)
        _, air, _ = band.step(rng.uniform(-1, 1), 1800, 3.0)
        out.append(tone * beat * 0.5 + air * shimmer)
    return crossfade_loop(out, 0.3)


def travel(seed: int) -> list[float]:
    """A rising shimmer with a low thump: stepping through a portal."""
    rng = random.Random(seed)
    band = Filter()
    out = []
    length = 1.1
    for i in range(int(length * RATE)):
        t = i / RATE
        p = t / length
        _, b, _ = band.step(rng.uniform(-1, 1), 400 + 3500 * p, 4.0)
        thump = math.sin(2 * math.pi * 55 * t) * math.exp(-t * 6)
        out.append(b * envelope(t, length, 0.2, 0.4) + thump)
    return out


def rumble(seed: int, length: float) -> list[float]:
    """Deep filtered noise with a slow swell, loopable: the gravity well and the Warden rising."""
    rng = random.Random(seed)
    band = Filter()
    out = []
    for i in range(int(length * RATE)):
        t = i / RATE
        low, _, _ = band.step(rng.uniform(-1, 1), 90, 1.2)
        swell = 0.7 + 0.3 * math.sin(2 * math.pi * t * 3 / length)
        out.append(low * swell + 0.3 * math.sin(2 * math.pi * 41 * t) * swell)
    return crossfade_loop(out, 0.4)


def whoom(seed: int) -> list[float]:
    """A falling-then-rising air rush: the jump pad's launch."""
    rng = random.Random(seed)
    band = Filter()
    out = []
    length = 0.8
    for i in range(int(length * RATE)):
        t = i / RATE
        p = t / length
        _, b, _ = band.step(rng.uniform(-1, 1), 200 + 1400 * p * p, 1.8)
        out.append(b * envelope(t, length, 0.05, 0.4))
    return out


def swoosh(seed: int) -> list[float]:
    """A short rising air rush under a low thump: a weapon skill (M48)."""
    rng = random.Random(seed)
    band = Filter()
    out = []
    length = 0.45
    for i in range(int(length * RATE)):
        t = i / RATE
        p = t / length
        _, b, _ = band.step(rng.uniform(-1, 1), 400 + 2600 * p, 2.2)
        thump = math.sin(2 * math.pi * 70 * t) * math.exp(-t * 18)
        out.append((0.8 * b + 0.5 * thump) * envelope(t, length, 0.02, 0.25))
    return out


def chop(seed: int) -> list[float]:
    """A woody thunk: an axe biting into a trunk (M58)."""
    rng = random.Random(seed)
    band = Filter()
    out = []
    length = 0.32
    for i in range(int(length * RATE)):
        t = i / RATE
        _, b, _ = band.step(rng.uniform(-1, 1), 520, 3.0)
        body = math.sin(2 * math.pi * 165 * t) * math.exp(-t * 26)
        knock = math.sin(2 * math.pi * 410 * t) * math.exp(-t * 60)
        out.append((0.9 * b * math.exp(-t * 30) + 0.7 * body + 0.35 * knock) * envelope(t, length, 0.002, 0.15))
    return out


def crack(seed: int) -> list[float]:
    """A dry stone crack with a short ring: a pickaxe on rock (M58)."""
    rng = random.Random(seed)
    band = Filter()
    out = []
    length = 0.28
    for i in range(int(length * RATE)):
        t = i / RATE
        _, b, h = band.step(rng.uniform(-1, 1), 2400, 1.2)
        ring = math.sin(2 * math.pi * 1310 * t) * math.exp(-t * 35)
        thump = math.sin(2 * math.pi * 95 * t) * math.exp(-t * 40)
        out.append((0.8 * h * math.exp(-t * 55) + 0.3 * ring + 0.5 * thump) * envelope(t, length, 0.001, 0.12))
    return out


def hammer(seed: int) -> list[float]:
    """Two hammer knocks on timber: a piece placed (M67)."""
    first, second = chop(seed), chop(seed + 1)
    gap = int(0.17 * RATE)
    out = first + [0.0] * (gap + len(second) - len(first))
    for i, x in enumerate(second):
        out[gap + i] += 0.7 * x
    return out


def anvil(seed: int) -> list[float]:
    """A hammer on the anvil: a hard strike and a long inharmonic ring (M59 upgrade)."""
    rng = random.Random(seed)
    band = Filter()
    out = []
    length = 1.1
    partials = [(620.0, 1.0, 5.0), (1712.0, 0.5, 8.0), (3150.0, 0.25, 14.0)]
    for i in range(int(length * RATE)):
        t = i / RATE
        _, _, h = band.step(rng.uniform(-1, 1), 3000, 1.0)
        ring = sum(g * math.sin(2 * math.pi * f * t) * math.exp(-t * d) for f, g, d in partials)
        out.append((0.9 * h * math.exp(-t * 70) + 0.45 * ring) * envelope(t, length, 0.001, 0.3))
    return out


def wind(seed: int, length: float, cutoff: float, gusts: float) -> list[float]:
    """Loopable wind: low passed noise with slow gusts (whole cycles over the loop)."""
    rng = random.Random(seed)
    band = Filter()
    out = []
    for i in range(int(length * RATE)):
        t = i / RATE
        gust = 0.55 + 0.45 * (
            0.6 * math.sin(2 * math.pi * t * 2 / length) + 0.4 * math.sin(2 * math.pi * t * 5 / length + 1)
        )
        _, b, _ = band.step(rng.uniform(-1, 1), cutoff * (0.6 + 0.8 * gust), 1.0 + gusts * gust)
        out.append(b * gust)
    return crossfade_loop(out, 0.5)


def crackle(seed: int, length: float) -> list[float]:
    """Loopable torch fire: a soft roar with random pops."""
    rng = random.Random(seed)
    band = Filter()
    out = []
    pops: list[tuple[int, float]] = []
    for i in range(int(length * RATE)):
        if rng.random() < 0.0009:
            pops.append((i, rng.uniform(0.3, 1.0)))
        low, _, _ = band.step(rng.uniform(-1, 1), 500, 0.8)
        pop = 0.0
        for start, size in pops[-6:]:
            age = i - start
            if age < 400:
                pop += rng.uniform(-1, 1) * size * math.exp(-age / 60)
        out.append(low * 0.5 + pop)
    return crossfade_loop(out, 0.2)


def rain(seed: int, length: float) -> list[float]:
    """Loopable rain: a soft high hiss with many small drops."""
    rng = random.Random(seed)
    hiss = Filter()
    out = []
    drops: list[tuple[int, float]] = []
    for i in range(int(length * RATE)):
        if rng.random() < 0.004:
            drops.append((i, rng.uniform(0.2, 1.0)))
        _, b, _ = hiss.step(rng.uniform(-1, 1), 2600, 0.6)
        drop = 0.0
        for start, size in drops[-12:]:
            age = i - start
            if age < 200:
                drop += rng.uniform(-1, 1) * size * math.exp(-age / 25)
        out.append(b * 0.35 + drop * 0.5)
    return crossfade_loop(out, 0.3)


def splash(seed: int) -> list[float]:
    """A footstep in shallow water: a short low slosh and two small bubbles."""
    rng = random.Random(seed)
    slosh = Filter()
    length = 0.32
    bubbles = [(rng.uniform(0.04, 0.12), rng.uniform(500, 800)) for _ in range(2)]
    out = []
    for i in range(int(length * RATE)):
        t = i / RATE
        low, band, _ = slosh.step(rng.uniform(-1, 1), 900 - 1600 * t, 0.9)
        body = (low * 0.6 + band * 0.4) * envelope(t, length, 0.012, 0.25)
        bubble = 0.0
        for start, pitch in bubbles:
            age = t - start
            if 0.0 < age < 0.06:
                bubble += math.sin(2 * math.pi * pitch * (1 + 6 * age) * age) * math.exp(-age / 0.02)
        out.append(body + bubble * 0.25)
    return out


def hit_fire(seed: int) -> list[float]:
    """A fire hit: a bright hiss that flares and falls, with a few hard crackles."""
    rng = random.Random(seed)
    band = Filter()
    length = 0.42
    out = []
    for i in range(int(length * RATE)):
        t = i / RATE
        _, b, high = band.step(rng.uniform(-1, 1), 3200 - 2200 * t / length, 0.9)
        crack = rng.uniform(-1, 1) * 1.6 if rng.random() < 0.006 else 0.0
        out.append((high * 0.5 + b * 0.4 + crack) * envelope(t, length, 0.005, 0.3))
    return out


def hit_frost(seed: int) -> list[float]:
    """A frost hit: ice cracking, sharp high clicks over a thin glassy ring."""
    rng = random.Random(seed)
    hiss = Filter()
    length = 0.38
    out = []
    cracks: list[tuple[int, float]] = []
    for i in range(int(length * RATE)):
        t = i / RATE
        if rng.random() < 0.004 * (1 - t / length):
            cracks.append((i, rng.uniform(0.4, 1.0)))
        _, _, high = hiss.step(rng.uniform(-1, 1), 5000, 0.7)
        crack = 0.0
        for start, size in cracks[-5:]:
            age = i - start
            if age < 120:
                crack += rng.uniform(-1, 1) * size * math.exp(-age / 18)
        ring = math.sin(2 * math.pi * 2650 * t) * math.exp(-t * 14) * 0.25
        out.append(high * 0.15 * envelope(t, length, 0.003, 0.2) + crack + ring)
    return out


def hit_poison(seed: int) -> list[float]:
    """A poison hit: a low wet hiss with a few thick bubbles."""
    rng = random.Random(seed)
    wet = Filter()
    length = 0.45
    bubbles = [(rng.uniform(0.03, 0.3), rng.uniform(180, 320)) for _ in range(4)]
    out = []
    for i in range(int(length * RATE)):
        t = i / RATE
        low, b, _ = wet.step(rng.uniform(-1, 1), 1100 - 500 * t / length, 1.4)
        body = (b * 0.6 + low * 0.3) * envelope(t, length, 0.01, 0.3)
        bubble = 0.0
        for start, pitch in bubbles:
            age = t - start
            if 0.0 < age < 0.08:
                bubble += math.sin(2 * math.pi * pitch * (1 + 4 * age) * age) * math.exp(-age / 0.025)
        out.append(body + bubble * 0.5)
    return out


def hit_spirit(seed: int) -> list[float]:
    """A spirit hit: a hollow falling tone with an airy breath, as if something left the body."""
    rng = random.Random(seed)
    air = Filter()
    length = 0.6
    out = []
    phase = 0.0
    for i in range(int(length * RATE)):
        t = i / RATE
        phase += 2 * math.pi * (660 - 380 * t / length) / RATE
        tone = math.sin(phase) + 0.35 * math.sin(phase * 1.5)
        _, b, _ = air.step(rng.uniform(-1, 1), 1500, 3.5)
        out.append((tone * 0.45 + b * 0.5) * envelope(t, length, 0.01, 0.45))
    return out


def ping(seed: int) -> list[float]:
    """A small struck bell, bright and short: a party ping cutting through a fight."""
    rng = random.Random(seed)
    length = 0.9
    out = []
    partials = [(1046.5, 1.0, 5.0), (2093.0, 0.45, 8.0), (2793.0, 0.25, 11.0), (3520.0, 0.12, 14.0)]
    for i in range(int(length * RATE)):
        t = i / RATE
        tone = sum(a * math.exp(-d * t) * math.sin(2 * math.pi * f * t) for f, a, d in partials)
        knock = rng.uniform(-1, 1) * math.exp(-t * 120) * 0.3
        out.append((tone + knock) * min(1.0, t / 0.002))
    return out


def chime(seed: int, notes: list[float], length: float, drone: float = 0.0) -> list[float]:
    """A loot chime (M51): bell partials struck one after another, brighter and longer for a
    rarer drop; a legendary adds a low drone under it."""
    rng = random.Random(seed)
    gap = 0.09
    partials = [(1.0, 1.0), (2.76, 0.45), (5.4, 0.2)]
    out = []
    for i in range(int(length * RATE)):
        t = i / RATE
        x = 0.0
        for k, pitch in enumerate(notes):
            age = t - k * gap
            if age <= 0.0:
                continue
            for ratio, gain in partials:
                decay = math.exp(-age * (2.2 + 1.5 * ratio))
                x += gain * decay * math.sin(2 * math.pi * pitch * ratio * age + rng.random() * 0.002)
        if drone > 0.0:
            x += 0.35 * math.sin(2 * math.pi * drone * t) * envelope(t, length, 0.15, length * 0.6)
        out.append(x * envelope(t, length, 0.003, 0.25))
    return out


def horn(seed: int) -> list[float]:
    """A short low horn call, two falling notes (M56): an ally is down."""
    rng = random.Random(seed)
    out = []
    lowpass = Filter()
    for note, (base, length) in enumerate([(196.0, 0.45), (146.8, 0.75)]):
        for i in range(int(length * RATE)):
            t = i / RATE
            bend = 1.0 - 0.015 * min(1.0, t / 0.08)
            x = sum(math.sin(2 * math.pi * base * k * bend * t) / k for k in range(1, 7))
            x += rng.uniform(-1, 1) * 0.05
            low, _, _ = lowpass.step(x, 900.0 + 400.0 * math.exp(-t * 6))
            out.append(low * envelope(t, length, 0.04, 0.2) * (0.8 if note == 0 else 1.0))
    return out


def crossfade_loop(samples: list[float], seconds: float) -> list[float]:
    """Fades the tail into the head, so the loop point doesn't click."""
    n = int(seconds * RATE)
    body = samples[: len(samples) - n]
    for i in range(n):
        w = i / n
        body[i] = body[i] * w + samples[len(samples) - n + i] * (1 - w)
    return body


def shatter(seed: int) -> list[float]:
    """A clay pot breaking (M53): a hard knock, then a shower of short bright ticks that thin out."""
    rng = random.Random(seed)
    band = Filter()
    length = 0.5
    out = []
    for i in range(int(length * RATE)):
        t = i / RATE
        knock = math.sin(2 * math.pi * 180 * t) * math.exp(-t * 60) * 1.2
        _, b, high = band.step(rng.uniform(-1, 1), 4200, 1.4)
        tick = rng.uniform(0.6, 1.0) * (1 if rng.random() < 0.5 else -1) if rng.random() < 0.02 * math.exp(-t * 6) else 0.0
        out.append(knock + (high * 0.25 + b * 0.2) * math.exp(-t * 14) + tick)
    return out


def flame(seed: int) -> list[float]:
    """Fire catching (M53): a low rushing whoosh that swells and settles into a soft roar."""
    rng = random.Random(seed)
    band = Filter()
    length = 1.2
    out = []
    for i in range(int(length * RATE)):
        t = i / RATE
        low, b, _ = band.step(rng.uniform(-1, 1), 300 + 900 * math.exp(-t * 4), 0.8)
        crack = rng.uniform(-1, 1) * 0.8 if rng.random() < 0.003 else 0.0
        out.append((low * 1.2 + b * 0.6 + crack) * envelope(t, length, 0.08, 0.7))
    return out


def voice(seed: int, length: float, pitch: tuple[float, float], formant: float, rough: float,
          pulse: float = 0.0, bleat: float = 0.0) -> list[float]:
    """An animal's voice (M76): a pulse train that glides from pitch[0] to pitch[1] Hz through a
    band filter at `formant`; `rough` adds noise, `pulse` a stutter of that many Hz (a bark or
    grunt), `bleat` a fast wobble of the pitch (a goat)."""
    rng = random.Random(seed)
    band = Filter()
    phase = 0.0
    out = []
    for i in range(int(length * RATE)):
        t = i / RATE
        u = t / length
        hz = pitch[0] + (pitch[1] - pitch[0]) * u
        if bleat:
            hz *= 1.0 + 0.06 * math.sin(2 * math.pi * bleat * t)
        phase = (phase + hz / RATE) % 1.0
        source = (1.0 - 2.0 * phase) + rng.uniform(-1, 1) * rough
        _, b, _ = band.step(source, formant * (1.0 + 0.3 * math.sin(math.pi * u)), 2.0)
        gate = 1.0 if not pulse else 0.5 + 0.5 * math.sin(2 * math.pi * pulse * t)
        out.append(b * gate * envelope(t, length, 0.02, length * 0.4))
    return out


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    write("twang", twang(30))
    write("telegraph", telegraph(40, 0.6, 70))
    write("telegraph_giant", telegraph(41, 0.9, 42))
    write("ember", ember(50))
    write("portal_hum", hum(60, 4.0, 82.5, 0.35))
    write("travel", travel(61))
    write("well", rumble(70, 4.0))
    write("whoom", whoom(80))
    write("wind_barrows", wind(91, 12.0, 320, 2.5))
    write("torch", crackle(100, 5.0))
    write("rain", rain(110, 8.0))
    write("gale", wind(120, 12.0, 700, 4.0))
    for k in range(3):
        write(f"splash_{k}", splash(130 + k))
    write("hit_fire", hit_fire(140))
    write("hit_frost", hit_frost(150))
    write("hit_poison", hit_poison(160))
    write("hit_spirit", hit_spirit(170))
    write("ping", ping(180))
    write("loot_rare", chime(190, [880.0, 1318.5], 1.0))
    write("loot_epic", chime(191, [784.0, 1174.7, 1568.0], 1.4))
    write("loot_legendary", chime(192, [587.3, 880.0, 1174.7, 1760.0], 2.2, 146.8))
    write("skill", swoosh(200))
    write("level_up", chime(210, [392.0, 587.3, 784.0, 1174.7], 2.6, 98.0))
    write("downed", horn(210))
    write("chop", chop(220))
    write("crack", crack(230))
    write("shatter", shatter(220))
    write("flame", flame(230))
    write("upgrade", anvil(240))
    write("socket", chime(241, [523.3, 784.0], 0.9))
    write("salvage", crack(242))
    write("hammer", hammer(250))
    write("unbuild", crack(251))
    # M76: animal calls, hit and death (AnimalsView; Sounds.library animal_*).
    write("animal_deer", voice(300, 0.35, (180, 130), 700, 0.25, 14))
    write("animal_hare", voice(301, 0.18, (1200, 1800), 2600, 0.1))
    write("animal_boar", voice(302, 0.5, (90, 70), 380, 0.5, 9))
    write("animal_elk", voice(303, 1.4, (260, 700), 1200, 0.08))
    write("animal_ash_goat", voice(304, 0.7, (420, 330), 1500, 0.15, 0.0, 30))
    write("animal_hit", voice(305, 0.28, (700, 400), 1800, 0.3))
    write("animal_death", voice(306, 0.9, (500, 120), 900, 0.3))


if __name__ == "__main__":
    main()
