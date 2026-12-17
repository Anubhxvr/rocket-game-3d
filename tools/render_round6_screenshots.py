#!/usr/bin/env python3
"""Offline software renders for Round 6 visual review.

No GPU, browser or display is available in the VM, so this script draws the
Round 6 look with a small numpy z-buffer rasteriser from the brief parameters.
Each PNG is labelled "OFFLINE RENDER - NO GPU CAPTURE" in the corner.
Run: python3 tools/render_round6_screenshots.py
"""
import math
import os
import struct
import zlib
import numpy as np

OUT_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "docs", "screenshots", "round6")
PI = math.pi
HULL = np.array([0.725, 0.737, 0.753])          # #b9bcc0
STEEL_D = np.array([0.34, 0.37, 0.41])
SKIRT = np.array([0.055, 0.06, 0.068])
BELL = np.array([0.19, 0.2, 0.22])
BELL_HOT = np.array([0.42, 0.31, 0.24])
TILE = np.array([0.085, 0.085, 0.095])
FLAP = np.array([0.11, 0.105, 0.11])
ORANGE = np.array([1.0, 0.54, 0.23])
YELLOW = np.array([1.0, 0.95, 0.78])
VIOLET = np.array([0.48, 0.43, 1.0])
BLUE = np.array([0.31, 0.49, 1.0])

# ------------------------------------------------------------------ 5x7 font
_FONT = {
    "A": ["01110", "10001", "10001", "11111", "10001", "10001", "10001"],
    "B": ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
    "C": ["01110", "10001", "10000", "10000", "10000", "10001", "01110"],
    "D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
    "E": ["11111", "10000", "10000", "11110", "10000", "10000", "11111"],
    "F": ["11111", "10000", "10000", "11110", "10000", "10000", "10000"],
    "G": ["01110", "10001", "10000", "10111", "10001", "10001", "01111"],
    "H": ["10001", "10001", "10001", "11111", "10001", "10001", "10001"],
    "I": ["11111", "00100", "00100", "00100", "00100", "00100", "11111"],
    "J": ["00111", "00010", "00010", "00010", "00010", "10010", "01100"],
    "K": ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
    "L": ["10000", "10000", "10000", "10000", "10000", "10000", "11111"],
    "M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
    "N": ["10001", "11001", "10101", "10011", "10001", "10001", "10001"],
    "O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
    "P": ["11110", "10001", "10001", "11110", "10000", "10000", "10000"],
    "Q": ["01110", "10001", "10001", "10001", "10101", "10010", "01101"],
    "R": ["11110", "10001", "10001", "11110", "10100", "10010", "10001"],
    "S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
    "T": ["11111", "00100", "00100", "00100", "00100", "00100", "00100"],
    "U": ["10001", "10001", "10001", "10001", "10001", "10001", "01110"],
    "V": ["10001", "10001", "10001", "10001", "10001", "01010", "00100"],
    "W": ["10001", "10001", "10001", "10101", "10101", "11011", "10001"],
    "X": ["10001", "10001", "01010", "00100", "01010", "10001", "10001"],
    "Y": ["10001", "10001", "01010", "00100", "00100", "00100", "00100"],
    "Z": ["11111", "00001", "00010", "00100", "01000", "10000", "11111"],
    "0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
    "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
    "2": ["01110", "10001", "00001", "00110", "01000", "10000", "11111"],
    "3": ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
    "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
    "5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
    "6": ["01110", "10000", "11110", "10001", "10001", "10001", "01110"],
    "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
    "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
    "9": ["01110", "10001", "10001", "01111", "00001", "00001", "01110"],
    " ": ["00000"] * 7, ".": ["00000", "00000", "00000", "00000", "00000", "00110", "00110"],
    ",": ["00000", "00000", "00000", "00000", "00110", "00110", "01100"],
    ":": ["00000", "00110", "00110", "00000", "00110", "00110", "00000"],
    "-": ["00000", "00000", "00000", "11111", "00000", "00000", "00000"],
    "+": ["00000", "00100", "00100", "11111", "00100", "00100", "00000"],
    "/": ["00001", "00010", "00010", "00100", "01000", "01000", "10000"],
    "(": ["00010", "00100", "01000", "01000", "01000", "00100", "00010"],
    ")": ["01000", "00100", "00010", "00010", "00010", "00100", "01000"],
    "%": ["11001", "11010", "00010", "00100", "01000", "01011", "10011"],
    ">": ["10000", "01000", "00100", "00010", "00100", "01000", "10000"],
    "<": ["00001", "00010", "00100", "01000", "00100", "00010", "00001"],
    "=": ["00000", "00000", "11111", "00000", "11111", "00000", "00000"],
    "#": ["01010", "01010", "11111", "01010", "11111", "01010", "01010"],
    "*": ["00000", "10101", "01110", "11111", "01110", "10101", "00000"],
    "C_DEG": ["01100", "10010", "10010", "01100", "00000", "00000", "00000"],
}


def write_png(path, img):
    a = np.clip(img, 0.0, 1.0)
    a = (a * 255.0 + 0.5).astype(np.uint8)
    h, w, _ = a.shape
    raw = b"".join(b"\x00" + a[y].tobytes() for y in range(h))

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 7)) + chunk(b"IEND", b"")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(png)
    return len(png)


def norm(v):
    n = np.linalg.norm(v)
    return v / n if n > 1e-9 else v


def rgb(c):
    return np.asarray(c, dtype=np.float32) * 255.0 if np.max(c) > 1.5 else np.asarray(c, dtype=np.float32)


class Renderer:
    def __init__(self, w=1280, h=720):
        self.w, self.h = w, h
        self.img = np.zeros((h, w, 3), dtype=np.float32)
        self.zbuf = np.full((h, w), 1e9, dtype=np.float32)
        self.eye = np.array([0.0, 0.0, 100.0])
        self.right = np.array([1.0, 0.0, 0.0])
        self.up = np.array([0.0, 1.0, 0.0])
        self.fwd = np.array([0.0, 0.0, -1.0])
        self.focal = 700.0
        self.light = norm(np.array([-0.45, 0.72, 0.62]))

    def camera(self, eye, target, up=(0.0, 1.0, 0.0), fov=46.0):
        self.eye = np.asarray(eye, dtype=np.float64)
        target = np.asarray(target, dtype=np.float64)
        self.fwd = norm(target - self.eye)
        u = np.asarray(up, dtype=np.float64)
        r = np.cross(self.fwd, u)
        if np.linalg.norm(r) < 1e-6:
            r = np.cross(self.fwd, np.array([0.0, 0.0, 1.0]))
        self.right = norm(r)
        self.up = norm(np.cross(self.right, self.fwd))
        self.focal = 0.5 * self.h / math.tan(math.radians(fov) * 0.5)

    def project(self, pts):
        p = np.asarray(pts, dtype=np.float64)
        d = p - self.eye
        xc = d @ self.right
        yc = d @ self.up
        zc = d @ self.fwd
        zc_safe = np.where(np.abs(zc) < 1e-4, 1e-4, zc)
        sx = self.w * 0.5 + self.focal * xc / zc_safe
        sy = self.h * 0.5 - self.focal * yc / zc_safe
        return np.stack([sx, sy, zc], axis=-1)

    def _shade(self, base, n, center, emission=0.0, rough=0.35, alpha=1.0):
        n = norm(n)
        view = norm(self.eye - center)
        if n @ view < 0.0:
            n = -n
        diff = max(0.0, float(n @ self.light))
        spec = max(0.0, float((2.0 * (n @ self.light) * n - self.light) @ view))
        spec = spec ** (8.0 + 26.0 * (1.0 - rough)) * (1.0 - rough) * 0.85
        rim = (1.0 - abs(float(n @ view))) ** 2.5 * 0.35
        col = base * (0.24 + 0.78 * diff) + np.array([1.0, 0.96, 0.9]) * spec + base * rim
        if emission > 0.0:
            col = col + base * emission
        return np.clip(col, 0.0, 4.0)

    def tri(self, p0, p1, p2, base, alpha=1.0, mode="opaque", emission=0.0, rough=0.35, shade=True):
        p = np.asarray([p0, p1, p2], dtype=np.float64)
        n = np.cross(p[1] - p[0], p[2] - p[0])
        if np.linalg.norm(n) < 1e-9:
            return
        center = p.mean(axis=0)
        col = self._shade(np.asarray(base, dtype=np.float32), n, center, emission, rough, alpha) if shade else np.asarray(base, dtype=np.float32)
        q = self.project(p)
        if np.any(q[:, 2] <= 0.02):
            return
        x0, y0 = q[0, 0], q[0, 1]
        x1, y1 = q[1, 0], q[1, 1]
        x2, y2 = q[2, 0], q[2, 1]
        minx = max(0, int(math.floor(min(x0, x1, x2))))
        maxx = min(self.w - 1, int(math.ceil(max(x0, x1, x2))))
        miny = max(0, int(math.floor(min(y0, y1, y2))))
        maxy = min(self.h - 1, int(math.ceil(max(y0, y1, y2))))
        if minx > maxx or miny > maxy:
            return
        den = (y1 - y2) * (x0 - x2) + (x2 - x1) * (y0 - y2)
        if abs(den) < 1e-9:
            return
        xs = np.arange(minx, maxx + 1, dtype=np.float32)[None, :] + 0.5
        ys = np.arange(miny, maxy + 1, dtype=np.float32)[:, None] + 0.5
        w0 = ((y1 - y2) * (xs - x2) + (x2 - x1) * (ys - y2)) / den
        w1 = ((y2 - y0) * (xs - x2) + (x0 - x2) * (ys - y2)) / den
        w2 = 1.0 - w0 - w1
        mask = (w0 >= 0.0) & (w1 >= 0.0) & (w2 >= 0.0)
        if not np.any(mask):
            return
        z = w0 * q[0, 2] + w1 * q[1, 2] + w2 * q[2, 2]
        zb = self.zbuf[miny:maxy + 1, minx:maxx + 1]
        hit = mask & (z < zb + (0.02 if mode != "opaque" else 0.0))
        if not np.any(hit):
            return
        region = self.img[miny:maxy + 1, minx:maxx + 1]
        if mode == "opaque":
            region[hit] = col
            zb[hit] = z[hit]
        elif mode == "add":
            region[hit] += col * (alpha * 1.0)
        else:
            a = alpha
            region[hit] = region[hit] * (1.0 - a) + col * a

    def quad(self, p0, p1, p2, p3, base, **kw):
        self.tri(p0, p1, p2, base, **kw)
        self.tri(p0, p2, p3, base, **kw)

    def glow(self, x, y, rx, ry, color, strength=1.0, add=True, z=None):
        if rx <= 0.5 or ry <= 0.5:
            return
        x0 = max(0, int(x - rx * 2.6))
        x1 = min(self.w - 1, int(x + rx * 2.6))
        y0 = max(0, int(y - ry * 2.6))
        y1 = min(self.h - 1, int(y + ry * 2.6))
        if x0 > x1 or y0 > y1:
            return
        yy, xx = np.mgrid[y0:y1 + 1, x0:x1 + 1].astype(np.float32)
        d = ((xx - x) / rx) ** 2 + ((yy - y) / ry) ** 2
        g = np.exp(-d * 1.45) * strength
        if z is not None:
            g = g * (self.zbuf[y0:y1 + 1, x0:x1 + 1] >= z * 0.75)
        if add:
            self.img[y0:y1 + 1, x0:x1 + 1] += g[..., None] * np.asarray(color, dtype=np.float32)
        else:
            a = np.clip(g, 0.0, 1.0)[..., None]
            self.img[y0:y1 + 1, x0:x1 + 1] = self.img[y0:y1 + 1, x0:x1 + 1] * (1.0 - a) + np.asarray(color, dtype=np.float32) * a

    def screen_line(self, a, b, color, thickness=2.0, alpha=1.0, add=True):
        steps = max(2, int(math.hypot(b[0] - a[0], b[1] - a[1])))
        col = np.asarray(color, dtype=np.float32)
        r = max(0, int(thickness) - 1)
        for i in range(steps + 1):
            t = i / max(1, steps)
            x = a[0] + (b[0] - a[0]) * t
            y = a[1] + (b[1] - a[1]) * t
            ix, iy = int(x), int(y)
            if ix >= r and iy >= r and ix < self.w - r and iy < self.h - r:
                if add:
                    self.img[iy - r:iy + r + 1, ix - r:ix + r + 1] += col * (alpha / max(1, thickness))
                else:
                    self.img[iy - r:iy + r + 1, ix - r:ix + r + 1] = col

    def line(self, a, b, color, thickness=2.0, alpha=1.0, add=True):
        qa = self.project(np.asarray(a, dtype=np.float64))
        qb = self.project(np.asarray(b, dtype=np.float64))
        if qa[2] <= 0.05 or qb[2] <= 0.05:
            return
        self.screen_line((qa[0], qa[1]), (qb[0], qb[1]), color, thickness, alpha, add)

    # ------------------------------------------------------------- primitives
    def cylinder(self, center, r0, r1, y0, y1, n=28, base=HULL, rough=0.3, emission=0.0, alpha=1.0, mode="opaque", caps=True):
        cx, cy, cz = center
        a0 = np.linspace(0, 2 * PI, n + 1)
        for i in range(n):
            t0, t1 = a0[i], a0[i + 1]
            p00 = np.array([cx + r0 * math.cos(t0), cy + y0, cz + r0 * math.sin(t0)])
            p01 = np.array([cx + r0 * math.cos(t1), cy + y0, cz + r0 * math.sin(t1)])
            p10 = np.array([cx + r1 * math.cos(t0), cy + y1, cz + r1 * math.sin(t0)])
            p11 = np.array([cx + r1 * math.cos(t1), cy + y1, cz + r1 * math.sin(t1)])
            self.quad(p00, p01, p11, p10, base, rough=rough, emission=emission, alpha=alpha, mode=mode)
        if caps:
            for yy, rr, flip in ((y0, r0, True), (y1, r1, False)):
                if rr <= 0.01:
                    continue
                cc = np.array([cx, cy + yy, cz])
                for i in range(n):
                    t0, t1 = a0[i], a0[i + 1]
                    p0 = cc + np.array([rr * math.cos(t0), 0.0, rr * math.sin(t0)])
                    p1 = cc + np.array([rr * math.cos(t1), 0.0, rr * math.sin(t1)])
                    if flip:
                        self.tri(cc, p1, p0, base * 0.7, rough=rough, emission=emission, alpha=alpha, mode=mode)
                    else:
                        self.tri(cc, p0, p1, base, rough=rough, emission=emission, alpha=alpha, mode=mode)

    def lathe(self, origin, profile, n=20, base=BELL, rough=0.3, emission=0.0, mode="opaque", alpha=1.0, arc=(0.0, 2 * PI)):
        ox, oy, oz = origin
        a0, a1 = arc
        angles = np.linspace(a0, a1, n + 1)
        for i in range(n):
            t0, t1 = angles[i], angles[i + 1]
            for j in range(len(profile) - 1):
                r0, y0 = profile[j]
                r1, y1 = profile[j + 1]
                p00 = np.array([ox + r0 * math.cos(t0), oy + y0, oz + r0 * math.sin(t0)])
                p01 = np.array([ox + r0 * math.cos(t1), oy + y0, oz + r0 * math.sin(t1)])
                p10 = np.array([ox + r1 * math.cos(t0), oy + y1, oz + r1 * math.sin(t0)])
                p11 = np.array([ox + r1 * math.cos(t1), oy + y1, oz + r1 * math.sin(t1)])
                self.quad(p00, p01, p11, p10, base, rough=rough, emission=emission, mode=mode, alpha=alpha)

    def box(self, center, size, base, rot_y=0.0, rot_z=0.0, rot_x=0.0, rough=0.4, emission=0.0, mode="opaque", alpha=1.0):
        cx, cy, cz = center
        sx, sy, sz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
        corners = np.array([[-sx, -sy, -sz], [sx, -sy, -sz], [sx, sy, -sz], [-sx, sy, -sz],
                            [-sx, -sy, sz], [sx, -sy, sz], [sx, sy, sz], [-sx, sy, sz]], dtype=np.float64)
        if rot_z:
            c, s = math.cos(rot_z), math.sin(rot_z)
            rz = np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])
            corners = corners @ rz.T
        if rot_x:
            c, s = math.cos(rot_x), math.sin(rot_x)
            rx = np.array([[1, 0, 0], [0, c, -s], [0, s, c]])
            corners = corners @ rx.T
        if rot_y:
            c, s = math.cos(rot_y), math.sin(rot_y)
            ry = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])
            corners = corners @ ry.T
        corners = corners + np.array([cx, cy, cz])
        faces = [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (3, 2, 6, 7), (0, 3, 7, 4), (1, 5, 6, 2)]
        for f in faces:
            self.quad(corners[f[0]], corners[f[1]], corners[f[2]], corners[f[3]], base, rough=rough, emission=emission, mode=mode, alpha=alpha)

    def sphere(self, center, radius, base, n=24, m=12, rough=0.35, emission=0.0, mode="opaque", alpha=1.0):
        prof = []
        for j in range(m + 1):
            a = -PI * 0.5 + PI * j / m
            prof.append((max(0.0001, radius * math.cos(a)), radius * math.sin(a)))
        self.lathe(center, prof, n=n, base=base, rough=rough, emission=emission, mode=mode, alpha=alpha)

    # ------------------------------------------------------------------- text
    def text_width(self, s, scale=2):
        return len(s) * 6 * scale - scale

    def text(self, s, x, y, scale=2, color=(1.0, 0.95, 0.83), bg=True, align="left", alpha=1.0):
        s = s.upper()
        w = self.text_width(s, scale)
        if align == "right":
            x -= w
        elif align == "center":
            x -= w // 2
        if bg:
            x0, x1 = max(0, x - 6 * scale), min(self.w, x + w + 6 * scale)
            y0, y1 = max(0, y - 4 * scale), min(self.h, y + (7 + 3) * scale)
            if x0 < x1 and y0 < y1:
                self.img[y0:y1, x0:x1] *= 0.35
        col = np.asarray(color, dtype=np.float32) * alpha
        cx = x
        for ch in s:
            if ch == "\u00b0":
                rows = _FONT["C_DEG"]
            else:
                rows = _FONT.get(ch, _FONT[" "])
            for ry, row in enumerate(rows):
                for rx, bit in enumerate(row):
                    if bit == "1":
                        px0 = cx + rx * scale
                        py0 = y + ry * scale
                        px1 = min(self.w, px0 + scale)
                        py1 = min(self.h, py0 + scale)
                        if px0 >= 0 and py0 >= 0 and px0 < self.w and py0 < self.h:
                            self.img[py0:py1, px0:px1] = col[:3]
            cx += 6 * scale
        return w

    def finish(self, stamp=True):
        if stamp:
            self.text("OFFLINE RENDER - NO GPU CAPTURE", self.w - 16, self.h - 22, 1, (0.72, 0.76, 0.82), bg=True, align="right")
        return np.clip(self.img, 0.0, 1.0)


# --------------------------------------------------------------- backgrounds
def gradient(R, top, bottom, horizon=None):
    y = np.linspace(0.0, 1.0, R.h, dtype=np.float32)[:, None, None]
    if horizon is None:
        R.img[:] = np.asarray(top, dtype=np.float32)[None, None, :] * (1 - y) + np.asarray(bottom, dtype=np.float32)[None, None, :] * y
    else:
        hy = horizon / R.h
        lo = np.clip(y / max(hy, 1e-4), 0, 1)
        up = np.clip((y - hy) / max(1 - hy, 1e-4), 0, 1)
        topc = np.asarray(top, dtype=np.float32)[None, None, :]
        botc = np.asarray(bottom, dtype=np.float32)[None, None, :]
        R.img[:] = np.where(y < hy, topc * (1 - lo) + botc * lo, botc * (1 - up * 0.35))


def starfield(R, seed=7, count=520, bright=0.9, max_y=None):
    rng = np.random.default_rng(seed)
    xs = rng.integers(0, R.w, count)
    ys = rng.integers(0, int(max_y if max_y is not None else R.h), count)
    mag = rng.random(count) ** 2.2 * bright + 0.08
    tint = rng.random(count)
    for i in range(count):
        c = np.array([mag[i] * (0.88 + 0.12 * tint[i]), mag[i] * 0.92, mag[i] * 1.0], dtype=np.float32)
        x, y = int(xs[i]), int(ys[i])
        R.img[y, x] += c
        if mag[i] > 0.55:
            R.glow(x, y, 2.2 + 2.0 * mag[i], 2.2 + 2.0 * mag[i], c * 0.5, 0.8)


def earth_limb(R, cx, cy, radius, alt_km=100, stars=True, night=False, sea=(0.025, 0.09, 0.20)):
    if stars:
        starfield(R, seed=11 if alt_km < 150 else 23, count=520 if alt_km < 150 else 760, bright=0.9 if alt_km < 150 else 1.15)
    h, w = R.h, R.w
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)
    inside = d < radius
    if not np.any(inside):
        return
    nx = (xx - cx) / radius
    ny = (yy - cy) / radius
    nz = np.sqrt(np.clip(1.0 - nx * nx - ny * ny, 0.0, 1.0))
    # Ocean + cloud patterns (analytic, deterministic).
    clouds = (np.sin(nx * 13.0 + ny * 7.0) * np.sin(ny * 17.0 - nx * 5.0) * 0.5 + 0.5)
    clouds += 0.45 * (np.sin(nx * 31.0 + ny * 19.0) * np.sin(ny * 27.0 - nx * 23.0) * 0.5 + 0.5)
    clouds = np.clip((clouds - 0.72) * 2.4, 0.0, 1.0) ** 1.25
    land = np.clip((np.sin(nx * 5.2 + 1.3) * np.sin(ny * 4.1 - 0.6) - 0.35) * 3.0, 0.0, 1.0)
    surf = np.zeros((h, w, 3), dtype=np.float32)
    for c in range(3):
        surf[..., c] = sea[c] * (0.9 + 0.45 * nz) + 0.04 * nz
    surf += land[..., None] * np.array([0.14, 0.22, 0.10], dtype=np.float32)
    surf = surf * (1.0 - clouds[..., None] * 0.62) + clouds[..., None] * np.array([0.86, 0.92, 0.98], dtype=np.float32)
    # Sun lighting from upper-left.
    lx, ly, lz = -0.45, 0.55, 0.70
    light = np.clip(nx * lx + ny * ly + nz * lz, 0.0, 1.0)
    if night:
        light = light * 0.45
    limb_dark = np.clip(nz, 0.0, 1.0) ** 0.45
    surf *= (0.20 + 1.05 * light * (0.45 + 0.55 * limb_dark))[..., None]
    # Soft ocean sun glint.
    hx = nx * 0.3 - 0.4
    hy = ny * 0.3 + 0.45
    glint = np.clip(1.0 - np.sqrt(hx * hx + hy * hy) * 2.2, 0.0, 1.0) ** 8
    surf += glint[..., None] * np.array([0.55, 0.5, 0.38], dtype=np.float32) * (1.0 - clouds[..., None] * 0.7)
    # City lights hint on night limb.
    if night:
        surf += (clouds[..., None] * 0.02)
    R.img[inside] = surf[inside]
    # Atmosphere rim (inner + outer bloom).
    rim = np.exp(-((d - radius) / max(1.5, radius * 0.004)) ** 2)
    out = (d >= radius) & (d < radius + 38.0)
    fall = np.clip(1.0 - (d - radius) / 38.0, 0.0, 1.0) ** 2.6
    atm = np.array([0.22, 0.48, 1.0], dtype=np.float32)
    R.img[out] += (fall[out] * 0.85)[..., None] * atm
    R.img[inside] += (rim[inside] * 0.35)[..., None] * atm
    # Thin bright horizon line.
    thin = np.exp(-((d - radius) / 1.6) ** 2)
    R.img[out] += (thin[out] * 0.55)[..., None] * np.array([0.55, 0.75, 1.0], dtype=np.float32)


# ------------------------------------------------------------- rocket pieces
def raptor_positions():
    pts = []
    for ring, (cnt, rad, phase) in enumerate(((3, 1.1, 0.0), (10, 2.5, 0.31), (20, 4.4, 0.16))):
        for i in range(cnt):
            a = phase + 2 * PI * i / cnt
            pts.append((rad * math.cos(a), rad * math.sin(a), ring))
    return pts


def draw_bell(R, pos, r_exit=0.66, height=3.1, throat=0.23, seg=16, body_color=BELL, hot=0.0, low=False):
    x, y, z = pos
    # Lathe lip, torus ring, throat, ribbed chamber, powerhead, top 2.91 m.
    prof = [(r_exit, 0.0), (r_exit * 0.93, 0.10), (r_exit * 1.04, 0.26), (r_exit * 0.78, 0.42),
            (r_exit * 0.55, 0.78), (r_exit * 0.40, 1.25), (throat * 1.7, 1.55), (throat * 1.15, 1.72),
            (0.42, 1.86), (0.47, 2.35), (0.44, 2.58), (0.36, 2.72), (0.28, 2.91)]
    base = body_color * (1.0 - hot * 0.45) + np.array([1.0, 0.45, 0.16]) * (hot * 0.55)
    R.lathe((x, y, z), prof, n=12 if low else seg, base=base, rough=0.28, emission=hot * 0.9)
    # Dark exit disc and bright lip.
    if not low:
        R.cylinder((x, y, z), r_exit * 0.92, r_exit * 0.92, -0.01, 0.015, n=12 if low else seg, base=np.array([0.025, 0.028, 0.032]), rough=0.5, caps=True)
        R.cylinder((x, y, z), r_exit * 1.04, r_exit * 1.04, 0.20, 0.32, n=12 if low else seg, base=BELL_HOT if hot < 0.2 else base, rough=0.22, caps=False)


def draw_engine_cluster(R, base, scale=1.0, low=False, seg=12, show=33, hot_rings=(), bell_hot=0.0, colors=None):
    bx, by, bz = base
    pts = raptor_positions()
    for i, (tx, tz, ring) in enumerate(pts):
        if i >= show:
            continue
        x = bx + tx * scale
        z = bz + tz * scale
        y = by
        col = colors[ring] if colors else BELL
        h = 0.0 if ring in hot_rings else bell_hot * 0.35
        draw_bell(R, (x, y, z), r_exit=0.66 * scale, height=3.1 * scale, seg=seg, body_color=col, hot=h, low=low)


def draw_rocket_stack(R, base, scale=1.0, seg=24, low=False, hex_tiles=True, hot_fins=0.0, ship_only=False, booster_only=False, yaw=0.0, exposure=1.0):
    """Two-stage stack: booster 70 m + ship 50 m (catalog geometry: engine 2 m + tank)."""
    bx, by, bz = base
    S = scale
    r = 4.5 * S
    # Booster engines
    if not ship_only:
        draw_engine_cluster(R, (bx, by, bz), S, low=low, seg=12 if low else max(16, seg), bell_hot=0.0)
    # Black skirt 2.75 m + chines 5.85 m.
    if not ship_only:
        R.cylinder((bx, by, bz), r * 1.005, r * 1.005, 2.0 * S, 4.75 * S, n=seg, base=SKIRT, rough=0.55)
        # Chines: four small wedge plates at 5.85 m.
        for k in range(4):
            ang = yaw + k * PI * 0.5 + PI * 0.25
            px, pz = math.cos(ang), math.sin(ang)
            R.box((bx + px * (r + 0.42 * S), by + 5.85 * S, bz + pz * (r + 0.22 * S)), (1.2 * S, 0.95 * S, 0.34 * S),
                  HULL * 0.78, rot_y=-ang + PI * 0.5, rough=0.32)
        # Booster tank 2..68 m (hull starts above skirt).
        R.cylinder((bx, by, bz), r, r, 4.75 * S, 68.0 * S, n=seg, base=HULL * exposure, rough=0.26)
        # Soot near the base (subtle dark taper).
        R.cylinder((bx, by, bz), r * 1.002, r * 1.002, 4.76 * S, 14.0 * S, n=seg, base=np.array([0.16, 0.17, 0.18]), rough=0.6, mode="alpha", alpha=0.22)
        # Grid fins V2 = 4 at top of booster, 4.2 m reach.
        for k in range(4):
            ang = yaw + k * PI * 0.5
            px, pz = math.cos(ang), math.sin(ang)
            fc = np.array([0.18, 0.2, 0.22]) + np.array([1.0, 0.4, 0.12]) * hot_fins
            R.box((bx + px * (r + 1.35 * S), by + 64.0 * S, bz + pz * (r + 1.35 * S)), (0.34 * S, 3.0 * S, 3.3 * S),
                  fc, rot_y=-ang + PI * 0.5, rough=0.42, emission=hot_fins * 1.4)
            if not low:
                for j in range(4):
                    off = (-1.05 + j * 0.7) * S
                    ca, sa = math.cos(ang + PI * 0.5), math.sin(ang + PI * 0.5)
                    c = np.array([bx + px * (r + 1.55 * S) + ca * off, by + 64.0 * S, bz + pz * (r + 1.55 * S) + sa * off])
                    R.line(c - np.array([0, 1.35 * S, 0]), c + np.array([0, 1.35 * S, 0]), (0.4, 0.43, 0.47), 1, 0.35, add=False)
    # Interstage / hot-stage ring 68..70 m.
    if not ship_only:
        R.cylinder((bx, by, bz), r * 1.012, r * 1.012, 68.0 * S, 70.0 * S, n=seg, base=np.array([0.16, 0.17, 0.2]), rough=0.42)
        if not low:
            for k in range(12):
                ang = 2 * PI * k / 12
                R.box((bx + math.cos(ang) * r * 1.02, by + 69.0 * S, bz + math.sin(ang) * r * 1.02), (0.22 * S, 0.9 * S, 0.3 * S),
                      np.array([0.3, 0.32, 0.35]), rot_y=-ang, rough=0.35)
    if not booster_only:
        sy = by if ship_only else by + 70.0 * S
        # Ship tank 30 m (engine inside interstage).
        R.cylinder((bx, sy, bz), r, r, 0.0, 30.0 * S, n=seg, base=HULL * exposure, rough=0.24)
        # Hex tile / heat shield hint on the belly-facing side (+z toward camera).
        if hex_tiles and not low:
            rows = 10
            for j in range(rows):
                y0 = 1.0 + j * 2.75
                yy = sy + (y0 + 1.2) * S
                nx = r * 0.93
                nz = r * 0.36 + 0.03
                R.box((bx + (0.0 if j % 2 == 0 else 0.35) * S, yy, bz + nz * S), (2.3 * S, 1.35 * S, 0.09 * S),
                      TILE * (0.85 + 0.3 * ((j * 7) % 3) / 2.0), rough=0.72)
                R.box((bx + (-1.7 if j % 2 == 0 else -1.4) * S, yy, bz + nz * S + 0.02), (1.1 * S, 1.35 * S, 0.09 * S),
                      TILE * 0.82, rough=0.72)
                R.box((bx + (1.8 if j % 2 == 0 else 2.15) * S, yy, bz + nz * S + 0.02), (0.85 * S, 1.35 * S, 0.09 * S),
                      TILE * 0.9, rough=0.72)
        elif hex_tiles and low:
            # Low tier: flat dark decal strip, no hex relief.
            R.box((bx, sy + 16.0 * S, bz + r * 0.94 * S), (5.2 * S, 26.0 * S, 0.08 * S), np.array([0.1, 0.1, 0.11]), rough=0.8)
        # Nose: 18 m ogive (10..24 m catalog, default 18 m).
        nose = [(r, 30.0 * S), (r * 0.98, 31.2 * S), (r * 0.9, 33.0 * S), (r * 0.76, 35.5 * S),
                (r * 0.56, 38.5 * S), (r * 0.32, 41.5 * S), (r * 0.12, 44.5 * S), (0.06, 48.0 * S)]
        R.lathe((bx, sy, bz), nose, n=seg, base=HULL * exposure, rough=0.25)
        # Forward + aft flaps: 2 forward, 2 aft (~17 m tip to tip).
        flap_col = FLAP * (1.0 + hot_fins * 1.5)
        for side in (-1.0, 1.0):
            # Forward flaps near nose shoulder.
            R.box((bx + side * 6.55 * S, sy + 30.5 * S, bz), (4.1 * S, 6.2 * S, 0.42 * S), flap_col,
                  rot_z=side * math.radians(16.0), rot_y=yaw, rough=0.42, emission=hot_fins * 0.8)
            # Aft flaps near ship base.
            R.box((bx + side * 6.7 * S, sy + 5.2 * S, bz), (4.0 * S, 5.6 * S, 0.46 * S), flap_col,
                  rot_z=side * math.radians(-8.0), rot_y=yaw, rough=0.42, emission=hot_fins * 0.8)
            if not low:
                # Flap hinge fairing.
                R.box((bx + side * 4.75 * S, sy + 28.4 * S, bz), (0.9 * S, 1.6 * S, 1.0 * S), STEEL_D, rough=0.35)
                R.box((bx + side * 4.75 * S, sy + 5.8 * S, bz), (0.9 * S, 1.8 * S, 1.1 * S), STEEL_D, rough=0.35)


def draw_plume(R, exit_world, length, r_exit=0.66, scale=1.0, low=False, vac=False, throttle=1.0, afterburn=False, flicker_seed=0.0):
    """Screen-space layered additive plume from a projected engine exit."""
    q = R.project(np.array([exit_world]))[0]
    if q[2] <= 0.2:
        return
    x0, y0 = q[0], q[1]
    # Down direction in screen space (world -Y).
    qd = R.project(np.array([exit_world + np.array([0.0, -length, 0.0])]))[0]
    if qd[2] <= 0.2:
        dx, dy = 0.0, 1.0
        plen = R.focal * length / q[2]
    else:
        dx, dy = qd[0] - x0, qd[1] - y0
        plen = math.hypot(dx, dy)
    if plen < 1.0:
        return
    ux, uy = dx / plen, dy / plen
    # Perpendicular.
    px, py = -uy, ux
    px_scale = R.focal / q[2]
    r0 = max(1.2, r_exit * scale * px_scale)
    tlen = clamp(throttle ** 0.6, 0.35, 1.0)
    plen *= tlen
    steps = 5 if low else (8 if not vac else 10)
    if vac:
        cols = [(0.56, 0.66, 1.0), (0.91, 0.94, 1.0), (0.45, 0.58, 1.0)]
        base_a = 0.18
    else:
        cols = [(1.0, 0.95, 0.78), (1.0, 0.54, 0.23), (0.4, 0.4, 1.0)]
        base_a = 0.22 if low else 0.30
    for k in range(steps):
        t = (k + 0.5) / steps
        cx = x0 + ux * plen * t
        cy = y0 + uy * plen * t
        # Radius narrows slightly then widens (diamonds then tail).
        rr = r0 * (1.45 - 0.55 * t + (0.3 if afterburn and k < 3 else 0.0)) * (1.25 if k == 0 else 1.0)
        if k < 2:
            c = cols[0]
        elif k < steps - 1:
            c = cols[1]
        else:
            c = cols[2]
        a = base_a * (1.0 - 0.45 * t) * (1.0 + 0.12 * math.sin(flicker_seed + k * 1.7))
        R.glow(cx, cy, max(1.4, rr * 1.25), max(1.8, rr * 1.9 + plen * 0.05), c, a)
    # Diamond bright cores.
    if not low and not vac:
        n_d = 5
        for k in range(n_d):
            t = (k + 0.8) / (n_d + 1.0)
            cx, cy = x0 + ux * plen * t, y0 + uy * plen * t
            R.glow(cx, cy, max(1.0, r0 * (0.8 - 0.08 * k)), max(1.2, r0 * 0.9), (1.0, 0.98, 0.9), 0.28)
    elif low and not vac:
        R.glow(x0 + ux * plen * 0.25, y0 + uy * plen * 0.25, r0 * 1.2, r0 * 1.4, (1.0, 0.95, 0.8), 0.32)
    # Nozzle hot spot.
    R.glow(x0, y0, r0 * 1.1, r0 * 1.1, (1.0, 0.9, 0.7) if not vac else (0.75, 0.85, 1.0), 0.55)


def clamp(v, a, b):
    return max(a, min(b, v))


def plumes_all(R, base, scale=1.0, length=26.0, low=False, vac=False, show=33, engine_ring_filter=None, afterburn=False, throttle=1.0):
    bx, by, bz = base
    for i, (tx, tz, ring) in enumerate(raptor_positions()):
        if i >= show:
            continue
        if engine_ring_filter is not None and ring not in engine_ring_filter:
            continue
        draw_plume(R, np.array([bx + tx * scale, by, bz + tz * scale]), length * scale, 0.66, scale, low=low, vac=vac,
                   throttle=throttle, afterburn=afterburn and not low, flicker_seed=i * 1.31)


def flame_fan(R, cx, cy, width, height, color=(0.95, 0.82, 0.6), strength=0.6, n=7):
    for i in range(n):
        t = (i + 0.5) / n
        x = cx + (t - 0.5) * width * 1.6
        R.glow(x, cy, width * 0.22, height * (0.65 + 0.35 * math.sin(i * 2.1 + 0.5) ** 2), color, strength * (0.75 + 0.25 * math.cos((t - 0.5) * 3.0)))


def add_puffs(R, cx, cy, rx, ry, count, seed, color=(0.85, 0.9, 0.97), strength=0.45, size=16.0, alpha_add=True):
    rng = np.random.default_rng(seed)
    for i in range(count):
        ang = rng.uniform(0, 2 * PI)
        rad = math.sqrt(rng.uniform(0.15, 1.0))
        x = cx + math.cos(ang) * rx * rad
        y = cy + math.sin(ang) * ry * rad
        s = size * rng.uniform(0.45, 1.35)
        R.glow(x, y, s, s * 0.8, color, strength * rng.uniform(0.55, 1.0), add=alpha_add)


def project_point(R, p):
    q = R.project(np.array([p], dtype=np.float64))[0]
    return q[0], q[1], q[2]


def launch_tower(R, base, h=84.0, scale=1.0, sunrise=True):
    x, y, z = base
    col = np.array([0.28, 0.31, 0.35])
    R.box((x, y + h * 0.5 * scale, z), (2.2 * scale, h * scale, 2.2 * scale), col, rough=0.45)
    for k in range(5):
        yy = y + (8 + k * 16) * scale
        R.box((x + 2.2 * scale, yy, z), (5.5 * scale, 0.55 * scale, 1.3 * scale), col * 0.9, rough=0.5)
    # Tower beacon.
    R.glow(*project_point(R, (x, y + h * scale, z))[:2], 6.0, 6.0, (1.0, 0.35, 0.18), 0.9)


def water_tower(R, base, h=34.0, scale=1.0):
    x, y, z = base
    R.cylinder((x, y, z), 1.1 * scale, 1.1 * scale, 0.0, h * 0.72 * scale, n=10, base=np.array([0.3, 0.33, 0.36]))
    R.cylinder((x, y, z), 4.6 * scale, 4.2 * scale, h * 0.66 * scale, h * 0.94 * scale, n=20, base=np.array([0.72, 0.76, 0.8]), rough=0.6)
    R.cylinder((x, y, z), 0.01, 4.3 * scale, h * 0.94 * scale, h * scale, n=20, base=np.array([0.66, 0.7, 0.74]), rough=0.6)


def launch_pad(R, base, scale=1.0):
    x, y, z = base
    R.cylinder((x, y - 1.0 * scale, z), 14.0 * scale, 13.0 * scale, 0.0, 1.2 * scale, n=28, base=np.array([0.26, 0.27, 0.3]), rough=0.6)
    R.box((x, y + 0.2 * scale, z), (16.0 * scale, 0.6 * scale, 11.0 * scale), np.array([0.3, 0.31, 0.33]), rough=0.6)
    for k in range(4):
        R.box((x + (-5.4 + k * 3.6) * scale, y + 1.0 * scale, z), (1.0 * scale, 1.4 * scale, 1.0 * scale), np.array([0.18, 0.19, 0.2]), rough=0.5)


# ------------------------------------------------------------------- scenes
def scene_pad_underside():
    R = Renderer()
    gradient(R, (0.015, 0.02, 0.035), (0.035, 0.045, 0.07))
    # Warm pad fog glow from below.
    R.glow(640, 690, 560, 130, (0.42, 0.28, 0.16), 0.55)
    # Earth horizon arc in the far background.
    earth_limb(R, 600, 1600, 1160, alt_km=100, stars=True, sea=(0.03, 0.08, 0.14))
    R.camera(eye=(0.0, -25.0, 23.0), target=(0.0, 2.0, 0.0), up=(0.0, 0.0, 1.0), fov=50.0)

    bx, by, bz = 0.0, 0.0, 0.0
    # Black skirt / lower hull.
    R.cylinder((bx, by, bz), 4.5, 4.5, 2.0, 9.0, n=32, base=SKIRT, rough=0.5)
    R.cylinder((bx, by, bz), 4.5, 4.5, 4.75, 8.0, n=32, base=HULL, rough=0.26)

    # Thrust cone 4.5 -> 2.2 m, tiled dome 10 plates.
    R.cylinder((bx, by, bz), 2.2, 4.5, -1.25, 2.0, n=32, base=np.array([0.14, 0.15, 0.17]), rough=0.55, caps=False)
    nplates = 10
    for i in range(nplates):
        a0 = 2 * PI * i / nplates
        a1 = 2 * PI * (i + 1) / nplates
        c0, s0, c1, s1 = math.cos(a0), math.sin(a0), math.cos(a1), math.sin(a1)
        p0 = np.array([2.25 * c0, -1.2, 2.25 * s0]); p1 = np.array([2.25 * c1, -1.2, 2.25 * s1])
        p2 = np.array([4.35 * c1, 1.85, 4.35 * s1]); p3 = np.array([4.35 * c0, 1.85, 4.35 * s0])
        R.quad(p0, p1, p2, p3, np.array([0.22, 0.2, 0.18]) * (0.75 if i % 2 else 1.0), rough=0.72)
    # 3 conduit tori + 24 clamps.
    for yy, rr in ((3.3, 5.02), (4.1, 5.08), (4.95, 5.14)):
        R.lathe((bx, by, bz), [(rr - 0.09, yy - 0.09), (rr + 0.09, yy - 0.09), (rr + 0.09, yy + 0.09), (rr - 0.09, yy + 0.09),
                               (rr - 0.09, yy - 0.09)], n=32, base=np.array([0.52, 0.46, 0.36]), rough=0.35)
    for i in range(24):
        a = 2 * PI * i / 24
        R.box((5.12 * math.cos(a), 4.15, 5.12 * math.sin(a)), (0.36, 1.05, 0.36), np.array([0.34, 0.36, 0.39]), rot_y=-a, rough=0.4)
    # 13 TVC struts from skirt to inner dome ring.
    for i in range(13):
        a = 2 * PI * i / 13 + 0.11
        top = np.array([4.2 * math.cos(a), 2.0, 4.2 * math.sin(a)])
        bot = np.array([2.1 * math.cos(a + 0.35), -0.6, 2.1 * math.sin(a + 0.35)])
        R.line(top, bot, (0.62, 0.55, 0.44), 2, 0.95, add=False)
    # Chines at 5.85m (reach 5.85m).
    for k in range(4):
        ang = k * PI * 0.5 + 0.35
        px, pz = math.cos(ang), math.sin(ang)
        R.box((px * 5.25, 5.85, pz * 5.25), (2.1, 0.7, 0.34), HULL * 0.62, rot_y=-ang + PI * 0.5, rough=0.3)
    # 4 grid fins above (only edges visible from below).
    for k in range(4):
        ang = k * PI * 0.5 + 0.2
        px, pz = math.cos(ang), math.sin(ang)
        R.box((px * 5.85, 7.5, pz * 5.85), (0.32, 2.6, 3.2), np.array([0.16, 0.18, 0.2]), rot_y=-ang + PI * 0.5, rough=0.4)
    # 33 Raptor bells (3-10-20); outer 20 + inner 10 + centre 3.
    pts = raptor_positions()
    for i, (tx, tz, ring) in enumerate(pts):
        hot = 0.35 if ring == 0 else (0.18 if ring == 1 else 0.0)
        draw_bell(R, (tx, 0.0, tz), r_exit=0.66, height=3.1, seg=16 if ring < 2 else 12, body_color=BELL, hot=hot, low=False)
    # Warm rim light from pad floodlights.
    R.glow(310, 480, 130, 95, (1.0, 0.55, 0.25), 0.35)
    R.glow(960, 420, 120, 90, (0.4, 0.6, 1.0), 0.2)
    # Labels.
    R.text("PAD UNDERSIDE - 33 RAPTOR 2 SL BELLS", 24, 24, 3)
    R.text("3-10-20 RINGS: CENTRE 3 r1.1m - INNER 10 r2.5m - OUTER 20 r4.4m", 24, 60, 2, (0.8, 0.9, 1.0))
    R.text("EXIT 1.33m (r 0.66) - REACH 5.05m (0.55m PAST HULL) - 8cm GAP - TOP 2.91m", 24, 88, 2, (0.8, 0.9, 1.0))
    R.text("THRUST CONE 4.5->2.2m - TILED DOME 10 PLATES - 13 TVC STRUTS", 24, 656, 2, (1.0, 0.9, 0.7))
    R.text("3 CONDUIT TORI + 24 CLAMPS - CHINES 5.85m - BLACK SKIRT 2.75m", 24, 684, 2, (1.0, 0.9, 0.7))
    R.text("HULL #B9BCC0 - METALLIC 1.0 - ROUGHNESS 0.22-0.35", 1256, 628, 2, (0.78, 0.84, 0.9), align="right")
    return R


def scene_stack_on_pad():
    R = Renderer()
    # Sunrise sky + sea horizon.
    gradient(R, (0.09, 0.16, 0.3), (0.95, 0.55, 0.3), horizon=520)
    R.glow(1050, 500, 240, 150, (1.0, 0.65, 0.3), 0.55)
    R.glow(1050, 500, 60, 55, (1.0, 0.92, 0.75), 0.9)
    # Sea gradient below horizon.
    y = np.linspace(0, 1, R.h, dtype=np.float32)[:, None]
    sea = np.array([0.05, 0.11, 0.16], dtype=np.float32) * (1.0 - 0.35 * y[..., None])
    R.img[520:] = sea[520:]
    for i in range(60):
        yy = 524 + i * 3
        R.glow(1040 - i * 8, yy, 90 + i * 4, 3, (1.0, 0.55, 0.3), 0.18 * (1 - i / 70.0))
    # Earth limb/clouds shallow.
    for k in range(12):
        R.glow(120 + k * 110, 520 - 4 * math.sin(k * 1.7), 130, 23, (0.95, 0.78, 0.7), 0.12, add=False)
    R.camera(eye=(-72.0, 42.0, 168.0), target=(0.0, 62.0, 0.0), up=(0.0, 1.0, 0.0), fov=44.0)
    launch_pad(R, (0, 0, 0), scale=1.0)
    R.glow(600, 560, 230, 60, (0.95, 0.72, 0.45), 0.34)
    # Deluge mist + LOX streams.
    add_puffs(R, 610, 535, 170, 35, 26, seed=4, color=(0.88, 0.93, 0.98), strength=0.22, size=34)
    for k in range(3):
        R.screen_line((470 + k * 25, 500), (590 + k * 12, 545), (0.85, 0.93, 1.0), 2, 0.35, add=True)
    # Water tower, tower, rocket.
    water_tower(R, (62, 0, -18), h=42.0, scale=1.0)
    launch_tower(R, (-27, 0, 0), h=88.0, scale=1.0)
    draw_rocket_stack(R, (0.0, 5.0, 0.0), scale=1.0, seg=32, hex_tiles=True)
    # Steam at base of tower.
    add_puffs(R, 545, 505, 60, 18, 12, seed=9, color=(0.9, 0.94, 0.98), strength=0.22, size=26)
    R.text("STACK ON PAD - R5b CATALOG GEOMETRY", 24, 24, 3)
    R.text("BOOSTER 70m + SHIP 50m = 120m STACK - HULL #B9BCC0 - BLACK SKIRT 2.75m", 24, 60, 2, (0.87, 0.93, 1.0))
    R.text("GRID FINS V2 = 4 (4.2m REACH) - FLAPS 2 FWD + 2 AFT (~17m TIP TO TIP)", 24, 88, 2, (0.87, 0.93, 1.0))
    R.text("HEX TILES 0.25m - 105/128 DEG - CHINES 5.85m - DELUGE + LOX MIST", 24, 660, 2, (1.0, 0.92, 0.76))
    R.text("LOW/BALANCED/HIGH - MOBILE METAL ON IPHONE 17 + MAC", 1256, 632, 2, (0.9, 0.95, 1.0), align="right")
    return R


def scene_liftoff_plumes():
    R = Renderer()
    gradient(R, (0.05, 0.1, 0.2), (0.55, 0.4, 0.32), horizon=560)
    starfield(R, seed=5, count=160, bright=0.5, max_y=210)
    R.glow(980, 540, 250, 130, (1.0, 0.55, 0.28), 0.45)
    # Sea/land below horizon.
    R.img[560:] *= 0.55
    R.img[560:, :, 0] += 0.12
    R.img[560:, :, 1] += 0.06
    R.camera(eye=(-74.0, 46.0, 170.0), target=(0.0, 78.0, 0.0), up=(0.0, 1.0, 0.0), fov=46.0)
    launch_pad(R, (0, 0, 0), scale=1.0)
    # Ground fan and dust.
    R.glow(610, 590, 470, 55, (1.0, 0.72, 0.38), 0.24)
    flame_fan(R, 610, 600, 210, 65, color=(1.0, 0.82, 0.55), strength=0.24, n=9)
    add_puffs(R, 600, 580, 330, 36, 34, seed=13, color=(0.82, 0.72, 0.58), strength=0.12, size=38)
    add_puffs(R, 600, 565, 140, 28, 22, seed=15, color=(0.92, 0.94, 0.97), strength=0.11, size=32)
    base = (0.0, 20.0, 0.0)
    draw_rocket_stack(R, base, scale=1.0, seg=32, hex_tiles=True)
    # 33 per-engine overlapping plumes + afterburn + cluster plume.
    plumes_all(R, base, scale=1.0, length=30.0, low=False, afterburn=True, throttle=1.0)
    # Cluster plume below nozzles: starts 3 m below, r 4.9, length 40 m, alpha 0.45.
    bx, by, bz = base
    cx, cy, cz = project_point(R, (bx, by - 3.0, bz))
    for k in range(12):
        t = (k + 0.5) / 12.0
        yy = by - 4.0 - t * 44.0
        qx, qy, _ = project_point(R, (bx, yy, bz))
        rad = (70.0 + 150.0 * t) * (R.focal / 155.0)
        c = (1.0, 0.84 - 0.4 * t, 0.55 - 0.15 * t) if t < 0.5 else (0.55, 0.46, 1.0)
        R.glow(qx, qy, rad * 0.52, rad * 0.85, c, 0.065)
    # Bright overlap core near exits.
    R.glow(cx, cy + 20, 160, 60, (1.0, 0.94, 0.76), 0.16)
    R.glow(cx, cy + 45, 110, 50, (1.0, 0.62, 0.28), 0.10)
    # Pad light + heat shimmer.
    R.glow(600, 585, 380, 65, (1.0, 0.55, 0.25), 0.16)
    R.text("LIFTOFF - PER-ENGINE OVERLAPPING PLUMES", 24, 24, 3)
    R.text("33 EXITS x r 0.66m - CORE 25x25 HIGH / 8 LOW - ADDITIVE, DEPTH-TESTED, NO DEPTH WRITE", 24, 60, 2, (1.0, 0.9, 0.76))
    R.text("CORE #FFF2C8 -> #FF8A3A -> #7A6CFF/#4F7DFF - AFTERBURN 1.4x SL - 5 DIAMONDS", 24, 88, 2, (1.0, 0.9, 0.76))
    R.text("CLUSTER STARTS 3m BELOW - r 4.9m - LENGTH 25-60m - ALPHA 0.45 - FADES ABOVE 20km", 24, 656, 2, (0.86, 0.92, 1.0))
    R.text("BELOW 30m: FLATTEN x0.35 + GROUND FAN - DUST g=clamp(1-alt/40,0,1)*THROTTLE", 24, 684, 2, (0.86, 0.92, 1.0))
    return R


def scene_maxq_collar():
    R = Renderer()
    gradient(R, (0.035, 0.11, 0.26), (0.28, 0.5, 0.76))
    # Thin cirrus/cloud hints.
    for k in range(10):
        R.glow(120 + k * 140, 140 + 30 * math.sin(k * 1.4), 170, 16, (0.85, 0.92, 1.0), 0.12, add=False)
    R.camera(eye=(-39.0, 100.0, 62.0), target=(0.0, 100.0, 0.0), up=(0.0, 1.0, 0.0), fov=44.0)
    # Show upper ship on stack (base at 70 m -> nose at 120 m).
    draw_rocket_stack(R, (0.0, 0.0, 0.0), scale=1.0, seg=32, hex_tiles=True, booster_only=False)
    # Shoulder at y=100 m (ship tank top / nose base): collar 2.5 m cone r 4.5 -> 5.0, opacity 0.85, chord 1-3 m.
    a0 = np.linspace(0, 2 * PI, 40 + 1)
    # Layered translucent cone shell + swirling rim.
    for k in range(3):
        rr = 4.55 + 0.16 * k
        y0, y1 = 99.0 + 0.25 * k, 101.6 + 0.18 * k
        R.lathe((0.0, 0.0, 0.0), [(rr, y0), (rr + 0.15, y1)], n=40, base=np.array([0.82, 0.9, 1.0]), rough=0.1,
                mode="add", alpha=0.12 + 0.03 * k)
        # Chord / vapour streaks.
        for j in range(14):
            ang = 2 * PI * j / 14 + k * 0.22
            p0 = np.array([rr * math.cos(ang), y0, rr * math.sin(ang)])
            p1 = np.array([(rr + 0.55) * math.cos(ang + 0.25), y1 + 0.6, (rr + 0.55) * math.sin(ang + 0.25)])
            R.line(p0, p1, (0.88, 0.94, 1.0), 1, 0.25, add=True)
    # Bright vapor ring at shoulder.
    for j in range(36):
        ang = 2 * PI * j / 36
        x, yy, z = 5.02 * math.cos(ang), 100.4, 5.02 * math.sin(ang)
        qx, qy, qz = project_point(R, (x, yy, z))
        if qz > 0.2:
            R.glow(qx, qy, 10, 7, (0.9, 0.96, 1.0), 0.14)
    # 24 puffs around nose shoulder.
    qx, qy, qz = project_point(R, (0.0, 100.6, 0.0))
    add_puffs(R, qx, qy, 135, 46, 24, seed=24, color=(0.88, 0.94, 1.0), strength=0.32, size=24)
    add_puffs(R, qx - 40, qy - 25, 160, 28, 10, seed=25, color=(0.9, 0.95, 1.0), strength=0.2, size=18)
    # Camera shake streaks.
    rng = np.random.default_rng(31)
    for i in range(16):
        x = rng.uniform(80, 1180); y = rng.uniform(120, 620)
        ln = rng.uniform(8, 24)
        R.screen_line((x - ln, y + ln * 0.35), (x + ln, y - ln * 0.35), (0.85, 0.92, 1.0), 1, 0.18, add=True)
    R.text("MAX-Q - VAPOUR COLLAR AT NOSE SHOULDER", 24, 24, 3)
    R.text("T+58-72s - 10-14km - MACH 1.0-1.5 - COLLAR 2.5m CONE r 4.5->5.0m", 24, 60, 2, (0.9, 0.95, 1.0))
    R.text("OPACITY 0.85 - CHORD 1-3m - WINDOW T+50-75s - 0.3s IN / 0.6s OUT", 24, 88, 2, (0.9, 0.95, 1.0))
    R.text("24 PUFFS HIGH / 8 BALANCED / NONE LOW - TRAUMA +0.30 - RUMBLE 40-90Hz", 24, 658, 2, (1.0, 0.92, 0.76))
    R.text("SHAKE TRAUMA^2 DECAY 1.2/s - 12-25Hz +-0.06m - 0.15-0.4 DEG", 24, 686, 2, (1.0, 0.92, 0.76))
    return R


def scene_staging_separation():
    R = Renderer()
    gradient(R, (0.012, 0.03, 0.085), (0.12, 0.28, 0.52))
    starfield(R, seed=41, count=300, bright=0.7, max_y=440)
    # Earth limb far below.
    earth_limb(R, 560, 1550, 1120, alt_km=200, stars=False, sea=(0.02, 0.07, 0.16))
    R.camera(eye=(-66.0, 78.0, 150.0), target=(0.0, 78.0, 0.0), up=(0.0, 1.0, 0.0), fov=46.0)
    # Booster below (base y=15, top y=85).
    bbase = (0.0, 15.0, 0.0)
    R.cylinder((0, 15, 0), 4.5, 4.5, 2.0, 68.0, n=32, base=HULL, rough=0.26)
    R.cylinder((0, 15, 0), 4.5, 4.5, 2.0, 4.75, n=32, base=SKIRT, rough=0.5)
    # Booster grid fins.
    for k in range(4):
        ang = k * PI * 0.5
        R.box((math.cos(ang) * 5.85, 79.0, math.sin(ang) * 5.85), (0.34, 3.0, 3.3), np.array([0.18, 0.2, 0.22]), rot_y=-ang + PI * 0.5, rough=0.4)
    # Booster top / interstage truss ring.
    R.cylinder((0, 15, 0), 4.55, 4.55, 68.0, 70.0, n=32, base=np.array([0.15, 0.16, 0.19]), rough=0.4)
    for k in range(12):
        ang = 2 * PI * k / 12
        R.box((math.cos(ang) * 4.62, 84.8, math.sin(ang) * 4.62), (0.34, 1.7, 0.4), np.array([0.32, 0.34, 0.37]), rot_y=-ang, rough=0.38)
    # Booster 3 engine start after MECO? Show 3 centre flames briefly / hot interstage.
    R.glow(*project_point(R, (0, 84.0, 0))[:2], 110, 32, (1.0, 0.55, 0.28), 0.35)
    # Ship above, gap ~9 m (base y=94, top y=144).
    sbase = (0.0, 94.0, 0.0)
    # Ship 3+3 engine cluster (1 SL + 2 RVac? vector_3 layout: 3 SL centre + 3 RVac ring).
    ship_pts = [(0.0, 0.0, "sl"), (1.15, 0.0, "sl"), (-0.58, 0.99, "sl"),
                (2.2, 0.0, "vac"), (-1.1, 1.9, "vac"), (-1.1, -1.9, "vac")]
    R.cylinder((0, 94, 0), 4.5, 4.5, 0.0, 30.0, n=32, base=HULL, rough=0.24)
    # hot-stage ring / truss on ship base.
    R.lathe((0, 94, 0), [(5.1, -1.2), (4.5, 0.0), (5.0, 1.0), (4.5, 1.6)], n=32, base=np.array([0.2, 0.21, 0.24]), rough=0.42)
    # Ship nose + flaps + tiles.
    nose = [(4.5, 30.0), (4.4, 32.0), (4.05, 35.0), (3.4, 38.5), (2.5, 42.0), (1.45, 45.0), (0.55, 48.0), (0.25, 50.0)]
    R.lathe((0, 94, 0), nose, n=32, base=HULL, rough=0.25)
    for side in (-1.0, 1.0):
        R.box((side * 6.55, 94 + 30.5, 0), (4.1, 6.2, 0.42), FLAP, rot_z=side * math.radians(16.0), rough=0.42)
        R.box((side * 6.7, 94 + 5.2, 0), (4.0, 5.6, 0.46), FLAP, rot_z=side * math.radians(-8.0), rough=0.42)
    # Ship ignites 300 ms after separation: 3+3 plumes.
    for (sx, sz, typ) in ship_pts:
        R.lathe((sx, 94.0, sz), [(0.66 if typ == "sl" else 1.15, 0.0), (0.42, 1.5), (0.44, 2.7)], n=12,
                base=BELL, rough=0.3)
        draw_plume(R, np.array([sx, 94.0, sz]), 22.0, 0.66 if typ == "sl" else 1.15, 1.0, vac=(typ == "vac"), afterburn=True, throttle=1.0)
    R.glow(*project_point(R, (0, 80.0, 0))[:2], 170, 60, (1.0, 0.8, 0.55), 0.35)
    # Separation vent / gas puffs between stages.
    qx, qy, qz = project_point(R, (0.0, 89.5, 0.0))
    add_puffs(R, qx, qy, 150, 30, 26, seed=52, color=(0.85, 0.92, 1.0), strength=0.35, size=22)
    for k in range(10):
        ang = k * 2.1
        p0 = np.array([4.7 * math.cos(ang), 86.5, 4.7 * math.sin(ang)])
        p1 = np.array([6.8 * math.cos(ang + 0.5), 88.0 + 3.5 * math.sin(k * 1.3), 6.8 * math.sin(ang + 0.5)])
        R.line(p0, p1, (0.9, 0.95, 1.0), 2, 0.28, add=True)
    # QA seam annotation line.
    q0 = project_point(R, (4.7, 85.0, 0.0)); q1 = project_point(R, (4.7, 94.0, 0.0))
    R.screen_line((q0[0] + 14, q0[1]), (q1[0] + 14, q1[1]), (1.0, 0.9, 0.4), 2, 0.8, add=False)
    R.text("QA M4 SEAM = BOOSTER HEIGHT", 900, 330, 2, (1.0, 0.9, 0.4), align="left")
    R.text("HOT-STAGE SEPARATION - 16km / 900 m/s", 24, 24, 3)
    R.text("MECO -> RING/TRUSS VENT PUFFS -> SHIP IGNITION 300 ms AFTER SEPARATION", 24, 60, 2, (0.88, 0.94, 1.0))
    R.text("BOOSTER 3-10-20 CLUSTER - SHIP 3 SL + 3 RVAC - QA SEAM ALIGNED TO BOOSTER GEOMETRY", 24, 658, 2, (1.0, 0.92, 0.76))
    return R


def scene_booster_entry_burn():
    R = Renderer()
    gradient(R, (0.01, 0.02, 0.055), (0.09, 0.22, 0.46))
    starfield(R, seed=61, count=360, bright=0.8, max_y=470)
    earth_limb(R, 610, 1650, 1180, alt_km=200, stars=False, sea=(0.02, 0.07, 0.15))
    R.camera(eye=(-55.0, 38.0, 125.0), target=(0.0, 38.0, 0.0), up=(0.0, 1.0, 0.0), fov=47.0)
    base = (0.0, 8.0, 0.0)
    # Booster hull tilted slightly (entry burn engines leading down toward Earth).
    R.cylinder((0, 8, 0), 4.5, 4.5, 4.75, 68.0, n=32, base=HULL * 0.88, rough=0.3)
    R.cylinder((0, 8, 0), 4.5, 4.5, 2.0, 4.75, n=32, base=SKIRT, rough=0.5)
    # Soot streaks.
    for k in range(7):
        ang = k * 0.9
        R.line((4.53 * math.cos(ang), 16.0, 4.53 * math.sin(ang)), (4.53 * math.cos(ang), 44.0, 4.53 * math.sin(ang)), (0.16, 0.17, 0.19), 2, 0.35, add=False)
    # Grid fins glowing from reentry heating.
    for k in range(4):
        ang = k * PI * 0.5
        R.box((math.cos(ang) * 5.85, 72.0, math.sin(ang) * 5.85), (0.34, 3.0, 3.3), np.array([0.32, 0.2, 0.12]),
              rot_y=-ang + PI * 0.5, rough=0.42, emission=1.1)
        R.glow(*project_point(R, (math.cos(ang) * 6.0, 72.0, math.sin(ang) * 6.0))[:2], 24, 28, (1.0, 0.42, 0.15), 0.5)
        for j in range(4):
            off = (-1.05 + j * 0.7)
            ca, sa = math.cos(ang + PI * 0.5), math.sin(ang + PI * 0.5)
            c = np.array([math.cos(ang) * 5.95 + ca * off, 72.0, math.sin(ang) * 5.95 + sa * off])
            R.line(c - np.array([0, 1.35, 0]), c + np.array([0, 1.35, 0]), (0.4, 0.42, 0.44), 1, 0.35, add=False)
    R.cylinder((0, 8, 0), 4.55, 4.55, 68.0, 70.0, n=32, base=np.array([0.14, 0.15, 0.18]), rough=0.45)
    # 33 bells (unlit outer 30).
    draw_engine_cluster(R, base, 1.0, seg=12, bell_hot=0.15)
    # Entry burn: ONLY 3 centre engines (ring 0).
    plumes_all(R, base, scale=1.0, length=28.0, low=False, afterburn=True, engine_ring_filter={0}, throttle=0.9)
    # Entry plasma rim / compression glow below booster.
    R.glow(*project_point(R, (0, 7.0, 0))[:2], 175, 62, (1.0, 0.42, 0.18), 0.55)
    R.glow(*project_point(R, (0, 5.5, 0))[:2], 110, 40, (1.0, 0.75, 0.45), 0.45)
    add_puffs(R, *project_point(R, (0, 8.5, 0))[:2], 150, 32, 14, seed=63, color=(0.95, 0.55, 0.3), strength=0.22, size=18)
    R.text("BOOSTER ENTRY BURN - 3 CENTRE ENGINES ONLY", 24, 24, 3)
    R.text("35-50km - MACH 3-5 - 10-15s - OUTER RINGS DARK - GLOWING GRID FINS", 24, 60, 2, (1.0, 0.9, 0.76))
    R.text("LANDING BURN T+6:27 ~26s: 13 -> 5 -> 3 ENGINES", 24, 658, 2, (0.86, 0.92, 1.0))
    R.text("HEAT = CLAMP((RHO*v^2)/(RHO_REF*v_REF^2),0,1) - RHO_REF 55km - v_REF 7.5km/s", 24, 686, 2, (0.86, 0.92, 1.0))
    return R


def draw_ship_oriented(R, origin, scale=1.0, tilt_deg=68.0, plasma=1.0, seg=28, low=False, with_trail=True, with_flaps=True, compress=0.0):
    th = math.radians(tilt_deg)
    c, s = math.cos(th), math.sin(th)

    def tr(p):
        x, y, z = np.asarray(p, dtype=float) * scale
        return np.array([origin[0] + x * c - y * s, origin[1] + x * s + y * c, origin[2] + z])

    def quad4(a, b, cc, d, col, **kw):
        R.quad(tr(a), tr(b), tr(cc), tr(d), col, **kw)

    # Hull.
    def cyl_prof(prof, col, rough=0.28, emission=0.0, mode="opaque", alpha=1.0, n=seg):
        angs = np.linspace(0, 2 * PI, n + 1)
        for i in range(n):
            t0, t1 = angs[i], angs[i + 1]
            for j in range(len(prof) - 1):
                r0, y0 = prof[j]; r1, y1 = prof[j + 1]
                quad4((r0 * math.cos(t0), y0, r0 * math.sin(t0)), (r0 * math.cos(t1), y0, r0 * math.sin(t1)),
                      (r1 * math.cos(t1), y1, r1 * math.sin(t1)), (r1 * math.cos(t0), y1, r1 * math.sin(t0)), col, rough=rough, emission=emission, mode=mode, alpha=alpha)

    # Ship engine / base 0..2 m (hidden under skirt), tank 2..30, nose 30..48.
    cyl_prof([(4.5, 2.0), (4.5, 30.0)], HULL * 0.94, rough=0.27)
    cyl_prof([(4.5, 30.0), (4.4, 32.0), (4.05, 35.0), (3.4, 38.5), (2.5, 42.0), (1.45, 45.0), (0.55, 47.5)], HULL * 0.95, rough=0.27)
    # Heat-shield tiles on belly (-z side in local; camera looks at +z so put belly on camera side +z for visibility).
    if not low:
        for j in range(12):
            yy = 2.5 + j * 2.25
            xoff = (-1.5 + (j % 2) * 0.7) * 1.2
            basec = TILE * (0.9 + 0.25 * ((j * 5) % 3) / 2.0) + ORANGE * (plasma * 0.55)
            quad4((xoff - 1.0, yy, 4.45), (xoff + 1.0, yy, 4.45), (xoff + 1.0, yy + 1.55, 4.45), (xoff - 1.0, yy + 1.55, 4.45),
                  basec, rough=0.72, emission=plasma * 1.5)
        for j in range(5):
            yy = 31.0 + j * 2.2
            w = 2.8 - j * 0.42
            quad4((-w, yy, 4.42 - j * 0.35), (w, yy, 4.42 - j * 0.35), (w * 0.9, yy + 1.8, 4.42 - (j + 1) * 0.35), (-w * 0.9, yy + 1.8, 4.42 - (j + 1) * 0.35),
                  TILE + ORANGE * plasma * 0.7, rough=0.7, emission=plasma * 1.8)
    else:
        quad4((-2.8, 5.0, 4.48), (2.8, 5.0, 4.48), (2.6, 28.0, 4.48), (-2.6, 28.0, 4.48), TILE + ORANGE * plasma * 0.35, rough=0.8, mode="opaque")
    # Aft and forward flaps, glowing leading edges.
    if with_flaps:
        for side in (-1.0, 1.0):
            # Aft flap near y=5, forward flap near y=30.
            for (yy, ln, tilt) in ((5.0, 5.4, math.radians(-8.0) * side), (31.0, 5.8, math.radians(15.0) * side)):
                hw = 2.0
                quad4((side * 4.4, yy, 0.0), (side * 8.5, yy + ln * 0.15, 0.0),
                      (side * 8.4, yy + ln, 0.0), (side * 4.4, yy + ln * 0.82, 0.0), FLAP + ORANGE * (plasma * 0.55), rough=0.42, emission=plasma * 1.2)
                # Leading edge glow strip.
                q0 = tr((side * 4.42, yy, 0.3)); q1 = tr((side * 8.48, yy + ln * 0.14, 0.3)); q2 = tr((side * 8.38, yy + ln * 0.35, 0.3)); q3 = tr((side * 4.42, yy + ln * 0.25, 0.3))
                glowc = np.array([1.0, 0.35, 0.1]) * 0.8 + np.array([1.0, 0.94, 0.78]) * 0.45 * plasma
                R.quad(q0, q1, q2, q3, glowc, mode="add", alpha=0.8, shade=False)
                if plasma > 0.05:
                    qx, qy, qz = project_point(R, (q0 + q1 + q2 + q3) * 0.25)
                    R.glow(qx, qy, 26, 20, glowc, 0.55 * plasma)
    # Belly plasma shell: additive arc on camera side + orange/magenta layers.
    if plasma > 0.03:
        angs = np.linspace(math.radians(-60), math.radians(60), 20)
        for layer in range(4):
            rr = 4.72 + layer * 0.24
            alpha = 0.16 * plasma
            col = [ORANGE, np.array([1.0, 0.25, 0.2]), np.array([0.95, 0.25, 0.75]), np.array([0.75, 0.35, 0.95])][layer]
            for j in range(len(angs) - 1):
                a0, a1 = angs[j], angs[j + 1]
                for (y0, y1) in ((3.0, 16.0), (16.0, 30.0), (30.0, 43.0)):
                    p0 = tr((rr * math.cos(a0), y0 + layer * 0.8, rr * math.sin(a0) + 0.2))
                    p1 = tr((rr * math.cos(a1), y0 + layer * 0.8, rr * math.sin(a1) + 0.2))
                    p2 = tr((rr * math.cos(a1), y1, rr * math.sin(a1) + 0.2))
                    p3 = tr((rr * math.cos(a0), y1, rr * math.sin(a0) + 0.2))
                    R.quad(p0, p1, p2, p3, col, mode="add", alpha=alpha, shade=False)
        # Bright bow shock leading edge (lower belly).
        for k in range(9):
            t = k / 8.0
            p = tr((-3.2 + 6.4 * t, 2.0 + 1.8 * math.sin(t * PI), 4.8))
            qx, qy, qz = project_point(R, p)
            R.glow(qx, qy, 46, 30, (1.0, 0.55, 0.28), 0.42 * plasma)
            R.glow(qx - 15, qy + 6, 28, 20, (1.0, 0.3, 0.55), 0.28 * plasma)
            R.glow(qx - 35, qy + 16, 36, 24, (0.62, 0.32, 0.95), 0.18 * plasma)
    if with_trail and plasma > 0.03:
        # Trail behind the ship (along local -Y/backwards; trailing toward upper-right).
        tail0 = tr((0.0, 44.0, 0.0))
        tdir = np.array([math.sin(th), -math.cos(th), 0.0]) * -1.0
        # Actually tail behind direction opposite travel: along +Y local / rear.
        back = tr((0.0, 55.0, 0.0)) - tr((0.0, 40.0, 0.0))
        back = norm(back)
        for k in range(10 if not low else 3):
            t = (k + 0.5) / 10.0
            p = tail0 + back * (10.0 + t * 36.0) * scale
            qx, qy, qz = project_point(R, p)
            if qz > 0.2:
                R.glow(qx, qy, (24 + 48 * t), (16 + 30 * t), (0.62, 0.32, 0.95), (0.16 * plasma * (1.0 - 0.5 * t)))
                R.glow(qx + 8, qy - 6, (16 + 24 * t), (12 + 16 * t), (0.35, 0.5, 1.0), (0.13 * plasma * (1.0 - 0.4 * t)))
    # Dark engine exits at base.
    for i, (tx, tz, typ) in enumerate(((0, 0, 0), (1.25, 0, 0), (-1.25, 0, 0), (0, 1.25, 0), (0, -1.25, 0))):
        pp = tr((tx, -0.4, tz))
        R.sphere(pp, 0.52 * scale, BELL, n=10, m=5, rough=0.4)
    return tr


def scene_ship_belly_plasma():
    R = Renderer()
    gradient(R, (0.008, 0.012, 0.035), (0.03, 0.07, 0.17))
    starfield(R, seed=71, count=700, bright=0.9)
    earth_limb(R, 560, 1520, 1030, alt_km=100, stars=False, sea=(0.02, 0.075, 0.17))
    R.camera(eye=(5.0, 48.0, 98.0), target=(0.0, 50.0, 0.0), up=(0.0, 1.0, 0.0), fov=44.0)
    # Plasma trail first (behind ship).
    tr = draw_ship_oriented(R, (0.0, 48.0, 0.0), scale=1.35, tilt_deg=68.0, plasma=1.0, seg=30, low=False, with_flaps=True)
    # Bow shock streaks ahead/under.
    qx, qy, qz = project_point(R, (0.0, 48.0, 0.0))
    for k in range(10):
        t = (k - 4.5) / 5.0
        R.glow(qx - 170 + t * 220, qy + 85 + t * 24, 80, 28, (1.0, 0.45, 0.3), 0.28)
        R.glow(qx - 220 + t * 200, qy + 105 + t * 26, 90, 34, (0.62, 0.3, 0.95), 0.18)
    # Flap glow hot spots.
    for p in ((-8.2, 35.0, 0.5), (8.2, 35.0, 0.5), (-8.2, 8.0, 0.5), (8.2, 8.0, 0.5), (3.2, 38.0, 4.8), (-3.2, 38.0, 4.8)):
        wp = tr(p)
        q = project_point(R, wp)
        R.glow(q[0], q[1], 20, 16, (1.0, 0.35, 0.12), 0.5)
        R.glow(q[0], q[1], 9, 8, (1.0, 0.94, 0.8), 0.45)
    R.text("SHIP BELLY-FLOP - PLASMA SHELL + FLAP GLOW", 24, 24, 3)
    R.text("T+47:30 - 100km - 7.5-8 km/s - BELLY 60-80 DEG - TILES 1400-1650 C", 24, 60, 2, (1.0, 0.88, 0.76))
    R.text("BELLY RED -> ORANGE -> MAGENTA -> PINK-VIOLET - SHELL 0.4m OFF HULL - ARC 105-128 DEG", 24, 88, 2, (1.0, 0.88, 0.76))
    R.text("FLAP GLOW: DARK RED -> #FF5A1A -> #FFF0C8 - COOL 15-25s - TRAIL 150-300 / 0.8-1.6s", 24, 656, 2, (0.88, 0.94, 1.0))
    R.text("ALPHA = DOT(N, WIND) * HEAT^1.5 - BLEND_ADD - HIGH 150-300 / BALANCED 60 / LOW RIBBON", 24, 684, 2, (0.88, 0.94, 1.0))
    return R


def scene_belly_flop_flip():
    R = Renderer()
    gradient(R, (0.02, 0.06, 0.15), (0.32, 0.48, 0.64), horizon=520)
    # Earth surface ocean + clouds below.
    R.glow(800, 560, 380, 90, (0.55, 0.72, 0.86), 0.35, add=False)
    for k in range(14):
        R.glow(80 + k * 95, 560 + 22 * math.sin(k * 1.3), 130, 15, (0.9, 0.94, 0.98), 0.16, add=False)
    R.camera(eye=(-20.0, 36.0, 120.0), target=(0.0, 34.0, 0.0), up=(0.0, 1.0, 0.0), fov=46.0)
    # Ship tilted 28 deg, flipping upright; plasma fading but tiles hot.
    tr = draw_ship_oriented(R, (0.0, 34.0, 0.0), scale=0.9, tilt_deg=26.0, plasma=0.32, seg=28, low=False, with_trail=False, with_flaps=True)
    # RCS puffs from cold gas during flip.
    qx, qy, qz = project_point(R, (5.4, 52.0, 0.0))
    add_puffs(R, qx, qy, 30, 18, 12, seed=81, color=(0.8, 0.9, 1.0), strength=0.3, size=14)
    add_puffs(R, 740, 250, 40, 22, 8, seed=82, color=(0.8, 0.9, 1.0), strength=0.2, size=12)
    # Tiles glowing.
    for j in range(6):
        yy = 10 + j * 3.5
        p = tr((0.0, yy, 4.6))
        q = project_point(R, p)
        R.glow(q[0], q[1], 26, 16, (1.0, 0.42, 0.16), 0.28)
    R.text("BELLY-FLOP TO FLIP - TILES COOLING 15-25s", 24, 24, 3)
    R.text("FLIP MANEUVER NEAR 5-8km - BELLY HEAT FADES - FLAPS RETURN TO NEUTRAL", 24, 60, 2, (0.92, 0.96, 1.0))
    R.text("LANDING BURN NEXT: ~26s BURN - 13 -> 5 -> 3 ENGINES", 24, 660, 2, (1.0, 0.92, 0.76))
    return R


def draw_legs(R, base, scale=1.0, deploy=1.0, compress=0.0):
    bx, by, bz = base
    # 4 legs at 90 deg, deployed 35 deg, foot radius 7.5 m, leg 5.2 m, pad 1.0 m.
    for i in range(4):
        ang = PI * 0.25 + i * PI * 0.5
        px, pz = math.cos(ang), math.sin(ang)
        # Hinge near z=1.8 m up, tip at z=6.0 m; leg swings from 2 deg stowed to 35 deg deployed (34/36 bounce).
        swing = math.radians(2.0 + (34.0 if deploy >= 0.99 else deploy * 32.0))
        leg_len = 5.2
        hinge = np.array([bx + px * 5.95, by + 1.8 * scale, bz + pz * 5.95])
        foot_r = 7.5 * (0.45 + 0.55 * deploy)
        foot = np.array([bx + px * foot_r, by + (0.75 + 0.12 * deploy - compress) * scale, bz + pz * foot_r])
        # Strut: 0.7 -> 0.35 m thick.
        _leg_segment(R, hinge, foot, 0.42 if deploy > 0.5 else 0.25, scale, np.array([0.42, 0.45, 0.48]))
        # Piston/hinge block.
        R.box((hinge[0], hinge[1], hinge[2]), (0.85 * scale, 0.72 * scale, 0.85 * scale), np.array([0.22, 0.24, 0.27]), rot_y=-ang, rough=0.4)
        # Foot pad 1.0 m.
        if deploy > 0.25:
            R.cylinder((foot[0], foot[1] - 0.12, foot[2]), 0.72 * scale, 0.82 * scale, 0.0, 0.28 * scale, n=14, base=np.array([0.3, 0.32, 0.35]), rough=0.5)
        # 2 latches (small boxes at hinge).
        R.box((hinge[0] + px * 0.3, hinge[1] + 0.45, hinge[2] + pz * 0.3), (0.22 * scale, 0.4 * scale, 0.22 * scale), np.array([0.55, 0.5, 0.36]), rough=0.4)


def _leg_segment(R, a, b, thickness, scale, color):
    # Box beam between two world points.
    a = np.asarray(a, dtype=float); b = np.asarray(b, dtype=float)
    mid = (a + b) * 0.5
    d = b - a
    ln = np.linalg.norm(d)
    if ln < 1e-4:
        return
    R.box((mid[0], mid[1], mid[2]), (thickness * scale, ln, thickness * scale), color, rot_y=math.atan2(d[0], d[2]), rot_x=math.atan2(-d[2], d[1]) if abs(d[1]) > 1e-5 else 0.0, rough=0.4)


def scene_landing_burn_legs():
    R = Renderer()
    gradient(R, (0.02, 0.05, 0.12), (0.16, 0.26, 0.4), horizon=560)
    # Ocean/sea horizon.
    R.img[560:] *= 0.55
    R.glow(620, 555, 340, 45, (0.65, 0.76, 0.9), 0.25)
    R.camera(eye=(-27.0, 16.0, 46.0), target=(0.0, 11.0, 0.0), up=(0.0, 1.0, 0.0), fov=48.0)
    # Platform deck just below the vehicle.
    R.cylinder((0, -2.5, 0), 13.0, 13.0, -1.2, 0.0, n=28, base=np.array([0.18, 0.2, 0.23]), rough=0.6)
    R.box((0, -1.9, 0), (12.0, 0.5, 10.0), np.array([0.24, 0.25, 0.27]), rough=0.55)
    R.glow(620, 560, 200, 30, (1.0, 0.65, 0.32), 0.16)
    base = (0.0, 9.0, 0.0)
    # Booster geometry.
    R.cylinder((0, 9, 0), 4.5, 4.5, 4.75, 68.0, n=32, base=HULL * 0.95, rough=0.27)
    R.cylinder((0, 9, 0), 4.5, 4.5, 2.0, 4.75, n=32, base=SKIRT, rough=0.5)
    for k in range(4):
        ang = k * PI * 0.5
        R.box((math.cos(ang) * 5.85, 73.0, math.sin(ang) * 5.85), (0.34, 3.0, 3.3), np.array([0.18, 0.2, 0.22]), rot_y=-ang + PI * 0.5, rough=0.4)
    R.cylinder((0, 9, 0), 4.55, 4.55, 68.0, 70.0, n=32, base=np.array([0.15, 0.16, 0.19]), rough=0.4)
    draw_engine_cluster(R, base, 1.0, seg=16, bell_hot=0.1)
    # 4 legs deployed 35 deg.
    draw_legs(R, base, 1.0, deploy=1.0)
    for i in range(4):
        ang = PI * 0.25 + i * PI * 0.5
        qp = project_point(R, (7.5 * math.cos(ang), 10.0, 7.5 * math.sin(ang)))
        R.glow(qp[0], qp[1], 14, 8, (1.0, 0.75, 0.42), 0.18)
    # 3 centre landing engines burning.
    plumes_all(R, base, scale=1.0, length=15.0, low=False, afterburn=True, engine_ring_filter={0}, throttle=0.85)
    # Dust under legs (below 40 m).
    qx, qy, qz = project_point(R, (0.0, -1.5, 0.0))
    R.glow(qx, qy, 150, 26, (0.95, 0.8, 0.62), 0.22)
    add_puffs(R, qx, qy, 140, 18, 24, seed=91, color=(0.82, 0.74, 0.62), strength=0.14, size=22)
    # Two warm lights per cluster annotation.
    R.text("LANDING BURN + LEGS DEPLOYED 35 DEG", 24, 24, 3)
    R.text("3 CENTRE ENGINES - LEG 5.2m - FOOT RADIUS 7.5m - PAD 1.0m - 2.8s DEPLOY", 24, 60, 2, (0.9, 0.95, 1.0))
    R.text("TRIGGER BURN START OR ALT <120m - AUTO BELOW 60m - LATCH 0.25s / SWING 2.05s / LOCK 0.5s", 24, 656, 2, (1.0, 0.92, 0.76))
    R.text("DUST g=clamp(1-alt/40,0,1)*THROTTLE - FAN R=30+70g - RING 3+6g - 2 LIGHTS", 24, 684, 2, (1.0, 0.92, 0.76))
    return R


def scene_touchdown_dust():
    R = Renderer()
    gradient(R, (0.025, 0.06, 0.14), (0.14, 0.22, 0.34), horizon=430)
    R.img[430:] *= 0.6
    R.camera(eye=(-27.0, 11.0, 44.0), target=(0.0, 6.0, 0.0), up=(0.0, 1.0, 0.0), fov=48.0)
    # Platform deck (local y=0), booster base at y=0.
    R.cylinder((0, 0, 0), 14.0, 14.0, -1.6, 0.0, n=32, base=np.array([0.2, 0.22, 0.25]), rough=0.62)
    R.box((0, 0.15, 0), (13.0, 0.3, 11.0), np.array([0.26, 0.27, 0.3]), rough=0.6)
    base = (0.0, 0.0, 0.0)
    R.cylinder((0, 0, 0), 4.5, 4.5, 4.75, 68.0, n=32, base=HULL * 0.96, rough=0.3)
    R.cylinder((0, 0, 0), 4.5, 4.5, 2.0, 4.75, n=32, base=SKIRT, rough=0.55)
    for k in range(4):
        ang = k * PI * 0.5
        R.box((math.cos(ang) * 5.85, 64.0, math.sin(ang) * 5.85), (0.34, 3.0, 3.3), np.array([0.18, 0.2, 0.22]), rot_y=-ang + PI * 0.5, rough=0.4)
    R.cylinder((0, 0, 0), 4.55, 4.55, 68.0, 70.0, n=32, base=np.array([0.15, 0.16, 0.19]), rough=0.4)
    draw_engine_cluster(R, base, 1.0, seg=16, bell_hot=0.0)
    # Legs compressed by 8 cm on deck.
    draw_legs(R, base, 1.0, deploy=1.0, compress=0.08)
    # Dust ring/fan + warm ground light 80m energy 3g.
    qx, qy, qz = project_point(R, (0.0, 0.8, 0.0))
    R.glow(qx, qy + 14, 400, 80, (1.0, 0.66, 0.34), 0.20)
    R.glow(qx, qy + 26, 250, 45, (0.95, 0.82, 0.6), 0.17)
    add_puffs(R, qx, qy + 18, 330, 42, 34, seed=101, color=(0.83, 0.74, 0.62), strength=0.14, size=30)
    for k in range(16):
        ang = k * 2 * PI / 16
        R.glow(qx + math.cos(ang) * 250, qy + 24 + math.sin(ang) * 36, 52, 14, (0.96, 0.86, 0.7), 0.08)
    # Foot pads + highlight.
    for i in range(4):
        ang = PI * 0.25 + i * PI * 0.5
        p = project_point(R, (7.5 * math.cos(ang), 0.65, 7.5 * math.sin(ang)))
        R.glow(p[0], p[1], 18, 9, (1.0, 0.75, 0.45), 0.16)
    R.text("TOUCHDOWN - DUST RING + COMPRESSION", 24, 24, 3)
    R.text("LEGS COMPRESS 8cm - TRAUMA +0.4 - DUST g=clamp(1-alt/40,0,1)*THROTTLE", 24, 60, 2, (0.92, 0.96, 1.0))
    R.text("FAN R=30+70g - RING RADIUS 3+6g - RATE 30-60/s HIGH (200-400) / 12/s BALANCED (60) / LOW DECAL", 24, 656, 2, (1.0, 0.92, 0.76))
    R.text("GROUND LIGHT 80m ENERGY 3g - WARM NOZZLE LIGHT + CLUSTER LIGHT", 24, 684, 2, (1.0, 0.92, 0.76))
    return R


def render_low_panel():
    R = Renderer(640, 720)
    gradient(R, (0.04, 0.08, 0.16), (0.08, 0.14, 0.2), horizon=560)
    R.img[560:] *= 0.6
    R.camera(eye=(-46.0, 42.0, 160.0), target=(0.0, 62.0, 0.0), up=(0.0, 1.0, 0.0), fov=50.0)
    # Low: flat hull, low-seg core-only plume, no lights, dust decal.
    R.cylinder((0, 15, 0), 4.5, 4.5, 4.75, 68.0, n=12, base=HULL * 0.86, rough=0.55)
    R.cylinder((0, 15, 0), 4.5, 4.5, 2.0, 4.75, n=12, base=SKIRT, rough=0.6)
    R.cylinder((0, 15, 0), 4.5, 4.5, 68.0, 70.0, n=12, base=np.array([0.16, 0.17, 0.2]), rough=0.5)
    R.cylinder((0, 15, 0), 4.5, 4.5, 70.0, 100.0, n=12, base=HULL * 0.85, rough=0.55)
    R.lathe((0, 15 + 70, 0), [(4.5, 30), (3.8, 34), (2.4, 39), (0.6, 46)], n=12, base=HULL * 0.85, rough=0.55)
    # Low engine bells 12-seg core only.
    draw_engine_cluster(R, (0, 15, 0), 1.0, low=True, seg=12)
    plumes_all(R, (0, 15, 0), scale=1.0, length=14.0, low=True, show=33, throttle=0.8)
    # Flat dust decal on pad.
    R.glow(320, 555, 190, 26, (0.55, 0.46, 0.36), 0.35, add=False)
    # No particles, no lights.
    R.text("LOW", 20, 20, 4, (0.85, 0.9, 1.0))
    R.text("12-SEG - NO LIGHTS - DUST DECAL", 20, 62, 2, (0.82, 0.88, 0.96))
    R.text("CPU <=300 PARTICLES - 1 MULTIMESH DRAW + CLUSTER", 20, 88, 1, (0.78, 0.84, 0.92))
    R.text("CORE ONLY - NO AFTERBURN/DIAMONDS", 20, 660, 1, (0.78, 0.84, 0.92))
    R.text("WEB LOW = GL COMPATIBILITY", 20, 684, 1, (0.78, 0.84, 0.92))
    return R


def render_high_panel():
    R = Renderer(640, 720)
    gradient(R, (0.015, 0.03, 0.075), (0.06, 0.11, 0.2), horizon=560)
    starfield(R, seed=111, count=180, bright=0.55, max_y=300)
    R.img[560:] *= 0.55
    R.camera(eye=(-46.0, 42.0, 160.0), target=(0.0, 62.0, 0.0), up=(0.0, 1.0, 0.0), fov=50.0)
    # High: 24-seg ribbed bells + torus, afterburn, glow, smoke/trail/sparks.
    R.cylinder((0, 15, 0), 4.5, 4.5, 4.75, 68.0, n=28, base=HULL, rough=0.26)
    R.cylinder((0, 15, 0), 4.5, 4.5, 2.0, 4.75, n=28, base=SKIRT, rough=0.5)
    # Hex tiles on belly strip.
    for j in range(11):
        y0 = 73.0 + j * 2.35
        R.box(((-0.4 if j % 2 else 0.35), y0, 4.47), (2.1, 1.25, 0.08), TILE * (0.9 + 0.25 * ((j * 3) % 3) / 2.0), rough=0.72)
    R.cylinder((0, 15, 0), 4.5, 4.5, 68.0, 70.0, n=28, base=np.array([0.15, 0.16, 0.19]), rough=0.4)
    R.cylinder((0, 15, 0), 4.5, 4.5, 70.0, 100.0, n=28, base=HULL, rough=0.24)
    R.lathe((0, 15 + 70, 0), [(4.5, 30), (4.4, 32), (4.05, 35), (3.4, 38.5), (2.5, 42), (1.45, 45), (0.55, 47.5), (0.2, 50)], n=28, base=HULL, rough=0.25)
    for side in (-1.0, 1.0):
        R.box((side * 6.55, 15 + 100.5, 0), (4.1, 6.2, 0.42), FLAP, rot_z=side * math.radians(16), rough=0.42)
        R.box((side * 6.7, 15 + 75.2, 0), (4.0, 5.6, 0.46), FLAP, rot_z=side * math.radians(-8), rough=0.42)
    # 24-seg ribbed bells + torus rings.
    draw_engine_cluster(R, (0, 15, 0), 1.0, low=False, seg=24)
    for k in range(3):
        R.lathe((0, 15, 0), [(5.02 + k * 0.05, 3.3 + k * 0.8 - 0.09), (5.1 + k * 0.05, 3.3 + k * 0.8 + 0.09)], n=32, base=np.array([0.5, 0.44, 0.35]), rough=0.35)
    plumes_all(R, (0, 15, 0), scale=1.0, length=28.0, low=False, afterburn=True, throttle=1.0)
    # Cluster plume + smoke trail + sparks.
    for k in range(8):
        t = (k + 0.5) / 8.0
        qx, qy, _ = project_point(R, (0.0, 11.0 - t * 34.0, 0.0))
        R.glow(qx, qy, 50 + 55 * t, 65 + 70 * t, (0.85, 0.55, 0.7) if k < 4 else (0.48, 0.45, 1.0), 0.08)
    add_puffs(R, 320, 560, 230, 40, 24, seed=113, color=(0.86, 0.78, 0.66), strength=0.12, size=28)
    rng = np.random.default_rng(114)
    for i in range(30):
        x = rng.uniform(180, 470); y = rng.uniform(380, 600)
        R.glow(x, y, 2.2, 2.2, (1.0, 0.75, 0.4), 0.42)
    # Warm cluster lights / bloom.
    R.glow(320, 475, 140, 95, (1.0, 0.72, 0.4), 0.16)
    R.text("HIGH", 20, 20, 4, (1.0, 0.95, 0.82))
    R.text("24-SEG + RIBS + TORUS + AFTERBURN", 20, 62, 2, (1.0, 0.92, 0.78))
    R.text("2-3 LIGHTS - 24 PUFFS - TRAIL/SPARKS/SMOKE", 20, 88, 1, (1.0, 0.88, 0.76))
    R.text("GPU <=6000 PARTICLES - 2 DRAWS/ENGINE", 20, 660, 1, (0.9, 0.92, 0.98))
    R.text("HIGH = MOBILE/METAL ON IPHONE 17 + MAC", 20, 684, 1, (0.9, 0.92, 0.98))
    return R


def scene_low_vs_high():
    left = render_low_panel().finish(stamp=False)
    right = render_high_panel().finish(stamp=False)
    img = np.zeros((720, 1280, 3), dtype=np.float32)
    img[:, :640] = left
    img[:, 640:] = right
    img[:, 638:642] = np.array([0.9, 0.92, 0.98])
    # Stamp on combined image.
    R = Renderer(1280, 720)
    R.img = img
    R.text("OFFLINE RENDER - NO GPU CAPTURE", 1264, 698, 1, (0.72, 0.76, 0.82), bg=True, align="right")
    return R


def scene_orbit(alt_km):
    R = Renderer()
    gradient(R, (0.004, 0.006, 0.014), (0.01, 0.018, 0.035))
    if alt_km <= 100:
        earth_limb(R, 610, 1210, 820, alt_km=alt_km, stars=True, sea=(0.10, 0.30, 0.62))
        R.glow(250, 220, 150, 130, (1.0, 0.95, 0.8), 0.28)
        R.camera(eye=(5.0, 3.0, 24.0), target=(2.5, 2.5, 0.0), up=(0.0, 1.0, 0.0), fov=44.0)
        # Small ship with RCS puffs.
        tr_o = draw_ship_oriented(R, (2.5, 1.0, 0.0), scale=0.12, tilt_deg=52.0, plasma=0.0, seg=20, low=False, with_trail=False, with_flaps=True)
        qx, qy, qz = project_point(R, tr_o((5.0, 24.0, 0.0)))
        add_puffs(R, qx, qy, 16, 8, 8, seed=121, color=(0.78, 0.88, 1.0), strength=0.28, size=6)
        R.text("100 km ORBIT - EARTH LIMB + STARS", 24, 24, 3)
        R.text("ORBIT RUNNER - ~7.8 km/s - THIN BLUE LIMB LINE - SUN GLINT", 24, 60, 2, (0.86, 0.92, 1.0))
        R.text("STARFIELD + PLANETTHEME EARTH/MOON - GLOW HIGH/BALANCED", 24, 660, 2, (1.0, 0.92, 0.76))
        R.text("NO SSR - NO ANISOTROPIC - NO FORWARD+ ONLY FEATURES", 24, 686, 2, (1.0, 0.92, 0.76))
    else:
        earth_limb(R, 600, 1310, 700, alt_km=alt_km, stars=True, night=False, sea=(0.08, 0.24, 0.52))
        R.glow(210, 180, 130, 110, (1.0, 0.95, 0.8), 0.26)
        R.camera(eye=(5.0, 4.0, 26.0), target=(2.0, 2.5, 0.0), up=(0.0, 1.0, 0.0), fov=44.0)
        tr_o = draw_ship_oriented(R, (2.0, 1.2, 0.0), scale=0.095, tilt_deg=48.0, plasma=0.0, seg=20, low=False, with_trail=False, with_flaps=True)
        qx, qy, qz = project_point(R, tr_o((5.0, 24.0, 0.0)))
        add_puffs(R, qx, qy, 14, 7, 6, seed=122, color=(0.78, 0.88, 1.0), strength=0.24, size=5)
        R.text("200 km ORBIT - DEEPER SPACE", 24, 24, 3)
        R.text("DARKER SKY - STRONGER STARS - SMALLER EARTH DISC - SHIP SMALLER", 24, 60, 2, (0.86, 0.92, 1.0))
        R.text("ORBIT 100/200 km SCREENSHOT PAIR - LOW vs HIGH SKY/LIMB", 24, 660, 2, (1.0, 0.92, 0.76))
        R.text("OFFLINE RENDER FROM BRIEF PARAMETERS - DEVICE FPS UNMEASURED IN VM", 24, 686, 2, (1.0, 0.92, 0.76))
    return R


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    scenes = [
        ("pad_underside.png", scene_pad_underside),
        ("stack_on_pad.png", scene_stack_on_pad),
        ("liftoff_plumes.png", scene_liftoff_plumes),
        ("maxq_collar.png", scene_maxq_collar),
        ("staging_separation.png", scene_staging_separation),
        ("booster_entry_burn.png", scene_booster_entry_burn),
        ("ship_belly_plasma_flap_glow.png", scene_ship_belly_plasma),
        ("belly_flop_flip.png", scene_belly_flop_flip),
        ("landing_burn_legs.png", scene_landing_burn_legs),
        ("touchdown_dust.png", scene_touchdown_dust),
        ("low_vs_high.png", scene_low_vs_high),
        ("orbit_100km.png", lambda: scene_orbit(100)),
        ("orbit_200km.png", lambda: scene_orbit(200)),
    ]
    total = 0
    for name, fn in scenes:
        R = fn()
        img = R.finish(stamp=(name != "low_vs_high.png"))
        path = os.path.join(OUT_DIR, name)
        size = write_png(path, img)
        total += size
        print(f"{path}  {size} bytes")
    print(f"WROTE {len(scenes)} screenshots, {total} bytes total -> {OUT_DIR}")


if __name__ == "__main__":
    main()
