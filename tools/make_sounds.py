"""Makes the games' sound effects.

    python tools/make_sounds.py

Every sound is made here from sine waves and noise, so they're ours and ship under the addon's licence.
To change one, edit its recipe below and run this again. It writes:

  TheLordNelson/Media/sounds/<name>.ogg   played by TLN.PlayGameSound (Core/Init.lua)
  demo/index.html                          the GAME_SOUNDS line, the demo's embedded copies

The names must match TLN.GAME_SOUNDS in Core/Init.lua; the tests check every one has a file.
Needs numpy and soundfile (pip install numpy soundfile).
"""
import base64
import re
from pathlib import Path

import numpy as np
import soundfile as sf

ROOT = Path(__file__).resolve().parent.parent
MEDIA = ROOT / "TheLordNelson" / "Media" / "sounds"
DEMO = ROOT / "demo" / "index.html"
RATE = 44100
PEAK = 0.5  # loudest sample: about as loud as the game's own interface sounds
rng = np.random.default_rng(1805)


def seconds(n):
    return np.arange(int(RATE * n)) / RATE


def env(n, attack=0.005, decay=0.2):
    """Quick rise, then an exponential fall with the given time constant."""
    t = seconds(n)
    rise = np.clip(t / attack, 0, 1) if attack > 0 else np.ones_like(t)
    return rise * np.exp(-t / decay)


def tone(freq, n, partials=((1, 1.0),), decay=0.3, attack=0.005):
    """A note: a few partials (multiple, level) that fade out."""
    t = seconds(n)
    wave = sum(level * np.sin(2 * np.pi * freq * mult * t) for mult, level in partials)
    return wave * env(n, attack, decay)


def sweep(f0, f1, n, decay):
    """A sine sliding from f0 to f1 (for thuds and booms)."""
    t = seconds(n)
    freq = f1 + (f0 - f1) * np.exp(-t / (n / 4))
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    return np.sin(phase) * env(n, 0.003, decay)


def noise(n):
    return rng.uniform(-1, 1, int(RATE * n))


def lowpass(x, cutoff):
    """A simple one-pole low-pass filter, run twice for a softer edge."""
    a = np.exp(-2 * np.pi * cutoff / RATE)
    for _ in range(2):
        y = np.empty_like(x)
        prev = 0.0
        for i, v in enumerate(x):
            prev = (1 - a) * v + a * prev
            y[i] = prev
        x = y
    return x


def at(total, *parts):
    """Mixes (start seconds, sound) pairs into one sound total seconds long."""
    out = np.zeros(int(RATE * total))
    for start, s in parts:
        i = int(RATE * start)
        s = s[: len(out) - i]
        out[i : i + len(s)] += s
    return out


BELL = ((1, 1.0), (2.76, 0.25), (5.4, 0.08))
BRASS = ((1, 1.0), (2, 0.5), (3, 0.3), (4, 0.15), (5, 0.08))
SOFT = ((1, 1.0), (2, 0.15), (3, 0.05))


def make_move():  # a short wooden tick
    click = lowpass(noise(0.01), 3000) * env(0.01, 0, 0.002)
    knock = tone(1400, 0.09, ((1, 1.0), (1.6, 0.4)), decay=0.018, attack=0.001)
    return at(0.1, (0, click * 0.6), (0, knock))


def make_turn():  # a soft two-note chime: your move
    return at(0.8, (0, tone(784, 0.6, BELL, 0.25)), (0.14, tone(1175, 0.66, BELL, 0.3)))


def make_miss():  # a splash
    n = 0.6
    wash = lowpass(noise(n), 1800) * env(n, 0.02, 0.16)
    drops = lowpass(noise(n), 5000) * env(n, 0.004, 0.05) * 0.4
    return at(n, (0, wash), (0, drops))


def make_hit():  # a thud
    n = 0.45
    body = sweep(150, 50, n, 0.14)
    crack = lowpass(noise(n), 2500) * env(n, 0.001, 0.03)
    return at(n, (0, body), (0, crack * 0.7))


def make_sunk():  # a bigger boom with a rumble
    n = 1.2
    boom = sweep(110, 32, n, 0.35)
    rumble = lowpass(noise(n), 300) * env(n, 0.02, 0.4) * 3
    crack = lowpass(noise(n), 3000) * env(n, 0.001, 0.05)
    return at(n, (0, boom), (0, rumble), (0, crack * 0.6))


def make_win():  # a rising fanfare
    notes = [(0, 523, 0.16), (0.12, 659, 0.16), (0.24, 784, 0.16), (0.36, 1047, 0.7)]
    return at(1.1, *[(start, tone(f, length + 0.05, BRASS, length * 0.6, 0.01)) for start, f, length in notes])


def make_lose():  # two falling notes
    return at(0.9, (0, tone(392, 0.4, SOFT, 0.22, 0.01)), (0.28, tone(294, 0.6, SOFT, 0.3, 0.01)))


def make_draw():  # two even notes
    return at(0.7, (0, tone(523, 0.3, SOFT, 0.16, 0.01)), (0.24, tone(523, 0.45, SOFT, 0.2, 0.01)))


def make_accepted():  # a bright rising pair
    return at(0.55, (0, tone(659, 0.25, BELL, 0.12)), (0.1, tone(988, 0.45, BELL, 0.18)))


def make_declined():  # a single low note
    return tone(220, 0.45, SOFT, 0.18, 0.01)


SOUNDS = {
    "move": make_move, "turn": make_turn, "miss": make_miss, "hit": make_hit, "sunk": make_sunk,
    "win": make_win, "lose": make_lose, "draw": make_draw, "accepted": make_accepted, "declined": make_declined,
}


def main():
    MEDIA.mkdir(parents=True, exist_ok=True)
    uris = {}
    for name, make in SOUNDS.items():
        wave = make()
        wave = wave * (PEAK / max(1e-9, np.abs(wave).max()))
        fade = min(len(wave), int(RATE * 0.01))  # no click at the end
        wave[-fade:] *= np.linspace(1, 0, fade)
        path = MEDIA / f"{name}.ogg"
        sf.write(path, wave.astype(np.float32), RATE, format="OGG", subtype="VORBIS")
        uris[name] = "data:audio/ogg;base64," + base64.b64encode(path.read_bytes()).decode()
        print(f"  {path.relative_to(ROOT)}  {len(wave) / RATE:.2f}s  {path.stat().st_size} bytes")

    html = DEMO.read_text(encoding="utf-8")
    line = "const GAME_SOUNDS = {" + ", ".join(f'{k}: "{v}"' for k, v in uris.items()) + "};"
    html, n = re.subn(r"^const GAME_SOUNDS = .*;$", lambda _: line, html, count=1, flags=re.M)
    if n != 1:
        raise SystemExit("Couldn't find the GAME_SOUNDS line in demo/index.html.")
    DEMO.write_text(html, encoding="utf-8", newline="")
    print("Wrote the demo's GAME_SOUNDS line.")


if __name__ == "__main__":
    main()
