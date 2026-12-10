"""Historical frontier and fortification elements (Slavic hillfort style): earth ramparts (Serpent's Walls),
moats, stakes, abatis (zasechnaya cherta), log watchtowers with beacons, kurgans, pagan shrine, domed church."""
import math
from .core import *
from . import buildings as BD
from . import emblems as EM
from .rig import capsule, ell, disc

T = 16
N, E, S_, W = 1, 2, 4, 8


def _seg_dist(px, py, x0, y0, x1, y1):
    dx, dy = x1 - x0, y1 - y0; L2 = dx * dx + dy * dy or 1e-6
    t = max(0.0, min(1.0, ((px - x0) * dx + (py - y0) * dy) / L2))
    qx, qy = x0 + t * dx, y0 + t * dy
    return math.hypot(px - qx, py - qy), qx, qy


def _skeleton(mask):
    segs = []
    if mask & N: segs.append((8, 8, 8, 0))
    if mask & E: segs.append((8, 8, 16, 8))
    if mask & S_: segs.append((8, 8, 8, 16))
    if mask & W: segs.append((8, 8, 0, 8))
    return segs or [(8, 8, 8, 8)]


def rampart(mask, stakes=False, seed=1):
    """Earth bank (grass top, lit N/W slope, shaded S/E slope). 4-bit connection mask like the walls."""
    rng = random.Random(seed * 7 + mask)
    c = Canvas(T, T); segs = _skeleton(mask)
    for y in range(T):
        for x in range(T):
            d, qx, qy = min((_seg_dist(x + .5, y + .5, *s) for s in segs), key=lambda r: r[0])
            if d > 6.0: continue
            lit = (x + .5 - qx) + (y + .5 - qy) < 0
            if d <= 2.6:
                col = [P['gr3'], P['gr3'], P['gr4'], P['gr2']][rng.randrange(4)]
                if rng.random() < .08: col = P['dt3']
            elif d <= 4.4:
                col = (P['dt4'] if rng.random() > .3 else P['dt3']) if lit else (P['dt1'] if rng.random() > .3 else P['dt2'])
            else:
                col = P['dt3'] if lit else P['dt0']
            c.px(x, y, col)
    if stakes:
        for (x0, y0, x1, y1) in segs:
            n = int(max(abs(x1 - x0), abs(y1 - y0)) / 3) + 1
            for k in range(n + 1):
                t = k / max(1, n); sx, sy = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
                capsule(c, (sx, sy - 0.5), (sx, sy - 3.4), 1.9, [P['wood1'], P['wood2'], P['wood4'], P['wood5']])
                c.px(int(sx), int(sy - 4), P['wood5'])
    return c


def moat(mask, wet=True, seed=1):
    """Ditch with sloped banks; wet = water at the bottom."""
    rng = random.Random(seed * 11 + mask)
    c = Canvas(T, T); segs = _skeleton(mask)
    for y in range(T):
        for x in range(T):
            d, qx, qy = min((_seg_dist(x + .5, y + .5, *s) for s in segs), key=lambda r: r[0])
            if d > 6.0: continue
            lit = (x + .5 - qx) + (y + .5 - qy) < 0
            if d <= 2.4:
                col = [P['wa1'], P['wa2'], P['wa2'], P['wa3']][rng.randrange(4)] if wet else [P['dt0'], P['dt1'], P['dt1'], P['dt0']][rng.randrange(4)]
                if wet and rng.random() < .05: col = P['wa4']
            elif d <= 4.2:
                col = (P['dt1'] if lit else P['dt3']) if rng.random() > .25 else P['dt2']
            else:
                col = P['dt3'] if rng.random() > .4 else P['dt2']
            c.px(x, y, col)
    return c


# ------------------------------------------------------------------ abatis (zasechnaya cherta)
def abatis(variant, seed=3):
    rng = random.Random(seed * 17 + variant)
    c = Canvas(32, 16)
    logs = []
    for k in range(8):
        cx = 2 + k * 4 + rng.uniform(-1.5, 1.5); cy = 8 + rng.uniform(-3, 3)
        ang = math.radians(rng.choice([-1, 1]) * rng.uniform(25, 70) + (0 if variant % 2 else 12))
        ln = rng.uniform(7, 11)
        logs.append(((cx - math.cos(ang) * ln, cy - math.sin(ang) * ln), (cx + math.cos(ang) * ln, cy + math.sin(ang) * ln)))
    c.ellipse(16, 11, 15, 5, (0, 0, 0, 55))
    for (a, b) in logs:
        capsule(c, a, b, 2.6, [P['wood1'], P['wood2'], P['wood3'], P['wood4']])
        c.px(int(b[0]), int(b[1]), P['wood5']); c.px(int(a[0]), int(a[1]), P['wood5'])
        mid = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
        for t in (-.25, .15):
            q = (mid[0] + (b[0] - a[0]) * t, mid[1] + (b[1] - a[1]) * t)
            capsule(c, q, (q[0] + rng.uniform(-3, 3), q[1] + rng.uniform(-3, 3)), 1.2, [P['lf0'], P['lf1'], P['lf2']], ink=False)
    return c


# ------------------------------------------------------------------ watchtower, beacon
def watchtower(beacon_frame=None):
    """Log watchtower 32x32 (top view): corner posts, platform rail, pyramid shingle roof OR a beacon fire."""
    c = Canvas(32, 32)
    c.ellipse(17, 18, 14, 13, (0, 0, 0, 60))
    c.rect(2, 2, 27, 27, P['ink']); c.rect(3, 3, 25, 25, P['wood2'])
    for y in range(4, 27, 4): c.hline(3, y, 25, P['wood3']); c.hline(3, y + 1, 25, P['wood1'])
    for (x, y) in ((1, 1), (23, 1), (1, 23), (23, 23)):
        c.rect(x, y, 8, 8, P['ink']); c.rect(x + 1, y + 1, 6, 6, P['wood3']); c.hline(x + 1, y + 1, 6, P['wood5']); c.px(x + 3, y + 3, P['wood1'])
    if beacon_frame is None:
        roof = BD.pyramid_roof(20, [P['wood0'], P['wood1'], P['wood2'], P['wood3'], P['wood4']])
        c.blit(roof, 6, 6)
    else:
        c.rect(9, 9, 14, 14, P['ink']); c.rect(10, 10, 12, 12, P['wood1'])
        for k in range(5): capsule(c, (10, 11 + k * 2), (22, 11 + k * 2), 2.2, [P['wood0'], P['wood1'], P['wood2'], P['wood3']])
        fl = beacon_fire(beacon_frame); c.blit(fl, 8, 2)
    return c


def beacon_fire(frame):
    c = Canvas(16, 20); h = [9, 11, 10, 12][frame % 4]; sw = [0, 1, 0, -1][frame % 4]
    for i, col in enumerate([P['fire1'], P['fire2'], P['fire3'], P['fire4'], P['fire5']]):
        hh = h - i * 2
        for dy in range(max(0, hh)):
            half = max(0, (5 - i * 1.0) * (1 - dy / (hh + 2.0)))
            c.hline(int(8 - half + sw * dy // 5), 17 - dy, int(half * 2) + 1, col)
    return c


def beacon_stack(frame):
    """Free-standing signal-fire stack 16x24."""
    c = Canvas(16, 24)
    c.ellipse(8, 21, 7, 3, (0, 0, 0, 60))
    for k in range(4): capsule(c, (3, 20 - k * 2), (13, 20 - k * 2 - (k % 2)), 2.6, [P['wood0'], P['wood1'], P['wood2'], P['wood3']])
    c.blit(beacon_fire(frame), 0, 4)
    return c


# ------------------------------------------------------------------ kurgan, idols, shrine
def kurgan(variant=0, seed=5):
    rng = random.Random(seed + variant)
    c = Canvas(32, 26)
    c.ellipse(17, 17, 15, 8, (0, 0, 0, 60))
    for y in range(26):
        for x in range(32):
            dx, dy = (x + .5 - 16) / 14.5, (y + .5 - 14) / 10.5
            d = dx * dx + dy * dy
            if d <= 1:
                v = -(dx * -.62 + dy * -.78)
                col = [P['gr1'], P['gr2'], P['gr3'], P['gr4'], P['gr5']][max(0, min(4, int((v * .5 + .5) * 5)))]
                if rng.random() < .06: col = P['gr0']
                c.px(x, y, col)
    c.ellipse(16, 14, 14.8, 10.8, P['ink']) if False else None
    for a in range(0, 360, 24):                                                      # stone ring at the foot
        x, y = 16 + math.cos(math.radians(a)) * 14.0, 17 + math.sin(math.radians(a)) * 7.4
        c.ellipse(x, y, 1.8, 1.4, P['ink']); c.ellipse(x, y, 1.3, 1.0, P['st3']) if a % 48 else c.ellipse(x, y, 1.3, 1.0, P['st4'])
    if variant == 1:
        capsule(c, (16, 16), (16, 5), 1.8, [P['wood1'], P['wood2'], P['wood3'], P['wood4']]); c.rect(17, 5, 5, 3, P['rd3']); c.hline(17, 5, 5, P['rd4'])
    c.outline(P['ink']) if False else None
    return c


def idol(variant=0):
    """Carved wooden idol 20x26 with a ground shadow (variants: silver head / bronze head / plain)."""
    c = Canvas(20, 26)
    c.ellipse(11, 22, 7, 2.6, (0, 0, 0, 60))
    tmp = Canvas(20, 20); EM.sym_pagan(tmp)
    if variant == 1:
        for y in range(20):
            for x in range(20):
                p = tmp.a[y, x]
                if tuple(p[:3]) in (tuple(P['fe4'][:3]), tuple(P['fe5'][:3])): tmp.a[y, x] = P['gold2'] if tuple(p[:3]) == tuple(P['fe4'][:3]) else P['gold3']
    if variant == 2:
        for y in range(20):
            for x in range(20):
                p = tmp.a[y, x]
                if tuple(p[:3]) in (tuple(P['fe4'][:3]), tuple(P['fe5'][:3])): tmp.a[y, x] = P['wood4']
    c.blit(tmp, 0, 4)
    return c


def shrine(seed=2):
    """Kapishche: ring of idols around a stone fire-altar, trampled earth, stones. 56x56."""
    rng = random.Random(seed)
    c = Canvas(56, 56)
    c.ellipse(29, 30, 26, 25, (0, 0, 0, 55))
    for y in range(56):
        for x in range(56):
            d = math.hypot(x + .5 - 28, y + .5 - 28)
            if d <= 25.5:
                col = [P['dt2'], P['dt3'], P['dt3'], P['dt1']][rng.randrange(4)]
                if d > 23: col = P['dt1']
                c.px(x, y, col)
    for a in range(0, 360, 12):
        x, y = 28 + math.cos(math.radians(a)) * 24.5, 28 + math.sin(math.radians(a)) * 24.5
        c.ellipse(x, y, 2.4, 2.0, P['ink']); c.ellipse(x, y, 1.9, 1.5, [P['st2'], P['st3'], P['st4']][(a // 12) % 3])
    c.circle(28, 28, 7.5, P['ink']); c.disc_shaded(28, 28, 6.6, [P['st2'], P['st3'], P['st4'], P['st5']])
    c.circle(28, 28, 4, P['ink']); c.circle(28, 28, 3.2, P['wood0'])
    fl = beacon_fire(1).crop(2, 5, 12, 13); c.blit(fl, 22, 21)
    for k in range(7):
        a = math.radians(k * 360 / 7 - 90)
        x, y = 28 + math.cos(a) * 17.5, 28 + math.sin(a) * 17.5
        c.blit(idol(k % 3).crop(3, 2, 14, 22), int(x - 7), int(y - 14))
    return c


# ------------------------------------------------------------------ church (cross-in-square, 5 domes)
def dome(c, cx, cy, r, ramp, cross=True):
    c.ellipse(cx + 1.5, cy + 2, r + .5, r, (0, 0, 0, 60))
    disc(c, cx, cy, r + .4, [ramp[0], ramp[1], ramp[2], ramp[3]])
    for k in range(8):                                                                # ribs of the onion dome
        a = math.radians(k * 45 + 22)
        for t in range(2, int(r * 10)):
            rr = t / 10.0
            c.px(int(cx + math.cos(a) * rr), int(cy + math.sin(a) * rr), ramp[0] if (k % 2) else ramp[1])
    c.px(int(cx - r * .4), int(cy - r * .5), P['white']); c.px(int(cx - r * .5), int(cy - r * .3), ramp[3])
    if cross:
        c.rect(int(cx) - 1, int(cy) - 2, 3, 4, P['ink']); c.vline(int(cx), int(cy) - 2, 4, ramp[3]); c.hline(int(cx) - 1, int(cy), 3, ramp[3])


def church(variant=0):
    roof = 'green' if variant == 0 else 'blue'
    cv, meta = BD.compose([(1, 0, 1, 3), (0, 1, 3, 1)], roof, door_x=1, chimneys=0, dormers=0, seed=5, fh=8, wall='plaster')
    gold = [P['gold1'], P['gold2'], P['gold3'], P['gold4']]
    dome(cv, 24 + 2, 24 + 2, 9.0, gold)
    for (x, y) in ((24 + 2, 5), (24 + 2, 43), (5, 24 + 2), (43, 24 + 2)): dome(cv, x, y, 4.4, gold if variant == 0 else [P['bl0'], P['bl2'], P['bl3'], P['bl5']])
    meta.update(category='civic', shape='church')
    return cv, meta
