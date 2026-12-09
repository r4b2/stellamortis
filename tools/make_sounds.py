"""Synthesizes the sounds no CC0 pack had (PLAN §6 M14): a crossbow twang, the
telegraph cue, embers, the portal hum and travel shimmer, the gravity well rumble, a jump pad
whoom, and ambience loops (wind for the keep and the Barrows, torch crackle; M44: rain and a
gale; M45: splashes underfoot). Standard library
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


def crossfade_loop(samples: list[float], seconds: float) -> list[float]:
    """Fades the tail into the head, so the loop point doesn't click."""
    n = int(seconds * RATE)
    body = samples[: len(samples) - n]
    for i in range(n):
        w = i / n
        body[i] = body[i] * w + samples[len(samples) - n + i] * (1 - w)
    return body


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


if __name__ == "__main__":
    main()
