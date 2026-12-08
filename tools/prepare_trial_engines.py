"""Build trial engine banks (audio/trial/<name>_{power,coast}_{0..4}.wav) from licensed WAV recordings.

The recordings are NOT in the repository (licence). Usage:
    python3 tools/prepare_trial_engines.py /path/to/wavs celica=celica_ramps.wav+celica_rev.wav ds3=ds3_onboard_start.wav+ds3_onboard_tarmac.wav

It reuses prepare_recorded_audio.py: find stretches of each recording where the engine passes the five bank RPMs
(rising = power, falling = coast), then pitch-stabilise and loop them exactly as the free recordings are.
Assumes a four-cylinder: the strongest firing line is the 2nd order of crank speed.
"""

import importlib.util
from pathlib import Path
import sys

import numpy as np
from scipy.io import wavfile
from scipy.signal import resample_poly, medfilt

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location("prep", HERE / "prepare_recorded_audio.py")
prep = importlib.util.module_from_spec(spec)
spec.loader.exec_module(prep)
RATE = prep.RATE
RPM = prep.RPM
_cache = {}


def load(folder, name):
    if name not in _cache:
        sr, x = wavfile.read(Path(folder) / name)
        x = x.astype(np.float64)
        x = x.mean(axis=1) if x.ndim > 1 else x
        x /= np.abs(x).max()
        _cache[name] = resample_poly(x, RATE, sr)
    return _cache[name]


prep.read_source = lambda folder, name: load(folder, name)   # engine_loop() looks sources up by name


def rpm_track(x, hop=0.05, win=0.25):
    """Crank speed (rev/s) and level per frame, from a harmonic comb over the first eight orders."""
    sr = 8000
    y = resample_poly(x, sr, RATE)
    n = int(win * sr)
    w = np.hanning(n)
    nfft = 16384
    freqs = np.fft.rfftfreq(nfft, 1 / sr)
    cand = np.arange(10.0, 120.0, 0.25)
    out_t, out_f, out_l = [], [], []
    for start in range(0, len(y) - n, int(hop * sr)):
        seg = y[start:start + n] * w
        mag = np.abs(np.fft.rfft(seg, nfft))
        mag = np.log1p(mag / (mag.max() + 1e-12) * 30.0)
        score = np.zeros(len(cand))
        for h, wt in ((1, 0.7), (2, 1.0), (3, 0.6), (4, 1.0), (6, 0.8), (8, 0.7)):
            idx = np.clip(np.round(cand * h / (freqs[1])).astype(int), 0, len(mag) - 1)
            # take the strongest bin within +/-1 to tolerate drift
            m = np.maximum(mag[idx], np.maximum(mag[np.clip(idx - 1, 0, len(mag) - 1)], mag[np.clip(idx + 1, 0, len(mag) - 1)]))
            score += wt * m
        out_t.append((start + n / 2) / sr)
        out_f.append(cand[int(np.argmax(score))])
        out_l.append(float(np.sqrt(np.mean(seg ** 2))))
    f = medfilt(np.array(out_f), 5)
    return np.array(out_t), f, np.array(out_l)


def pick(track, target_rpm, state, used, tol=0.12):
    t, f, lvl = track
    rpm = f * 60.0
    slope = np.gradient(rpm, t) / target_rpm        # relative change per second
    best, best_cost = None, 1e9
    for i in range(len(t)):
        if t[i] < 0.6 or t[i] > t[-1] - 0.6 or abs(rpm[i] - target_rpm) / target_rpm > tol:
            continue
        near = (t > t[i] - 0.53) & (t < t[i] + 0.53)
        if np.max(np.abs(rpm[near] - target_rpm)) / target_rpm > 2 * tol:
            continue
        if any(abs(t[i] - u) < 1.1 for u in used):
            continue
        s = slope[i]
        want = 1.0 if state == "power" else -1.0
        cost = abs(rpm[i] - target_rpm) / target_rpm * 3.0 + (0.0 if s * want > -0.02 else 2.0) + abs(s) * 0.4
        cost -= want * 0.3 * (lvl[i] - np.median(lvl[near])) / (np.median(lvl[near]) + 1e-9) * 0.0
        if cost < best_cost:
            best, best_cost = i, cost
    return best, best_cost


def build(folder, label, files, out):
    tracks = [(f, rpm_track(load(folder, f))) for f in files]
    for f, (t, fr, _) in tracks:
        print(f"{label}: {f} {t[-1]:.1f}s, crank {fr.min() * 60:.0f}-{fr.max() * 60:.0f} rpm (median {np.median(fr) * 60:.0f})")
    for state in ("power", "coast"):
        used = {f: [] for f, _ in tracks}
        for band, rpm in enumerate(RPM):
            best = None
            for f, tr in tracks:
                i, cost = pick(tr, rpm, state, used[f])
                if i is None:
                    i, cost = pick(tr, rpm, state, used[f], 0.3)   # a clip whose idle sits away from this band
                if i is not None and (best is None or cost < best[0]):
                    best = (cost, f, i, tr)
            if best is None:   # fall back to the other state rather than leaving a hole
                for f, tr in tracks:
                    i, cost = pick(tr, rpm, "coast" if state == "power" else "power", used[f])
                    if i is not None and (best is None or cost < best[0]):
                        best = (cost, f, i, tr)
            if best is None:
                print(f"  {state} {rpm}: NO WINDOW FOUND")
                continue
            cost, f, i, (t, fr, _) = best
            used[f].append(t[i])
            at = float(t[i])
            f2 = float(fr[i]) * 2.0    # firing line (2nd order) in Hz
            loop = prep.engine_loop(folder, (f, at, f2, 2), rpm)
            name = f"{label}_{state}_{band}.wav"
            edge = prep.write_wav(Path(out) / name, loop, 0.188)
            print(f"  {name}: {rpm} rpm from {f} t={at:.2f}s (clip rpm {fr[i] * 60:.0f}), loop step {edge:.4f}")


def main():
    folder = Path(sys.argv[1])
    out = HERE.parent / "audio" / "trial"
    out.mkdir(parents=True, exist_ok=True)
    for arg in sys.argv[2:]:
        label, files = arg.split("=")
        build(folder, label, files.split("+"), out)


if __name__ == "__main__":
    main()
