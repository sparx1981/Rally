"""Engine re-synthesis pipeline: real engine audio -> fitted parametric model -> clean loopable RPM bank.

Instead of cutting loops out of a recording (see prepare_recorded_audio.py), this FITS a model of the
engine and renders brand-new audio from it, so the shipped sound is a replica, not the recording.

Stages
  fetch     yt-dlp a URL to a wav (run on your own machine; blocked in some sandboxes)
  analyze   HPSS -> track the firing frequency (-> RPM) -> measure each engine order's level vs RPM
            (power vs coast, split by whether RPM is rising or falling) + a broadband noise floor
  render    additive synthesis + shaped noise -> pitch-locked, seamlessly loopable WAVs named like
            audio/recorded (<family>_<power|coast>_<band>.wav), plus model.json for a live synth
  validate  compare original vs replica band spectra
  selftest  build a synthetic engine sweep and run the whole chain on it (no network needed)

Requires: ffmpeg, numpy, scipy. Optional: yt-dlp (fetch), demucs + a CUDA GPU (--demucs).
Usage:  python tools/engine_resynth.py run URL_OR_FILE --cylinders 4 --out build/engine_bank
"""

import argparse
import json
import shutil
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np
from scipy.ndimage import median_filter
from scipy.signal import stft

RATE = 32000
RPM_BANDS = (950, 1800, 3200, 4700, 6400)  # keep in step with scripts/car/recorded_engine.gd
N_FFT, HOP = 4096, 512
MAX_ORDER_HZ = 7000.0
LOOP_SECONDS = 2.0
NOISE_GAIN = 0.7  # master level of the synthetic noise floor; lower it if the sound is still hissy
PHASE_JITTER = 0.2  # radians; 0 = perfect pulse train, large = buzzy organ tone
RPM_STEP = 250


# ---------------------------------------------------------------- IO
def fetch(url, out_dir):
    out_dir.mkdir(parents=True, exist_ok=True)
    subprocess.run([sys.executable, "-m", "yt_dlp", "-x", "--audio-format", "wav", "-o", str(out_dir / "source.%(ext)s"), url],
                   check=True)
    return out_dir / "source.wav"


def load_mono(path, rate=RATE):
    if shutil.which("ffmpeg") is None:
        sys.exit("ffmpeg not found on PATH. Windows: winget install Gyan.FFmpeg, then open a new terminal.")
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-ac", "1", "-ar", str(rate),
                          "-f", "f32le", "-"], check=True, capture_output=True).stdout
    return np.frombuffer(raw, dtype=np.float32).astype(np.float64)


def write_wav(path, x, rate=RATE):
    x = np.clip(x, -1, 1)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes((x * 32767).astype("<i2").tobytes())


def demucs_separate(path, out_dir):
    """Optional GPU stem split. 'other' keeps engine/exhaust best; still check by ear."""
    subprocess.run([sys.executable, "-m", "demucs", "-d", "cuda", "-n", "htdemucs", "--two-stems", "vocals",
                    "-o", str(out_dir), str(path)], check=True)
    hits = list(out_dir.rglob("no_vocals.wav"))
    if not hits:
        raise RuntimeError("demucs produced no stem")
    return hits[0]


# ---------------------------------------------------------------- analysis
def spectrogram(x):
    f, t, z = stft(x, RATE, nperseg=N_FFT, noverlap=N_FFT - HOP, window="hann", boundary=None)
    return f, t, np.abs(z)


def hpss(mag, kt=17, kf=31):
    """Median-filter HPSS: engine harmonics are steady in time, gravel/clicks are broad in frequency."""
    h = median_filter(mag, size=(1, kt))
    p = median_filter(mag, size=(kf, 1))
    return mag * h**2 / (h**2 + p**2 + 1e-12)


def track_firing_freq(harm, freqs, fmin, fmax, n_harm=10, max_jump=12):
    """Harmonic-sum salience per frame, then Viterbi so the contour cannot jump octaves."""
    cand = np.exp(np.arange(np.log(fmin), np.log(fmax), 0.005))
    df = freqs[1] - freqs[0]
    comp = np.log1p(harm / (np.median(harm) + 1e-9))
    sal = np.zeros((comp.shape[1], len(cand)))
    for k in range(1, n_harm + 1):
        pos = k * cand / df
        ok = pos < comp.shape[0] - 2
        lo = np.floor(pos[ok]).astype(int)
        fr = pos[ok] - lo
        v = comp[lo] * (1 - fr)[:, None] + comp[lo + 1] * fr[:, None]
        sal[:, ok] += (v / k**0.3).T
    sal = (sal - sal.mean(1, keepdims=True)) / (sal.std(1, keepdims=True) + 1e-9)
    n, m = sal.shape
    score = sal[0].copy()
    back = np.zeros((n, m), dtype=np.int32)
    shifts = np.arange(-max_jump, max_jump + 1)
    pen = 0.04 * np.abs(shifts)
    for i in range(1, n):
        stack = np.full((len(shifts), m), -1e9)
        for j, s in enumerate(shifts):
            a, b = max(0, -s), min(m, m - s)
            stack[j, a:b] = score[a + s:b + s] - pen[j]
        best = stack.argmax(0)
        back[i] = np.arange(m) + shifts[best]
        score = stack.max(0) + sal[i]
    path = np.zeros(n, dtype=int)
    path[-1] = score.argmax()
    for i in range(n - 1, 0, -1):
        path[i - 1] = back[i, path[i]]
    return cand[path], sal[np.arange(n), path]


def measure_orders(mag, freqs, f_half, n_orders):
    """Level (dB) at each half-crank order m*f_half from the HPSS spectrogram; peak within +-2 bins."""
    df = freqs[1] - freqs[0]
    n = mag.shape[1]
    out = np.full((n, n_orders), -120.0)
    for m in range(1, n_orders + 1):
        pos = np.round(m * f_half / df).astype(int)
        ok = (m * f_half < MAX_ORDER_HZ) & (pos + 2 < mag.shape[0])
        idx = np.clip(pos[:, None] + np.arange(-2, 3)[None, :], 0, mag.shape[0] - 1)
        pk = np.take_along_axis(mag.T, idx, 1).max(1)
        out[ok, m - 1] = 20 * np.log10(pk[ok] + 1e-9)
    return out


def noise_floor(mag, freqs, f_half, nb=24):
    """Broadband floor measured ONLY in the gaps between engine orders (half-way between m and m+1).

    A median over a whole band counts the engine's own dense harmonics as noise, which re-renders as hiss.
    """
    edges = np.geomspace(60, MAX_ORDER_HZ, nb + 1)
    df = freqs[1] - freqs[0]
    n_ord = int(MAX_ORDER_HZ / max(f_half.min(), 1.0))
    out = np.full((mag.shape[1], nb), -120.0)
    ms = np.arange(1, n_ord) + 0.5
    for i in range(mag.shape[1]):
        fm = ms * f_half[i]
        ok = fm < MAX_ORDER_HZ
        pos = np.round(fm[ok] / df).astype(int)
        idx = np.clip(pos[:, None] + np.arange(-1, 2)[None, :], 0, mag.shape[0] - 1)
        v = mag[idx, i].min(1)  # deepest point near the gap centre
        band = np.searchsorted(edges, fm[ok]) - 1
        for b in range(nb):
            sel = v[band == b]
            if len(sel):
                out[i, b] = 20 * np.log10(np.median(sel) + 1e-9)
    for b in range(nb):  # bands with no gap samples (very low rpm): borrow the next band up
        bad = out[:, b] <= -119
        if bad.any() and b + 1 < nb:
            out[bad, b] = out[bad, b + 1]
    return out, edges


def analyze(x, cylinders, rpm_range=(900, 7500), n_orders=None):
    cyl_half = cylinders / 2.0
    f_fire_lo, f_fire_hi = [r / 60.0 * cyl_half for r in rpm_range]
    freqs, times, mag = spectrogram(x)
    harm = hpss(mag)
    f_fire, conf = track_firing_freq(harm, freqs, f_fire_lo, f_fire_hi)
    rpm = f_fire * 120.0 / cylinders
    smooth = np.convolve(rpm, np.ones(5) / 5, mode="same")
    slope = np.gradient(smooth, times)  # rpm per second
    f_half = rpm / 60.0 / 2.0  # frequency of one half-crank order
    n_orders = n_orders or int(MAX_ORDER_HZ / (rpm_range[0] / 120.0))
    n_orders = min(n_orders, 160)
    levels = measure_orders(mag, freqs, f_half, n_orders)  # full spectrum: HPSS would drop the firing thumps
    floor_db, edges = noise_floor(mag, freqs, f_half)
    return dict(times=times, rpm=rpm, slope=slope, conf=conf, levels=levels, floor=floor_db,
                floor_edges=edges, cylinders=cylinders, n_orders=n_orders)


def fit_tables(a, slope_thr=250.0, min_frames=3):
    """Median order levels per RPM bin for power (rising RPM) and coast (falling RPM)."""
    grid = np.arange(RPM_STEP, 8001, RPM_STEP)
    ok = a["conf"] > 0.5
    tables, coverage = {}, {}
    for state, sel in (("power", a["slope"] > slope_thr), ("coast", a["slope"] < -slope_thr)):
        lv = np.full((len(grid), a["n_orders"]), np.nan)
        fl = np.full((len(grid), a["floor"].shape[1]), np.nan)
        have = np.zeros(len(grid), bool)
        for i, r in enumerate(grid):
            m = sel & ok & (np.abs(a["rpm"] - r) < RPM_STEP / 2)
            if m.sum() >= min_frames:
                lv[i] = np.median(a["levels"][m], 0)
                fl[i] = np.median(a["floor"][m], 0)
                have[i] = True
        tables[state], coverage[state] = (lv, fl), have
    for state, other in (("power", "coast"), ("coast", "power")):
        lv, fl = tables[state]
        if coverage[state].sum() < 3:  # not enough of this state in the clip: borrow, quieter
            lv, fl = tables[other][0] - 3.0, tables[other][1] - 3.0
            coverage[state] = coverage[other].copy()
        tables[state] = (_fill_rpm(lv, coverage[state], grid), _fill_rpm(fl, coverage[state], grid))
    return grid, tables, coverage


def _fill_rpm(t, have, grid):
    out = t.copy()
    if have.sum() < 2:
        return np.nan_to_num(out, nan=-120.0)
    for j in range(t.shape[1]):
        out[:, j] = np.interp(grid, grid[have], t[have, j])  # clamps to the measured range at the ends
    return out


# ---------------------------------------------------------------- synthesis
def render_loop(rpm, state, grid, tables, a, seed=0, seconds=LOOP_SECONDS):
    """One loop: every order is an exact whole number of cycles in the buffer, so it wraps with no seam."""
    rng = np.random.default_rng(seed)
    n = int(round(RATE * seconds))
    base_hz = RATE / n  # spacing of exactly-periodic frequencies
    f_half = int(round(rpm / 120.0 / base_hz)) * base_hz  # pitch-locked half-crank order (<0.01 Hz error)
    lv, fl = tables[state]
    row = np.array([np.interp(rpm, grid, lv[:, j]) for j in range(lv.shape[1])])
    t = np.arange(n) / RATE
    y = np.zeros(n)
    for m in range(1, len(row) + 1):
        f = m * f_half
        if f >= MAX_ORDER_HZ or row[m - 1] < -100:
            continue
        amp = 10 ** (row[m - 1] / 20) * 2  # scipy 'spectrum' scaling: sine of amplitude A peaks at A/2
        # slow, loop-periodic wobble keeps it alive without a pitch or seam artifact
        wob = 1 + 0.12 * np.sin(2 * np.pi * rng.integers(1, 6) / seconds * t + rng.uniform(0, 6.28))
        y += amp * wob * np.cos(2 * np.pi * f * t + rng.normal(0, PHASE_JITTER))
    # exactly-periodic noise: random-phase spectrum shaped by the measured floor, then irfft
    fl_row = np.array([np.interp(rpm, grid, fl[:, j]) for j in range(fl.shape[1])])
    fr = np.fft.rfftfreq(n, 1 / RATE)
    centres = np.sqrt(a["floor_edges"][:-1] * a["floor_edges"][1:])
    env = 10 ** (np.interp(np.log(np.maximum(fr, 1)), np.log(centres), fl_row) / 20)
    env[fr < 50] = 0
    # floor is a median (~0.83 of the rms |Z|); a Hann-STFT bin of white noise sigma is ~0.0191*sigma
    sigma_per_z = 1.0 / (np.sqrt(0.375 * N_FFT) / (N_FFT / 2))
    spec = env / 0.83 * sigma_per_z * np.exp(1j * rng.uniform(0, 2 * np.pi, len(fr))) * np.sqrt(n)
    y += np.fft.irfft(spec, n) * NOISE_GAIN
    return y, f_half * 120.0


def render_bank(grid, tables, a, out_dir, family, target_rms=0.17):
    out_dir.mkdir(parents=True, exist_ok=True)
    for state in ("power", "coast"):
        for i, band in enumerate(RPM_BANDS):
            y, _ = render_loop(band, state, grid, tables, a, seed=i + (7 if state == "coast" else 0))
            y *= target_rms / (np.sqrt(np.mean(y**2)) + 1e-12)  # match the level of audio/recorded
            peak = np.abs(y).max()
            if peak > 0.95:
                y *= 0.95 / peak
            write_wav(out_dir / f"{family}_{state}_{i}.wav", y)


def render_sweep(path, grid, tables, a, lo, hi, seconds=12.0, state="power"):
    """A continuous rpm run from the fitted model: the quickest way to judge it by ear."""
    n = int(RATE * seconds)
    rpm = np.linspace(lo, hi, n)
    lv, fl = tables[state]
    y = np.zeros(n)
    phase = np.cumsum(rpm / 120.0) * 2 * np.pi / RATE
    blk = 512
    for b0 in range(0, n, blk):
        b1 = min(n, b0 + blk)
        r = rpm[(b0 + b1) // 2]
        row = np.array([np.interp(r, grid, lv[:, j]) for j in range(lv.shape[1])])
        for m in range(1, len(row) + 1):
            if m * r / 120.0 >= MAX_ORDER_HZ or row[m - 1] < -100:
                continue
            y[b0:b1] += 10 ** (row[m - 1] / 20) * 2 * np.cos(m * phase[b0:b1] + 0.3 * m)
    rng = np.random.default_rng(3)
    centres = np.sqrt(a["floor_edges"][:-1] * a["floor_edges"][1:])
    hop, win = 1024, np.hanning(2048)
    sigma_per_z = 1.0 / (np.sqrt(0.375 * N_FFT) / (N_FFT / 2))
    fr = np.fft.rfftfreq(2048, 1 / RATE)
    for b0 in range(0, n - 2048, hop):
        r = rpm[b0 + 1024]
        flr = np.array([np.interp(r, grid, fl[:, j]) for j in range(fl.shape[1])])
        env = 10 ** (np.interp(np.log(np.maximum(fr, 1)), np.log(centres), flr) / 20)
        env[fr < 50] = 0
        spec = env / 0.83 * sigma_per_z * np.exp(1j * rng.uniform(0, 6.283, len(fr))) * np.sqrt(2048)
        y[b0:b0 + 2048] += np.fft.irfft(spec, 2048) * win * NOISE_GAIN
    y *= 0.17 / (np.sqrt(np.mean(y ** 2)) + 1e-12)
    write_wav(path, y * min(1.0, 0.95 / (np.abs(y).max() + 1e-12)))


def save_model(path, grid, tables, a, coverage):
    json.dump(dict(cylinders=a["cylinders"], rate=RATE, rpm_grid=grid.tolist(), rpm_bands=list(RPM_BANDS),
                   order_unit="multiples of rpm/120 Hz (half-crank orders); firing order = cylinders",
                   floor_edges_hz=a["floor_edges"].tolist(),
                   measured={s: coverage[s].tolist() for s in coverage},
                   order_db={s: np.round(tables[s][0], 1).tolist() for s in tables},
                   floor_db={s: np.round(tables[s][1], 1).tolist() for s in tables}),
              open(path, "w"))


# ---------------------------------------------------------------- validation
def band_spectrum(x, nb=32):
    z = np.abs(np.fft.rfft(x * np.hanning(len(x))))
    f = np.fft.rfftfreq(len(x), 1 / RATE)
    edges = np.geomspace(60, 8000, nb + 1)
    return np.array([20 * np.log10(np.sqrt(np.mean(z[(f >= lo) & (f < hi)] ** 2)) + 1e-9)
                     for lo, hi in zip(edges[:-1], edges[1:])])


def validate(x, a, out_dir, family, rpm_tol=250):
    """Compare the original near each band's RPM with the rendered loop (shape only: levels differ)."""
    rows = []
    for i, band in enumerate(RPM_BANDS):
        m = (np.abs(a["rpm"] - band) < rpm_tol) & (a["slope"] > 250) & (a["conf"] > 0.5)
        if m.sum() < 3:
            rows.append((band, None, "no source frames"))
            continue
        seg = np.concatenate([x[int(t * RATE) - N_FFT // 2:int(t * RATE) + N_FFT // 2]
                              for t in a["times"][m][:8]
                              if int(t * RATE) - N_FFT // 2 >= 0 and int(t * RATE) + N_FFT // 2 <= len(x)])
        with wave.open(str(out_dir / f"{family}_power_{i}.wav")) as w:
            rep = np.frombuffer(w.readframes(w.getnframes()), "<i2") / 32768.0
        s1, s2 = band_spectrum(seg[:N_FFT * 4]), band_spectrum(rep)
        s1, s2 = s1 - s1.mean(), s2 - s2.mean()
        d = s2 - s1
        edges = np.geomspace(60, 8000, 33)
        cen = np.sqrt(edges[:-1] * edges[1:])
        oct_txt = " ".join(f"{int(c)}Hz:{d[(cen >= c / 1.41) & (cen < c * 1.41)].mean():+.0f}"
                           for c in (125, 250, 500, 1000, 2000, 4000) if ((cen >= c / 1.41) & (cen < c * 1.41)).any())
        rows.append((band, float(np.sqrt(np.mean(d ** 2))), "replica-minus-source dB: " + oct_txt))
    return rows


# ---------------------------------------------------------------- self-test source
def synth_sweep(cylinders=4, seed=1):
    """Known-answer engine: 20 s throttle-on climb 1000->6500 rpm, 10 s lift-off back to 1500."""
    rng = np.random.default_rng(seed)
    n = RATE * 30
    t = np.arange(n) / RATE
    rpm = np.where(t < 20, 1000 + 5500 * (t / 20), 6500 - 5000 * ((t - 20) / 10))
    phase = 2 * np.pi * np.cumsum(rpm / 120.0) / RATE  # half-crank phase
    y = np.zeros(n)
    for m in range(1, 70):
        f = m * rpm / 120.0
        resonance = np.exp(-0.5 * ((np.log(f + 1) - np.log(900)) / 0.9) ** 2)
        firing = 1.0 if m % cylinders == 0 else 0.25
        a = firing * resonance / m**0.4 * np.where(f < MAX_ORDER_HZ, 1, 0) * (1 if t[0] >= 0 else 1)
        y += a * np.cos(m * phase + 0.3 * m)
    y *= 0.3 / np.abs(y).max()
    y *= np.where(t < 20, 1.0, 0.6)  # coast is quieter
    y += rng.normal(0, 0.012, n)
    for c in rng.uniform(0, 29, 60):  # gravel pings
        i = int(c * RATE)
        y[i:i + 200] += rng.normal(0, 0.15, 200) * np.exp(-np.arange(200) / 40)
    return y, rpm, t


def selftest(out_dir):
    x, true_rpm, t = synth_sweep()
    a = analyze(x, 4)
    est = np.interp(t, a["times"], a["rpm"])
    mid = (t > 1) & (t < 29)
    err = np.abs(est[mid] - true_rpm[mid]) / true_rpm[mid]
    print(f"RPM tracking: median error {np.median(err) * 100:.2f}%  95th pct {np.percentile(err, 95) * 100:.2f}%")
    grid, tables, cov = fit_tables(a)
    print("measured RPM bins  power:", int(cov["power"].sum()), " coast:", int(cov["coast"].sum()))
    render_bank(grid, tables, a, out_dir, "selftest")
    save_model(out_dir / "model.json", grid, tables, a, cov)
    for band, d, note in validate(x, a, out_dir, "selftest"):
        print(f"  band {band:>5} rpm: spectral distance {d if d is None else round(d, 1)} dB ({note})")
    return float(np.median(err))


# ---------------------------------------------------------------- CLI
def run(src, cylinders, out_dir, family, use_demucs):
    work = out_dir / "work"
    work.mkdir(parents=True, exist_ok=True)
    path = Path(src)
    if str(src).startswith("http"):
        path = fetch(src, work)
    if use_demucs:
        path = demucs_separate(path, work)
    x = load_mono(path)
    print(f"{len(x) / RATE:.1f}s loaded")
    a = analyze(x, cylinders)
    print(f"RPM seen: {a['rpm'].min():.0f}-{a['rpm'].max():.0f}, mean tracker confidence {a['conf'].mean():.2f}")
    grid, tables, cov = fit_tables(a)
    print("RPM bins measured  power:", int(cov["power"].sum()), " coast:", int(cov["coast"].sum()),
          "(coast is borrowed from power if the clip never lifts off)")
    render_bank(grid, tables, a, out_dir, family)
    lo, hi = np.percentile(a["rpm"], 2), np.percentile(a["rpm"], 98)
    render_sweep(out_dir / f"{family}_sweep.wav", grid, tables, a, lo, hi)
    for band in RPM_BANDS:
        if band < lo - 300 or band > hi + 300:
            print(f"  WARNING band {band} rpm is outside the clip's {lo:.0f}-{hi:.0f} rpm range: it is a copy of the nearest data, not real")
    save_model(out_dir / "model.json", grid, tables, a, cov)
    for band, d, note in validate(x, a, out_dir, family):
        print(f"  band {band:>5} rpm: spectral distance {d if d is None else round(d, 1)} dB ({note})")
    print(f"Wrote {family}_* wavs and model.json to {out_dir}. Listen before shipping.")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    r = sub.add_parser("run", help="fetch (if URL) -> analyze -> render -> validate")
    r.add_argument("source")
    r.add_argument("--cylinders", type=int, required=True, help="engine cylinders (4 for a flat-4 or inline-4)")
    r.add_argument("--out", type=Path, default=Path("build/engine_bank"))
    r.add_argument("--family", default="custom")
    r.add_argument("--demucs", action="store_true", help="GPU stem split first (needs demucs + CUDA)")
    s = sub.add_parser("selftest")
    s.add_argument("--out", type=Path, default=Path("build/engine_selftest"))
    args = p.parse_args()
    if args.cmd == "selftest":
        args.out.mkdir(parents=True, exist_ok=True)
        selftest(args.out)
    else:
        run(args.source, args.cylinders, args.out, args.family, args.demucs)


if __name__ == "__main__":
    main()
