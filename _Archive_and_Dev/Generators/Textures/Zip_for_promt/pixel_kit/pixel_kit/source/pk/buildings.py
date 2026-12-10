"""City buildings.
 * roof autotiles (blob-47) for 6 roof materials  -> any footprint shape can be tiled
 * composed buildings from rectangles (hut, houses, L/T/U shapes, hall, inn, chapel, round house)
 * 4 warehouses (food / equipment / arrows / swords) with a loading yard and 3 stock states
 * goods + street props
Everything is drawn facing SOUTH: roof, then a facade strip with windows and a door on the south edge."""
import math
from scipy import ndimage
from .core import *
from .terrain import BLOB_MASKS, BLOB_LOOKUP, T as TILE

T = 16
FH = 6                      # facade strip height (px)
SH = 4                      # drop-shadow margin (px)

# ---------------------------------------------------------------- roof materials
MATS = {
    'red':    dict(kind='shingle', ramp=[P['red_roof1'], P['red_roof2'], P['red_roof3'], P['red_roof4'], P['red_roof5']], wall='plaster'),
    'brown':  dict(kind='shingle', ramp=[P['wood0'], P['wood1'], P['wood2'], P['wood3'], P['wood4']], wall='timber'),
    'thatch': dict(kind='thatch',  ramp=[rgb('#6a5224'), rgb('#8a6c30'), rgb('#a8883e'), rgb('#c8a850'), rgb('#e0c878')], wall='timber'),
    'slate':  dict(kind='slate',   ramp=[P['st1'], P['st2'], P['st3'], P['st4'], P['st5']], wall='stone'),
    'blue':   dict(kind='shingle', ramp=[P['bl0'], P['bl1'], P['bl2'], P['bl3'], P['bl4']], wall='plaster'),
    'green':  dict(kind='shingle', ramp=[rgb('#1f4a3a'), rgb('#2c6a52'), rgb('#3f8a6a'), rgb('#5fb08a'), rgb('#8fd8b0')], wall='stone'),
}
WALLS = {
    'plaster': dict(base=P['par4'], dark=P['par2'], beam=P['wood2']),
    'timber':  dict(base=P['wood3'], dark=P['wood2'], beam=P['wood1']),
    'stone':   dict(base=P['st4'], dark=P['st2'], beam=P['st1']),
}


def roof_pattern(kind, ramp, seed=1):
    """16x16 seamless roof texture."""
    d0, d1, d2, d3, d4 = ramp
    c = Canvas(T, T); rng = random.Random(seed)
    for y in range(T):
        for x in range(T):
            if kind == 'shingle':
                row = y // 4; sx = (x + (4 if row % 2 else 0)) % 8
                col = d2
                if y % 4 == 3: col = d1
                elif y % 4 == 0: col = d3
                if sx == 0: col = d1 if y % 4 else d2
                if col == d2 and rng.random() < .07: col = d3
            elif kind == 'slate':
                row = y // 4; sx = (x + (4 if row % 2 else 0)) % 8
                blk = (row * 7 + (x + (4 if row % 2 else 0)) // 8 * 3) % 5
                col = [d2, d3, d2, d1 if False else d2, d3][blk]
                if y % 4 == 3: col = d1
                elif y % 4 == 0: col = d4 if blk % 2 else d3
                if sx == 0: col = d1
            else:                                          # thatch: diagonal straw strokes
                col = d2
                k = (x + y * 2) % 8
                if k == 0: col = d1
                elif k == 1: col = d3
                elif k == 4 and rng.random() < .5: col = d4
                if rng.random() < .05: col = d3
            c.px(x, y, col)
    return c


def roof_tile(mask, mat, seed=1):
    """One blob-47 roof tile: texture + eave outline (lit N/W, dark S/E)."""
    m = MATS[mat]; pat = roof_pattern(m['kind'], m['ramp'], seed)
    d0, d1, d2, d3, d4 = m['ramp']
    g = np.zeros((3, 3), bool)
    g[0, 0] = mask & 128; g[0, 1] = mask & 1; g[0, 2] = mask & 2
    g[1, 0] = mask & 64; g[1, 1] = True; g[1, 2] = mask & 4
    g[2, 0] = mask & 32; g[2, 1] = mask & 16; g[2, 2] = mask & 8
    big = np.kron(g, np.ones((T, T), bool))
    dist = ndimage.distance_transform_edt(big)
    c = Canvas(T, T)
    for y in range(T):
        for x in range(T):
            Y, X = y + T, x + T
            if not big[Y, X]:
                continue
            d = dist[Y, X]
            if d <= 1.0:
                c.px(x, y, P['ink']); continue
            col = tuple(pat.a[y, x])
            if d <= 2.0:
                lit = (not big[Y - 2, X]) or (not big[Y, X - 2])
                dark = (not big[Y + 2, X]) or (not big[Y, X + 2])
                col = d4 if (lit and not dark) else (d0 if dark and not lit else shade(col, .85))
            c.px(x, y, col)
    return c


def roof_set(mat):
    return [roof_tile(m, mat, seed=3 + i) for i, m in enumerate(BLOB_MASKS)]


# ---------------------------------------------------------------- composition helpers
def _ridge(c, x0, y0, x1, y1, ramp, horiz):
    d0, d1, d2, d3, d4 = ramp
    if horiz:
        cy = (y0 + y1) // 2; xa, xb = x0 + 14, x1 - 14
        if xb - xa < 4: xa, xb = (x0 + x1) // 2 - 4, (x0 + x1) // 2 + 4
        c.rect(xa, cy - 2, xb - xa, 5, P['ink']); c.rect(xa, cy - 1, xb - xa, 3, d3)
        c.hline(xa, cy - 1, xb - xa, d4); c.hline(xa, cy + 1, xb - xa, d1)
        for (px_, py_, qx, qy) in ((xa, cy, x0 + 1, y0 + 1), (xa, cy, x0 + 1, y1 - 2), (xb, cy, x1 - 2, y0 + 1), (xb, cy, x1 - 2, y1 - 2)):
            c.line(px_, py_, qx, qy, d1)
    else:
        cx = (x0 + x1) // 2; ya, yb = y0 + 14, y1 - 14
        if yb - ya < 4: ya, yb = (y0 + y1) // 2 - 4, (y0 + y1) // 2 + 4
        c.rect(cx - 2, ya, 5, yb - ya, P['ink']); c.rect(cx - 1, ya, 3, yb - ya, d3)
        c.vline(cx - 1, ya, yb - ya, d4); c.vline(cx + 1, ya, yb - ya, d1)
        for (px_, py_, qx, qy) in ((cx, ya, x0 + 1, y0 + 1), (cx, ya, x1 - 2, y0 + 1), (cx, yb, x0 + 1, y1 - 2), (cx, yb, x1 - 2, y1 - 2)):
            c.line(px_, py_, qx, qy, d1)


def _shade_rect(c, x0, y0, x1, y1, horiz):
    for y in range(y0 + 2, y1 - 2):
        for x in range(x0 + 2, x1 - 2):
            p = tuple(int(v) for v in c.a[y, x])
            if p[3] == 0 or p[:3] == P['ink'][:3]: continue
            side_lo = (y > (y0 + y1) / 2 + 1) if horiz else (x > (x0 + x1) / 2 + 1)
            side_hi = (y < (y0 + y1) / 2 - 1) if horiz else (x < (x0 + x1) / 2 - 1)
            if side_lo: c.a[y, x] = shade(p, .9)
            elif side_hi: c.a[y, x] = shade(p, 1.07)


def _chimney(c, x, y):
    c.rect(x, y, 7, 8, P['ink']); c.rect(x + 1, y + 1, 5, 6, P['st3']); c.hline(x + 1, y + 1, 5, P['st5'])
    c.rect(x + 2, y + 2, 3, 3, P['ink']); c.px(x + 5, y + 5, P['st2']); c.vline(x + 1, y + 1, 6, P['st4'])


def _dormer(c, x, y, ramp):
    c.rect(x, y, 8, 7, P['ink']); c.rect(x + 1, y + 1, 6, 5, P['par4'])
    c.rect(x + 2, y + 3, 4, 3, rgb('#e8c050')); c.vline(x + 4, y + 3, 3, P['wood1'])
    c.hline(x, y, 8, ramp[3]); c.hline(x + 1, y + 1, 6, ramp[4])


def _facade(c, x, y, w, wall, door=False, fh=FH, windows=True, seed=0):
    W = WALLS[wall]
    c.rect(x, y, w, fh, W['base'])
    c.hline(x, y, w, shade(W['dark'], .75))                    # shadow under eave
    c.hline(x, y + fh - 1, w, P['ink'])
    if wall == 'plaster':
        for xx in range(x, x + w, 8): c.vline(xx, y + 1, fh - 2, W['beam'])
        c.hline(x, y + 1, w, W['dark'])
    elif wall == 'stone':
        for xx in range(x + 3, x + w, 8): c.vline(xx, y + 1, fh - 2, W['dark'])
        c.hline(x, y + 2, w, W['dark'])
    else:
        for xx in range(x, x + w, 4): c.vline(xx, y + 1, fh - 2, W['dark'])
    if windows and not door:
        for xx in (x + 3, x + 10):
            if xx + 3 <= x + w:
                c.rect(xx, y + 2, 3, 2, P['ink']); c.px(xx + 1, y + 2, rgb('#e8c050')); c.px(xx, y + 2, rgb('#e8c050') if seed % 2 else P['ink'])
    if door:
        c.rect(x + 4, y + 1, 8, fh - 1, P['ink']); c.rect(x + 5, y + 2, 6, fh - 2, P['wood3'])
        c.vline(x + 8, y + 2, fh - 2, P['wood1']); c.px(x + 10, y + 4, P['gold3'])
        c.hline(x + 3, y + fh - 1, 10, P['st3'])                 # step


def compose(rects, mat, door_x=None, chimneys=1, dormers=1, seed=1, fh=FH, wall=None, door_w=None):
    """rects: list of (x, y, w, h) in tiles. Returns (Canvas, meta)."""
    cells = {(i, j) for (x, y, w, h) in rects for i in range(x, x + w) for j in range(y, y + h)}
    tw = max(i for i, _ in cells) + 1; th = max(j for _, j in cells) + 1
    m = MATS[mat]; wall = wall or m['wall']
    c = Canvas(tw * T + SH, th * T + fh + SH)
    rng = random.Random(seed)
    sh = Canvas(c.w, c.h)
    for (i, j) in cells: sh.rect(i * T + 3, j * T + 3, T, T + (fh if (i, j + 1) not in cells else 0), (0, 0, 0, 58))
    c.blit(sh, 0, 0)
    bottoms = sorted([(i, j) for (i, j) in cells if (i, j + 1) not in cells])
    if door_x is None: door_x = bottoms[len(bottoms) // 2][0]
    for (i, j) in bottoms:
        _facade(c, i * T, (j + 1) * T, T, wall, door=(i == door_x and (i, j) == [b for b in bottoms if b[0] == i][-1]), fh=fh, seed=i + seed)
    tiles = roof_set(mat)
    for (i, j) in cells:
        mk = 0
        for bit, dx, dy in ((1, 0, -1), (2, 1, -1), (4, 1, 0), (8, 1, 1), (16, 0, 1), (32, -1, 1), (64, -1, 0), (128, -1, -1)):
            if (i + dx, j + dy) in cells: mk |= bit
        c.blit(tiles[BLOB_LOOKUP[mk]], i * T, j * T)
    for (x, y, w, h) in rects:
        horiz = w >= h
        _shade_rect(c, x * T, y * T, (x + w) * T, (y + h) * T, horiz)
        _ridge(c, x * T, y * T, (x + w) * T, (y + h) * T, m['ramp'], horiz)
    # dormers + chimneys
    big = max(rects, key=lambda r: r[2] * r[3])
    bx, by, bw, bh = big
    if dormers and bw >= 3 and bh >= 2 and mat != 'thatch' or (dormers and mat == 'thatch' and bw >= 4):
        for k in range(min(dormers, bw // 2)):
            dx = bx * T + 10 + k * ((bw * T - 28) // max(1, min(dormers, bw // 2)) )
            if bh >= 2: _dormer(c, dx, (by + bh) * T - 14, m['ramp'])
    for k in range(chimneys):
        cx = bx * T + 8 + (k * (bw * T - 24) if chimneys > 1 else rng.randrange(0, max(1, bw * T - 22)))
        _chimney(c, cx, by * T + 5)
    return c, dict(footprint=sorted([list(x) for x in cells]), size_tiles=[tw, th], door_x=door_x, facade_h=fh,
                   entrance=[door_x * T + 8, th * T + fh], material=mat, wall=wall)


# ---------------------------------------------------------------- special roofs
def round_house(mat='thatch', r=24):
    m = MATS[mat]; d0, d1, d2, d3, d4 = m['ramp']
    D = r * 2
    c = Canvas(D + SH, D + FH + SH + 4)
    c.ellipse(r + 3, r + 3 + 4, r, r, (0, 0, 0, 58))
    wc = WALLS['stone' if mat in ('slate', 'green') else 'timber']
    c.ellipse(r, r + 4, r - 1, r - 1, P['ink']); c.ellipse(r, r + 4, r - 2, r - 2, wc['base'])
    c.rect(r - 5, D - 1, 10, 6, P['ink']); c.rect(r - 4, D, 8, 5, P['wood3']); c.vline(r, D, 5, P['wood1'])
    c.circle(r, r, r - .5, P['ink'])
    for y in range(D):
        for x in range(D):
            dx, dy = x + .5 - r, y + .5 - r
            dd = math.hypot(dx, dy)
            if dd > r - 1: continue
            ang = math.atan2(dy, dx)
            ring = int(dd / 4)
            seam = int((ang + math.pi) / (2 * math.pi) * 20 + (ring % 2) * .5)
            col = d2
            if dd % 4 > 3: col = d1
            elif dd % 4 < 1: col = d3
            if abs(((ang + math.pi) / (2 * math.pi) * 20 + (ring % 2) * .5) % 1) < .06: col = d1
            lit = (dx + dy) < -0.3 * r
            if lit: col = shade(col, 1.1)
            elif (dx + dy) > .5 * r: col = shade(col, .88)
            c.px(x, y, col)
    c.circle(r, r, 3.2, P['ink']); c.circle(r, r, 2.4, d4); c.px(r - 1, r - 1, P['white'])
    return c, dict(footprint=[[i, j] for i in range(3) for j in range(3)], size_tiles=[3, 3], entrance=[r, D + 5], material=mat, wall='timber')


def pyramid_roof(size, ramp):
    d0, d1, d2, d3, d4 = ramp
    c = Canvas(size, size)
    for y in range(size):
        for x in range(size):
            dx, dy = x + .5 - size / 2, y + .5 - size / 2
            if abs(dy) <= -abs(dx) + size / 2 + abs(dx) and True:
                if abs(dx) > abs(dy): col = d3 if dx < 0 else d1
                else: col = d4 if dy < 0 else d2
                if (x + y * 2) % 7 == 0: col = shade(col, .92)
                c.px(x, y, col)
    c.line(0, 0, size - 1, size - 1, P['ink']); c.line(size - 1, 0, 0, size - 1, P['ink'])
    c.frame(0, 0, size, size, P['ink'])
    c.rect(size // 2 - 1, size // 2 - 1, 3, 3, P['gold3']); c.px(size // 2 - 1, size // 2 - 1, P['gold4'])
    return c


def chapel(mat='slate', seed=2):
    cv, meta = compose([(1, 0, 2, 4), (0, 1, 4, 2)], mat, door_x=1, chimneys=0, dormers=0, seed=seed, fh=8)
    tw = pyramid_roof(26, MATS[mat]['ramp'])
    cv.blit(tw, 19, 3)
    meta['note'] = 'cross-shaped chapel with a pyramid bell-tower roof'
    meta['footprint'] = meta['footprint']
    return cv, meta


SHAPES = {   # name: (rects, door_x, chimneys, dormers)
    'hut':        ([(0, 0, 2, 2)], None, 1, 0),
    'house_3x2':  ([(0, 0, 3, 2)], None, 1, 1),
    'house_4x2':  ([(0, 0, 4, 2)], None, 1, 2),
    'house_3x3':  ([(0, 0, 3, 3)], None, 1, 1),
    'house_L':    ([(0, 0, 4, 2), (0, 2, 2, 2)], 0, 1, 1),
    'house_T':    ([(0, 0, 5, 2), (2, 2, 2, 2)], 2, 1, 2),
    'house_U':    ([(0, 0, 2, 4), (4, 0, 2, 4), (2, 2, 2, 2)], 2, 2, 0),
    'long_hall':  ([(0, 0, 6, 2)], None, 2, 2),
    'inn':        ([(0, 0, 5, 3)], None, 2, 2),
}


def all_buildings():
    """yield (key, canvas, meta) for every composed building x material."""
    out = []
    for nm, (rects, dx, ch, dm) in SHAPES.items():
        for mi, mat in enumerate(MATS):
            cv, meta = compose(rects, mat, dx, ch, dm, seed=11 + mi)
            meta.update(category='house', shape=nm)
            out.append((f'house/{nm}/{mat}', cv, meta))
    for mat in ('slate', 'red', 'brown'):
        cv, meta = chapel(mat); meta.update(category='civic', shape='chapel'); out.append((f'civic/chapel/{mat}', cv, meta))
    for mat in ('thatch', 'slate', 'red', 'brown', 'green', 'blue'):
        cv, meta = round_house(mat); meta.update(category='house', shape='round'); out.append((f'house/round/{mat}', cv, meta))
    return out


# ================================================================== goods (small props)
def _o(c): return c.outline(P['ink'])


def sack(col=None):
    col = col or P['sd3']; c = Canvas(12, 12)
    c.ellipse(6, 7, 4.6, 4.2, col); c.ellipse(6, 3.5, 2, 1.8, shade(col, .9)); c.px(6, 5, P['gold1']); c.hline(4, 5, 5, P['gold1'])
    c.px(4, 6, shade(col, 1.15)); c.px(4, 7, shade(col, 1.15)); c.hline(4, 10, 5, shade(col, .8))
    return _o(c)


def crate_box(content=None):
    c = Canvas(14, 14)
    c.rect(0, 0, 14, 14, P['wood3']); c.hline(0, 0, 14, P['wood5']); c.hline(0, 13, 14, P['wood1']); c.vline(0, 0, 14, P['wood4']); c.vline(13, 0, 14, P['wood1'])
    c.rect(2, 2, 10, 10, P['wood1'])
    if content == 'apple':
        for (x, y) in ((3, 3), (7, 3), (5, 7), (9, 7), (3, 9)): c.circle(x + 1, y + 1, 1.6, P['rd3']); c.px(x, y, P['rd5'])
    elif content == 'arrow':
        for x in range(3, 12, 2): c.vline(x, 1, 11, P['wood4']); c.px(x, 1, P['par4'])
    else:
        c.rect(2, 2, 10, 10, P['wood2']); c.line(2, 2, 11, 11, P['wood1'])
    return _o(c)


def hay_bale():
    c = Canvas(14, 10); c.rect(0, 0, 14, 10, P['sd2']); c.hline(0, 0, 14, P['sd4'])
    for x in range(1, 14, 2): c.vline(x, 1, 8, P['gold1'] if x % 4 == 1 else P['sd3'])
    c.vline(4, 0, 10, P['wood2']); c.vline(10, 0, 10, P['wood2']); c.hline(0, 9, 14, P['gold1'])
    return _o(c)


def wheat_sheaf():
    c = Canvas(10, 14)
    for i, x in enumerate(range(1, 9)):
        c.line(5, 13, x, 2 + (i % 2), P['gold3']); c.px(x, 1 + (i % 2), P['gold4'])
    c.hline(2, 9, 6, P['wood3']); c.hline(2, 10, 6, P['wood1'])
    return _o(c)


def bread_basket():
    c = Canvas(12, 10); c.ellipse(6, 6, 5.6, 3.6, P['wood4']); c.ellipse(6, 4, 4.6, 2.4, P['br4'])
    for x in (3, 6, 9): c.ellipse(x, 4, 1.7, 1.2, P['sd3'])
    c.hline(1, 8, 10, P['wood1'])
    return _o(c)


def shield_stack():
    c = Canvas(14, 14)
    for k, (x, y, col) in enumerate(((7, 9, P['bl2']), (7, 7, P['rd3']), (7, 5, P['bl3']))):
        c.circle(x, y, 5, P['fe3']); c.circle(x, y, 4, col); c.circle(x, y, 1.4, P['fe5'])
    return _o(c)


def helmet_pile():
    c = Canvas(14, 12)
    for (x, y) in ((4, 8), (9, 8), (6, 4)):
        c.ellipse(x, y, 3.6, 3, P['fe3']); c.hline(x - 3, y, 6, P['fe1']); c.px(x - 1, y - 2, P['fe6']); c.vline(x, y - 3, 4, P['fe4'])
    return _o(c)


def armor_stand():
    c = Canvas(12, 14)
    c.rect(5, 10, 2, 4, P['wood2']); c.hline(2, 13, 8, P['wood2'])
    c.ellipse(6, 7, 4.4, 3.6, P['fe3']); c.hline(3, 6, 6, P['fe5']); c.hline(3, 9, 6, P['fe1']); c.circle(6, 3, 2.4, P['fe4']); c.px(5, 2, P['fe6'])
    c.px(6, 7, P['bl3']); c.vline(6, 5, 4, P['bl3'])
    return _o(c)


def arrow_bundle():
    c = Canvas(8, 14)
    for x in range(1, 7):
        c.vline(x, 1, 12, P['wood4'] if x % 2 else P['wood3']); c.px(x, 0, P['par4'] if x % 2 else P['red_roof4']); c.px(x, 12, P['fe5'])
    c.hline(0, 6, 8, P['wood1']); c.hline(0, 7, 8, P['br2'])
    return _o(c)


def bow_rack():
    c = Canvas(16, 12); c.rect(0, 9, 16, 3, P['wood2']); c.hline(0, 9, 16, P['wood4'])
    for x in (2, 6, 10, 13):
        for y, ch in ((1, 'a'), (3, 'b'), (5, 'a'), (7, 'b')):
            c.px(x + (1 if ch == 'b' else 0), y, P['wood4'])
        c.vline(x, 1, 8, P['wood3'])
    c.hline(0, 4, 16, P['par3'])
    return _o(c)


def sword_rack():
    c = Canvas(16, 12); c.rect(0, 1, 16, 2, P['wood2']); c.rect(0, 9, 16, 2, P['wood2'])
    for x in (2, 5, 8, 11, 14):
        c.vline(x, 2, 8, P['fe5']); c.vline(x + 1 if x < 15 else x, 3, 6, P['fe3']); c.px(x, 9, P['gold3'])
    return _o(c)


def spear_rack():
    c = Canvas(16, 12); c.rect(0, 8, 16, 3, P['wood2']); c.hline(0, 8, 16, P['wood4'])
    for x in (2, 5, 8, 11, 14):
        c.vline(x, 2, 8, P['wood3']); c.px(x, 1, P['fe5']); c.px(x, 2, P['fe4'])
    return _o(c)


def anvil():
    c = Canvas(12, 10); c.rect(3, 6, 6, 3, P['fe2']); c.rect(1, 2, 10, 4, P['fe3']); c.hline(1, 2, 10, P['fe5']); c.px(0, 3, P['fe3']); c.px(11, 3, P['fe3'])
    return _o(c)


GOODS = dict(sack=sack, crate_apples=lambda: crate_box('apple'), crate_arrows=lambda: crate_box('arrow'), crate=lambda: crate_box(),
             hay_bale=hay_bale, wheat_sheaf=wheat_sheaf, bread_basket=bread_basket, shield_stack=shield_stack,
             helmet_pile=helmet_pile, armor_stand=armor_stand, arrow_bundle=arrow_bundle, bow_rack=bow_rack,
             sword_rack=sword_rack, spear_rack=spear_rack, anvil=anvil)


# ================================================================== street props
def street_lamp(frame=0):
    c = Canvas(10, 16)
    c.rect(4, 6, 2, 9, P['fe1']); c.rect(3, 13, 4, 2, P['fe2'])
    c.rect(2, 1, 6, 6, P['fe1']); c.rect(3, 2, 4, 4, [P['fire3'], P['fire4']][frame % 2]); c.px(4, 3, P['fire5'])
    c.hline(1, 0, 8, P['fe2'])
    for y in range(16):
        for x in range(10):
            d = math.hypot(x - 5, y - 4)
            if 4 < d < 8 and (x + y) % 2 == 0: c.px(x, y, (255, 200, 90, 40))
    return c.outline(P['ink'])


def bench():
    c = Canvas(16, 9); c.rect(0, 1, 16, 5, P['wood3']); c.hline(0, 1, 16, P['wood5']); c.hline(0, 5, 16, P['wood1'])
    c.rect(1, 6, 2, 3, P['wood1']); c.rect(13, 6, 2, 3, P['wood1']); c.vline(8, 1, 5, P['wood1'])
    return _o(c)


def market_stall(col='red'):
    pal = {'red': (P['rd3'], P['par4']), 'blue': (P['bl3'], P['par4']), 'green': (rgb('#38a04a'), P['par4']), 'yellow': (P['gold3'], P['par4'])}[col]
    c = Canvas(28, 22)
    c.rect(1, 12, 26, 9, P['wood2']); c.hline(1, 12, 26, P['wood4'])
    for i, x in enumerate(range(2, 26, 3)): c.rect(x, 14, 2, 3, [P['rd3'], P['gold3'], P['gr3'], P['sd3']][i % 4])        # wares
    for y in range(0, 12):
        for x in range(0, 28):
            c.px(x, y, pal[0] if (x // 4) % 2 == 0 else pal[1])
    c.hline(0, 0, 28, shade(pal[0], 1.15)); c.hline(0, 11, 28, shade(pal[0], .7))
    for x in range(0, 28, 4): c.px(x + 1, 12, shade(pal[0], .8))
    return _o(c)


def fountain(frame=0):
    c = Canvas(48, 48)
    c.ellipse(26, 26, 22, 21, (0, 0, 0, 55))
    c.circle(24, 24, 22, P['ink']); c.circle(24, 24, 21, P['st4']); c.circle(24, 24, 18, P['st2'])
    for a in range(0, 360, 10):
        c.px(int(24 + math.cos(math.radians(a)) * 20), int(24 + math.sin(math.radians(a)) * 20), P['st5'] if a % 20 else P['st3'])
    c.circle(24, 24, 16, P['wa2'])
    rng = random.Random(3)
    for k in range(10):
        a = rng.random() * 6.28; r = rng.random() * 13
        x, y = int(24 + math.cos(a) * r + ((frame * 2 + k) % 4) - 2), int(24 + math.sin(a) * r)
        c.hline(x, y, 3, P['wa4'])
    c.circle(24, 24, 5, P['ink']); c.circle(24, 24, 4, P['st4']); c.circle(24, 24, 2, P['wa4'])
    for k in range(6):
        a = k / 6 * 6.28 + frame * .5
        c.circle(24 + math.cos(a) * 8, 24 + math.sin(a) * 8, 1.1, P['wa5'])
    return c


def flower_box():
    c = Canvas(12, 8); c.rect(0, 4, 12, 4, P['wood3']); c.hline(0, 4, 12, P['wood5'])
    for x, col in ((1, P['rd3']), (4, P['gold3']), (7, P['white']), (10, P['rd4'])):
        c.px(x, 3, col); c.px(x, 2, shade(col, 1.15)); c.px(x + (1 if x < 10 else -1), 3, P['gr2'])
    return _o(c)


def chimney_smoke(frame):
    c = Canvas(12, 16); al = [150, 125, 95, 60][frame]
    c.circle(6, 13 - frame * 3, 2 + frame * .6, (210, 206, 200, al)); c.circle(4 + frame * .6, 9 - frame * 3 % 9, 1.6 + frame * .4, (225, 222, 216, al - 20 if al > 40 else 20))
    return c


def hanging_sign(kind):
    c = Canvas(14, 12); c.hline(0, 0, 14, P['fe2']); c.vline(2, 0, 3, P['fe2']); c.vline(11, 0, 3, P['fe2'])
    c.rect(1, 3, 12, 8, P['wood3']); c.hline(1, 3, 12, P['wood5']); c.hline(1, 10, 12, P['wood1'])
    if kind == 'tavern': c.rect(5, 5, 4, 4, P['gold3']); c.px(5, 5, P['gold4'])
    if kind == 'smith': c.rect(4, 7, 6, 2, P['fe3']); c.rect(5, 5, 4, 2, P['fe4'])
    if kind == 'bakery': c.ellipse(7, 7, 3.5, 2.2, P['sd3'])
    return _o(c)


# ================================================================== warehouses
EMBLEMS = {}


def _emblem(kind):
    c = Canvas(14, 14)
    c.circle(7, 7, 6.6, P['ink']); c.circle(7, 7, 5.8, shade(P['wood1'], .9))
    if kind == 'food':
        for x in (4, 7, 10): c.line(7, 11, x, 3, P['gold3']); c.px(x, 2, P['gold4'])
        c.hline(4, 9, 7, P['gold2'])
    elif kind == 'equipment':
        c.circle(7, 7, 3.6, P['fe3']); c.circle(7, 7, 2.4, P['bl3']); c.px(7, 7, P['fe5']); c.hline(4, 4, 7, P['fe5'])
    elif kind == 'arrows':
        for x in (4, 7, 10): c.vline(x, 3, 8, P['wood5']); c.px(x, 2, P['fe5']); c.px(x, 11, P['red_roof4'])
        c.hline(3, 7, 9, P['par3'])
    elif kind == 'swords':
        c.line(3, 3, 11, 11, P['fe5']); c.line(11, 3, 3, 11, P['fe5']); c.line(4, 9, 6, 11, P['gold3']); c.line(10, 9, 8, 11, P['gold3'])
    return c


WAREHOUSES = {   # kind: (roof material, wall, item list)
    'food':      ('thatch', 'timber', ['sack', 'crate_apples', 'hay_bale', 'bread_basket', 'wheat_sheaf', 'sack']),
    'equipment': ('slate',  'stone',  ['shield_stack', 'helmet_pile', 'armor_stand', 'crate', 'shield_stack', 'helmet_pile']),
    'arrows':    ('brown',  'timber', ['arrow_bundle', 'crate_arrows', 'bow_rack', 'arrow_bundle', 'crate_arrows', 'arrow_bundle']),
    'swords':    ('blue',   'stone',  ['sword_rack', 'spear_rack', 'crate', 'anvil', 'sword_rack', 'spear_rack']),
}
YARD_H = 32


def warehouse(kind, state=2):
    """5x3-tile roof + facade with big barn doors + 2-tile loading yard. state 0 empty, 1 half, 2 full."""
    mat, wall, items = WAREHOUSES[kind]
    roof, meta = compose([(0, 0, 5, 3)], mat, door_x=-1, chimneys=0, dormers=0, seed=21, fh=8, wall=wall)
    # barn doors across the middle facade cell
    fy = 3 * T
    W_ = WALLS[wall]
    dx = 2 * T - 4
    roof.rect(dx - 1, fy + 1, 26, 7, P['ink']); roof.rect(dx, fy + 2, 24, 6, P['wood3'])
    for x in range(dx, dx + 24):
        if (x - dx) % 4 == 0: roof.vline(x, fy + 2, 6, P['wood4'])
    roof.vline(dx + 12, fy + 2, 6, P['ink']); roof.hline(dx, fy + 4, 24, P['fe1'] if kind in ('equipment', 'swords') else P['wood1'])
    # roof emblem + ridge cap
    roof.blit(_emblem(kind), 5 * T // 2 - 7, 3 * T // 2 - 7)
    H = roof.h + YARD_H
    c = Canvas(roof.w, H)
    # yard floor
    rng = random.Random(5)
    for y in range(roof.h - SH, H):
        for x in range(0, roof.w - SH):
            col = [P['dt2'], P['dt3'], P['dt3'], P['dt4']][rng.randrange(4)]
            c.px(x, y, col)
    c.rect(0, H - 2, roof.w - SH, 2, P['st2']); c.hline(0, H - 3, roof.w - SH, P['st4'])
    c.blit(roof, 0, 0)
    n_items = [2, 6, 12][state]
    slots = []
    for r in range(2):
        for i in range(6):
            slots.append([8 + i * 13, roof.h - SH + 6 + r * 13])
    order = [0, 7, 2, 9, 4, 11, 1, 6, 3, 8, 5, 10]
    for k in range(n_items):
        sx, sy = slots[order[k]]
        g = GOODS[items[(k * 5 + k // 3) % len(items)]]()
        c.blit(g, sx - g.w // 2 + 2, sy - g.h // 2 + 3)
    meta.update(category='warehouse', resource=kind, state=state, yard=[0, roof.h - SH, roof.w - SH, YARD_H], stock_slots=slots,
                door_x=2, entrance=[roof.w // 2 - 2, roof.h - SH], size=[c.w, c.h],
                capacity={'empty': 0, 'half': 50, 'full': 100}[['empty', 'half', 'full'][state]] if False else None)
    return c, meta
