"""Colour-agnostic texture upgrade for the SHIPPED unit atlas (raster in, raster out).

Implements Units.docx: armour rivets + chain-mail weave, fabric noise / twill, weathering (stains, sun-fade,
rust, scratches, mud), upper-left rim light.  Every recoloured pixel is snapped to a colour that already exists in
the atlas palette, so the sprites keep the kit's limited-palette look.  Also: faction recolours (hue shift of the
blue team) and per-frame normal maps (see upgrade.normal_sheet).
"""
import colorsys
import numpy as np
from scipy import ndimage
from .upgrade import hsh, normal_sheet
from .core import value_noise


def _lum(c):
    return (0.30 * c[0] + 0.59 * c[1] + 0.11 * c[2]) / 255.0


def _hsv(c):
    return colorsys.rgb_to_hsv(c[0] / 255, c[1] / 255, c[2] / 255)


class Palette:
    """Palette of the atlas + 'next lighter / darker colour of the same family' lookup."""

    def __init__(self, arr):
        op = arr[..., 3] == 255
        cols = np.unique(arr[op][:, :3], axis=0)
        self.cols = [tuple(int(v) for v in c) for c in cols]
        self.lum = np.array([_lum(c) for c in self.cols])
        self.chroma = np.array([[(c[i] / 255 - self.lum[k]) for i in range(3)] for k, c in enumerate(self.cols)])
        self.cache = {}

    def step(self, c, d):
        """d>0 lighter, d<0 darker (|d| steps)."""
        c = tuple(int(v) for v in c[:3])
        k = (c, d)
        if k in self.cache: return self.cache[k]
        cur = c
        for _ in range(abs(d)):
            l0 = _lum(cur); ch0 = np.array([(cur[i] / 255 - l0) for i in range(3)])
            dist = np.abs(self.chroma - ch0).max(axis=1)
            ok = np.nonzero(dist < 0.17)[0]
            if d > 0: ok = [i for i in ok if self.lum[i] > l0 + 0.025]; key = lambda i: self.lum[i] - l0
            else: ok = [i for i in ok if self.lum[i] < l0 - 0.025]; key = lambda i: l0 - self.lum[i]
            if not ok: break
            cur = self.cols[min(ok, key=key)]
        self.cache[k] = cur
        return cur

    def nearest(self, c):
        a = np.array(c[:3], float)
        i = int(np.argmin([sum((a[j] - q[j]) ** 2 for j in range(3)) for q in self.cols]))
        return self.cols[i]


def classify(c):
    l = _lum(c); h, s, v = _hsv(c); h *= 360
    if l < 0.13: return 'ink'
    if s < 0.20 and l > 0.28: return 'steel'
    if 8 <= h <= 42 and 0.22 <= s <= 0.7 and l > 0.52: return 'skin'
    if 35 <= h <= 58 and s > 0.55 and l > 0.45: return 'gold'
    return 'cloth'


def polish_cell(cell, pal, seed, kind='inf'):
    h, w = cell.shape[:2]
    out = cell.copy()
    opq = cell[..., 3] == 255
    cls = np.full((h, w), '', dtype='<U6')
    for y, x in zip(*np.nonzero(opq)):
        cls[y, x] = classify(cell[y, x])
    steel = cls == 'steel'
    cnt = ndimage.convolve(steel.astype(int), np.ones((3, 3), int), mode='constant')
    interior = steel & (cnt >= 8)
    lab, nlab = ndimage.label(interior)
    big = np.zeros_like(interior)
    for i in range(1, nlab + 1):
        m = lab == i
        if m.sum() >= 12: big |= m                       # chain-mail only on larger metal areas
    N = value_noise(w, h, 5, seed + 11, 2)
    ys = np.nonzero(opq.any(axis=1))[0]
    foot = ys.max() if len(ys) else h - 1
    rust = pal.nearest((138, 90, 52)); mud = pal.nearest((90, 66, 40))
    for y, x in zip(*np.nonzero(opq)):
        f = cls[y, x]
        if f in ('ink', 'skin', 'gold'): continue
        col = tuple(int(v) for v in cell[y, x, :3])
        hv = hsh(x, y, seed); hv2 = hsh(x + 31, y + 17, seed)
        new = col
        if f == 'cloth':
            d = 0
            if hv < .09: d = 1
            elif hv < .17: d = -1
            if (x - y) % 4 == 0 and y % 2 == 0 and d == 0 and hv2 < .5: d = -1        # twill weave
            if N[y, x] > .76 and hv2 < .65: d = -1                                       # dirt stain
            elif N[y, x] < .18 and hv2 < .5: d = 1                                       # sun fade
            new = pal.step(col, d)
            if y >= foot - 2 and _lum(col) < .5 and hv < .30: new = mud                  # mud splatter at the feet
        elif f == 'steel':
            if big[y, x]:
                if x % 4 == 1 and y % 4 == 1: new = pal.step(col, 2)                     # rivet
                elif (x + y) % 2 == 0: new = pal.step(col, -1)                           # mail rings
            elif interior[y, x]:
                if x % 4 == 1 and y % 4 == 1: new = pal.step(col, 2)
            else:
                if hv < .06: new = pal.step(col, -2)                                     # nick / scratch
                elif hv > .94: new = pal.step(col, 1)                                    # glint
                elif N[y, x] > .82: new = rust                                           # rust
        out[y, x, :3] = new
    return rim_light(out, pal)


def rim_light(arr, pal):
    """1px light on upper-left edges of every outlined shape, 1px shade on lower-right edges."""
    h, w = arr.shape[:2]
    out = arr.copy()

    def edge(x, y):
        if not (0 <= x < w and 0 <= y < h) or arr[y, x, 3] < 255: return True
        return _lum(arr[y, x]) < .13
    for y in range(h):
        for x in range(w):
            if arr[y, x, 3] != 255 or _lum(arr[y, x]) < .13: continue
            L, R, U, D = edge(x - 1, y), edge(x + 1, y), edge(x, y - 1), edge(x, y + 1)
            col = tuple(int(v) for v in arr[y, x, :3])
            if (L and not R) or (U and not D): out[y, x, :3] = pal.step(col, 1)
            elif (R and not L) or (D and not U): out[y, x, :3] = pal.step(col, -1)
    return out


# ---------------------------------------------------------------- factions (hue shifts of the blue team)
FACTION_HUE = {   # target hue (deg), saturation mult, value mult
    'green': (128, 1.0, 0.95), 'yellow': (44, 1.05, 1.12), 'purple': (282, 0.95, 0.95), 'black': (230, 0.10, 0.62),
}


def faction_cell(cell, team):
    th, sm, vm = FACTION_HUE[team]
    out = cell.copy()
    for y, x in zip(*np.nonzero(cell[..., 3] > 0)):
        c = cell[y, x]
        h, s, v = _hsv(c); h *= 360
        if 190 <= h <= 262 and s > 0.28:                 # blue team cloth / shield
            h2 = th / 360.0
            r, g, b = colorsys.hsv_to_rgb(h2, min(1, s * sm), min(1, v * vm))
            out[y, x, :3] = (int(r * 255), int(g * 255), int(b * 255))
    return out


def process_sheet(arr, frames, seed_of, polish=True):
    out = arr.copy()
    pal = Palette(arr)
    for key, (x, y, w, h) in frames.items():
        cell = arr[y:y + h, x:x + w]
        if cell[..., 3].max() == 0: continue
        out[y:y + h, x:x + w] = polish_cell(cell, pal, seed_of(key))
    return out
