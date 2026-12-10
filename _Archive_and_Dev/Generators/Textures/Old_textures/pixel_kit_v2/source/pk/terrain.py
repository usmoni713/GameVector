"""Ground tiles (16x16, seamless) and 47-tile 'blob' autotiles for transitions."""
import numpy as np
from scipy import ndimage
from .core import *

T = 16  # tile size

FLAG = [rgb('#a39682'), rgb('#b9ac96'), rgb('#cdc1aa'), rgb('#ddd2bd')]


# ------------------------------------------------------------ base textures
def grass(seed, dry=False, dark=False):
    ramp = [P['gr1'], P['gr2'], P['gr3'], P['gr4']]
    if dry:
        ramp = [P['gr2'], P['gr3'], mix(P['gr4'], P['sd2'], .45), mix(P['gr5'], P['sd3'], .5)]
    if dark:
        ramp = [P['gr0'], P['gr1'], P['gr2'], P['gr3']]
    c = ramp_texture(T, T, ramp, seed, cell=5, octaves=2, speckle=.07)
    rng = random.Random(seed)
    for _ in range(5):                      # tiny grass blades
        x, y = rng.randrange(T), rng.randrange(T)
        c.px(x, y, ramp[0]); c.px(x, y - 1, ramp[0]) if y else None
    return c


def dirt(seed):
    r = [P['dt1'], P['dt2'], P['dt3'], P['dt4']]
    c = ramp_texture(T, T, r, seed, cell=4, octaves=2, speckle=.09)
    rng = random.Random(seed)
    for _ in range(3):
        x, y = rng.randrange(T), rng.randrange(T)
        c.px(x, y, P['st3']); c.px(x + 1, y, P['st2'])
    return c


def sand(seed):
    return ramp_texture(T, T, [P['sd1'], P['sd2'], P['sd3'], P['sd4']], seed, cell=5, octaves=2, speckle=.08)


def flagstone(seed):
    """Courtyard flagstones: two offset rows of 8x8 blocks (tiles seamlessly)."""
    rng = random.Random(seed)
    c = Canvas(T, T)
    for row in range(2):
        off = 0 if row == 0 else 4
        for col in range(2):
            x0 = (col * 8 + off) % T
            base = FLAG[rng.randrange(1, 4)]
            for yy in range(8):
                for xx in range(8):
                    px_, py_ = (x0 + xx) % T, row * 8 + yy
                    col_ = base
                    if yy == 0 or xx == 0: col_ = FLAG[0] if yy == 0 and xx else FLAG[0]
                    elif rng.random() < .1: col_ = shade(base, .93)
                    elif yy == 1 and xx > 0: col_ = shade(base, 1.07)
                    c.px(px_, py_, col_)
    return c


def woodfloor(seed):
    rng = random.Random(seed)
    c = Canvas(T, T)
    for row in range(4):
        base = [P['wood3'], P['wood4'], P['wood2']][rng.randrange(3)]
        for yy in range(4):
            for xx in range(T):
                col = base
                if yy == 3: col = P['wood1']
                elif yy == 0: col = shade(base, 1.08)
                elif rng.random() < .06: col = shade(base, .9)
                c.px(xx, row * 4 + yy, col)
        sx = rng.randrange(T)
        for yy in range(4): c.px(sx, row * 4 + yy, P['wood1'])
    return c


def water(frame, seed=7, n=4):
    """Looping water: noise + moving highlight wave rows."""
    c = ramp_texture(T, T, [P['wa1'], P['wa2'], P['wa2'], P['wa3']], seed, cell=8, octaves=2, speckle=.03)
    ph = frame / n * T
    rng = random.Random(seed)
    spots = [(rng.randrange(T), rng.randrange(T)) for _ in range(5)]
    for i, (x, y) in enumerate(spots):
        xx = int(x + ph * (1 if i % 2 else -1)) % T
        for k in range(3):
            c.px((xx + k) % T, y, P['wa4'])
        if i % 2 == 0:
            c.px((xx + 1) % T, (y + 1) % T, P['wa3'])
    return c


def cobble(seed):
    """Irregular rounded cobblestones (tileable voronoi, ~5px stones)."""
    rng = np.random.RandomState(seed)
    n = 3; cs = T / n
    pts = np.array([[(i + .5) * cs + rng.uniform(-1.3, 1.3), (j + .5) * cs + rng.uniform(-1.3, 1.3)] for j in range(n) for i in range(n)])
    tone = rng.randint(0, 3, size=len(pts))
    c = Canvas(T, T)
    for y in range(T):
        for x in range(T):
            d = []
            for (px_, py_) in pts:
                dx = abs(x + .5 - px_); dx = min(dx, T - dx)
                dy = abs(y + .5 - py_); dy = min(dy, T - dy)
                d.append(math.hypot(dx, dy))
            order = np.argsort(d); i1 = order[0]; gap = d[order[1]] - d[order[0]]
            if gap < 1.05:
                c.px(x, y, P['st1']); continue
            base = [P['st2'], P['st3'], P['st4']][tone[i1]]
            ddx = (x + .5 - pts[i1][0]); ddy = (y + .5 - pts[i1][1])
            ddx = ddx if abs(ddx) < T / 2 else ddx - np.sign(ddx) * T
            ddy = ddy if abs(ddy) < T / 2 else ddy - np.sign(ddy) * T
            col = shade(base, 1.14) if (ddx + ddy) < -1.5 else (shade(base, .86) if (ddx + ddy) > 2.2 else base)
            c.px(x, y, col)
    return c


def paving(seed):
    """Stone-brick paving: running bond 8x4."""
    rng = random.Random(seed)
    c = Canvas(T, T)
    for row in range(4):
        off = 0 if row % 2 == 0 else 4
        for col in range(2):
            base = [P['st3'], P['st4'], P['st3'], P['st4'], P['st2']][rng.randrange(5)]
            x0 = (col * 8 + off) % T
            for yy in range(4):
                for xx in range(8):
                    px_, py_ = (x0 + xx) % T, row * 4 + yy
                    col_ = base
                    if yy == 3 or xx == 7: col_ = P['st1']
                    elif yy == 0: col_ = shade(base, 1.12)
                    elif rng.random() < .08: col_ = shade(base, .9)
                    c.px(px_, py_, col_)
    return c


GROUND = {
    'cobble': lambda i: cobble(13 + i * 5),
    'paving': lambda i: paving(23 + i * 3),
    'grass': lambda i: grass(11 + i * 7),
    'dry_grass': lambda i: grass(31 + i * 5, dry=True),
    'forest_floor': lambda i: grass(51 + i * 3, dark=True),
    'dirt': lambda i: dirt(71 + i * 3),
    'sand': lambda i: sand(91 + i * 3),
    'flagstone': lambda i: flagstone(5 + i * 2),
    'woodfloor': lambda i: woodfloor(3 + i),
}


# ------------------------------------------------------------ blob-47 autotile
# bit layout: N=1 NE=2 E=4 SE=8 S=16 SW=32 W=64 NW=128
N_, NE, E_, SE, S_, SW, W_, NW = 1, 2, 4, 8, 16, 32, 64, 128


def reduce_mask(m):
    """Corner bits count only if both adjacent edge bits are set."""
    if not (m & N_ and m & E_): m &= ~NE
    if not (m & E_ and m & S_): m &= ~SE
    if not (m & S_ and m & W_): m &= ~SW
    if not (m & W_ and m & N_): m &= ~NW
    return m


BLOB_MASKS = sorted({reduce_mask(m) for m in range(256)})          # 47 entries
assert len(BLOB_MASKS) == 47
BLOB_INDEX = {m: i for i, m in enumerate(BLOB_MASKS)}
BLOB_LOOKUP = [BLOB_INDEX[reduce_mask(m)] for m in range(256)]       # raw 8-bit mask -> tile index


def _dist_field(mask):
    g = np.zeros((3, 3), bool)
    g[0, 0] = mask & NW; g[0, 1] = mask & N_; g[0, 2] = mask & NE
    g[1, 0] = mask & W_; g[1, 1] = True;      g[1, 2] = mask & E_
    g[2, 0] = mask & SW; g[2, 1] = mask & S_; g[2, 2] = mask & SE
    big = np.kron(g, np.ones((T, T), bool))
    d_in = ndimage.distance_transform_edt(big)
    d_out = ndimage.distance_transform_edt(~big)
    return d_in[T:2 * T, T:2 * T], d_out[T:2 * T, T:2 * T]


def autotile(mask, inner, outer, B=4.0, style='water', seed=3):
    """Compose one blob tile. inner/outer are 16x16 Canvases (already textured)."""
    d_in, d_out = _dist_field(mask)
    # keep the edge identical on both sides of a tile border: wobble fades to 0 at the borders
    n = value_noise(T, T, 4, seed, 1) - 0.5
    yy, xx = np.mgrid[0:T, 0:T]
    edge_d = np.minimum(np.minimum(xx, T - 1 - xx), np.minimum(yy, T - 1 - yy))
    wob = n * 1.8 * np.clip(edge_d / 3.0, 0, 1)
    d = d_in - B + wob                 # >0 = inside the inner terrain
    c = outer.copy()
    for y in range(T):
        for x in range(T):
            v = d[y, x]
            if v > 0:
                c.a[y, x] = inner.a[y, x]
                if style == 'water':
                    if v < 1.3: c.a[y, x] = P['wa5']          # foam rim
                    elif v < 2.6: c.a[y, x] = P['wa4']         # shallow
                    elif v < 4.0: c.a[y, x] = P['wa3'] if (x + y) % 2 else inner.a[y, x]
                elif style == 'dirt':
                    if v < 1.1: c.a[y, x] = P['dt2']
                elif style == 'sand':
                    if v < 1.0: c.a[y, x] = P['sd1']
                elif style == 'flag':
                    if v < 1.0: c.a[y, x] = FLAG[0]
                    elif v < 2.0: c.a[y, x] = FLAG[1]
                elif style == 'curb':
                    if v < 1.2: c.a[y, x] = P['st1']
                    elif v < 2.6: c.a[y, x] = P['st5'] if (x // 2 + y // 2) % 2 else P['st4']      # kerb stones
            else:
                if style == 'water':
                    if v > -1.2: c.a[y, x] = P['sd2'] if (x + y) % 3 else P['sd1']   # wet sand/bank
                    elif v > -2.2: c.a[y, x] = mix(outer.a[y, x], P['sd1'], .25)
                elif style == 'dirt':
                    if v > -1.0: c.a[y, x] = mix(tuple(outer.a[y, x]), P['dt1'], .35)
                elif style == 'sand':
                    if v > -1.0: c.a[y, x] = mix(tuple(outer.a[y, x]), P['sd1'], .3)
                elif style == 'flag':
                    if v > -1.0: c.a[y, x] = mix(tuple(outer.a[y, x]), P['dt1'], .4)
                elif style == 'curb':
                    if v > -1.2: c.a[y, x] = mix(tuple(outer.a[y, x]), P['dt1'], .45)           # worn dirt shoulder
    return c


AUTOTILES = {   # name: (inner ground, outer ground, border width, style)
    'water_on_grass': ('water', 'grass', 4.0, 'water'),
    'dirt_on_grass':  ('dirt', 'grass', 2.5, 'dirt'),
    'sand_on_grass':  ('sand', 'grass', 3.0, 'sand'),
    'flag_on_grass':  ('flagstone', 'grass', 1.5, 'flag'),
    'cobble_on_grass': ('cobble', 'grass', 3.0, 'curb'),
    'paving_on_grass': ('paving', 'grass', 3.0, 'curb'),
    'cobble_on_dirt': ('cobble', 'dirt', 3.0, 'curb'),
}


def build_autotile_set(name, frame=0):
    inner_k, outer_k, B, style = AUTOTILES[name]
    outer = GROUND[outer_k](0)
    inner = water(frame) if inner_k == 'water' else GROUND[inner_k](0)
    return [autotile(m, inner, outer, B, style, seed=3 + i) for i, m in enumerate(BLOB_MASKS)]


# ------------------------------------------------------------ ground decals (transparent 16x16)
def decal_flowers(seed, col):
    c = Canvas(T, T); rng = random.Random(seed)
    for _ in range(4):
        x, y = rng.randrange(2, 14), rng.randrange(2, 14)
        c.px(x, y + 1, P['gr1'])
        c.px(x, y, col); c.px(x - 1, y, shade(col, .8)); c.px(x + 1, y, shade(col, 1.2))
        c.px(x, y - 1, shade(col, 1.2)) if rng.random() < .5 else None
    return c


def decal_tuft(seed):
    c = Canvas(T, T); rng = random.Random(seed)
    for _ in range(3):
        x, y = rng.randrange(2, 13), rng.randrange(3, 14)
        for k, col in enumerate([P['gr0'], P['gr1'], P['gr4']]):
            c.px(x + k - 1, y - (1 if k == 1 else 0), col)
            c.px(x + k - 1, y, P['gr0'])
    return c


def decal_pebbles(seed):
    c = Canvas(T, T); rng = random.Random(seed)
    for _ in range(4):
        x, y = rng.randrange(1, 14), rng.randrange(1, 14)
        c.px(x, y, P['st3']); c.px(x + 1, y, P['st2']); c.px(x, y - 1, P['st4'])
    return c


def decal_cracks(seed):
    c = Canvas(T, T); rng = random.Random(seed)
    x, y = rng.randrange(3, 12), rng.randrange(3, 12)
    for _ in range(7):
        c.px(x, y, shade(FLAG[0], .85))
        x += rng.choice([-1, 0, 1, 1]); y += rng.choice([0, 1, 1])
    return c


def decal_blood_mud(seed):
    c = Canvas(T, T); rng = random.Random(seed)
    for _ in range(14):
        c.px(rng.randrange(2, 14), rng.randrange(2, 14), (90, 40, 20, 150))
    return c


def decal_scorch(seed):
    c = Canvas(T, T); rng = random.Random(seed)
    c.ellipse(8, 8, 6, 5, (20, 16, 12, 120))
    c.ellipse(8, 8, 3.5, 3, (10, 8, 6, 150))
    for _ in range(6):
        c.px(rng.randrange(2, 14), rng.randrange(2, 14), (20, 16, 12, 100))
    return c


def decal_puddle(seed):
    c = Canvas(T, T); rng = random.Random(seed)
    cx, cy = rng.randrange(6, 10), rng.randrange(6, 10)
    c.ellipse(cx, cy, 4.5, 3, (40, 80, 130, 150)); c.ellipse(cx - 1, cy - 1, 2.5, 1.2, (150, 190, 230, 150))
    return c


def decal_moss(seed):
    c = Canvas(T, T); rng = random.Random(seed)
    for _ in range(18):
        x, y = rng.randrange(1, 15), rng.randrange(1, 15)
        c.px(x, y, (*P['gr2'][:3], 190)); c.px(x + 1, y, (*P['gr1'][:3], 160))
    return c
