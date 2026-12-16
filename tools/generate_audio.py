#!/usr/bin/env python3
"""Original synthesized audio for Aether Space Program (round 4 audio rebuild).

Writes all engine loops (PCM WAV, stereo, seamless), one-shots (mono WAV) and
two music loops (OGG Vorbis stereo) into assets/audio/. No third-party samples,
no downloaded speech: every sample comes from numpy math below. Deterministic
(fixed seeds). Run: python3 tools/generate_audio.py
"""

import math
import os
import sys

import numpy as np
import soundfile as sf

SR = 48000
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "audio")
os.makedirs(OUT, exist_ok=True)

TWO_PI = 2.0 * math.pi


# --------------------------------------------------------------------------- helpers
def rng(seed):
    return np.random.default_rng(seed)


def db_to_lin(db):
    return 10.0 ** (db / 20.0)


def lin_to_db(v):
    return 20.0 * math.log10(max(float(v), 1e-12))


def peak_normalize(sig, peak_db=-3.0):
    p = float(np.max(np.abs(sig)))
    if p <= 0.0:
        return sig
    return sig * (db_to_lin(peak_db) / p)


def rms_normalize(sig, rms_db, peak_db=-3.0):
    r = float(np.sqrt(np.mean(np.square(sig))))
    if r > 0.0:
        sig = sig * (db_to_lin(rms_db) / r)
    p = float(np.max(np.abs(sig)))
    lim = db_to_lin(peak_db)
    if p > lim:
        # Soft-limit the few peaks with tanh instead of scaling the whole loop down.
        sig = np.tanh(sig / lim * 0.9) * lim / math.tanh(0.9)
        p2 = float(np.max(np.abs(sig)))
        if p2 > lim:
            sig = sig * (lim / p2)
    return sig


def remove_dc(sig):
    return sig - np.mean(sig, axis=0, keepdims=True)


def periodic_noise(n, seed, lo, hi, slope=6.0):
    """Band-limited noise built in the frequency domain: exactly periodic over n samples."""
    r = rng(seed)
    white = r.standard_normal(n)
    spec = np.fft.rfft(white)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    mask = np.zeros_like(freqs)
    if lo <= 0.0:
        mask = 1.0 / (1.0 + (freqs / max(hi, 1.0)) ** slope)
    else:
        mask = 1.0 / (1.0 + (lo / np.maximum(freqs, 1e-6)) ** slope)
        mask *= 1.0 / (1.0 + (freqs / hi) ** slope)
    spec *= mask
    out = np.fft.irfft(spec, n)
    std = float(np.std(out))
    return out / std if std > 0 else out


def fft_filter(sig, lo, hi, slope=8.0):
    """Zero-phase smooth band filter for one-shots (non-circular, padded)."""
    n = len(sig)
    pad = np.zeros(n + 2 * 2048)
    pad[2048:2048 + n] = sig
    spec = np.fft.rfft(pad)
    freqs = np.fft.rfftfreq(len(pad), 1.0 / SR)
    if lo <= 0.0:
        mask = 1.0 / (1.0 + (freqs / max(hi, 1.0)) ** slope)
    elif hi >= SR * 0.499:
        mask = 1.0 / (1.0 + (lo / np.maximum(freqs, 1e-6)) ** slope)
    else:
        mask = 1.0 / (1.0 + (lo / np.maximum(freqs, 1e-6)) ** slope)
        mask *= 1.0 / (1.0 + (freqs / hi) ** slope)
    return np.fft.irfft(spec * mask, len(pad))[2048:2048 + n]


def env_exp(n, tau_s, attack_s=0.002):
    t = np.arange(n, dtype=np.float64) / SR
    env = np.exp(-t / max(tau_s, 1e-4))
    a = max(1, int(attack_s * SR))
    if a < n:
        env[:a] *= np.linspace(0.0, 1.0, a) ** 2
    return env


def env_asr(n, attack_s, release_s):
    env = np.ones(n, dtype=np.float64)
    a = min(n, max(1, int(attack_s * SR)))
    r = min(n - a, max(1, int(release_s * SR))) if n > a else 0
    env[:a] = 0.5 - 0.5 * np.cos(np.linspace(0.0, math.pi, a))
    if r > 0:
        env[n - r:] = 0.5 + 0.5 * np.cos(np.linspace(0.0, math.pi, r))
    return env


def fade_edges(sig, ms=3.0):
    n = len(sig)
    k = min(n // 2, max(2, int(SR * ms / 1000.0)))
    out = sig.copy()
    ramp = np.linspace(0.0, 1.0, k)
    if out.ndim == 1:
        out[:k] *= ramp
        out[n - k:] *= ramp[::-1]
    else:
        out[:k] *= ramp[:, None]
        out[n - k:] *= ramp[::-1, None]
    return out


def trim_silence(sig, thresh_db=-62.0, pad_ms=2.0):
    mono = np.max(np.abs(sig), axis=1) if sig.ndim > 1 else np.abs(sig)
    peak = float(np.max(mono)) if len(mono) else 0.0
    if peak <= 0.0:
        return sig
    thr = peak * db_to_lin(thresh_db)
    idx = np.where(mono > thr)[0]
    if len(idx) == 0:
        return sig
    pad = int(SR * pad_ms / 1000.0)
    a = max(0, int(idx[0]) - pad)
    b = min(len(sig), int(idx[-1]) + pad + 1)
    return sig[a:b]


def add(buf, start_sample, sig):
    """Circular add into a loop buffer (tails wrap to the head -> seamless loop)."""
    n = len(buf)
    m = len(sig)
    if buf.ndim == 2 and sig.ndim == 1:
        sig = np.stack([sig, sig], axis=1)
    start_sample %= n
    pos = 0
    while pos < m:
        chunk = min(m - pos, n - start_sample)
        buf[start_sample:start_sample + chunk] += sig[pos:pos + chunk]
        pos += chunk
        start_sample = 0


def add_linear(buf, start_sample, sig):
    """Linear (non-wrapping) add into a one-shot/linear buffer; clips at end."""
    if start_sample >= len(buf):
        return
    m = min(len(sig), len(buf) - start_sample)
    if m > 0:
        buf[start_sample:start_sample + m] += sig[:m]


def save_wav_mono(name, sig, target_peak_db=-3.0):
    sig = remove_dc(np.asarray(sig, dtype=np.float64))
    sig = trim_silence(sig)
    sig = fade_edges(sig, 1.5)
    sig = peak_normalize(sig, target_peak_db)
    sig = remove_dc(sig)
    sf.write(os.path.join(OUT, name), sig.astype(np.float32), SR, subtype="PCM_16", format="WAV")
    return sig


def finalize_loop_stereo(left, right, seed_rot=0):
    """DC-free: periodic (rotation + tiny edge taper to zero). Stereo decorrelated slightly."""
    sig = np.stack([left, right], axis=1)
    sig = remove_dc(sig)
    # Rotate to a low-slope zero crossing so the loop starts near silence.
    mono = 0.5 * (sig[:, 0] + sig[:, 1])
    n = len(mono)
    best_i = 0
    best_cost = 1e9
    step = max(1, n // 4000)
    for i in range(0, n - 1, step):
        a = mono[i]
        b = mono[i + 1]
        if a == 0.0 or (a < 0.0) != (b < 0.0):
            slope = abs(b - a)
            cost = abs(a) + slope * 3.0
            if cost < best_cost:
                best_cost = cost
                best_i = i
    sig = np.roll(sig, -best_i, axis=0)
    # 0.4 ms edge taper guarantees x[0] == x[-1] == 0 (jump = 0% full scale).
    k = max(4, int(SR * 0.0004))
    ramp = 0.5 - 0.5 * np.cos(np.linspace(0.0, math.pi, k))
    sig[:k] *= ramp[:, None]
    sig[-k:] *= ramp[::-1, None]
    return sig


# --------------------------------------------------------------------------- engine loops
def gen_engine_low():
    dur = 2.0
    n = int(SR * dur)
    t = np.arange(n) / SR
    # Integer cycles per 2 s loop: every tonal part wraps exactly.
    tones = (
        0.55 * np.sin(TWO_PI * 41.0 * t)
        + 0.40 * np.sin(TWO_PI * 47.5 * t + 0.4)
        + 0.22 * np.sin(TWO_PI * 82.0 * t + 1.1)
        + 0.16 * np.sin(TWO_PI * 94.5 * t + 2.0)
        + 0.10 * np.sin(TWO_PI * 123.0 * t + 0.2)
        + 0.07 * np.sin(TWO_PI * 164.0 * t + 1.7)
    )
    flutter = 1.0 + 0.12 * np.sin(TWO_PI * 0.5 * t) + 0.06 * np.sin(TWO_PI * 1.5 * t + 0.7)
    n_l = periodic_noise(n, 101, 0.0, 115.0, 4.0)
    n_r = periodic_noise(n, 102, 0.0, 115.0, 4.0)
    n_c = periodic_noise(n, 103, 0.0, 115.0, 4.0)
    body_l = (tones + 0.34 * n_l + 0.10 * n_c) * flutter
    body_r = (tones + 0.34 * n_r + 0.10 * n_c) * flutter
    body_l = rms_normalize(body_l, -15.0, -3.0)
    body_r = rms_normalize(body_r, -15.0, -3.0)
    sig = finalize_loop_stereo(body_l, body_r)
    sf.write(os.path.join(OUT, "engine_low.wav"), sig.astype(np.float32), SR, subtype="PCM_16", format="WAV")


def gen_engine_mid():
    dur = 1.5
    n = int(SR * dur)
    t = np.arange(n) / SR
    # Frequencies are multiples of 2/3 Hz so cycles per 1.5 s are integers.
    tones = (
        0.50 * np.sin(TWO_PI * 148.0 * t)
        + 0.40 * np.sin(TWO_PI * 224.0 * t + 0.5)
        + 0.30 * np.sin(TWO_PI * 298.0 * t + 1.3)
        + 0.18 * np.sin(TWO_PI * 446.0 * t + 2.2)
        + 0.12 * np.sin(TWO_PI * 570.0 * t + 0.9)
    )
    flutter = 1.0 + 0.16 * np.sin(TWO_PI * 4.0 * t) + 0.08 * np.sin(TWO_PI * 9.0 * t + 0.3)
    n_l = periodic_noise(n, 201, 95.0, 470.0, 5.0)
    n_r = periodic_noise(n, 202, 95.0, 470.0, 5.0)
    n_c = periodic_noise(n, 203, 95.0, 470.0, 5.0)
    body_l = (tones + 0.55 * n_l + 0.16 * n_c) * flutter
    body_r = (tones + 0.55 * n_r + 0.16 * n_c) * flutter
    body_l = rms_normalize(body_l, -15.0, -3.0)
    body_r = rms_normalize(body_r, -15.0, -3.0)
    sig = finalize_loop_stereo(body_l, body_r)
    sf.write(os.path.join(OUT, "engine_mid.wav"), sig.astype(np.float32), SR, subtype="PCM_16", format="WAV")


def gen_engine_high():
    dur = 1.0
    n = int(SR * dur)
    t = np.arange(n) / SR
    flutter = 1.0 + 0.22 * np.sin(TWO_PI * 7.0 * t) + 0.12 * np.sin(TWO_PI * 13.0 * t + 0.4) + 0.06 * np.sin(TWO_PI * 23.0 * t + 1.0)
    n_l = periodic_noise(n, 301, 1400.0, 5200.0, 5.0)
    n_r = periodic_noise(n, 302, 1400.0, 5200.0, 5.0)
    n_c = periodic_noise(n, 303, 1400.0, 5200.0, 5.0)
    tonal = 0.10 * np.sin(TWO_PI * 1900.0 * t) + 0.08 * np.sin(TWO_PI * 2600.0 * t + 0.8)
    body_l = (0.8 * n_l + 0.25 * n_c + tonal) * flutter
    body_r = (0.8 * n_r + 0.25 * n_c + tonal) * flutter
    body_l = rms_normalize(body_l, -17.0, -3.0)
    body_r = rms_normalize(body_r, -17.0, -3.0)
    sig = finalize_loop_stereo(body_l, body_r)
    sf.write(os.path.join(OUT, "engine_high.wav"), sig.astype(np.float32), SR, subtype="PCM_16", format="WAV")


# --------------------------------------------------------------------------- one-shot helpers
def oneshot(dur_s):
    return np.zeros(int(SR * dur_s), dtype=np.float64)


def tvec(n):
    return np.arange(n, dtype=np.float64) / SR


def blip(freq, dur, tau, harm=1.5, attack=0.003):
    n = int(SR * dur)
    t = tvec(n)
    sig = np.sin(TWO_PI * freq * t) + 0.35 / harm * np.sin(TWO_PI * 2.0 * freq * t) + 0.18 / (harm * 2) * np.sin(TWO_PI * 3.0 * freq * t)
    return sig * env_exp(n, tau, attack)


def gen_ui():
    # ui.tap: soft click/tick
    b = oneshot(0.06)
    n = int(SR * 0.012)
    add_linear(b, 0, blip(1250.0, 0.012, 0.0035) * 0.9)
    tick = rng(401).standard_normal(n) * env_exp(n, 0.0018, 0.0003)
    add_linear(b, 0, fft_filter(tick, 1800.0, 7000.0) * 0.45)
    add_linear(b, int(SR * 0.004), blip(2350.0, 0.03, 0.008) * 0.35)
    save_wav_mono("ui_tap.wav", b, -6.0)

    # ui.toggle: two-step up blip
    b = oneshot(0.09)
    add_linear(b, 0, blip(920.0, 0.05, 0.014) * 0.8)
    add_linear(b, int(SR * 0.045), blip(1380.0, 0.05, 0.016) * 0.85)
    save_wav_mono("ui_toggle.wav", b, -6.0)

    # ui.back: soft descending blip
    b = oneshot(0.11)
    add_linear(b, 0, blip(940.0, 0.05, 0.015) * 0.8)
    add_linear(b, int(SR * 0.045), blip(620.0, 0.06, 0.02) * 0.85)
    save_wav_mono("ui_back.wav", b, -6.0)

    # ui.deny: low double buzz
    b = oneshot(0.24)
    for k, start in enumerate((0.0, 0.115)):
        n = int(SR * 0.085)
        t = tvec(n)
        buzz = (np.sign(np.sin(TWO_PI * 155.0 * t)) * 0.35 + np.sin(TWO_PI * 220.0 * t) * 0.6 + np.sin(TWO_PI * 233.0 * t) * 0.3)
        buzz = fft_filter(buzz, 80.0, 1400.0) * env_asr(n, 0.006, 0.02)
        add_linear(b, int(SR * start), buzz * 0.8)
    save_wav_mono("ui_deny.wav", b, -4.0)

    # warn.new: clear two-tone attention chime that cuts through music
    b = oneshot(0.36)
    add_linear(b, 0, blip(880.0, 0.13, 0.05, 1.2, 0.004) * 0.85)
    add_linear(b, 0, blip(1320.0, 0.13, 0.04, 1.0, 0.004) * 0.22)
    add_linear(b, int(SR * 0.135), blip(1174.66, 0.2, 0.075, 1.2, 0.004) * 0.9)
    add_linear(b, int(SR * 0.135), blip(1762.0, 0.2, 0.05, 1.0, 0.004) * 0.22)
    save_wav_mono("warn_new.wav", b, -3.0)


def gen_engine_oneshots():
    # engine.ignite: whoosh + low boom ramp
    b = oneshot(0.46)
    n = len(b)
    t = tvec(n)
    boom = np.sin(TWO_PI * (52.0 - 16.0 * t) * t) * env_asr(n, 0.03, 0.22) * 0.9
    noise = rng(501).standard_normal(n)
    noise = fft_filter(noise, 180.0, 2600.0)
    sweep_env = np.clip(t / 0.16, 0.0, 1.0) ** 1.4 * np.exp(-np.maximum(0.0, t - 0.16) / 0.16)
    add_linear(b, 0, boom * 0.8 + noise * sweep_env * 0.55)
    save_wav_mono("engine_ignite.wav", b, -4.0)

    # engine.shutdown: descending whoosh + valve thump (<= 0.30 s so the Engine
    # bus is silent within the 300 ms cut/landing/reset window)
    b = oneshot(0.26)
    n = len(b)
    t = tvec(n)
    thump = np.sin(TWO_PI * (68.0 - 30.0 * t) * t) * env_exp(n, 0.05, 0.004)
    noise = rng(502).standard_normal(n)
    low = fft_filter(noise, 120.0, 1400.0)
    high = fft_filter(noise, 900.0, 4200.0)
    env_low = np.exp(-t / 0.11) * env_asr(n, 0.015, 0.05)
    env_high = np.clip(t / 0.06, 0.0, 1.0) * np.exp(-t / 0.075) * env_asr(n, 0.015, 0.05)
    add_linear(b, 0, thump * 0.9 + low * env_low * 0.45 + high * env_high * 0.30)
    save_wav_mono("engine_shutdown.wav", b, -4.0)


def gen_sfx():
    # rcs.puff: <= 150 ms airy N2 hiss burst
    b = oneshot(0.12)
    n = len(b)
    t = tvec(n)
    noise = rng(601).standard_normal(n)
    hiss = fft_filter(noise, 1600.0, 7000.0)
    pfft = fft_filter(rng(602).standard_normal(n), 450.0, 1600.0)
    env = np.clip(t / 0.008, 0.0, 1.0) * np.exp(-np.maximum(0.0, t - 0.008) / 0.032) * env_asr(n, 0.004, 0.02)
    sig = hiss * env * 0.8 + pfft * env * 0.35
    save_wav_mono("rcs_puff.wav", sig, -6.0)

    # clamps.release: heavy thunk + release hiss
    b = oneshot(0.46)
    t = tvec(len(b))
    thunk = np.sin(TWO_PI * (74.0 - 24.0 * t) * t) * env_exp(len(b), 0.055, 0.002)
    knock = np.sin(TWO_PI * 190.0 * t) * env_exp(len(b), 0.02, 0.001) * 0.35
    noise = fft_filter(rng(603).standard_normal(len(b)), 900.0, 5200.0)
    hiss_env = np.clip((t - 0.03) / 0.02, 0.0, 1.0) * np.exp(-np.maximum(0.0, t - 0.05) / 0.10) * env_asr(len(b), 0.004, 0.03)
    add_linear(b, 0, thunk * 0.95 + knock + noise * hiss_env * 0.38)
    save_wav_mono("clamps_release.wav", b, -4.0)

    # stage.separate: pneumatic pop + low boom + airy release
    b = oneshot(0.92)
    n = len(b)
    t = tvec(n)
    pop = fft_filter(rng(604).standard_normal(n), 300.0, 3500.0) * env_exp(n, 0.008, 0.0005)
    boom = np.sin(TWO_PI * (60.0 - 18.0 * t) * t) * env_exp(n, 0.12, 0.003)
    air = fft_filter(rng(605).standard_normal(n), 700.0, 4800.0)
    air_env = np.clip(t / 0.05, 0.0, 1.0) * np.exp(-np.maximum(0.0, t - 0.06) / 0.22) * env_asr(n, 0.01, 0.08)
    metallic = (np.sin(TWO_PI * 410.0 * t) + 0.6 * np.sin(TWO_PI * 635.0 * t + 0.4)) * env_exp(n, 0.035, 0.0015) * 0.22
    add_linear(b, 0, pop * 0.85 + boom * 0.9 + air * air_env * 0.42 + metallic)
    save_wav_mono("stage_separate.wav", b, -3.5)

    # legs.deploy: rising servo whine + clunk
    b = oneshot(0.56)
    n = len(b)
    t = tvec(n)
    f = 290.0 + 440.0 * np.clip(t / 0.38, 0.0, 1.0) ** 0.8
    phase = TWO_PI * np.cumsum(f) / SR
    servo = (np.sin(phase) + 0.35 * np.sin(2.0 * phase) + 0.18 * np.sin(3.0 * phase))
    servo_env = np.clip(t / 0.04, 0.0, 1.0) * np.clip((0.42 - t) / 0.06, 0.0, 1.0) * 0.5
    clunk_t = 0.40
    clunk = np.sin(TWO_PI * 96.0 * t) * env_exp(n, 0.032, 0.002) * 0.95
    clunk2 = np.sin(TWO_PI * 240.0 * t) * env_exp(n, 0.016, 0.001) * 0.35
    add_linear(b, 0, servo * servo_env)
    add_linear(b, int(SR * clunk_t), clunk[:n - int(SR * clunk_t)] + clunk2[:n - int(SR * clunk_t)])
    save_wav_mono("legs_deploy.wav", b, -4.0)

    # touchdown.booster: deep thud + metallic clank
    b = oneshot(0.62)
    n = len(b)
    t = tvec(n)
    thud = np.sin(TWO_PI * (58.0 - 20.0 * t) * t) * env_exp(n, 0.085, 0.002)
    clank = (np.sin(TWO_PI * 330.0 * t) + 0.6 * np.sin(TWO_PI * 512.0 * t + 0.3) + 0.4 * np.sin(TWO_PI * 806.0 * t + 1.1)) * env_exp(n, 0.045, 0.0015)
    sub_noise = fft_filter(rng(606).standard_normal(n), 30.0, 260.0) * env_exp(n, 0.06, 0.002)
    add_linear(b, 0, thud * 0.95 + clank * 0.28 + sub_noise * 0.4)
    save_wav_mono("touchdown_booster.wav", b, -3.0)

    # touchdown.ship: lighter double clunk + chime
    b = oneshot(0.62)
    n = len(b)
    t = tvec(n)
    c1 = np.sin(TWO_PI * 86.0 * t) * env_exp(n, 0.04, 0.0015) + np.sin(TWO_PI * 260.0 * t) * env_exp(n, 0.018, 0.001) * 0.4
    add_linear(b, 0, c1 * 0.8)
    add_linear(b, int(SR * 0.085), c1[:n - int(SR * 0.085)] * 0.55)
    chime = (np.sin(TWO_PI * 784.0 * t) + 0.4 * np.sin(TWO_PI * 1174.66 * t)) * env_exp(n, 0.16, 0.004)
    add_linear(b, int(SR * 0.11), chime[:n - int(SR * 0.11)] * 0.4)
    save_wav_mono("touchdown_ship.wav", b, -4.0)


def gen_voice_lines():
    """Comms-tone fallback: radio squelch + distinct tone-syllable pattern per line.
    No TTS is installed in this offline VM and the brief allows a short comms tone
    plus caption (the game always shows the matching caption words)."""
    patterns = {
        "voice_countdown_3": [(660.0, 0.09), (660.0, 0.09), (660.0, 0.13)],
        "voice_countdown_2": [(660.0, 0.09), (660.0, 0.13)],
        "voice_countdown_1": [(660.0, 0.13)],
        "voice_ignition": [(740.0, 0.08), (880.0, 0.08), (988.0, 0.15)],
        "voice_liftoff": [(659.0, 0.08), (880.0, 0.10), (1100.0, 0.17)],
        "voice_stage_separation": [(988.0, 0.07), (880.0, 0.07), (740.0, 0.07), (659.0, 0.17)],
        "voice_booster_landed": [(523.0, 0.10), (659.0, 0.10), (784.0, 0.19)],
        "voice_ship_landed": [(523.0, 0.10), (784.0, 0.10), (1047.0, 0.19)],
        "voice_orbit_reached": [(659.0, 0.08), (880.0, 0.08), (1175.0, 0.08), (1319.0, 0.21)],
        "voice_deorbit_burn": [(440.0, 0.10), (392.0, 0.10), (330.0, 0.20)],
        "voice_success": [(523.0, 0.09), (659.0, 0.09), (784.0, 0.09), (1047.0, 0.26)],
        "voice_failure": [(392.0, 0.12), (330.0, 0.12), (262.0, 0.24)],
    }
    for idx, (name, notes) in enumerate(patterns.items()):
        total = 0.03 + sum(d + 0.055 for _, d in notes) + 0.05
        b = oneshot(total)
        # Radio squelch in.
        sq_n = int(SR * 0.03)
        sq = fft_filter(rng(700 + idx).standard_normal(sq_n), 700.0, 3600.0) * env_asr(sq_n, 0.003, 0.012)
        add_linear(b, 0, sq * 0.30)
        pos = 0.03
        for f, d in notes:
            n = int(SR * d)
            t = tvec(n)
            # Radio-coloured tone syllable: fundamental + soft harmonics, small vibrato.
            vib = 1.0 + 0.004 * np.sin(TWO_PI * 5.5 * t)
            ph = TWO_PI * f * np.cumsum(vib) / SR
            tone = np.sin(ph) + 0.28 * np.sin(2.0 * ph) + 0.12 * np.sin(3.0 * ph)
            tone *= env_asr(n, 0.008, 0.018)
            add_linear(b, int(SR * pos), tone * 0.8)
            pos += d + 0.055
        # Radio squelch out.
        sq2 = fft_filter(rng(800 + idx).standard_normal(sq_n), 700.0, 3600.0) * env_asr(sq_n, 0.004, 0.016)
        add_linear(b, int(SR * (pos - 0.02)), sq2[:max(0, len(b) - int(SR * (pos - 0.02)))] * 0.22)
        # Gentle radio band-limit.
        b = fft_filter(b, 280.0, 3400.0)
        save_wav_mono(name + ".wav", b, -4.0)


# --------------------------------------------------------------------------- music
def midi_hz(note):
    return 440.0 * (2.0 ** ((note - 69) / 12.0))


def pad_note(freq, dur, detune=0.0025, bright=4.0):
    n = int(SR * dur)
    t = tvec(n)
    sig = np.zeros(n)
    for k in range(1, int(bright) + 1):
        amp = 1.0 / (k ** 1.35)
        sig += amp * np.sin(TWO_PI * freq * k * (1.0 + detune) * t + 0.21 * k)
        sig += amp * 0.8 * np.sin(TWO_PI * freq * k * (1.0 - detune) * t + 0.47 * k)
    return sig / 2.6


def pluck_note(freq, dur, tau, bright=5.0):
    n = int(SR * dur)
    t = tvec(n)
    sig = np.zeros(n)
    for k in range(1, int(bright) + 1):
        sig += (1.0 / k ** 1.1) * np.sin(TWO_PI * freq * k * t + 0.15 * k) * np.exp(-t * k / (tau * 3.0))
    env = env_asr(n, 0.004, min(0.08, dur * 0.4))
    return sig * env * 0.55


def bass_note(freq, dur, tau=0.28):
    n = int(SR * dur)
    t = tvec(n)
    sig = np.sin(TWO_PI * freq * t) + 0.35 * np.sin(TWO_PI * 2.0 * freq * t) + 0.12 * np.sin(TWO_PI * 3.0 * freq * t)
    env = np.exp(-t / tau) * env_asr(n, 0.008, min(0.06, dur * 0.35))
    return sig * env * 0.7


def tick_noise(seed, dur=0.035, lo=5200.0, hi=10500.0):
    n = int(SR * dur)
    sig = fft_filter(rng(seed).standard_normal(n), lo, hi)
    return sig * env_exp(n, 0.008, 0.0008)


def soft_clip_stereo(sig, ceil=0.92):
    return np.tanh(sig / ceil) * ceil


def save_ogg(name, left, right):
    stereo = np.stack([left, right], axis=1)
    stereo = remove_dc(stereo)
    stereo = fade_edges(stereo, 6.0)
    p = float(np.max(np.abs(stereo)))
    target = db_to_lin(-3.5)
    if p > 0.0:
        stereo = stereo * (target / p)
    path = os.path.join(OUT, name)
    # Chunked write: a single 60 s sf.write call segfaults in this libsndfile build.
    stereo32 = stereo.astype(np.float32)
    with sf.SoundFile(path, mode="w", samplerate=SR, channels=2, format="OGG", subtype="VORBIS") as f:
        step = SR * 5
        for i in range(0, len(stereo32), step):
            f.write(stereo32[i:i + step])
    return path


def gen_music_title():
    bpm = 80.0
    beat = 60.0 / bpm
    bar = 4.0 * beat  # 3.0 s
    bars = 16
    total = bar * bars  # 48.0 s
    n = int(round(SR * total))
    left = np.zeros(n)
    right = np.zeros(n)
    prog = [
        (50, [50, 53, 57, 62]),   # Dm
        (46, [46, 50, 53, 58]),   # Bb
        (41, [41, 48, 53, 57]),   # F
        (48, [48, 52, 55, 60]),   # C
    ]
    r = rng(9001)
    for b in range(bars):
        root, chord = prog[(b // 4) % 4]
        start = int(round(b * bar * SR))
        # Pad chord: long attack, stretched one extra beat past the bar (wraps).
        for j, note in enumerate(chord):
            f = midi_hz(note + 12)
            dur = bar + 0.9
            sig = pad_note(f, dur, bright=4.0) * 0.17
            sig *= env_asr(len(sig), 0.75, 1.1)
            pan = 0.5 + (j - 1.5) * 0.18
            add(left, start, sig * (1.0 - pan * 0.5))
            add(right, start, sig * (0.5 + pan * 0.5))
        # Soft sub pulse on beats 1 and 3.
        for bt in (0.0, 2.0):
            f = midi_hz(root - 12 if root - 12 >= 28 else root)
            sig = bass_note(f, beat * 1.6, tau=0.55) * 0.30
            pos = start + int(round(bt * beat * SR))
            add(left, pos, sig * 0.7)
            add(right, pos, sig * 0.7)
        # Gentle arpeggio: eighth notes through the chord tones an octave up.
        arp = [chord[0] + 12, chord[1] + 12, chord[2] + 12, chord[3] + 12, chord[2] + 12, chord[1] + 12, chord[2] + 12, chord[3] + 12]
        for e in range(8):
            note = arp[e] + 12
            f = midi_hz(note)
            sig = pluck_note(f, 0.9, 0.22, bright=3.0) * 0.20
            vel = 0.85 + 0.15 * math.sin(e * 0.9 + b * 0.5)
            pos = start + int(round(e * 0.5 * beat * SR))
            pan = 0.5 + 0.32 * math.sin(e * 1.3 + b * 0.4)
            add(left, pos, sig * vel * (1.0 - pan * 0.6))
            add(right, pos, sig * vel * (0.4 + pan * 0.6))
        # Sparse high shimmer every 2 bars.
        if b % 2 == 0:
            for note in (chord[2] + 24, chord[3] + 24):
                f = midi_hz(note)
                sig = (np.sin(TWO_PI * f * tvec(int(SR * 1.5))) * env_exp(int(SR * 1.5), 0.55, 0.02)) * 0.05
                add(left, start + int(SR * 0.5), sig)
                add(right, start + int(SR * 0.7), sig)
        # Very soft air noise swell every 4 bars.
        if b % 4 == 0:
            nn = int(SR * (bar * 4))
            air = periodic_noise(nn, 9100 + b, 1200.0, 5000.0, 4.0) * (0.012 * (0.5 - 0.5 * np.cos(np.linspace(0.0, TWO_PI, nn))))
            add(left, start, air * 0.8)
            add(right, start, air * 0.55)
    # Mix and soft limit.
    left = soft_clip_stereo(left, 0.9)
    right = soft_clip_stereo(right, 0.9)
    # Final level: peak ~ -4 dBFS, comfortable RMS.
    m = max(np.max(np.abs(left)), np.max(np.abs(right)))
    g = db_to_lin(-4.0) / m
    save_ogg("music_title.ogg", left * g, right * g)


def gen_music_flight():
    bpm = 96.0
    beat = 60.0 / bpm
    bar = 4.0 * beat  # 2.5 s
    bars = 24
    total = bar * bars  # 60.0 s
    n = int(round(SR * total))
    left = np.zeros(n)
    right = np.zeros(n)
    chords = {
        "Dm": (50, [50, 53, 57, 62]),
        "Bb": (46, [46, 50, 53, 58]),
        "F": (41, [41, 48, 53, 57]),
        "C": (48, [48, 52, 55, 60]),
        "A": (45, [45, 52, 57, 61]),
    }
    # 24 bars: (Dm x2, Bb x2, F x2, C x2) x 2, then Dm x2, Bb x2, A x2? Keep 4-bar blocks.
    sequence = [
        "Dm", "Dm", "Bb", "Bb", "F", "F", "C", "C",
        "Dm", "Dm", "Bb", "Bb", "F", "F", "C", "C",
        "Dm", "Dm", "Bb", "Bb", "F", "F", "C", "A",
    ]
    for b, name in enumerate(sequence):
        root, chord = chords[name]
        start = int(round(b * bar * SR))
        intensity = 0.75 + 0.25 * min(1.0, b / 8.0)  # opening filter/intensity over first 8 bars
        # Pad chord.
        for j, note in enumerate(chord):
            f = midi_hz(note + 12)
            sig = pad_note(f, bar + 0.5, bright=2.0 + 3.0 * intensity) * 0.13 * intensity
            sig *= env_asr(len(sig), 0.25, 0.55)
            pan = 0.5 + (j - 1.5) * 0.20
            add(left, start, sig * (1.0 - pan * 0.5))
            add(right, start, sig * (0.5 + pan * 0.5))
        # Driving eighth-note bass pulse.
        for e in range(8):
            f = midi_hz(root - 12 if root - 12 >= 26 else root)
            dur = beat * 0.5 * 0.92
            sig = bass_note(f, dur, tau=0.14) * (0.40 if e % 2 == 0 else 0.30)
            pos = start + int(round(e * 0.5 * beat * SR))
            add(left, pos, sig * 0.8)
            add(right, pos, sig * 0.8)
        # 16th-note arpeggio (subtle).
        arp_notes = [chord[0] + 12, chord[2] + 12, chord[1] + 12, chord[3] + 12]
        for s in range(16):
            note = arp_notes[s % 4] + 12
            f = midi_hz(note)
            sig = pluck_note(f, 0.32, 0.08, bright=2.0 + 2.0 * intensity) * 0.13 * intensity
            pos = start + int(round(s * 0.25 * beat * SR))
            pan = 0.5 + 0.35 * math.sin(s * 0.9 + b * 0.35)
            add(left, pos, sig * (1.0 - pan * 0.6))
            add(right, pos, sig * (0.4 + pan * 0.6))
        # Soft pulse thump on beats 1 and 3.
        for bt in (0.0, 2.0):
            nn = int(SR * 0.22)
            t = tvec(nn)
            thump = np.sin(TWO_PI * (58.0 - 22.0 * t) * t) * env_exp(nn, 0.055, 0.003) * 0.34
            pos = start + int(round(bt * beat * SR))
            add(left, pos, thump * 0.8)
            add(right, pos, thump * 0.8)
        # Light tick percussion on offbeat eighths.
        for e in range(8):
            if e % 2 == 1:
                tk = tick_noise(9300 + b * 8 + e, 0.035) * 0.11
                pos = start + int(round((e + 0.5) * 0.5 * beat * SR))
                add(left, pos, tk * 0.85)
                add(right, pos, tk * 0.6)
        # Rise in final 4 bars: add octave shimmer.
        if b >= 20:
            f = midi_hz(chord[3] + 24)
            nn = int(SR * bar)
            t = tvec(nn)
            shim = np.sin(TWO_PI * f * t) * (0.04 * np.linspace(0.0, 1.0, nn) ** 1.5) * env_asr(nn, 0.2, 0.3)
            add(left, start, shim)
            add(right, start, shim)
    left = soft_clip_stereo(left, 0.9)
    right = soft_clip_stereo(right, 0.9)
    m = max(np.max(np.abs(left)), np.max(np.abs(right)))
    g = db_to_lin(-4.0) / m
    save_ogg("music_flight.ogg", left * g, right * g)


# --------------------------------------------------------------------------- main
def main():
    gen_engine_low()
    gen_engine_mid()
    gen_engine_high()
    gen_ui()
    gen_engine_oneshots()
    gen_sfx()
    gen_voice_lines()
    gen_music_title()
    gen_music_flight()
    files = sorted(f for f in os.listdir(OUT) if f.endswith((".wav", ".ogg")))
    print("generated %d files in %s" % (len(files), OUT))
    for f in files:
        print("  %-32s %8d bytes" % (f, os.path.getsize(os.path.join(OUT, f))))
    return 0


if __name__ == "__main__":
    sys.exit(main())
