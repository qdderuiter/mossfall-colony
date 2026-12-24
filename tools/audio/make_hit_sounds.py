"""Cuts the recorded pickaxe clips (#997) to one hit: 22050 Hz mono, loudest 50 ms matched to the former hit_rock.wav.
Needs numpy, soundfile and the recordings named in CLIPS (sources in docs/audio-credits.md), anywhere under one folder.
Run: python tools/audio/make_hit_sounds.py <recordings folder>  -> writes hit_*.wav into assets/audio/."""
import io, pathlib, subprocess, sys
import numpy as np
import soundfile as sf

SR = 22050
ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "audio"
KNOCK_COMMIT = "4e4d05dc"  # the last commit whose hit_rock.wav is the stone knock (bfh1_rock_hit_01)
LOUD_WINDOW = 0.05  # s, the loudness that is matched
RING_LEVEL = 0.75  # the metal recording's level against the knock's, before the limiter
CEILING = 0.95  # soft limiter
ONSET = 0.08  # of the peak: where the hit starts
FADE_OUT = 0.12  # s
PITCH_SEMITONES = 4.4  # at toughness 1, as HitSound plays it
PITCH_VARIATION = 0.3  # semitones
# clip: (recording, shortest hit_time of the deposits that play it, their toughness, has the stone knock under it)
CLIPS = {
    "hit_rock": ("rock_break_0", 0.45, 0.45, False),
    "hit_salt": ("bfh1_rock_breaking_01", 0.5, 0.5, False),
    "hit_coal": ("sfx100v2_stones_03", 0.6, 0.6, False),
    "hit_sulfur": ("Fantozzi-StoneL1", 0.6, 0.6, False),
    "hit_bauxite": ("boulder_drop_0", 0.7, 0.7, False),
    "hit_iron": ("metal_08", 0.8, 1.0, True),  # lithium plays it too and is the lower pitched of the two
    "hit_copper": ("bfh1_metal_falling_02", 0.8, 0.8, True),
    "hit_titanium": ("cast iron clangs - Marker #29", 1.1, 1.1, True),
    "hit_gold": ("cast iron clangs - Marker #17", 1.3, 1.3, True),
    "hit_uranium": ("cast iron clangs - Marker #20", 1.5, 1.5, True),
    "hit_crystal": ("bfh1_glass_breaking_03", 1.2, 1.2, False),
    "hit_plant": ("Fantozzi-SandL2", 0.35, 0.35, False),
    "hit_tree": ("impactwood15", 1.5, None, False),
    "hit_tree_palm": ("impactwood23", 1.5, None, False),
    "hit_thud": ("wood_hit_09", 0.45, None, False),  # never pitched; rock is the quickest deposit that has it
}


def loudness(x):
    n = int(LOUD_WINDOW * SR)
    power = np.convolve(np.pad(x, (0, n)) ** 2, np.ones(n) / n)
    return np.sqrt(power.max())


def load(folder, name):
    found = sorted(p for p in folder.rglob(name + ".*") if p.suffix in (".ogg", ".wav", ".flac", ".mp3"))
    if not found:  # qubodup's files are named <name>.mp3.flac
        found = sorted(folder.rglob(name + ".mp3.flac"))
    if not found:
        sys.exit(f"missing recording: {name}")
    x, sr = sf.read(found[0], always_2d=True)
    x = x.mean(axis=1)
    n = int(len(x) * SR / sr)
    spectrum = np.fft.rfft(x)[: n // 2 + 1]
    return np.fft.irfft(np.pad(spectrum, (0, n // 2 + 1 - len(spectrum))), n) * n / len(x)


def longest(hit_time, pitch_time):
    """Seconds of clip that, after the lowest pitch it plays at, still end within `hit_time`."""
    if pitch_time is None:  # trees and the thud are not lowered for toughness
        return hit_time * 2.0 ** (-PITCH_VARIATION / 12.0)
    toughness = min(max((pitch_time - 0.35) / (1.5 - 0.35), 0.0), 1.0)
    return hit_time * 2.0 ** (-(PITCH_SEMITONES * toughness + PITCH_VARIATION) / 12.0)


def cut(x, seconds):
    onset = max(0, int(np.argmax(np.abs(x) > ONSET * np.abs(x).max())) - 40)
    x = x[onset: onset + int(seconds * SR)].copy()
    fade = min(len(x) // 3, int(FADE_OUT * SR))
    x[-fade:] *= np.linspace(1, 0, fade) ** 2
    x[:20] *= np.linspace(0, 1, 20)
    return x


def fit(x, target):
    for _ in range(12):  # limit, then back to the target loudness
        x = np.tanh(x * target / loudness(x) / CEILING) * CEILING
    return x


def main():
    folder = pathlib.Path(sys.argv[1])
    old = subprocess.run(["git", "show", f"{KNOCK_COMMIT}:assets/audio/hit_rock.wav"], cwd=ROOT, check=True,
                         capture_output=True).stdout
    knock, _ = sf.read(io.BytesIO(old))
    target = loudness(knock)
    for clip, (recording, hit_time, pitch_time, knocked) in CLIPS.items():
        seconds = longest(hit_time, None if clip == "hit_thud" else pitch_time)
        x = cut(load(folder, recording), seconds)
        if knocked:
            mix = np.zeros(max(len(x), len(knock)))
            mix[: len(knock)] += knock / loudness(knock)
            mix[: len(x)] += RING_LEVEL * x / loudness(x)
            x = mix
        x = fit(x, target)
        sf.write(OUT / f"{clip}.wav", x, SR, subtype="PCM_16")
        centroid = (np.abs(np.fft.rfft(x)) * np.fft.rfftfreq(len(x), 1 / SR)).sum() / np.abs(np.fft.rfft(x)).sum()
        print(f"{clip:14} {len(x) / SR:.2f} s (limit {seconds:.2f})  peak {np.abs(x).max():.2f}  "
              f"loudest 50 ms {20 * np.log10(loudness(x) / target):+.1f} dB  centroid {centroid:.0f} Hz")
    print(f"old knock      {len(knock) / SR:.2f} s  peak {np.abs(knock).max():.2f}  loudest 50 ms {20 * np.log10(target):.1f} dBFS  "
          f"centroid {(np.abs(np.fft.rfft(knock)) * np.fft.rfftfreq(len(knock), 1 / SR)).sum() / np.abs(np.fft.rfft(knock)).sum():.0f} Hz")


if __name__ == "__main__":
    main()
