#!/usr/bin/env python3
"""Paints the tileable, hand-painted-style textures of Coto Dorado (deterministic).

Usage: python3 tools/paint_textures.py <out_dir>
Every texture wraps seamlessly. Detail maps (grass, planks, roof, stone, thatch) are neutral
(light grey with painted strokes) so the game tints them with each material's colour.
"""
import sys, os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

N = 512
rng = np.random.default_rng(7)

def periodic_noise(n, freq, seed):
    r = np.random.default_rng(seed)
    g = r.random((freq, freq))
    # Bicubic-ish periodic upsample through FFT-free tiling + blur.
    img = Image.fromarray((g * 255).astype(np.uint8)).resize((n, n), Image.BICUBIC)
    a = np.asarray(img).astype(np.float32) / 255
    big = np.tile(a, (3, 3))
    b = Image.fromarray((big * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(n / freq / 2.2))
    return np.asarray(b).astype(np.float32)[n:2 * n, n:2 * n] / 255

def fbm(n, seed, base=4, octaves=5):
    out = np.zeros((n, n), np.float32); amp = 1; tot = 0
    for o in range(octaves):
        out += periodic_noise(n, base * 2 ** o, seed + o) * amp; tot += amp; amp *= 0.5
    out /= tot
    return (out - out.min()) / (out.max() - out.min() + 1e-6)

def wrap_draw(n, draw_fn):
    """Draws on a 3x canvas and folds it back so strokes wrap across edges."""
    big = Image.new("RGBA", (n * 3, n * 3), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    draw_fn(d, n)
    a = np.asarray(big).astype(np.float32) / 255
    out = np.zeros((n, n, 4), np.float32)
    for i in range(3):
        for j in range(3):
            tile = a[j * n:(j + 1) * n, i * n:(i + 1) * n]
            al = tile[..., 3:4]
            out[..., :3] = out[..., :3] * (1 - al) + tile[..., :3] * al
            out[..., 3:4] = out[..., 3:4] + al * (1 - out[..., 3:4])
    return out

def compose(base, layer):
    al = layer[..., 3:4]
    return base * (1 - al) + layer[..., :3] * al

def save(a, path, q=90):
    Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).save(path, quality=q)

def grass(out):
    m = fbm(N, 1, 3)
    base = np.stack([0.86 + 0.14 * m] * 3, -1)
    base[..., 0] *= 0.97; base[..., 2] *= 0.9
    def strokes(d, n):
        for _ in range(5200):
            x, y = rng.uniform(n, 2 * n, 2)
            L = rng.uniform(7, 16); ang = -np.pi / 2 + rng.normal(0, 0.35)
            v = rng.uniform(0, 1)
            col = (int(255 * (0.70 + 0.30 * v)), int(255 * (0.74 + 0.26 * v)), int(255 * (0.60 + 0.25 * v)), int(255 * rng.uniform(0.35, 0.75)))
            if rng.random() < 0.3: col = (int(255 * 0.64), int(255 * 0.68), int(255 * 0.55), 150)
            d.line([(x, y), (x + np.cos(ang) * L, y + np.sin(ang) * L)], fill=col, width=int(rng.integers(2, 4)))
        for _ in range(60):  # little flowers / clover
            x, y = rng.uniform(n, 2 * n, 2); r = rng.uniform(2, 3.5)
            d.ellipse([x - r, y - r, x + r, y + r], fill=(255, 255, 240, 170))
    a = compose(base, wrap_draw(N, strokes))
    save(a, out)

def cobble(out):
    # Voronoi stones with grout, bevel highlight and per-stone tint (colour texture, warm greys).
    g = 7; k = g * g
    cell = N / g
    gy0, gx0 = np.mgrid[0:g, 0:g]
    jitter = rng.uniform(-0.3, 0.3, (k, 2))
    pts = (np.stack([gx0.ravel(), gy0.ravel()], -1) + 0.5 + jitter + (gy0.ravel()[:, None] % 2) * [0.5, 0]) * cell % N
    allp = np.concatenate([pts + [dx * N, dy * N] for dx in (-1, 0, 1) for dy in (-1, 0, 1)])
    ids = np.tile(np.arange(k), 9)
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    d1 = np.full((N, N), 1e9, np.float32); d2 = d1.copy(); idx = np.zeros((N, N), int)
    cx = np.zeros((N, N), np.float32); cy = cx.copy()
    for p, i in zip(allp, ids):
        d = np.hypot(xx - p[0], yy - p[1])
        closer = d < d1
        d2 = np.where(closer, d1, np.minimum(d2, d)); idx = np.where(closer, i, idx); d1 = np.where(closer, d, d1)
        cx = np.where(closer, p[0], cx); cy = np.where(closer, p[1], cy)
    edge = d2 - d1
    tints = rng.uniform(0, 1, (k, 3))
    pal = np.array([[0.72, 0.66, 0.58], [0.64, 0.60, 0.56], [0.78, 0.72, 0.62], [0.68, 0.62, 0.52]])
    stone = pal[rng.integers(0, 4, k)] * (0.9 + 0.2 * tints[:, :1])
    col = stone[idx]
    n = fbm(N, 3, 8)[..., None]
    col = col * (0.88 + 0.22 * n)
    # Rounded stones: the rim facing the light (top-left) is bright, the other dark.
    vx, vy = xx - cx, yy - cy
    ln = np.hypot(vx, vy) + 1e-3
    facing = (-(vx / ln) - (vy / ln)) * 0.707
    rim = np.clip(1 - edge / 10, 0, 1) ** 1.5
    col = col * np.clip(1 + 0.28 * facing * rim, 0.7, 1.3)[..., None]
    grout = np.clip(edge / 4.5, 0, 1)[..., None]
    col = col * grout + np.array([0.36, 0.32, 0.28]) * (1 - grout)
    save(col, out)

def planks(out):
    a = np.zeros((N, N, 3), np.float32)
    rows = 4; h = N // rows
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    grain = fbm(N, 5, 3)
    for r in range(rows):
        sl = slice(r * h, (r + 1) * h)
        v = 0.82 + 0.16 * rng.random()
        g = np.sin((yy[sl] * 0.9 + grain[sl] * 40 + xx[sl] * 0.02) * 0.6) * 0.5 + 0.5
        a[sl] = (v * (0.86 + 0.14 * g))[..., None]
        a[r * h:r * h + 3] *= 0.55  # seam
        a[r * h + 3:r * h + 6] *= 1.08  # top highlight
        cut = int(rng.uniform(0, N))
        a[sl, max(cut - 2, 0):cut + 2] *= 0.6
        for nx in (cut + 18, cut - 18):
            for ny in (r * h + 14, (r + 1) * h - 14):
                x0 = nx % N
                a[ny - 3:ny + 3, max(x0 - 3, 0):x0 + 3] *= 0.5
    save(np.clip(a, 0, 1), out)

def roof(out):
    a = np.ones((N, N, 3), np.float32) * 0.9
    rows, cols = 8, 8
    h, w = N // rows, N // cols
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    for r in range(rows):
        off = (w // 2) * (r % 2)
        ly = (yy - r * h) / h
        lx = ((xx - off) % w) / w
        inside = (ly >= 0) & (ly < 1)
        # Scalloped bottom: a tile ends in a half circle.
        curve = 1 - np.sqrt(np.clip(1 - (2 * lx - 1) ** 2, 0, 1)) * 0.35
        shade = 0.72 + 0.30 * ly - 0.18 * np.abs(2 * lx - 1) ** 2
        edge = (ly > curve) | (np.abs(2 * lx - 1) > 0.94)
        val = np.where(edge, 0.55, shade)
        a = np.where(inside[..., None], val[..., None], a)
    n = fbm(N, 9, 6)[..., None]
    a = a * (0.9 + 0.15 * n)
    save(np.clip(a, 0, 1), out)

def stone(out):
    n = fbm(N, 11, 4); c = fbm(N, 12, 16)
    a = 0.78 + 0.18 * n + 0.08 * c
    gy, gx = np.gradient(n)
    a = a * np.clip(1 - (gx + gy) * 25, 0.8, 1.2)
    cracks = np.abs(fbm(N, 13, 6) - 0.5) < 0.012
    a = np.where(cracks, a * 0.7, a)
    save(np.stack([a, a * 0.99, a * 0.96], -1), out)

def thatch(out):
    base = np.ones((N, N, 3), np.float32) * 0.8
    def strokes(d, n):
        for _ in range(4200):
            x, y = rng.uniform(n, 2 * n, 2); L = rng.uniform(25, 60)
            ang = np.pi / 2 + rng.normal(0, 0.08); v = rng.uniform(0.6, 1.0)
            d.line([(x, y), (x + np.cos(ang) * L, y + np.sin(ang) * L)], fill=(int(255 * v), int(255 * v * 0.96), int(255 * v * 0.86), 200), width=2)
    save(compose(base, wrap_draw(N, strokes)), out)

def snow(out):
    n = fbm(N, 31, 5); c = fbm(N, 32, 24)
    a = 0.93 + 0.05 * n + 0.03 * c
    sparkle = rng.random((N, N)) > 0.9985
    a = np.where(sparkle, 1.0, a)
    save(np.stack([a * 0.97, a * 0.985, a], -1), out)

def meat(out):
    """Raw meat: deep red with pink streaks and white marbling (colour texture)."""
    n = fbm(N, 41, 4); c = fbm(N, 42, 10)
    base = np.stack([0.58 + 0.12 * n, 0.10 + 0.05 * n, 0.10 + 0.04 * n], -1)
    streak = np.abs(np.sin((c * 3.5 + n * 1.5) * np.pi)) ** 40
    base = base * (1 - streak[..., None] * 0.45) + np.array([0.93, 0.80, 0.74]) * streak[..., None] * 0.45
    fleck = (fbm(N, 43, 12) > 0.86)[..., None]
    base = np.where(fleck, base * 0.6 + np.array([0.95, 0.88, 0.82]) * 0.4, base)
    gy, gx = np.gradient(n)
    base = base * np.clip(1 + (-gx - gy) * 18, 0.85, 1.15)[..., None]
    save(base, out)

def fur(out):
    """Animal fur: neutral strokes flowing one way, tinted by the game."""
    base = np.ones((N, N, 3), np.float32) * 0.72
    def strokes(d, n):
        for _ in range(9000):
            x, y = rng.uniform(n, 2 * n, 2); L = rng.uniform(8, 18)
            ang = np.pi / 2 + rng.normal(0, 0.25); v = rng.uniform(0.55, 1.0)
            d.line([(x, y), (x + np.cos(ang) * L, y + np.sin(ang) * L)], fill=(int(255 * v), int(255 * v), int(255 * v), 170), width=2)
    save(compose(base, wrap_draw(N, strokes)), out)

def asphalt(out):
    n = fbm(N, 21, 20); a = 0.26 + 0.06 * n + 0.04 * rng.random((N, N))
    save(np.stack([a, a, a * 1.04], -1), out)

if __name__ == "__main__":
    o = sys.argv[1]
    os.makedirs(o, exist_ok=True)
    grass(f"{o}/T_Grass.jpg"); cobble(f"{o}/T_Cobble.jpg"); planks(f"{o}/T_Planks.jpg")
    roof(f"{o}/T_Roof.jpg"); stone(f"{o}/T_Stone.jpg"); thatch(f"{o}/T_Thatch.jpg"); snow(f"{o}/T_Snow.jpg"); meat(f"{o}/T_Meat.jpg"); fur(f"{o}/T_Fur.jpg"); asphalt(f"{o}/T_Asphalt.jpg")
