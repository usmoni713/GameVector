"""More layers for the main-menu scene (640x360 'HD' scene of menu_parts_hd).

Adds, back to front: far mountains, moon rays, horizon glow, 3 fog bands, birds, torch + window glow,
embers, fireflies, star twinkles, foreground rocks/grass, pine branches, vignette, film grain,
plus UI ornaments (corner, divider, ribbon, panel shadow).  A small compositor renders any subset
(alpha + additive blending) and exports every layer as its own 640x360 PNG.
"""
import math
import numpy as np
from PIL import Image, ImageDraw
from .core import *
from .upgrade import BAYER, hsh

W, H = 640, 360


# ----------------------------------------------------------------------------- helpers
def dq(a, x, y, levels=4):
    """Ordered-dither quantisation of a 0..1 alpha to `levels` discrete steps -> 0..255."""
    v = max(0.0, min(1.0, a)) * levels
    b = math.floor(v)
    return int(round((b + (1 if BAYER[y % 4, x % 4] < v - b else 0)) / levels * 255))


def _ridge(n, seed, amp, base, periods=((2, .5), (5, 1.3), (11, .2), (23, 2.1))):
    xs = np.arange(n)
    h = np.full(n, float(base))
    for i, (k, ph) in enumerate(periods):
        a = amp / (1.0 + i * 1.6)
        h += a * (1 - np.abs(np.sin(2 * np.pi * k * xs / n + ph + seed)))
    return h


def _tile_noise(w, h, cell, seed, octaves=3):
    """Horizontally tileable value noise 0..1."""
    out = np.zeros((h, w)); amp = 1.0; tot = 0
    for o in range(octaves):
        c = max(2, cell // (2 ** o)); gw = max(1, w // c); gh = h // c + 2
        g = np.array([[hsh(i % gw, j, seed + o * 7) for i in range(gw + 1)] for j in range(gh + 1)])
        yy, xx = np.mgrid[0:h, 0:w]
        fx = (xx / c); fy = (yy / c); x0 = fx.astype(int) % gw; x1 = (x0 + 1) % gw; y0 = fy.astype(int); y1 = y0 + 1
        tx = fx - np.floor(fx); ty = fy - np.floor(fy); tx = tx * tx * (3 - 2 * tx); ty = ty * ty * (3 - 2 * ty)
        v = g[y0, x0] * (1 - tx) * (1 - ty) + g[y0, x1] * tx * (1 - ty) + g[y1, x0] * (1 - tx) * ty + g[y1, x1] * tx * ty
        out += v * amp; tot += amp; amp *= .5
    return out / tot


# ----------------------------------------------------------------------------- scene layers (all drawn in 640x360 space)
def mountains_far():
    h = 120; c = Canvas(W, h)
    r = _ridge(W, 0.7, 36, 30)
    for x in range(W):
        top = int(r[x])
        for y in range(top, h):
            t = (y - top) / max(1, h - top)
            col = mix((62, 42, 98, 255), (112, 66, 118, 255), min(1, y / h * 1.1))
            if y - top < 2: col = (138, 114, 176, 255) if top < 50 else (96, 72, 140, 255)         # snow / rim
            elif y - top < 4 and (x + y) % 2 == 0 and top < 44: col = (110, 88, 156, 255)
            c.px(x, y, col)
    # haze fade at the bottom
    for y in range(h - 36, h):
        for x in range(W):
            if c.a[y, x, 3]:
                al = dq((y - (h - 36)) / 36 * .8, x, y, 4)
                c.a[y, x, :3] = (np.array(c.a[y, x, :3], float) * (1 - al / 255) + np.array((150, 90, 128)) * al / 255).astype(np.uint8)
    return c


def fog(kind):
    spec = {'far': (44, (176, 134, 190), .50, 5), 'mid': (52, (128, 104, 176), .62, 9), 'near': (60, (74, 72, 136), .72, 13)}[kind]
    h, col, mx, seed = spec
    c = Canvas(W, h)
    N = _tile_noise(W, h, 40, seed, 3)
    for y in range(h):
        prof = math.exp(-((y - h * .56) / (h * .30)) ** 2)
        for x in range(W):
            a = prof * max(0, (N[y, x] - .28) / .72) * mx * 1.5
            al = dq(a, x, y, 4)
            if al: c.px(x, y, (*col, min(al, int(255 * mx))))
    return c


def moon_rays():
    c = Canvas(W, H); mx, my = 291, 69
    for y in range(my, 300):
        for x in range(W):
            dx, dy = x - mx, y - my
            d = math.hypot(dx, dy)
            if d < 30: continue
            ang = math.degrees(math.atan2(dy, dx))                     # 0=right, 90=down
            a = 0
            for k, a0 in enumerate((52, 68, 82, 96, 110, 126)):
                w = 3.2 + (k % 3)
                diff = abs(ang - a0)
                if diff < w: a = max(a, (1 - diff / w) * (.30 if k % 2 else .20))
            a *= max(0, 1 - d / 250) * (.7 + .3 * math.sin(d * .08))
            al = dq(a * .22, x, y, 5)
            if al: c.px(x, y, (190, 190, 255, al))
    return c


def horizon_glow():
    c = Canvas(W, 130)
    for y in range(130):
        prof = math.exp(-((y - 70) / 34.0) ** 2)
        for x in range(W):
            al = dq(prof * .20 * (.85 + .15 * math.sin(x * .02)), x, y, 5)
            if al: c.px(x, y, (255, 150, 96, al))
    return c


def bird(f):
    c = Canvas(11, 7); col = (12, 8, 30, 255)
    pts = {0: [(0, 1), (1, 2), (2, 3), (3, 4), (4, 4), (5, 5), (6, 4), (7, 4), (8, 3), (9, 2), (10, 1)],
           1: [(0, 3), (1, 3), (2, 4), (3, 4), (4, 4), (5, 5), (6, 4), (7, 4), (8, 4), (9, 3), (10, 3)],
           2: [(0, 5), (1, 5), (2, 5), (3, 5), (4, 5), (5, 5), (6, 5), (7, 5), (8, 5), (9, 5), (10, 5)],
           3: [(0, 3), (1, 3), (2, 4), (3, 4), (4, 4), (5, 5), (6, 4), (7, 4), (8, 4), (9, 3), (10, 3)]}[f]
    for x, y in pts: c.px(x, y, col)
    return c


BIRD_FLOCK = [(80, 96, 0), (96, 88, 1), (108, 100, 2), (62, 104, 3), (440, 60, 1), (458, 54, 2), (470, 64, 0)]


def torch_glow(f):
    S = 96; c = Canvas(S, S); r = [40, 44, 42, 46][f]
    for y in range(S):
        for x in range(S):
            d = math.hypot(x + .5 - S / 2, y + .5 - S / 2) / r
            if d >= 1: continue
            al = dq((1 - d) ** 1.8 * .55, x, y, 5)
            if al: c.px(x, y, (255, 150 + f * 6, 70, al))
    return c


def castle_glow(castle, f):
    """Soft additive halo around every lit window of the castle sprite (RGBA array)."""
    h, w = castle.shape[:2]; c = Canvas(w, h)
    win = (castle[..., 0] > 225) & (castle[..., 1] > 150) & (castle[..., 2] < 110) & (castle[..., 3] == 255)
    from scipy import ndimage
    lab, n = ndimage.label(win)
    for i in range(1, n + 1):
        ys, xs = np.nonzero(lab == i)
        cx, cy = xs.mean(), ys.mean()
        R = 5 + 1.1 * math.sqrt(len(xs))
        k = [1.0, .78, .92][f] if (i + f) % 4 else [.7, 1.0, .85][f]
        for y in range(max(0, int(cy - R) - 1), min(h, int(cy + R) + 2)):
            for x in range(max(0, int(cx - R) - 1), min(w, int(cx + R) + 2)):
                d = math.hypot(x - cx, y - cy) / R
                if d < 1 and not win[y, x]:
                    al = dq((1 - d) ** 2 * .42 * k, x, y, 5)
                    if al: c.px(x, y, (255, 190, 70, al))
    return c


def ember(f):
    c = Canvas(3, 3)
    cols = [(255, 214, 96, 255), (255, 150, 60, 255), (230, 90, 40, 220), (150, 50, 40, 150)]
    c.px(1, 1, cols[f])
    if f < 2:
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)): c.px(1 + dx, 1 + dy, (*cols[f + 1][:3], 90))
    return c


def firefly(f):
    c = Canvas(5, 5); a = [255, 200, 130, 200][f]
    c.px(2, 2, (220, 255, 140, a))
    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)): c.px(2 + dx, 2 + dy, (170, 240, 90, a // 3))
    return c


def twinkle(f):
    c = Canvas(7, 7); col = (255, 250, 222)
    c.px(3, 3, (*col, 255))
    if f in (1, 3):
        for d in (1,): c.px(3 + d, 3, (*col, 190)); c.px(3 - d, 3, (*col, 190)); c.px(3, 3 + d, (*col, 190)); c.px(3, 3 - d, (*col, 190))
    if f == 2:
        for d in (1, 2, 3):
            al = 230 - d * 55
            c.px(3 + d, 3, (*col, al)); c.px(3 - d, 3, (*col, al)); c.px(3, 3 + d, (*col, al)); c.px(3, 3 - d, (*col, al))
    return c


TWINKLES = [(52, 26), (172, 60), (410, 20), (560, 44), (330, 120), (96, 140)]


def fg_ground():
    h = 46; c = Canvas(W, h); dark = (6, 6, 20, 255); rim = (34, 34, 78, 255)
    r = _ridge(W, 2.1, 14, 14, ((3, .2), (9, 1.1), (21, .4), (47, 2.2)))
    for x in range(W):
        top = int(r[x])
        for y in range(top, h): c.px(x, y, dark)
        if hsh(x, 3, 9) < .22:                                             # grass blades
            ln = 2 + int(hsh(x, 5, 9) * 6)
            for k in range(ln): c.px(x + (k // 3) * (1 if hsh(x, 7, 9) > .5 else -1), top - k, dark)
        c.px(x, top, rim) if hsh(x, 1, 4) < .5 else None
    for rx, rw, rh in ((40, 34, 16), (210, 46, 22), (460, 40, 18), (590, 30, 14)):     # boulders
        for y in range(h):
            for x in range(rx, min(W, rx + rw)):
                u = (x - rx - rw / 2) / (rw / 2); top = h - rh * math.sqrt(max(0, 1 - u * u)) - 8
                if y >= top: c.px(x, y, rim if y - top < 1.2 and u < .1 else dark)
    return c


def _branch(seed, w=170, h=110):
    c = Canvas(w, h); dark = (5, 5, 16, 255); rim = (30, 30, 70, 255)
    im = Image.new('L', (w, h), 0); d = ImageDraw.Draw(im)
    def limb(x, y, ang, ln, th, depth):
        for i in range(ln):
            nx, ny = x + math.cos(ang), y + math.sin(ang)
            d.line([(x, y), (nx, ny)], fill=255, width=max(1, th))
            x, y = nx, ny
            if i % 7 == 3 and depth < 3:
                side = 1 if hsh(i, depth, seed) > .5 else -1
                limb(x, y, ang + side * (.9 + .5 * hsh(i, 9, seed)), int(ln * .45), 1, depth + 1)
            if depth >= 1 or i > ln * .4:                                  # needle tufts
                for s in (-1, 1):
                    d.line([(x, y), (x + s * 3, y + 3)], fill=255); d.line([(x, y), (x + s * 2, y + 5)], fill=255)
        return
    limb(2, 8, .35, 118, 3, 0); limb(4, 30, .55, 90, 2, 1)
    limb(0, 58, .75, 60, 2, 1)
    m = np.array(im) > 0
    for y in range(h):
        for x in range(w):
            if m[y, x]: c.px(x, y, rim if (y == 0 or not m[y - 1, x]) and hsh(x, y, seed) < .5 else dark)
    return c


def vignette():
    c = Canvas(W, H)
    for y in range(H):
        for x in range(W):
            d = ((x - W / 2) / (W / 2)) ** 2 * .9 + ((y - H / 2) / (H / 2)) ** 2 * 1.1
            al = dq(max(0, d - .38) * .62, x, y, 6)
            if al: c.px(x, y, (8, 6, 24, min(al, 190)))
    return c


def grain(S=64):
    c = Canvas(S, S)
    for y in range(S):
        for x in range(S):
            hv = hsh(x, y, 77)
            if hv < .07: c.px(x, y, (255, 255, 255, 20))
            elif hv > .91: c.px(x, y, (0, 0, 0, 30))
    return c


def ui_shade_left():
    c = Canvas(250, H)
    for y in range(H):
        for x in range(250):
            al = dq(max(0, 1 - x / 250.0) * .75, x, y, 6)
            if al: c.px(x, y, (10, 12, 26, al))
    return c


# ----------------------------------------------------------------------------- ornaments
def orn_corner():
    c = Canvas(16, 16); g = [P['gold1'], P['gold2'], P['gold3'], P['gold4']]
    for i in range(14):
        c.px(2 + i, 1, g[2]); c.px(2 + i, 2, g[1]) if i < 12 else None
        c.px(1, 2 + i, g[2]); c.px(2, 2 + i, g[1]) if i < 12 else None
    for (x, y) in ((1, 1), (2, 2)): c.px(x, y, g[3])
    for (x, y) in ((4, 4), (5, 4), (6, 5), (6, 6), (5, 7), (4, 7), (3, 6)): c.px(x, y, g[3] if x + y < 10 else g[2])     # curl
    c.px(8, 4, g[3]); c.px(4, 8, g[3]); c.px(11, 1, g[3]); c.px(1, 11, g[3])
    c.outline(P['ink'])
    return c


def orn_divider(w=96):
    c = Canvas(w, 9); g = [P['gold1'], P['gold2'], P['gold3'], P['gold4']]; cx = w // 2
    for i in range(1, cx - 6):
        t = i / (cx - 6)
        y = 4 + (1 if i % 12 > 6 and i > 8 else 0) * 0
        c.px(cx - 6 - i, 4, g[2] if t < .7 else g[1]); c.px(cx + 5 + i, 4, g[2] if t < .7 else g[1])
        if i % 12 in (5, 6) and i > 8:
            c.px(cx - 6 - i, 3, g[3]); c.px(cx + 5 + i, 3, g[3])
    for (dx, dy) in ((0, -3), (-1, -2), (0, -2), (1, -2), (-2, -1), (-1, -1), (0, -1), (1, -1), (2, -1), (-3, 0), (-2, 0), (-1, 0), (0, 0), (1, 0), (2, 0), (3, 0), (-2, 1), (-1, 1), (0, 1), (1, 1), (2, 1), (-1, 2), (0, 2), (1, 2), (0, 3)):
        c.px(cx + dx, 4 + dy, g[3] if dx + dy < 0 else (g[2] if dx + dy == 0 else g[1]))
    c.px(cx, 4, P['rd3'])
    c.px(2, 4, g[3]); c.px(w - 3, 4, g[3])
    c.outline(P['ink'])
    return c


def orn_ribbon(w=190, h=24):
    c = Canvas(w, h); rd = [P['rd1'], P['rd2'], P['rd3'], P['rd4']]; tw = 16; mid = h // 2 + 1
    for side in (0, 1):                                                # tails (behind the body, 3px lower)
        x0 = 0 if side == 0 else w - tw
        for y in range(6, h - 1):
            for x in range(tw):
                ox = x if side == 0 else tw - 1 - x
                if abs(y - mid - 1) <= 6 - ox: continue                # swallow-tail notch
                c.px(x0 + x, y, rd[0] if (x + y) % 5 else rd[1])
    for y in range(2, h - 5):                                          # body
        t = (y - 2) / (h - 7)
        for x in range(10, w - 10):
            c.px(x, y, rd[3] if t < .16 else rd[2] if t < .55 else rd[1] if t < .86 else rd[0])
    for k in range(7):                                                 # fold shadows under the body ends
        for x in (10 + k, w - 11 - k): c.px(x, h - 5 + (6 - k) // 3, rd[0])
    for x in range(14, w - 14, 6): c.px(x, 3, P['gold3']); c.px(x, h - 7, P['gold1'])
    c.outline(P['ink'])
    return c


def panel_shadow(s=28):
    c = Canvas(s, s)
    for y in range(s):
        for x in range(s):
            d = min(x, y, s - 1 - x, s - 1 - y)
            al = dq((d / 10.0) ** 1.4 * .62, x, y, 5)
            if al: c.px(x, y, (6, 6, 20, al))
    return c


# ----------------------------------------------------------------------------- compositor
def over(dst, src, x, y):
    h, w = src.shape[:2]
    x0, y0 = max(0, x), max(0, y); x1, y1 = min(dst.shape[1], x + w), min(dst.shape[0], y + h)
    if x1 <= x0 or y1 <= y0: return
    s = src[y0 - y:y1 - y, x0 - x:x1 - x].astype(float); d = dst[y0:y1, x0:x1].astype(float)
    sa = s[..., 3:4] / 255; da = d[..., 3:4] / 255; oa = sa + da * (1 - sa)
    rgb = (s[..., :3] * sa + d[..., :3] * da * (1 - sa)) / np.maximum(oa, 1e-6)
    dst[y0:y1, x0:x1] = np.concatenate([rgb, oa * 255], axis=2).astype(np.uint8)


def add(dst, src, x, y):
    h, w = src.shape[:2]
    x0, y0 = max(0, x), max(0, y); x1, y1 = min(dst.shape[1], x + w), min(dst.shape[0], y + h)
    if x1 <= x0 or y1 <= y0: return
    s = src[y0 - y:y1 - y, x0 - x:x1 - x].astype(float); d = dst[y0:y1, x0:x1].astype(float)
    d[..., :3] = np.clip(d[..., :3] + s[..., :3] * s[..., 3:4] / 255, 0, 255)
    dst[y0:y1, x0:x1] = d.astype(np.uint8)


def render_layer(spec, getter, t=0, scroll=0.0):
    """Render ONE layer into a full 640x360 RGBA array (additive layers keep colour in RGB, intensity in A)."""
    out = np.zeros((H, W, 4), np.uint8)
    part = getter(spec['part'], t)
    px = int(round(spec['x'] - scroll * spec.get('parallax', 0)))
    if spec.get('repeat_x'):
        pw = part.shape[1]; start = -((-px) % pw) if px > 0 else px % pw - pw if False else (px % pw) - pw
        for x in range(start, W, pw): over(out, part, x, spec['y'])
    elif spec.get('instances'):
        for (ix, iy, off) in spec['instances']:
            over(out, getter(spec['part'], t + off), ix - int(scroll * spec.get('parallax', 0)), iy)
    else:
        over(out, part, px, spec['y'])
    return out


def composite(layers, getter, t=0, scroll=0.0, only=None):
    can = np.zeros((H, W, 4), np.uint8)
    for sp in layers:
        if only is not None and sp['name'] not in only: continue
        if sp.get('hidden'): continue
        lay = render_layer(sp, getter, t, scroll)
        lay[..., 3] = (lay[..., 3].astype(float) * sp.get('opacity', 1.0)).astype(np.uint8)
        (add if sp.get('blend') == 'add' else over)(can, lay, 0, 0)
    return can
