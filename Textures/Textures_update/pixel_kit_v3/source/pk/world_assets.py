"""New building / landscape assets: destruction FX, rubble, damage stages, gate animation, faction wall styles,
architecture overlays, flora, interactive objects, terrain detail decals, weather FX, navigation markers."""
import math
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage
from .core import *
from .upgrade import hsh, BAYER
from .menu_layers import dq
from .world_post import masks, _walk, tnoise, MOSS
from .units_post import _lum


# Canvas methods expect RGBA tuples; accept plain RGB here as well.
def _wrap(name, idx):
    f = getattr(Canvas, name)
    def g(self, *a, **k):
        a = list(a)
        if len(a) > idx and isinstance(a[idx], (tuple, list)) and len(a[idx]) == 3: a[idx] = (*a[idx], 255)
        return f(self, *a, **k)
    setattr(Canvas, name, g)
for _n, _i in (('px', 2), ('rect', 4), ('hline', 3), ('vline', 3), ('outline', 0)): _wrap(_n, _i)


def _mixc(a, b, t):
    return tuple(int(int(a[i]) + (int(b[i]) - int(a[i])) * t) for i in range(3))


def _poly_mask(w, h, pts):
    im = Image.new('L', (w, h), 0); ImageDraw.Draw(im).polygon(pts, fill=255); return np.array(im) > 0


def _rot(pts, ang, cx, cy):
    ca, sa = math.cos(ang), math.sin(ang)
    return [(cx + (x - cx) * ca - (y - cy) * sa, cy + (x - cx) * sa + (y - cy) * ca) for x, y in pts]


# ================================================================================ destruction FX
def dust(S, f, n=6, seed=1):
    c = Canvas(S, S); t = f / (n - 1); rng = np.random.default_rng(seed + S)
    puffs = [(rng.uniform(-.30, .30) * S, rng.uniform(-.20, .20) * S, rng.uniform(.13, .23) * S) for _ in range(7)]
    cx = cy = S / 2; fade = (1 - t) ** 1.1
    for y in range(S):
        for x in range(S):
            cov = 0
            for (dx, dy, r0) in puffs:
                ccx = cx + dx * (.6 + 1.6 * t); ccy = cy + dy * (.6 + 1.6 * t) - t * S * .12
                cov = max(cov, 1 - math.hypot(x + .5 - ccx, y + .5 - ccy) / (r0 * (.55 + 1.0 * t)))
            if cov > 0:
                a = dq(cov ** .7 * fade * .95, x, y, 4)
                if a:
                    sh = max(0, min(1, .5 + ((cx - x) + (cy - y)) / (S * .7)))
                    c.px(x, y, (*_mixc((150, 134, 112), (226, 212, 186), sh), a))
    return c


def chunk(kind, v, rot, S=8):
    rng = np.random.default_rng(v * 13 + (7 if kind == 'wood' else 3))
    c = Canvas(S, S); cx = cy = S / 2 - .5
    if kind == 'wood':
        L = 3 + (v % 3); pts = [(cx - L, cy - .6), (cx + L, cy - .6), (cx + L, cy + .6 + (v % 2)), (cx - L, cy + .6 + (v % 2))]
        ramp = [P['wood2'], P['wood3'], P['wood4'], rgb('#e8c890')]
    else:
        n = 6; R = 2.2 + (v % 3) * .5
        pts = [(cx + math.cos(a) * R * rng.uniform(.65, 1.0), cy + math.sin(a) * R * rng.uniform(.65, 1.0)) for a in np.linspace(0, 6.283, n, endpoint=False)]
        ramp = [P['st2'], P['st3'], P['st4'], P['st5']]
    m = _poly_mask(S, S, _rot(pts, math.radians(rot), cx, cy))
    ys, xs = np.nonzero(m)
    for y, x in zip(ys, xs):
        t = ((cx - x) + (cy - y)) / (S * .5) * .5 + .5
        c.px(x, y, ramp[int(max(0, min(3, t * 4)))])
    c.outline(P['ink'])
    return c


def burst(kind, f, n=6, S=40):
    c = dust(S, f, n, 5 if kind == 'stone' else 6)
    t = f / (n - 1); rng = np.random.default_rng(11 if kind == 'stone' else 12)
    for k in range(9):
        ang = rng.uniform(0, 6.283); sp = rng.uniform(.5, 1.0)
        x = S / 2 + math.cos(ang) * sp * t * S * .46; y = S / 2 + math.sin(ang) * sp * t * S * .46 - 3 * t + 9 * t * t
        ch = chunk(kind, k, (k * 40 + f * 35) % 180)
        if t < .92: c.blit(ch, int(x) - 4, int(y) - 4)
    return c


def rubble(S, kind, v):
    c = Canvas(S, S); rng = np.random.default_rng(v * 31 + S + (5 if kind != 'stone' else 0))
    for y in range(S):                                                      # dust base
        for x in range(S):
            d = math.hypot(x + .5 - S / 2, y + .5 - S / 2) / (S / 2)
            a = dq(max(0, 1 - d) * .45, x, y, 3)
            if a: c.px(x, y, (*((120, 108, 92) if kind != 'burnt' else (40, 36, 34)), a))
    n = {'stone': 9, 'wood': 7, 'burnt': 6}[kind] * (S // 16)
    for k in range(n):
        x, y = int(rng.uniform(1, S - 8)), int(rng.uniform(1, S - 8))
        ch = chunk('wood' if kind != 'stone' else 'stone', int(rng.integers(0, 9)), float(rng.uniform(0, 180)))
        if kind == 'burnt':
            for yy in range(ch.h):
                for xx in range(ch.w):
                    if ch.a[yy, xx, 3] == 255 and tuple(ch.a[yy, xx, :3]) != tuple(P['ink'][:3]): ch.a[yy, xx, :3] = _mixc(tuple(ch.a[yy, xx, :3]), (28, 22, 20), .8)
        c.blit(ch, x, y)
    if kind == 'burnt':
        for k in range(5): c.px(int(rng.uniform(2, S - 2)), int(rng.uniform(2, S - 2)), P['fire3'] if k % 2 else P['fire4'])
    return c


def damage(cell, pal, stage, seed):
    """Raster damage state: cracks, chips, missing blocks and finally a rubble breach (stage 1..3)."""
    m = masks(cell); body = m['stone'] | m['wood']
    if body.sum() < 20: return cell
    wood = m['wood'].sum() > m['stone'].sum()
    out = cell.copy(); h, w = body.shape; rng = np.random.default_rng(seed * 7 + stage)
    dark = (34, 26, 22) if wood else (30, 30, 38)
    for (x, y) in _walk(rng, body, [0, 3, 6, 5][stage], 9 + 4 * stage):
        out[y, x, :3] = (46, 30, 20) if wood else pal.step(tuple(int(v) for v in cell[y, x, :3]), -3)
    for _ in range([0, 2, 5, 3][stage]):                                                      # chips
        x, y = int(rng.integers(1, w - 2)), int(rng.integers(1, h - 2))
        if body[y, x] and body[y + 1, x + 1]:
            for dx, dy in ((0, 0), (1, 0), (0, 1), (1, 1)) if rng.random() < .6 else ((0, 0), (1, 0)):
                if body[min(h - 1, y + dy), min(w - 1, x + dx)]: out[y + dy, x + dx, :3] = dark
    if stage >= 2:                                                                            # broken-out hole + rubble
        base = tuple(int(v) for v in np.median(cell[body][:, :3], axis=0))
        ys, xs = np.nonzero(body)
        k = int(rng.integers(len(xs))); cx, cy = float(xs[k]), float(ys[k])
        r = 4.2 if stage == 2 else min(w, h) * .30
        Nn = tnoise(w, h, max(4, min(w, h) // 4), seed + 31)
        yy, xx = np.mgrid[0:h, 0:w]
        hole = (np.hypot(xx - cx, yy - cy) + (Nn - .5) * r * 1.1 < r) & body
        edge = hole & ~ndimage.binary_erosion(hole)
        for y, x in zip(*np.nonzero(hole)):
            if edge[y, x]:
                out[y, x, :3] = (232, 202, 150) if wood else pal.step(base, 1)                    # broken face
            else:
                dep = hsh(x, y, seed) * .4 + (y - cy) / (2 * r) * .4 + .3
                out[y, x, :3] = ((54, 36, 26), (36, 24, 18), (22, 16, 14))[int(max(0, min(2, dep * 3)))] if wood else ((64, 52, 44), (46, 38, 34), (30, 26, 26))[int(max(0, min(2, dep * 3)))]
        for y in range(1, h):                                                                      # shadow under the upper lip
            for x in range(w):
                if hole[y, x] and not hole[y - 1, x] and body[y - 1, x] is not None: pass
        nch = 2 if stage == 2 else 5
        for q in range(nch):                                                                       # rubble chunks inside / below the hole
            ch = chunk('wood' if wood else 'stone', int(rng.integers(0, 9)), float(rng.uniform(0, 180)))
            px_ = int(cx + rng.uniform(-r * .7, r * .7)) - 4; py_ = int(cy + r * rng.uniform(.1, .7)) - 4
            for yy2 in range(ch.h):
                for xx2 in range(ch.w):
                    X, Y = px_ + xx2, py_ + yy2
                    if 0 <= X < w and 0 <= Y < h and ch.a[yy2, xx2, 3] == 255 and (body[Y, X] or hole[Y, X]): out[Y, X, :3] = ch.a[yy2, xx2, :3]
        for q in range(int(r * 1.5)):                                                              # fine debris at the foot of the hole
            X, Y = int(cx + rng.uniform(-r, r)), int(cy + r * rng.uniform(.5, 1.15))
            if 0 <= X < w and 0 <= Y < h and body[Y, X] and not hole[Y, X]:
                out[Y, X, :3] = (150, 110, 70) if wood else pal.step(base, int(rng.choice([-2, -1, 0, 1])))
    if stage >= 2:                                                                                # soot patches
        N = tnoise(w, h, max(4, min(w, h) // 3), seed + 21)
        for y, x in zip(*np.nonzero(body)):
            if N[y, x] > .74 and rng.random() < .55: out[y, x, :3] = (np.array(out[y, x, :3], float) * .74).astype(np.uint8)
    return out


# ================================================================================ gate animation
def gate_anim(closed, opened, p):
    d = (closed != opened).any(-1)
    ys, xs = np.nonzero(d)
    if len(xs) == 0: return closed.copy()
    x0, x1, y0, y1 = xs.min(), xs.max(), ys.min(), ys.max(); xm = (x0 + x1 + 1) // 2
    out = opened.copy()
    for (a, b, anchor) in ((x0, xm, 'l'), (xm, x1 + 1, 'r')):
        leaf = closed[y0:y1 + 1, a:b]; wl = b - a; nw = int(round(wl * (1 - p)))
        if nw <= 0: continue
        idx = (np.arange(nw) * wl / nw).astype(int); sq = leaf[:, idx]
        if nw < wl: sq = sq.copy(); sq[..., :3] = (sq[..., :3] * (.82 + .18 * (nw / wl))).astype(np.uint8)       # swinging leaf gets darker
        xs0 = a if anchor == 'l' else b - nw
        out[y0:y1 + 1, xs0:xs0 + nw] = sq
    return out


# ================================================================================ faction wall styles
STYLE_RAMPS = {
    'magic': [(30, 22, 62), (46, 34, 92), (66, 50, 126), (92, 72, 164), (128, 104, 204), (176, 152, 236)],
    'sand': [(112, 86, 52), (146, 114, 70), (178, 144, 92), (206, 174, 118), (228, 200, 144), (244, 224, 176)],
}
BRICK = [(96, 44, 38), (128, 60, 46), (154, 76, 52), (178, 94, 62), (200, 118, 80)]
RUNES = [['..X..', '.XXX.', 'X.X.X', '..X..', 'X.X.X', '.XXX.', '..X..'], ['XXXXX', '..X..', '.XXX.', 'X.X.X', '.XXX.', '..X..', 'XXXXX'],
         ['X...X', '.X.X.', '..X..', 'XXXXX', '..X..', '.X.X.', 'X...X']]
CYAN = (96, 232, 255)


def restyle(cell, style, seed, rune=True):
    m = masks(cell); st = m['stone']; out = cell.copy(); h, w = st.shape
    for y, x in zip(*np.nonzero(st)):
        l = m['l'][y, x]
        if style == 'brick':
            row = y // 4; bx = (x + (row % 2) * 4) % 8
            if y % 4 == 3 or bx == 7:
                col = _mixc((150, 134, 118), (206, 190, 170), max(0, min(1, (l - .35) / .6)))
            else:
                base = 1 + int(hsh(x // 8 + (row % 2), row, seed) * 2.99) % 3
                col = BRICK[max(0, min(4, base + int(round((l - .66) * 5))))]
        else:
            ramp = STYLE_RAMPS[style]; col = ramp[int(max(0, min(5.99, (l - .30) / .62 * 6)))]
        out[y, x, :3] = col
    if style == 'magic' and rune and st.sum() > w * h * .5:
        g = RUNES[seed % 3]; ox, oy = w // 2 - 2, h // 2 - 3
        if all(st[min(h - 1, oy + j), min(w - 1, ox + i)] for j in range(7) for i in range(5)):
            for j, row in enumerate(g):
                for i, ch in enumerate(row):
                    if ch == 'X': out[oy + j, ox + i, :3] = CYAN
    return out


def rune_glow(S, f, n=4, seed=0):
    c = Canvas(S, S); g = 1.0 if f % 4 in (1, 2) else .55 if f % 4 == 0 else .75
    cx, cy = S // 2, S // 2
    for y in range(S):
        for x in range(S):
            d = math.hypot(x - cx + .5, y - cy + .5) / 9.0
            if d < 1:
                a = dq((1 - d) ** 1.6 * .5 * g, x, y, 4)
                if a: c.px(x, y, (96, 200, 255, a))
    for j, row in enumerate(RUNES[seed % 3]):
        for i, ch in enumerate(row):
            if ch == 'X': c.px(cx - 2 + i, cy - 3 + j, (200, 250, 255, int(255 * (.6 + .4 * g))))
    return c


# ================================================================================ architecture overlays
GRAYR = [rgb('#6c6a72'), rgb('#908e98'), rgb('#b4b2bc'), rgb('#d6d4de')]


def window(kind, lit=False):
    if kind == 'lancet':
        c = Canvas(8, 12)
        for y in range(12):
            for x in range(8):
                half = 2 if y >= 3 else (1 if y >= 1 else 0)
                if abs(x - 3.5) <= half + 1.5 and y < 11: c.px(x, y, GRAYR[2] if x < 4 else GRAYR[1])
                if abs(x - 3.5) <= half and 1 <= y < 10:
                    c.px(x, y, (255, 214, 120) if lit and y < 6 else (255, 184, 74) if lit else (34, 40, 66) if y < 6 else (22, 28, 50))
        c.vline(3, 3, 7, GRAYR[0] if not lit else (120, 80, 40)); c.hline(1, 11, 6, GRAYR[3]); c.hline(2, 10, 4, GRAYR[1])
        c.outline(P['ink']); return c
    if kind == 'shutter':
        c = Canvas(12, 10); c.rect(3, 1, 6, 8, GRAYR[0]); c.rect(4, 2, 4, 6, (255, 190, 80) if lit else (30, 38, 62)); c.hline(4, 5, 4, (110, 76, 40)); c.vline(6, 2, 6, (110, 76, 40))
        for s in (0, 9):
            c.rect(s, 1, 3, 8, P['wood3']); c.vline(s + 1, 1, 8, P['wood2']); c.px(s + (2 if s == 0 else 0), 4, P['gold3'])
        c.hline(2, 9, 8, GRAYR[3]); c.outline(P['ink']); return c
    c = Canvas(10, 10)
    for y in range(10):
        for x in range(10):
            d = math.hypot(x - 4.5, y - 4.5)
            if d < 4.8: c.px(x, y, GRAYR[2] if d > 3.6 else ((255, 200, 90) if lit else (60, 90, 140)))
            if d < 3.6 and (x + y) % 3 == 0: c.px(x, y, (120, 84, 44) if lit else (30, 40, 70))
    c.outline(P['ink']); return c


def door(kind, open_=False):
    c = Canvas(14, 16)
    for y in range(16):
        for x in range(14):
            half = 5 if y >= 5 else int(math.sqrt(max(0, 25 - (5 - y) ** 2)))
            if abs(x - 6.5) <= half + 1.5: c.px(x, y, GRAYR[2] if x < 7 else GRAYR[1])
    c.px(6, 1, GRAYR[3]); c.px(7, 1, GRAYR[3])
    for y in range(3, 16):
        half = 4 if y >= 5 else int(math.sqrt(max(0, 16 - (5 - y) ** 2)))
        for x in range(int(6.5 - half), int(6.5 + half) + 1):
            if open_: c.px(x, y, _mixc((255, 190, 80), (120, 60, 30), (15 - y) / 12 * .6 + .2))
            else: c.px(x, y, P['wood3'] if (x + 1) % 3 else P['wood2'])
    if not open_:
        if kind == 'banded':
            for y in (6, 11): c.hline(2, y, 9, (74, 78, 92)); [c.px(x, y, (150, 156, 170)) for x in (3, 6, 9)]
        c.vline(6, 3, 13, P['wood0']); c.px(5, 9, P['gold3']); c.px(7, 9, P['gold3'])
    c.hline(1, 15, 12, GRAYR[0]); c.outline(P['ink']); return c


ROOF_RAMPS = {'clay': [(112, 50, 38), (150, 68, 48), (184, 92, 60), (212, 122, 82)], 'slate': [(58, 64, 80), (84, 92, 112), (112, 122, 144), (146, 156, 176)],
              'thatch': [(132, 104, 48), (170, 140, 68), (204, 172, 92), (230, 202, 124)], 'shingle': [(70, 46, 30), (98, 66, 42), (126, 88, 56), (156, 114, 74)],
              'blue': [(24, 54, 128), (36, 76, 168), (56, 104, 200), (96, 142, 228)], 'copper': [(30, 96, 78), (44, 130, 104), (74, 164, 130), (120, 200, 160)]}


def roof_tile(mat, variant, seed=1):
    """Seamless 16x16 roof pattern. variant: 0 new, 1 worn, 2 mossy."""
    c = Canvas(16, 16); R = ROOF_RAMPS[mat]
    for y in range(16):
        r = y % 4; row = y // 4
        for x in range(16):
            cx = (x + (row % 2) * 4) % 8; sid = ((x + (row % 2) * 4) // 8 + row * 2) % 8
            base = 1 + int(hsh(sid, row, seed) * 2.99) % 3
            if mat == 'thatch': base = 1 + int(hsh(x // 2, y, seed) * 2.99) % 3; 
            idx = base - (1 if r == 3 else 0) + (1 if r == 0 and cx < 6 else 0)
            if cx == 7 and mat != 'thatch': idx -= 1
            if variant == 1 and hsh(x, y, seed + 4) < .10: idx += int(hsh(x, y, seed + 5) * 3) - 1
            c.px(x, y, R[max(0, min(3, idx))])
    if variant == 2:
        N = tnoise(16, 16, 4, seed + 9)
        for y in range(16):
            for x in range(16):
                if N[y, x] > .62 and hsh(x, y, seed + 2) < .7: c.px(x, y, MOSS[1 + int(hsh(x, y, seed + 6) * 3) % 3])
    return c


# ================================================================================ flora
def _ramp_from(cell, n=5):
    m = masks(cell); cols = np.unique(cell[m['green']][:, :3], axis=0)
    cols = sorted([tuple(int(v) for v in c) for c in cols], key=_lum)
    if len(cols) < n: return [(34, 80, 40), (46, 104, 50), (66, 134, 62), (96, 164, 78), (130, 192, 98)]
    return [cols[int(i * (len(cols) - 1) / (n - 1))] for i in range(n)]


def leafy(W, H, rng, ramp, blobs, outline=True, light=(-.55, -.65), spec=None):
    """Canopy from overlapping discs, sphere-shaded from the upper left, with clump texture and an ink outline."""
    c = Canvas(W, H); idx = np.full((H, W), -1.0); cx, cy = W / 2, H / 2
    cen = []
    for k in range(blobs):
        a = rng.uniform(0, 6.283); r = rng.uniform(.10, .17) * min(W, H); R = rng.uniform(.27, .33) * min(W, H) + 1.5
        cen.append((cx + math.cos(a) * r, cy + math.sin(a) * r, R))
    cen[0] = (cx, cy, .40 * min(W, H))
    top = np.zeros((H, W), int) - 1
    for k, (bx, by, R) in enumerate(cen):
        for y in range(H):
            for x in range(W):
                d = math.hypot(x + .5 - bx, y + .5 - by)
                if d < R:
                    nx, ny = (x + .5 - bx) / R, (y + .5 - by) / R; nz = math.sqrt(max(0, 1 - nx * nx - ny * ny))
                    L = -(nx * light[0] + ny * light[1]) * .7 + nz * .55
                    if idx[y, x] < 0 or d / R < .9: idx[y, x] = L
    m = idx >= 0
    for y in range(H):
        for x in range(W):
            if not m[y, x]: continue
            t = max(0, min(.999, idx[y, x] * .9 + .38)) * len(ramp)
            t += (BAYER[y % 4, x % 4] - .5) * .9 + (hsh(x, y, 3) - .5) * .5
            c.px(x, y, ramp[int(max(0, min(len(ramp) - 1, t)))])
    if outline: c.outline(P['ink'])
    return c


def tree_variant(kind, ramp, seed):
    rng = np.random.default_rng(seed)
    if kind == 'oak2': return leafy(24, 24, rng, ramp, 6)
    if kind == 'birch':
        c = leafy(22, 22, rng, [_mixc(r, (190, 200, 80), .35) for r in ramp], 5)
        for k in range(10): c.px(int(rng.uniform(5, 17)), int(rng.uniform(5, 17)), (236, 236, 222)) if c.a[int(rng.uniform(5, 17)), 11, 3] else None
        return c
    if kind == 'apple':
        c = leafy(22, 22, rng, ramp, 5)
        for k in range(9):
            x, y = int(rng.uniform(4, 18)), int(rng.uniform(4, 18))
            if c.a[y, x, 3] == 255 and tuple(c.a[y, x, :3]) != tuple(P['ink'][:3]): c.px(x, y, (220, 52, 52)); c.px(x + 1, y, (150, 30, 40)) if c.a[y, x + 1, 3] == 255 else None
        return c
    if kind in ('pine_s', 'pine_l'):
        S = 16 if kind == 'pine_s' else 22; c = Canvas(S, S); cx = cy = S / 2
        pr = [_mixc(r, (10, 40, 40), .45) for r in ramp]
        for y in range(S):
            for x in range(S):
                a = math.atan2(y + .5 - cy, x + .5 - cx); d = math.hypot(x + .5 - cx, y + .5 - cy)
                R = S * .46 * (.62 + .38 * abs(math.cos(a * 4 + .4))) 
                if d < R:
                    t = .55 - (((x - cx) + (y - cy)) / S) * .8 + (1 - d / R) * .45 + (hsh(x, y, 4) - .5) * .25 + (BAYER[y % 4, x % 4] - .5) * .5
                    c.px(x, y, pr[int(max(0, min(4, t * 5)))])
        c.outline(P['ink']); return c
    if kind == 'willow':
        c = leafy(26, 24, rng, [_mixc(r, (170, 200, 90), .25) for r in ramp], 5)
        for x in range(3, 23, 2):
            ln = int(rng.integers(3, 7)); y0 = 16 + int(rng.integers(0, 3))
            for k in range(ln):
                if c.a[y0, x, 3]: c.px(x, y0 + k, ramp[2 if k % 2 else 3]) if y0 + k < 24 else None
        c.outline(P['ink']); return c
    if kind == 'dead':
        c = Canvas(20, 20)
        for (a0) in (-2.3, -1.2, -.4, .5, 1.6, 2.5):
            x, y, a = 10, 10, a0
            for k in range(int(rng.integers(5, 9))):
                c.px(int(x), int(y), P['wood2'] if k % 2 else P['wood3']); x += math.cos(a) * 1.2; y += math.sin(a) * 1.2; a += rng.uniform(-.35, .35)
        for k in range(5): c.px(int(rng.uniform(3, 17)), int(rng.uniform(3, 17)), (150, 120, 60)) if rng.random() < .5 else None
        c.outline(P['ink']); return c


def bush_variant(kind, ramp, seed):
    rng = np.random.default_rng(seed)
    if kind in ('berry', 'blue', 'flower', 'heather'):
        c = leafy(16, 14, rng, ramp, 4)
        dots = {'berry': ((222, 48, 52), (150, 26, 40)), 'blue': ((70, 100, 220), (36, 52, 140)), 'flower': ((244, 140, 190), (255, 220, 236)), 'heather': ((170, 90, 200), (110, 56, 150))}[kind]
        for k in range(8):
            x, y = int(rng.uniform(3, 13)), int(rng.uniform(3, 11))
            if c.a[y, x, 3] == 255 and tuple(c.a[y, x, :3]) != tuple(P['ink'][:3]): c.px(x, y, dots[0]); c.px(x, y + 1, dots[1]) if c.a[y + 1, x, 3] == 255 else None
        return c
    if kind == 'thorn':
        c = leafy(16, 14, rng, [_mixc(r, (60, 50, 30), .5) for r in ramp], 4)
        for k in range(10):
            a = k * .63; x, y = int(8 + math.cos(a) * 7), int(7 + math.sin(a) * 6)
            if 0 <= x < 16 and 0 <= y < 14: c.px(x, y, (200, 190, 150))
        return c
    c = Canvas(16, 14)                                       # fern
    for k in range(9):
        a = -3.14 + k * .4; x, y = 8.0, 12.0
        for i in range(7):
            c.px(int(x), int(y), ramp[2 + (i % 2)] if i < 6 else ramp[4]); x += math.cos(a) * 1.0; y += math.sin(a) * 1.0 - .08 * i * (1 if abs(math.cos(a)) > .5 else 0)
    c.outline(P['ink']); return c


def flower(color, size, v):
    cols = {'white': ((246, 246, 240), (214, 214, 206)), 'yellow': ((255, 220, 70), (214, 164, 40)), 'red': ((226, 56, 60), (160, 30, 44)),
            'blue': ((90, 130, 240), (56, 86, 180)), 'purple': ((178, 96, 220), (120, 60, 160))}[color]
    S = 8 if size == 0 else 12; c = Canvas(S, S); rng = np.random.default_rng(v * 5 + size)
    for k in range(3 if size == 0 else 5):
        x, y = int(rng.uniform(1, S - 2)), int(rng.uniform(S * .45, S - 2))
        for yy in range(y, S - 1): c.px(x, yy, (60, 118, 56))
        c.px(x, y - 1, cols[0]); c.px(x - 1, y, cols[0]) if x > 0 else None; c.px(x + 1, y, cols[0]) if x < S - 1 else None; c.px(x, y, cols[1])
    return c


def tuft(kind, v):
    S = 8; c = Canvas(S, S); rng = np.random.default_rng(v + 3 + (50 if kind == 'dry' else 0))
    cols = [(46, 110, 48), (72, 150, 62), (118, 190, 88)] if kind == 'green' else [(120, 98, 44), (168, 140, 62), (210, 182, 96)]
    for k in range(5):
        x = 1 + k + int(rng.integers(-0, 1)); ln = int(rng.integers(3, 7))
        for i in range(ln): c.px(min(S - 1, max(0, x + (i // 3) * (1 if k > 2 else -1))), S - 1 - i, cols[min(2, i // 2)])
    return c


def mushroom(kind):
    c = Canvas(8, 8)
    cap = (214, 56, 52) if kind == 'red' else (160, 112, 70)
    for y in range(2, 5):
        for x in range(1, 7):
            if (x - 3.5) ** 2 / 9 + (y - 4) ** 2 / 4 < 1: c.px(x, y, cap)
    c.rect(3, 5, 2, 3, (236, 226, 200)); c.px(3, 3, (246, 246, 240)) if kind == 'red' else None; c.px(5, 4, (246, 246, 240)) if kind == 'red' else None
    c.outline(P['ink']); return c


def reeds(v):
    c = Canvas(8, 16); rng = np.random.default_rng(v + 9)
    for k in range(4):
        x = 1 + k * 2 + int(rng.integers(0, 2)); top = int(rng.integers(1, 6))
        for y in range(top, 16): c.px(x, y, (82, 128, 62) if y % 3 else (110, 160, 80))
        for y in range(top, top + 3): c.px(x, y, (112, 70, 40)); c.px(x + 1, y, (80, 48, 30)) if x < 7 else None
    return c


def lily(v):
    c = Canvas(12, 10)
    for y in range(10):
        for x in range(12):
            d = math.hypot((x - 5.5) / 5.5, (y - 4.5) / 4.5)
            if d < 1 and not (x > 5 and abs(y - 4.5) < 1 and x > 6 - 0): c.px(x, y, (60, 140, 70) if d > .55 else (90, 178, 90))
    if v: c.px(5, 4, (250, 190, 220)); c.px(4, 4, (255, 226, 240)); c.px(6, 4, (255, 226, 240)); c.px(5, 3, (255, 226, 240))
    c.outline((20, 50, 40)); return c


def sway(cv, k, amp=1.0):
    s = [0, 1, 0, -1][k % 4] * amp
    out = Canvas(cv.w + 2, cv.h)
    for y in range(cv.h):
        dx = int(round(s * (1 - y / max(1, cv.h - 1)) ** 1.4)) + 1
        for x in range(cv.w):
            out.a[y, x + dx] = cv.a[y, x]
    return out


def obj_boulder(S=32, seed=1):
    rng = np.random.default_rng(seed); c = Canvas(S, S - 4)
    ramp = [rgb('#4c4a54'), rgb('#6c6a74'), rgb('#908e98'), rgb('#b4b2bc'), rgb('#d6d4de')]
    cx, cy = S / 2, (S - 4) / 2 + 1
    for y in range(S - 4):
        for x in range(S):
            d = math.hypot((x + .5 - cx) / (S * .46), (y + .5 - cy) / (S * .36))
            if d < 1:
                nx, ny = (x + .5 - cx) / (S * .46), (y + .5 - cy) / (S * .36); nz = math.sqrt(max(0, 1 - d * d))
                L = -(nx * -.55 + ny * -.65) * .6 + nz * .6 + (hsh(x, y, seed) - .5) * .25
                c.px(x, y, ramp[int(max(0, min(4, (L * .9 + .25) * 5)))])
                if tnoise(S, S, 4, seed)[min(S - 1, y), x] > .78 and y < S * .5: c.px(x, y, MOSS[1])
    for (x, y) in _walk(rng, c.a[..., 3] == 255, 2, 9): c.px(x, y, ramp[0])
    c.outline(P['ink']); return c


def obj_mound(S=32, seed=1):
    c = Canvas(S, 22)
    for y in range(22):
        for x in range(S):
            d = ((x + .5 - S / 2) / (S * .48)) ** 2 + ((y + .5 - 13) / 10.5) ** 2
            if d < 1:
                nx, ny = (x + .5 - S / 2) / (S * .48), (y + .5 - 13) / 10.5; nz = math.sqrt(max(0, 1 - d))
                L = (nx * .55 + ny * .65) * -.6 + nz * .6
                grass = y < 14 + (hsh(x, 0, seed) - .5) * 4
                ramp = [(44, 100, 46), (62, 130, 56), (92, 162, 72), (128, 192, 92)] if grass else [(70, 48, 32), (96, 66, 42), (124, 88, 56), (150, 110, 70)]
                c.px(x, y, ramp[int(max(0, min(3, (L * .85 + .3) * 4 + (BAYER[y % 4, x % 4] - .5) * .8)))])
    c.outline(P['ink']); return c


def obj_log(S=32):
    c = Canvas(S, 12)
    for y in range(1, 11):
        for x in range(2, S - 1):
            t = (y - 1) / 9
            col = [P['wood4'], P['wood3'], P['wood2'], P['wood1']][int(min(3, t * 4))]
            if hsh(x // 4, y, 5) < .1: col = P['wood2']
            c.px(x, y, col)
    for y in range(1, 11):
        for x in range(0, 4):
            d = math.hypot((x - 1.5) / 2.2, (y - 5.5) / 4.8)
            if d < 1: c.px(x, y, P['wood5'] if int(d * 3) % 2 == 0 else (200, 160, 100))
    c.outline(P['ink']); return c


def obj_thicket(S=24, ramp=None):
    rng = np.random.default_rng(4); r = [_mixc(x, (30, 40, 24), .45) for x in ramp]
    c = leafy(S, S - 2, rng, r, 7)
    for k in range(18):
        a = k * .35; x, y = int(S / 2 + math.cos(a) * (S * .46)), int((S - 2) / 2 + math.sin(a) * (S * .42))
        if 0 <= x < S and 0 <= y < S - 2: c.px(x, y, (206, 196, 150))
    return c


def obj_mudpit(S=32):
    c = Canvas(S, 22); N = tnoise(S, 22, 4, 7)
    for y in range(22):
        for x in range(S):
            d = ((x + .5 - S / 2) / (S * .48)) ** 2 + ((y + .5 - 11) / 9.5) ** 2 + (N[y, x] - .5) * .5
            if d < 1:
                rim = d > .72
                col = (86, 60, 40) if rim else (52, 36, 26) if d > .4 else (40, 28, 20)
                if not rim and hsh(x, y, 2) < .06: col = (118, 128, 146)
                c.px(x, y, col)
    c.outline((30, 22, 18)); return c


# ================================================================================ terrain detail decals
def blob_mask(S, seed, rad=.40, rough=.18):
    N = tnoise(S, S, 4, seed)
    yy, xx = np.mgrid[0:S, 0:S]
    d = np.hypot((xx + .5 - S / 2) / (S * rad * 2), (yy + .5 - S / 2) / (S * rad * 2)) * 2 + (N - .5) * rough * 4
    return d < 1, d


def mud_patch(v, S=16):
    m, d = blob_mask(S, v * 7 + 1); c = Canvas(S, S)
    for y, x in zip(*np.nonzero(m)):
        rim = d[y, x] > .78
        col = (78, 54, 36) if rim else (54, 38, 26) if d[y, x] > .45 else (44, 30, 22)
        if not rim and hsh(x, y, v) < .07: col = (120, 130, 148)
        a = 255 if d[y, x] < .9 else dq(.5, x, y, 3)
        if a: c.px(x, y, (*col, a))
    return c


def puddle(v, f, S=16):
    m, d = blob_mask(S, v * 5 + 2, .38); c = Canvas(S, S)
    for y, x in zip(*np.nonzero(m)):
        rim = d[y, x] > .8
        col = (96, 76, 58) if rim else _mixc((98, 138, 178), (170, 204, 228), max(0, min(1, 1 - (y / S) * 1.2 + (hsh(x, y, v) - .5) * .2)))
        c.px(x, y, col)
    ys, xs = np.nonzero(m)
    if len(xs):
        cx, cy = int(xs.mean()), int(ys.mean()); r = 1 + f
        for a in np.linspace(0, 6.283, 14, endpoint=False):
            x, y = int(cx + math.cos(a) * r * 1.4), int(cy + math.sin(a) * r * .8)
            if 0 <= x < S and 0 <= y < S and m[y, x]: c.px(x, y, (220, 238, 250, int(255 * (1 - f / 4))))
    return c


def crack_decal(v, S=16):
    rng = np.random.default_rng(v * 3 + 1); c = Canvas(S, S); full = np.ones((S, S), bool)
    for (x, y) in _walk(rng, full, 2, 12, down=False): c.px(x, y, (72, 52, 34, 230))
    for (x, y) in _walk(rng, full, 1, 7): c.px(x, y, (98, 74, 50, 200))
    return c


def wet_spot(v, S=16):
    m, d = blob_mask(S, v * 9 + 4, .42, .22); c = Canvas(S, S)
    for y, x in zip(*np.nonzero(m)):
        a = dq((1 - d[y, x]) ** .6 * .5, x, y, 3)
        if a: c.px(x, y, (20, 30, 48, a))
        if hsh(x, y, v) < .03: c.px(x, y, (200, 220, 236, 220))
    return c


def footprints(v, S=16):
    c = Canvas(S, S)
    for (x, y) in ((4, 3 + v), (9, 9 + v)):
        c.rect(x, y, 3, 5, (60, 44, 32, 170)); c.rect(x, y + 6, 3, 2, (60, 44, 32, 150)); c.px(x + 1, y + 1, (90, 70, 52, 120))
    return c


def ruts(v, S=16):
    c = Canvas(S, S)
    for y in range(S):
        for x in ((4, 5) if v == 0 else (3, 12)):
            c.px(x, y, (66, 46, 32, 190)); c.px(x + 1, y, (120, 92, 64, 150)) if x + 1 < S else None
        if v == 0:
            for x in (10, 11): c.px(x, y, (66, 46, 32, 190))
    return c


# ================================================================================ weather FX
def snowflake(size, f):
    S = {1: 3, 2: 5, 3: 7}[size]; c = Canvas(S, S); a = [255, 220, 255, 190][f % 4]; m = S // 2
    c.px(m, m, (255, 255, 255, a))
    if size >= 2:
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)): c.px(m + dx, m + dy, (230, 240, 255, a // 2 + 40))
    if size == 3:
        for dx, dy in ((2, 0), (-2, 0), (0, 2), (0, -2), (1, 1), (-1, -1), (1, -1), (-1, 1)): c.px(m + dx, m + dy, (220, 232, 255, a // 3 + 30))
    return c


def leaf(color, rot):
    cols = {'orange': ((224, 120, 32), (170, 80, 24)), 'red': ((200, 52, 40), (140, 30, 32)), 'yellow': ((236, 200, 60), (190, 150, 40)), 'brown': ((150, 104, 56), (104, 68, 36))}[color]
    c = Canvas(7, 7); m = _poly_mask(7, 7, _rot([(1, 3), (3, 1.2), (5.5, 3), (3, 4.8)], math.radians(rot * 45), 3, 3))
    for y, x in zip(*np.nonzero(m)): c.px(x, y, cols[0] if (x + y) % 3 else cols[1])
    return c


def mote(i):
    S = [3, 4, 5][i]; c = Canvas(S, S)
    for y in range(S):
        for x in range(S):
            d = math.hypot(x + .5 - S / 2, y + .5 - S / 2) / (S / 2)
            if d < 1: c.px(x, y, (226, 208, 170, dq((1 - d) * .8, x, y, 3)))
    return c


def rain(i):
    L = [6, 9, 12][i]; c = Canvas(4, L + 1)
    for k in range(L): c.px(min(3, k // 4), k, (190, 214, 240, 70 + int(130 * k / L)))
    return c


def splash(f):
    c = Canvas(9, 5); r = 1 + f
    for a in np.linspace(0, 6.283, 12, endpoint=False):
        x, y = int(4 + math.cos(a) * r * 1.1), int(2.5 + math.sin(a) * r * .5)
        if 0 <= x < 9 and 0 <= y < 5: c.px(x, y, (214, 232, 248, int(220 * (1 - f / 4))))
    return c


def fog_puff(v):
    c = Canvas(40, 18); N = tnoise(40, 18, 6, v + 20)
    for y in range(18):
        for x in range(40):
            prof = math.exp(-(((y - 9) / 6.5) ** 2 + ((x - 20) / 16.0) ** 2))
            a = dq(prof * max(0, N[y, x] - .2) * 1.2, x, y, 4)
            if a: c.px(x, y, (214, 220, 232, min(a, 150)))
    return c


def snow_layer(v, S=16):
    N = tnoise(S, S, 8, v * 3 + 5); c = Canvas(S, S)
    for y in range(S):
        for x in range(S):
            cov = N[y, x]
            if cov > .30:
                top = N[(y + 1) % S, (x + 1) % S] < N[y, x]
                col = (246, 250, 255) if top else (206, 220, 240) if N[y, x] < .5 else (232, 240, 252)
                c.px(x, y, (*col, 255 if cov > .42 else dq(.6, x, y, 3)))
    return c


# ================================================================================ navigation markers
def _arrow_mask(dirn, S=16, scale=1.0):
    ang = {'E': 0, 'SE': 45, 'S': 90, 'SW': 135, 'W': 180, 'NW': 225, 'N': 270, 'NE': 315}[dirn]
    cx = cy = S / 2
    pts = [(cx + 4.5 * scale, cy), (cx - 2.5 * scale, cy - 4 * scale), (cx - .5 * scale, cy), (cx - 2.5 * scale, cy + 4 * scale)]
    return _poly_mask(S, S, _rot(pts, math.radians(ang), cx, cy))


def nav_arrow(dirn, S=16):
    c = Canvas(S, S); m = _arrow_mask(dirn, S)
    sh = np.zeros_like(m); sh[1:, 1:] = m[:-1, :-1]
    for y, x in zip(*np.nonzero(sh & ~m)): c.px(x, y, (0, 0, 0, 70))
    for y, x in zip(*np.nonzero(m)): c.px(x, y, (255, 255, 255, 120))
    return c


def nav_hint(dirn, f, S=16):
    c = Canvas(S, S); step = {'E': (1, 0), 'W': (-1, 0), 'S': (0, 1), 'N': (0, -1)}[dirn]
    for k in range(2):
        off = ((f * 4 + k * 8) % 16) - 8
        m = _arrow_mask(dirn, S, .75)
        m = np.roll(np.roll(m, off * step[0], axis=1), off * step[1], axis=0)
        a = int(150 * (1 - abs(off) / 8))
        for y, x in zip(*np.nonzero(m)): c.px(x, y, (255, 240, 180, a))
    return c


def nav_symbol(kind, S=16):
    c = Canvas(S, S)
    if kind == 'blocked':
        for i in range(3, 13):
            for dx in (0, 1): c.px(i + dx, i, (230, 60, 60, 190)); c.px(S - 1 - i - dx, i, (230, 60, 60, 190))
    elif kind == 'slow':
        for y in (4, 8, 12):
            for x in range(2, 14): c.px(x, y + int(round(math.sin(x * .9 + y) * 1.2)), (240, 170, 60, 180))
    elif kind in ('goal', 'spawn', 'waypoint'):
        col = {'goal': (90, 230, 120), 'spawn': (240, 90, 80), 'waypoint': (100, 200, 255)}[kind]
        for y in range(S):
            for x in range(S):
                d = math.hypot(x + .5 - S / 2, y + .5 - S / 2)
                if (6.5 > d > 5.0 and kind != 'waypoint') or d < (2.2 if kind != 'waypoint' else 3.2): c.px(x, y, (*col, 200))
    return c


def tile_with_marker(cell, dirn, f=None):
    """Ground tile with a subtle chevron: lighter fill + soft shadow, mixed from the tile's own colours."""
    out = cell.copy(); S = cell.shape[0]
    if f is None: m = _arrow_mask(dirn, S, .8)
    else:
        step = {'E': (1, 0), 'W': (-1, 0), 'S': (0, 1), 'N': (0, -1)}[dirn]; off = (f * 4) % 16 - 8
        m = np.roll(np.roll(_arrow_mask(dirn, S, .75), off * step[0], axis=1), off * step[1], axis=0)
    sh = np.zeros_like(m); sh[1:, 1:] = m[:-1, :-1]
    for y, x in zip(*np.nonzero(sh & ~m)): out[y, x, :3] = _mixc(tuple(cell[y, x, :3]), (24, 16, 8), .30)
    for y, x in zip(*np.nonzero(m)): out[y, x, :3] = _mixc(tuple(cell[y, x, :3]), (255, 246, 214), .38)
    return out
