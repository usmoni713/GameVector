"""Fortifications and buildings, split into modular 16px pieces."""
from .core import *

T = 16
# 4-bit connection mask for wall autotiles
CN, CE, CS, CW = 1, 2, 4, 8
WALL_MASKS = list(range(16))

STONE = dict(band=P['st1'], band_hi=P['st2'], walk=[P['st3'], P['st4'], P['st4'], P['st5']],
             m_top=P['st6'], m_body=P['st4'], m_side=P['st2'], m_bot=P['st1'], seam=P['st2'],
             post=P['st4'], post_hi=P['st6'], post_sh=P['st2'], kind='stone')
WOOD = dict(band=P['wood0'], band_hi=P['wood1'], walk=[P['wood2'], P['wood3'], P['wood3'], P['wood4']],
            m_top=P['wood5'], m_body=P['wood4'], m_side=P['wood3'], m_bot=P['wood1'], seam=P['wood1'],
            post=P['wood4'], post_hi=P['wood5'], post_sh=P['wood2'], kind='wood')


def _walk(sty, seed):
    c = Canvas(T, T); rng = random.Random(seed)
    for y in range(T):
        for x in range(T):
            c.px(x, y, rng.choice(sty['walk']) if rng.random() < .35 else sty['walk'][1])
    if sty['kind'] == 'stone':
        for y in (3, 7, 11, 15):
            c.hline(0, y, T, sty['seam'])
        for y, offs in ((0, 5), (4, 13), (8, 5), (12, 13)):
            for yy in range(3): c.px(offs, y + yy if y + yy < T else 0, sty['seam'])
    else:
        for y in (3, 7, 11, 15): c.hline(0, y, T, sty['band'])
        for y, offs in ((0, 6), (4, 12), (8, 3), (12, 9)):
            c.px(offs, y, sty['band']); c.px(offs, y + 1, sty['band'])
    return c


def _north_layer(sty):
    """Parapet + merlons for the north edge only (transparent elsewhere)."""
    c = Canvas(T, T)
    c.rect(0, 0, T, 5, sty['band'])
    c.hline(0, 4, T, sty['band_hi'])
    for x0 in (2, 10):                                 # merlons: period 8, seamless
        c.rect(x0, 0, 4, 4, sty['m_body'])
        c.hline(x0, 0, 4, sty['m_top'])
        c.vline(x0 + 3, 1, 3, sty['m_side'])
        c.hline(x0, 3, 4, sty['m_bot'])
    c.hline(0, 4, T, sty['band_hi'])
    return c


def _corner_post(sty):
    c = Canvas(6, 6)
    c.rect(0, 0, 6, 6, sty['post']); c.hline(0, 0, 6, sty['post_hi']); c.vline(0, 0, 6, sty['post_hi'])
    c.hline(0, 5, 6, sty['m_bot']); c.vline(5, 0, 6, sty['post_sh'])
    c.px(2, 2, sty['post_hi']); c.px(3, 2, sty['post_hi'])
    return c


def wall_tile(mask, sty, seed=1):
    c = _walk(sty, seed)
    layer = _north_layer(sty)
    sides = [(CN, 0), (CE, 3), (CS, 2), (CW, 1)]       # (bit, ccw-rotations from north)
    outer = {b: not (mask & b) for b, _ in sides}
    for b, k in sides:
        if outer[b]:
            c.blit(layer.rot(k) if k else layer, 0, 0)
    post = _corner_post(sty)
    if outer[CN] and outer[CW]: c.blit(post, 0, 0)
    if outer[CN] and outer[CE]: c.blit(post, T - 6, 0)
    if outer[CS] and outer[CW]: c.blit(post, 0, T - 6)
    if outer[CS] and outer[CE]: c.blit(post, T - 6, T - 6)
    return c


def palisade_tile(mask):
    """Thin log wall: row of round log tops along the connected arms."""
    c = Canvas(T, T)
    logs = []
    for i in range(4):
        if mask & CW: logs.append((2 + i * 4, 8)) if i < 2 else None
        if mask & CE: logs.append((10 + (i - 2) * 4, 8)) if i >= 2 else None
        if mask & CN: logs.append((8, 2 + i * 4)) if i < 2 else None
        if mask & CS: logs.append((8, 10 + (i - 2) * 4)) if i >= 2 else None
    if mask not in (CE | CW, CN | CS):
        logs.append((8, 8))
    for (x, y) in sorted(set(logs), key=lambda p: (p[1], p[0])):
        c.circle(x, y, 3.7, P['ink'])
        c.disc_shaded(x, y, 3.0, [P['wood2'], P['wood3'], P['wood4'], P['wood4'], P['wood5']], light=(-.6, -.7))
        c.px(x - 1, y - 1, P['wood5'])
        c.px(x + 1, y + 1, P['wood2'])
        c.px(x, y, P['wood1'])
    c.outline(P['ink'])
    return c


# ------------------------------------------------------------------ towers
def tower_round():
    """32x32 stone round tower: merlon ring + floor + trapdoor."""
    c = Canvas(32, 32)
    c.ellipse(16, 17, 15.6, 15.6, (0, 0, 0, 60))
    c.circle(16, 16, 15.6, P['ink'])
    c.disc_shaded(16, 16, 15, [P['st1'], P['st2'], P['st3'], P['st4']], light=(-.4, -.5))
    import math
    for i in range(16):                                     # merlon ring
        a = i / 16 * 2 * math.pi
        cx, cy = 16 + math.cos(a) * 13.2, 16 + math.sin(a) * 13.2
        c.rect(int(cx - 2), int(cy - 2), 4, 4, P['ink'])
        c.rect(int(cx - 2) + 0, int(cy - 2) + 0, 3, 3, P['st4'])
        c.px(int(cx - 2), int(cy - 2), P['st6']); c.px(int(cx - 1), int(cy - 2), P['st5'])
    c.circle(16, 16, 10.2, P['st1'])
    c.disc_shaded(16, 16, 9.4, [P['st3'], P['st4'], P['st4'], P['st5']], light=(-.3, -.4))
    rng = random.Random(4)
    for _ in range(26):
        x, y = rng.randrange(7, 25), rng.randrange(7, 25)
        if (x - 16) ** 2 + (y - 16) ** 2 < 80: c.px(x, y, P['st3'])
    c.circle(16, 16, 3.6, P['ink'])
    c.circle(16, 16, 3, P['wood3'])
    c.px(15, 15, P['wood5']); c.px(16, 15, P['wood4']); c.px(15, 16, P['wood4'])
    c.px(16, 16, P['wood1'])
    return c


def tower_wood():
    c = Canvas(32, 32)
    c.rect(1, 2, 30, 30, (0, 0, 0, 60))
    c.rect(0, 0, 30, 30, P['ink'])
    c.rect(1, 1, 28, 28, P['wood2'])
    for i in range(1, 29, 4):                               # outer planks
        c.hline(1, i, 28, P['wood3'])
    c.rect(4, 4, 22, 22, P['wood1'])
    for y in range(5, 25, 4):                               # inner platform planks
        c.rect(5, y, 20, 3, P['wood4']); c.hline(5, y, 20, P['wood5']); c.hline(5, y + 3, 20, P['wood1'])
    for (x, y) in ((0, 0), (23, 0), (0, 23), (23, 23)):       # corner posts
        c.rect(x, y, 7, 7, P['ink']); c.rect(x + 1, y + 1, 5, 5, P['wood3'])
        c.hline(x + 1, y + 1, 5, P['wood5']); c.px(x + 3, y + 3, P['wood1'])
    c.circle(15, 15, 3.2, P['ink']); c.circle(15, 15, 2.5, P['wood3'])
    c.px(14, 14, P['wood5']); c.px(15, 15, P['wood1'])
    return c


# ------------------------------------------------------------------ gates (32x16, horizontal)
def gate(kind, is_open, base):
    c = base.copy()
    x0, x1, y0, y1 = 6, 26, 2, 14
    if is_open:
        c.rect(x0, y0, x1 - x0, y1 - y0, P['ink'])
        c.rect(x0 + 1, y0 + 1, x1 - x0 - 2, y1 - y0 - 2, (28, 24, 20, 255))
        for dx in (0, x1 - x0 - 4):                           # swung-open leaves
            c.rect(x0 + dx, y0 - 1, 4, y1 - y0 + 2, P['ink'])
            c.rect(x0 + dx + 1, y0, 2, y1 - y0, P['wood3'])
            c.vline(x0 + dx + 1, y0, y1 - y0, P['wood5'])
    else:
        c.rect(x0 - 1, y0 - 1, x1 - x0 + 2, y1 - y0 + 2, P['ink'])
        for x in range(x0, x1):
            col = P['wood3'] if ((x - x0) // 3) % 2 == 0 else P['wood2']
            c.vline(x, y0, y1 - y0, col)
            if (x - x0) % 3 == 0: c.vline(x, y0, y1 - y0, P['wood4'])
        c.hline(x0, y0, x1 - x0, P['wood1'])
        c.hline(x0, y1 - 1, x1 - x0, P['wood1'])
        c.vline((x0 + x1) // 2, y0, y1 - y0, P['ink'])        # centre seam
        if kind in ('wood', 'reinforced'):
            for y in (4, 11):
                c.hline(x0, y, x1 - x0, P['fe1'] if kind == 'reinforced' else P['wood1'])
                if kind == 'reinforced':
                    c.hline(x0, y - 1, x1 - x0, P['fe3'])
                    for x in range(x0 + 2, x1 - 1, 4): c.px(x, y, P['fe5'])
        if kind == 'palisade':
            pass
        c.rect(15, 7, 2, 3, P['gold2'])                         # handle plate
        c.px(15, 7, P['gold4'])
    return c


# ------------------------------------------------------------------ roofs (3x3 slice sets)
def roof_set(ramp, seed=2):
    """Returns dict of 9 pieces: tl,t,tr,l,c,r,bl,b,br (16x16).
    ramp: 5 colours dark->light."""
    d0, d1, d2, d3, d4 = ramp
    pieces = {}
    for name in ('tl', 't', 'tr', 'l', 'c', 'r', 'bl', 'b', 'br'):
        c = Canvas(T, T)
        rng = random.Random(seed + hash(name) % 50)
        for y in range(T):
            row = y // 4
            for x in range(T):
                sx = (x + (4 if row % 2 else 0)) % 8
                col = d2
                if y % 4 == 3: col = d1                       # shingle shadow line
                elif y % 4 == 0: col = d3
                if sx == 0: col = d1 if y % 4 != 0 else d2
                if rng.random() < .06 and col == d2: col = d3
                c.px(x, y, col)
        top, bot = name[0] == 't', name[0] == 'b'
        left, right = name[-1] == 'l', name[-1] == 'r'
        if name == 'c': top = bot = left = right = False
        if name == 't': top = True
        if name == 'b': bot = True
        if name == 'l': left = True
        if name == 'r': right = True
        if name in ('tl',): top = left = True
        if name in ('tr',): top = right = True
        if name in ('bl',): bot = left = True
        if name in ('br',): bot = right = True
        if top: c.hline(0, 0, T, P['ink']); c.hline(0, 1, T, d4)
        if bot: c.hline(0, T - 1, T, P['ink']); c.hline(0, T - 2, T, d0)
        if left: c.vline(0, 0, T, P['ink']); c.vline(1, 0, T, d4)
        if right: c.vline(T - 1, 0, T, P['ink']); c.vline(T - 2, 0, T, d0)
        pieces[name] = c
    return pieces


ROOFS = {
    'red':    [P['red_roof1'], P['red_roof2'], P['red_roof3'], P['red_roof4'], P['red_roof5']],
    'blue':   [P['bl0'], P['bl1'], P['bl2'], P['bl3'], P['bl4']],
    'thatch': [rgb('#6a5224'), rgb('#8a6c30'), rgb('#a8883e'), rgb('#c8a850'), rgb('#e0c878')],
    'slate':  [P['st1'], P['st2'], P['st3'], P['st4'], P['st5']],
}


def roof_ridge():
    """Ridge cap (horizontal 16x16) to lay across the middle of a roof."""
    c = Canvas(T, T)
    c.rect(0, 5, T, 6, P['ink']); c.rect(0, 6, T, 4, P['red_roof5']); c.hline(0, 6, T, P['white'] if False else P['red_roof5'])
    c.hline(0, 7, T, P['red_roof4']); c.hline(0, 9, T, P['red_roof2'])
    return c


def skylight(col_hi=None):
    """Orange hatch like in the sample map (16x16)."""
    c = Canvas(T, T)
    c.rect(1, 2, 14, 12, P['ink'])
    c.rect(2, 3, 12, 10, P['st3'])
    c.rect(3, 4, 10, 8, rgb('#d86a2c'))
    c.rect(3, 4, 10, 1, rgb('#f09040'))
    c.vline(7, 4, 8, rgb('#a84a1c')); c.vline(8, 4, 8, rgb('#f09040'))
    c.hline(3, 11, 10, rgb('#a84a1c'))
    return c


def door(horizontal=True):
    c = Canvas(T, 8)
    c.rect(2, 0, 12, 8, P['ink'])
    c.rect(3, 1, 10, 7, P['wood3'])
    for x in (5, 8, 11): c.vline(x, 1, 7, P['wood2'])
    c.hline(3, 1, 10, P['wood5']); c.px(11, 5, P['gold3'])
    return c


def window_shutter():
    c = Canvas(8, 8)
    c.rect(0, 0, 8, 8, P['ink']); c.rect(1, 1, 6, 6, P['wood2'])
    c.rect(2, 2, 4, 4, rgb('#e8c050')); c.vline(4, 2, 4, P['wood1']); c.hline(2, 4, 4, P['wood1'])
    return c
