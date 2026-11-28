"""World-map / trade-route / pause assets (16px tiles)."""
import math
from scipy import ndimage
from .core import *
from . import terrain as TR
from . import gamebtn as GB

T = 16
BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
YEL = [rgb('#8a6208'), rgb('#e8b010'), rgb('#ffd83a'), rgb('#fff2a0')]


# ------------------------------------------------------------------ map ground (stylised world map)
def map_tile(biome, seed=1):
    rng = random.Random(seed * 17 + hash(biome) % 97)
    if biome == 'grass':
        return ramp_texture(T, T, [P['gr2'], P['gr3'], P['gr3'], P['gr4']], seed + 3, cell=6, octaves=2, speckle=.05)
    if biome == 'forest':
        c = ramp_texture(T, T, [P['gr1'], P['gr2'], P['gr2'], P['gr3']], seed + 5, cell=5, octaves=2, speckle=.04)
        for (x, y) in ((4, 4), (11, 5), (7, 11), (13, 12), (2, 12)):
            x += rng.randint(-1, 1); y += rng.randint(-1, 1)
            c.circle(x, y + 1, 3.2, P['lf0']); c.disc_shaded(x, y, 2.8, [P['lf1'], P['lf2'], P['lf3'], P['lf4']], light=(-.6, -.7))
        return c
    if biome == 'hills':
        c = ramp_texture(T, T, [P['gr2'], P['gr3'], P['gr3'], P['gr4']], seed + 7, cell=6, octaves=2, speckle=.04)
        for (x, y) in ((5, 6), (12, 11)):
            c.ellipse(x, y + 1, 4.6, 3, P['dt1']); c.ellipse(x, y, 4.2, 2.8, P['dt3']); c.ellipse(x - 1, y - 1, 2.4, 1.2, P['dt4'])
        return c
    if biome == 'mountain':
        c = ramp_texture(T, T, [P['st1'], P['st2'], P['st2'], P['st3']], seed + 9, cell=5, octaves=2, speckle=.05)
        for (x, y, s) in ((5, 9, 5), (11, 12, 4), (12, 5, 4)):
            for i in range(s + 1):
                c.hline(x - i, y - s + i, i * 2 + 1, P['st4'] if i < s // 2 + 1 else P['st3'])
            for i in range(s + 1): c.px(x + i // 2 + 0, y - s + i, P['st1'])
            c.hline(x - 1, y - s, 3, P['st6']); c.px(x, y - s - 1, P['st6'])
        return c
    if biome == 'desert':
        c = ramp_texture(T, T, [P['sd1'], P['sd2'], P['sd3'], P['sd3']], seed + 11, cell=7, octaves=2, speckle=.05)
        for y in (4, 10): 
            for x in range(T): c.px(x, y + int(math.sin(x / 16 * 6.28) * 1.5), P['sd4'])
            for x in range(T): c.px(x, y + 1 + int(math.sin(x / 16 * 6.28) * 1.5), P['gold1'] if x % 3 == 0 else P['sd1'])
        return c
    if biome == 'snow':
        c = ramp_texture(T, T, [P['st5'], P['st6'], P['white'], P['white']], seed + 13, cell=6, octaves=2, speckle=.05)
        for (x, y) in ((4, 5), (11, 11)):
            c.circle(x, y, 2.4, rgb('#9ab6d0')); c.px(x, y - 1, P['white'])
        return c
    return Canvas(T, T)


MAP_GROUND = {b: (lambda i, b=b: map_tile(b, i + 1)) for b in ('grass', 'forest', 'hills', 'mountain', 'desert', 'snow')}
MAP_GROUND['sea'] = lambda i: TR.water(i % 4, seed=5)


def coast_autotile(mask, inner, outer, B=3.0, seed=3):
    """Land (inner) on sea (outer) with sandy shore and foam."""
    d_in, d_out = TR._dist_field(mask)
    n = value_noise(T, T, 4, seed, 1) - .5
    yy, xx = np.mgrid[0:T, 0:T]
    edge_d = np.minimum(np.minimum(xx, T - 1 - xx), np.minimum(yy, T - 1 - yy))
    d = d_in - B + n * 1.6 * np.clip(edge_d / 3.0, 0, 1)
    c = outer.copy()
    for y in range(T):
        for x in range(T):
            v = d[y, x]
            if v > 0:
                c.a[y, x] = inner.a[y, x]
                if v < 1.2: c.a[y, x] = P['sd2'] if (x + y) % 3 else P['sd3']
            else:
                if v > -1.0: c.a[y, x] = P['wa5'] if (x + y) % 2 else P['wa4']
                elif v > -2.4: c.a[y, x] = P['wa3']
    return c


# ------------------------------------------------------------------ fog of war
FOG_RAMP = [rgb('#272c48'), rgb('#2b3150'), rgb('#303757'), rgb('#363e5f')]


def fog_full(frame=0, alpha=238):
    tex = ramp_texture(T, T, FOG_RAMP, 41, cell=6, octaves=2, speckle=.06)
    a = np.roll(tex.a, shift=(frame * 2, frame * 4), axis=(0, 1)).copy()
    a[..., 3] = alpha
    rng = np.random.RandomState(8)
    for _ in range(14):                                       # lighter wisps
        x, y = rng.randint(0, T, 2); x2 = (x + frame * 4) % T
        a[y, x2] = (*FOG_RAMP[3][:3], alpha); a[y, (x2 + 1) % T] = (*FOG_RAMP[3][:3], alpha)
    c = Canvas(T, T); c.a = a
    return c


def fog_edge(mask, reach=5.0):
    """Fog tile whose rim is a stippled, feathered edge (transparent where the map is revealed)."""
    base = fog_full(0)
    g = np.zeros((3, 3), bool)
    g[0, 0] = mask & 128; g[0, 1] = mask & 1; g[0, 2] = mask & 2
    g[1, 0] = mask & 64; g[1, 1] = True; g[1, 2] = mask & 4
    g[2, 0] = mask & 32; g[2, 1] = mask & 16; g[2, 2] = mask & 8
    big = np.kron(g, np.ones((T, T), bool))
    d = ndimage.distance_transform_edt(np.pad(big, 1))[1:-1, 1:-1][T:2 * T, T:2 * T]
    c = Canvas(T, T)
    for y in range(T):
        for x in range(T):
            t = (d[y, x] - 0.5) / reach
            if t >= 1: c.a[y, x] = base.a[y, x]
            elif t > 0 and (BAYER[y % 4][x % 4] + .5) / 16 < t:
                p = base.a[y, x].copy()
                if t < .45: p[3] = 150
                c.a[y, x] = p
    return c


def fog_dim(alpha=110):
    c = Canvas(T, T); c.a[:] = (14, 16, 32, alpha); return c


# ------------------------------------------------------------------ kingdom markers
KCOL = {
    'red': [P['rd0'], P['rd1'], P['rd2'], P['rd3'], P['rd4']], 'blue': [P['bl0'], P['bl1'], P['bl2'], P['bl3'], P['bl4']],
    'green': [rgb('#12301a'), rgb('#1d5a2a'), rgb('#27803a'), rgb('#38a04a'), rgb('#6ac47a')],
    'yellow': [rgb('#4a3410'), rgb('#7a5a14'), rgb('#b0841c'), rgb('#d8a830'), rgb('#f0c850')],
    'purple': [rgb('#2a1236'), rgb('#431f56'), rgb('#5c2d74'), rgb('#7a4694'), rgb('#a878c8')],
    'orange': [rgb('#5a2a0a'), rgb('#8a4410'), rgb('#c06a18'), rgb('#e8902c'), rgb('#f8b860')],
    'teal': [rgb('#0e3a3a'), rgb('#175a5a'), rgb('#238080'), rgb('#38a8a0'), rgb('#6ad0c8')],
    'white': [rgb('#6a6a78'), rgb('#9a9aa8'), rgb('#c8c8d4'), rgb('#e8e8f0'), P['white']],
}


def castle_marker(color='red', state='revealed', frame=0):
    """28x30 map marker. states: revealed, hidden, player, selected (pulses with frame)."""
    c = Canvas(28, 30)
    ramp = KCOL.get(color, KCOL['red'])
    if state == 'hidden':
        c.circle(14, 19, 9.4, P['ink']); c.circle(14, 19, 8.4, rgb('#39405e')); c.circle(14, 19, 6.4, rgb('#2c3350'))
        for (x, y) in ((11, 15), (12, 14), (13, 14), (14, 14), (15, 15), (15, 16), (14, 17), (13, 18), (13, 19), (13, 21)): c.px(x, y, rgb('#8890b8'))
        c.px(14, 18, rgb('#8890b8')); c.px(14, 21, rgb('#8890b8'))
        return c
    plate = [P['par3'], P['par2'], P['par1']] if state != 'player' else [P['gold3'], P['gold2'], P['gold1']]
    if state == 'selected':
        r = 11.4 + (frame % 2) * .8
        for a in range(0, 360, 12): c.px(int(14 + math.cos(math.radians(a)) * r), int(19 + math.sin(math.radians(a)) * r), YEL[3] if (a // 12 + frame) % 2 else YEL[1])
        c.circle(14, 19, 10.2, P['ink']); c.circle(14, 19, 9.4, YEL[2]); c.circle(14, 19, 8.4, P['par3'])
    else:
        c.circle(14, 19, 9.8, P['ink']); c.circle(14, 19, 8.8, plate[1]); c.circle(14, 19, 7.8, plate[0])
    # castle
    c.rect(8, 17, 12, 7, P['ink']); c.rect(9, 18, 10, 5, P['st4']); c.hline(9, 18, 10, P['st6'])
    for x in (8, 12, 17): c.rect(x, 14, 3, 4, P['ink']); c.rect(x, 15, 2, 3, P['st3']); c.hline(x, 15, 2, P['st5'])
    c.rect(12, 14, 4, 5, P['ink']); c.rect(13, 15, 2, 4, P['st4'])
    c.rect(12, 20, 4, 4, P['ink']); c.rect(13, 21, 2, 3, P['wood2'])
    c.vline(14, 6, 9, P['ink']); c.vline(14, 7, 8, P['wood4'])
    flag = ramp if state != 'player' else KCOL['blue']
    for y in range(7, 12):
        for x in range(15, 22 - (y - 7)):
            c.px(x, y, flag[3] if y < 10 else flag[2])
    c.hline(15, 6, 7, P['ink']); c.vline(21, 7, 3, P['ink'])
    if state == 'player':                                                  # crown
        c.rect(11, 2, 7, 3, P['ink']); c.rect(12, 3, 5, 2, P['gold3']); c.px(12, 2, P['gold4']); c.px(14, 1, P['gold4']); c.px(16, 2, P['gold4'])
    return c


# ------------------------------------------------------------------ trade routes
def route_tile(kind, frame=0, thick=4):
    """16x16 overlay tile: dashed gold path on a dark belt. kinds: h v ne nw se sw."""
    segs = {'h': [(0, 8, 15, 8)], 'v': [(8, 0, 8, 15)], 'ne': [(8, 0, 8, 8), (8, 8, 15, 8)], 'nw': [(8, 0, 8, 8), (8, 8, 0, 8)],
            'se': [(8, 15, 8, 8), (8, 8, 15, 8)], 'sw': [(8, 15, 8, 8), (8, 8, 0, 8)]}[kind]
    c = Canvas(T, T)
    lo, hi = 8 - thick // 2, 8 + thick // 2 - 1
    path = {}
    for si, (x0, y0, x1, y1) in enumerate(segs):
        n = max(abs(x1 - x0), abs(y1 - y0)) + 1
        for i in range(n):
            px_ = x0 + (0 if x1 == x0 else (i if x1 > x0 else -i)); py_ = y0 + (0 if y1 == y0 else (i if y1 > y0 else -i))
            for k in range(lo, hi + 1):
                x, y = (px_, k) if y1 == y0 else (k, py_)
                path.setdefault((x, y), si * 8 + i)
    if len(segs) == 2:                                      # fill the corner block
        for yy in range(lo, hi + 1):
            for xx in range(lo, hi + 1): path.setdefault((xx, yy), 8)
    for (x, y) in path:                                     # outline
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            if (x + dx, y + dy) not in path: c.px(x + dx, y + dy, P['ink'])
    for (x, y), u in path.items():
        on = ((u + frame * 4) % 8) < 5
        c.px(x, y, YEL[2] if on else shade(P['wood1'], 1.1))
        if on and (y == lo or x == lo): c.px(x, y, YEL[3])
    return c


def caravan(direction='e', frame=0):
    """Small wagon marker (14x10 facing east, rotated)."""
    c = Canvas(14, 10)
    c.rect(2, 1, 8, 8, P['ink']); c.rect(3, 2, 6, 6, P['par4']); c.hline(3, 2, 6, P['white']); c.vline(6, 2, 6, P['par3'])
    c.rect(10, 3, 3, 4, P['ink']); c.rect(10, 4, 2, 2, P['br3']); c.px(12, 4, P['br4'])
    c.rect(3 + frame % 2, 0, 2, 1, P['ink']); c.rect(3 + frame % 2, 9, 2, 1, P['ink']); c.rect(7 - frame % 2, 0, 2, 1, P['ink']); c.rect(7 - frame % 2, 9, 2, 1, P['ink'])
    k = {'e': 0, 'n': 1, 'w': 2, 's': 3}[direction]
    return c.rot(k) if k else c


def waypoint():
    c = Canvas(8, 8); c.circle(4, 4, 3.6, P['ink']); c.circle(4, 4, 2.6, YEL[2]); c.px(3, 3, YEL[3]); return c


# ------------------------------------------------------------------ direction cards + compass
def dir_card(direction, state='normal'):
    """48x48: plaque 40x40 + gold arrow. states normal/hover/selected/disabled."""
    base_state = {'normal': 'normal', 'hover': 'hover', 'selected': 'normal', 'disabled': 'disabled'}[state]
    color = 'brown' if state in ('normal', 'hover') else ('black' if state == 'selected' else 'brown')
    plate = GB.render_plate(GB.mask_rrect(40, 40, 5), GB.COLORS[color], base_state)
    c = Canvas(48, 48)
    c.blit(plate, 4, 4)
    col = YEL[3] if state == 'selected' else (YEL[2] if state != 'disabled' else rgb('#6a6a6a'))
    tri = Canvas(20, 20)
    for i in range(8):
        tri.hline(10 - (i + 1), 2 + i, 2 * (i + 1), col)
    tri.rect(8, 10, 4, 8, col); tri.vline(8, 10, 8, shade(col, 1.15)); tri.vline(9, 3, 7, shade(col, 1.1))
    tri.outline(P['ink'])
    k = {'n': 0, 'w': 1, 's': 2, 'e': 3}[direction]
    c.blit(tri.rot(k) if k else tri, 14, 14)
    if state == 'selected':
        c2 = Canvas(48, 48)
        pl = GB.mask_rrect(44, 44, 7)
        d = ndimage.distance_transform_edt(np.pad(pl, 1))[1:-1, 1:-1]
        ring = Canvas(44, 44)
        for y in range(44):
            for x in range(44):
                if pl[y, x] and d[y, x] <= 1.6: ring.px(x, y, YEL[3] if d[y, x] > 1.0 else YEL[2])
        c2.blit(ring, 2, 2); c2.blit(c, 0, 0)
        c = c2
    return c


def compass_rose():
    c = Canvas(40, 40); cx = cy = 20
    c.circle(cx, cy, 18.6, P['ink']); c.circle(cx, cy, 17.6, P['gold2']); c.circle(cx, cy, 16, P['ink']); c.circle(cx, cy, 15, P['par3'])
    for (dx, dy, col) in ((0, -1, P['rd3']), (0, 1, P['wood3']), (1, 0, P['wood3']), (-1, 0, P['wood3'])):
        for i in range(1, 13):
            half = max(0, 3 - i * 3 // 12)
            for k in range(-half, half + 1):
                x, y = (cx + dx * i + (k if dx == 0 else 0)), (cy + dy * i + (k if dy == 0 else 0))
                c.px(x, y, col if k >= 0 else shade(col, .75))
    c.circle(cx, cy, 2.2, P['ink']); c.circle(cx, cy, 1.4, P['gold3'])
    return c


# ------------------------------------------------------------------ pause bits
def focus_frame(frame=0, sz=24, b=8):
    """9-slice (border 8) animated 'marching ants' yellow frame, transparent centre."""
    c = Canvas(sz, sz)
    ph = frame * 4
    # centre dashes (period 8) on 4 sides
    for i in range(sz):
        on = ((i + ph) % 8) < 5
        if on:
            for k in (3, 4):
                c.px(i, k, YEL[2] if k == 3 else YEL[1]); c.px(i, sz - 1 - k, YEL[2] if k == 4 else YEL[1])
                c.px(k, i, YEL[2] if k == 3 else YEL[1]); c.px(sz - 1 - k, i, YEL[2] if k == 4 else YEL[1])
    # L-shaped corners
    for (fx, fy) in ((0, 0), (1, 0), (0, 1), (1, 1)):
        for k in range(10):
            for t in (2, 3, 4):
                col = YEL[3] if t == 2 else (YEL[2] if t == 3 else YEL[1])
                x1 = (k if not fx else sz - 1 - k); y1 = (t if not fy else sz - 1 - t)
                c.px(x1, y1, col)
                x2 = (t if not fx else sz - 1 - t); y2 = (k if not fy else sz - 1 - k)
                c.px(x2, y2, col)
    # clear the centre dashes inside the 9-slice middle only keep border area
    for y in range(b, sz - b):
        for x in range(b, sz - b): c.a[y, x] = 0
    # re-clear anything beyond border-width into the middle region rows/cols
    c.outline(P['ink'])
    return c


def dim_dither():
    c = Canvas(4, 4)
    for y in range(4):
        for x in range(4):
            if BAYER[y][x] < 12: c.px(x, y, (6, 8, 22, 190))
    return c


def dim_flat(alpha=150):
    c = Canvas(2, 2); c.a[:] = (6, 8, 22, alpha); return c


def pause_panel(w=32, h=32):
    c = Canvas(w, h)
    m = GB.mask_rrect(w, h, 4)
    d = ndimage.distance_transform_edt(np.pad(m, 1))[1:-1, 1:-1]
    rng = random.Random(3)
    for y in range(h):
        for x in range(w):
            if not m[y, x]: continue
            dd = d[y, x]
            if dd <= 1: col = P['ink']
            elif dd <= 2: col = P['gold3']
            elif dd <= 3: col = P['gold1']
            elif dd <= 4: col = P['ink']
            else: col = (16, 12, 24, 238) if rng.random() > .1 else (24, 18, 34, 238)
            c.px(x, y, col)
    for (x, y) in ((6, 6), (w - 7, 6), (6, h - 7), (w - 7, h - 7)): c.rect(x, y, 2, 2, P['gold3'])
    return c
