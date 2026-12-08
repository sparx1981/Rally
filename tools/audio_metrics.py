"""Objective tonal-balance check: octave-band energy of a candidate vs a reference recording (both RMS-matched).

    python3 tools/audio_metrics.py ref.wav cand.wav [cand2.wav ...]

Prints, per octave band, the reference level and each candidate's difference in dB, for the whole clip and for its quietest
and loudest quarters (a stand-in for idle/low revs and full-throttle high revs). Positive = candidate has MORE energy there.
It is a cheap, repeatable second opinion to the Gemini judge: 'muffled' shows up as large negative numbers from 2 kHz up,
'thin' as negative numbers below 250 Hz.
"""

import subprocess
import sys

import numpy as np
from scipy.signal import welch

BANDS = [(31, 63), (63, 125), (125, 250), (250, 500), (500, 1000), (1000, 2000), (2000, 4000), (4000, 8000)]
SR = 24000


def load(path):
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-ac", "1", "-ar", str(SR), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    x = np.frombuffer(raw, dtype=np.float32).astype(np.float64)
    return x / (np.sqrt(np.mean(x ** 2)) + 1e-12)


def band_levels(x):
    f, p = welch(x, SR, nperseg=8192)
    return np.array([10 * np.log10(p[(f >= lo) & (f < hi)].sum() + 1e-18) for lo, hi in BANDS])


def parts(x):
    """Whole clip, quietest and loudest quarter of 0.25 s frames."""
    n = int(SR * 0.25)
    frames = x[: len(x) // n * n].reshape(-1, n)
    order = np.argsort(np.sqrt((frames ** 2).mean(axis=1)))
    q = max(1, len(order) // 4)
    return {"all": x, "quiet": frames[order[:q]].ravel(), "loud": frames[order[-q:]].ravel()}


def main():
    ref = parts(load(sys.argv[1]))
    cands = [(p.rsplit("/", 1)[-1], parts(load(p))) for p in sys.argv[2:]]
    labels = [f"{lo}-{hi}" for lo, hi in BANDS]
    for part in ("all", "quiet", "loud"):
        r = band_levels(ref[part])
        r -= r.max()
        print(f"\n[{part}]  band Hz:      " + "".join(f"{l:>10s}" for l in labels))
        print(f"{'reference (dB below peak band)':34s}" + "".join(f"{v:10.1f}" for v in r))
        for name, c in cands:
            lv = band_levels(c[part])
            lv -= lv.max()
            d = lv - r
            print(f"{name[:34]:34s}" + "".join(f"{v:+10.1f}" for v in d) + f"   (rms err {np.sqrt(np.mean(d ** 2)):.1f} dB)")


if __name__ == "__main__":
    main()
