"""Main-menu background split into parallax / animated parts (native 320x180 scene)."""
import math
from .core import *

SKY = [rgb('#0b0b24'), rgb('#141339'), rgb('#201a4a'), rgb('#33235a'), rgb('#4d2a66'),
       rgb('#6e3270'), rgb('#923f72'), rgb('#b8546e'), rgb('#d86f6c'), rgb('#ec9372'), rgb('#f6b480')]
BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


def sky_tile(w=16, h=180):
    """Vertical dithered gradient; tile it horizontally across the screen."""
    c = Canvas(w, h)
    n = len(SKY)
    for y in range(h):
        t = (y / (h - 1)) ** 1.35 * (n - 1)
        i = int(t); f = t - i
        for x in range(w):
            th = (BAYER[y % 4][x % 4] + .5) / 16
            c.px(x, y, SKY[min(n - 1, i + (1 if f > th else 0))])
    return c


def stars(w=320, h=110, seed=3):
    c = Canvas(w, h); rng = random.Random(seed)
    for _ in range(int(w * h / 250)):
        x, y = rng.randrange(w), int(rng.random() ** 1.6 * h)
        col = rng.choice([P['white'], rgb('#cfd8ff'), rgb('#9fb0f0')])
        c.px(x, y, (*col[:3], 255 if rng.random() > .4 else 150))
    for _ in range(7):                               # twinkles
        x, y = rng.randrange(4, w - 4), rng.randrange(4, h - 30)
        c.px(x, y, P['white']); c.px(x - 1, y, rgb('#9fb0f0')); c.px(x + 1, y, rgb('#9fb0f0')); c.px(x, y - 1, rgb('#9fb0f0')); c.px(x, y + 1, rgb('#9fb0f0'))
    return c


def stars_twinkle(frame):
    c = Canvas(5, 5)
    pts = [[(2, 2)], [(2, 2), (1, 2), (3, 2), (2, 1), (2, 3)], [(2, 2), (1, 2), (3, 2), (2, 1), (2, 3), (0, 2), (4, 2), (2, 0), (2, 4)], [(2, 2), (1, 2), (3, 2), (2, 1), (2, 3)]][frame % 4]
    for i, (x, y) in enumerate(pts): c.px(x, y, P['white'] if i == 0 else rgb('#9fb0f0'))
    return c


def moon(r=11, halo=26):
    s = halo * 2 + 2
    c = Canvas(s, s); cx = cy = s / 2
    for y in range(s):
        for x in range(s):
            d = math.hypot(x + .5 - cx, y + .5 - cy)
            if r < d < halo:
                t = 1 - (d - r) / (halo - r)
                if BAYER[y % 4][x % 4] / 16 < t * t * .8:
                    c.px(x, y, (190, 190, 255, 90 if t > .45 else 55))
    c.disc_shaded(cx, cy, r, [rgb('#c8bf94'), rgb('#e0d8a8'), rgb('#f0e8bc'), rgb('#f8f0cc')], light=(-.55, -.6))
    for (dx, dy, rr) in ((-4, -2, 2), (3, 2, 2.5), (-1, 5, 1.5), (4, -5, 1.4)):
        c.circle(cx + dx, cy + dy, rr, rgb('#bfb488'))
    return c


def cloud(w, h, seed):
    c = Canvas(w, h); rng = random.Random(seed)
    n = value_noise(w, h, 5, seed, 2)
    for y in range(h):
        for x in range(w):
            fy = abs(y - h / 2) / (h / 2); fx = abs(x - w / 2) / (w / 2)
            if n[y, x] > .35 + fy * .5 + fx * .25:
                c.px(x, y, rgb('#4a3e78') if y < h / 2 else rgb('#33285c'))
    return c


def hills(w=320, h=70, seed=5, base=28, amp=18, col=rgb('#2c2a58'), rim=rgb('#4a4478')):
    """Seamless horizontal silhouette."""
    c = Canvas(w, h)
    n = value_noise(w, 1, max(48, w // 7), seed, 3)[0]
    for x in range(w):
        top = int(base - (n[x] - .5) * amp * 2)
        for y in range(top, h):
            c.px(x, y, col)
        c.px(x, top, rim)
        if BAYER[top % 4][x % 4] > 8: c.px(x, top + 1, rim)
    # dither fade at the bottom into next layer
    return c


def castle(w=76, h=92):
    c = Canvas(w, h)
    body = rgb('#14142c'); edge = rgb('#22224a')

    def tower(x, y, tw, th, roof=False):
        c.rect(x, y, tw, th, body); c.vline(x, y, th, edge)
        if not roof:
            for xx in range(x, x + tw, 4):
                c.rect(xx, y - 3, 2, 3, body)
        else:
            for i in range(tw // 2 + 3):
                c.hline(x - 2 + i, y - 1 - (tw // 2 + 2 - i) if False else y - 2 - i, tw + 4 - 2 * i, body)
    tower(2, 34, 18, 54)
    tower(54, 40, 18, 48)
    tower(24, 8, 24, 80, roof=True)
    c.rect(18, 54, 40, 34, body)
    for xx in range(18, 58, 8): c.rect(xx, 51, 4, 3, body)
    c.vline(36, 0, 6, rgb('#14142c')); c.rect(37, 1, 9, 4, rgb('#b53434')); c.hline(37, 1, 9, rgb('#d24f4f'))
    for (x, y) in ((10, 44), (36, 20), (62, 52), (30, 64), (44, 64), (36, 58)):
        c.rect(x, y, 2, 3, rgb('#f8c040')); c.px(x, y, rgb('#fce890'))
    c.rect(34, 76, 5, 12, rgb('#0a0a1a'))
    return c


def pine_sil(h=28, seed=1):
    w = h // 2 + 2
    c = Canvas(w, h + 4); col = rgb('#161636')
    rng = random.Random(seed)
    layers = 5
    for i in range(layers):
        y0 = int(i * (h - 6) / layers); hw = int(2 + i * (w - 4) / (2 * layers) * 1.4)
        for y in range(y0, y0 + (h // layers) + 5):
            half = min(w // 2 - 1, int(hw * (y - y0 + 2) / (h // layers + 5)) + 1)
            c.hline(w // 2 - half, y, half * 2, col)
    c.rect(w // 2 - 1, h - 1, 2, 5, rgb('#10102a'))
    return c


def torch_menu(frame):
    c = Canvas(14, 34)
    # glow
    for y in range(34):
        for x in range(14):
            d = math.hypot(x + .5 - 7, y + .5 - 8)
            if d < 8 and BAYER[y % 4][x % 4] / 16 < (1 - d / 8) * .7:
                c.px(x, y, (240, 160, 60, 70))
    c.rect(6, 12, 3, 22, rgb('#4a2c18')); c.vline(6, 12, 22, rgb('#6e4326'))
    c.rect(4, 9, 7, 4, rgb('#2a2c30')); c.hline(4, 9, 7, rgb('#6a7585'))
    h = [7, 8, 7, 9][frame % 4]
    for i, col in enumerate([P['fire2'], P['fire3'], P['fire4'], P['fire5']]):
        hh = h - i * 2
        for dy in range(hh):
            half = max(0, (2.8 - i * .6) * (1 - dy / (hh + 1.5)))
            c.hline(int(7.5 - half + [0, 1, 0, -1][frame % 4] * dy // 5), 8 - dy, int(half * 2) + 1, col)
    return c


def ember(frame):
    c = Canvas(3, 3)
    c.px(1, 1, [P['fire4'], P['fire3'], P['fire2'], (230, 90, 30, 120)][frame % 4])
    return c


def ground_strip(w=320, h=40):
    c = Canvas(w, h); n = value_noise(w, 1, 32, 9, 2)[0]
    for x in range(w):
        top = int(6 + (n[x] - .5) * 10)
        for y in range(top, h): c.px(x, y, rgb('#0e0e24'))
        c.px(x, top, rgb('#1a1a3a'))
    return c


def title_plate(w=64, h=32):
    """9-slice friendly wooden title sign (border 12)."""
    from .ui import panel_wood
    return panel_wood(w, h)


# =====================================================================  HD (2x density) versions
def castle_hd(w=150, h=184):
    """Detailed castle silhouette with moon-lit left edges, arched lit windows, slits, flag."""
    c = Canvas(w, h)
    body, edge, lit, dark = rgb('#14142c'), rgb('#26264e'), rgb('#34346a'), rgb('#0c0c20')
    rng = random.Random(12)

    def block(x, y, bw, bh):
        c.rect(x, y, bw, bh, body)
        c.vline(x, y, bh, lit); c.vline(x + 1, y, bh, edge)
        for _ in range(bw * bh // 28):                       # stone speckle
            c.px(x + rng.randrange(bw), y + rng.randrange(bh), edge)
        for yy in range(y + 8, y + bh, 12):                    # faint courses
            for xx in range(x + 2, x + bw - 1):
                if (xx + yy) % 3 == 0: c.px(xx, yy, edge)

    def merlons(x, y, bw, step=8, mw=5, mh=5):
        for xx in range(x, x + bw - mw + 1, step):
            c.rect(xx, y - mh, mw, mh, body); c.vline(xx, y - mh, mh, edge)
            c.hline(xx, y - mh, mw, lit)

    def window(x, y, ww=4, wh=8):
        for yy in range(-6, wh + 7):                          # glow
            for xx in range(-6, ww + 7):
                d = math.hypot(xx - ww / 2, yy - wh / 2)
                if d < 8 and BAYER[(y + yy) % 4][(x + xx) % 4] / 16 < (1 - d / 8) * .35:
                    if c.get(x + xx, y + yy)[3]: c.px(x + xx, y + yy, rgb('#3a3350'))
        c.rect(x, y + 2, ww, wh - 2, rgb('#f8c040'))
        for i in range(ww // 2 + 1):                          # arch
            c.hline(x + i, y + 1 - i // 2 if False else y + 1, ww - 2 * i, rgb('#f8c040')) if i == 0 else None
        c.hline(x + 1, y, ww - 2, rgb('#f8c040'))
        c.rect(x, y + 2, ww, 1, rgb('#fce890')); c.vline(x + ww // 2, y + 2, wh - 2, rgb('#b07820'))

    def slit(x, y): c.vline(x, y, 6, dark); c.px(x, y + 6, dark)

    # wings
    block(4, 78, 38, 106); merlons(4, 78, 38)
    block(110, 92, 36, 92); merlons(110, 92, 36)
    # curtain wall
    block(40, 120, 72, 64); merlons(40, 120, 72, 8)
    # keep
    block(50, 26, 50, 158)
    for i in range(30):                                        # pointed roof
        c.hline(46 + i // 2 + (0 if i < 24 else 0), 26 - i if False else 26 - i, 58 - i, body)
    for i in range(24):
        c.hline(50 - 3 + i, 26 - i, 56 - 2 * i, body)
        c.px(50 - 3 + i, 26 - i, lit)
    merlons(50, 70, 50, 10, 6, 5)
    c.rect(46, 70, 58, 5, body); c.hline(46, 70, 58, edge)
    # flag
    c.vline(75, 0, 8, body)
    for x in range(76, 92):
        wave = int(math.sin(x * .5) * 1.2)
        for y in range(1, 7): c.px(x, y + wave, rgb('#b53434') if y > 1 else rgb('#d24f4f'))
    # windows + slits
    for (x, y) in ((21, 100), (21, 140), (122, 110), (130, 140), (71, 48), (71, 92), (60, 124), (84, 124), (60, 150), (84, 150), (123, 155), (12, 158)):
        window(x, y)
    for (x, y) in ((12, 100), (30, 118), (118, 128), (138, 120), (66, 70), (90, 70)): slit(x, y)
    # gate arch
    c.rect(66, 150, 18, 34, dark); c.circle(75, 152, 9, dark)
    c.rect(66, 152, 18, 32, dark)
    for y in range(150, 184, 3): c.hline(67, y, 16, rgb('#14102a'))
    return c


def pine_hd(h=56, seed=1):
    w = int(h * .55) | 1
    c = Canvas(w, h + 8); col = rgb('#161636'); hi = rgb('#22224a')
    rng = random.Random(seed)
    layers = max(5, h // 9)
    for i in range(layers):
        y0 = int(i * (h - 8) / layers)
        lh = (h - 8) // layers + 8
        hw = 3 + i * (w // 2 - 3) / (layers - 1)
        for y in range(y0, min(h, y0 + lh)):
            t = (y - y0 + 1) / lh
            half = max(1, int(hw * (0.35 + 0.65 * t)))
            jag = rng.randint(0, 1) if t > .5 else 0
            x0 = w // 2 - half - jag; x1 = w // 2 + half + (1 - jag)
            for x in range(max(0, x0), min(w, x1)):
                c.px(x, y, col)
            if t > .55 and half > 2 and x0 >= 0: c.px(x0, y, hi)          # moon-lit left edge
    c.rect(w // 2 - 1, h - 2, 3, 10, rgb('#10102a'))
    return c


def torch_hd(frame):
    c = Canvas(30, 66)
    for y in range(66):                                     # glow
        for x in range(30):
            d = math.hypot(x + .5 - 15, y + .5 - 18)
            if d < 16 and BAYER[y % 4][x % 4] / 16 < (1 - d / 16) * .75:
                c.px(x, y, (240, 150, 50, 60 if d > 9 else 90))
    c.rect(12, 28, 6, 38, rgb('#4a2c18')); c.vline(12, 28, 38, rgb('#6e4326')); c.vline(17, 28, 38, rgb('#33200f'))
    for y in range(32, 66, 6): c.hline(12, y, 6, rgb('#33200f'))
    c.rect(8, 22, 14, 7, rgb('#2a2c30')); c.hline(8, 22, 14, rgb('#6a7585')); c.hline(8, 28, 14, rgb('#14161a'))
    c.rect(10, 20, 10, 3, rgb('#3a3d44'))
    h = [16, 19, 17, 21][frame % 4]; sw = [0, 1, -1, 0][frame % 4]
    for i, col in enumerate([P['fire1'], P['fire2'], P['fire3'], P['fire4'], P['fire5']]):
        hh = h - i * 3
        for dy in range(hh):
            half = max(0, (6 - i * 1.1) * (1 - (dy / (hh + 2)) ** 1.4))
            c.hline(int(15 - half + sw * dy // 6), 21 - dy, int(half * 2) + 1, col)
    return c


def build_hd_layers(W=640, H=360):
    """Returns ordered list of (key, canvas, meta)."""
    return [
        ('sky_tile', sky_tile(16, H), dict(tile_x=True, parallax=0.0)),
        ('stars', stars(W, 230, 3), dict(parallax=0.02)),
        ('moon', moon(22, 54), {}),
        ('cloud/0', cloud(170, 26, 3), dict(parallax=0.05)), ('cloud/1', cloud(110, 18, 8), dict(parallax=0.08)),
        ('cloud/2', cloud(220, 22, 5), dict(parallax=0.06)),
        ('hills/far', hills(W, 150, 5, 56, 50, rgb('#3a3566'), rgb('#5a5288')), dict(tile_x=True, parallax=0.15)),
        ('hills/mid', hills(W, 130, 7, 50, 40, rgb('#2c2a58'), rgb('#443f78')), dict(tile_x=True, parallax=0.3)),
        ('hills/near', hills(W, 100, 11, 36, 28, rgb('#1f1e44'), rgb('#33316a')), dict(tile_x=True, parallax=0.5)),
        ('castle', castle_hd(), {}),
        *[(f'pine/{i}', pine_hd(h, i), {}) for i, h in enumerate((56, 70, 46, 62))],
        *[(f'torch/{f}', torch_hd(f), dict(anim='menu_torch', frame_index=f)) for f in range(4)],
        ('ground', ground_strip(W, 64), dict(tile_x=True, parallax=1.0)),
    ]
