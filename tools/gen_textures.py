#!/usr/bin/env python3
"""Generate every texture used by GARIS DEPAN procedurally (no external assets).

Run:  python3 tools/gen_textures.py
Output goes to assets/textures/. All surface textures are seamlessly tileable
because they are built from periodic (FFT-filtered) noise.
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "textures")
os.makedirs(OUT, exist_ok=True)


# ---------------------------------------------------------------- noise helpers
def spectral(n, beta=2.0, seed=0, lo=0.0, hi=None, aniso=None):
    """Periodic noise with a 1/f^beta power spectrum. Returns zero-mean unit-std."""
    r = np.random.default_rng(seed)
    white = r.normal(size=(n, n))
    f = np.fft.fft2(white)
    fy = np.fft.fftfreq(n)[:, None] * n
    fx = np.fft.fftfreq(n)[None, :] * n
    if aniso is not None:
        # stretch: aniso = (sx, sy) multiplies frequency axes (bigger = finer along that axis)
        fx = fx * aniso[0]
        fy = fy * aniso[1]
    k = np.sqrt(fx ** 2 + fy ** 2)
    k[0, 0] = 1.0
    amp = 1.0 / (k ** (beta / 2.0))
    amp[0, 0] = 0.0
    if lo:
        amp *= 1.0 - np.exp(-(k / lo) ** 2)
    if hi:
        amp *= np.exp(-(k / hi) ** 2)
    out = np.real(np.fft.ifft2(f * amp))
    out = (out - out.mean()) / (out.std() + 1e-9)
    return out


def n01(a):
    a = a - a.min()
    return a / (a.max() + 1e-9)


def sig(a, k=1.0):
    return 1.0 / (1.0 + np.exp(-a * k))


def worley(n, count, seed=0, jitter=1.0):
    """Periodic Worley noise. Returns F1, F2 (in pixels) and the id of the nearest cell."""
    r = np.random.default_rng(seed)
    pts = r.random((count, 2)) * n
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    f1 = np.full((n, n), 1e9, np.float32)
    f2 = np.full((n, n), 1e9, np.float32)
    ids = np.zeros((n, n), np.int32)
    for i, (px, py) in enumerate(pts):
        dx = np.abs(xx - px)
        dx = np.minimum(dx, n - dx)
        dy = np.abs(yy - py)
        dy = np.minimum(dy, n - dy)
        d = np.sqrt(dx * dx + dy * dy)
        closer = d < f1
        f2 = np.where(closer, f1, np.minimum(f2, d))
        ids = np.where(closer, i, ids)
        f1 = np.where(closer, d, f1)
    return f1, f2, ids


def blur_periodic(a, radius):
    """Gaussian blur with wrap-around via FFT."""
    n = a.shape[0]
    fy = np.fft.fftfreq(n)[:, None]
    fx = np.fft.fftfreq(a.shape[1])[None, :]
    g = np.exp(-2 * (math.pi ** 2) * (radius ** 2) * (fx ** 2 + fy ** 2))
    return np.real(np.fft.ifft2(np.fft.fft2(a) * g))


def lerp(a, b, t):
    t = np.asarray(t)[..., None] if np.ndim(t) == 2 else t
    return a + (b - a) * t


def col(hexstr):
    hexstr = hexstr.lstrip("#")
    return np.array([int(hexstr[i:i + 2], 16) / 255.0 for i in (0, 2, 4)], np.float32)


def ramp(t, stops):
    """t: HxW in 0..1, stops: list of (pos, color)."""
    t = np.clip(t, 0, 1)
    out = np.zeros(t.shape + (3,), np.float32)
    for i in range(len(stops) - 1):
        p0, c0 = stops[i]
        p1, c1 = stops[i + 1]
        m = (t >= p0) & (t <= p1)
        u = ((t - p0) / max(p1 - p0, 1e-6))[..., None]
        seg = c0 + (c1 - c0) * u
        out = np.where(m[..., None], seg, out)
    out = np.where((t < stops[0][0])[..., None], stops[0][1], out)
    out = np.where((t > stops[-1][0])[..., None], stops[-1][1], out)
    return out


def normal_from_height(h, strength=2.0):
    dx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5
    dy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5
    nx = -dx * strength
    ny = dy * strength  # OpenGL convention (green = up)
    nz = np.ones_like(h)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    rgb = np.stack([nx / ln, ny / ln, nz / ln], -1) * 0.5 + 0.5
    return rgb


def save_rgb(name, rgb):
    img = Image.fromarray((np.clip(rgb, 0, 1) * 255 + 0.5).astype(np.uint8), "RGB")
    img.save(os.path.join(OUT, name), optimize=True)
    print("wrote", name, img.size)


def save_rgba(name, rgba):
    img = Image.fromarray((np.clip(rgba, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")
    img.save(os.path.join(OUT, name), optimize=True)
    print("wrote", name, img.size)


def save_l(name, a):
    img = Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8), "L")
    img.save(os.path.join(OUT, name), optimize=True)
    print("wrote", name, img.size)


# ---------------------------------------------------------------- terrain
def grass(n=1024):
    big = n01(spectral(n, 2.4, 11, hi=n / 8))
    mid = n01(spectral(n, 1.6, 12, lo=8, hi=n / 3))
    fine = spectral(n, 0.6, 13, lo=n / 16)
    # blade streaks in a few directions, mixed by low-freq masks
    streak = np.zeros((n, n))
    for i, a in enumerate([(1.0, 7.0), (7.0, 1.0), (3.0, 3.5), (5.0, 2.0)]):
        s = spectral(n, 0.8, 20 + i, lo=n / 20, aniso=a)
        m = n01(spectral(n, 2.5, 30 + i, hi=n / 16))
        streak += s * m
    streak = streak / (streak.std() + 1e-9)
    t = 0.55 * big + 0.25 * mid + 0.10 * sig(streak, 1.2) + 0.10 * sig(fine, 1.0)
    rgb = ramp(t, [
        (0.00, col("1c2a0e")),
        (0.30, col("2f4415")),
        (0.55, col("4a5e21")),
        (0.78, col("6b7330")),
        (1.00, col("8a8447")),
    ])
    # dry specks and dark gaps between blades
    dry = (sig(fine * 1.5 + streak * 0.8 - 2.0, 3.0) * n01(spectral(n, 2.0, 41, hi=n / 10)))[..., None]
    rgb = lerp(rgb, col("9b9058"), np.clip(dry * 1.3, 0, 0.75))
    gap = np.clip(sig(-streak * 1.4 - fine - 1.8, 2.5), 0, 1)[..., None]
    rgb = rgb * (1.0 - 0.55 * gap)
    soil = np.clip((0.25 - mid) * 4.0, 0, 1) * np.clip((0.4 - big) * 3.0, 0, 1)
    rgb = lerp(rgb, col("3b2f20"), soil[..., None] * 0.8)
    h = streak * 0.6 + fine * 0.4 + big * 1.5
    save_rgb("grass_albedo.png", rgb)
    save_rgb("grass_normal.png", normal_from_height(h, 1.6))


def dirt(n=1024):
    big = n01(spectral(n, 2.4, 51, hi=n / 6))
    mid = spectral(n, 1.4, 52, lo=6)
    fine = spectral(n, 0.4, 53, lo=n / 8)
    f1, f2, ids = worley(n, 520, 54)
    cell = np.random.default_rng(55).random(520)[ids]
    pebble = np.clip(1.0 - (f1 + spectral(n, 1.2, 59, lo=8) * 2.5) / 10.0, 0, 1) * (cell > 0.78)
    pebble = pebble ** 0.6
    t = 0.6 * big + 0.25 * n01(mid) + 0.15 * sig(fine)
    rgb = ramp(t, [
        (0.0, col("2a2016")),
        (0.35, col("4a3a28")),
        (0.65, col("665138")),
        (1.0, col("85704f")),
    ])
    stone_col = lerp(col("4e4840"), col("6f675a"), cell[..., None])
    rgb = lerp(rgb, stone_col, (pebble > 0.05)[..., None] * np.clip(pebble * 1.8, 0, 1)[..., None])
    # ambient occlusion around pebbles
    ao = np.clip(1.0 - f1 / 14.0, 0, 1) * (cell > 0.78)
    rgb *= (1.0 - 0.25 * ((ao > 0) & (pebble < 0.08)))[..., None]
    cracks = np.clip(1.0 - (f2 - f1) / 2.5, 0, 1) * (n01(spectral(n, 2.2, 56, hi=n / 12)) > 0.6)
    w2, w2b, _ = worley(n, 60, 57)
    cracks2 = np.clip(1.0 - (w2b - w2) / 3.0, 0, 1) * (n01(spectral(n, 2.0, 58, hi=n / 10)) > 0.55)
    rgb *= (1.0 - 0.45 * np.maximum(cracks * 0.4, cracks2))[..., None]
    rgb *= (0.85 + 0.15 * sig(fine))[..., None]
    h = big * 2.0 + n01(mid) * 0.8 + pebble * 2.2 - cracks2 * 1.2 + fine * 0.15
    save_rgb("dirt_albedo.png", rgb)
    save_rgb("dirt_normal.png", normal_from_height(h, 3.0))


def rock(n=1024):
    big = n01(spectral(n, 2.5, 61, hi=n / 3))
    mid = n01(spectral(n, 1.7, 62, lo=3, hi=n / 2))
    fine = spectral(n, 0.5, 64, lo=n / 8)
    f1, f2, ids = worley(n, 38, 63)
    facet = np.random.default_rng(67).random(38)[ids]
    warp = spectral(n, 1.5, 68, lo=4) * 2.0
    crack = np.clip(1.0 - (f2 - f1 + warp) / 3.0, 0, 1)
    crack *= (n01(spectral(n, 2.0, 66, hi=n / 8)) > 0.35)
    yy = np.mgrid[0:n, 0:n][0] / n
    strata = np.sin(yy * 2 * math.pi * 9 + big * 5.0) * 0.5 + 0.5
    t = n01(0.5 * big + 0.25 * mid + 0.15 * facet + 0.1 * strata)
    rgb = ramp(t, [
        (0.0, col("403d39")),
        (0.4, col("5f5b55")),
        (0.7, col("7d786f")),
        (1.0, col("9d968a")),
    ])
    rgb *= (0.88 + 0.12 * sig(fine))[..., None]
    lichen = np.clip(n01(spectral(n, 2.3, 65, hi=n / 10)) - 0.62, 0, 1) * 3.0
    rgb = lerp(rgb, col("6d7046"), np.clip(lichen, 0, 0.5)[..., None])
    rgb *= (1.0 - 0.5 * crack ** 2)[..., None]
    h = big * 2.5 + mid * 1.0 + facet * 0.6 + strata * 0.2 - crack ** 2 * 1.5 + fine * 0.12
    save_rgb("rock_albedo.png", rgb)
    save_rgb("rock_normal.png", normal_from_height(h, 3.5))


# ---------------------------------------------------------------- building surfaces
def concrete(n=512):
    big = n01(spectral(n, 2.4, 71, hi=n / 6))
    fine = spectral(n, 0.3, 72, lo=n / 6)
    pores = (spectral(n, 0.2, 73, lo=n / 4) > 2.2).astype(np.float32)
    streaks = n01(spectral(n, 1.6, 74, aniso=(6.0, 0.4)))
    t = 0.6 * big + 0.2 * sig(fine) + 0.2 * streaks
    rgb = ramp(t, [(0.0, col("5c5a55")), (0.5, col("85827b")), (1.0, col("a8a49b"))])
    rgb *= (1.0 - 0.35 * np.clip(streaks - 0.55, 0, 1) * 2.0)[..., None]
    rgb *= (1.0 - 0.5 * pores)[..., None]
    # formwork seams every quarter
    yy = np.mgrid[0:n, 0:n][0]
    seam = (np.abs((yy % (n // 2)) - 1) < 1.5).astype(np.float32)
    rgb *= (1.0 - 0.25 * seam)[..., None]
    f1, f2, _ = worley(n, 30, 75)
    crack = np.clip(1.0 - (f2 - f1) / 1.6, 0, 1) * (n01(spectral(n, 2.0, 76, hi=n / 8)) > 0.62)
    rgb *= (1.0 - 0.6 * crack)[..., None]
    h = big * 0.8 + fine * 0.15 - pores * 0.6 - seam * 0.8 - crack * 1.5
    save_rgb("concrete_albedo.png", rgb)
    save_rgb("concrete_normal.png", normal_from_height(h, 2.5))


def plaster(n=512):
    yy, xx = np.mgrid[0:n, 0:n]
    big = n01(spectral(n, 2.4, 81, hi=n / 6))
    fine = spectral(n, 0.5, 82, lo=n / 8)
    rgb = ramp(0.7 * big + 0.3 * sig(fine), [(0.0, col("9c9078")), (0.6, col("c2b597")), (1.0, col("d9cdb0"))])
    # dirt rising from bottom and rain streaks
    streak = n01(spectral(n, 1.5, 83, aniso=(8.0, 0.3)))
    rgb *= (1.0 - 0.3 * np.clip(streak - 0.5, 0, 1) * 2)[..., None]
    # bricks (exposed where plaster is damaged)
    bh, bw = n // 16, n // 8
    row = yy // bh
    off = (row % 2) * (bw // 2)
    bx = (xx + off) % bw
    by = yy % bh
    mortar = ((bx < 3) | (by < 3)).astype(np.float32)
    bid = (row * 31 + (xx + off) // bw * 17) % 97
    bcol = lerp(col("6e3524"), col("a0583a"), ((bid * 37 % 100) / 100.0)[..., None])
    brick = lerp(bcol, col("8a8478"), mortar[..., None])
    dmg = n01(spectral(n, 2.2, 84, hi=n / 5)) + 0.15 * sig(fine)
    m = np.clip((dmg - 0.68) * 12.0, 0, 1)
    edge = np.clip(1.0 - np.abs(dmg - 0.68) * 30.0, 0, 1)
    out = lerp(rgb, brick, m[..., None])
    out *= (1.0 - 0.35 * edge)[..., None]
    h = (1.0 - m) * 1.0 + m * (0.2 - mortar * 0.35) + fine * 0.08
    save_rgb("plaster_albedo.png", out)
    save_rgb("plaster_normal.png", normal_from_height(h, 3.0))


def wood(n=512):
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    planks = 6
    ph = n / planks
    pid = (yy // ph).astype(np.int32)
    rng = np.random.default_rng(91)
    tint = rng.random(planks + 1)
    shift = rng.random(planks + 1) * n
    warp = spectral(n, 2.0, 92, hi=n / 8) * 6.0
    grain = np.sin((yy + warp * 3.0 + np.sin((xx + shift[pid]) / n * 2 * math.pi * 3) * 4.0) * 0.9)
    fine = spectral(n, 0.6, 93, aniso=(0.25, 6.0))
    t = 0.45 + 0.18 * grain + 0.12 * sig(fine) + 0.25 * (tint[pid] - 0.5)
    rgb = ramp(t, [(0.0, col("3a2a1a")), (0.45, col("6a4e32")), (0.8, col("8b6c47")), (1.0, col("a3845b"))])
    gap = (np.abs(yy - pid * ph) < 2.0).astype(np.float32)
    rgb *= (1.0 - 0.7 * gap)[..., None]
    # knots
    f1, _, _ = worley(n, 10, 94)
    knot = np.clip(1.0 - f1 / 9.0, 0, 1)
    rgb *= (1.0 - 0.45 * knot)[..., None]
    weather = n01(spectral(n, 2.2, 95, hi=n / 6))
    rgb = lerp(rgb, col("6f6a60"), np.clip(weather - 0.55, 0, 1)[..., None] * 1.2)
    h = grain * 0.2 + fine * 0.15 - gap * 2.0 - knot * 0.5
    save_rgb("wood_albedo.png", rgb)
    save_rgb("wood_normal.png", normal_from_height(h, 2.5))


def bark(n=512):
    ridges = spectral(n, 1.6, 101, lo=3, aniso=(1.0, 0.08))
    ridges2 = spectral(n, 1.2, 102, lo=8, aniso=(1.0, 0.15))
    fine = spectral(n, 0.5, 103, lo=n / 8)
    h = n01(ridges * 0.7 + ridges2 * 0.3)
    crev = np.clip((0.45 - h) * 4.0, 0, 1)
    rgb = ramp(h * 0.8 + 0.2 * sig(fine), [(0.0, col("1e1712")), (0.4, col("3d3026")), (0.75, col("5c4b3c")), (1.0, col("786553"))])
    moss = np.clip(n01(spectral(n, 2.3, 104, hi=n / 8)) - 0.6, 0, 1) * 2.5
    rgb = lerp(rgb, col("4b5a2a"), np.clip(moss, 0, 0.7)[..., None])
    rgb *= (1.0 - 0.5 * crev)[..., None]
    save_rgb("bark_albedo.png", rgb)
    save_rgb("bark_normal.png", normal_from_height(h * 3.0 + fine * 0.2, 3.0))


def roof(n=512):
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    rows = 8
    rh = n / rows
    r = (yy // rh).astype(np.int32)
    tiles = 8
    tw = n / tiles
    off = (r % 2) * (tw / 2)
    u = ((xx + off) % tw) / tw
    v = (yy % rh) / rh
    curve = np.sin(u * math.pi)  # barrel tile profile
    tid = (r * 13 + ((xx + off) // tw).astype(np.int32) * 7) % 53
    tint = (tid * 29 % 53) / 53.0
    rgb = lerp(col("7a3420"), col("a65a35"), tint[..., None])
    rgb *= (0.65 + 0.35 * curve)[..., None]
    rgb *= (0.75 + 0.25 * np.clip(v * 1.3, 0, 1))[..., None]
    dirt_ = n01(spectral(n, 2.2, 111, hi=n / 6))
    rgb = lerp(rgb, col("4a3b2c"), np.clip(dirt_ - 0.5, 0, 1)[..., None] * 1.2)
    moss = np.clip(n01(spectral(n, 2.4, 112, hi=n / 6)) - 0.7, 0, 1) * 3
    rgb = lerp(rgb, col("53592e"), np.clip(moss, 0, 0.6)[..., None])
    h = curve * 1.5 + v * 0.6 + spectral(n, 0.6, 113, lo=n / 8) * 0.05
    save_rgb("roof_albedo.png", rgb)
    save_rgb("roof_normal.png", normal_from_height(h, 3.0))


def fabric(n=256):
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    k = 2 * math.pi * 32 / n
    weave = np.sin(xx * k) * np.sign(np.sin(yy * k / 2)) * 0.5 + np.sin(yy * k) * np.sign(np.sin(xx * k / 2)) * 0.5
    h = weave * 0.5 + spectral(n, 1.0, 121, lo=4) * 0.25
    save_rgb("fabric_normal.png", normal_from_height(h, 1.2))


def water_normal(n=512):
    h = spectral(n, 3.4, 131, lo=2) * 1.0 + spectral(n, 2.6, 132, lo=6) * 0.08
    save_rgb("water_normal.png", normal_from_height(h, 4.0))


def noise_rgba(n=512):
    r = n01(spectral(n, 2.2, 141, lo=1.5))
    g = n01(spectral(n, 1.6, 142, lo=3))
    f1, f2, _ = worley(n, 48, 143)
    b = n01(1.0 - f1 / f1.max())
    a = n01(1.0 - np.abs(spectral(n, 2.0, 144, lo=2)))
    save_rgba("noise.png", np.stack([r, g, b, a], -1))


# ---------------------------------------------------------------- vegetation cards
def leaf_cluster(n=512, seed=151):
    img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    rng = np.random.default_rng(seed)
    # twigs
    cx, cy = n * 0.5, n * 0.95
    tips = []
    for i in range(9):
        ang = math.radians(-90 + rng.uniform(-70, 70))
        ln = n * rng.uniform(0.55, 0.9)
        ex, ey = cx + math.cos(ang) * ln, cy + math.sin(ang) * ln
        d.line([(cx, cy), (ex, ey)], fill=(70, 52, 36, 255), width=int(n * 0.012))
        tips.append((cx, cy, ex, ey))
    palette = [(52, 78, 28), (64, 92, 34), (78, 104, 38), (45, 66, 24), (92, 112, 44), (60, 84, 30)]
    for i in range(650):
        sx, sy, ex, ey = tips[rng.integers(len(tips))]
        t = rng.uniform(0.25, 1.05)
        px = sx + (ex - sx) * t + rng.normal(0, n * 0.08)
        py = sy + (ey - sy) * t + rng.normal(0, n * 0.08)
        if not (n * 0.04 < px < n * 0.96 and n * 0.03 < py < n * 0.97):
            continue
        L = n * rng.uniform(0.045, 0.075)
        W = L * rng.uniform(0.38, 0.5)
        a = rng.uniform(0, 2 * math.pi)
        base = np.array(palette[rng.integers(len(palette))], np.float32)
        light = rng.uniform(0.8, 1.25)
        c1 = tuple(int(min(255, v * light)) for v in base) + (255,)
        c2 = tuple(int(min(255, v * light * 1.18)) for v in base) + (255,)
        pts = []
        for s in np.linspace(0, 2 * math.pi, 14, endpoint=False):
            rx = math.cos(s) * L
            ry = math.sin(s) * W * (1.0 - 0.35 * math.cos(s))
            pts.append((px + rx * math.cos(a) - ry * math.sin(a), py + rx * math.sin(a) + ry * math.cos(a)))
        d.polygon(pts, fill=c1)
        # lighter half + midrib
        half = [pts[i] for i in range(0, 8)]
        d.polygon(half + [(px, py)], fill=c2)
        d.line([(px - math.cos(a) * L, py - math.sin(a) * L), (px + math.cos(a) * L, py + math.sin(a) * L)],
               fill=tuple(int(v * 0.7) for v in base) + (255,), width=1)
    img.save(os.path.join(OUT, "leaves.png"), optimize=True)
    print("wrote leaves.png")


def pine_branch(n=512, seed=161):
    img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    rng = np.random.default_rng(seed)
    # main stem from bottom-center to top, slight curve; sub twigs
    def stem(x0, y0, ang, length, width, depth):
        pts = [(x0, y0)]
        x, y = x0, y0
        steps = 18
        for i in range(steps):
            ang += rng.normal(0, 0.03)
            x += math.cos(ang) * length / steps
            y += math.sin(ang) * length / steps
            pts.append((x, y))
        d.line(pts, fill=(60, 45, 32, 255), width=max(1, int(width)))
        # needles
        for i, (px, py) in enumerate(pts[1:]):
            t = i / steps
            nl = n * (0.075 - 0.035 * t) * (1.0 if depth == 0 else 0.75)
            for side in (-1, 1):
                for k in range(3):
                    na = ang + side * (math.radians(rng.uniform(35, 65))) + rng.normal(0, 0.12)
                    l2 = nl * rng.uniform(0.7, 1.1)
                    g = rng.integers(55, 95)
                    c = (int(g * 0.42), int(g), int(g * 0.38), 255)
                    d.line([(px, py), (px + math.cos(na) * l2, py + math.sin(na) * l2)], fill=c, width=2)
        if depth == 0:
            for i in range(3, steps - 2, 3):
                px, py = pts[i]
                for side in (-1, 1):
                    stem(px, py, ang + side * math.radians(rng.uniform(35, 55)), length * rng.uniform(0.3, 0.45), width * 0.5, 1)

    stem(n * 0.5, n * 0.98, -math.pi / 2, n * 0.9, n * 0.012, 0)
    img.save(os.path.join(OUT, "pine.png"), optimize=True)
    print("wrote pine.png")


# ---------------------------------------------------------------- fx sprites
def radial(n):
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    c = (n - 1) / 2.0
    return np.sqrt((xx - c) ** 2 + (yy - c) ** 2) / c, np.arctan2(yy - c, xx - c)


def smoke(n=256):
    r, _ = radial(n)
    nz = n01(spectral(n, 2.0, 171, lo=2)) * 0.7 + n01(spectral(n, 1.2, 172, lo=6)) * 0.3
    shape = np.clip(1.0 - r, 0, 1) ** 1.4
    a = np.clip(shape * (0.35 + 1.1 * nz) - 0.12, 0, 1)
    a = np.clip(a * 1.6, 0, 1)
    shade = 0.75 + 0.25 * nz
    rgba = np.stack([shade, shade, shade, a], -1)
    save_rgba("smoke.png", rgba)


def fire(n=256):
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32) / n
    r, _ = radial(n)
    nz = n01(spectral(n, 1.8, 181, lo=3))
    core = np.clip(1.0 - r * 1.15 + (nz - 0.5) * 0.5, 0, 1)
    a = np.clip(core * 1.8, 0, 1) ** 1.2
    heat = np.clip(core * 1.6, 0, 1)
    rgb = ramp(heat, [(0.0, col("6b1503")), (0.35, col("d24a0b")), (0.65, col("ff9a2b")), (0.9, col("ffe3a0")), (1.0, col("ffffff"))])
    save_rgba("fire.png", np.concatenate([rgb, a[..., None]], -1))


def flash(n=256):
    r, th = radial(n)
    rng = np.random.default_rng(191)
    spikes = np.zeros_like(r)
    for k in range(7):
        ang = k / 7 * 2 * math.pi + rng.uniform(-0.2, 0.2)
        w = rng.uniform(0.10, 0.2)
        ln = rng.uniform(0.6, 1.0)
        d = np.abs(np.angle(np.exp(1j * (th - ang))))
        spikes = np.maximum(spikes, np.clip(1.0 - d / w, 0, 1) * np.clip(1.0 - r / ln, 0, 1))
    core = np.clip(1.0 - r / 0.35, 0, 1) ** 1.5
    a = np.clip(core + spikes ** 1.3, 0, 1)
    heat = np.clip(core * 1.2 + spikes * 0.6, 0, 1)
    rgb = ramp(heat, [(0.0, col("ff7a10")), (0.5, col("ffc04a")), (1.0, col("fff8e0"))])
    save_rgba("flash.png", np.concatenate([rgb, a[..., None]], -1))


def spark(n=64):
    r, _ = radial(n)
    a = np.exp(-(r ** 2) * 9.0)
    rgba = np.stack([np.ones_like(a), np.ones_like(a) * 0.9, np.ones_like(a) * 0.7, a], -1)
    save_rgba("spark.png", rgba)


def bullet_hole(n=128):
    r, th = radial(n)
    nz = n01(spectral(n, 1.0, 201, lo=4))
    rr = r + (nz - 0.5) * 0.18
    hole = np.clip((0.16 - rr) * 30, 0, 1)
    ring = np.clip(1.0 - np.abs(rr - 0.32) * 7, 0, 1) * 0.7
    chips = np.clip((0.62 - rr) * 4, 0, 1) * (nz > 0.55)
    a = np.clip(hole + ring * 0.8 + chips * 0.5, 0, 1)
    v = np.clip(0.05 + 0.35 * (1 - hole) * (1 - ring * 0.6), 0, 1)
    rgba = np.stack([v, v * 0.95, v * 0.9, a], -1)
    save_rgba("bullet_hole.png", rgba)


def scorch(n=256):
    r, _ = radial(n)
    nz = n01(spectral(n, 1.8, 211, lo=2))
    rr = r + (nz - 0.5) * 0.45
    a = np.clip((0.95 - rr) * 2.2, 0, 1) ** 1.2
    v = 0.03 + 0.08 * nz
    rgba = np.stack([v, v * 0.9, v * 0.8, a * 0.92], -1)
    save_rgba("scorch.png", rgba)


def blood(n=128):
    r, _ = radial(n)
    nz = n01(spectral(n, 1.4, 221, lo=3))
    rr = r + (nz - 0.5) * 0.5
    a = np.clip((0.7 - rr) * 3.0, 0, 1)
    rgba = np.stack([0.35 + 0.1 * nz, 0.03 + 0 * nz, 0.03 + 0 * nz, a], -1)
    save_rgba("blood.png", rgba)


# ---------------------------------------------------------------- flags
def flag_garuda(w=512, h=320):
    img = Image.new("RGB", (w, h), (52, 66, 34))
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, w, 22], fill=(196, 160, 60))
    d.rectangle([0, h - 22, w, h], fill=(196, 160, 60))
    cx, cy = w // 2, h // 2
    d.ellipse([cx - 92, cy - 92, cx + 92, cy + 92], fill=(196, 160, 60))
    d.ellipse([cx - 80, cy - 80, cx + 80, cy + 80], fill=(40, 52, 26))
    gold = (214, 178, 70)
    # stylised bird: body, spread wings built from feathers, tail
    for side in (-1, 1):
        for k in range(5):
            x0 = cx + side * (12 + k * 11)
            y0 = cy - 6 + k * 3
            x1 = cx + side * (40 + k * 9)
            y1 = cy - 58 + k * 13
            d.polygon([(x0, y0), (x1, y1), (x1 + side * 10, y1 + 8), (x0 + side * 4, y0 + 12)], fill=gold)
    d.polygon([(cx - 10, cy - 30), (cx + 10, cy - 30), (cx + 14, cy + 22), (cx, cy + 34), (cx - 14, cy + 22)], fill=gold)
    d.ellipse([cx - 11, cy - 50, cx + 11, cy - 28], fill=gold)
    d.polygon([(cx + 8, cy - 42), (cx + 22, cy - 38), (cx + 8, cy - 34)], fill=(230, 200, 90))
    for k in range(5):
        x = cx - 16 + k * 8
        d.polygon([(x, cy + 30), (x + 6, cy + 30), (x + 3 + (k - 2) * 3, cy + 62)], fill=gold)
    img = img.filter(ImageFilter.SMOOTH)
    img.save(os.path.join(OUT, "flag_garuda.png"), optimize=True)
    print("wrote flag_garuda.png")


def flag_legion(w=512, h=320):
    img = Image.new("RGB", (w, h), (34, 34, 36))
    d = ImageDraw.Draw(img)
    d.polygon([(0, h), (0, h - 90), (w - 90, 0), (w, 0), (w, 90), (90, h)], fill=(140, 22, 24))
    cx, cy = w // 2, h // 2
    # gear emblem
    teeth = 12
    pts = []
    for i in range(teeth * 2):
        a = i / (teeth * 2) * 2 * math.pi
        rr = 78 if i % 2 == 0 else 62
        pts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr))
    d.polygon(pts, fill=(20, 20, 22))
    d.ellipse([cx - 52, cy - 52, cx + 52, cy + 52], fill=(170, 30, 30))
    d.ellipse([cx - 30, cy - 30, cx + 30, cy + 30], fill=(20, 20, 22))
    d.polygon([(cx, cy - 22), (cx + 19, cy + 12), (cx - 19, cy + 12)], fill=(170, 30, 30))
    img = img.filter(ImageFilter.SMOOTH)
    img.save(os.path.join(OUT, "flag_legion.png"), optimize=True)
    print("wrote flag_legion.png")


def tread(n=256):
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    seg = (yy % (n / 8)) / (n / 8)
    plate = np.clip(np.sin(seg * math.pi) * 2.0, 0, 1)
    grouser = (np.abs(seg - 0.5) < 0.12).astype(np.float32)
    guide = (np.abs(xx - n / 2) < n * 0.05).astype(np.float32)
    v = 0.18 + 0.12 * plate + 0.1 * grouser - 0.06 * guide
    nz = spectral(n, 1.0, 231, lo=6) * 0.03
    rgb = np.stack([v + nz, v * 0.97 + nz, v * 0.92 + nz], -1)
    save_rgb("tread_albedo.png", rgb)
    save_rgb("tread_normal.png", normal_from_height(plate + grouser * 1.5, 3.0))


def paper(n=256):
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    base = np.ones((n, n, 3), np.float32) * col("d9d2bd")
    lines = ((yy % 14) < 2) & (yy > 40) & (xx > 24) & (xx < n - 24)
    rng = np.random.default_rng(241)
    mask = np.zeros((n, n), bool)
    for row in range(40, n - 20, 14):
        L = rng.uniform(0.4, 0.9) * (n - 48)
        mask |= (np.abs(yy - row) < 1.5) & (xx > 24) & (xx < 24 + L)
    base = np.where(mask[..., None], col("3a3a40"), base)
    base[8:30, 24:n - 24] = col("7a1d1d")  # red classified header
    stain = n01(spectral(n, 2.0, 242, hi=n / 6))
    base *= (0.85 + 0.15 * stain)[..., None]
    save_rgb("intel_paper.png", base)


if __name__ == "__main__":
    grass()
    dirt()
    rock()
    concrete()
    plaster()
    wood()
    bark()
    roof()
    fabric()
    water_normal()
    noise_rgba()
    leaf_cluster()
    pine_branch()
    smoke()
    fire()
    flash()
    spark()
    bullet_hole()
    scorch()
    blood()
    flag_garuda()
    flag_legion()
    tread()
    paper()
    print("done")
