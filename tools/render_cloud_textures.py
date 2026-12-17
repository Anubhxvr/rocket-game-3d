#!/usr/bin/env python3
"""Round 15 offline cloud texture generator.

Pure Python (no external images, no image libraries): deterministic seeded
tileable value-noise fBm for the seven cloud worlds, the Earth detail map and
the 256x256 sky/cirrus map. Raw PNGs go to a temp directory and are encoded to
lossy WebP q0.85 by tools/encode_cloud_textures.gd, matching the existing
encode_ui_images.gd pattern.

Run:
  python3 tools/render_cloud_textures.py
  python3 tools/render_cloud_textures.py --out-dir /tmp/cloud_verify
"""
import argparse
import hashlib
import math
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEFAULT_OUT = os.path.join(ROOT, "assets", "clouds")
DEFAULT_GODOT = "/tmp/godot/Godot_v4.7.2-stable_linux.x86_64"
TOTAL_LIMIT = 600 * 1024
MAP_LIMIT = 60 * 1024

WORLDS = [
    ("earth", 1501, "swirl", 0.55),
    ("venus", 1502, "venus", 0.95),
    ("jupiter", 1503, "jupiter", 0.70),
    ("saturn", 1504, "saturn", 0.35),
    ("uranus", 1505, "uranus", 0.20),
    ("neptune", 1506, "neptune", 0.30),
    ("mars", 1507, "mars", 0.10),
]


def clamp01(v):
    if v < 0.0:
        return 0.0
    if v > 1.0:
        return 1.0
    return v


def smoothstep(e0, e1, x):
    if e0 == e1:
        return 0.0 if x < e0 else 1.0
    t = clamp01((x - e0) / (e1 - e0))
    return t * t * (3.0 - 2.0 * t)


def lattice_values(count, seed):
    """Deterministic 24-bit lattice values; independent of Python random()."""
    out = [0.0] * count
    x = (int(seed) * 1664525 + 1013904223) & 0xFFFFFFFF
    for i in range(count):
        x = (x * 1664525 + 1013904223) & 0xFFFFFFFF
        out[i] = ((x >> 8) & 0xFFFFFF) / 16777215.0
    return out


def value_field(w, h, fx, fy, seed):
    """Tileable bilinear value noise on a periodic fx by fy lattice."""
    grid = lattice_values(fx * fy, seed)
    x0 = [0] * w
    x1 = [0] * w
    tx = [0.0] * w
    for x in range(w):
        u = (x + 0.5) / float(w) * fx
        ix = int(math.floor(u))
        f = u - ix
        ix %= fx
        x0[x] = ix
        x1[x] = (ix + 1) % fx
        tx[x] = f * f * (3.0 - 2.0 * f)
    out = [0.0] * (w * h)
    for y in range(h):
        v = (y + 0.5) / float(h) * fy
        iy = int(math.floor(v))
        f = v - iy
        iy %= fy
        iy1 = (iy + 1) % fy
        ty = f * f * (3.0 - 2.0 * f)
        r0 = iy * fx
        r1 = iy1 * fx
        base = y * w
        for x in range(w):
            a = grid[r0 + x0[x]]
            b = grid[r0 + x1[x]]
            c = grid[r1 + x0[x]]
            d = grid[r1 + x1[x]]
            top = a + (b - a) * tx[x]
            bot = c + (d - c) * tx[x]
            out[base + x] = top + (bot - top) * ty
    return out


def fbm_field(w, h, fx, fy, octaves, seed, lacunarity=2.0, gain=0.5):
    total = [0.0] * (w * h)
    amp_sum = 0.0
    amp = 1.0
    for o in range(octaves):
        cfx = max(1, int(round(fx * (lacunarity ** o))))
        cfy = max(1, int(round(fy * (lacunarity ** o))))
        field = value_field(w, h, cfx, cfy, seed + o * 7919)
        for i in range(w * h):
            total[i] += field[i] * amp
        amp_sum += amp
        amp *= gain
    inv = 1.0 / max(amp_sum, 1e-9)
    for i in range(w * h):
        total[i] = clamp01(total[i] * inv)
    return total


def upsample2_periodic(src, w, h):
    """2x bilinear upsample with periodic edges."""
    nw = w * 2
    nh = h * 2
    out = [0.0] * (nw * nh)
    for y in range(nh):
        sy = (y + 0.5) * 0.5 - 0.5
        y0 = int(math.floor(sy))
        ty = sy - y0
        ty = ty * ty * (3.0 - 2.0 * ty)
        ya = y0 % h
        yb = (y0 + 1) % h
        ra = ya * w
        rb = yb * w
        row = y * nw
        for x in range(nw):
            sx = (x + 0.5) * 0.5 - 0.5
            x0 = int(math.floor(sx))
            tx = sx - x0
            tx = tx * tx * (3.0 - 2.0 * tx)
            xa = x0 % w
            xb = (x0 + 1) % w
            a = src[ra + xa]
            b = src[ra + xb]
            c = src[rb + xa]
            d = src[rb + xb]
            top = a + (b - a) * tx
            bot = c + (d - c) * tx
            out[row + x] = top + (bot - top) * ty
    return out


def gauss(x, y, cx, cy, sx, sy):
    dx = (x - cx) / sx
    dy = (y - cy) / sy
    return math.exp(-(dx * dx + dy * dy))


def world_fields(kind, seed, cov, w, h):
    detail = fbm_field(w, h, 12, 12, 3, seed + 101)
    low = fbm_field(w, h, 4, 4, 4, seed)
    if kind in ("venus", "jupiter", "saturn", "mars"):
        fx = 2 if kind in ("venus", "saturn") else 3
        fy = 14 if kind in ("saturn", "mars") else 12
        if kind == "jupiter":
            fy = 16
        streak = fbm_field(w, h, fx, fy, 4, seed + 202)
    else:
        streak = fbm_field(w, h, 2, 12, 4, seed + 202)
    thr = clamp01(0.72 - 0.40 * cov)
    r = [0.0] * (w * h)
    g = [0.0] * (w * h)
    b = [0.0] * (w * h)
    for y in range(h):
        v = (y + 0.5) / float(h)
        row_bias = 0.0
        if kind == "swirl":
            row_bias = 0.14 * math.exp(-((v - 0.52) / 0.10) ** 2) + 0.07 * math.exp(-((v - 0.25) / 0.12) ** 2) + 0.07 * math.exp(-((v - 0.78) / 0.12) ** 2)
        for x in range(w):
            i = y * w + x
            u = (x + 0.5) / float(w)
            d = detail[i]
            s = streak[i]
            lo = low[i]
            g[i] = d
            b[i] = s
            if kind == "swirl":
                val = lo * 0.78 + s * 0.22 + row_bias
                r[i] = smoothstep(thr - 0.09, thr + 0.10, val)
            elif kind == "mars":
                val = s * 0.72 + lo * 0.28
                r[i] = smoothstep(thr - 0.05, thr + 0.07, val) * 0.9
            elif kind == "venus":
                val = s * 0.55 + lo * 0.45
                r[i] = smoothstep(thr - 0.13, thr + 0.05, val)
            elif kind == "jupiter":
                val = s * 0.62 + lo * 0.38
                r[i] = smoothstep(thr - 0.09, thr + 0.10, val)
            elif kind == "saturn":
                val = s * 0.58 + lo * 0.42
                r[i] = smoothstep(thr - 0.10, thr + 0.13, val) * 0.92
            elif kind == "uranus":
                band = 0.5 + 0.5 * math.sin(v * math.tau * 6.0 + lo * 3.0)
                cloud = gauss(u, v, 0.62, 0.36, 0.065, 0.10)
                r[i] = clamp01(0.10 * band * (0.55 + 0.45 * s) + 0.88 * cloud)
            else:  # neptune: three long white cirrus streaks, no dark spot
                band = 0.5 + 0.5 * math.sin(v * math.tau * 5.0 + lo * 2.5)
                stre = gauss(u, v, 0.27, 0.31, 0.16, 0.038) + gauss(u, v, 0.54, 0.50, 0.19, 0.032) + gauss(u, v, 0.76, 0.68, 0.15, 0.036)
                r[i] = clamp01(0.12 * band * (0.5 + 0.5 * s) + 0.86 * stre)
    return r, g, b


def earth_detail_fields(w, h):
    r = fbm_field(w, h, 16, 16, 4, 2601)
    g = fbm_field(w, h, 24, 24, 3, 2602, lacunarity=2.1, gain=0.55)
    b = fbm_field(w, h, 8, 20, 3, 2603)
    return r, g, b


def sky_noise_fields(w, h):
    # R: tileable 3-octave fBm for High shader octaves.
    # G: baked cirrus streaks for Balanced (single texture sample, no fBm).
    # B: second tileable fBm for High octave 2/3 detail.
    r = fbm_field(w, h, 4, 4, 3, 3601)
    b = fbm_field(w, h, 8, 8, 3, 3602)
    aniso = fbm_field(w, h, 2, 10, 4, 3603)
    g = [0.0] * (w * h)
    for y in range(h):
        for x in range(w):
            i = y * w + x
            g[i] = smoothstep(0.44, 0.78, aniso[i])
    return r, g, b


def write_png_rgba(path, w, h, r, g, b, a):
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        base = y * w
        for x in range(w):
            i = base + x
            raw.append(int(clamp01(r[i]) * 255.0 + 0.5))
            raw.append(int(clamp01(g[i]) * 255.0 + 0.5))
            raw.append(int(clamp01(b[i]) * 255.0 + 0.5))
            raw.append(int(clamp01(a[i]) * 255.0 + 0.5))

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 6)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def write_png_rgb(path, w, h, r, g, b):
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        base = y * w
        for x in range(w):
            i = base + x
            raw.append(int(clamp01(r[i]) * 255.0 + 0.5))
            raw.append(int(clamp01(g[i]) * 255.0 + 0.5))
            raw.append(int(clamp01(b[i]) * 255.0 + 0.5))

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 6)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def upsample2_rgba(src, w, h):
    nw, nh = w * 2, h * 2
    out = [0.0] * (nw * nh)
    for y in range(nh):
        sy = (y + 0.5) * 0.5 - 0.5
        y0 = int(math.floor(sy))
        ty = sy - y0
        ty = ty * ty * (3.0 - 2.0 * ty)
        ya = y0 % h
        yb = (y0 + 1) % h
        ra = ya * w
        rb = yb * w
        row = y * nw
        for x in range(nw):
            sx = (x + 0.5) * 0.5 - 0.5
            x0 = int(math.floor(sx))
            tx = sx - x0
            tx = tx * tx * (3.0 - 2.0 * tx)
            xa = x0 % w
            xb = (x0 + 1) % w
            a = src[ra + xa]
            b = src[ra + xb]
            c = src[rb + xa]
            d = src[rb + xb]
            top = a + (b - a) * tx
            bot = c + (d - c) * tx
            out[row + x] = top + (bot - top) * ty
    return out


def downsample2(src, w, h):
    nw, nh = w // 2, h // 2
    out = [0.0] * (nw * nh)
    for y in range(nh):
        for x in range(nw):
            i = (y * 2) * w + x * 2
            j = (y * 2 + 1) * w + x * 2
            out[y * nw + x] = (src[i] + src[i + 1] + src[j] + src[j + 1]) * 0.25
    return out


def puff_atlas_images():
    """4 soft top-lit puff variants in a 1024x1024 RGBA atlas plus a 512 half copy."""
    cell = 512
    full_w, full_h = cell * 2, cell * 2
    channels = [[0.0] * (full_w * full_h) for _ in range(4)]
    for variant in range(4):
        low = 128
        dens = fbm_field(low, low, 4, 4, 4, 4100 + variant * 97)
        fine = fbm_field(low, low, 10, 10, 3, 5100 + variant * 89)
        r = [0.0] * (low * low)
        g = [0.0] * (low * low)
        b = [0.0] * (low * low)
        a = [0.0] * (low * low)
        offx = (variant - 1.5) * 0.045
        offy = ((variant % 2) - 0.5) * 0.035
        for y in range(low):
            v = (y + 0.5) / float(low)
            for x in range(low):
                i = y * low + x
                u = (x + 0.5) / float(low)
                dx = (u - 0.5 - offx) / (0.34 + 0.03 * (variant % 2))
                dy = (v - 0.52 - offy) / 0.24
                rad = math.sqrt(dx * dx + dy * dy)
                edge = 1.0 - smoothstep(0.62, 1.0, rad)
                n = dens[i] * 0.72 + fine[i] * 0.28
                body = smoothstep(0.34, 0.78, n + (1.0 - min(1.0, rad)) * 0.32)
                alpha = clamp01(edge * body * (0.86 + 0.14 * (variant / 3.0)))
                # Baked top light: bright top, cooler/darker base, noise breakup.
                light = clamp01(1.06 - 0.34 * v + 0.12 * (n - 0.5) + 0.05 * (variant - 1.5))
                r[i] = light
                g[i] = light * 0.985
                b[i] = light * 0.965
                a[i] = alpha
        # Upsample twice (128 -> 256 -> 512) and write into the 2x2 cell.
        r = upsample2_periodic(upsample2_periodic(r, low, low), low * 2, low * 2)
        g = upsample2_periodic(upsample2_periodic(g, low, low), low * 2, low * 2)
        b = upsample2_periodic(upsample2_periodic(b, low, low), low * 2, low * 2)
        a = upsample2_periodic(upsample2_periodic(a, low, low), low * 2, low * 2)
        cx = (variant % 2) * cell
        cy = (variant // 2) * cell
        for y in range(cell):
            srcrow = y * cell
            dstrow = (cy + y) * full_w + cx
            for ch, arr in enumerate((r, g, b, a)):
                channels[ch][dstrow:dstrow + cell] = arr[srcrow:srcrow + cell]
    half = [downsample2(arr, full_w, full_h) for arr in channels]
    return channels, half


def find_godot(explicit):
    candidates = []
    if explicit:
        candidates.append(explicit)
    env_bin = os.environ.get("GODOT_BIN")
    if env_bin:
        candidates.append(env_bin)
    candidates.append(DEFAULT_GODOT)
    found = shutil.which("godot") or shutil.which("godot4")
    if found:
        candidates.append(found)
    for c in candidates:
        if c and os.path.isfile(c) and os.access(c, os.X_OK):
            return c
    raise RuntimeError("Godot binary not found; pass --godot-bin or set GODOT_BIN")


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def generate(raw_dir):
    os.makedirs(raw_dir, exist_ok=True)
    iw, ih = 512, 256
    for world, seed, kind, cov in WORLDS:
        r, g, b = world_fields(kind, seed, cov, iw, ih)
        r = upsample2_periodic(r, iw, ih)
        g = upsample2_periodic(g, iw, ih)
        b = upsample2_periodic(b, iw, ih)
        write_png_rgb(os.path.join(raw_dir, world + "_clouds_a.png"), 1024, 512, r, g, b)
    r, g, b = earth_detail_fields(256, 128)
    write_png_rgb(os.path.join(raw_dir, "earth_clouds_b.png"), 512, 256,
                  upsample2_periodic(r, 256, 128),
                  upsample2_periodic(g, 256, 128),
                  upsample2_periodic(b, 256, 128))
    r, g, b = sky_noise_fields(256, 256)
    write_png_rgb(os.path.join(raw_dir, "sky_noise.png"), 256, 256, r, g, b)
    channels, half = puff_atlas_images()
    write_png_rgba(os.path.join(raw_dir, "puff_atlas.png"), 1024, 1024, channels[0], channels[1], channels[2], channels[3])
    write_png_rgba(os.path.join(raw_dir, "puff_atlas_half.png"), 512, 512, half[0], half[1], half[2], half[3])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out-dir", default=DEFAULT_OUT)
    ap.add_argument("--raw-dir", default="")
    ap.add_argument("--godot-bin", default="")
    ap.add_argument("--keep-raw", action="store_true")
    args = ap.parse_args()
    raw_dir = args.raw_dir or tempfile.mkdtemp(prefix="cloud_raw_")
    out_dir = os.path.abspath(args.out_dir)
    os.makedirs(out_dir, exist_ok=True)
    godot = find_godot(args.godot_bin)
    generate(raw_dir)
    cmd = [
        godot, "--headless", "--path", ROOT, "--script", os.path.join(ROOT, "tools", "encode_cloud_textures.gd"),
        "--", "--src-dir", raw_dir, "--out-dir", out_dir,
    ]
    proc = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    sys.stdout.write(proc.stdout)
    if not args.keep_raw and not args.raw_dir:
        shutil.rmtree(raw_dir, ignore_errors=True)
    total = 0
    expected = [w[0] + "_clouds_a.webp" for w in WORLDS] + ["earth_clouds_b.webp", "sky_noise.webp", "puff_atlas.webp", "puff_atlas_half.webp"]
    for name in expected:
        path = os.path.join(out_dir, name)
        if not os.path.isfile(path):
            print("CLOUD_ASSET MISSING", name)
            return 1
        size = os.path.getsize(path)
        total += size
        if name.endswith("_clouds_a.webp"):
            limit = MAP_LIMIT
        elif name == "puff_atlas.webp":
            limit = 90 * 1024
        elif name == "puff_atlas_half.webp":
            limit = 45 * 1024
        else:
            limit = TOTAL_LIMIT
        print("CLOUD_ASSET %s bytes=%d sha256=%s limit=%d ok=%s" % (name, size, sha256_file(path), limit, size <= limit))
        if size > limit:
            return 1
    print("CLOUD_ASSET_TOTAL bytes=%d limit=%d ok=%s" % (total, TOTAL_LIMIT, total <= TOTAL_LIMIT))
    if proc.returncode != 0 or total > TOTAL_LIMIT:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
