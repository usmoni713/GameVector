"""v2 texture upgrade layer (all drawn from code, no source images).

Implements the improvement lists from Units.docx and Menu.docx in the kit's own pixel-art language:

UNITS  : see units_post.py (raster post-process of the shipped unit atlas) - this module has the shared helpers:
         normal maps (OpenGL, Y+ up), faction palettes / emblems, glow.
UI     : ordered-dither vertical gradients, bevel, background pattern + noise (no flat look), outer glow variants.
"""
import math
import numpy as np
from scipy import ndimage
from .core import *
from . import units as UN, gamebtn as GB, ui as UI

BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16.0


def hsh(x, y, seed=0):
    """Deterministic integer hash noise in [0,1)."""
    n = ((int(x) * 73856093) ^ (int(y) * 19349663) ^ (int(seed) * 83492791)) & 0xffffffff
    n = ((n >> 13) ^ n) & 0xffffffff
    n = (n * (n * n * 15731 + 789221) + 1376312589) & 0x7fffffff
    return n / 0x7fffffff


def _t(c):
    return tuple(int(v) for v in c[:3]) + (255,)


# =============================================================== factions (palette swaps)
TEAMS_V2 = dict(UN.TEAMS)
TEAMS_V2['purple'] = {P['bl0']: rgb('#2a1440'), P['bl1']: rgb('#47226e'), P['bl2']: rgb('#6a34a0'),
                      P['bl3']: rgb('#8a4cc8'), P['bl4']: rgb('#aa72e4'), P['bl5']: rgb('#d0aaf6')}
TEAMS_V2['black'] = {P['bl0']: rgb('#08080c'), P['bl1']: rgb('#1a1a22'), P['bl2']: rgb('#2c2c38'),
                     P['bl3']: rgb('#444458'), P['bl4']: rgb('#66667e'), P['bl5']: rgb('#9a9ab4')}

SILVER = [P['fe2'], P['fe3'], P['fe4'], P['fe5']]
BRONZE = [rgb('#5a3014'), rgb('#8a5222'), rgb('#b87a3a'), rgb('#dca468')]
GOLD = [P['gold1'], P['gold2'], P['gold3'], P['gold4']]

# faction trim ramp replaces the gold ornaments (belt buckles, sword guards, studs)
FACTIONS = {
    'blue':   dict(title='Blue Kingdom',  trim=GOLD,   emblem='cross'),
    'red':    dict(title='Red Empire',    trim=GOLD,   emblem='chevron'),
    'green':  dict(title='Green League',  trim=SILVER, emblem='leaf'),
    'yellow': dict(title='Sun Order',     trim=BRONZE, emblem='sun'),
    'purple': dict(title='Violet Court',  trim=GOLD,   emblem='crescent'),
    'black':  dict(title='Black Legion',  trim=SILVER, emblem='crown'),
}
# 3x3 chest marks (drawn in the faction's lightest trim colour)
MARK3 = {
    'cross': ['.X.', 'XXX', '.X.'], 'chevron': ['X.X', '.X.', '...'], 'leaf': ['.X.', 'XXX', '.X.'][::1],
    'sun': ['X.X', '.X.', 'X.X'], 'crescent': ['XX.', 'X..', 'XX.'], 'crown': ['X.X', 'XXX', '...'],
}
MARK3['leaf'] = ['.XX', 'XX.', 'X..']


def faction_map(team):
    m = dict(TEAMS_V2.get(team, {}))
    trim = FACTIONS[team]['trim']
    if trim is not GOLD:
        for src, dst in zip(GOLD, trim):
            m[src] = dst
    return m


# =============================================================== ramp lookup (for +-1 step shading)
def _ramp_lists():
    P_ = P
    rl = [
        [P_[k] for k in ('bl0', 'bl1', 'bl2', 'bl3', 'bl4', 'bl5')],
        [P_[k] for k in ('fe1', 'fe2', 'fe3', 'fe4', 'fe5', 'fe6')],
        [P_[k] for k in ('br1', 'br2', 'br3', 'br4')],
        [P_[k] for k in ('wood1', 'wood2', 'wood3', 'wood4', 'wood5')],
        [P_[k] for k in ('cl1', 'cl2', 'cl3')],
        [P_[k] for k in ('gr0', 'gr1', 'gr2', 'gr3', 'gr4')],
        [P_[k] for k in ('gold1', 'gold2', 'gold3', 'gold4')],
        [P_[k] for k in ('par0', 'par1', 'par2', 'par3', 'par4', 'par5')],
        [P_[k] for k in ('st1', 'st2', 'st3', 'st4', 'st5', 'st6')],
        [P_[k] for k in ('rd0', 'rd1', 'rd2', 'rd3', 'rd4', 'rd5')],
    ]
    fam = ['cloth', 'steel', 'leather', 'wood', 'cloth', 'cloth', 'gold', 'cloth', 'steel', 'cloth']
    for team, m in TEAMS_V2.items():
        if not m or team == 'red':
            continue
        rl.append([m[P_[k]] for k in ('bl0', 'bl1', 'bl2', 'bl3', 'bl4', 'bl5')]); fam.append('cloth')
    for team in FACTIONS:
        tr = FACTIONS[team]['trim']
        if tr is not GOLD and tr not in rl:
            rl.append(list(tr)); fam.append('gold' if tr is BRONZE else 'steel')
    return rl, fam


_RL, _FAM = _ramp_lists()
LOOK = {}
for _r, _f in zip(_RL, _FAM):
    for _i, _c in enumerate(_r):
        LOOK.setdefault(_t(_c), (_r, _i, _f))


def step(col, d):
    k = _t(col)
    if k not in LOOK or d == 0:
        return tuple(int(v) for v in col)
    r, i, _ = LOOK[k]
    return tuple(int(v) for v in r[max(0, min(len(r) - 1, i + d))])


# =============================================================== normal maps
def normal_from_rgba(arr, strength=2.6, depth=3.0):
    """OpenGL-style (Y+ up) tangent-space normal map from a sprite: height = edge-distance dome + luminance."""
    al = arr[..., 3] > 0
    lum = (0.30 * arr[..., 0] + 0.59 * arr[..., 1] + 0.11 * arr[..., 2]) / 255.0
    dist = ndimage.distance_transform_edt(np.pad(al, 1))[1:-1, 1:-1]
    dome = np.minimum(dist, depth) / depth
    ink = al & (lum < 0.10)
    hgt = 0.55 * dome + 0.45 * lum
    hgt[ink] = 0
    hgt[~al] = 0
    hgt = ndimage.gaussian_filter(hgt, 0.55)
    gx = ndimage.sobel(hgt, axis=1) / 8.0
    gy = ndimage.sobel(hgt, axis=0) / 8.0
    nx, ny, nz = -gx * strength * 4, gy * strength * 4, np.ones_like(gx)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    out = np.zeros(arr.shape, np.uint8)
    out[..., 0] = ((nx / ln * .5 + .5) * 255).round()
    out[..., 1] = ((ny / ln * .5 + .5) * 255).round()
    out[..., 2] = ((nz / ln * .5 + .5) * 255).round()
    out[..., 3] = np.where(al, 255, 0)
    out[~al] = (128, 128, 255, 0)
    return out


def normal_sheet(sheet_arr, rects, **kw):
    """rects: iterable of (x, y, w, h). Frames are processed independently so nothing bleeds between cells."""
    out = np.zeros(sheet_arr.shape, np.uint8)
    out[...] = (128, 128, 255, 0)
    for (x, y, w, h) in rects:
        out[y:y + h, x:x + w] = normal_from_rgba(sheet_arr[y:y + h, x:x + w], **kw)
    return out


def lit(arr_rgba, arr_normal, light=(-0.55, 0.65, 0.52), ambient=0.58, gain=0.62):
    """Preview helper: relight a sprite with its normal map (light from the upper-left)."""
    L = np.array(light, float); L /= np.linalg.norm(L)
    n = arr_normal[..., :3].astype(float) / 255 * 2 - 1
    d = np.clip((n * L).sum(-1), 0, 1)
    k = ambient + gain * d
    out = arr_rgba.copy().astype(float)
    out[..., :3] = np.clip(out[..., :3] * k[..., None] * 1.12, 0, 255)
    return out.astype(np.uint8)


# =============================================================== glow (hover / pressed outer glow)
def glow_variant(cv, color=None, pad=3, alphas=(150, 86, 38), dither=True):
    """Return a copy of `cv` on a canvas enlarged by `pad` with a stepped (dithered) outer glow."""
    color = color or P['gold3']
    w, h = cv.w + 2 * pad, cv.h + 2 * pad
    out = Canvas(w, h)
    big = Canvas(w, h); big.blit(cv, pad, pad)
    m = big.a[..., 3] > 0
    dist = ndimage.distance_transform_edt(~m)
    for y in range(h):
        for x in range(w):
            d = dist[y, x]
            if m[y, x] or d > pad: continue
            i = int(math.ceil(d)) - 1
            al = alphas[min(i, len(alphas) - 1)]
            if dither and i >= 1 and (x + y) % 2 == 0: al = int(al * .55)
            out.px(x, y, (*color[:3], al))
    out.blit(cv, pad, pad)
    return out


# =============================================================== UI plate renderer (game buttons)
def render_plate_v2(mask, ramp, state='normal'):
    h, w = mask.shape
    d = ndimage.distance_transform_edt(np.pad(mask, 1))[1:-1, 1:-1]
    rim = list(GB.GOLD); ramp = list(ramp)
    if state == 'hover': ramp = [shade(x, 1.12) for x in ramp]; rim = [rim[1], rim[2], rim[3], rim[3]]
    elif state == 'pressed': ramp = [shade(x, .78) for x in ramp]; rim = [rim[0], rim[1], rim[2], rim[2]]
    elif state == 'disabled': ramp = [GB._gray(shade(x, .85)) for x in ramp]; rim = [GB._gray(shade(x, .75)) for x in rim]
    c = Canvas(w, h); cx, cy = w / 2, h / 2
    for y in range(h):
        for x in range(w):
            if not mask[y, x]: continue
            dd = d[y, x]; lit_ = ((x - cx) + (y - cy)) < 0
            g = y / max(1, h - 1)
            if dd <= 1.0: col = P['ink']
            elif dd <= 2.0: col = rim[3] if lit_ else rim[2]
            elif dd <= 3.0: col = rim[2] if lit_ else rim[0]
            elif dd <= 4.0: col = ramp[0]
            else:
                # linear vertical gradient, ordered-dithered between ramp steps
                f = (3.35 - 2.45 * g) if state != 'pressed' else (1.0 + 1.5 * g)
                f += (BAYER[y % 4, x % 4] - .5) * .85
                i = int(max(0, min(3, round(f))))
                col = ramp[i]
                hv = hsh(x, y, 9)
                if dd <= 5.0 and y < h / 2 and state != 'pressed': col = ramp[4]                 # top bevel highlight
                elif dd <= 5.0 and y > h / 2: col = ramp[1] if g < .85 else ramp[0]              # bottom bevel shadow
                elif dd <= 6.0 and y < h * .35 and lit_ and state != 'pressed': col = ramp[3]
                elif x % 4 == 2 and y % 4 == 2: col = ramp[min(4, i + 1)]                        # studded-leather pattern
                elif x % 4 == 0 and y % 4 == 0: col = ramp[max(0, i - 1)]
                elif hv < .05: col = ramp[min(4, i + 1)]                                          # grain
                elif hv > .96: col = ramp[max(0, i - 1)]
                if state == 'pressed' and dd <= 5.0 and (y < h / 2 or x < w / 2) and dd > 4.0: col = ramp[0]   # inner shadow
            c.px(x, y, col)
    return c


# =============================================================== UI texturizer (wood / stone / parchment boxes)
def texturize(cv, seed=3, gradient=True, pattern=True, noise=True, inner=4):
    h, w = cv.h, cv.w
    a = cv.a
    opq = a[..., 3] == 255
    dist = ndimage.distance_transform_edt(np.pad(opq, 1))[1:-1, 1:-1]
    out = a.copy()
    for y, x in zip(*np.nonzero(dist >= inner)):
        col = tuple(int(v) for v in a[y, x])
        if _t(col) not in LOOK:
            continue
        t = (y - inner + 1) / max(1, h - 2 * inner)
        s = 0
        if gradient:
            if t < .38 and BAYER[y % 4, x % 4] < (.38 - t) * 1.5: s += 1
            elif t > .62 and BAYER[y % 4, x % 4] < (t - .62) * 1.5: s -= 1
        if pattern:
            if x % 4 == 2 and y % 4 == 2: s += 1                       # period 4 divides every tiled centre
            elif x % 4 == 0 and y % 4 == 0: s -= 1
        if noise:
            hv = hsh(x, y, seed)
            if hv < .04: s += 1
            elif hv > .97: s -= 1
        if s:
            out[y, x] = step(col, max(-1, min(1, s)))
    c = Canvas(w, h); c.a = out
    return c


def install_patches():
    """Monkey-patch the original modules so the unchanged build code emits the upgraded textures."""
    GB.render_plate = render_plate_v2
    _box = UI.box
    UI.box = lambda *a, **k: texturize(_box(*a, **k), seed=5, gradient=True)
    for nm in ('panel_wood', 'panel_stone', 'panel_parchment'):
        _f = getattr(UI, nm)
        setattr(UI, nm, (lambda f: (lambda *a, **k: texturize(f(*a, **k), seed=8, gradient=False, inner=6)))(_f))
