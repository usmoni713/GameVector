"""Raster post-processing for the shipped building / landscape atlases (colour-agnostic, palette-preserving).

Buildings.docx : stone pores, moss, cracks, stains, lichen, ivy; roof shingle relief; wood grain / knots / patina;
                 aged variants; damage stages; faction restyles (brick, magic, sandstone); gate animation.
Landscape.docx : normal maps (tileable for ground tiles), autumn + winter sets, wet / mud / cracked ground.
"""
import colorsys
import numpy as np
from scipy import ndimage
from .upgrade import hsh
from .units_post import Palette, _lum, _hsv

MOSS = [(48, 88, 42), (70, 118, 54), (100, 150, 68), (134, 176, 86)]
LICHEN = (188, 186, 130)
IVY = [(30, 62, 34), (44, 92, 46), (68, 128, 58), (104, 168, 76)]
VINE = (52, 66, 36)


def tnoise(w, h, cell, seed):
    """Periodic (wrap-around) value noise 0..1 - safe for seamless tiles."""
    gw, gh = max(1, w // cell), max(1, h // cell)
    g = np.array([[hsh(i, j, seed) for i in range(gw)] for j in range(gh)])
    yy, xx = np.mgrid[0:h, 0:w]
    fx, fy = xx * gw / w, yy * gh / h
    x0, y0 = fx.astype(int) % gw, fy.astype(int) % gh; x1, y1 = (x0 + 1) % gw, (y0 + 1) % gh
    tx, ty = fx - np.floor(fx), fy - np.floor(fy); tx = tx * tx * (3 - 2 * tx); ty = ty * ty * (3 - 2 * ty)
    return g[y0, x0] * (1 - tx) * (1 - ty) + g[y0, x1] * tx * (1 - ty) + g[y1, x0] * (1 - tx) * ty + g[y1, x1] * tx * ty


def hsv_arrays(cell):
    rgb = cell[..., :3].astype(float) / 255
    mx, mn = rgb.max(-1), rgb.min(-1)
    sat = np.where(mx > 0, (mx - mn) / np.maximum(mx, 1e-6), 0)
    lum = 0.30 * rgb[..., 0] + 0.59 * rgb[..., 1] + 0.11 * rgb[..., 2]
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    d = np.maximum(mx - mn, 1e-6)
    h = np.where(mx == r, ((g - b) / d) % 6, np.where(mx == g, (b - r) / d + 2, (r - g) / d + 4)) * 60
    return h, sat, lum


def masks(cell):
    h, s, l = hsv_arrays(cell)
    op = cell[..., 3] == 255
    ink = op & (l < 0.13)
    stone = op & ~ink & (s < 0.16) & (l > 0.30) & (l < 0.96)
    wood = op & ~ink & (h >= 8) & (h <= 45) & (s >= 0.25) & (s <= 0.85) & (l < 0.62)
    green = op & (h >= 60) & (h <= 175) & (s > 0.22)
    blue = op & (h >= 185) & (h <= 255) & (s > 0.30)
    return dict(op=op, ink=ink, stone=stone, wood=wood, green=green, blue=blue, h=h, s=s, l=l)


def _walk(rng, mask, n, length, down=True):
    """Random-walk crack/vine paths constrained to `mask`; returns list of (x, y)."""
    h, w = mask.shape; pts = []
    ys, xs = np.nonzero(mask)
    if len(xs) == 0: return pts
    for _ in range(n):
        i = int(rng.integers(len(xs))); x, y = int(xs[i]), int(ys[i])
        dx = int(rng.choice([-1, 0, 1]))
        for k in range(length):
            if 0 <= x < w and 0 <= y < h and mask[y, x]: pts.append((x, y))
            r = rng.random()
            if r < .35: dx = int(rng.choice([-1, 0, 1]))
            x += dx; y += 1 if (down and r > .12) else int(rng.choice([0, 1]))
            if rng.random() < .15: x += int(rng.choice([-1, 1]))
    return pts


def masonry(cell, pal, seed, level=1):
    """pores, moss, lichen, stains, cracks on stone pixels.  level 1 = improved, 2 = aged."""
    m = masks(cell); st = m['stone']
    if st.sum() < 6: return cell
    out = cell.copy(); h, w = st.shape
    rng = np.random.default_rng(seed)
    N = tnoise(w, h, max(4, min(w, h) // 3), seed + 3)
    dark_nb = ndimage.maximum_filter(m['l'] < .52, size=3)
    thr = .90 if level == 1 else .69
    for y, x in zip(*np.nonzero(st)):
        col = tuple(int(v) for v in cell[y, x, :3]); hv = hsh(x, y, seed); hv2 = hsh(x + 9, y + 5, seed)
        if hv < (.035 if level == 1 else .06): out[y, x, :3] = pal.step(col, -1)                         # pores
        t = thr - (y / h) * .10 - (.06 if dark_nb[y, x] else 0)
        if N[y, x] > t and hv2 < .62:                                                                       # moss
            out[y, x, :3] = MOSS[min(3, int((hv * 7) % 4))] if hv2 < .5 else MOSS[1]
        elif level == 2 and N[y, x] < .14 and hv2 < .3: out[y, x, :3] = LICHEN                           # lichen
    streak = np.array([hsh(x // 2, 3, seed + 8) < (.12 if level == 1 else .24) for x in range(w)])      # rain streaks
    for y in range(h):
        for x in range(w):
            if st[y, x] and streak[x] and y < h * .7 and hsh(x, y, seed + 2) < .7 and tuple(out[y, x, :3]) not in MOSS:
                out[y, x, :3] = pal.step(tuple(int(v) for v in out[y, x, :3]), -1)
    n_cracks = (1 if rng.random() < .45 else 0) if level == 1 else int(rng.integers(2, 4))
    for (x, y) in _walk(rng, st & m['op'], n_cracks, int(rng.integers(7, 15)) if level == 1 else int(rng.integers(9, 20))):
        out[y, x, :3] = pal.step(tuple(int(v) for v in cell[y, x, :3]), -3)
    return out


def ivy(cell, pal, seed, density=.55):
    """Ivy creeping up from the lower edge and along the sides of stone surfaces."""
    m = masks(cell); st = m['stone'] | m['wood']
    if m['stone'].sum() < 12: return cell
    out = cell.copy(); h, w = st.shape; rng = np.random.default_rng(seed + 77)
    starts = [x for x in range(1, w - 1, 4) if rng.random() < density]
    leaf_pts = []
    for sx in starts:
        x, y = sx, h - 1
        while y > 0 and not st[y, x]: y -= 1
        for k in range(int(rng.integers(6, max(8, h // 2)))):
            if 0 <= x < w and 0 <= y < h and st[y, x]:
                out[y, x, :3] = VINE
                if k % 3 == 1: leaf_pts.append((x, y))
            y -= 1
            if rng.random() < .4: x += int(rng.choice([-1, 1]))
            if y < 1: break
    for (x, y) in leaf_pts:
        side = 1 if rng.random() < .5 else -1
        for (dx, dy, c) in ((side, 0, 1), (side, -1, 2), (2 * side, 0, 2), (0, -1, 3), (-side, 0, 1)):
            xx, yy = x + dx, y + dy
            if 0 <= xx < w and 0 <= yy < h and st[yy, xx]: out[yy, xx, :3] = IVY[c if rng.random() < .75 else 1]
    return out


def roof_relief(cell, pal, seed):
    """Shingle relief on saturated roof pixels (period divides the 16 px tile): catch-light on each shingle top,
    shadow under it, staggered joints."""
    m = masks(cell); h, s, l = m['h'], m['s'], m['l']
    roof = m['op'] & ~m['ink'] & (s > .30) & ~m['wood'] & (l > .16)
    out = cell.copy()
    for y, x in zip(*np.nonzero(roof)):
        r = y % 4; cx = (x + ((y // 4) % 2) * 3) % 6
        col = tuple(int(v) for v in cell[y, x, :3]); hv = hsh(x, y, seed)
        if r == 0 and cx < 4 and hv < .75: out[y, x, :3] = pal.step(col, 1)
        elif r == 3 and hv < .70: out[y, x, :3] = pal.step(col, -1)
        elif cx == 5 and r in (1, 2) and hv < .5: out[y, x, :3] = pal.step(col, -1)
    return out


def roof_moss(cell, pal, seed, thr=.7):
    m = masks(cell); roof = m['op'] & ~m['ink'] & (m['s'] > .25) & ~m['green']
    out = cell.copy(); h, w = roof.shape; N = tnoise(w, h, max(4, min(w, h) // 3), seed + 40)
    for y, x in zip(*np.nonzero(roof)):
        if N[y, x] > thr and hsh(x, y, seed) < .6: out[y, x, :3] = MOSS[1 + int(hsh(x, y, seed + 1) * 3) % 3]
    return out


def woodwork(cell, pal, seed, level=1):
    m = masks(cell); wd = m['wood']
    if wd.sum() < 6: return cell
    out = cell.copy(); h, w = wd.shape; N = tnoise(w, h, max(4, min(w, h) // 3), seed + 5)
    for y, x in zip(*np.nonzero(wd)):
        col = tuple(int(v) for v in cell[y, x, :3]); hv = hsh(x, y, seed)
        if hsh(x // 3, y, seed + 1) < .10 and hv < .8: out[y, x, :3] = pal.step(col, -1)                  # grain
        elif hv < .04: out[y, x, :3] = pal.step(col, 1)
        if N[y, x] > (.80 if level == 1 else .62) and hv < .6:                                                # silver patina
            g = _lum(col); out[y, x, :3] = (int(g * 255 * .85 + 20), int(g * 255 * .8 + 22), int(g * 255 * .78 + 22))
        if level == 2 and N[y, x] < .16 and hv < .35: out[y, x, :3] = MOSS[0]
    rng = np.random.default_rng(seed)
    for _ in range(int(rng.integers(0, 3))):                                                                  # knots
        x, y = int(rng.integers(1, w - 2)), int(rng.integers(1, h - 2))
        if wd[y, x] and wd[y, x + 1]:
            out[y, x, :3] = pal.step(tuple(int(v) for v in cell[y, x, :3]), -3); out[y, x + 1, :3] = pal.step(tuple(int(v) for v in cell[y, x, :3]), -2)
    return out


def improve(cell, pal, seed, level=1, kind='auto'):
    m = masks(cell)
    out = cell
    if m['stone'].sum() > 10: out = masonry(out, pal, seed, level)
    if m['wood'].sum() > 10: out = woodwork(out, pal, seed + 1, level)
    return out


# ------------------------------------------------------------------------------------------------ seasons
def _snow_ramp(l):
    ramp = [(120, 140, 176), (156, 176, 206), (196, 214, 234), (228, 238, 248), (250, 252, 255)]
    return ramp[int(max(0, min(4, (l - .25) / .6 * 4.99)))]


def autumn(cell, seed=0):
    out = cell.copy(); m = masks(cell)
    for y, x in zip(*np.nonzero(m['green'])):
        l = m['l'][y, x]; s = m['s'][y, x]; hv = hsh(x, y, seed)
        hue = (14 if hv < .22 else 28 if hv < .62 else 44) / 360.0
        if l < .28: hue = 18 / 360.0
        r, g, b = colorsys.hsv_to_rgb(hue, min(1, max(.55, s * 1.1)), min(1, l * 1.25 + .12))
        out[y, x, :3] = (int(r * 255), int(g * 255), int(b * 255))
    return out


def winter(cell, seed=0, foliage_snow=True, water='ice'):
    """Snow-covered ground, frozen water, frosted foliage with snow settling on the upper surfaces."""
    out = cell.copy(); m = masks(cell); h, w = m['op'].shape
    gr = m['green']; bl = m['blue']
    N0 = tnoise(w, h, max(4, min(w, h) // 2), seed + 9); has_alpha = (cell[..., 3] < 255).any()
    for y, x in zip(*np.nonzero(gr)):
        l = m['l'][y, x]; hv = hsh(x, y, seed)
        if has_alpha:                                    # upright sprite: snow on the lit / upper parts, frosted dark green below
            if (l > .50 or (l > .38 and N0[y, x] > .5)) and hv < .92: out[y, x, :3] = _snow_ramp(l * 1.1 + .15 + (hv - .5) * .1)
            else: out[y, x, :3] = (int(26 + 40 * l), int(58 + 70 * l), int(54 + 60 * l))
        else:                                            # ground: snow with frosted grass showing through
            out[y, x, :3] = _snow_ramp(l * 1.1 + .22 + (N0[y, x] - .5) * .34 + (hv - .5) * .08) if hv > .10 else (int(70 + 90 * l), int(112 + 100 * l), int(104 + 100 * l))
    for y, x in zip(*np.nonzero(bl)):
        l = m['l'][y, x]; hv = hsh(x, y, seed)
        out[y, x, :3] = (int(150 + 80 * l), int(196 + 50 * l), int(226 + 30 * l)) if hv > .06 else (250, 252, 255)
    # dirt / sand / stone: cold tint with snow patches
    other = m['op'] & ~gr & ~bl & ~m['ink']
    N = tnoise(w, h, max(4, min(w, h) // 2), seed + 2)
    for y, x in zip(*np.nonzero(other)):
        l = m['l'][y, x]; s = m['s'][y, x]
        c = np.array(cell[y, x, :3], float)
        if N[y, x] > .66 and hsh(x, y, seed) < .85 and s > .12: out[y, x, :3] = _snow_ramp(l + .25)
        else: out[y, x, :3] = (c * .86 + np.array((60, 78, 120)) * .14).astype(np.uint8)
    # snow settling on top edges of upright sprites (props): pixels whose upper neighbour is empty
    if foliage_snow and (cell[..., 3] < 255).any():
        for y in range(h):
            for x in range(w):
                if not m['op'][y, x] or m['ink'][y, x]: continue
                up_empty = y == 0 or cell[y - 1, x, 3] == 0 or m['ink'][y - 1, x]
                up2 = y < 2 or cell[y - 2, x, 3] == 0 or m['ink'][y - 2, x]
                if (up_empty or (up2 and hsh(x, y, seed + 6) < .5)) and hsh(x, y, seed + 7) < .85 and not gr[y, x]:
                    out[y, x, :3] = _snow_ramp(.8 + (hsh(x, y, seed) - .5) * .25)
    return out


# ------------------------------------------------------------------------------------------------ wet / mud / cracked ground
def wet(cell, seed):
    out = cell.copy(); m = masks(cell)
    for y, x in zip(*np.nonzero(m['op'] & ~m['blue'])):
        c = np.array(cell[y, x, :3], float) * .74 + np.array((18, 28, 46)) * .26
        out[y, x, :3] = c.astype(np.uint8)
        if hsh(x, y, seed) < .018: out[y, x, :3] = (176, 202, 224)
        if hsh(x, y, seed) < .018 and x + 1 < out.shape[1]: out[y, x + 1, :3] = (150, 180, 204)
    return out


def mud(cell, seed):
    out = cell.copy(); h, w = cell.shape[:2]; N = tnoise(w, h, 4, seed + 1)
    ramp = [(44, 30, 22), (64, 44, 30), (88, 60, 40), (112, 78, 50)]
    for y in range(h):
        for x in range(w):
            if cell[y, x, 3] == 0: continue
            l = _lum(cell[y, x]); i = int(max(0, min(3, (.55 * N[y, x] + .45 * l) * 4)))
            out[y, x, :3] = ramp[i]
            if hsh(x, y, seed) < .03: out[y, x, :3] = (176, 150, 120)                 # pebbles
            elif N[y, x] > .78 and hsh(x, y, seed + 3) < .6: out[y, x, :3] = (118, 128, 146)    # standing water gloss
    return out


def cracked(cell, seed):
    """Dry soil: pale + toroidal Voronoi crack network (seamless)."""
    out = cell.copy(); h, w = cell.shape[:2]; rng = np.random.default_rng(seed)
    pts = rng.random((5, 2)) * [w, h]
    yy, xx = np.mgrid[0:h, 0:w]
    d = []
    for (px, py) in pts:
        dx = np.minimum(np.abs(xx - px), w - np.abs(xx - px)); dy = np.minimum(np.abs(yy - py), h - np.abs(yy - py)); d.append(np.hypot(dx, dy))
    d = np.sort(np.stack(d), axis=0); edge = (d[1] - d[0]) < 1.05
    for y in range(h):
        for x in range(w):
            if cell[y, x, 3] == 0: continue
            c = np.array(cell[y, x, :3], float) * .86 + np.array((226, 204, 160)) * .14
            out[y, x, :3] = c.astype(np.uint8)
            if edge[y, x]: out[y, x, :3] = (84, 62, 42) if hsh(x, y, seed) < .85 else (122, 96, 66)
    return out


# ------------------------------------------------------------------------------------------------ normal maps (v3)
def normal_v3(arr, tile=False, strength=2.6, depth=3.0):
    """OpenGL (Y+ up) normal map. tile=True: seamless wrap-around gradient, luminance relief only (ground tiles).
    Otherwise: edge-distance dome (only against transparent pixels, never against the cell border) + luminance."""
    al = arr[..., 3] > 0
    lum = (0.30 * arr[..., 0] + 0.59 * arr[..., 1] + 0.11 * arr[..., 2]) / 255.0
    if tile:
        hgt = ndimage.gaussian_filter(lum, 0.6, mode='wrap')
        gx = ndimage.sobel(hgt, axis=1, mode='wrap') / 8.0; gy = ndimage.sobel(hgt, axis=0, mode='wrap') / 8.0
        k = strength * 5
    else:
        dist = ndimage.distance_transform_edt(np.pad(al, 1, mode='edge'))[1:-1, 1:-1]
        hgt = 0.55 * np.minimum(dist, depth) / depth + 0.45 * lum
        hgt[al & (lum < 0.10)] = 0; hgt[~al] = 0
        hgt = ndimage.gaussian_filter(hgt, 0.55, mode='nearest')
        gx = ndimage.sobel(hgt, axis=1, mode='nearest') / 8.0; gy = ndimage.sobel(hgt, axis=0, mode='nearest') / 8.0
        k = strength * 4
    nx, ny, nz = -gx * k, gy * k, np.ones_like(gx)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    out = np.zeros(arr.shape, np.uint8)
    out[..., 0] = ((nx / ln * .5 + .5) * 255).round(); out[..., 1] = ((ny / ln * .5 + .5) * 255).round(); out[..., 2] = ((nz / ln * .5 + .5) * 255).round()
    out[..., 3] = np.where(al, 255, 0); out[~al] = (128, 128, 255, 0)
    return out


def normal_sheet_v3(sheet, rects, tile_pred=None, **kw):
    out = np.zeros(sheet.shape, np.uint8); out[...] = (128, 128, 255, 0)
    for i, (x, y, w, h) in enumerate(rects):
        out[y:y + h, x:x + w] = normal_v3(sheet[y:y + h, x:x + w], tile=bool(tile_pred and tile_pred(i)), **kw)
    return out
