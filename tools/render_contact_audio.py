#!/usr/bin/env python3
"""Round 17 offline contact SFX generator.

Fixed seeds, numpy + stdlib wave only. No downloads. Writes 12 mono 48 kHz
16-bit PCM WAV files and a hash manifest. All files stay below -2.5 dBFS peak
and have a near-zero DC offset.
Run: python3 tools/render_contact_audio.py [--out-dir DIR]
"""
import argparse
import hashlib
import json
import os
import sys
import wave

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_OUT = os.path.join(ROOT, "assets", "audio")
MANIFEST_NAME = "contact_audio_manifest.json"
SR = 48000
# slug -> (seed, duration, low_hz, high_hz, noise amount, knock amount)
SPECS = [
    ("pad", 1711, 0.45, 42.0, 2600.0, 0.55, 0.55),
    ("touchdown_soft", 1712, 0.30, 55.0, 1800.0, 0.45, 0.35),
    ("touchdown_hard", 1713, 0.38, 48.0, 3200.0, 0.55, 0.70),
    ("deck_crash", 1714, 0.50, 38.0, 5200.0, 0.75, 0.85),
    ("wrong_platform_contact", 1715, 0.36, 60.0, 2400.0, 0.40, 0.50),
    ("platform_edge_scrape", 1716, 0.34, 85.0, 4200.0, 0.65, 0.30),
    ("water_splash", 1717, 0.45, 70.0, 3800.0, 0.85, 0.20),
    ("terrain_impact", 1718, 0.46, 40.0, 2800.0, 0.65, 0.80),
    ("structure_part_impact", 1719, 0.42, 52.0, 4600.0, 0.55, 0.75),
    ("high_speed_impact", 1720, 0.45, 32.0, 6000.0, 0.80, 0.95),
    ("docking_soft", 1721, 0.26, 110.0, 2200.0, 0.22, 0.35),
    ("docking_hard", 1722, 0.34, 78.0, 3000.0, 0.34, 0.55),
]


def band_noise(rng, n, lo, hi):
    white = rng.standard_normal(n)
    spec = np.fft.rfft(white)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    mask = 1.0 / (1.0 + (lo / np.maximum(freqs, 1e-6)) ** 3.0)
    mask *= 1.0 / (1.0 + (freqs / max(hi, 1.0)) ** 2.5)
    out = np.fft.irfft(spec * mask, n)
    std = float(np.std(out))
    return out / std if std > 0.0 else out


def gen(spec):
    slug, seed, dur, low_hz, high_hz, noise_amt, knock_amt = spec
    rng = np.random.default_rng(int(seed))
    n = int(SR * dur)
    t = np.arange(n, dtype=np.float64) / SR
    attack = np.clip(t / 0.006, 0.0, 1.0)
    decay = np.exp(-t / (dur * 0.30))
    env = attack * decay
    low = np.sin(2.0 * np.pi * low_hz * t + 0.4 * np.sin(2.0 * np.pi * 3.0 * t))
    low += 0.45 * np.sin(2.0 * np.pi * low_hz * 1.52 * t)
    knock = low * knock_amt
    noise = band_noise(rng, n, low_hz * 2.0, high_hz) * noise_amt
    tail = np.clip((dur - t) / (dur * 0.35), 0.0, 1.0)
    sig = (knock + noise) * env * tail
    # Gentle saturation to keep transients but bound peaks.
    sig = np.tanh(sig * 1.15)
    sig -= float(np.mean(sig))
    peak = float(np.max(np.abs(sig)))
    target = 10.0 ** (-3.0 / 20.0)
    if peak > 0.0:
        sig *= target / peak
    # 5 ms cosine fade at both ends, near-zero start/end.
    k = max(4, int(SR * 0.005))
    ramp = 0.5 - 0.5 * np.cos(np.linspace(0.0, np.pi, k))
    sig[:k] *= ramp
    sig[-k:] *= ramp[::-1]
    dc = abs(float(np.mean(sig)))
    return np.clip(sig, -1.0, 1.0), dc


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out-dir", default=DEFAULT_OUT)
    args = ap.parse_args()
    out = os.path.abspath(args.out_dir)
    os.makedirs(out, exist_ok=True)
    rows = {}
    total = 0
    max_peak_db = -200.0
    max_dc = 0.0
    for spec in SPECS:
        slug, seed = spec[0], spec[1]
        sig, dc = gen(spec)
        name = "contact_%s.wav" % slug
        path = os.path.join(out, name)
        pcm = np.round(sig * 32767.0).astype("<i2")
        with wave.open(path, "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(pcm.tobytes())
        size = os.path.getsize(path)
        total += size
        peak_abs = float(np.max(np.abs(sig)))
        peak_db = 20.0 * np.log10(max(peak_abs, 1e-9))
        max_peak_db = max(max_peak_db, peak_db)
        max_dc = max(max_dc, dc)
        rows[name] = {
            "event": "contact." + slug, "seed": seed, "duration_s": round(len(sig) / SR, 4),
            "bytes": size, "sha256": sha256_file(path), "peak_db": round(peak_db, 2), "dc": round(dc, 6),
        }
        print("CONTACT_AUDIO %s bytes=%d duration=%.3f peak_db=%.2f dc=%.6f" % (name, size, len(sig) / SR, peak_db, dc))
    manifest = {
        "round": 17,
        "generator": "tools/render_contact_audio.py",
        "sample_rate": SR,
        "channels": 1,
        "bits": 16,
        "files": rows,
        "total_bytes": total,
        "limits": {"total_bytes": 450 * 1024, "peak_db_max": -2.5, "dc_max": 0.002},
    }
    with open(os.path.join(out, MANIFEST_NAME), "w", encoding="utf-8") as f:
        json.dump(manifest, f, indent=2, sort_keys=True)
        f.write("\n")
    ok = total <= 450 * 1024 and max_peak_db <= -2.5 and max_dc < 0.002
    print("CONTACT_AUDIO_TOTAL bytes=%d limit=%d max_peak_db=%.2f max_dc=%.6f ok=%s" % (total, 450 * 1024, max_peak_db, max_dc, ok))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
