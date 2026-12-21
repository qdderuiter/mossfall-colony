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


def loopable_equal_power(x, fade):
    # equal-power crossfade preserves perceived loudness across noise loop seams
    n = int(fade * SR)
    t = np.linspace(0, np.pi * 0.5, n)
    head = x[:n] * np.sin(t) + x[-n:] * np.cos(t)
    return np.concatenate([head, x[n:-n]])


def water():
    # Keep shared rng stream aligned so insects, birds, footsteps and rain stay byte-identical.
    rng.standard_normal(int(10 * SR))
    # Issue #418 seed: isolates water's noise draw from the shared rng so other WAVs stay unchanged.
    water_rng = np.random.default_rng(418)
    loop_sec = 28.0
    fade_sec = 4.0
    raw_sec = loop_sec + fade_sec
    swell_base = 0.72  # floor of the macro set swell so troughs never drop to silence
    swell_depth = 0.28  # gentle variation between consecutive wave crests
    swell_phase = -0.6  # shifts the macro peak off the loop start/seam
    body_floor = 0.30  # steady shore ambience kept beneath the rolling wave crests
    body_depth = 0.70  # amplitude swung by each primary wave envelope
    body_shape = 1.6  # softens and widens troughs relative to crests
    foam_floor = 0.12  # faint wash remaining between breaking waves
    foam_depth = 0.88  # contrast of the receding foam burst
    foam_shape = 2.2  # sharpens foam slightly so it blooms briefly after the crest
    foam_phase = -0.7  # delays foam peak so wash trails the main wave roll
    foam_mix = 0.42  # balances brighter foam hiss softly beneath the deep wave body
    body_lowpass = 0.09  # upper cutoff for warm, low rolling wave energy
    body_highpass = 0.012  # subtracts sub-rumble below the audible swell band
    foam_lowpass = 0.22  # upper cutoff keeping foam airy without harsh hiss
    foam_highpass = 0.06  # trims low body from the foam band so layers stay distinct
    n = water_rng.standard_normal(int(raw_sec * SR))
    t = np.arange(len(n)) / SR
    # Envelope is periodic at loop_sec so the crossfade blends matching wave phases.
    phase = 2 * np.pi * t / loop_sec
    set_swell = swell_base + swell_depth * np.sin(phase + swell_phase)
    primary = 0.5 + 0.5 * np.sin(2 * phase)  # 14 s per rolling shore wave
    body_env = (body_floor + body_depth * (primary ** body_shape)) * set_swell
    foam_env = (foam_floor + foam_depth * (0.5 + 0.5 * np.sin(2 * phase + foam_phase)) ** foam_shape) * set_swell
    body = lowpass(n, body_lowpass) - lowpass(n, body_highpass)
    foam = lowpass(n, foam_lowpass) - lowpass(n, foam_highpass)
    return loopable_equal_power(body * body_env + foam * foam_env * foam_mix, fade_sec)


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


def step(bright, thump, dur=0.14, surface_rng=None):
    # Soft organic footstep (#417): bandpass-filtered noise puff + gentle low noise heel tap.
    # No sinusoidal tone/resonance (removes hollow/metallic trashcan ringing).
    src_rng = surface_rng if surface_rng is not None else rng
    n = src_rng.standard_normal(int(dur * SR))
    t = np.arange(len(n)) / SR
    # Smooth soft attack (no instant hard transient) and organic exponential decay.
    attack_k = 0.010  # ~10 ms soft onset
    env = (1.0 - np.exp(-t / attack_k)) * np.exp(-t * 32.0)
    # Bandpass noise body for scuff/crunch texture (no DC offset or sub-boom).
    body = lowpass(n, bright) - lowpass(n, bright * 0.18)
    # Subtle heel weight made from heavily low-passed noise (never a sine wave).
    heel_n = src_rng.standard_normal(len(n))
    heel_env = (1.0 - np.exp(-t / 0.008)) * np.exp(-t * 42.0)
    heel = (lowpass(heel_n, 0.06) - lowpass(heel_n, 0.008)) * heel_env * thump * 1.4
    out = body * env + heel
    out -= np.mean(out)
    # Soft fade-out tail so every clip ends strictly near zero.
    tail = min(int(0.012 * SR), len(out))
    if tail > 0:
        out[-tail:] *= np.linspace(1.0, 0.0, tail)
    return out


os.makedirs(OUT, exist_ok=True)
save("wind", wind(), 0.7)
save("water", water(), 0.7)
save("insects", insects(), 0.35)
for k in range(3):
    save("bird_%d" % k, bird(k), 0.5)
# Keep shared rng stream aligned for rain() below.
for _name, _b, _th in [("dust", 0.25, 0.4), ("grass", 0.45, 0.15), ("rock", 0.8, 0.5), ("sand", 0.15, 0.3)]:
    for _v in range(3):
        noise(0.16)
# Footsteps (#417) use an isolated RNG so all other WAVs stay byte-identical.
step_rng = np.random.default_rng(417)
for name, b, th in [("dust", 0.22, 0.35), ("grass", 0.38, 0.15), ("rock", 0.52, 0.42), ("sand", 0.16, 0.28)]:
    for v in range(3):
        save("step_%s_%d" % (name, v), step(b * (0.90 + 0.08 * v), th, dur=0.14 + 0.01 * v, surface_rng=step_rng), peak=0.65)
save("rain", rain(), 0.5)  # last, so the clips above keep their random numbers

# Extended adaptive ambience loops (#216): dedicated RNG so existing WAV bytes stay deterministic.
rng_ext = np.random.default_rng(11)


def birds_loop():
    sec = 9.0
    x = lowpass(rng_ext.standard_normal(int(sec * SR)), 0.06) * 0.015
    spots = [(0.6, 0), (2.4, 1), (4.5, 2), (6.7, 0)]
    for offset, variant in spots:
        call = bird(variant) * (0.65 + 0.1 * variant)
        start = int(offset * SR)
        end = min(start + len(call), len(x))
        x[start:end] += call[: end - start]
    return loopable(x, 1.0)


def crickets_loop():
    sec = 6.0
    t = np.arange(int(sec * SR)) / SR
    pulse_a = np.maximum(0.0, np.sin(2 * np.pi * 16.0 * t)) ** 4 * (0.5 + 0.5 * np.sin(2 * np.pi * t / 2.5))
    pulse_b = np.maximum(0.0, np.sin(2 * np.pi * 14.5 * t + 1.3)) ** 4 * (0.5 + 0.5 * np.cos(2 * np.pi * t / 3.0))
    voice_a = np.sin(2 * np.pi * 4120.0 * t) * pulse_a
    voice_b = np.sin(2 * np.pi * 4360.0 * t) * pulse_b * 0.75
    return loopable(voice_a + voice_b, 0.75)


def storm_loop():
    sec = 10.0
    n = rng_ext.standard_normal(int(sec * SR))
    t = np.arange(len(n)) / SR
    gust = lowpass(n, 0.07) * (0.55 + 0.45 * np.sin(2 * np.pi * t / 4.2))
    rumble_noise = lowpass(lowpass(n, 0.012), 0.012)
    thunder_env = np.exp(-((t - 3.2) ** 2) / 0.9) + 0.75 * np.exp(-((t - 7.4) ** 2) / 1.3)
    sub = (np.sin(2 * np.pi * 58.0 * t) * 0.4 + rumble_noise * 1.8) * (0.25 + 0.95 * thunder_env)
    return loopable(gust * 0.45 + sub, 1.5)


save("birds", birds_loop(), 0.5)
save("crickets", crickets_loop(), 0.35)
save("storm", storm_loop(), 0.75)

# UI and positional machine sound set (#217): dedicated RNG so existing WAV bytes stay deterministic.
rng_sfx = np.random.default_rng(217)


def _sfx_noise(sec):
    return rng_sfx.standard_normal(int(sec * SR))


def _tone(freq, dur, attack=0.004, decay=20.0):
    t = np.arange(int(dur * SR)) / SR
    env = np.minimum(1.0, t / max(attack, 1e-5)) * np.exp(-t * decay)
    return np.sin(2 * np.pi * freq * t) * env


def ui_hover():
    return _tone(980.0, 0.045, attack=0.003, decay=70.0) * 0.7 + _tone(1470.0, 0.045, attack=0.003, decay=90.0) * 0.25


def ui_click():
    t = np.arange(int(0.065 * SR)) / SR
    body = np.sin(2 * np.pi * (620.0 * np.exp(-t * 18.0) + 240.0) * t) * np.exp(-t * 55.0)
    tick = lowpass(_sfx_noise(0.065), 0.5) * np.exp(-t * 95.0) * 0.35
    return body + tick


def ui_back():
    t = np.arange(int(0.09 * SR)) / SR
    f = np.linspace(520.0, 290.0, len(t))
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 32.0)


def build_open():
    a = _tone(392.0, 0.10, attack=0.006, decay=22.0)
    b = _tone(587.33, 0.12, attack=0.006, decay=20.0)
    out = np.zeros(int(0.16 * SR))
    out[: len(a)] += a * 0.7
    s = int(0.04 * SR)
    out[s : s + len(b)] += b * 0.8
    return out


def build_close():
    a = _tone(523.25, 0.09, attack=0.005, decay=26.0)
    b = _tone(349.23, 0.12, attack=0.005, decay=22.0)
    out = np.zeros(int(0.16 * SR))
    out[: len(a)] += a * 0.65
    s = int(0.04 * SR)
    out[s : s + len(b)] += b * 0.75
    return out


def build_focus():
    return _tone(740.0, 0.04, attack=0.002, decay=75.0)


def build_pick():
    t = np.arange(int(0.09 * SR)) / SR
    snap = np.sin(2 * np.pi * 520.0 * t) * np.exp(-t * 45.0) * 0.6
    ring = np.sin(2 * np.pi * 1040.0 * t) * np.exp(-t * 32.0) * 0.45
    return snap + ring


def build_place():
    dur = 0.18
    t = np.arange(int(dur * SR)) / SR
    thud = np.sin(2 * np.pi * (145.0 * np.exp(-t * 20.0) + 52.0) * t) * np.exp(-t * 22.0)
    clack = lowpass(_sfx_noise(dur), 0.35) * np.exp(-t * 42.0) * 0.55
    return thud * 0.9 + clack


def build_remove():
    dur = 0.22
    t = np.arange(int(dur * SR)) / SR
    n = _sfx_noise(dur)
    whoosh = (lowpass(n, 0.45) - lowpass(n, 0.08)) * np.sin(np.pi * t / dur) ** 1.4
    drop = np.sin(2 * np.pi * np.cumsum(np.linspace(260.0, 95.0, len(t))) / SR) * np.exp(-t * 14.0) * 0.35
    return whoosh * 0.8 + drop


def build_error():
    dur = 0.18
    t = np.arange(int(dur * SR)) / SR
    low = (np.sin(2 * np.pi * 165.0 * t) + 0.5 * np.sin(2 * np.pi * 196.0 * t)) * np.exp(-t * 18.0)
    gate = np.where((t < 0.075) | (t > 0.09), 1.0, 0.25)
    return low * gate


def goal_chime():
    # Warm rising major triad arpeggio (D5 -> F#5 -> A5 -> D6)
    notes = [(587.33, 0.0, 0.45), (739.99, 0.09, 0.45), (880.0, 0.18, 0.50), (1174.66, 0.27, 0.60)]
    out = np.zeros(int(0.92 * SR))
    for freq, start_s, dur in notes:
        s = int(start_s * SR)
        tone = _tone(freq, dur, attack=0.008, decay=6.5) + 0.3 * _tone(freq * 2.0, dur, attack=0.008, decay=11.0)
        end = min(s + len(tone), len(out))
        out[s:end] += tone[: end - s] * 0.6
    return out


def alert_chime():
    # Distinct soft two-tone notification pulse (E5 -> B4)
    out = np.zeros(int(0.46 * SR))
    a = _tone(659.25, 0.20, attack=0.01, decay=11.0)
    b = _tone(493.88, 0.26, attack=0.01, decay=9.0)
    out[: len(a)] += a * 0.75
    s = int(0.16 * SR)
    out[s : s + len(b)] += b * 0.85
    return out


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


save("ui_hover", ui_hover(), 0.45)
save("ui_click", ui_click(), 0.65)
save("ui_back", ui_back(), 0.55)
save("build_open", build_open(), 0.6)
save("build_close", build_close(), 0.55)
save("build_focus", build_focus(), 0.45)
save("build_pick", build_pick(), 0.6)
save("build_place", build_place(), 0.75)
save("build_remove", build_remove(), 0.65)
save("build_error", build_error(), 0.6)
save("goal_chime", goal_chime(), 0.7)
save("alert_chime", alert_chime(), 0.6)
save("loop_smelter", loop_smelter(), 0.6)
save("loop_drill", loop_drill(), 0.6)
save("loop_extractor", loop_extractor(), 0.6)
save("loop_solar", loop_solar(), 0.35)
save("loop_pole", loop_pole(), 0.25)

