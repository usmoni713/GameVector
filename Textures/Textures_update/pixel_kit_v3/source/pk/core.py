"""Core: Canvas (RGBA pixel buffer), palette, seamless noise, atlas packer.
Everything in the kit is drawn from code - no source PNGs are read."""
import json, math, random
import numpy as np
from PIL import Image


def rgb(h, a=255):
    h = h.lstrip('#')
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), a)


# ----------------------------------------------------------------- palette
P = {k: rgb(v) for k, v in dict(
    ink='#14100e', ink2='#1c110c',
    # wood
    wood0='#1c110c', wood1='#43281d', wood2='#5f3a26', wood3='#7b5232', wood4='#986a40', wood5='#b4864f',
    gold0='#4a2e12', gold1='#8a5a22', gold2='#c98c2e', gold3='#ecb84a', gold4='#fbe08a',
    # parchment
    par0='#a98d5e', par1='#c2a574', par2='#d6bd8a', par3='#e3cf9f', par4='#efdfb4', par5='#f7ebc6',
    # stone
    st0='#2a2c30', st1='#4a4d54', st2='#6e727a', st3='#8f949b', st4='#b4b8bd', st5='#d3d6d8', st6='#f0f1f1',
    # grass
    gr0='#2f5a2a', gr1='#3f7a35', gr2='#4e9040', gr3='#62a64a', gr4='#7bbb5a', gr5='#98cf6e',
    # dirt / sand
    dt0='#5a4128', dt1='#7a5a38', dt2='#9a7a4e', dt3='#b89868', dt4='#d2b684', dt5='#e6d0a0',
    sd1='#c9a96a', sd2='#dcc080', sd3='#ead49a', sd4='#f4e4b4',
    # water
    wa0='#143a6e', wa1='#1c5aa0', wa2='#2878c4', wa3='#4a98dc', wa4='#8cc4f0', wa5='#d6ecfa',
    # leaves
    lf0='#1d4a1f', lf1='#2d6a2c', lf2='#3f8a38', lf3='#58a84a', lf4='#7cc65c', lf5='#a8de80',
    # team blue / red (base ramps)
    bl0='#14213f', bl1='#1d3566', bl2='#27498f', bl3='#3461b5', bl4='#4f82d2', bl5='#8ab4ee',
    rd0='#3f1414', rd1='#6a1d1d', rd2='#902828', rd3='#b53434', rd4='#d24f4f', rd5='#ee8a8a',
    # metals
    fe0='#171b24', fe1='#3a4150', fe2='#6a7585', fe3='#8d9bab', fe4='#b4c0cc', fe5='#d8e1e8', fe6='#f4f8fa',
    # skin / hair / cloth
    sk1='#a8643c', sk2='#d28a5c', sk3='#eab088', sk4='#f6cfae',
    hr1='#2a1a10', hr2='#5a3a1e', hr3='#8a5a2a',
    br1='#4a2c18', br2='#6e4326', br3='#8a5a34', br4='#a87648',   # horse / leather
    cl1='#5c4a32', cl2='#8a7250', cl3='#b49a6e',
    fire1='#b42a14', fire2='#e8601c', fire3='#f8a830', fire4='#fce060', fire5='#fffbd0',
    red_roof1='#6a2a22', red_roof2='#8a3a2c', red_roof3='#a8503a', red_roof4='#c46a48', red_roof5='#dc8a5c',
    white='#ffffff', black='#000000',
).items()}
CLEAR = (0, 0, 0, 0)

# Team recolour maps: base team ramp (blue) -> target ramp
TEAMS = {
    'blue': {},
    'red': {P['bl0']: P['rd0'], P['bl1']: P['rd1'], P['bl2']: P['rd2'],
            P['bl3']: P['rd3'], P['bl4']: P['rd4'], P['bl5']: P['rd5']},
    'green': {P['bl0']: rgb('#12301a'), P['bl1']: rgb('#1d5a2a'), P['bl2']: rgb('#27803a'),
              P['bl3']: rgb('#38a04a'), P['bl4']: rgb('#58c46a'), P['bl5']: rgb('#9ae8a8')},
    'yellow': {P['bl0']: rgb('#4a3410'), P['bl1']: rgb('#7a5a14'), P['bl2']: rgb('#b0841c'),
               P['bl3']: rgb('#d8a830'), P['bl4']: rgb('#f0c850'), P['bl5']: rgb('#fbe69a')},
}


def mix(c1, c2, t):
    c1 = [int(v) for v in c1]; c2 = [int(v) for v in c2]
    return tuple(int(round(c1[i] + (c2[i] - c1[i]) * t)) for i in range(4))


def shade(c, f):
    """f<1 darker, f>1 lighter."""
    c = [int(v) for v in c]
    if f <= 1:
        return (int(c[0] * f), int(c[1] * f), int(c[2] * f), c[3])
    t = f - 1
    return (int(c[0] + (255 - c[0]) * t), int(c[1] + (255 - c[1]) * t), int(c[2] + (255 - c[2]) * t), c[3])


# ----------------------------------------------------------------- canvas
class Canvas:
    def __init__(self, w, h, fill=None):
        self.w, self.h = w, h
        self.a = np.zeros((h, w, 4), np.uint8)
        if fill is not None:
            self.a[:, :] = fill

    # basics
    def copy(self):
        c = Canvas(self.w, self.h)
        c.a = self.a.copy()
        return c

    def px(self, x, y, c):
        if c is None or not (0 <= x < self.w and 0 <= y < self.h):
            return
        if c[3] == 255:
            self.a[y, x] = c
        elif c[3] > 0:
            d = self.a[y, x].astype(float)
            s = np.array(c, float)
            al = s[3] / 255.0
            da = d[3] / 255.0
            oa = al + da * (1 - al)
            if oa > 0:
                rgbv = (s[:3] * al + d[:3] * da * (1 - al)) / oa
                self.a[y, x] = [*rgbv.astype(np.uint8), int(oa * 255)]

    def get(self, x, y):
        if 0 <= x < self.w and 0 <= y < self.h:
            return tuple(int(v) for v in self.a[y, x])
        return CLEAR

    def rect(self, x, y, w, h, c):
        for yy in range(y, y + h):
            for xx in range(x, x + w):
                self.px(xx, yy, c)

    def frame(self, x, y, w, h, c):
        for xx in range(x, x + w):
            self.px(xx, y, c); self.px(xx, y + h - 1, c)
        for yy in range(y, y + h):
            self.px(x, yy, c); self.px(x + w - 1, yy, c)

    def hline(self, x, y, n, c):
        for i in range(n): self.px(x + i, y, c)

    def vline(self, x, y, n, c):
        for i in range(n): self.px(x, y + i, c)

    def ellipse(self, cx, cy, rx, ry, c, ring=None):
        """Filled ellipse centred on (cx,cy) (floats ok)."""
        for y in range(int(cy - ry - 1), int(cy + ry + 2)):
            for x in range(int(cx - rx - 1), int(cx + rx + 2)):
                d = ((x + .5 - cx) / rx) ** 2 + ((y + .5 - cy) / ry) ** 2
                if d <= 1:
                    self.px(x, y, c)
                elif ring is not None and d <= 1.35:
                    pass

    def circle(self, cx, cy, r, c):
        self.ellipse(cx, cy, r, r, c)

    def disc_shaded(self, cx, cy, r, ramp, light=(-0.5, -0.6)):
        """Filled circle with 3-4 step toon shading from a dark->light ramp."""
        n = len(ramp)
        for y in range(int(cy - r - 1), int(cy + r + 2)):
            for x in range(int(cx - r - 1), int(cx + r + 2)):
                dx, dy = (x + .5 - cx) / r, (y + .5 - cy) / r
                d = dx * dx + dy * dy
                if d <= 1:
                    v = (dx * light[0] + dy * light[1])  # -1..1 ; lit side = positive
                    t = 0.5 + 0.5 * (-v)
                    # lit side where v<0 means toward light dir
                    idx = int(max(0, min(n - 1, round((t) * (n - 1)))))
                    self.px(x, y, ramp[n - 1 - idx] if False else ramp[idx])

    def line(self, x0, y0, x1, y1, c):
        dx, dy = abs(x1 - x0), -abs(y1 - y0)
        sx = 1 if x0 < x1 else -1
        sy = 1 if y0 < y1 else -1
        err = dx + dy
        while True:
            self.px(x0, y0, c)
            if x0 == x1 and y0 == y1: break
            e2 = 2 * err
            if e2 >= dy: err += dy; x0 += sx
            if e2 <= dx: err += dx; y0 += sy

    def blit(self, o, x, y, mask_color=None):
        """Vectorised alpha composite of Canvas `o` at (x, y); clips at the edges."""
        x, y = int(x), int(y)
        sx0, sy0 = max(0, -x), max(0, -y)
        sx1, sy1 = min(o.w, self.w - x), min(o.h, self.h - y)
        if sx1 <= sx0 or sy1 <= sy0:
            return
        src = o.a[sy0:sy1, sx0:sx1]
        dst = self.a[y + sy0:y + sy1, x + sx0:x + sx1]
        al = src[..., 3]
        full = al == 255
        dst[full] = src[full]
        part = (al > 0) & ~full
        if part.any():
            s = src[part].astype(np.float32); d = dst[part].astype(np.float32)
            sa = s[:, 3:4] / 255.0; da = d[:, 3:4] / 255.0
            oa = sa + da * (1 - sa)
            rgbv = (s[:, :3] * sa + d[:, :3] * da * (1 - sa)) / np.maximum(oa, 1e-6)
            dst[part] = np.concatenate([rgbv, oa * 255], axis=1).astype(np.uint8)

    def alpha_mask(self):
        return self.a[:, :, 3] > 0

    def outline(self, c=None, diag=False, only_below=False):
        """1px dark outline on transparent pixels touching opaque ones."""
        c = c or P['ink']
        m = self.a[:, :, 3] == 255
        pad = np.pad(m, 1)
        nb = pad[:-2, 1:-1] | pad[2:, 1:-1] | pad[1:-1, :-2] | pad[1:-1, 2:]
        if diag:
            nb |= pad[:-2, :-2] | pad[:-2, 2:] | pad[2:, :-2] | pad[2:, 2:]
        edge = nb & ~m
        self.a[edge] = c
        return self

    def drop_shadow(self, dx=1, dy=1, col=(0, 0, 0, 70)):
        m = self.alpha_mask()
        sh = np.zeros_like(m)
        ys, xs = np.nonzero(m)
        for y, x in zip(ys, xs):
            yy, xx = y + dy, x + dx
            if 0 <= yy < self.h and 0 <= xx < self.w and not m[yy, xx]:
                sh[yy, xx] = True
        self.a[sh] = col
        return self

    def recolor(self, mapping):
        if not mapping:
            return self.copy()
        out = self.copy()
        for src, dst in mapping.items():
            mk = np.all(self.a == np.array(src, np.uint8), axis=2)
            out.a[mk] = dst
        return out

    def flip_h(self):
        c = Canvas(self.w, self.h); c.a = self.a[:, ::-1].copy(); return c

    def flip_v(self):
        c = Canvas(self.w, self.h); c.a = self.a[::-1].copy(); return c

    def rot(self, k):
        """Rotate counter-clockwise by k*90deg."""
        a = np.rot90(self.a, k).copy()
        c = Canvas(a.shape[1], a.shape[0]); c.a = a; return c

    def crop(self, x, y, w, h):
        c = Canvas(w, h); c.a = self.a[y:y + h, x:x + w].copy(); return c

    def shift(self, dx, dy):
        c = Canvas(self.w, self.h)
        for y in range(self.h):
            for x in range(self.w):
                nx, ny = x + dx, y + dy
                if 0 <= nx < self.w and 0 <= ny < self.h:
                    c.a[ny, nx] = self.a[y, x]
        return c

    def to_image(self):
        return Image.fromarray(self.a, 'RGBA')

    def save(self, path, scale=1):
        im = self.to_image()
        if scale != 1:
            im = im.resize((self.w * scale, self.h * scale), Image.NEAREST)
        im.save(path)

    @staticmethod
    def from_ascii(rows, legend):
        h = len(rows); w = max(len(r) for r in rows)
        c = Canvas(w, h)
        for y, r in enumerate(rows):
            for x, ch in enumerate(r):
                col = legend.get(ch)
                if col is not None:
                    c.px(x, y, col)
        return c


# ----------------------------------------------------------------- noise
def _smooth(t):
    return t * t * (3 - 2 * t)


def value_noise(w, h, cell, seed, octaves=1):
    """Seamlessly tileable value noise in [0,1], shape (h,w)."""
    rng = np.random.RandomState(seed)
    out = np.zeros((h, w)); amp = 1.0; tot = 0.0
    for o in range(octaves):
        cs = max(1, cell // (2 ** o))
        gw, gh = max(1, math.ceil(w / cs)), max(1, math.ceil(h / cs))
        g = rng.rand(gh, gw)
        ys = (np.arange(h) / cs); xs = (np.arange(w) / cs)
        y0 = np.floor(ys).astype(int); x0 = np.floor(xs).astype(int)
        fy = _smooth(ys - y0)[:, None]; fx = _smooth(xs - x0)[None, :]
        y1 = (y0 + 1) % gh; x1 = (x0 + 1) % gw
        y0 %= gh; x0 %= gw
        v = (g[np.ix_(y0, x0)] * (1 - fx) * (1 - fy) + g[np.ix_(y0, x1)] * fx * (1 - fy) +
             g[np.ix_(y1, x0)] * (1 - fx) * fy + g[np.ix_(y1, x1)] * fx * fy)
        out += v * amp; tot += amp; amp *= 0.5
    return out / tot


def ramp_texture(w, h, ramp, seed, cell=6, octaves=2, speckle=0.06, bias=0.0, contrast=1.0):
    """Blotchy ramp-quantised texture (tileable). ramp: list of colours dark->light."""
    n = value_noise(w, h, cell, seed, octaves)
    n = np.clip((n - 0.5) * contrast + 0.5 + bias, 0, 0.9999)
    rng = np.random.RandomState(seed + 99)
    c = Canvas(w, h)
    idx = (n * len(ramp)).astype(int)
    sp = rng.rand(h, w)
    for y in range(h):
        for x in range(w):
            i = idx[y, x]
            if sp[y, x] < speckle: i = min(len(ramp) - 1, i + 1)
            elif sp[y, x] > 1 - speckle: i = max(0, i - 1)
            c.a[y, x] = ramp[i]
    return c


# ----------------------------------------------------------------- atlas packer
class Atlas:
    """Collects named frames and packs them into one PNG + JSON (TexturePacker-style hash)."""

    def __init__(self, name, width=512, pad=1):
        self.name, self.width, self.pad = name, width, pad
        self.items = []          # (key, canvas, meta)

    def add(self, key, cv, **meta):
        self.items.append((key, cv, meta))

    def pack(self):
        pad, W = self.pad, self.width
        # sort by height desc for shelf packing, but keep stable key order in JSON
        order = sorted(range(len(self.items)), key=lambda i: (-self.items[i][1].h, -self.items[i][1].w))
        x = y = shelf_h = 0
        place = {}
        for i in order:
            k, cv, _ = self.items[i]
            if x + cv.w + pad > W:
                x = 0; y += shelf_h + pad; shelf_h = 0
            place[i] = (x + pad if x == 0 else x, y + pad if y == 0 else y)
            x += cv.w + pad; shelf_h = max(shelf_h, cv.h)
        H = max(place[i][1] + self.items[i][1].h for i in place) + pad
        sheet = Canvas(W, H)
        frames = {}
        for i, (k, cv, meta) in enumerate(self.items):
            px_, py_ = place[i]
            sheet.blit(cv, px_, py_)
            d = {"frame": {"x": px_, "y": py_, "w": cv.w, "h": cv.h}}
            d.update(meta)
            frames[k] = d
        return sheet, {"meta": {"image": f"{self.name}.png", "size": {"w": W, "h": H}, "scale": 1}, "frames": frames}

    def save(self, outdir):
        sheet, js = self.pack()
        sheet.save(f"{outdir}/{self.name}.png")
        with open(f"{outdir}/{self.name}.json", 'w') as f:
            json.dump(js, f, indent=1)
        return sheet, js
