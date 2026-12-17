#!/usr/bin/env python3
"""Validate every audio asset in assets/audio/ (formats, seams, DC, peaks, size)."""
import json
import math
import os
import sys

import numpy as np
import soundfile as sf

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DIR = os.path.join(ROOT, "assets", "audio")

LOOPS = ["engine_low.wav", "engine_mid.wav", "engine_high.wav"]
MUSIC = ["music_title.ogg", "music_flight.ogg"]
CLOUD_LOOPS = ["cloud_rush.ogg"]
ONESHOTS = [
    "ui_tap.wav", "ui_toggle.wav", "ui_back.wav", "ui_deny.wav", "warn_new.wav",
    "engine_ignite.wav", "engine_shutdown.wav",
    "rcs_puff.wav", "clamps_release.wav", "stage_separate.wav", "legs_deploy.wav",
    "touchdown_booster.wav", "touchdown_ship.wav",
    "voice_countdown_3.wav", "voice_countdown_2.wav", "voice_countdown_1.wav",
    "voice_ignition.wav", "voice_liftoff.wav", "voice_stage_separation.wav",
    "voice_booster_landed.wav", "voice_ship_landed.wav", "voice_orbit_reached.wav",
    "voice_deorbit_burn.wav", "voice_success.wav", "voice_failure.wav",
]


def db(v):
    return 20.0 * math.log10(max(float(v), 1e-12))


def main():
    failures = []
    rows = []
    total_bytes = 0
    music_bytes = 0

    def fail(msg):
        failures.append(msg)

    for name in LOOPS:
        path = os.path.join(DIR, name)
        if not os.path.isfile(path):
            fail("missing " + name)
            continue
        info = sf.info(path)
        data, sr = sf.read(path, dtype="float64", always_2d=True)
        size = os.path.getsize(path)
        total_bytes += size
        peak = float(np.max(np.abs(data)))
        rms = float(np.sqrt(np.mean(np.square(data))))
        dc = float(np.max(np.abs(np.mean(data, axis=0))))
        seam = float(np.max(np.abs(data[0] - data[-1])))
        seam_pct = seam * 100.0
        dur = len(data) / sr
        if info.samplerate != 48000:
            fail(name + " samplerate != 48000")
        if info.subtype != "PCM_16":
            fail(name + " subtype != PCM_16: " + info.subtype)
        if info.channels != 2:
            fail(name + " must be stereo")
        if dc >= 0.002:
            fail("%s DC offset %.5f" % (name, dc))
        if peak > 10 ** (-2.5 / 20.0):
            fail("%s peak %.2f dBFS above -2.5" % (name, db(peak)))
        if abs(float(data[0, 0])) >= 0.02 or abs(float(data[-1, 0])) >= 0.02:
            fail("%s loop endpoints not near zero: %.5f / %.5f" % (name, data[0, 0], data[-1, 0]))
        if seam >= 0.02:
            fail("%s seam jump %.3f%% of full scale >= 2%%" % (name, seam_pct))
        rows.append({
            "file": name, "kind": "loop", "dur_s": round(dur, 3), "sr": sr, "ch": info.channels,
            "subtype": info.subtype, "peak_db": round(db(peak), 2), "rms_db": round(db(rms), 2),
            "seam_pct": round(seam_pct, 4), "dc": round(dc, 6), "bytes": size,
        })

    for name in MUSIC:
        path = os.path.join(DIR, name)
        if not os.path.isfile(path):
            fail("missing " + name)
            continue
        info = sf.info(path)
        data, sr = sf.read(path, dtype="float64", always_2d=True)
        size = os.path.getsize(path)
        total_bytes += size
        music_bytes += size
        peak = float(np.max(np.abs(data)))
        rms = float(np.sqrt(np.mean(np.square(data))))
        dur = len(data) / sr
        if info.samplerate != 48000:
            fail(name + " samplerate != 48000: %d" % info.samplerate)
        if info.format != "OGG" or info.subtype != "VORBIS":
            fail(name + " not OGG Vorbis: %s/%s" % (info.format, info.subtype))
        if info.channels != 2:
            fail(name + " must be stereo")
        if peak > 10 ** (-2.5 / 20.0):
            fail("%s peak %.2f dBFS above -2.5" % (name, db(peak)))
        if dur < 30.0:
            fail("%s too short: %.1f s" % (name, dur))
        rows.append({
            "file": name, "kind": "music", "dur_s": round(dur, 3), "sr": sr, "ch": info.channels,
            "subtype": "%s/%s" % (info.format, info.subtype), "peak_db": round(db(peak), 2),
            "rms_db": round(db(rms), 2), "seam_pct": None, "dc": round(float(np.max(np.abs(np.mean(data, axis=0)))), 6),
            "bytes": size,
        })

    for name in CLOUD_LOOPS:
        path = os.path.join(DIR, name)
        if not os.path.isfile(path):
            fail("missing " + name)
            continue
        info = sf.info(path)
        data, sr = sf.read(path, dtype="float64", always_2d=True)
        size = os.path.getsize(path)
        total_bytes += size
        peak = float(np.max(np.abs(data)))
        rms = float(np.sqrt(np.mean(np.square(data))))
        dc = float(np.max(np.abs(np.mean(data, axis=0))))
        dur = len(data) / sr
        if info.samplerate != 48000:
            fail(name + " samplerate != 48000: %d" % info.samplerate)
        if info.format != "OGG" or info.subtype != "VORBIS":
            fail(name + " not OGG Vorbis: %s/%s" % (info.format, info.subtype))
        if info.channels != 2:
            fail(name + " must be stereo")
        if peak > 10 ** (-2.5 / 20.0):
            fail("%s peak %.2f dBFS above -2.5" % (name, db(peak)))
        if dur < 1.0 or dur > 5.0:
            fail("%s cloud loop must be 1-5 s, got %.2f s" % (name, dur))
        if dc >= 0.002:
            fail("%s DC offset %.5f" % (name, dc))
        if abs(float(data[0, 0])) >= 0.02 or abs(float(data[-1, 0])) >= 0.02:
            fail("%s loop endpoints not near zero: %.5f / %.5f" % (name, data[0, 0], data[-1, 0]))
        rows.append({
            "file": name, "kind": "cloud-loop", "dur_s": round(dur, 3), "sr": sr, "ch": info.channels,
            "subtype": "%s/%s" % (info.format, info.subtype), "peak_db": round(db(peak), 2),
            "rms_db": round(db(rms), 2), "seam_pct": None, "dc": round(dc, 6), "bytes": size,
        })

    for name in ONESHOTS:
        path = os.path.join(DIR, name)
        if not os.path.isfile(path):
            fail("missing " + name)
            continue
        info = sf.info(path)
        data, sr = sf.read(path, dtype="float64", always_2d=True)
        size = os.path.getsize(path)
        total_bytes += size
        peak = float(np.max(np.abs(data)))
        rms = float(np.sqrt(np.mean(np.square(data))))
        dc = float(np.max(np.abs(np.mean(data, axis=0))))
        dur = len(data) / sr
        if info.samplerate != 48000:
            fail(name + " samplerate != 48000")
        if info.subtype != "PCM_16":
            fail(name + " subtype != PCM_16: " + info.subtype)
        if info.channels != 1:
            fail(name + " must be mono")
        if dc >= 0.002:
            fail("%s DC offset %.5f" % (name, dc))
        if peak > 10 ** (-2.5 / 20.0):
            fail("%s peak %.2f dBFS above -2.5" % (name, db(peak)))
        if abs(float(data[0, 0])) >= 0.02 or abs(float(data[-1, 0])) >= 0.02:
            fail("%s one-shot endpoints not trimmed: %.5f / %.5f" % (name, data[0, 0], data[-1, 0]))
        if name == "rcs_puff.wav" and dur > 0.150:
            fail("rcs_puff.wav longer than 150 ms: %.3f" % dur)
        rows.append({
            "file": name, "kind": "one-shot", "dur_s": round(dur, 3), "sr": sr, "ch": info.channels,
            "subtype": info.subtype, "peak_db": round(db(peak), 2), "rms_db": round(db(rms), 2),
            "seam_pct": None, "dc": round(dc, 6), "bytes": size,
        })

    total_mb = total_bytes / (1024.0 * 1024.0)
    music_mb = music_bytes / (1024.0 * 1024.0)
    if total_mb > 12.0:
        fail("total payload %.2f MB > 12 MB" % total_mb)
    if music_mb > 4.0:
        fail("music %.2f MB > 4 MB" % music_mb)

    print("%-28s %-8s %6s %5s %8s %8s %8s %9s %10s" % ("file", "kind", "dur_s", "ch", "peak_db", "rms_db", "seam_%", "dc", "bytes"))
    for r in rows:
        print("%-28s %-8s %6.3f %5d %8.2f %8.2f %8s %9.6f %10d" % (
            r["file"], r["kind"], r["dur_s"], r["ch"], r["peak_db"], r["rms_db"],
            ("%.4f" % r["seam_pct"]) if r["seam_pct"] is not None else "-", r["dc"], r["bytes"]))
    print("TOTAL files=%d bytes=%d payload_mb=%.3f music_mb=%.3f" % (len(rows), total_bytes, total_mb, music_mb))
    if "--json" in sys.argv:
        print("JSON " + json.dumps({
            "files": rows, "total_bytes": total_bytes, "payload_mb": round(total_mb, 3),
            "music_mb": round(music_mb, 3),
        }))
    if failures:
        print("FAILED (%d):" % len(failures))
        for f in failures:
            print("  - " + f)
        return 1
    print("AUDIO_ASSETS PASS")
    return 0


if __name__ == "__main__":
    sys.exit(main())
