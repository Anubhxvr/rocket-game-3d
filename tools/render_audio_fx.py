#!/usr/bin/env python3
"""Round 16 offline cloud rush loop generator.

Synthesizes one seamless stereo 48 kHz OGG Vorbis loop for cloud fly-through.
No external samples: band-limited periodic noise plus low wind tone, deterministic
seed, short fade at the loop seam. Requires numpy and soundfile (same packages as
tools/generate_audio.py). Run:
  python3 tools/render_audio_fx.py
"""
import math
import os
import sys

import numpy as np
import soundfile as sf

SR = 48000
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "audio")
TWO_PI = 2.0 * math.pi


def periodic_noise(n, seed, lo, hi, slope=4.0):
    r = np.random.default_rng(seed)
    white = r.standard_normal(n)
    spec = np.fft.rfft(white)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    if lo <= 0.0:
        mask = 1.0 / (1.0 + (freqs / max(hi, 1.0)) ** slope)
    else:
        mask = 1.0 / (1.0 + (lo / np.maximum(freqs, 1e-6)) ** slope)
        mask *= 1.0 / (1.0 + (freqs / max(hi, 1.0)) ** slope)
    out = np.fft.irfft(spec * mask, n)
    std = float(np.std(out))
    return out / std if std > 0.0 else out


def gen_cloud_rush():
    dur = 2.4
    n = int(SR * dur)
    t = np.arange(n, dtype=np.float64) / SR
    # Periodic broadband rush layers. Integer-cycle tones keep the loop seamless.
    air_l = periodic_noise(n, 1601, 180.0, 5200.0, 3.0)
    air_r = periodic_noise(n, 1602, 180.0, 5200.0, 3.0)
    deep_l = periodic_noise(n, 1603, 30.0, 420.0, 4.0)
    deep_r = periodic_noise(n, 1604, 30.0, 420.0, 4.0)
    hiss_l = periodic_noise(n, 1605, 1600.0, 7500.0, 4.0)
    hiss_r = periodic_noise(n, 1606, 1600.0, 7500.0, 4.0)
    flutter = 1.0 + 0.18 * np.sin(TWO_PI * (1.0 / dur) * 2.0 * t) \
        + 0.10 * np.sin(TWO_PI * (1.0 / dur) * 5.0 * t + 0.6)
    wind_l = 0.10 * np.sin(TWO_PI * 85.0 * t) + 0.06 * np.sin(TWO_PI * 127.5 * t + 0.4)
    wind_r = 0.10 * np.sin(TWO_PI * 88.0 * t + 0.2) + 0.05 * np.sin(TWO_PI * 131.0 * t + 0.9)
    left = (0.62 * air_l + 0.46 * deep_l + 0.24 * hiss_l + wind_l) * flutter
    right = (0.62 * air_r + 0.46 * deep_r + 0.24 * hiss_r + wind_r) * flutter
    sig = np.stack([left, right], axis=1)
    sig -= np.mean(sig, axis=0, keepdims=True)
    peak = float(np.max(np.abs(sig)))
    if peak > 0.0:
        sig *= (10.0 ** (-3.0 / 20.0)) / peak
    # 4 ms cosine seam taper so the first and last samples meet near zero.
    k = max(4, int(SR * 0.004))
    ramp = 0.5 - 0.5 * np.cos(np.linspace(0.0, math.pi, k))
    sig[:k] *= ramp[:, None]
    sig[-k:] *= ramp[::-1, None]
    return sig


def main():
    os.makedirs(OUT, exist_ok=True)
    sig = gen_cloud_rush()
    path = os.path.join(OUT, "cloud_rush.ogg")
    with sf.SoundFile(path, mode="w", samplerate=SR, channels=2, format="OGG", subtype="VORBIS") as f:
        f.write(sig.astype(np.float32))
    print("CLOUD_RUSH bytes=%d duration=%.3f" % (os.path.getsize(path), len(sig) / float(SR)))
    return 0


if __name__ == "__main__":
    sys.exit(main())
