"""The feel track: very low sounds that a phone's own speaker cannot play. Controllers whose app turns sound into feedback
(Razer Nexus with a Kishi Ultra) shake with them. See scripts/autoload/pad_feel.gd.

    python3 tools/feel.py
"""
import wave
from pathlib import Path

import numpy as np

OUT = Path(__file__).resolve().parent.parent / "audio"
RATE = 11025


def save(name, x):
    x = np.clip(x, -1, 1)
    with wave.open(str(OUT / name), "wb") as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(RATE)
        f.writeframes((x * 32000).astype("<i2").tobytes())


def noise(n, lo, hi, seed):      # goes round without a seam
    f = np.fft.rfftfreq(n, 1 / RATE)
    spec = np.where((f > lo) & (f < hi), 1.0, 0) * np.exp(2j * np.pi * np.random.default_rng(seed).random(len(f)))
    x = np.fft.irfft(spec, n)
    return x / np.abs(x).max()


t = np.arange(int(0.34 * RATE)) / RATE
save("feel/feel_thump.wav", np.sin(2 * np.pi * (36 * t + 5.0 * (1 - np.exp(-t * 14)))) * np.exp(-t * 9) * np.minimum(t * 400, 1) * np.minimum((t[-1] - t) * 60, 1) * 0.95)
t = np.arange(int(0.07 * RATE)) / RATE
save("feel/feel_tick.wav", np.sin(2 * np.pi * 78 * t) * np.sin(np.pi * t / t[-1]) * 0.8)
n = 2 * RATE
t = np.arange(n) / RATE
jolts = np.clip(noise(n, 2, 11, 1) * 1.6, 0, 1) ** 1.2
save("feel/feel_road.wav", noise(n, 34, 62, 2) * (0.35 + 0.65 * jolts) * 0.95)
save("feel/feel_slide.wav", np.sin(2 * np.pi * 64 * t) * (0.55 + 0.45 * np.sin(2 * np.pi * 17 * t)) * (0.8 + 0.2 * noise(n, 1, 6, 3)) * 0.8)
