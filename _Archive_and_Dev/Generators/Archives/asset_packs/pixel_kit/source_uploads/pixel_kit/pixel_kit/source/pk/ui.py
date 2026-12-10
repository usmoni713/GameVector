"""Pixel UI kit. Every widget is 9-slice friendly (nominal size + 'slice' border + 'center' mode)."""
import math
from .core import *

R_ = random.Random

# ------------------------------------------------------------------ colour styles
def _gray(c):
    g = int(0.3 * c[0] + 0.59 * c[1] + 0.11 * c[2])
    return (g, g, g, c[3])


STYLES = {
    #            body ramp (dark->light)                              rim (dark, mid, light)
    'wood':  dict(body=[P['wood1'], P['wood2'], P['wood3'], P['wood4'], P['wood5']], rim=[P['gold1'], P['gold2'], P['gold3'], P['gold4']]),
    'stone': dict(body=[P['st1'], P['st2'], P['st3'], P['st4'], P['st5']], rim=[P['st1'], P['st3'], P['st5'], P['st6']]),
    'green': dict(body=[rgb('#12301a'), rgb('#1d5a2a'), rgb('#27803a'), rgb('#38a04a'), rgb('#6ac47a')], rim=[P['gold1'], P['gold2'], P['gold3'], P['gold4']]),
    'red':   dict(body=[P['rd0'], P['rd1'], P['rd2'], P['rd3'], P['rd4']], rim=[P['gold1'], P['gold2'], P['gold3'], P['gold4']]),
    'blue':  dict(body=[P['bl0'], P['bl1'], P['bl2'], P['bl3'], P['bl4']], rim=[P['gold1'], P['gold2'], P['gold3'], P['gold4']]),
    'parch': dict(body=[P['par0'], P['par1'], P['par2'], P['par3'], P['par4']], rim=[P['wood1'], P['wood2'], P['wood3'], P['wood4']]),
}


def _round_mask(w, h, r):
    m = np.ones((h, w), bool)
    cuts = {1: [(0, 0)], 2: [(0, 0), (1, 0), (0, 1)], 3: [(0, 0), (1, 0), (2, 0), (0, 1), (0, 2), (1, 1)]}[r]
    for (cx, cy) in cuts:
        m[cy, cx] = m[cy, w - 1 - cx] = m[h - 1 - cy, cx] = m[h - 1 - cy, w - 1 - cx] = False
    return m


def _grain(ramp, seed, period=12, x0=6):
    rng = R_(seed)
    cache = {}

    def f(x, y):
        xp = (x - x0) % period
        k = (xp, y)
        if k not in cache:
            r = rng.random()
            cache[k] = 0 if r < .08 else (1 if r < .17 else (3 if r < .22 else 2))
        i = cache[k]
        return ramp[i + 1] if len(ramp) >= 5 else ramp[min(i, len(ramp) - 1)]
    return f


def box(w, h, sty, state='normal', corner=2, border=6, seam=True, studs=True, grain=True, seed=1):
    """Framed rectangle used by buttons. Returns Canvas."""
    c = Canvas(w, h)
    S = STYLES[sty]
    body, rim = list(S['body']), list(S['rim'])
    off = 0
    if state == 'disabled':
        body = [_gray(shade(x, .9)) for x in body]; rim = [_gray(shade(x, .8)) for x in rim]
    if state == 'hover':
        body = [shade(x, 1.1) for x in body]; rim = [rim[1], rim[2], rim[3], rim[3]]
    if state == 'pressed':
        body = [shade(x, .82) for x in body]; rim = [rim[0], rim[1], rim[2], rim[2]]
    m = _round_mask(w, h, corner)
    # layers via inset distance
    for y in range(h):
        for x in range(w):
            if not m[y, x]: continue
            d = min(x, y, w - 1 - x, h - 1 - y)
            if d == 0: col = P['ink']
            elif d == 1: col = rim[2] if (y < h // 2) else rim[1]
            elif d == 2: col = rim[0]
            else:
                col = body[2]
                c.px(x, y, col)
                continue
            c.px(x, y, col)
    # body fill
    gf = _grain(body, seed, 12, border)
    x0, y0, x1, y1 = 3, 3, w - 3, h - 3
    for y in range(y0, y1):
        for x in range(x0, x1):
            col = gf(x, y) if grain else body[2]
            if y == y0: col = body[4] if state != 'pressed' else body[0]
            elif y == y0 + 1 and state != 'pressed': col = body[3] if col != body[4] else col
            elif y == y1 - 1: col = body[0] if state != 'pressed' else body[2]
            elif y == y1 - 2 and state != 'pressed': col = body[1]
            c.px(x, y, col)
    if seam and sty in ('wood', 'stone', 'green', 'red', 'blue'):
        sx = border + 5
        for sx_ in range(sx % 12 + 0, w, 12):
            if border <= sx_ < w - border:
                c.vline(sx_, y0 + 1, y1 - y0 - 2, body[0]); c.vline(sx_ + 1, y0 + 2, y1 - y0 - 4, body[3])
    if studs:
        for (sx, sy) in ((3, 3), (w - 4, 3), (3, h - 4), (w - 4, h - 4)):
            c.px(sx, sy, rim[3] if state != 'disabled' else rim[2])
    if state == 'hover':
        c.hline(4, 3, w - 8, rim[3])
    # soft drop shadow row under (kept inside the canvas)
    return c


# ------------------------------------------------------------------ buttons
BTN_STYLES = ['wood', 'stone', 'green', 'red', 'parch']
STATES = ['normal', 'hover', 'pressed', 'disabled']


def button(style, state, big=True):
    if style == 'parch':
        return panel_flat(24 if big else 16, 20 if big else 14, state)
    w, h = (24, 20) if big else (16, 14)
    return box(w, h, style, state, corner=2 if big else 1, border=6 if big else 4, studs=big)


def panel_flat(w, h, state):
    """Parchment-style (light) button."""
    c = Canvas(w, h); S = STYLES['parch']; b = S['body']
    if state == 'hover': b = [shade(x, 1.1) for x in b]
    if state == 'pressed': b = [shade(x, .85) for x in b]
    if state == 'disabled': b = [_gray(x) for x in b]
    m = _round_mask(w, h, 2)
    for y in range(h):
        for x in range(w):
            if not m[y, x]: continue
            d = min(x, y, w - 1 - x, h - 1 - y)
            col = P['ink'] if d == 0 else (P['wood3'] if d == 1 else b[2])
            if d >= 2:
                col = b[3] if y == 2 else (b[1] if y == h - 3 else b[2])
                if (x * 7 + y * 13) % 11 == 0: col = b[1]
            c.px(x, y, col)
    return c


def round_button(style, state, d=20):
    S = STYLES[style]; body, rim = list(S['body']), list(S['rim'])
    if state == 'hover': body = [shade(x, 1.12) for x in body]; rim = [rim[1], rim[2], rim[3], rim[3]]
    if state == 'pressed': body = [shade(x, .8) for x in body]
    if state == 'disabled': body = [_gray(x) for x in body]; rim = [_gray(x) for x in rim]
    c = Canvas(d, d); r = d / 2
    c.circle(r, r, r, P['ink']); c.circle(r, r, r - 1, rim[2]); c.circle(r, r, r - 2, rim[0])
    c.disc_shaded(r, r, r - 3, body[1:], light=(-.5, -.7) if state != 'pressed' else (.5, .7))
    return c


def icon_button(style, state, d=20):
    return box(d, d, style, state, corner=2, border=6, seam=False, grain=True, studs=False, seed=4)


# ------------------------------------------------------------------ tabs
TAB_STATES = ['inactive', 'hover', 'active', 'disabled']


def tab(state, w=28, h=18, style='wood'):
    """Top tab. Active tab opens at the bottom to merge with the parchment panel."""
    c = Canvas(w, h)
    S = STYLES[style]; body, rim = list(S['body']), list(S['rim'])
    top = 2 if state != 'active' else 0
    if state == 'hover': body = [shade(x, 1.15) for x in body]
    if state == 'inactive': body = [shade(x, .85) for x in body]
    if state == 'disabled': body = [_gray(shade(x, .8)) for x in body]; rim = [_gray(x) for x in rim]
    fill = body[2] if state != 'active' else P['par3']
    for y in range(top, h):
        for x in range(w):
            if y == top and (x < 2 or x >= w - 2): continue
            if y == top + 1 and (x < 1 or x >= w - 1): pass
            d = min(x, y - top, w - 1 - x)
            if d == 0: col = P['ink']
            elif d == 1: col = rim[2] if state in ('active', 'hover') else rim[1]
            elif d == 2: col = rim[0] if state != 'active' else P['wood3']
            else: col = fill
            c.px(x, y, col)
    # inner body for non-active: grain + bevel
    if state != 'active':
        gf = _grain(body, 11, 12, 6)
        for y in range(top + 3, h):
            for x in range(3, w - 3):
                c.px(x, y, gf(x, y))
        c.hline(3, top + 3, w - 6, body[4])
        for x in range(w): c.px(x, h - 1, P['ink'])
    else:
        rng = R_(2)
        for y in range(3, h):
            for x in range(3, w - 3):
                c.px(x, y, P['par3'] if rng.random() > .12 else P['par2'])
        c.hline(3, 3, w - 6, P['par4'])
    # corner pixels
    c.px(1, top + 1, P['ink']); c.px(w - 2, top + 1, P['ink'])
    return c


def tab_rail(w=16, h=4):
    c = Canvas(w, h); g = _grain(STYLES['wood']['body'], 3, 12, 0)
    for y in range(h):
        for x in range(w):
            c.px(x, y, g(x, y))
    c.hline(0, 0, w, P['ink']); c.hline(0, 1, w, P['gold2']); c.hline(0, h - 1, w, P['ink'])
    return c


# ------------------------------------------------------------------ panels (9-slice)
def _studs(c, w, h, b=2):
    for (x, y) in ((b, b), (w - 1 - b - 1, b), (b, h - 1 - b - 1), (w - 1 - b - 1, h - 1 - b - 1)):
        c.rect(x, y, 2, 2, P['gold3']); c.px(x, y, P['gold4']); c.px(x + 1, y + 1, P['gold1'])


def panel_parchment(w=32, h=32):
    """9-slice border = 10 (frame 8 + 2px vignette). Centre is a seamless 12x12 tile."""
    c = Canvas(w, h)
    m = _round_mask(w, h, 2)
    fr = _grain([P['wood1'], P['wood2'], P['wood3'], P['wood4']], 21, 12, 8)
    tex = ramp_texture(12, 12, [P['par2'], P['par3'], P['par3'], P['par4']], 5, cell=6, octaves=2, speckle=.07)
    for y in range(h):
        for x in range(w):
            if not m[y, x]: continue
            d = min(x, y, w - 1 - x, h - 1 - y)
            if d == 0: col = P['ink']
            elif d < 6: col = fr(x, y)
            elif d == 6: col = P['gold2']
            elif d == 7: col = P['ink']
            else:
                col = tex.get((x - 10) % 12, (y - 10) % 12)
                if d == 8: col = P['par1']
                elif d == 9 and (x + y) % 2 == 0: col = P['par2']
            c.px(x, y, col)
    c.hline(1, 1, w - 2, P['wood5']); c.vline(1, 1, h - 2, P['wood4'])
    c.hline(1, h - 2, w - 2, P['wood1']); c.vline(w - 2, 1, h - 2, P['wood1'])
    _studs(c, w, h, 2)
    return c


def panel_wood(w=32, h=32):
    c = Canvas(w, h)
    m = _round_mask(w, h, 2)
    fr = _grain([P['wood1'], P['wood2'], P['wood3'], P['wood4']], 31, 12, 6)
    inner = _grain([P['wood0'], P['wood1'], P['wood1'], P['wood2']], 32, 12, 6)
    for y in range(h):
        for x in range(w):
            if not m[y, x]: continue
            d = min(x, y, w - 1 - x, h - 1 - y)
            if d == 0: col = P['ink']
            elif d < 5: col = fr(x, y)
            elif d == 5: col = P['gold2']
            elif d == 6: col = P['ink']
            else: col = inner(x, y)
            c.px(x, y, col)
    c.hline(1, 1, w - 2, P['wood5']); c.vline(1, 1, h - 2, P['wood4'])
    c.hline(1, h - 2, w - 2, P['wood1']); c.vline(w - 2, 1, h - 2, P['wood1'])
    _studs(c, w, h, 1)
    return c


def panel_stone(w=32, h=32):
    c = Canvas(w, h)
    m = _round_mask(w, h, 2)
    rng = R_(41)
    for y in range(h):
        for x in range(w):
            if not m[y, x]: continue
            d = min(x, y, w - 1 - x, h - 1 - y)
            if d == 0: col = P['ink']
            elif d < 5:
                col = [P['st3'], P['st4'], P['st3'], P['st4']][((x // 4) + (y // 4)) % 4]
                if x % 8 == 0 or y % 8 == 0: col = P['st2']
            elif d == 5: col = P['st1']
            else:
                col = P['st1'] if rng.random() < .85 else P['st0']
                if (x + y) % 9 == 0: col = P['st2']
            c.px(x, y, col)
    c.hline(1, 1, w - 2, P['st6']); c.vline(1, 1, h - 2, P['st5'])
    return c


def panel_dark(w=24, h=24):
    c = Canvas(w, h); m = _round_mask(w, h, 2)
    for y in range(h):
        for x in range(w):
            if not m[y, x]: continue
            d = min(x, y, w - 1 - x, h - 1 - y)
            c.px(x, y, P['ink'] if d == 0 else ((*P['gold1'][:3], 255) if d == 1 else (14, 12, 22, 215)))
    c.hline(2, 2, w - 4, (60, 52, 80, 120))
    return c


def tooltip(w=16, h=16):
    c = Canvas(w, h); m = _round_mask(w, h, 1)
    for y in range(h):
        for x in range(w):
            if m[y, x]:
                d = min(x, y, w - 1 - x, h - 1 - y)
                c.px(x, y, P['ink'] if d == 0 else (P['wood3'] if d == 1 else P['par4']))
    return c


def inset(w=16, h=16):
    """Sunken slot / list background."""
    c = Canvas(w, h); m = _round_mask(w, h, 1)
    for y in range(h):
        for x in range(w):
            if not m[y, x]: continue
            d = min(x, y, w - 1 - x, h - 1 - y)
            col = P['ink'] if d == 0 else (P['wood0'] if d == 1 else P['wood1'])
            if d >= 2 and (x * 5 + y * 3) % 17 == 0: col = P['wood2']
            c.px(x, y, col)
    c.hline(1, h - 1, w - 2, P['wood4']); c.hline(2, 1, w - 4, P['ink'])
    return c


def ribbon(kind='mid', style='red'):
    """Title ribbon pieces: 'left' 16x20, 'mid' 16x20 (tile-x), 'right' 16x20."""
    c = Canvas(16, 20)
    S = STYLES[style]['body']
    for y in range(3, 17):
        for x in range(16):
            col = S[2] if 5 < y < 14 else S[1]
            if y == 3 or y == 16: col = P['ink']
            elif y == 4 or y == 5: col = S[3]
            elif y == 15: col = S[0]
            c.px(x, y, col)
    if kind == 'left':
        for y in range(0, 20):
            for x in range(0, 16):
                c.px(x, y, CLEAR)
        for y in range(6, 20):                                           # tail
            for x in range(0, 9):
                c.px(x, y, S[1] if y < 18 else P['ink'])
        for y in range(3, 17):
            for x in range(6, 16):
                c.px(x, y, S[2] if 5 < y < 14 else S[1])
        c.hline(6, 3, 10, P['ink']); c.hline(6, 16, 10, P['ink']); c.vline(6, 3, 14, P['ink'])
        c.hline(7, 4, 9, S[3]); c.hline(7, 5, 9, S[3]); c.hline(7, 15, 9, S[0])
        c.vline(0, 6, 12, P['ink']); c.hline(0, 6, 7, P['ink']); c.hline(0, 17, 7, P['ink'])
        c.px(3, 12, P['ink']); c.px(2, 11, P['ink'])
    if kind == 'right':
        l = ribbon('left', style).flip_h(); return l
    return c


def divider_h(w=16, h=7):
    c = Canvas(w, h)
    c.hline(0, 3, w, P['wood1']); c.hline(0, 2, w, P['gold2']); c.hline(0, 4, w, P['gold1'])
    return c


def divider_center():
    c = Canvas(16, 7)
    c.hline(0, 3, 16, P['wood1']); c.hline(0, 2, 16, P['gold2']); c.hline(0, 4, 16, P['gold1'])
    c.rect(5, 1, 6, 5, P['ink']); c.rect(6, 2, 4, 3, P['gold3']); c.px(6, 2, P['gold4']); c.px(9, 4, P['gold1'])
    return c


# ------------------------------------------------------------------ controls
def checkbox(on, state='normal', d=14):
    c = box(d, d, 'parch' if False else 'wood', 'normal', corner=1, border=4, seam=False, studs=False, grain=False)
    c.rect(3, 3, d - 6, d - 6, P['ink'])
    inner = {'normal': P['par3'], 'hover': P['par4'], 'disabled': P['par1']}[state]
    c.rect(4, 4, d - 8, d - 8, inner)
    if state == 'hover': c.frame(2, 2, d - 4, d - 4, P['gold3'])
    if on:
        col = P['gr1'] if state != 'disabled' else P['st2']
        for (x, y) in ((4, 7), (5, 8), (6, 9), (7, 8), (8, 7), (9, 6), (10, 5)):
            c.px(x, y, col); c.px(x, y + 1, shade(col, .7))
    return c


def radio(on, state='normal', d=14):
    c = Canvas(d, d); r = d / 2
    c.circle(r, r, r, P['ink']); c.circle(r, r, r - 1, P['gold2'] if state != 'disabled' else P['st3'])
    c.circle(r, r, r - 2, P['ink']); c.circle(r, r, r - 3, {'normal': P['par3'], 'hover': P['par4'], 'disabled': P['par1']}[state])
    if on:
        c.circle(r, r, 2.6, P['rd2'] if state != 'disabled' else P['st2']); c.px(int(r) - 1, int(r) - 1, P['rd5'])
    return c


def toggle(on, w=28, h=14):
    c = Canvas(w, h)
    c.rect(0, 1, w, h - 2, P['ink']); c.rect(1, 0, w - 2, h, P['ink'])
    track = P['gr2'] if on else P['st2']
    c.rect(1, 1, w - 2, h - 2, shade(track, .7)); c.rect(2, 2, w - 4, h - 4, track)
    c.hline(2, 2, w - 4, shade(track, 1.2))
    kx = w - 10 if on else 1
    c.rect(kx, 1, 9, h - 2, P['ink']); c.rect(kx + 1, 2, 7, h - 4, P['wood4']); c.hline(kx + 1, 2, 7, P['wood5'])
    c.px(kx + 4, 6, P['gold3'])
    return c


def slider_track(w=16, h=8):
    c = Canvas(w, h)
    c.rect(0, 1, w, h - 2, P['ink']); c.rect(1, 0, w - 2, h, P['ink'])
    c.rect(1, 1, w - 2, h - 2, P['wood1']); c.hline(1, 2, w - 2, P['wood0'])
    c.hline(1, h - 2, w - 2, P['wood2'])
    return c


def slider_fill(w=16, h=8, col='gold'):
    c = Canvas(w, h)
    cols = {'gold': [P['gold1'], P['gold2'], P['gold3'], P['gold4']], 'green': [rgb('#1d5a2a'), rgb('#27803a'), rgb('#38a04a'), rgb('#7ad88a')],
            'red': [P['rd1'], P['rd2'], P['rd3'], P['rd4']], 'blue': [P['bl1'], P['bl2'], P['bl3'], P['bl4']]}[col]
    c.rect(0, 2, w, h - 4, cols[1]); c.hline(0, 2, w, cols[3]); c.hline(0, h - 3, w, cols[0]); c.hline(0, 3, w, cols[2])
    return c


def slider_handle(state='normal'):
    c = Canvas(10, 16)
    col = [P['wood3'], P['wood4'], P['wood5']][{'normal': 0, 'hover': 1, 'pressed': 0}[state]]
    c.rect(0, 1, 10, 14, P['ink']); c.rect(1, 0, 8, 16, P['ink'])
    c.rect(1, 1, 8, 14, P['gold2'] if state != 'normal' else P['gold1'])
    c.rect(2, 2, 6, 12, col); c.hline(2, 2, 6, P['wood5']); c.hline(2, 13, 6, P['wood1'])
    c.vline(5, 4, 8, P['wood1']); c.vline(4, 4, 8, shade(col, 1.15))
    return c


def bar_frame(w=24, h=10):
    c = Canvas(w, h)
    c.rect(0, 1, w, h - 2, P['ink']); c.rect(1, 0, w - 2, h, P['ink'])
    c.rect(1, 1, w - 2, h - 2, P['gold1']); c.rect(2, 2, w - 4, h - 4, P['ink'])
    c.rect(3, 3, w - 6, h - 6, P['wood0'])
    c.hline(1, 1, w - 2, P['gold3'])
    return c


BAR_COLORS = {
    'green': [rgb('#1d5a2a'), rgb('#38a04a'), rgb('#7ad88a'), rgb('#c6f6ca')],
    'red': [P['rd1'], P['rd3'], P['rd4'], P['rd5']],
    'blue': [P['bl1'], P['bl3'], P['bl4'], P['bl5']],
    'gold': [P['gold1'], P['gold2'], P['gold3'], P['gold4']],
    'yellow': [rgb('#7a5a14'), rgb('#d8a830'), rgb('#f0c850'), rgb('#fbe69a')],
}


def bar_fill(color, w=16, h=4):
    c = Canvas(w, h); cols = BAR_COLORS[color]
    c.rect(0, 0, w, h, cols[1]); c.hline(0, 0, w, cols[3]); c.hline(0, 1, w, cols[2]); c.hline(0, h - 1, w, cols[0])
    for x in range(3, w, 8): c.vline(x, 0, h, cols[2]) if False else None
    return c


def hp_bar_frame(w=18, h=4):
    c = Canvas(w, h); c.rect(0, 0, w, h, P['ink']); c.rect(1, 1, w - 2, h - 2, P['wood0']); return c


def hp_fill(color, w=16, h=2):
    c = Canvas(w, h); cols = BAR_COLORS[color]
    c.hline(0, 0, w, cols[2]); c.hline(0, 1, w, cols[1]); return c


def scroll_track(w=8, h=16):
    c = Canvas(w, h)
    c.rect(0, 0, w, h, P['ink']); c.rect(1, 0, w - 2, h, P['wood0'])
    c.vline(1, 0, h, P['wood1']); c.vline(w - 2, 0, h, P['wood2'])
    return c


def scroll_thumb(state='normal', w=8, h=16):
    c = Canvas(w, h)
    col = {'normal': P['wood3'], 'hover': P['wood4'], 'pressed': P['wood2']}[state]
    c.rect(0, 0, w, h, P['ink']); c.rect(1, 1, w - 2, h - 2, P['gold1'] if state != 'normal' else P['wood1'])
    c.rect(2, 1, w - 4, h - 2, col); c.vline(2, 1, h - 2, P['wood5'])
    c.vline(w - 3, 1, h - 2, P['wood1'])
    return c


def arrow_btn(direction, state='normal', d=8):
    c = Canvas(d, d)
    col = {'normal': P['wood3'], 'hover': P['wood4'], 'pressed': P['wood2']}[state]
    c.rect(0, 0, d, d, P['ink']); c.rect(1, 1, d - 2, d - 2, col)
    c.hline(1, 1, d - 2, P['wood5'])
    tri = Canvas(d, d)
    for i in range(3):
        tri.hline(3 - i, 2 + i, 2 * i + 2, P['gold3'])
    k = {'up': 0, 'left': 1, 'down': 2, 'right': 3}[direction]
    c.blit(tri.rot(k), 0, 0)
    return c


def textbox(state='normal', w=24, h=16):
    c = Canvas(w, h); m = _round_mask(w, h, 1)
    for y in range(h):
        for x in range(w):
            if m[y, x]:
                d = min(x, y, w - 1 - x, h - 1 - y)
                c.px(x, y, P['ink'] if d == 0 else (P['gold3'] if (d == 1 and state == 'focus') else (P['wood2'] if d == 1 else P['par4'])))
    if state == 'disabled':
        for y in range(2, h - 2):
            for x in range(2, w - 2): c.px(x, y, P['par2'])
    c.hline(2, 2, w - 4, P['par1']); c.vline(2, 2, h - 4, P['par2'])
    return c


def dropdown_arrow(state='normal'):
    c = box(16, 16, 'wood', 'hover' if state == 'hover' else ('pressed' if state == 'pressed' else 'normal'), corner=1, border=4, seam=False, studs=False)
    for i in range(4): c.hline(4 + i, 6 + i, 8 - 2 * i, P['gold4'] if i < 2 else P['gold3'])
    return c


def list_item(state='normal', w=16, h=12):
    c = Canvas(w, h)
    if state == 'normal': return c
    col = (*P['gold3'][:3], 70) if state == 'hover' else (*P['bl3'][:3], 200)
    c.rect(0, 0, w, h, col)
    if state == 'selected':
        c.hline(0, 0, w, P['gold3']); c.hline(0, h - 1, w, P['gold1'])
    return c


def card_slot(state='normal', w=28, h=32):
    c = Canvas(w, h); m = _round_mask(w, h, 2)
    rim = {'normal': P['wood3'], 'hover': P['gold2'], 'selected': P['gold3'], 'disabled': P['st2']}[state]
    for y in range(h):
        for x in range(w):
            if not m[y, x]: continue
            d = min(x, y, w - 1 - x, h - 1 - y)
            if d == 0: col = P['ink']
            elif d <= 1: col = rim
            elif d == 2: col = P['wood1']
            else: col = P['par3'] if state != 'disabled' else P['st3']
            c.px(x, y, col)
    for y in range(3, h - 3):
        for x in range(3, w - 3):
            if (x + y) % 5 == 0 and state != 'disabled': c.px(x, y, P['par2'])
    c.hline(3, h - 8, w - 6, P['wood2'])
    if state == 'selected':
        _studs(c, w, h, 0)
    return c


def minimap_frame(w=32, h=32):
    c = panel_wood(w, h)
    for y in range(6, h - 6):
        for x in range(6, w - 6):
            c.px(x, y, CLEAR)
    return c


def badge(d=10, style='red'):
    c = Canvas(d, d); r = d / 2
    c.circle(r, r, r, P['ink']); c.disc_shaded(r, r, r - 1, STYLES[style]['body'][1:], light=(-.5, -.6))
    return c


def keycap(w=12, h=12):
    c = Canvas(w, h)
    c.rect(0, 0, w, h - 1, P['ink']); c.rect(1, 1, w - 2, h - 4, P['st4']); c.hline(1, 1, w - 2, P['st6'])
    c.rect(1, h - 3, w - 2, 2, P['st2'])
    return c


# ------------------------------------------------------------------ icons (16x16, primitives + auto outline)
def _ic(fn):
    c = Canvas(16, 16); fn(c); c.outline(P['ink']); return c


def _tri(c, pts, col):
    xs = [p[0] for p in pts]; ys = [p[1] for p in pts]
    for y in range(min(ys), max(ys) + 1):
        for x in range(min(xs), max(xs) + 1):
            def sgn(a, b, p): return (a[0] - p[0]) * (b[1] - p[1]) - (b[0] - p[0]) * (a[1] - p[1])
            d1, d2, d3 = sgn((x + .5, y + .5), pts[0], pts[1]), sgn((x + .5, y + .5), pts[1], pts[2]), sgn((x + .5, y + .5), pts[2], pts[0])
            neg = d1 < 0 or d2 < 0 or d3 < 0; pos = d1 > 0 or d2 > 0 or d3 > 0
            if not (neg and pos): c.px(x, y, col)


def icons():
    I = {}
    G = P['gold3']; Gd = P['gold1']; W = P['white']

    I['play'] = _ic(lambda c: (_tri(c, [(4, 2), (4, 14), (13, 8)], P['gr3']), c.vline(4, 3, 10, P['gr5'])))
    I['pause'] = _ic(lambda c: (c.rect(3, 2, 4, 12, P['st4']), c.rect(9, 2, 4, 12, P['st4']), c.vline(3, 2, 12, P['st6']), c.vline(9, 2, 12, P['st6'])))
    I['stop'] = _ic(lambda c: (c.rect(3, 3, 10, 10, P['rd3']), c.hline(3, 3, 10, P['rd5'])))
    I['fast'] = _ic(lambda c: (_tri(c, [(1, 3), (1, 13), (8, 8)], P['gold3']), _tri(c, [(8, 3), (8, 13), (15, 8)], P['gold3'])))

    def gear(c):
        c.circle(8, 8, 5.6, P['st3'])
        for a in range(0, 360, 45):
            x = 8 + math.cos(math.radians(a)) * 6.2; y = 8 + math.sin(math.radians(a)) * 6.2
            c.rect(int(x - 1.4), int(y - 1.4), 3, 3, P['st4'])
        c.circle(8, 8, 2.6, CLEAR); c.circle(8, 8, 1.2, P['st1']); c.px(5, 5, P['st6']); c.px(10, 4, P['st6'])
    I['settings'] = _ic(gear)
    I['close'] = _ic(lambda c: (c.line(3, 3, 12, 12, P['rd4']), c.line(4, 3, 13, 12, P['rd3']), c.line(12, 3, 3, 12, P['rd4']), c.line(13, 3, 4, 12, P['rd3'])))
    I['plus'] = _ic(lambda c: (c.rect(6, 2, 4, 12, P['gr3']), c.rect(2, 6, 12, 4, P['gr3']), c.hline(6, 2, 4, P['gr5'])))
    I['minus'] = _ic(lambda c: (c.rect(2, 6, 12, 4, P['rd3']), c.hline(2, 6, 12, P['rd5'])))
    I['check'] = _ic(lambda c: [c.line(2, 8, 6, 12, P['gr3']) or c.line(3, 8, 6, 11, P['gr4']) or c.line(6, 12, 14, 3, P['gr3']) or c.line(6, 11, 13, 3, P['gr4'])])
    for k, d in {'left': 1, 'up': 0, 'right': 3, 'down': 2}.items():
        def mk(c, d=d):
            t = Canvas(16, 16); t.line(10, 3, 5, 8, G); t.line(5, 8, 10, 13, G); t.line(11, 3, 6, 8, G); t.line(6, 8, 11, 13, G)
            c.blit(t.rot((d - 1) % 4) if d != 1 else t, 0, 0)
        I['arrow_' + k] = _ic(mk)

    def home(c):
        _tri(c, [(1, 8), (8, 1), (15, 8)], P['red_roof3']); c.rect(3, 8, 10, 6, P['par3']); c.rect(7, 10, 3, 4, P['wood2'])
    I['home'] = _ic(home)

    def swords(c):
        c.line(2, 2, 13, 13, P['fe5']); c.line(3, 2, 14, 13, P['fe3']); c.line(13, 2, 2, 13, P['fe5']); c.line(12, 2, 1, 13, P['fe3'])
        c.line(10, 11, 13, 8, Gd); c.line(5, 11, 2, 8, Gd); c.px(13, 14, P['wood3']); c.px(2, 14, P['wood3'])
    I['battle'] = _ic(swords)

    def sword(c):
        c.line(3, 12, 12, 3, P['fe5']); c.line(4, 12, 13, 3, P['fe3']); c.line(2, 9, 6, 13, Gd); c.line(3, 9, 7, 13, G)
        c.px(2, 14, P['wood3']); c.px(1, 15, P['wood2'])
    I['sword'] = _ic(sword)

    def shield(c):
        for y in range(2, 15):
            w = 6 - max(0, y - 8) * .85
            c.hline(int(8 - w), y, int(2 * w), P['bl3'])
        c.vline(8, 3, 11, P['bl4']); c.hline(3, 3, 10, P['fe4']); c.px(8, 7, P['fe5'])
    I['shield'] = _ic(shield)

    def bow(c):
        for i, (x, y) in enumerate([(4, 2), (7, 3), (9, 5), (10, 8), (9, 11), (7, 13), (4, 14)]):
            c.px(x, y, P['wood4']); c.px(x + 1, y, P['wood2'])
        c.line(4, 2, 4, 14, P['par3']); c.line(3, 8, 14, 8, P['wood4']); c.px(14, 8, P['fe5']); c.px(13, 7, P['fe3']); c.px(13, 9, P['fe3'])
    I['bow'] = _ic(bow)

    def castle(c):
        c.rect(2, 6, 12, 8, P['st4']); c.rect(2, 3, 3, 4, P['st4']); c.rect(7, 3, 3, 4, P['st4']); c.rect(12, 3, 3, 4, P['st4'])
        for x in (2, 7, 12): c.hline(x, 3, 3, P['st6'])
        c.hline(2, 6, 12, P['st2']); c.rect(6, 9, 4, 5, P['wood2']); c.px(7, 10, P['wood4'])
    I['castle'] = _ic(castle)
    I['flag'] = _ic(lambda c: (c.vline(3, 1, 14, P['wood4']), c.rect(4, 2, 9, 6, P['rd3']), c.hline(4, 2, 9, P['rd5']), c.hline(4, 7, 9, P['rd1']), c.px(13, 4, CLEAR)))

    def coin(c):
        c.circle(8, 8, 6, G); c.circle(8, 8, 4.3, Gd); c.circle(8, 8, 3.6, P['gold2']); c.vline(8, 5, 6, G); c.px(6, 6, P['gold4']); c.px(7, 5, P['gold4'])
    I['gold'] = _ic(coin)

    def wood(c):
        c.rect(2, 4, 12, 4, P['wood3']); c.hline(2, 4, 12, P['wood5']); c.circle(13, 6, 2, P['sd2']); c.circle(13, 6, 1, P['wood4'])
        c.rect(1, 9, 12, 4, P['wood3']); c.hline(1, 9, 12, P['wood5']); c.circle(2, 11, 2, P['sd2']); c.circle(2, 11, 1, P['wood4'])
    I['wood'] = _ic(wood)

    def stone(c):
        c.circle(6, 9, 4.6, P['st3']); c.circle(11, 8, 3.8, P['st4']); c.px(4, 7, P['st6']); c.px(10, 6, P['st6']); c.circle(7, 11, 1.2, P['st2'])
    I['stone'] = _ic(stone)

    def food(c):
        c.ellipse(8, 9, 6.5, 4.2, P['br4']); c.ellipse(8, 8, 5.5, 3.3, P['sd3']); c.px(5, 7, W); c.line(5, 9, 8, 6, P['br3']); c.line(8, 9, 11, 6, P['br3'])
    I['food'] = _ic(food)

    def heart(c):
        c.circle(5, 6, 3.4, P['rd3']); c.circle(11, 6, 3.4, P['rd3']); _tri(c, [(1, 7), (15, 7), (8, 14)], P['rd3']); c.px(4, 4, P['rd5']); c.px(5, 4, P['rd5'])
    I['heart'] = _ic(heart)

    def skull(c):
        c.circle(8, 7, 5.5, P['fe5']); c.rect(5, 10, 6, 4, P['fe5']); c.rect(5, 6, 2, 3, P['ink']); c.rect(9, 6, 2, 3, P['ink']); c.px(8, 9, P['fe1'])
        for x in (6, 8, 10): c.vline(x, 12, 2, P['fe2'])
    I['skull'] = _ic(skull)

    def star(c):
        pts = []
        for i in range(10):
            a = math.radians(-90 + i * 36); r = 7 if i % 2 == 0 else 3
            pts.append((8 + math.cos(a) * r, 8.5 + math.sin(a) * r))
        for y in range(16):
            for x in range(16):
                px_, py_ = x + .5, y + .5
                inside = False
                j = len(pts) - 1
                for i in range(len(pts)):
                    if ((pts[i][1] > py_) != (pts[j][1] > py_)) and (px_ < (pts[j][0] - pts[i][0]) * (py_ - pts[i][1]) / (pts[j][1] - pts[i][1]) + pts[i][0]):
                        inside = not inside
                    j = i
                if inside: c.px(x, y, G if (x + y) % 5 else P['gold4'])
    I['star'] = _ic(star)

    def lock(c):
        c.rect(3, 7, 10, 7, P['gold2']); c.hline(3, 7, 10, P['gold4']); c.circle(8, 5, 3.2, P['fe3']); c.circle(8, 5, 1.8, CLEAR); c.rect(7, 9, 2, 3, P['ink'])
    I['lock'] = _ic(lock)

    def sound(c, on=True):
        c.rect(2, 6, 3, 4, P['fe4']); _tri(c, [(5, 6), (5, 10), (9, 13)], P['fe4']); _tri(c, [(5, 6), (9, 3), (9, 13)], P['fe3']); c.rect(5, 6, 2, 4, P['fe4'])
        if on:
            for r_ in (3.2, 5.6):
                for a in range(-55, 56, 10): c.px(int(8 + math.cos(math.radians(a)) * r_ + 1.5), int(8 + math.sin(math.radians(a)) * r_), G)
        else:
            c.line(10, 5, 15, 11, P['rd4']); c.line(15, 5, 10, 11, P['rd4'])
    I['sound_on'] = _ic(lambda c: sound(c, True)); I['sound_off'] = _ic(lambda c: sound(c, False))

    def music(c):
        c.circle(5, 12, 2.4, P['fe5']); c.circle(12, 10, 2.4, P['fe5']); c.vline(7, 3, 9, P['fe5']); c.vline(14, 2, 9, P['fe5']); c.hline(7, 3, 8, P['fe5']); c.hline(7, 4, 8, P['fe3'])
    I['music'] = _ic(music)
    I['fullscreen'] = _ic(lambda c: [c.line(2, 2, 6, 2, G) or c.line(2, 2, 2, 6, G) or c.line(13, 2, 9, 2, G) or c.line(13, 2, 13, 6, G) or c.line(2, 13, 6, 13, G) or c.line(2, 13, 2, 9, G) or c.line(13, 13, 9, 13, G) or c.line(13, 13, 13, 9, G)])

    def trophy(c):
        c.rect(4, 2, 8, 6, G); c.hline(4, 2, 8, P['gold4']); _tri(c, [(4, 8), (12, 8), (8, 11)], G); c.rect(7, 10, 2, 3, Gd); c.rect(4, 13, 8, 2, P['gold2'])
        c.line(3, 3, 3, 6, G); c.line(12, 3, 12, 6, G)
    I['trophy'] = _ic(trophy)

    def scroll(c):
        c.rect(3, 2, 10, 12, P['par3']); c.rect(2, 2, 12, 2, P['par4']); c.rect(2, 12, 12, 2, P['par2'])
        for y in (5, 7, 9): c.hline(5, y, 6, P['wood3'])
    I['scroll'] = _ic(scroll)

    def hammer(c):
        c.line(4, 13, 11, 6, P['wood3']); c.line(5, 13, 12, 6, P['wood2']); c.rect(8, 2, 7, 5, P['fe3']); c.hline(8, 2, 7, P['fe5'])
    I['hammer'] = _ic(hammer)

    def helmet(c):
        c.circle(8, 8, 6, P['fe3']); c.rect(2, 8, 12, 5, P['fe3']); c.rect(5, 8, 6, 2, P['ink']); c.vline(8, 2, 6, P['fe5']); c.px(5, 4, P['fe6'])
    I['helmet'] = _ic(helmet)

    def info(c, ch):
        c.circle(8, 8, 6.4, P['bl3']); c.circle(8, 8, 5, P['bl2'])
        if ch == 'i': c.rect(7, 3, 2, 2, W); c.rect(7, 6, 2, 6, W)
        else:
            c.hline(6, 4, 4, W); c.px(10, 5, W); c.px(10, 6, W); c.px(9, 7, W); c.px(8, 8, W); c.px(8, 9, W); c.px(8, 11, W)
    I['info'] = _ic(lambda c: info(c, 'i')); I['help'] = _ic(lambda c: info(c, '?'))

    def person(c):
        c.circle(8, 5, 3, P['sk3']); c.ellipse(8, 12, 5, 3.5, P['bl3']); c.rect(5, 9, 6, 3, P['bl3'])
    I['population'] = _ic(person)

    def crown(c):
        c.rect(2, 8, 12, 5, G); _tri(c, [(2, 8), (2, 3), (5, 8)], G); _tri(c, [(5, 8), (8, 2), (11, 8)], G); _tri(c, [(11, 8), (14, 3), (14, 8)], G)
        c.hline(2, 8, 12, P['gold4']); c.px(8, 10, P['rd3']); c.px(4, 10, P['bl4']); c.px(12, 10, P['bl4'])
    I['crown'] = _ic(crown)

    def tower(c):
        c.rect(4, 5, 8, 10, P['st4']); c.rect(3, 2, 10, 4, P['st3']); c.rect(3, 2, 2, 2, P['st5']); c.rect(7, 2, 2, 2, P['st5']); c.rect(11, 2, 2, 2, P['st5']); c.rect(7, 9, 2, 4, P['ink'])
    I['tower'] = _ic(tower)

    def save(c):
        c.rect(2, 2, 12, 12, P['bl3']); c.rect(4, 2, 8, 5, P['fe4']); c.rect(4, 9, 8, 5, P['par3']); c.rect(9, 3, 2, 3, P['fe2'])
    I['save'] = _ic(save)

    def menu(c):
        for y in (3, 7, 11): c.rect(2, y, 12, 2, P['par3']); c.hline(2, y, 12, P['par5'])
    I['menu'] = _ic(menu)

    def horse(c):
        c.ellipse(8, 9, 5, 3.5, P['br3']); c.circle(12, 5, 2.4, P['br4']); c.rect(5, 11, 2, 4, P['br2']); c.rect(10, 11, 2, 4, P['br2']); c.line(3, 7, 1, 10, P['br1'])
    I['cavalry'] = _ic(horse)

    def catapult_ic(c):
        c.rect(2, 10, 12, 3, P['wood3']); c.circle(4, 14, 1.5, P['wood1']); c.circle(12, 14, 1.5, P['wood1']); c.line(5, 10, 11, 3, P['wood4']); c.circle(12, 3, 1.8, P['st4'])
    I['siege'] = _ic(catapult_ic)

    def arrows_ic(c):
        for x in (4, 8, 12):
            c.vline(x, 3, 11, P['wood4']); c.px(x, 2, P['fe5']); c.px(x - 1, 3, P['fe3']); c.px(x + 1, 3, P['fe3']); c.px(x, 14, P['rd4']); c.px(x - 1, 13, P['par4'])
        c.hline(2, 8, 12, P['par3'])
    I['arrows'] = _ic(arrows_ic)

    def warehouse_ic(c):
        c.rect(1, 3, 14, 5, P['gold2']); c.hline(1, 3, 14, P['gold4']); c.rect(1, 8, 14, 6, P['wood3']); c.rect(5, 9, 6, 5, P['wood1']); c.vline(8, 9, 5, P['wood4'])
    I['warehouse'] = _ic(warehouse_ic)

    def load_ic(c):
        c.rect(1, 5, 14, 9, P['gold2']); c.rect(1, 3, 6, 3, P['gold2']); c.hline(1, 5, 14, P['gold4']); c.rect(3, 8, 10, 6, P['gold3']); c.hline(3, 8, 10, P['gold4'])
    I['load'] = _ic(load_ic)

    def exit_ic(c):
        c.rect(2, 2, 7, 12, P['wood3']); c.rect(3, 3, 5, 10, P['wood2']); c.px(7, 8, P['gold3'])
        c.line(9, 8, 14, 8, P['par5']); c.line(12, 6, 14, 8, P['par5']); c.line(12, 10, 14, 8, P['par5'])
    I['exit'] = _ic(exit_ic)

    def trade_ic(c):
        c.rect(2, 5, 8, 7, P['par4']); c.rect(9, 7, 3, 4, P['br3']); c.circle(4, 13, 1.6, P['wood1']); c.circle(9, 13, 1.6, P['wood1']); c.hline(2, 5, 8, P['white'])
        c.circle(13, 4, 2.4, P['gold3']); c.px(12, 3, P['gold4'])
    I['trade'] = _ic(trade_ic)

    def map_ic(c):
        c.rect(1, 3, 4, 11, P['par3']); c.rect(5, 2, 5, 11, P['par4']); c.rect(10, 3, 5, 11, P['par3']); c.vline(5, 2, 11, P['par1']); c.vline(10, 3, 11, P['par1'])
        c.line(3, 6, 7, 9, P['rd3']); c.line(7, 9, 12, 6, P['rd3']); c.px(12, 6, P['gold3'])
    I['map'] = _ic(map_ic)

    def cloud_ic(c):
        c.circle(5, 9, 3.6, rgb('#8890b8')); c.circle(10, 7, 4.4, rgb('#9aa2c8')); c.circle(12, 10, 3.2, rgb('#8890b8')); c.rect(4, 9, 10, 4, rgb('#8890b8')); c.hline(6, 5, 5, rgb('#c0c8e8'))
    I['fog'] = _ic(cloud_ic)
    return I


# ------------------------------------------------------------------ cursors (16x16, hotspot noted in meta)
def cursors():
    out = {}
    leg = {'#': P['ink'], '.': P['white'], 'o': P['fe4'], 'g': P['gold3'], 'r': P['rd3']}
    arrow = ["#...............", "##..............", "#.#.............", "#..#............", "#...#...........", "#....#..........",
             "#.....#.........", "#......#........", "#.......#.......", "#....#####......", "#..#.#..........", "#.# #.#.........",
             "##   #.#........", "#     #.#.......", "      #.#.......", "       ##......."]
    arrow = [r.replace(' ', '.') for r in arrow]
    ar = Canvas(16, 16)
    pts = [(0, 0), (0, 13), (3, 10), (6, 15), (8, 14), (5, 9), (10, 9)]
    ar.rect(0, 0, 1, 1, CLEAR)
    # draw filled arrow polygon
    for y in range(16):
        for x in range(16):
            px_, py_ = x + .5, y + .5
            inside = False; j = len(pts) - 1
            for i in range(len(pts)):
                xi, yi = pts[i]; xj, yj = pts[j]
                if ((yi > py_) != (yj > py_)) and (px_ < (xj - xi) * (py_ - yi) / (yj - yi) + xi): inside = not inside
                j = i
            if inside: ar.px(x, y, P['white'])
    ar.outline(P['ink'])
    out['cursor_arrow'] = (ar, (0, 0))

    h = Canvas(16, 16)
    h.rect(5, 1, 2, 8, P['sk3']); h.rect(7, 4, 2, 6, P['sk3']); h.rect(9, 5, 2, 6, P['sk3']); h.rect(11, 6, 2, 6, P['sk3']); h.rect(3, 8, 3, 3, P['sk3'])
    h.rect(4, 9, 9, 6, P['sk3']); h.vline(7, 5, 5, P['sk2']); h.vline(9, 6, 5, P['sk2']); h.vline(11, 7, 5, P['sk2']); h.outline(P['ink'])
    out['cursor_hand'] = (h, (6, 1))
    s = Canvas(16, 16)
    s.line(2, 13, 12, 3, P['fe5']); s.line(3, 13, 13, 3, P['fe3']); s.line(2, 10, 5, 13, P['gold2']); s.line(3, 10, 6, 13, P['gold3']); s.px(1, 14, P['wood3']); s.outline(P['ink'])
    out['cursor_attack'] = (s, (13, 2))
    x = Canvas(16, 16)
    for (a, b, cc, d) in ((8, 1, 8, 5), (8, 10, 8, 14), (1, 8, 5, 8), (10, 8, 14, 8)):
        x.line(a, b, cc, d, P['rd3'])
    x.circle(8, 8, 4.2, CLEAR); x.px(8, 8, P['rd4'])
    for a in range(0, 360, 15): x.px(int(8 + math.cos(math.radians(a)) * 4.4), int(8 + math.sin(math.radians(a)) * 4.4), P['rd4'])
    x.outline(P['ink'])
    out['cursor_target'] = (x, (8, 8))
    m = Canvas(16, 16)
    for (a, b, cc, d, e, f) in ((8, 1, 5, 4, 11, 4), (8, 14, 5, 11, 11, 11), (1, 8, 4, 5, 4, 11), (14, 8, 11, 5, 11, 11)):
        _tri(m, [(a, b), (e, f), (cc, d)], P['white'])
    m.rect(7, 4, 2, 8, P['white']); m.rect(4, 7, 8, 2, P['white']); m.outline(P['ink'])
    out['cursor_move'] = (m, (8, 8))
    return out
