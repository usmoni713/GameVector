"""Large fortifications.  Two levels:
  std  - wall cell 32x32, walkway 24px  = 2 units abreast (unit footprint 12px)
  exp  - wall cell 48x48, walkway 40px  = 3 units abreast. Drawn centred on the same 32px logic cell
         (overhangs 8px each side), so an upgrade is an in-place sprite swap.
Every frame carries `slots` = standing points (sprite px) for units, so logic never guesses."""
import math
from .core import *

N, E, S_, W = 1, 2, 4, 8          # connection bits (neighbour wall present)
FOOT = 12                          # unit footprint (px)
PAR = 4                            # parapet thickness (px) - units may not stand inside it
CELL = {'std': 32, 'exp': 48}
OVER = {'std': 0, 'exp': 8}

MAT = {
    'stone': dict(base=[P['st3'], P['st4'], P['st4'], P['st5']], joint=P['st2'], band=P['st1'], band_hi=P['st2'],
                  m_top=P['st6'], m_body=P['st4'], m_side=P['st2'], m_bot=P['st1'], post=P['st4'], post_hi=P['st6'], post_sh=P['st2']),
    'wood': dict(base=[P['wood2'], P['wood3'], P['wood3'], P['wood4']], joint=P['wood1'], band=P['wood0'], band_hi=P['wood1'],
                 m_top=P['wood5'], m_body=P['wood4'], m_side=P['wood3'], m_bot=P['wood1'], post=P['wood4'], post_hi=P['wood5'], post_sh=P['wood2']),
}


# ------------------------------------------------------------------ cells
MAT['log'] = dict(base=[P['wood2'], P['wood3'], P['wood3'], P['wood4']], joint=P['wood1'], band=P['wood0'], band_hi=P['wood1'],
                  m_top=P['wood5'], m_body=P['wood4'], m_side=P['wood3'], m_bot=P['wood1'], post=P['wood4'], post_hi=P['wood5'], post_sh=P['wood2'], log=True)


def _walkway(size, m, mat, seed):
    c = Canvas(size, size); rng = random.Random(seed)
    for y in range(size):
        for x in range(size):
            c.px(x, y, m['base'][1] if rng.random() > .3 else rng.choice(m['base']))
    if mat == 'log':                           # horizontal round logs, ends visible
        for y0 in range(0, size, 5):
            c.hline(0, y0, size, m['band']); c.hline(0, y0 + 1, size, P['wood5']); c.hline(0, y0 + 2, size, P['wood4']); c.hline(0, y0 + 3, size, P['wood3']); c.hline(0, y0 + 4, size, P['wood2'])
            for x0 in range((y0 // 5 % 3) * 5 + 2, size, 15): c.vline(x0, y0 + 1, 4, m['band'])
    elif mat == 'stone':                       # big flagstones 16x8 in running bond
        for row, y0 in enumerate(range(0, size, 8)):
            c.hline(0, y0, size, m['joint'])
            off = 0 if row % 2 == 0 else 8
            for x0 in range(off, size + 16, 16):
                if 0 <= x0 < size: c.vline(x0, y0, 8, m['joint'])
            for x0 in range(off + 1, size, 16):          # soft highlight on block tops
                for xx in range(x0, min(size, x0 + 14)):
                    if rng.random() > .55: c.px(xx, y0 + 1, m['base'][3])
        for _ in range(size * size // 90):               # chips / moss
            c.px(rng.randrange(size), rng.randrange(size), P['gr1'] if rng.random() < .15 else shade(m['base'][0], .85))
    else:                                                # planks along x with nails
        for y0 in range(0, size, 6):
            c.hline(0, y0, size, m['band']); c.hline(0, y0 + 1, size, m['base'][3])
            for x0 in range((y0 // 6 % 3) * 7 + 3, size, 21):
                c.vline(x0, y0 + 2, 4, m['joint'])
            for x0 in range(2, size, 12): c.px(x0, y0 + 3, P['fe2'])
    return c


def _north(size, m, level):
    """Parapet + merlons along the north edge (transparent elsewhere). Period 16 -> seamless."""
    c = Canvas(size, size)
    if m.get('log'):                                               # pointed log tops instead of merlons
        c.rect(0, 0, size, PAR, m['band']); c.hline(0, PAR, size, shade(m['base'][0], .75))
        for x0 in range(4, size, 8):
            c.circle(x0, 2.2, 3.5, P['ink']); c.disc_shaded(x0, 2.2, 2.8, [P['wood2'], P['wood3'], P['wood4'], P['wood5']], light=(-.6, -.7)); c.px(x0 - 1, 1, P['wood5'])
        return c
    c.rect(0, 0, size, PAR, m['band'])
    c.hline(0, PAR, size, shade(m['base'][0], .75))                # shadow on the walkway
    c.hline(0, PAR - 1, size, m['band_hi'])
    for x0 in range(4, size, 16):                                  # merlons 9 wide, 5 tall
        c.rect(x0, 0, 9, PAR + 1, m['m_body'])
        c.hline(x0, 0, 9, m['m_top']); c.hline(x0, 1, 9, shade(m['m_top'], .93))
        c.vline(x0 + 8, 1, PAR, m['m_side']); c.vline(x0, 1, PAR, shade(m['m_body'], 1.08)); c.hline(x0, PAR, 9, m['m_bot'])
        c.hline(x0 + 1, PAR + 1, 9, (0, 0, 0, 70))
        if level == 'exp': c.px(x0 + 4, 2, m['m_side'])
    if level == 'exp':                                             # corbels under the parapet
        for x0 in range(0, size, 8): c.px(x0 + 2, PAR, m['m_bot'])
    return c


def _post(m):
    c = Canvas(8, 8)
    c.rect(0, 0, 8, 8, m['post']); c.hline(0, 0, 8, m['post_hi']); c.vline(0, 0, 8, m['post_hi'])
    c.hline(0, 7, 8, m['m_bot']); c.vline(7, 0, 8, m['post_sh'])
    c.rect(2, 2, 4, 4, shade(m['post'], 1.08)); c.px(3, 3, m['post_hi'])
    return c


def slots_for(mask, level):
    """Standing points (sprite px). Grid of lane centres on BOTH axes, so any wall orientation works:
    std = 2x2 per cell (2 abreast), exp = 3x3 per cell (3 abreast). Points inside parapets are dropped."""
    S = CELL[level]; o = OVER[level]; size = S + 2 * o
    lanes = [10, 22] if level == 'std' else [11, 24, 37]
    out = []
    h = FOOT // 2
    for x in lanes:
        for y in lanes:
            x_ok = (mask & W or x - h >= PAR) and (mask & E or x + h <= size - PAR)
            y_ok = (mask & N or y - h >= PAR) and (mask & S_ or y + h <= size - PAR)
            if x_ok and y_ok: out.append([x, y])
    return out


def wall_cell(mask, level='std', mat='stone', seed=1):
    S = CELL[level]; m = MAT[mat]
    c = _walkway(S, m, mat, seed + mask)
    layer = _north(S, m, level)
    for bit, k in ((N, 0), (E, 3), (S_, 2), (W, 1)):
        if not (mask & bit):
            c.blit(layer.rot(k) if k else layer, 0, 0)
    post = _post(m)
    outer = {b: not (mask & b) for b in (N, E, S_, W)}
    if outer[N] and outer[W]: c.blit(post, 0, 0)
    if outer[N] and outer[E]: c.blit(post, S - 8, 0)
    if outer[S_] and outer[W]: c.blit(post, 0, S - 8)
    if outer[S_] and outer[E]: c.blit(post, S - 8, S - 8)
    return c


# ------------------------------------------------------------------ towers
def tower_round(level='std'):
    D = 64 if level == 'std' else 80
    R = D // 2
    c = Canvas(D, D)
    c.ellipse(R + 2, R + 3, R - .5, R - .5, (0, 0, 0, 60))
    c.circle(R, R, R - 0.4, P['ink'])
    c.disc_shaded(R, R, R - 1.4, [P['st1'], P['st2'], P['st3'], P['st4']], light=(-.4, -.5))
    rng = random.Random(5)
    rim = 6
    nm = int(2 * math.pi * (R - 3) / 11)
    for i in range(nm):                                              # merlon ring
        a = i / nm * 2 * math.pi
        cx, cy = R + math.cos(a) * (R - 3.2), R + math.sin(a) * (R - 3.2)
        c.rect(int(cx - 3), int(cy - 3), 6, 6, P['ink'])
        c.rect(int(cx - 3), int(cy - 3), 5, 5, P['st4'])
        c.hline(int(cx - 3), int(cy - 3), 5, P['st6']); c.vline(int(cx - 3), int(cy - 3), 5, P['st5'])
        c.hline(int(cx - 3), int(cy + 1), 5, P['st3'])
    rf = R - rim - 1
    c.circle(R, R, rf + 1, P['st1'])
    for y in range(D):                                               # flagstone floor
        for x in range(D):
            if (x + .5 - R) ** 2 + (y + .5 - R) ** 2 <= rf * rf:
                row = y // 8; xx = (x + (8 if row % 2 else 0)) % 16
                col = P['st4'] if rng.random() > .25 else P['st3']
                if y % 8 == 0 or xx == 0: col = P['st2']
                elif y % 8 == 1 and rng.random() > .5: col = P['st5']
                c.px(x, y, col)
    for a in range(0, 360, 6):                                       # inner shadow ring under parapet
        for r in (rf - 1,):
            c.px(int(R + math.cos(math.radians(a)) * r), int(R + math.sin(math.radians(a)) * r), P['st2'])
    c.circle(R, R, 6, P['ink']); c.circle(R, R, 5, P['wood3'])       # trapdoor
    c.circle(R, R, 3.6, P['wood2']); c.hline(R - 4, R, 8, P['wood1']); c.vline(R, R - 4, 8, P['wood1']); c.px(R - 2, R - 2, P['wood5'])
    c.circle(R, R, 1, P['fe3'])
    # slots
    slots = []
    r1 = rf - 7; n1 = int(2 * math.pi * r1 / (FOOT + .5))
    for i in range(n1):
        a = i / n1 * 2 * math.pi
        slots.append([round(R + math.cos(a) * r1, 1), round(R + math.sin(a) * r1, 1)])
    if level == 'exp':
        r2 = r1 - 12; n2 = int(2 * math.pi * r2 / (FOOT + .5))
        for i in range(n2):
            a = (i + .5) / n2 * 2 * math.pi
            slots.append([round(R + math.cos(a) * r2, 1), round(R + math.sin(a) * r2, 1)])
        slots += [[R - 6, R], [R + 6, R]] if False else []
    else:
        r2 = 11
        for i in range(4):
            a = (i + .5) / 4 * 2 * math.pi
            slots.append([round(R + math.cos(a) * r2, 1), round(R + math.sin(a) * r2, 1)])
    return c, slots


def tower_square(level='std'):
    D = 64 if level == 'std' else 80
    c = Canvas(D, D); rng = random.Random(9)
    c.rect(2, 3, D - 1, D - 1, (0, 0, 0, 60))
    c.rect(0, 0, D, D, P['ink']); c.rect(1, 1, D - 2, D - 2, P['wood2'])
    for i in range(1, D - 1, 6): c.hline(1, i, D - 2, P['wood3']); c.hline(1, i + 1, D - 2, P['wood1'])
    rim = 6
    c.rect(rim, rim, D - 2 * rim, D - 2 * rim, P['ink'])
    for y in range(rim + 1, D - rim - 1, 6):                          # platform planks
        c.rect(rim + 1, y, D - 2 * rim - 2, 5, P['wood4']); c.hline(rim + 1, y, D - 2 * rim - 2, P['wood5']); c.hline(rim + 1, y + 5, D - 2 * rim - 2, P['wood1'])
        for x in range(rim + 5 + (y // 6 % 3) * 7, D - rim - 2, 21): c.vline(x, y, 5, P['wood1'])
    for x in range(2, D - 8, 12):                                      # railing posts on all 4 sides
        for (px_, py_) in ((x, 1), (x, D - 7), (1, x), (D - 7, x)):
            c.rect(px_, py_, 5, 5, P['ink']); c.rect(px_ + 1, py_ + 1, 3, 3, P['wood4']); c.px(px_ + 1, py_ + 1, P['wood5'])
    for (x, y) in ((0, 0), (D - 10, 0), (0, D - 10), (D - 10, D - 10)):
        c.rect(x, y, 10, 10, P['ink']); c.rect(x + 1, y + 1, 8, 8, P['wood3']); c.hline(x + 1, y + 1, 8, P['wood5']); c.px(x + 4, y + 4, P['wood1'])
    c.circle(D // 2, D // 2, 4.5, P['ink']); c.circle(D // 2, D // 2, 3.6, P['wood3']); c.px(D // 2 - 1, D // 2 - 1, P['wood5'])
    slots = []
    n = 4 if level == 'std' else 5
    step = (D - 2 * rim - 8) / (n - 1)
    for i in range(n):
        for j in range(n):
            x, y = rim + 4 + i * step, rim + 4 + j * step
            if abs(x - D / 2) < 6 and abs(y - D / 2) < 6: continue
            slots.append([round(x, 1), round(y, 1)])
    return c, slots


# ------------------------------------------------------------------ gates
def gate(kind, is_open, level='std', mat='stone'):
    S = CELL[level]; W_ = 64
    base = Canvas(W_, S)
    for k in range(2): base.blit(wall_cell(E | W, level, mat, k), k * 32, 0)
    c = base
    x0, x1 = 14, 50
    y0, y1 = (6, S - 6) if level == 'std' else (8, S - 8)
    if is_open:
        c.rect(x0 - 1, y0 - 1, x1 - x0 + 2, y1 - y0 + 2, P['ink'])
        c.rect(x0, y0, x1 - x0, y1 - y0, (30, 26, 22, 255))
        for k in range(y0 + 2, y1 - 1, 5): c.hline(x0 + 2, k, x1 - x0 - 4, (40, 34, 28, 255))
        for dx in (0, x1 - x0 - 5):
            c.rect(x0 + dx - 1, y0 - 2, 7, y1 - y0 + 4, P['ink']); c.rect(x0 + dx, y0 - 1, 5, y1 - y0 + 2, P['wood3'])
            c.vline(x0 + dx, y0 - 1, y1 - y0 + 2, P['wood5']); c.vline(x0 + dx + 4, y0 - 1, y1 - y0 + 2, P['wood1'])
            for yy in range(y0 + 2, y1 - 2, 6): c.hline(x0 + dx, yy, 5, P['fe2'])
    else:
        c.rect(x0 - 2, y0 - 2, x1 - x0 + 4, y1 - y0 + 4, P['ink'])
        c.rect(x0 - 1, y0 - 1, x1 - x0 + 2, y1 - y0 + 2, P['st3']) if mat == 'stone' else c.rect(x0 - 1, y0 - 1, x1 - x0 + 2, y1 - y0 + 2, P['wood1'])
        for x in range(x0, x1):
            col = P['wood3'] if ((x - x0) // 4) % 2 == 0 else P['wood2']
            c.vline(x, y0, y1 - y0, col)
            if (x - x0) % 4 == 0: c.vline(x, y0, y1 - y0, P['wood4'])
        c.vline((x0 + x1) // 2, y0, y1 - y0, P['ink']); c.vline((x0 + x1) // 2 + 1, y0, y1 - y0, P['wood1'])
        c.hline(x0, y0, x1 - x0, P['wood1']); c.hline(x0, y1 - 1, x1 - x0, P['wood1'])
        if kind == 'reinforced':
            for yy in (y0 + 4, y1 - 6, (y0 + y1) // 2):
                c.hline(x0, yy, x1 - x0, P['fe1']); c.hline(x0, yy - 1, x1 - x0, P['fe3']); c.hline(x0, yy + 1, x1 - x0, P['fe1'])
                for x in range(x0 + 3, x1 - 1, 5): c.px(x, yy, P['fe5'])
        else:
            for yy in (y0 + 4, y1 - 5): c.hline(x0, yy, x1 - x0, P['wood1'])
        c.rect(30, (y0 + y1) // 2 - 2, 2, 5, P['gold2']); c.rect(33, (y0 + y1) // 2 - 2, 2, 5, P['gold2']); c.px(30, (y0 + y1) // 2 - 2, P['gold4'])
    return c
