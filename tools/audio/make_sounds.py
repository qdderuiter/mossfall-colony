"""Generates the game's CC0 synthesised sounds (no samples): the wind loop, bird_0 and the machine loops. All other
sounds and the music are recordings, see docs/audio-credits.md.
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


os.makedirs(OUT, exist_ok=True)
save("wind", wind(), 0.7)
save("bird_0", bird(0), 0.5)

# Positional machine loops (#217): dedicated RNG so existing WAV bytes stay deterministic.
rng_sfx = np.random.default_rng(217)


def _sfx_noise(sec):
    return rng_sfx.standard_normal(int(sec * SR))


def loop_smelter():
    sec = 4.0
    t = np.arange(int(sec * SR)) / SR
    hum = 0.55 * np.sin(2 * np.pi * 62.0 * t) + 0.30 * np.sin(2 * np.pi * 124.0 * t) + 0.15 * np.sin(2 * np.pi * 186.0 * t)
    roar = lowpass(_sfx_noise(sec), 0.05) * (0.65 + 0.35 * np.sin(2 * np.pi * 1.5 * t)) * 0.7
    return loopable(hum * 0.6 + roar, 0.4)


def loop_drill():
    sec = 4.0
    t = np.arange(int(sec * SR)) / SR
    pulse = 0.65 + 0.35 * np.sin(2 * np.pi * 6.0 * t)
    motor = (0.55 * np.sin(2 * np.pi * 88.0 * t) + 0.28 * np.sin(2 * np.pi * 176.0 * t)) * pulse
    grit = lowpass(_sfx_noise(sec), 0.16) * (0.5 + 0.5 * np.maximum(0.0, np.sin(2 * np.pi * 6.0 * t))) * 0.55
    return loopable(motor + grit, 0.4)


def loop_extractor():
    sec = 4.0
    t = np.arange(int(sec * SR)) / SR
    throb = 0.6 + 0.4 * np.sin(2 * np.pi * 2.5 * t)
    sub = (0.65 * np.sin(2 * np.pi * 52.0 * t) + 0.25 * np.sin(2 * np.pi * 104.0 * t)) * throb
    hiss = lowpass(_sfx_noise(sec), 0.10) * (0.35 + 0.65 * np.maximum(0.0, np.sin(2 * np.pi * 2.5 * t))) * 0.45
    return loopable(sub + hiss, 0.4)


def loop_solar():
    sec = 4.0
    t = np.arange(int(sec * SR)) / SR
    shimmer = 0.75 + 0.25 * np.sin(2 * np.pi * 0.75 * t)
    pad = (0.55 * np.sin(2 * np.pi * 220.0 * t) + 0.30 * np.sin(2 * np.pi * 330.0 * t) + 0.15 * np.sin(2 * np.pi * 440.0 * t)) * shimmer
    return loopable(pad, 0.5)


def loop_pole():
    sec = 4.0
    t = np.arange(int(sec * SR)) / SR
    buzz = 0.45 * np.sin(2 * np.pi * 60.0 * t) + 0.35 * np.sin(2 * np.pi * 120.0 * t) + 0.15 * np.sin(2 * np.pi * 180.0 * t)
    return loopable(buzz, 0.4)


_sfx_noise(0.065)  # what the replaced click, build place and remove clips drew, so the loops keep their random numbers
_sfx_noise(0.18 + 0.22)
save("loop_smelter", loop_smelter(), 0.6)
save("loop_drill", loop_drill(), 0.6)
save("loop_extractor", loop_extractor(), 0.6)
save("loop_solar", loop_solar(), 0.35)
save("loop_pole", loop_pole(), 0.25)

