"""New v2 assets from the two reports: resource icons, health/mana/xp bars with animated segments, tooltips,
pulsing active icons, rank / level-up icons, faction emblems, magic auras, medieval pixel font."""
import math
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage
from .core import *
from . import upgrade as UP

# ----------------------------------------------------------------------------- helpers
def _mask_poly(s, pts, w=None, h=None):
    w = w or s; h = h or s
    im = Image.new('L', (w, h), 0)
    ImageDraw.Draw(im).polygon([(x * s, y * s) for x, y in pts], fill=255)
    return np.array(im) > 0


def _paint(c, m, col):
    ys, xs = np.nonzero(m)
    for y, x in zip(ys, xs): c.px(int(x), int(y), col)


def shade_mask(c, m, ramp):
    """Fill a boolean mask with 3-tone relief (light upper-left, dark lower-right) from ramp[dark..light]."""
    h, w = m.shape
    pad = np.pad(m, 1)
    for y in range(h):
        for x in range(w):
            if not m[y, x]: continue
            ul = not pad[y, x + 1] or not pad[y + 1, x]          # up or left neighbour empty
            dr = not pad[y + 2, x + 1] or not pad[y + 1, x + 2]
            col = ramp[-1] if ul and not dr else (ramp[0] if dr and not ul else ramp[len(ramp) // 2])
            c.px(x, y, col)


VIO = [rgb('#2a1048'), rgb('#4e2288'), rgb('#7a3cc0'), rgb('#a964e6'), rgb('#d8a6fa'), rgb('#f6e2ff')]
AQUA = [rgb('#0c3a48'), rgb('#146a80'), rgb('#22a0b4'), rgb('#5cd4dc'), rgb('#b4f4f0')]


# ----------------------------------------------------------------------------- resource icons
def coin(s=16):
    c = Canvas(s, s); r = s / 2
    c.circle(r, r, r, P['ink'])
    c.circle(r, r, r - .9, P['gold1'])
    c.disc_shaded(r, r, r - 1.7, [P['gold1'], P['gold2'], P['gold3'], P['gold4']], light=(-.55, -.65))
    if s >= 24:
        ring = r - 4.2
        for y in range(s):
            for x in range(s):
                d = math.hypot(x + .5 - r, y + .5 - r)
                if abs(d - ring) < .55: c.px(x, y, P['gold1'] if (x + y) < s else P['gold4'])
        im = Image.new('L', (s, s), 0)
        ImageDraw.Draw(im).polygon([(9, 21), (9, 11), (13, 15), (16, 9), (19, 15), (23, 11), (23, 21)], fill=255)
        shade_mask(c, np.array(im) > 0, [P['gold4'], P['gold1'], P['gold0']])
        c.hline(9, 23, 14, P['gold4']); c.hline(9, 22, 14, P['gold1'])
        c.px(7, 6, P['white']); c.px(8, 5, P['gold4']); c.px(6, 7, P['gold4'])
    else:
        im = Image.new('L', (s, s), 0); dr = ImageDraw.Draw(im)
        dr.rectangle([7, 4, 8, 11], fill=255); dr.rectangle([5, 6, 10, 7], fill=255); dr.rectangle([5, 10, 10, 11], fill=255)
        shade_mask(c, np.array(im) > 0, [P['gold4'], P['gold1'], P['gold0']])
        c.px(4, 4, P['white']); c.px(5, 3, P['gold4'])
    return c


def crystal(s=16):
    c = Canvas(s, s)
    k = 1.0 / s
    pts = lambda L: [(x, y) for x, y in L]
    fac = [
        ([(.30, .10), (.70, .10), (.66, .36), (.34, .36)], VIO[4]),      # table
        ([(.30, .10), (.34, .36), (.06, .36)], VIO[5]),                  # left crown
        ([(.70, .10), (.94, .36), (.66, .36)], VIO[3]),                  # right crown
        ([(.34, .36), (.66, .36), (.50, .96)], VIO[3]),                  # pavilion centre
        ([(.06, .36), (.34, .36), (.50, .96)], VIO[2]),                  # pavilion left
        ([(.66, .36), (.94, .36), (.50, .96)], VIO[1]),                  # pavilion right
    ]
    sil = _mask_poly(s, [(.30, .10), (.70, .10), (.94, .36), (.50, .96), (.06, .36)])
    sil = ndimage.binary_dilation(sil, iterations=1)
    _paint(c, sil, P['ink'])
    for poly, col in fac:
        _paint(c, _mask_poly(s, poly), col)
    # facet edges
    m = [_mask_poly(s, p) for p, _ in fac]
    c.px(int(s * .30), int(s * .12), P['white']); c.px(int(s * .38), int(s * .16), VIO[5])
    if s >= 24:
        c.px(int(s * .22), int(s * .30), P['white']); c.px(int(s * .62), int(s * .55), VIO[4]); c.px(int(s * .50), int(s * .30), P['white'])
        c.hline(int(s * .36), int(s * .36), int(s * .28), VIO[0])
    return c


def mana_orb(s=16):
    c = Canvas(s, s); r = s / 2
    c.circle(r, r, r, P['ink'])
    c.disc_shaded(r, r, r - 1.0, [P['bl1'], P['bl2'], P['bl3'], P['bl4'], P['bl5']], light=(-.55, -.65))
    for y in range(s):                                              # bounce light + inner swirl
        for x in range(s):
            dx, dy = (x + .5 - r) / r, (y + .5 - r) / r
            if dx * dx + dy * dy < .86:
                if dx > .05 and dy > .15 and dx * dx + dy * dy > .38 and (x + y) % 2 == 0: c.px(x, y, P['bl4'])
    sw = int(s * .12)
    for t in np.linspace(0, 1, s * 2):
        x = r + math.cos(2.2 + t * 3.2) * r * .52; y = r + math.sin(2.2 + t * 3.2) * r * .52 + r * .08
        if t > .15: c.px(int(x), int(y), P['bl1'])
    c.ellipse(r * .62, r * .58, max(1.2, r * .26), max(1.0, r * .20), rgb('#e6f2ff'))              # glass highlight
    c.px(int(r * .62), int(r * .58), P['white'])
    if s >= 24:
        c.px(int(r * 1.3), int(r * 1.45), rgb('#b8dcff')); c.px(int(r * 1.4), int(r * 1.33), P['bl5'])
        c.hline(int(r * 1.1), int(s * .88), 3, P['bl5'])
    return c


RES = {'gold_coin': coin, 'crystal': crystal, 'mana_orb': mana_orb}


# ----------------------------------------------------------------------------- bars
BAR = {
    'hp': [rgb('#5a1018'), rgb('#b02030'), rgb('#e04858'), rgb('#ff98a0')],
    'mana': [rgb('#122a6a'), rgb('#2c58c4'), rgb('#5c92f0'), rgb('#b4d4ff')],
    'xp': [rgb('#3a1a6a'), rgb('#7a40c8'), rgb('#a874ee'), rgb('#e0c4ff')],
    'stamina': [rgb('#1a4a1e'), rgb('#3a9a44'), rgb('#74d47e'), rgb('#cef8d0')],
}
SEG = 6
TILE = 24


def bar_frame_v2(w=48, h=11):
    c = Canvas(w, h)
    c.rect(0, 1, w, h - 2, P['ink']); c.rect(1, 0, w - 2, h, P['ink'])
    c.rect(1, 1, w - 2, h - 2, P['gold1']); c.hline(2, 1, w - 4, P['gold3']); c.vline(1, 2, h - 4, P['gold2'])
    c.hline(2, h - 2, w - 4, P['gold0'])
    c.rect(2, 2, w - 4, h - 4, P['ink']); c.rect(3, 3, w - 6, h - 6, P['wood0'])
    c.hline(3, 3, w - 6, rgb('#0a0605'))
    for (x, y) in ((2, 2), (w - 3, 2), (2, h - 3), (w - 3, h - 3)): c.px(x, y, P['gold4'])
    return c


def bar_fill_tile(kind, f=0, n=6, h=5):
    """24px tileable animated fill: 4 segments x 6px, a diagonal shine sweeps across."""
    cols = BAR[kind]
    c = Canvas(TILE, h)
    for y in range(h):
        row = cols[3] if y == 0 else (cols[2] if y == 1 else (cols[1] if y < h - 1 else cols[0]))
        for x in range(TILE):
            c.px(x, y, row)
    for x in range(TILE):
        if x % SEG == SEG - 1:
            for y in range(h): c.px(x, y, cols[0])
        elif x % SEG == 0:
            for y in range(1, h - 1): c.px(x, y, cols[2])
    off = (f * TILE // n)
    for y in range(h - 1):
        for x in range(TILE):
            if x % SEG == SEG - 1: continue
            if ((x - y * 2 - off) % TILE) in (0, 1, 2):
                c.px(x, y, cols[3] if ((x - y * 2 - off) % TILE) == 1 else cols[2])
    return c


def bar_full(kind, frac, w=48, h=11, f=0):
    fr = bar_frame_v2(w, h)
    inner = w - 6
    fill_w = inner if frac >= 1 else int(round(inner * max(0, min(1, frac)) / SEG)) * SEG
    tile = bar_fill_tile(kind, f, h=h - 6)
    for x in range(fill_w):
        for y in range(h - 6):
            fr.px(3 + x, 3 + y, tuple(int(v) for v in tile.a[y, x % TILE]))
    return fr


def lowhp_overlay(w, h, k, n=4):
    a = [0, 54, 110, 54][k % 4]
    c = Canvas(w, h)
    for y in range(h):
        for x in range(w):
            if x == 0 or y == 0 or x == w - 1 or y == h - 1 or x == 1 or y == 1 or x == w - 2 or y == h - 2:
                c.px(x, y, (255, 60, 60, int(a * .9)))
            elif a: c.px(x, y, (255, 40, 40, int(a * .35)))
    return c


# ----------------------------------------------------------------------------- tooltips
def tooltip_v2(w=26, h=22, dark=False):
    c = Canvas(w, h)
    m = np.ones((h, w), bool)
    for (x, y) in ((0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)): m[y, x] = False
    for y in range(h):
        for x in range(w):
            if not m[y, x]: continue
            d = min(x, y, w - 1 - x, h - 1 - y)
            if d == 0: col = P['ink']
            elif d == 1: col = P['gold3'] if (x + y) < (w + h) // 2 else P['gold1']
            elif d == 2: col = P['wood1']
            elif d == 3: col = P['ink'] if not dark else P['ink']
            else:
                if dark:
                    col = rgb('#1a1424') if (x + y) % 4 else rgb('#20182c')
                    if y == 4: col = rgb('#2c2240')
                else:
                    col = P['par4']
                    if y == 4: col = P['par5']
                    elif y == h - 5: col = P['par2']
                    elif x % 4 == 2 and y % 4 == 2: col = P['par3']
                    elif UP.hsh(x, y, 4) < .06: col = P['par3']
            c.px(x, y, col)
    for (x, y) in ((2, 2), (w - 3, 2), (2, h - 3), (w - 3, h - 3)): c.px(x, y, P['gold4'])
    return c


def tooltip_tail(direction, dark=False):
    fill = rgb('#20182c') if dark else P['par4']
    if direction in 'ud':
        c = Canvas(9, 5)
        for y in range(5):
            for x in range(9):
                half = 4 - y
                if abs(x - 4) <= half:
                    c.px(x, y, P['ink'] if abs(x - 4) == half else fill)
        return c.flip_v() if direction == 'u' else c
    c = Canvas(5, 9)
    for x in range(5):
        for y in range(9):
            half = 4 - x
            if abs(y - 4) <= half:
                c.px(x, y, P['ink'] if abs(y - 4) == half else fill)
    return c.flip_h() if direction == 'l' else c


def hint_icon(s=12, f=0):
    c = Canvas(s, s); r = s / 2
    c.circle(r, r, r, P['ink']); c.disc_shaded(r, r, r - 1, [P['gold1'], P['gold2'], P['gold3'], P['gold4']])
    q = [(4, 3), (5, 3), (6, 3), (7, 4), (7, 5), (6, 6), (5, 7), (5, 8)]
    for (x, y) in q: c.px(x, y, P['gold0'])
    c.px(5, 10, P['gold0'])
    return c


# ----------------------------------------------------------------------------- pulsing active icons
def pulse_frames(cv, n=6, color=None, pad=3):
    color = color or P['gold3']
    out = []
    for f in range(n):
        i = .5 + .5 * math.sin(2 * math.pi * f / n - math.pi / 2)        # 0..1
        g = UP.glow_variant(cv, color, pad=pad, alphas=tuple(int(a * (.30 + .70 * i)) for a in (170, 96, 44)))
        base = Canvas(g.w, g.h)
        for y in range(g.h):
            for x in range(g.w):
                p = g.a[y, x]
                if p[3] == 255 and i > .6 and tuple(int(v) for v in p) != P['ink']:
                    base.a[y, x] = shade(tuple(int(v) for v in p), 1.0 + .10 * (i - .6) / .4)
                else:
                    base.a[y, x] = p
        out.append(base)
    return out


# ----------------------------------------------------------------------------- rank / level-up icons
def rank_icon(n):
    c = Canvas(12, 12)
    tier = [P['gold1'], P['gold2'], P['gold3'], P['gold4']] if n >= 5 else ([P['fe2'], P['fe3'], P['fe5'], P['fe6']] if n >= 3 else [rgb('#6e3b1a'), rgb('#9a5a26'), rgb('#c47e3a'), rgb('#e8b070')])
    bars = {1: 1, 2: 2, 3: 3, 4: 3, 5: 3}[n]
    for i in range(bars):
        y = 10 - i * 3
        for dx in range(5):
            yy = y - (4 - dx) // 2 - 0
            for sx in (-1, 1):
                x = 6 + sx * dx - (1 if sx < 0 else 0)
                c.px(x, yy - 1, tier[3] if sx < 0 else tier[1]); c.px(x, yy, tier[2] if sx < 0 else tier[0])
    if n == 4:
        c.hline(2, 1, 8, tier[2]); c.hline(2, 2, 8, tier[0])
    if n >= 5:
        UP_star(c, 6, 0, tier)
    c.outline(P['ink'])
    return c


def UP_star(c, cx, cy, tier):
    for (dx, dy) in ((0, 0), (-1, 1), (1, 1), (0, 1), (0, 2), (-2, 1), (2, 1)): c.px(cx + dx, cy + dy, tier[2])
    c.px(cx, cy + 1, P['white'])


def levelup_icon(s=12):
    c = Canvas(s, s)
    pts = [(6, 0), (11, 5), (8, 5), (8, 10), (4, 10), (4, 5), (1, 5)]
    m = _mask_poly(1, [(x / 12.0, y / 12.0) for x, y in pts], 12, 12) if False else None
    im = Image.new('L', (s, s), 0); ImageDraw.Draw(im).polygon(pts, fill=255)
    m = np.array(im) > 0
    shade_mask(c, m, [P['gold1'], P['gold2'], P['gold3'], P['gold4']])
    c.outline(P['ink'])
    c.px(10, 1, P['white']); c.px(11, 0, P['gold4'])
    return c


def levelup_burst(f, n=6, S=44):
    c = Canvas(S, S); cx = cy = S / 2
    t = f / (n - 1)
    r = 5 + t * 16
    al = int(220 * (1 - t) ** .8)
    for y in range(S):
        for x in range(S):
            d = math.hypot(x + .5 - cx, y + .5 - cy)
            if abs(d - r) < 1.0: c.px(x, y, (*P['gold4'][:3], al))
            elif abs(d - r * .72) < .8 and (x + y) % 2 == 0: c.px(x, y, (*P['gold3'][:3], int(al * .6)))
    for k in range(8):
        a = k * math.pi / 4 + .2
        rr = r * (.55 + .5 * t)
        c.px(int(cx + math.cos(a) * rr), int(cy + math.sin(a) * rr), (*P['white'][:3], al))
    ic = levelup_icon(12)
    ic_a = Canvas(12, 12); ic_a.a = ic.a.copy()
    ic_a.a[..., 3] = (ic_a.a[..., 3].astype(float) * (1 - max(0, t - .5) * 2 * .8)).astype(np.uint8)
    c.blit(ic_a, int(cx - 6), int(cy - 6 - t * 10))
    return c


# ----------------------------------------------------------------------------- faction emblems
def emblem_mask(kind, s=12):
    im = Image.new('L', (s, s), 0); d = ImageDraw.Draw(im)
    u = lambda v: v * (s - 1)
    if kind == 'cross':
        for (a, b, c_, e) in ((.38, .0, .62, 1.0), (.0, .38, 1.0, .62)): d.rectangle([u(a), u(b), u(c_), u(e)], fill=255)
        for (x, y) in ((.0, .0), (1, 0), (0, 1), (1, 1)): pass
        d.polygon([(u(.3), 0), (u(.7), 0), (u(.62), u(.14)), (u(.38), u(.14))], fill=255)
    elif kind == 'chevron':
        d.polygon([(0, u(.62)), (u(.5), u(.1)), (u(1), u(.62)), (u(1), u(.9)), (u(.5), u(.42)), (0, u(.9))], fill=255)
    elif kind == 'leaf':
        d.polygon([(u(.1), u(.95)), (u(.08), u(.4)), (u(.4), u(.08)), (u(.92), u(.05)), (u(.95), u(.55)), (u(.6), u(.92))], fill=255)
    elif kind == 'sun':
        d.ellipse([u(.26), u(.26), u(.74), u(.74)], fill=255)
        for k in range(8):
            a = k * math.pi / 4
            d.line([(u(.5) + math.cos(a) * u(.34), u(.5) + math.sin(a) * u(.34)), (u(.5) + math.cos(a) * u(.5), u(.5) + math.sin(a) * u(.5))], fill=255, width=1)
    elif kind == 'crescent':
        d.ellipse([u(.04), u(.04), u(.96), u(.96)], fill=255)
        d.ellipse([u(.34), u(.0), u(1.2), u(.92)], fill=0)
    elif kind == 'crown':
        d.polygon([(u(.04), u(.88)), (u(.04), u(.28)), (u(.28), u(.55)), (u(.5), u(.1)), (u(.72), u(.55)), (u(.96), u(.28)), (u(.96), u(.88))], fill=255)
    return np.array(im) > 0


def emblem(kind, trim, s=12):
    c = Canvas(s + 2, s + 2)
    m = emblem_mask(kind, s)
    big = np.zeros((s + 2, s + 2), bool); big[1:-1, 1:-1] = m
    shade_mask(c, big, [trim[0], trim[2], trim[3]])
    if kind == 'leaf':
        for i in range(2, s - 1): c.px(1 + i, s - i, trim[0])
    if kind == 'crown':
        c.px(s // 2 + 1, s // 2 + 2, P['rd4']); c.px(3, s - 4, P['wa3']); c.px(s - 2, s - 4, P['wa3'])
    c.outline(P['ink'])
    return c


def banner(team, w=18, h=26):
    F = UP.FACTIONS[team]
    body = UP.TEAMS_V2.get(team, {})
    tr = lambda col: tuple(int(v) for v in body.get(col, col))
    ramp = [tr(P['bl1']), tr(P['bl2']), tr(P['bl3']), tr(P['bl4'])]
    c = Canvas(w, h)
    for y in range(2, h):
        for x in range(2, w - 2):
            if y > h - 7 and abs(x - w / 2 + .5) < (y - (h - 7)) * .0 + 0 and False: continue
            notch = (y > h - 6) and abs(x - (w / 2 - .5)) < (y - (h - 6)) * 1.1 and False
            col = ramp[2]
            if x < 4: col = ramp[3]
            elif x > w - 5: col = ramp[1]
            if (x + y) % 6 == 0: col = ramp[1] if col != ramp[3] else col
            c.px(x, y, col)
    for x in range(2, w - 2):                                          # swallow-tail cut
        k = abs(x - (w / 2 - .5)); cut = int((w / 2 - k) * .9)
        for y in range(h - cut, h): c.px(x, y, CLEAR)
    c.hline(2, 2, w - 4, F['trim'][3]); c.hline(2, 3, w - 4, F['trim'][1])
    em = emblem(F['emblem'], F['trim'], 9)
    c.blit(em, (w - em.w) // 2, 6)
    c.rect(0, 0, w, 2, P['wood3']); c.hline(0, 0, w, P['wood4']); c.px(0, 0, F['trim'][3]); c.px(w - 1, 0, F['trim'][3])
    c.outline(P['ink'])
    return c


# ----------------------------------------------------------------------------- magic auras (top-down ground effects)
AURA = {
    'heal':  dict(ring=rgb('#7af0a0'), ring2=rgb('#d6ffe4'), glow=rgb('#2ec86a'), spark=rgb('#eafff0')),
    'buff':  dict(ring=P['gold3'], ring2=P['gold4'], glow=rgb('#e8a82a'), spark=P['par5']),
    'curse': dict(ring=rgb('#b060f0'), ring2=rgb('#e6c0ff'), glow=rgb('#7a2ac0'), spark=rgb('#f4e0ff')),
    'frost': dict(ring=rgb('#8ae0ff'), ring2=rgb('#e6faff'), glow=rgb('#3a9ae0'), spark=P['white']),
    'fire':  dict(ring=P['fire3'], ring2=P['fire5'], glow=P['fire2'], spark=P['fire4']),
}


def aura(kind, S=40, f=0, n=6):
    A = AURA[kind]
    c = Canvas(S, S); cx = cy = S / 2; R = S / 2 - 1.2
    ph = f / n
    pulse = .80 + .07 * math.sin(2 * math.pi * ph)
    for y in range(S):
        for x in range(S):
            d = math.hypot(x + .5 - cx, y + .5 - cy) / R
            if d >= pulse: continue
            lvl = .35 + .65 * (d / pulse)
            al = int(18 + 34 * lvl)
            if d < .45: al = int(al * .6)
            if (x + y) % 2: al = int(al * .62)
            c.px(x, y, (*A['glow'][:3], al))
    for y in range(S):
        for x in range(S):
            d = math.hypot(x + .5 - cx, y + .5 - cy)
            if abs(d - pulse * R) < .62: c.px(x, y, (*A['ring'][:3], 210))
            elif abs(d - pulse * R * .58) < .5 and (x + y) % 2 == 0: c.px(x, y, (*A['ring'][:3], 110))
    ra = R * .93
    for k in range(8):                                                 # rotating rune dashes
        a0 = k * math.pi / 4 + ph * (math.pi / 4)
        for t in (-.09, 0, .09):
            c.px(int(cx + math.cos(a0 + t) * ra - .5), int(cy + math.sin(a0 + t) * ra - .5), (*A['ring2'][:3], 235))
    ri = R * .50                                                       # inner triangle, counter-rotating
    vs = [(cx + math.cos(-ph * math.pi * 2 / 3 + k * 2 * math.pi / 3 - math.pi / 2) * ri, cy + math.sin(-ph * math.pi * 2 / 3 + k * 2 * math.pi / 3 - math.pi / 2) * ri) for k in range(3)]
    for k in range(3):
        x0, y0 = vs[k]; x1, y1 = vs[(k + 1) % 3]
        for t in np.linspace(0, 1, int(ri * 2.2)):
            c.px(int(x0 + (x1 - x0) * t), int(y0 + (y1 - y0) * t), (*A['ring'][:3], 150))
    for k in range(7):                                                 # rising sparkles
        seed_a = UP.hsh(k, 1, S) * 6.283; seed_r = (.25 + .65 * UP.hsh(k, 2, S)) * R * .8
        life = (ph + UP.hsh(k, 3, S)) % 1.0
        x = cx + math.cos(seed_a) * seed_r; y = cy + math.sin(seed_a) * seed_r - life * 7
        al = int(235 * math.sin(math.pi * life))
        if al > 20:
            c.px(int(x), int(y), (*A['spark'][:3], al))
            if k % 3 == 0 and life > .3 and life < .7:
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)): c.px(int(x) + dx, int(y) + dy, (*A['ring2'][:3], int(al * .5)))
    return c


# ----------------------------------------------------------------------------- medieval pixel font
FONT_PATH = '/usr/share/fonts/truetype/liberation/LiberationSerif-Bold.ttf'
CHARS = ''.join(chr(i) for i in range(33, 127)) + 'АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯабвгдеёжзийклмнопрстуфхцчшщъыьэюя№«»—…'


def _glyph_bitmap(font, ch):
    asc, desc = font.getmetrics()
    adv = int(round(font.getlength(ch)))
    w = max(adv, 1) + 2; h = asc + desc + 2
    im = Image.new('L', (w, h), 0)
    d = ImageDraw.Draw(im); d.fontmode = '1'
    d.text((1, 1), ch, font=font, fill=255)
    return np.array(im) > 0, adv, asc


def font_glyphs(size, style):  # sizes used: 12 (HUD), 18 (titles)
    """style: gold (title: gradient + outline + shadow), light (HUD: parchment + outline), ink (dark on parchment)."""
    font = ImageFont.truetype(FONT_PATH, size)
    out = {}
    for ch in CHARS:
        m, adv, asc = _glyph_bitmap(font, ch)
        h, w = m.shape
        c = Canvas(w + 2, h + 2)
        if style in ('gold', 'light'):
            big = np.zeros((h + 2, w + 2), bool); big[1:-1, 1:-1] = m
            nb = ndimage.binary_dilation(big, structure=np.ones((3, 3), bool)) & ~big
            sh = np.zeros_like(big); sh[1:, 1:] = big[:-1, :-1]; sh &= ~big & ~nb
            for y, x in zip(*np.nonzero(nb)): c.px(x, y, P['ink'])
            for y, x in zip(*np.nonzero(sh)): c.px(x, y, (0, 0, 0, 150))
            ys, xs = np.nonzero(big)
            for y, x in zip(ys, xs):
                t = (y - 1) / max(1, asc)
                if style == 'gold':
                    f = 3.2 - 2.9 * t + (UP.BAYER[y % 4, x % 4] - .5) * .9
                    col = [P['gold1'], P['gold2'], P['gold3'], P['gold4']][int(max(0, min(3, round(f))))]
                else:
                    f = 3.0 - 2.0 * t + (UP.BAYER[y % 4, x % 4] - .5) * .8
                    col = [P['par1'], P['par3'], P['par4'], P['par5']][int(max(0, min(3, round(f))))]
                c.px(x, y, col)
        else:
            for y, x in zip(*np.nonzero(m)): c.px(x + 1, y + 1, P['wood0'] if y > 1 else P['wood1'])
        out[ch] = (c, adv + (2 if style != 'ink' else 0), asc)
    out[' '] = (Canvas(1, 1), max(3, size // 3), 0)
    return out


def draw_text(cv, x, y, text, glyphs, spacing=0):
    cx = x
    for ch in text:
        g = glyphs.get(ch)
        if g is None: continue
        c, adv, asc = g
        cv.blit(c, cx - 1, y - 1)
        cx += adv + spacing
    return cx - x


def text_width(text, glyphs, spacing=0):
    return sum(glyphs[ch][1] + spacing for ch in text if ch in glyphs)
