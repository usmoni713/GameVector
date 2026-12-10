"""Extra terrain / structure textures requested in the procedural-generation report:
bridges (wood + stone, H and V, modular), ploughed fields (4 growth stages), reeds, fords,
ruined towers, damaged wall cells, rubble, destroyed gates, ruined buildings, well with bucket."""
import math
from .core import *
from . import terrain as TR
from . import walls as WL
from .props import well as _well

T = 16


# ================================================================== fields
def field(variant, seed=3):
    """0 bare plough, 1 sprouts, 2 green crop, 3 ripe wheat. 16x16 tile, furrows run along x (rotate for vertical)."""
    rng = random.Random(seed * 13 + variant)
    c = Canvas(T, T)
    for y in range(T):
        ph = y % 8
        for x in range(T):
            if ph in (0, 1): col = P['dt0'] if ph == 0 else P['dt1']                      # furrow
            elif ph in (2, 3): col = P['dt2']
            elif ph in (4, 5): col = P['dt3']
            elif ph == 6: col = P['dt2']
            else: col = P['dt1']
            if col in (P['dt2'], P['dt3']) and rng.random() < .1: col = shade(col, .9)
            c.px(x, y, col)
    if variant >= 1:
        for row in (0, 8):
            for x in range(0, T, 2 if variant >= 2 else 4):
                ox = x + (rng.randrange(0, 2) if variant >= 2 else 0)
                y0 = row + 4
                if variant == 1:
                    c.px(ox, y0 - 1, P['gr3']); c.px(ox, y0, P['gr2']); c.px(ox + 1, y0, P['gr4'])
                elif variant == 2:
                    for dy in range(-3, 2):
                        c.px(ox, y0 + dy, [P['gr4'], P['gr3'], P['gr3'], P['gr2'], P['gr1']][dy + 3]); c.px(ox + 1, y0 + dy + 1, P['gr2'] if dy % 2 else P['gr3'])
                else:
                    for dy in range(-3, 2):
                        c.px(ox, y0 + dy, [P['gold4'], P['gold3'], P['gold3'], P['gold2'], P['gold1']][dy + 3]); c.px(ox + 1, y0 + dy + 1, P['sd3'] if dy % 2 else P['gold2'])
                    c.px(ox, y0 - 4, P['gold4'])
    return c


# ================================================================== reeds (16x24 overlay)
def reed(variant, sway=0):
    """variants 0,1; sway -1..1 shifts the tips (animation)."""
    rng = random.Random(7 + variant * 5)
    c = Canvas(T, 24)
    stalks = [(3, 17, 2), (6, 21, 1), (9, 19, 2), (12, 16, 1), (7, 14, 0)] if variant == 0 else [(2, 18, 1), (5, 15, 2), (8, 20, 1), (11, 17, 2), (13, 21, 1), (9, 12, 0)]
    # mud/shadow base
    c.ellipse(8, 22, 7, 2, (20, 40, 30, 120))
    for (x, h, cat) in stalks:
        top_x = x + sway * (h / 12.0)
        n = h
        for t in range(n):
            u = t / max(1, n - 1)
            xx = x + (top_x - x) * u * u
            yy = 22 - t
            col = P['gr1'] if t < 4 else (P['gr2'] if t % 3 else P['gr3'])
            c.px(int(round(xx)), yy, col)
            if t > 3 and t % 4 == 0: c.px(int(round(xx)) + (1 if x % 2 else -1), yy - 1, P['gr4'])
        tx, ty = int(round(top_x)), 22 - n
        if cat:
            for k in range(3): c.px(tx, ty - k, P['br2'] if k != 1 else P['br3'])
            c.px(tx + 1, ty - 1, P['br1']); c.px(tx, ty - 3, P['br4'])
    c.outline(P['ink']) if False else None
    return c


# ================================================================== ford
def ford(direction, frame):
    """16x16 shallow crossing laid over water: pale shallow band, sand bottom, stepping stones."""
    base = TR.water(frame % 4, seed=7)
    c = base.copy()
    rng = random.Random(9)
    lo, hi = 3, 12
    for y in range(T):
        for x in range(T):
            u = y if direction == 'h' else x
            v = x if direction == 'h' else y
            if lo <= u <= hi:
                edge = u in (lo, hi)
                col = mix(tuple(int(q) for q in P['wa3']), tuple(int(q) for q in P['sd2']), .55 if not edge else .25)
                if (x + y) % 3 == 0 and not edge: col = mix(col, tuple(int(q) for q in P['wa4']), .35)
                c.px(x, y, col)
    for k in range(0, T, 5):
        px_, py_ = (k + 1, 7 + (k // 5) % 2) if direction == 'h' else (7 + (k // 5) % 2, k + 1)
        c.ellipse(px_ + .5, py_ + .5, 2.5, 2.1, P['ink']); c.disc_shaded(px_ + .5, py_ + .5, 2.0, [P['st2'], P['st3'], P['st4'], P['st5']], light=(-.6, -.7))
    for _ in range(3):
        c.px(rng.randrange(T), rng.randrange(T), P['wa5'])
    return c


# ================================================================== bridges
def _deck_tile(kind='wood'):
    c = Canvas(T, T)
    # shadow on the water below (rows 14-15)
    c.rect(0, 13, T, 3, (10, 30, 60, 80))
    deck = [P['wood2'], P['wood3'], P['wood4'], P['wood3']] if kind == 'wood' else [P['st3'], P['st4'], P['st4'], P['st5']]
    for y in range(2, 12):
        for x in range(T):
            if kind == 'wood':
                col = deck[(x // 4) % 4]
                if x % 4 == 0: col = P['wood1']
                elif y == 2: col = P['wood5']
            else:
                col = deck[((x // 8) + (y // 4)) % 4]
                if x % 8 == 0 or y % 4 == 0: col = P['st2']
            c.px(x, y, col)
    # rails
    if kind == 'wood':
        c.rect(0, 0, T, 2, P['wood4']); c.hline(0, 0, T, P['wood5']); c.hline(0, 2, T, P['wood1'])
        c.rect(0, 12, T, 2, P['wood3']); c.hline(0, 13, T, P['wood1']); c.hline(0, 12, T, P['wood4'])
        for x in (1, 9):
            c.rect(x, -0, 3, 3, P['wood3']) if False else None
            c.rect(x, 0, 3, 4, P['ink']); c.rect(x, 0, 2, 3, P['wood5']); c.px(x + 2, 2, P['wood1'])
            c.rect(x, 11, 3, 4, P['ink']); c.rect(x, 11, 2, 3, P['wood4']); c.px(x + 2, 13, P['wood1'])
    else:
        c.rect(0, 0, T, 3, P['st4']); c.hline(0, 0, T, P['st6']); c.hline(0, 3, T, P['st1'])
        c.rect(0, 11, T, 3, P['st3']); c.hline(0, 13, T, P['st1']); c.hline(0, 11, T, P['st5'])
        for x in (0, 8): c.vline(x, 0, 3, P['st2']); c.vline(x, 11, 3, P['st2'])
    return c


def bridge_mid(kind='wood'):
    return _deck_tile(kind)


def bridge_end(kind='wood', right=False):
    c = _deck_tile(kind)
    for y in range(2, 12):
        for x in range(0, 5):
            col = P['dt3'] if (x + y) % 3 else P['dt2']
            if kind == 'stone': col = P['st4'] if (x + y) % 2 else P['st3']
            c.px(x, y, col)
    c.vline(4, 2, 10, P['ink']); c.vline(5, 2, 10, P['wood1'] if kind == 'wood' else P['st1'])
    for y in (2, 11):
        c.rect(0, y - 2 if y == 2 else y, 6, 3, P['wood4'] if kind == 'wood' else P['st4']); c.hline(0, y - 2 if y == 2 else y + 2, 6, P['ink'])
    return c.flip_h() if right else c


def bridge_h(kind='wood', n=2):
    c = Canvas(T * n, T)
    for i in range(n): c.blit(bridge_mid(kind), i * T, 0)
    return c


def bridge_v(kind='wood', n=2):
    return bridge_h(kind, n).rot(1)


# ================================================================== ruined towers & damaged walls
def _rubble(c, cx, cy, rx, ry, n, rng, cols=None):
    cols = cols or [P['st1'], P['st2'], P['st3'], P['st4']]
    for _ in range(n):
        x = cx + rng.uniform(-rx, rx); y = cy + rng.uniform(-ry, ry)
        if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 > 1: continue
        r = rng.choice([1.2, 1.6, 2.0, 2.4])
        c.ellipse(x, y, r + .6, r * .85 + .5, P['ink']); c.disc_shaded(x, y, r, [rng.choice(cols[:2]), cols[1], cols[2], cols[3]], light=(-.6, -.7))


def _beam(c, p0, p1, w=2.2):
    from .rig import capsule
    capsule(c, p0, p1, w, [P['wood0'], P['wood1'], P['wood1'], P['wood2']])


def ruined_tower(level='std', variant=0, seed=1, wood=False):
    base, _ = (WL.tower_round(level) if not wood else WL.tower_square(level))
    D = base.w; R = D / 2
    rng = random.Random(seed * 31 + variant + (7 if wood else 0))
    c = base.copy()
    cx = cy = R
    ang0, span = (200, 140) if variant == 0 else (-10, 250)
    for y in range(D):
        for x in range(D):
            if c.a[y, x][3] == 0: continue
            a = (math.degrees(math.atan2(y - cy, x - cx)) - ang0) % 360
            dist = math.hypot(x - cx, y - cy)
            if wood:
                gone = (a < span + 20 and dist > R * .25) or (variant == 1 and dist < R * .62)
                if gone: c.a[y, x] = ((46, 36, 30, 255) if rng.random() < .75 else (64, 52, 42, 255)) if dist < R * .9 else (0, 0, 0, 0)
                continue
            gone = (a < span + rng.uniform(-8, 8) and dist > R * .3) or (variant == 1 and dist < R * .6)
            if gone: c.a[y, x] = (0, 0, 0, 0)
    # scorching + cracks
    for _ in range(int(D * 1.2)):
        x, y = rng.randrange(D), rng.randrange(D)
        if c.a[y, x][3]: c.a[y, x] = (*[int(v * .55) for v in c.a[y, x][:3]], 255)
    for _ in range(5):
        x, y = rng.randrange(8, D - 8), rng.randrange(8, D - 8)
        for _s in range(rng.randrange(5, 11)):
            if c.a[y, x][3]: c.px(x, y, P['ink'])
            x += rng.choice([-1, 0, 1]); y += rng.choice([0, 1, 1])
    # rubble pile where the wall fell + scattered stones
    px_ = cx + math.cos(math.radians(ang0 + span / 2)) * R * .55; py_ = cy + math.sin(math.radians(ang0 + span / 2)) * R * .55
    cols = [P['wood0'], P['wood1'], P['wood2'], P['wood3']] if wood else None
    _rubble(c, px_, py_, R * .45, R * .38, 34 if variant == 0 else 60, rng, cols)
    if wood or variant == 1:
        for _ in range(4): _beam(c, (px_ + rng.uniform(-8, 8), py_ + rng.uniform(-6, 6)), (px_ + rng.uniform(-12, 12), py_ + rng.uniform(-9, 9)))
    for _ in range(12):
        x, y = rng.randrange(2, D - 2), rng.randrange(2, D - 2)
        if not c.a[y, x][3]: c.ellipse(x, y, 1.4, 1.1, P['st3']) if rng.random() < .3 else None
    c.outline(P['ink'])
    sh = Canvas(D, D); sh.a[..., 3] = 0
    return c


def damaged_wall(mask, level='std', mat='stone', seed=1):
    c = WL.wall_cell(mask, level, mat, seed)
    S = c.w; rng = random.Random(seed * 9 + mask + (0 if level == 'std' else 100))
    # knock out merlons along the parapets
    for bit, k in ((WL.N, 0), (WL.E, 3), (WL.S_, 2), (WL.W, 1)):
        if mask & bit: continue
        layer = Canvas(S, S)
        for x0 in range(4, S, 16):
            if rng.random() < .55:
                layer.rect(x0, 0, 9, WL.PAR + 1, P['st1'] if mat == 'stone' else P['wood0'])
                for _ in range(5): layer.px(x0 + rng.randrange(9), rng.randrange(WL.PAR + 1), P['st3'])
        lay = layer.rot(k) if k else layer
        for y in range(S):
            for x in range(S):
                if lay.a[y, x][3]: c.a[y, x] = lay.a[y, x]
    # breach + cracks + scorch
    bx, by = rng.randrange(6, S - 14), rng.randrange(6, S - 12)
    for y in range(by, by + 9):
        for x in range(bx, bx + 11):
            if (x - bx - 5) ** 2 / 30.0 + (y - by - 4) ** 2 / 16.0 < 1 and rng.random() < .9:
                c.px(x, y, P['st1'] if rng.random() < .6 else P['st0'])
    _rubble(c, bx + 5, by + 5, 7, 5, 9, rng)
    for _ in range(3):
        x, y = rng.randrange(2, S - 2), rng.randrange(2, S - 2)
        for _s in range(rng.randrange(6, 14)):
            c.px(x, y, P['ink']); x += rng.choice([-1, 0, 1]); y += rng.choice([0, 1])
    for _ in range(S * S // 24):
        x, y = rng.randrange(S), rng.randrange(S)
        p = c.a[y, x]
        if p[3]: c.a[y, x] = (int(p[0] * .6), int(p[1] * .6), int(p[2] * .6), 255)
    return c


def wall_rubble(level='std', variant=0, seed=2):
    S = 32 if level == 'std' else 48
    rng = random.Random(seed * 5 + variant + (50 if level == 'exp' else 0))
    c = Canvas(S, S)
    c.ellipse(S / 2 + 1.5, S / 2 + 2, S * .46, S * .3, (0, 0, 0, 60))
    _rubble(c, S / 2, S / 2, S * .46, S * .32, 26 + S // 2, rng)
    if variant % 2: [(_beam(c, (rng.uniform(6, S - 6), rng.uniform(S * .3, S * .7)), (rng.uniform(6, S - 6), rng.uniform(S * .3, S * .7)))) for _ in range(2)]
    for _ in range(6): c.px(rng.randrange(S), rng.randrange(S), (30, 26, 24, 110))
    return c


def destroyed_gate(level='std', seed=3):
    g = WL.gate('reinforced', True, level, 'stone')
    c = g.copy(); rng = random.Random(seed)
    for y in range(g.h):
        for x in range(10, 54):
            if rng.random() < .55 and 5 <= y < g.h - 5: c.px(x, y, P['st1'] if rng.random() < .5 else (22, 18, 16, 255))
    _rubble(c, 32, g.h / 2, 18, g.h * .3, 16, rng)
    for k in range(4): _beam(c, (rng.uniform(14, 50), rng.uniform(8, g.h - 8)), (rng.uniform(14, 50), rng.uniform(8, g.h - 8)), 2.0)
    for _ in range(40): c.px(rng.randrange(g.w), rng.randrange(g.h), (24, 20, 18, 255)) if rng.random() < .5 else None
    return c


def building_ruin(w_tiles, h_tiles, variant=0, seed=4):
    W_, H_ = w_tiles * T + 4, h_tiles * T + 10
    rng = random.Random(seed * 7 + w_tiles * 3 + h_tiles + variant * 11)
    c = Canvas(W_, H_)
    c.ellipse(W_ / 2 + 1, H_ / 2 + 3, W_ * .46, H_ * .38, (0, 0, 0, 60))
    # charred floor + ash
    c.ellipse(W_ / 2, H_ / 2 + 1, W_ * .44, H_ * .36, (38, 30, 26, 255))
    for _ in range(W_ * H_ // 14): c.px(int(W_ / 2 + rng.uniform(-W_ * .42, W_ * .42)), int(H_ / 2 + rng.uniform(-H_ * .34, H_ * .34)), rng.choice([(58, 50, 44, 255), (26, 22, 20, 255), (74, 66, 58, 255)]))
    # remnant stone walls (low)
    for _ in range(3 + w_tiles):
        x = rng.uniform(6, W_ - 12); y = rng.uniform(6, H_ - 12)
        c.rect(int(x), int(y), rng.choice([8, 10, 12]), 4, P['ink']); c.rect(int(x) + 1, int(y) + 1, 6, 2, rng.choice([P['st3'], P['st4']]))
    _rubble(c, W_ / 2, H_ / 2, W_ * .38, H_ * .3, 18 + w_tiles * h_tiles * 2, rng, [P['red_roof1'], P['red_roof2'], P['st2'], P['st3']] if variant == 0 else None)
    for _ in range(3 + w_tiles):                                 # burnt beams
        x, y = rng.uniform(8, W_ - 8), rng.uniform(8, H_ - 8)
        _beam(c, (x, y), (x + rng.uniform(-14, 14), y + rng.uniform(-8, 8)), 2.4)
    for _ in range(w_tiles * 3):                                 # embers
        c.px(rng.randrange(6, W_ - 6), rng.randrange(6, H_ - 6), P['fire2'] if rng.random() < .5 else P['fire3'])
    return c


# ================================================================== wells with a bucket
def well_bucket(frame=0, roofed=False):
    base = _well()
    c = Canvas(24, 28) if roofed else Canvas(20, 24)
    ox = 2 if roofed else 0; oy = 6 if roofed else 3
    c.blit(base, ox, oy)
    cx, cy = ox + 10, oy + 10
    if roofed:
        for x in (ox - 1, ox + 19): c.rect(x, oy + 2, 2, 12, P['ink']); c.rect(x, oy + 2, 1, 11, P['wood3'])
        c.rect(ox - 2, 1, 26, 8, P['ink']); c.rect(ox - 1, 2, 24, 6, P['red_roof3']); c.hline(ox - 1, 2, 24, P['red_roof5']); c.hline(ox - 1, 7, 24, P['red_roof1'])
        c.rect(ox + 2, 4, 18, 1, P['red_roof1'])
        c.rect(cx - 8, oy + 8, 16, 2, P['wood1']); c.hline(cx - 8, oy + 8, 16, P['wood4'])
    if frame == 0:
        b = (cx + 5, cy - 3)                                         # bucket on the rim
        c.ellipse(b[0], b[1], 3.0, 2.4, P['ink']); c.ellipse(b[0], b[1], 2.3, 1.8, P['wood3']); c.ellipse(b[0], b[1] - .3, 1.6, 1.0, P['wa3'])
        c.hline(b[0] - 2, b[1], 5, P['fe2'])
    else:
        c.vline(cx, oy + 8 if roofed else cy - 5, 5, P['par3'])
        b = (cx, cy + 1)
        c.ellipse(b[0], b[1], 3.0, 2.4, P['ink']); c.ellipse(b[0], b[1], 2.3, 1.8, P['wood3']); c.ellipse(b[0], b[1] - .3, 1.6, 1.0, P['wa4'])
    return c
