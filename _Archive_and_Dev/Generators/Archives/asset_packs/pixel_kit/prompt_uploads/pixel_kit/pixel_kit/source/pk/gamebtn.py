"""In-game buttons.  Shapes: round, square, shield, rect (9-slice).  Colours: black, white, dark brown.
Every button has a gold rim.  Command icons: attack (sword), defend (shield), gather (to a heap), scatter."""
import math
from scipy import ndimage
from .core import *

GOLD = [P['gold1'], P['gold2'], P['gold3'], P['gold4']]
COLORS = {
    'black': [rgb('#08080c'), rgb('#14141a'), rgb('#20202a'), rgb('#30303c'), rgb('#4a4a60')],
    'white': [rgb('#a9a498'), rgb('#c8c3b6'), rgb('#e2ddd0'), rgb('#f3efe4'), rgb('#ffffff')],
    'brown': [rgb('#140b07'), rgb('#241510'), rgb('#352015'), rgb('#4a2e1d'), rgb('#6a4430')],
}
STATES = ['normal', 'hover', 'pressed', 'disabled']
SHAPES = {'round': (32, 32), 'square': (30, 30), 'shield': (30, 36), 'rect': (44, 26)}


def _gray(c):
    g = int(0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2]); return (g, g, g, c[3])


# ------------------------------------------------------------------ masks
def mask_round(d):
    yy, xx = np.mgrid[0:d, 0:d]
    return ((xx + .5 - d / 2) ** 2 + (yy + .5 - d / 2) ** 2) <= (d / 2) ** 2


def mask_rrect(w, h, r=3):
    m = np.ones((h, w), bool)
    for cy in range(r):
        for cx in range(r):
            if math.hypot(r - cx - .5, r - cy - .5) > r:
                m[cy, cx] = m[cy, w - 1 - cx] = m[h - 1 - cy, cx] = m[h - 1 - cy, w - 1 - cx] = False
    return m


def mask_shield(w, h):
    m = np.zeros((h, w), bool)
    for y in range(h):
        t = y / (h - 1)
        hw = w / 2 if t < .42 else (w / 2) * max(0.0, 1 - ((t - .42) / .58) ** 1.8) ** .5
        x0 = int(round(w / 2 - hw)); x1 = int(round(w / 2 + hw))
        m[y, x0:x1] = True
    for k in range(3):                                         # slightly cut top corners
        m[k, :2 - k] = False; m[k, w - (2 - k):] = False
    return m


def mask_for(shape, w=None, h=None):
    if shape == 'round': return mask_round(SHAPES['round'][0])
    if shape == 'square': return mask_rrect(*SHAPES['square'], 4)
    if shape == 'shield': return mask_shield(*SHAPES['shield'])
    return mask_rrect(w or SHAPES['rect'][0], h or SHAPES['rect'][1], 4)


# ------------------------------------------------------------------ plate renderer
def render_plate(mask, ramp, state='normal'):
    h, w = mask.shape
    d = ndimage.distance_transform_edt(np.pad(mask, 1))[1:-1, 1:-1]
    rim = list(GOLD); ramp = list(ramp)
    if state == 'hover': ramp = [shade(x, 1.12) for x in ramp]; rim = [rim[1], rim[2], rim[3], rim[3]]
    elif state == 'pressed': ramp = [shade(x, .78) for x in ramp]; rim = [rim[0], rim[1], rim[2], rim[2]]
    elif state == 'disabled': ramp = [_gray(shade(x, .85)) for x in ramp]; rim = [_gray(shade(x, .75)) for x in rim]
    c = Canvas(w, h); cx, cy = w / 2, h / 2
    for y in range(h):
        for x in range(w):
            if not mask[y, x]: continue
            dd = d[y, x]; lit = ((x - cx) + (y - cy)) < 0
            g = y / max(1, h - 1)
            if dd <= 1.0: col = P['ink']
            elif dd <= 2.0: col = rim[3] if lit else rim[2]
            elif dd <= 3.0: col = rim[2] if lit else rim[0]
            elif dd <= 4.0: col = ramp[0]
            else:
                col = ramp[3] if g < .2 else (ramp[2] if g < .62 else ramp[1])
                if dd <= 5.0 and y < h / 2 and state != 'pressed': col = ramp[4]
                elif dd <= 5.0 and y > h / 2: col = ramp[1] if g < .85 else ramp[0]
                elif dd <= 6.0 and y < h * .35 and lit and state != 'pressed': col = ramp[3]
            c.px(x, y, col)
    return c


def blank(shape, color, state):
    return render_plate(mask_for(shape), COLORS[color], state)


def rect_9slice(color, state, w=24, h=20):
    return render_plate(mask_rrect(w, h, 4), COLORS[color], state)


# ------------------------------------------------------------------ icons (20x20)
ICON_PAL = {'light': (P['par5'], P['gold3'], P['gold1']), 'dark': (P['wood1'], P['gold1'], P['ink'])}


def _arrow(c, x0, y0, x1, y1, col, shade_c):
    c.line(x0, y0, x1, y1, col); c.line(x0 + 1, y0, x1 + 1, y1, col)
    ang = math.atan2(y1 - y0, x1 - x0)
    for s in (2.5, -2.5):
        a = ang + math.pi + s * .35
        c.line(x1, y1, int(round(x1 + math.cos(a) * 4)), int(round(y1 + math.sin(a) * 4)), col)
    c.px(x1, y1, shade_c) if False else None


def icon(cmd, pal):
    main, acc, shd = pal
    c = Canvas(20, 20)
    if cmd == 'attack':
        for (dx, dy) in ((-1, 1), (2, -1), (0, 2), (1, -2)): c.line(4 + dx, 15 + dy, 15 + dx, 4 + dy, shd)
        c.line(4, 15, 15, 4, main); c.line(5, 15, 15, 5, main); c.line(4, 14, 14, 4, main); c.line(5, 14, 14, 5, shade(main, .9))
        c.line(16, 3, 17, 2, acc); c.px(16, 4, acc)                  # blade tip glint
        c.line(5, 11, 9, 15, acc); c.line(6, 11, 10, 15, shd)       # cross-guard
        c.line(2, 17, 4, 19, acc); c.px(2, 18, acc); c.px(1, 19, acc)  # grip + pommel
    elif cmd == 'defend':
        m = mask_shield(14, 17)
        for y in range(17):
            for x in range(14):
                if m[y, x]:
                    edge = (x == 0 or y == 0 or x == 13 or not m[y, x - 1] or not m[y, x + 1] if x not in (0,) else True) or (y > 0 and not m[y - 1, x])
                    c.px(x + 3, y + 2, shd if edge else main)
        c.vline(10, 4, 12, acc); c.vline(9, 4, 12, acc); c.hline(5, 7, 10, acc); c.hline(5, 8, 10, acc)
        c.px(5, 4, shade(main, 1.2)); c.px(6, 4, shade(main, 1.2))
    elif cmd == 'gather':
        for (x0, y0, x1, y1) in ((2, 2, 7, 7), (17, 2, 12, 7), (2, 17, 7, 12), (17, 17, 12, 12)):
            _arrow(c, x0, y0, x1, y1, main, shd)
        for (x, y) in ((9, 9), (11, 9), (10, 11), (9, 11), (11, 11)): c.px(x, y, acc)
        c.px(10, 10, main)
    elif cmd == 'scatter':
        for (x0, y0, x1, y1) in ((8, 8, 3, 3), (12, 8, 17, 3), (8, 12, 3, 17), (12, 12, 17, 17)):
            _arrow(c, x0, y0, x1, y1, main, shd)
        c.rect(9, 9, 2, 2, acc)
        for (x, y) in ((10, 2), (10, 17), (2, 10), (17, 10)): c.px(x, y, acc)
    return c


CMDS = ['attack', 'defend', 'gather', 'scatter']
CMD_NAMES = {'attack': 'атака (меч)', 'defend': 'защита (щит)', 'gather': 'сбор в кучу', 'scatter': 'врассыпную'}


def command_button(cmd, shape, color, state):
    b = blank(shape, color, state)
    pal = ICON_PAL['dark' if color == 'white' else 'light']
    ic = icon(cmd, pal)
    if state == 'disabled':
        ic = ic.recolor({}); 
        for yy in range(ic.h):
            for xx in range(ic.w):
                p = ic.a[yy, xx]
                if p[3]: ic.a[yy, xx] = _gray(tuple(int(v) for v in p))
    ox = (b.w - ic.w) // 2; oy = (b.h - ic.h) // 2 - (2 if shape == 'shield' else 0)
    if state == 'pressed': oy += 1
    b.blit(ic, ox, oy)
    return b
