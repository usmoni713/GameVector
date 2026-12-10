"""Siege engines, world props, projectiles, effects."""
import math
from .core import *

W = [P['wood1'], P['wood2'], P['wood3'], P['wood4'], P['wood5']]


def _log(c, x, y, w, h, vertical=False):
    c.rect(x - 1, y - 1, w + 2, h + 2, P['ink'])
    c.rect(x, y, w, h, P['wood3'])
    if vertical:
        c.vline(x, y, h, P['wood5']); c.vline(x + w - 1, y, h, P['wood1'])
    else:
        c.hline(x, y, w, P['wood5']); c.hline(x, y + h - 1, w, P['wood1'])


def _wheel(c, cx, cy, r=3):
    c.circle(cx, cy, r + .8, P['ink']); c.circle(cx, cy, r, P['wood3'])
    c.circle(cx, cy, 1.2, P['fe2']); c.px(cx - 1, cy - 1, P['wood5'])


# ----------------------------------------------------------------- siege (cells 48x48 / 64x64)
def ram(frame=0):
    """Battering ram, 32x48, facing south. frame 0 = back, 1 = forward strike."""
    c = Canvas(32, 48)
    c.ellipse(16, 25, 14, 22, (0, 0, 0, 55))
    for dy in (6, 30):                                     # wheels
        for dx in (3, 28):
            c.rect(dx - 2, dy, 4, 10, P['ink']); c.rect(dx - 1, dy + 1, 2, 8, P['wood1'])
    # hut roof
    c.rect(5, 4, 22, 38, P['ink'])
    for y in range(5, 41):
        for x in range(6, 26):
            c.px(x, y, W[2] if (x // 3) % 2 == 0 else W[1])
    c.vline(6, 5, 36, W[4]); c.vline(25, 5, 36, W[0])
    for y in (10, 20, 30): c.hline(6, y, 20, P['fe1'])
    for y in (10, 20, 30):
        for x in (8, 23): c.px(x, y, P['fe4'])
    c.rect(11, 3, 10, 3, P['ink']); c.rect(12, 3, 8, 2, W[4])
    # ram log
    off = 5 if frame else 0
    c.rect(12, 18 + off, 8, 28, P['ink']); c.rect(13, 19 + off, 6, 26, W[3])
    c.vline(13, 19 + off, 26, W[4]); c.vline(18, 19 + off, 26, W[1])
    c.rect(11, 41 + off if 41 + off < 47 else 46, 10, 3, P['fe1'])
    c.rect(12, 42 + off if 42 + off < 47 else 46, 8, 2, P['fe3']); c.px(13, 42 + off if 42 + off < 47 else 46, P['fe5'])
    return c


def ladder():
    c = Canvas(12, 40)
    c.ellipse(6, 21, 6, 19, (0, 0, 0, 45))
    c.rect(1, 0, 3, 40, P['ink']); c.rect(8, 0, 3, 40, P['ink'])
    c.rect(2, 0, 1, 40, W[3]); c.rect(9, 0, 1, 40, W[3])
    for y in range(3, 38, 5):
        c.rect(3, y, 6, 2, P['ink']); c.hline(3, y, 6, W[4]); c.hline(3, y + 1, 6, W[1])
    for x in (2, 9): c.px(x, 0, P['fe3']); c.px(x, 39, P['fe3'])
    c.rect(0, 0, 4, 3, P['ink']); c.rect(8, 0, 4, 3, P['ink']); c.rect(1, 0, 2, 2, P['fe3']); c.rect(9, 0, 2, 2, P['fe3'])
    return c


def siege_tower(team=None):
    c = Canvas(40, 40)
    c.rect(2, 4, 38, 38, (0, 0, 0, 55))
    for (x, y) in ((0, 4), (32, 4), (0, 30), (32, 30)):               # wheels
        c.rect(x, y, 6, 8, P['ink']); c.rect(x + 1, y + 1, 4, 6, P['wood1'])
    c.rect(4, 0, 32, 40, P['ink'])
    c.rect(5, 1, 30, 38, W[2])
    for x in range(5, 35, 5): c.vline(x, 1, 38, W[1])                 # planks
    for y in (1, 13, 26, 38): c.hline(5, y, 30, W[0])
    c.rect(9, 4, 22, 18, P['ink']); c.rect(10, 5, 20, 16, W[3])       # top platform
    for y in range(5, 21, 4): c.hline(10, y, 20, W[4])
    c.rect(11, 22, 18, 3, P['ink']); c.rect(12, 22, 16, 2, W[4])      # drop bridge
    c.rect(15, 26, 10, 10, P['ink']); c.rect(16, 27, 8, 8, P['bl3'])   # banner (team recolourable)
    c.rect(16, 27, 8, 2, P['bl4']); c.hline(16, 34, 8, P['bl1'])
    c.px(19, 31, P['bl5']); c.px(20, 31, P['bl5']); c.px(20, 30, P['bl5'])
    return c


def catapult(frame=0):
    """Catapult 40x40: frame 0 = loaded (arm back), 1 = released."""
    c = Canvas(40, 40)
    c.ellipse(20, 22, 18, 17, (0, 0, 0, 50))
    for y in (2, 28):
        _log(c, 3, y, 6, 10, True); _log(c, 31, y, 6, 10, True)            # wheels as logs
    _log(c, 8, 4, 24, 5); _log(c, 8, 31, 24, 5)                              # frame rails
    _log(c, 17, 3, 6, 34, True)                                              # keel
    c.rect(9, 17, 22, 5, P['ink']); c.rect(10, 18, 20, 3, W[3])              # axle
    c.rect(18, 17, 4, 5, P['fe1']); c.rect(19, 18, 2, 3, P['fe4'])
    # throwing arm
    if frame == 0:
        c.rect(18, 24, 4, 14, P['ink']); c.rect(19, 24, 2, 13, W[4])
        c.rect(15, 36, 10, 4, P['ink']); c.rect(16, 36, 8, 3, W[2])
        c.circle(20, 36, 2, P['st3'])
    else:
        c.rect(18, 3, 4, 18, P['ink']); c.rect(19, 3, 2, 18, W[4])
        c.rect(15, 0, 10, 4, P['ink']); c.rect(16, 0, 8, 3, W[2])
    for dx in (-5, 5): c.px(20 + dx, 19, P['fe5'])
    return c


def trebuchet(frame=0):
    """Trebuchet 56x56, frame 0 = armed, 1 = fired."""
    c = Canvas(56, 56)
    c.ellipse(28, 29, 25, 24, (0, 0, 0, 50))
    for x in (4, 44):
        _log(c, x, 6, 8, 44, True)                                         # side frames
    for y in (12, 32, 44):
        _log(c, 6, y, 44, 4)                                               # cross beams
    c.rect(26, 1, 4, 54, P['ink']); c.rect(27, 1, 2, 54, W[3])               # mid rail
    # counterweight box
    cw = 6 if frame == 0 else 22
    c.rect(18, cw, 20, 14, P['ink']); c.rect(19, cw + 1, 18, 12, W[2])
    c.rect(20, cw + 2, 16, 10, P['st2']); c.rect(20, cw + 2, 16, 2, P['st4']); c.hline(20, cw + 11, 16, P['st1'])
    # arm + sling
    if frame == 0:
        c.rect(26, 20, 4, 34, P['ink']); c.rect(27, 20, 2, 33, W[4])
        c.line(28, 52, 28, 55, P['par2']); c.circle(28, 54, 1.5, P['st3'])
    else:
        c.rect(26, 3, 4, 34, P['ink']); c.rect(27, 3, 2, 33, W[4])
        c.line(28, 2, 31, 0, P['par2'])
    c.circle(28, 28, 3.4, P['ink']); c.circle(28, 28, 2.6, P['fe3']); c.px(27, 27, P['fe5'])
    return c


# ----------------------------------------------------------------- trees / nature
def tree(seed, size=24, kind='oak'):
    c = Canvas(size, size); rng = random.Random(seed)
    r = size / 2 - 1.5
    cx = cy = size / 2
    c.ellipse(cx + 1, cy + 2, r, r - 1, (0, 0, 0, 60))
    c.circle(cx, cy, r + .9, P['ink'])
    c.disc_shaded(cx, cy, r, [P['lf0'], P['lf1'], P['lf2'], P['lf3'], P['lf4']], light=(-.6, -.7))
    for _ in range(size):                                   # leaf clumps
        a = rng.random() * 6.28; d = rng.random() * (r - 2)
        x, y = int(cx + math.cos(a) * d), int(cy + math.sin(a) * d)
        c.px(x, y, P['lf5'] if x + y < cx + cy else P['lf0'])
        if rng.random() < .5: c.px(x + 1, y, P['lf1'] if x + y >= cx + cy else P['lf4'])
    return c


def pine(seed=1, size=20):
    c = Canvas(size, size + 4)
    cx = size / 2; cy = size / 2 + 1
    c.ellipse(cx + 1, cy + 2, size / 2 - 1, size / 2 - 1, (0, 0, 0, 60))
    for i, rr in enumerate((size / 2 - 1, size / 2 - 4, size / 2 - 7)):   # stacked star rings
        pts = 8
        for k in range(pts * 6):
            a = k / (pts * 6) * 6.28
            rad = rr * (0.8 + .2 * math.cos(a * pts / 2))
            x, y = cx + math.cos(a) * rad, cy + math.sin(a) * rad
            c.circle(x, y, 1.6, [P['lf0'], P['lf1'], P['lf2']][i])
        c.circle(cx - 1, cy - 1, max(1, rr - 3), [P['lf1'], P['lf2'], P['lf3']][i])
    c.circle(cx - 1, cy - 1, 1.6, P['lf4'])
    c.outline(P['ink'])
    return c


def bush(seed=1):
    c = Canvas(16, 16); rng = random.Random(seed)
    c.ellipse(9, 11, 7, 4, (0, 0, 0, 60))
    c.ellipse(8, 8, 6.8, 5.6, P['ink'])
    c.disc_shaded(8, 8, 5.8, [P['lf1'], P['lf2'], P['lf3'], P['lf4']], light=(-.6, -.6))
    for col in (P['lf5'], P['gold3'], P['rd3']) if seed % 2 else (P['lf5'],):
        for _ in range(3): c.px(rng.randrange(4, 12), rng.randrange(4, 11), col)
    return c


def rock(seed=1, size=16):
    c = Canvas(size, size); rng = random.Random(seed)
    c.ellipse(size / 2 + 1, size / 2 + 2, size / 2 - 2, size / 3, (0, 0, 0, 60))
    c.ellipse(size / 2, size / 2, size / 2 - 1.5, size / 2 - 2.5, P['ink'])
    c.disc_shaded(size / 2, size / 2, size / 2 - 2.4, [P['st1'], P['st2'], P['st3'], P['st4'], P['st5']], light=(-.6, -.7))
    for _ in range(4):
        x, y = rng.randrange(4, size - 4), rng.randrange(4, size - 4)
        c.px(x, y, P['st1'])
    return c


def stump():
    c = Canvas(16, 16)
    c.ellipse(9, 10, 6, 3, (0, 0, 0, 60))
    c.circle(8, 8, 5.6, P['ink']); c.circle(8, 8, 4.8, P['wood2'])
    c.circle(8, 8, 3.4, P['sd2']); c.circle(8, 8, 2, P['wood4']); c.px(8, 8, P['wood2'])
    return c


# ----------------------------------------------------------------- objects
def campfire(frame):
    c = Canvas(24, 24)
    c.circle(12, 12, 11, P['ink']); c.circle(12, 12, 10, P['st2'])
    for a in range(0, 360, 30):                                  # ring stones
        x = 12 + math.cos(math.radians(a)) * 8.3; y = 12 + math.sin(math.radians(a)) * 8.3
        c.circle(x, y, 2, P['st4']); c.px(int(x) - 1, int(y) - 1, P['st5'])
    c.circle(12, 12, 6.5, P['ink']); c.circle(12, 12, 5.8, shade(P['wood1'], .8))
    f = frame % 4
    h = [6, 8, 7, 9][f]; sw = [0, 1, -1, 0][f]
    for i, col in enumerate([P['fire1'], P['fire2'], P['fire3'], P['fire4']]):
        hh = h - i * 1.7
        for dy in range(int(hh)):
            half = max(0, (3.6 - i * .8) * (1 - dy / (hh + 1)))
            c.hline(int(12 - half + sw * dy // 4), 15 - dy - i // 2, int(half * 2) + 1, col)
    c.px(12, 11, P['fire5'])
    return c


def torch_prop(frame):
    c = Canvas(8, 16)
    c.rect(3, 6, 2, 9, P['ink']); c.rect(3, 6, 1, 9, P['wood3']); c.rect(4, 6, 1, 9, P['wood1'])
    c.rect(2, 5, 4, 2, P['fe2'])
    h = [5, 6, 5, 7][frame % 4]
    for i, col in enumerate([P['fire2'], P['fire3'], P['fire4']]):
        c.vline(3 + (i == 1), 5 - h + i * 2, h - i, col); c.vline(4, 5 - h + 1 + i * 2, h - i - 1, col)
    return c


def barrel():
    c = Canvas(16, 16)
    c.ellipse(9, 10, 6.5, 4, (0, 0, 0, 60))
    c.circle(8, 8, 6.4, P['ink']); c.circle(8, 8, 5.6, P['wood3'])
    c.ring = None
    c.circle(8, 8, 4, P['wood4']); c.circle(8, 8, 3.4, P['wood3'])
    for a in range(0, 360, 90):
        c.px(int(8 + math.cos(math.radians(a)) * 5), int(8 + math.sin(math.radians(a)) * 5), P['fe2'])
    c.px(8, 8, P['wood1']); c.hline(5, 8, 7, P['wood2'])
    return c


def crate(size=16):
    c = Canvas(size, size)
    c.rect(1, 3, size - 1, size - 1, (0, 0, 0, 60))
    c.rect(0, 0, size, size, P['ink']); c.rect(1, 1, size - 2, size - 2, P['wood3'])
    c.hline(1, 1, size - 2, P['wood5']); c.hline(1, size - 2, size - 2, P['wood1'])
    c.line(2, 2, size - 3, size - 3, P['wood2']); c.line(size - 3, 2, 2, size - 3, P['wood2'])
    c.frame(2, 2, size - 4, size - 4, P['wood1'])
    return c


def haystack():
    c = Canvas(20, 20); rng = random.Random(3)
    c.ellipse(11, 12, 8, 7, (0, 0, 0, 60))
    c.circle(10, 10, 8.8, P['ink'])
    c.disc_shaded(10, 10, 8, [P['sd1'], P['sd2'], P['sd3'], P['sd4']], light=(-.6, -.7))
    for _ in range(26):
        x = rng.randrange(3, 17); y = rng.randrange(3, 17)
        c.px(x, y, P['gold1'] if (x + y) % 3 else P['par5'])
    return c


def banner_pole(frame, team='blue'):
    """Waving banner 16x24 (pole + flag), 4-frame loop. Blue base (recolour via TEAMS)."""
    c = Canvas(16, 24)
    c.rect(2, 0, 2, 24, P['ink']); c.vline(2, 1, 22, P['wood4']); c.vline(3, 1, 22, P['wood1'])
    c.circle(3, 1, 1.8, P['gold3'])
    w = [0, 1, 0, -1][frame % 4]
    for x in range(4, 15):
        wave = int(round(math.sin((x + frame * 2.5) * .8) * 1.2))
        for y in range(3, 12):
            col = P['bl3'] if y < 10 else P['bl2']
            if y == 3: col = P['bl4']
            if y == 11 or (x > 11 and y > 9): col = P['bl1']
            c.px(x, y + wave, col)
        c.px(x, 2 + wave, P['ink']); c.px(x, 12 + wave, P['ink'])
    c.px(8, 6 + int(round(math.sin((8 + frame * 2.5) * .8) * 1.2)), P['bl5'])
    c.px(9, 6 + int(round(math.sin((9 + frame * 2.5) * .8) * 1.2)), P['bl5'])
    return c


def tent(col=None):
    c = Canvas(32, 28)
    c.ellipse(17, 16, 14, 11, (0, 0, 0, 55))
    c.rect(1, 1, 30, 26, P['ink'])
    for y in range(2, 26):
        for x in range(2, 30):
            c.px(x, y, P['par3'] if x < 16 else P['par1'])
    c.vline(15, 2, 24, P['par4']); c.vline(16, 2, 24, P['par0'])
    c.rect(11, 14, 10, 12, P['ink']); c.rect(12, 15, 8, 11, P['wood1'])
    c.hline(2, 2, 28, P['bl3']); c.hline(2, 25, 28, P['bl3'])
    return c


def cart():
    c = Canvas(32, 20)
    c.ellipse(16, 11, 14, 8, (0, 0, 0, 55))
    for x in (4, 24):
        c.rect(x, 0, 4, 4, P['ink']); c.rect(x + 1, 1, 2, 2, P['wood1'])
        c.rect(x, 16, 4, 4, P['ink']); c.rect(x + 1, 17, 2, 2, P['wood1'])
    c.rect(1, 2, 30, 16, P['ink']); c.rect(2, 3, 28, 14, W[2])
    for x in range(2, 30, 4): c.vline(x, 3, 14, W[1])
    c.hline(2, 3, 28, W[4]); c.hline(2, 16, 28, W[0])
    c.rect(2, 8, 12, 5, P['sd2']); c.rect(15, 7, 8, 6, P['wood4'])        # cargo
    return c


def well():
    c = Canvas(20, 20)
    c.ellipse(11, 12, 9, 8, (0, 0, 0, 55))
    c.circle(10, 10, 9, P['ink']); c.circle(10, 10, 8, P['st3'])
    c.disc_shaded(10, 10, 8, [P['st2'], P['st3'], P['st4'], P['st5']], light=(-.6, -.6))
    c.circle(10, 10, 5, P['ink']); c.circle(10, 10, 4.2, P['wa1']); c.px(9, 9, P['wa4']); c.px(11, 11, P['wa3'])
    return c


def sign_post():
    c = Canvas(16, 16)
    c.rect(7, 8, 2, 7, P['ink']); c.rect(7, 8, 1, 7, P['wood3'])
    c.rect(1, 2, 14, 7, P['ink']); c.rect(2, 3, 12, 5, P['wood4']); c.hline(2, 3, 12, P['wood5'])
    c.hline(4, 5, 8, P['wood1']); c.hline(4, 6, 5, P['wood1'])
    return c


# ----------------------------------------------------------------- projectiles (facing east)
def proj(kind):
    if kind == 'arrow':
        c = Canvas(12, 5); c.hline(1, 2, 9, P['wood4']); c.hline(1, 3, 9, P['wood1'])
        c.px(10, 2, P['fe5']); c.px(11, 2, P['fe4']); c.px(9, 1, P['fe3']); c.px(9, 3, P['fe3'])
        c.px(0, 1, P['red_roof4']); c.px(0, 3, P['red_roof4']); c.px(1, 1, P['par4']); c.px(1, 3, P['par4'])
    elif kind == 'bolt':
        c = Canvas(9, 5); c.hline(0, 2, 7, P['wood3']); c.px(7, 2, P['fe5']); c.px(8, 2, P['fe4'])
        c.px(6, 1, P['fe3']); c.px(6, 3, P['fe3']); c.px(0, 1, P['fe2']); c.px(0, 3, P['fe2'])
    elif kind == 'fire_arrow':
        c = proj('arrow'); c.px(10, 1, P['fire3']); c.px(11, 1, P['fire4']); c.px(10, 3, P['fire2']); c.px(11, 3, P['fire3'])
        c.px(9, 2, P['fire4']); c.px(10, 2, P['fire5'])
    elif kind == 'stone':
        c = Canvas(8, 8); c.circle(4, 4, 3.8, P['ink']); c.disc_shaded(4, 4, 3, [P['st2'], P['st3'], P['st4'], P['st5']])
    elif kind == 'boulder':
        c = Canvas(12, 12); c.circle(6, 6, 5.8, P['ink']); c.disc_shaded(6, 6, 5, [P['st1'], P['st2'], P['st3'], P['st4'], P['st5']])
    elif kind == 'fireball':
        c = Canvas(10, 10); c.circle(5, 5, 4.6, P['fire1']); c.circle(5, 5, 3.4, P['fire2'])
        c.circle(5, 5, 2.2, P['fire3']); c.circle(5, 5, 1.1, P['fire5'])
    return c


# ----------------------------------------------------------------- effects (frames)
def fx_hit(frame):
    c = Canvas(16, 16); n = [2, 4, 6, 7][frame]
    for a in range(0, 360, 45):
        for r in range(max(0, n - 3), n):
            c.px(int(8 + math.cos(math.radians(a)) * r), int(8 + math.sin(math.radians(a)) * r),
                 [P['fire5'], P['fire4'], P['fire3'], P['fire2']][frame])
    if frame < 2: c.circle(8, 8, 2.5 - frame, P['white'])
    return c


def fx_dust(frame):
    c = Canvas(16, 16); r = [2, 4, 5.5, 6.5][frame]; al = [200, 170, 110, 50][frame]
    for a in range(0, 360, 60):
        x = 8 + math.cos(math.radians(a)) * r * .7; y = 8 + math.sin(math.radians(a)) * r * .7
        c.circle(x, y, 2 + frame * .5, (200, 180, 140, al))
    return c


def fx_smoke(frame):
    c = Canvas(16, 16); r = [3, 4, 5, 6][frame]; al = [160, 140, 100, 50][frame]
    c.circle(8, 8 - frame, r, (60, 56, 54, al)); c.circle(6, 9 - frame, r - 1.5, (90, 86, 82, al))
    return c


def fx_explosion(frame):
    c = Canvas(32, 32); r = [4, 8, 12, 14, 15][frame]
    cols = [P['fire5'], P['fire4'], P['fire3'], P['fire2'], P['fire1']]
    for i, col in enumerate(cols):
        rr = r - i * (2 if frame < 3 else 3)
        if rr > 0: c.circle(16, 16, rr, col if frame < 4 else (*col[:3], 150))
    if frame >= 3:
        for k in range(10):
            a = k * 36 + frame * 11
            c.circle(16 + math.cos(math.radians(a)) * (r - 1), 16 + math.sin(math.radians(a)) * (r - 1), 1.5, (50, 46, 44, 190))
    return c


def fx_flame(frame):
    c = Canvas(16, 16); h = [8, 10, 9, 11][frame]
    for i, col in enumerate([P['fire1'], P['fire2'], P['fire3'], P['fire4']]):
        hh = h - i * 2
        for dy in range(hh):
            half = max(0, (4 - i * .9) * (1 - dy / (hh + 1.5)))
            c.hline(int(8 - half + [0, 1, 0, -1][frame] * dy // 5), 14 - dy - i, int(half * 2) + 1, col)
    return c


def select_ring(frame, r=10):
    c = Canvas(r * 2 + 4, r * 2 + 4); cx = cy = r + 2
    for a in range(0, 360, 6):
        on = ((a // 30) + frame) % 2 == 0
        col = P['gold4'] if on else P['gold1']
        c.px(int(cx + math.cos(math.radians(a)) * r), int(cy + math.sin(math.radians(a)) * r * .75), col)
    return c


def shadow_blob(w=16, h=8):
    c = Canvas(w, h); c.ellipse(w / 2, h / 2, w / 2 - .5, h / 2 - .5, (0, 0, 0, 70)); return c
