"""Generates the game's CC0 ambient and footstep sounds (synthesised, no samples).
Run: python3 tools/audio/make_sounds.py  -> writes 16-bit mono WAVs into assets/audio/."""
import wave, os
import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "audio")
rng = np.random.default_rng(7)


def lowpass(x, k):
    # one-pole low-pass, k in 0..1 (higher = brighter)
    y = np.zeros_like(x)
    a = 0.0
    for i, v in enumerate(x):
        a += k * (v - a)
        y[i] = a
    return y


def loopable(x, fade):
    # crossfade the tail into the head so the clip loops without a click
    n = int(fade * SR)
    t = np.linspace(0, 1, n)
    head = x[:n] * t + x[-n:] * (1 - t)
    return np.concatenate([head, x[n:-n]])


def save(name, x, peak=0.8):
    x = x / (np.max(np.abs(x)) + 1e-9) * peak
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())


def noise(sec):
    return rng.standard_normal(int(sec * SR))


def wind():
    n = noise(14)
    base = lowpass(n, 0.04)
    t = np.arange(len(n)) / SR
    gust = 0.55 + 0.45 * np.sin(2 * np.pi * t / 7.0) * np.sin(2 * np.pi * t / 3.1 + 1.0)
    return loopable(base * gust, 2.0)


def water():
    n = noise(10)
    base = lowpass(n, 0.18) - lowpass(n, 0.02)
    t = np.arange(len(n)) / SR
    lap = 0.6 + 0.4 * np.sin(2 * np.pi * t / 5.0)
    return loopable(base * lap, 1.5)


def chirp(f0, f1, dur, vib=0.0):
    t = np.arange(int(dur * SR)) / SR
    f = np.linspace(f0, f1, len(t)) + vib * np.sin(2 * np.pi * 30 * t)
    env = np.sin(np.pi * t / dur) ** 2
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * env


def bird(k):
    parts = []
    for i in range(3 + k):
        f = 2400 + 600 * ((i * 7 + k * 3) % 5)
        parts.append(chirp(f, f * (1.15 if i % 2 else 0.8), 0.09, vib=120))
        parts.append(np.zeros(int(0.05 * SR)))
    return np.concatenate(parts)


def insects():
    t = np.arange(int(4 * SR)) / SR
    x = np.sin(2 * np.pi * 4300 * t) * (0.5 + 0.5 * np.sin(2 * np.pi * 38 * t)) ** 3
    x *= 0.5 + 0.5 * np.sin(2 * np.pi * t / 2.0)
    return loopable(x, 0.5)


def rain():
    # a soft hiss with single droplets ticking on top
    n = noise(8)
    x = (lowpass(n, 0.35) - lowpass(n, 0.05)) * 0.35
    drop = chirp(2600, 1400, 0.018)
    for start in rng.integers(0, len(x) - len(drop), 260):
        x[start:start + len(drop)] += drop * rng.uniform(0.15, 0.7)
    return loopable(x, 1.0)


def step(bright, thump, dur=0.16):
    n = noise(dur)
    t = np.arange(len(n)) / SR
    body = lowpass(n, bright) * np.exp(-t * 28)
    low = np.sin(2 * np.pi * 90 * t) * np.exp(-t * 35) * thump
    return body + low


os.makedirs(OUT, exist_ok=True)
save("wind", wind(), 0.7)
save("water", water(), 0.7)
save("insects", insects(), 0.35)
for k in range(3):
    save("bird_%d" % k, bird(k), 0.5)
# footsteps: dust (red plains), grass (jungle), rock (highlands), sand/shallows (shore)
for name, b, th in [("dust", 0.25, 0.4), ("grass", 0.45, 0.15), ("rock", 0.8, 0.5), ("sand", 0.15, 0.3)]:
    for v in range(3):
        save("step_%s_%d" % (name, v), step(b * (0.9 + 0.1 * v), th))
save("rain", rain(), 0.5)  # last, so the clips above keep their random numbers
