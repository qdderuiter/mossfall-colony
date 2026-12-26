"""Converts the owner's picked recordings (#1017) into the game's short sounds, ambience loops and day music.
Short sounds: one sound, 22050 Hz mono, soft limiter, loudest 50 ms matched to the clip it replaces.
Loops: 22050 Hz mono, RMS matched to the loop it replaces, seam crossfaded. Day music: stereo, -24 dB RMS.
Needs numpy, soundfile and the recordings named below (sources in docs/audio-credits.md), anywhere under one folder.
Run: python tools/audio/make_picked_sounds.py <recordings folder>  -> writes into assets/audio/."""
import io, pathlib, subprocess, sys
import numpy as np
import soundfile as sf

from make_hit_sounds import SR, ROOT, OUT, loudness, load

BASE_COMMIT = "db6236db"  # the last commit with the generated clips these are matched to
CEILING = 0.95  # soft limiter
STEP_CEILING = 0.8  # the footstep checks allow a peak of 0.85
ONSET = 0.08  # of the peak: where a sound starts
TAIL = 0.02  # of the peak: where it has died away
FADE_IN = 0.001  # s
FADE_OUT = 0.03  # s
LOOP_SOURCE_SECONDS = 24.0  # as much of a long recording as the owner heard
DISTANT_CUTOFF = 2500.0  # Hz, second-order low-pass that makes insects and seagulls sound far off
MUSIC_RMS_DB = -24.0

# clip: (recording, longest seconds, clip it is matched to)
SHORT = {
    "pickup": ("Item Pickup", 0.4, "pickup"),
    "build_place": ("dropLeather", 0.3, "build_place"),
    "build_close": ("bookClose", 0.2, "build_close"),
    "build_remove": ("wood_breaking_02", 0.42, "build_remove"),
    "build_open": ("open_001", 0.16, "build_open"),
    "build_error": ("error_006", 0.2, "build_error"),
    "ui_hover": ("tick_004", 0.045, "ui_hover"),
    "build_focus": ("rollover2", 0.05, "build_focus"),
    "build_pick": ("switch1", 0.09, "build_pick"),
    "ui_click": ("click2", 0.065, "ui_click"),
    "ui_back": ("switch9", 0.09, "ui_back"),
    "goal_chime": ("Chime_Confirm", 0.92, "goal_chime"),
    "alert_chime": ("alarm_0", 0.66, "alert_chime"),
    "alert_strip": ("retro_beep_03", 0.35, "old_alert_strip"),
    "scanner_find": ("synth_beep_02", 0.15, "old_scanner_find"),
}
STEPS = {
    "dust": ["footstep03", "footstep05", "footstep08"],
    "grass": ["rustle09", "rustle10", "rustle17"],
    "rock": ["Fantozzi-StoneL2", "Fantozzi-StoneL3", "Fantozzi-StoneR2"],
    "sand": ["Fantozzi-SandL2", "Fantozzi-SandR1", "Fantozzi-SandR3"],
}
# `footstep05` booms at one pitch, which the footstep check counts as ringing: dip it there.
DIPS = {"footstep05": (260.0, -4.0)}  # (Hz, dB), one octave wide
SCAN_SECONDS = 1.2  # Scanner.RING_DURATION
SCAN_FADE = 0.35  # s
# loop: (recording, crossfade seconds, times it is repeated, low-pass, loop it is matched to)
LOOPS = {
    "rain": ("2", 2.0, 1, False, "rain"),
    "storm": ("wind1", 2.0, 1, False, "storm"),
    "water": ("sfx100v2_loop_water_02", 1.5, 3, False, "water"),  # 8.7 s, and #418 wants 20 s
    "birds": ("Forest_Ambience", 2.0, 1, False, "birds"),
    "crickets": ("crickets_1", 1.0, 1, False, "crickets"),
    "insects": ("09_Night_River_Crickets_Frogs", 2.0, 1, True, "crickets"),  # plays as a share of the crickets
}
GULLS = {"bird_1": "Seagull Ambient 7", "bird_2": "Seagull Ambient 6"}


def dipped(x, hz, db):
    """`x` with a bell-shaped cut of `db` around `hz`."""
    n = 2 * len(x)
    f = np.maximum(np.fft.rfftfreq(n, 1.0 / SR), 1.0)
    gain = 10.0 ** (db / 20.0 * np.exp(-0.5 * (np.log2(f / hz) / 0.5) ** 2))
    return np.fft.irfft(np.fft.rfft(x, n) * gain, n)[: len(x)]


def committed(name):
    blob = subprocess.run(["git", "show", f"{BASE_COMMIT}:assets/audio/{name}.wav"], cwd=ROOT, check=True,
                          capture_output=True).stdout
    return sf.read(io.BytesIO(blob))[0]


def old_tone(name):
    """The two tones the scanner and the alert strip generated in code, as they were."""
    if name == "old_alert_strip":
        t = np.arange(int(SR * 0.35)) / SR
        return np.sin(2 * np.pi * 660.0 * t) * (1 - np.arange(len(t)) / len(t)) ** 2 * 12000 / 32767
    if name == "old_scanner_find":
        t = np.arange(int(SR * 0.14)) / SR
        env = np.clip(t / 0.006, 0, 1) * (1 - np.arange(len(t)) / len(t))
        wave = np.sin(2 * np.pi * 784 * t) * np.exp(-22 * t) + 0.28 * np.sin(2 * np.pi * 1568 * t) * np.exp(-36 * t)
        return wave * env * 12000 / 32767
    t = np.arange(int(SR * 0.22)) / SR
    frac = np.arange(len(t)) / len(t)
    phase = np.cumsum(2 * np.pi * (310 + 180 * frac) / SR)
    env = np.clip(t / 0.006, 0, 1) * np.exp(-9.5 * t) * (1 - frac)
    return (np.sin(phase) + 0.25 * np.sin(2 * phase)) * env * 12000 / 32767


def rms(x):
    return np.sqrt(np.mean(x ** 2))


def fit(x, target, measure, ceiling=CEILING):
    for _ in range(12):  # limit, then back to the target loudness
        x = np.tanh(x * target / measure(x) / ceiling) * ceiling
    return x


def faded(x, fade_in, fade_out):
    x = x.copy()
    n, m = max(2, int(fade_in * SR)), max(2, min(len(x) // 3, int(fade_out * SR)))
    x[:n] *= np.linspace(0, 1, n)
    x[-m:] *= np.linspace(1, 0, m) ** 2
    return x


def one_sound(x, longest):
    level = np.abs(x) / np.abs(x).max()
    onset = max(0, int(np.argmax(level > ONSET)) - 40)
    end = len(x) - int(np.argmax(level[::-1] > TAIL))
    return x[onset: min(end, onset + int(longest * SR))]


def lowpass(x):
    """Circular, so a loop stays seamless."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(np.fft.rfft(x) / np.sqrt(1 + (f / DISTANT_CUTOFF) ** 4), len(x))


def joined(a, b, n):
    """`b` after `a`, over an equal-power crossfade of `n` samples."""
    t = np.linspace(0, np.pi / 2, n)
    return np.concatenate([a[:-n], a[-n:] * np.cos(t) + b[:n] * np.sin(t), b[n:]])


def looped(x, seconds):
    """Folds the tail over the head, so the last sample runs on into the first."""
    n = int(seconds * SR)
    t = np.linspace(0, np.pi / 2, n)
    return np.concatenate([x[:n] * np.sin(t) + x[-n:] * np.cos(t), x[n:-n]])


def write(name, x):
    sf.write(OUT / f"{name}.wav", x, SR, subtype="PCM_16")
    spectrum = np.abs(np.fft.rfft(x))
    centroid = (spectrum * np.fft.rfftfreq(len(x), 1 / SR)).sum() / spectrum.sum()
    print(f"{name:14} {len(x) / SR:5.2f} s  peak {np.abs(x).max():.2f}  loudest 50 ms {20 * np.log10(loudness(x)):6.1f}  "
          f"RMS {20 * np.log10(rms(x)):6.1f} dBFS  centroid {centroid:5.0f} Hz  seam step {abs(x[0] - x[-1]):.4f}")


def day_music(folder):
    found = sorted(folder.rglob("daydream.mp3"))
    if not found:
        sys.exit("missing recording: daydream")
    x, sr = sf.read(found[0], always_2d=True)
    x = x * 10 ** (MUSIC_RMS_DB / 20) / rms(x)
    x = np.tanh(x / CEILING) * CEILING
    n = int(0.02 * sr)
    x[:n] *= np.linspace(0, 1, n)[:, None]
    x[-n:] *= np.linspace(1, 0, n)[:, None]
    with sf.SoundFile(OUT / "music" / "day.ogg", "w", sr, x.shape[1], format="OGG", subtype="VORBIS") as f:
        for start in range(0, len(x), sr):  # libsndfile can crash on one large Vorbis write
            f.write(x[start: start + sr])
    print(f"music/day.ogg  {len(x) / sr:.1f} s  RMS {20 * np.log10(rms(x)):.1f} dBFS  peak {np.abs(x).max():.2f}")


def main():
    folder = pathlib.Path(sys.argv[1])
    for clip, (recording, longest, reference) in SHORT.items():
        old = old_tone(reference) if reference.startswith("old_") else committed(reference)
        x = faded(one_sound(load(folder, recording), longest), FADE_IN, FADE_OUT)
        write(clip, fit(x, loudness(old), loudness))
    for surface, recordings in STEPS.items():
        for i, recording in enumerate(recordings):
            x = one_sound(load(folder, recording), 0.3)
            if recording in DIPS:
                x = dipped(x, *DIPS[recording])
            x = faded(x, 0.003, FADE_OUT)
            write(f"step_{surface}_{i}", fit(x, loudness(committed(f"step_{surface}_{i}")), loudness, STEP_CEILING))
    x = faded(one_sound(load(folder, "hovermobile_sfx_"), SCAN_SECONDS), 0.03, SCAN_FADE)
    write("scanner_pulse", fit(x, loudness(old_tone("old_scanner_pulse")), loudness))
    for name, (recording, fade, repeats, distant, reference) in LOOPS.items():
        source = load(folder, recording)[: int(LOOP_SOURCE_SECONDS * SR)]
        x = source
        for _ in range(repeats - 1):
            x = joined(x, source, int(fade * SR))
        x = looped(x, fade)
        if distant:
            x = lowpass(x)
        x = fit(x, rms(committed(reference)), rms)
        write(name, x)
        if name == "birds":
            birdsong = rms(x)
    for name, recording in GULLS.items():
        call = one_sound(load(folder, recording), 2.0)
        call = lowpass(np.pad(call, (0, SR // 20)))
        write(name, fit(faded(call, FADE_IN, FADE_OUT), birdsong, rms))
    day_music(folder)


if __name__ == "__main__":
    main()
