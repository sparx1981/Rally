"""DDSP-style neural engine synth, trained on one engine recording (runs on a CUDA GPU, or CPU slowly).

A small network maps (rpm, load) -> the level of every engine order + a noise-filter shape. Those drive a
differentiable synthesiser (harmonics at the tracked pitch + filtered noise). It is trained by making the
synthesised audio match the clip's multi-resolution spectrogram. Because the network only has to learn
"what does this engine's spectrum look like at this rpm", it works from tens of seconds of audio, unlike a
generic audio-generation model.

Needs engine_resynth.py in the same folder (it provides loading and the RPM tracker).
  pip install torch      (GPU: see https://pytorch.org, e.g. --index-url https://download.pytorch.org/whl/cu128)

  python engine_ddsp.py train SOURCE --cylinders 4 --family nn --out build\\engine_nn --steps 4000
Outputs: <family>_sweep.wav, <family>_<power|coast>_<0-4>.wav (same layout as audio/recorded),
         model_nn.json (per-rpm order levels + noise shape + phases, for a live synth), model_nn.pt
"""

import argparse
import json
import math
import sys
import time
from pathlib import Path

import numpy as np
import torch
import torch.nn as nn
import torch.nn.functional as F

sys.path.insert(0, str(Path(__file__).resolve().parent))
import engine_resynth as er  # noqa: E402

RATE = er.RATE
HOP = 160  # 200 control frames per second
M = 96  # half-crank orders modelled (as in engine_resynth)
NB = 64  # noise filter bands (linear, 0..RATE/2)
MAX_HZ = er.MAX_ORDER_HZ
TWO_PI = 2 * math.pi
OLA_SIGMA = math.sqrt(0.75)  # std of Hann-weighted overlap-add of unit white noise


def scale_fn(x):  # DDSP's bounded, exponentiated sigmoid: stable training for amplitudes
    return 2.0 * torch.sigmoid(x) ** math.log(10) + 1e-7


class EngineNet(nn.Module):
    def __init__(self, hidden=256, n_fourier=8):
        super().__init__()
        self.nf = n_fourier
        self.mlp = nn.Sequential(nn.Linear(2 + 2 * n_fourier, hidden), nn.SiLU(),
                                 nn.Linear(hidden, hidden), nn.SiLU(),
                                 nn.Linear(hidden, hidden), nn.SiLU())
        self.harm = nn.Linear(hidden, M)
        self.noise = nn.Linear(hidden, NB)
        self.phase = nn.Parameter(torch.tensor([0.3 * m for m in range(1, M + 1)], dtype=torch.float32))
        with torch.no_grad():
            self.harm.bias.fill_(-2.0)
            self.noise.bias.fill_(-4.0)

    def forward(self, rpm, load):  # [B,T] each -> amps [B,M,T], noise [B,NB,T]
        r = rpm / 8000.0
        k = torch.arange(1, self.nf + 1, device=rpm.device, dtype=rpm.dtype)
        ang = math.pi * r[..., None] * k
        x = torch.cat([r[..., None], load[..., None], torch.sin(ang), torch.cos(ang)], -1)
        z = self.mlp(x)
        return scale_fn(self.harm(z)).transpose(1, 2), scale_fn(self.noise(z)).transpose(1, 2)


def synth(net, rpm, load, noise_gain=1.0, amps=None, nz=None):
    """Differentiable synthesis. rpm/load are control-rate [B,T]; returns audio [B, T*HOP]."""
    if amps is None:
        amps, nz = net(rpm, load)
    B, T = rpm.shape
    n = T * HOP
    f_half = rpm / 120.0
    # drop orders above MAX_HZ at the control rate so they never alias
    orders = torch.arange(1, M + 1, device=rpm.device, dtype=rpm.dtype)[None, :, None]
    amps = amps * (orders * f_half[:, None, :] < MAX_HZ).to(amps.dtype)
    f_s = F.interpolate(f_half[:, None, :], size=n, mode="linear", align_corners=False)[:, 0]
    phi = torch.remainder(torch.cumsum(f_s.double() / RATE, 1) * TWO_PI, TWO_PI).float()  # double: long runs
    a_s = F.interpolate(amps, size=n, mode="linear", align_corners=False)
    harm = (a_s * torch.sin(orders * phi[:, None, :] + net.phase[None, :, None])).sum(1)
    return harm + noise_gain * filtered_noise(nz, n)


def filtered_noise(nz, n):
    """White noise shaped frame by frame by nz [B,NB,T]; overlap-add with a Hann window (sums to 1)."""
    B, _, T = nz.shape
    bins = 2 * HOP // 2 + 1
    H = F.interpolate(nz[:, None], size=(bins, T), mode="bilinear", align_corners=False)[:, 0]  # [B,bins,T]
    w = torch.randn(B, (T + 1) * HOP, device=nz.device)
    frames = w.unfold(1, 2 * HOP, HOP)  # [B,T,2*HOP]
    spec = torch.fft.rfft(frames, dim=-1) * H.transpose(1, 2)
    out = torch.fft.irfft(spec, n=2 * HOP, dim=-1) * torch.hann_window(2 * HOP, device=nz.device)
    y = F.fold(out.transpose(1, 2), output_size=(1, (T + 1) * HOP), kernel_size=(1, 2 * HOP), stride=(1, HOP))
    return y[:, 0, 0, :n]  # independent frames overlap-added with Hann weights: sigma x ~0.866 (see OLA_SIGMA)


def spectral_loss(y, x):
    loss = 0.0
    for nfft in (2048, 1024, 512, 256, 128):
        win = torch.hann_window(nfft, device=x.device)
        a = torch.stft(y, nfft, nfft // 4, window=win, return_complex=True).abs()
        b = torch.stft(x, nfft, nfft // 4, window=win, return_complex=True).abs()
        loss = loss + F.l1_loss(a, b) + F.l1_loss(torch.log(a + 1e-5), torch.log(b + 1e-5))
    return loss


# ---------------------------------------------------------------- data
def prepare(path, cylinders):
    x = er.load_mono(path)
    x = x / (np.abs(x).max() + 1e-9) * 0.9
    a = er.analyze(x, cylinders)
    nfr = len(x) // HOP
    t = np.arange(nfr) * HOP / RATE
    rpm = np.interp(t, a["times"], a["rpm"])
    slope = np.interp(t, a["times"], a["slope"])
    load = 1.0 / (1.0 + np.exp(-slope / 600.0))
    coast_frac = float((slope < -250).mean())
    return x[:nfr * HOP], rpm.astype(np.float32), load.astype(np.float32), coast_frac, a


def train(args):
    dev = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    print("device:", dev, torch.cuda.get_device_name(0) if dev.type == "cuda" else "(CPU: expect slow training)")
    x, rpm, load, coast_frac, a = prepare(args.source, args.cylinders)
    lo, hi = float(np.percentile(rpm, 2)), float(np.percentile(rpm, 98))
    print(f"{len(x) / RATE:.1f}s, rpm {lo:.0f}-{hi:.0f}, coast frames {coast_frac * 100:.0f}%")
    X, R, L = (torch.tensor(v, device=dev) for v in (x, rpm, load))
    net = EngineNet().to(dev)
    opt = torch.optim.AdamW(net.parameters(), lr=3e-3)
    sched = torch.optim.lr_scheduler.CosineAnnealingLR(opt, args.steps, 1e-4)
    seg = int(args.seg * RATE / HOP)
    t0 = time.time()
    for step in range(1, args.steps + 1):
        starts = np.random.randint(0, len(R) - seg, args.batch)
        r = torch.stack([R[s:s + seg] for s in starts])
        l = torch.stack([L[s:s + seg] for s in starts])
        target = torch.stack([X[s * HOP:(s + seg) * HOP] for s in starts])
        loss = spectral_loss(synth(net, r, l), target)
        opt.zero_grad()
        loss.backward()
        nn.utils.clip_grad_norm_(net.parameters(), 1.0)
        opt.step()
        sched.step()
        if step % max(1, args.steps // 10) == 0 or step == 1:
            print(f"step {step:>5}/{args.steps}  loss {loss.item():.3f}  {time.time() - t0:.0f}s")
    args.out.mkdir(parents=True, exist_ok=True)
    torch.save(dict(net=net.state_dict(), lo=lo, hi=hi, coast_frac=coast_frac), args.out / "model_nn.pt")
    export(net.cpu().eval(), args, lo, hi, coast_frac)


# ---------------------------------------------------------------- rendering / export
@torch.no_grad()
def params_at(net, rpm, load, lo, hi):
    """Net outputs at one rpm. Inputs are clamped to the trained range (no extrapolation by the MLP)."""
    r = torch.tensor([[min(max(rpm, lo), hi)]], dtype=torch.float32)
    a, nz = net(r, torch.tensor([[load]], dtype=torch.float32))
    return a[0, :, 0].numpy(), nz[0, :, 0].numpy()


@torch.no_grad()
def render_loop(net, rpm, load, lo, hi, seed, seconds=er.LOOP_SECONDS):
    """Exactly periodic loop: pitch-locked orders + circularly filtered noise."""
    rng = np.random.default_rng(seed)
    n = int(round(RATE * seconds))
    f_half = int(round(rpm / 120.0 / (RATE / n))) * (RATE / n)
    amps, nz = params_at(net, rpm, load, lo, hi)
    t = np.arange(n) / RATE
    ph = net.phase.detach().numpy()
    y = np.zeros(n)
    for m in range(1, M + 1):
        if m * f_half < MAX_HZ:
            y += amps[m - 1] * np.sin(TWO_PI * m * f_half * t + ph[m - 1])
    fr = np.fft.rfftfreq(n, 1 / RATE)
    env = np.interp(fr, np.linspace(0, RATE / 2, NB), nz)
    white = np.fft.rfft(rng.standard_normal(n))
    noise = np.fft.irfft(white * env, n) * OLA_SIGMA  # same level as the framed training path
    return y + noise


def export(net, args, lo, hi, coast_frac):
    out, fam = args.out, args.family
    # A: continuous sweep, the fastest way to judge it by ear
    secs = 12.0
    T = int(secs * RATE / HOP)
    rpm = torch.linspace(lo, hi, T)[None]
    with torch.no_grad():
        y = synth(net, rpm, torch.ones(1, T))[0].numpy()
    y *= 0.17 / (np.sqrt(np.mean(y ** 2)) + 1e-12)
    er.write_wav(out / f"{fam}_sweep.wav", y * min(1.0, 0.95 / (np.abs(y).max() + 1e-12)))
    # B: loopable bank in the same layout as audio/recorded
    has_coast = coast_frac > 0.03
    for state in ("power", "coast"):
        load, gain = (1.0, 1.0) if (state == "power" or not has_coast) else (0.0, 1.0)
        if state == "coast" and not has_coast:
            gain = 0.7  # the clip never lifts off the throttle: coast is power, 3 dB quieter
        for i, band in enumerate(er.RPM_BANDS):
            y = render_loop(net, float(band), load, lo, hi, seed=i + (7 if state == "coast" else 0)) * gain
            y *= 0.17 / (np.sqrt(np.mean(y ** 2)) + 1e-12)
            er.write_wav(out / f"{fam}_{state}_{i}.wav", y * min(1.0, 0.95 / (np.abs(y).max() + 1e-12)))
    for band in er.RPM_BANDS:
        if band < lo - 300 or band > hi + 300:
            print(f"  WARNING band {band} rpm is outside the trained {lo:.0f}-{hi:.0f} rpm range: "
                  "pitch is right but the timbre is copied from the nearest trained rpm")
    # C: tables for a live synth
    grid = np.arange(math.ceil(lo / 250) * 250, hi + 1, 250)
    tab = [params_at(net, float(g), 1.0, lo, hi) for g in grid]
    json.dump(dict(cylinders=args.cylinders, rate=RATE, rpm_grid=grid.tolist(), rpm_range=[lo, hi],
                   order_unit="multiples of rpm/120 Hz", phase=net.phase.detach().tolist(),
                   noise_band_hz=np.linspace(0, RATE / 2, NB).tolist(),
                   order_amp=[np.round(a, 5).tolist() for a, _ in tab],
                   noise_gain=[np.round(n, 5).tolist() for _, n in tab]),
              open(out / "model_nn.json", "w"))
    print(f"Wrote {fam}_sweep.wav, {fam}_* loops, model_nn.json to {out}")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    s = p.add_subparsers(dest="cmd", required=True)
    t = s.add_parser("train")
    t.add_argument("source", type=Path, help="wav/webm/mp3/... (anything ffmpeg reads)")
    t.add_argument("--cylinders", type=int, required=True)
    t.add_argument("--family", default="nn")
    t.add_argument("--out", type=Path, default=Path("build/engine_nn"))
    t.add_argument("--steps", type=int, default=4000)
    t.add_argument("--batch", type=int, default=8)
    t.add_argument("--seg", type=float, default=1.0, help="training segment length, seconds")
    args = p.parse_args()
    train(args)


if __name__ == "__main__":
    main()
