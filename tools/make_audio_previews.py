#!/usr/bin/env python3
"""Offline preview mixes for round 4 (launch, staging, landing).

These are NOT gameplay/browser captures. They mix the shipped original assets
(assets/audio/*) offline at the event times measured in the full automatic
mission (docs/audio_results.json) using the round-4 bus trims, so a reviewer
can hear the intended cue order and balance without a device. The live mix
includes voice ducking, pitch drift and exact throttle curves that are
approximated here.
"""
import json
import os
import sys

import numpy as np
import soundfile as sf

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
AUDIO = os.path.join(ROOT, "assets", "audio")
OUT = os.path.join(ROOT, "docs", "recordings")
SR = 48000
DUR = 18.0
N = int(SR * DUR)

# Round-4 bus trims at default settings (master 80, music 70, effects 80).
DB_MASTER = 0.0
DB_MUSIC = -9.0 + 20.0 * np.log10(0.70)
DB_ENGINE = -3.0 + 20.0 * np.log10(0.80)
DB_SFX = -3.0 + 20.0 * np.log10(0.80)
DB_VOICE = -2.0 + 20.0 * np.log10(0.80)
LAYER_TRIM = [-1.5, -4.5, -7.5]
CEIL = 10.0 ** (-0.3 / 20.0)


def load(name):
    data, sr = sf.read(os.path.join(AUDIO, name), dtype="float32", always_2d=True)
    assert sr == SR, (name, sr)
    if data.shape[1] == 1:
        data = np.repeat(data, 2, axis=1)
    return data


def db(x):
    return 10.0 ** (x / 20.0)


def add(buf, sig, t, gain_db):
    start = int(round(t * SR))
    if start >= len(buf):
        return
    if start < 0:
        sig = sig[-start:]
        start = 0
    end = min(len(buf), start + len(sig))
    if end > start:
        buf[start:end] += sig[: end - start] * db(gain_db)


def add_voice(buf, name, t):
    add(buf, load(name), t, DB_VOICE)


def add_sfx(buf, name, t):
    add(buf, load(name), t, DB_SFX)


def add_music(buf, t0, t1, fade_in=0.0, fade_out=0.0):
    music = load("music_flight.ogg")
    start = int(round(t0 * SR))
    end = int(round(t1 * SR))
    n = end - start
    reps = int(np.ceil(n / len(music))) + 1
    seg = np.tile(music, (reps, 1))[:n].copy()
    env = np.ones(n, dtype=np.float32)
    fi = int(fade_in * SR)
    fo = int(fade_out * SR)
    if fi > 0:
        env[:fi] *= np.linspace(0.0, 1.0, fi, dtype=np.float32)
    if fo > 0:
        env[-fo:] *= np.linspace(1.0, 0.0, fo, dtype=np.float32)
    buf[start:end] += seg * env[:, None] * db(DB_MUSIC)


def add_engine(buf, t0, t1, throttle_fn, air_fn, fade_in=0.2, fade_out=0.25):
    """Mix the 3 engine loops between t0 and t1 with per-sample throttle/air."""
    start = int(round(t0 * SR))
    end = int(round(t1 * SR))
    n = end - start
    if n <= 0:
        return
    tt = np.arange(n, dtype=np.float32) / SR
    th = np.array([throttle_fn(x) for x in tt[::480]], dtype=np.float32)
    th = np.repeat(th, 480)[:n]
    air = np.array([air_fn(x) for x in tt[::480]], dtype=np.float32)
    air = np.repeat(air, 480)[:n]
    env = np.ones(n, dtype=np.float32)
    fi = int(fade_in * SR)
    fo = int(fade_out * SR)
    if fi > 0:
        env[:fi] *= np.linspace(0.0, 1.0, fi, dtype=np.float32)
    if fo > 0:
        env[-fo:] *= np.linspace(1.0, 0.0, fo, dtype=np.float32)
    gains = [th, th * air, th * air * (0.35 + 0.65 * air)]
    for i, name in enumerate(["engine_low.wav", "engine_mid.wav", "engine_high.wav"]):
        loop = load(name)
        reps = int(np.ceil(n / len(loop))) + 1
        seg = np.tile(loop, (reps, 1))[:n]
        buf[start:end] += seg * (gains[i] * env)[:, None] * db(DB_ENGINE + LAYER_TRIM[i])


def finish(buf, name):
    np.clip(buf, -CEIL, CEIL, out=buf)
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name)
    with sf.SoundFile(path, "w", samplerate=SR, channels=2, format="OGG", subtype="VORBIS") as f:
        for i in range(0, len(buf), SR):
            f.write(buf[i : i + SR])
    peak = 20.0 * np.log10(max(1e-9, float(np.max(np.abs(buf)))))
    print("%-28s %8d bytes  %.1f s  peak %.2f dBFS" % (name, os.path.getsize(path), len(buf) / SR, peak))


def main():
    results = json.load(open(os.path.join(ROOT, "docs", "audio_results.json")))
    marks = results["mission"]["marks_ms"]
    sep = marks["separation_ms"] / 1000.0
    ship_land = marks["ship_landing_ms"] / 1000.0
    booster_land = marks["booster_landing_ms"] / 1000.0
    conclusion = marks["conclusion_ms"] / 1000.0

    # --- Launch: T-3.6 .. T+14.4 (T-0 = liftoff)
    buf = np.zeros((N, 2), dtype=np.float32)
    add_music(buf, 0.0, DUR, fade_in=1.2)
    add_voice(buf, "voice_countdown_3.wav", 0.6)
    add_voice(buf, "voice_countdown_2.wav", 1.6)
    add_voice(buf, "voice_ignition.wav", 1.6 + 0.371)
    add_voice(buf, "voice_countdown_1.wav", 2.6)
    add_voice(buf, "voice_liftoff.wav", 3.6)
    add_sfx(buf, "clamps_release.wav", 3.6)
    add_sfx(buf, "engine_ignite.wav", 1.6)
    add_engine(
        buf, 1.6, DUR,
        lambda t: 0.45 if t < 2.0 else 1.0,
        lambda t: 1.0,
        fade_in=0.2, fade_out=0.0,
    )
    finish(buf, "round4_launch_18s.ogg")

    # --- Staging: separation - 6 s .. + 12 s
    buf = np.zeros((N, 2), dtype=np.float32)
    add_music(buf, 0.0, DUR)
    add_engine(buf, 0.0, 6.0, lambda t: 1.0, lambda t: 0.35, fade_in=0.0, fade_out=0.25)
    add_sfx(buf, "engine_shutdown.wav", 6.0)
    add_sfx(buf, "stage_separate.wav", 6.0)
    add_voice(buf, "voice_stage_separation.wav", 6.0)
    add_sfx(buf, "engine_ignite.wav", 8.2)
    add_engine(buf, 8.2, DUR, lambda t: 0.85, lambda t: 0.3, fade_in=0.2, fade_out=0.0)
    finish(buf, "round4_staging_18s.ogg")

    # --- Landing: ship landing - 8 s .. + 10 s
    buf = np.zeros((N, 2), dtype=np.float32)
    add_music(buf, 0.0, DUR)
    add_engine(buf, 0.0, 8.0, lambda t: 0.55, lambda t: 1.0, fade_in=0.0, fade_out=0.25)
    add_sfx(buf, "touchdown_ship.wav", 8.0)
    add_voice(buf, "voice_ship_landed.wav", 8.0)
    add_sfx(buf, "engine_shutdown.wav", 8.0)
    dt_b = booster_land - ship_land
    dt_c = conclusion - ship_land
    add_sfx(buf, "touchdown_booster.wav", 8.0 + dt_b)
    add_voice(buf, "voice_booster_landed.wav", 8.0 + dt_b)
    add_voice(buf, "voice_success.wav", 8.0 + dt_c + 0.6)
    finish(buf, "round4_landing_18s.ogg")
    return 0


if __name__ == "__main__":
    sys.exit(main())
