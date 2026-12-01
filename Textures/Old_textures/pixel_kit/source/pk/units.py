"""Top-down unit sprites. Each unit is drawn facing SOUTH and rotated for other directions.
Frames: idle, walk0..3, attack0..2, dead  (9).  Team colours via palette swap (blue base)."""
import math
from .core import *

INF = 24     # infantry cell
CAV = 32     # cavalry / large cell
FRAMES = ['idle', 'walk0', 'walk1', 'walk2', 'walk3', 'attack0', 'attack1', 'attack2', 'dead']
DIRS = ['s', 'w', 'n', 'e']          # rotation k = 0,3,2,1  (ccw quarter turns)
DIR_ROT = {'s': 0, 'e': 1, 'n': 2, 'w': 3}

TEAM = [P['bl1'], P['bl2'], P['bl3'], P['bl4']]       # base team ramp used while drawing
SKIN = [P['sk1'], P['sk2'], P['sk3']]
STEEL = [P['fe1'], P['fe2'], P['fe3'], P['fe4'], P['fe5']]
LEATH = [P['br1'], P['br2'], P['br3'], P['br4']]


def pose(frame):
    """-> dict with walk phase, attack phase, bob."""
    d = dict(w=None, a=None, dead=False, bob=0)
    if frame.startswith('walk'):
        d['w'] = int(frame[-1]); d['bob'] = [0, -1, 0, -1][d['w']]
    elif frame.startswith('attack'):
        d['a'] = int(frame[-1])
    elif frame == 'dead':
        d['dead'] = True
    return d


def foot_off(po):
    if po['w'] is None: return 0, 0
    return [(1, -1), (0, 0), (-1, 1), (0, 0)][po['w']]


def shadow(c, cx, cy, rx, ry):
    c.ellipse(cx, cy, rx, ry, (0, 0, 0, 55))


def toon_head(c, cx, cy, r, ramp, face=True, face_col=None):
    c.circle(cx, cy, r, P['ink'])
    c.disc_shaded(cx, cy, r - .9, ramp, light=(-.55, -.65))
    if face:
        fc = face_col or P['sk3']
        c.hline(int(cx) - 1, int(cy + r - 2), 3, fc)
        c.px(int(cx), int(cy + r - 1), P['sk2'])


def body(c, cx, cy, rx, ry, ramp, belt=True):
    c.ellipse(cx, cy, rx + 1, ry + 1, P['ink'])
    c.disc_shaded(cx, cy, 1, ramp)       # no-op seed
    for y in range(int(cy - ry - 1), int(cy + ry + 2)):
        for x in range(int(cx - rx - 1), int(cx + rx + 2)):
            d = ((x + .5 - cx) / rx) ** 2 + ((y + .5 - cy) / ry) ** 2
            if d <= 1:
                dx, dy = (x + .5 - cx) / rx, (y + .5 - cy) / ry
                t = 0.62 - 0.35 * (dx * .5 + dy * .8)
                c.px(x, y, ramp[max(0, min(len(ramp) - 1, int(t * len(ramp))))])
    if belt:
        c.hline(int(cx - rx + 1), int(cy + ry - 1.5), int(rx * 2 - 2), P['br1'])
        c.px(int(cx), int(cy + ry - 1.5), P['gold3'])


def hand(c, x, y):
    c.circle(x, y, 1.6, P['ink'])
    c.px(x, y, P['sk3']); c.px(x - 1, y, P['sk2']); c.px(x, y - 1, P['sk3'])


def boots(c, po, cx=12, y=19):
    lf, rf = foot_off(po)
    for dx, off in ((-3, lf), (3, rf)):
        c.rect(cx + dx - 1, y + off - 1, 3, 4, P['ink'])
        c.rect(cx + dx - 1, y + off - 1, 2, 3, P['br2'])
        c.px(cx + dx - 1, y + off - 1, P['br4'])


def round_shield(c, cx, cy, r, ramp, boss=True, rim=P['fe3']):
    c.circle(cx, cy, r + .8, P['ink'])
    c.circle(cx, cy, r, rim)
    c.disc_shaded(cx, cy, r - 1.2, ramp, light=(-.5, -.6))
    if boss:
        c.circle(cx, cy, 1.5, P['fe4']); c.px(cx - 1, cy - 1, P['fe6'])


def polar(x, y, ang, ln):
    a = math.radians(ang)
    return int(round(x + math.cos(a) * ln)), int(round(y + math.sin(a) * ln))


def dead_pose(c, ramp, helm, weapon=True):
    """Fallen soldier, lying sideways (drawn S-facing)."""
    c.clear = None
    c.ellipse(12, 14, 9, 4.5, (0, 0, 0, 50))
    c.ellipse(12, 13, 8, 3.6, P['ink'])
    body(c, 12, 13, 6.8, 3.0, [shade(x, .75) for x in ramp], belt=False)
    toon_head(c, 5.5, 12.5, 3.2, [shade(x, .8) for x in helm], face=False)
    if weapon:
        c.line(8, 18, 21, 17, P['wood2']); c.line(8, 19, 21, 18, P['wood1'])
    c.outline(P['ink'])


# ============================================================== infantry
def militia(frame):
    po = pose(frame); c = Canvas(INF, INF)
    if po['dead']:
        dead_pose(c, TEAM, [P['cl1'], P['cl2'], P['cl3'], P['cl3']]); return c
    b = po['bob']
    shadow(c, 12, 16, 8, 5); boots(c, po)
    body(c, 12, 13 + b, 6, 4.6, TEAM)
    hand(c, 5, 13 + b); hand(c, 19, 13 + b)
    toon_head(c, 12, 10 + b, 3.6, [P['cl1'], P['cl2'], P['cl3'], P['par3']])        # straw hat
    c.hline(9, 8 + b, 6, P['par2'])
    round_shield(c, 5, 14 + b, 3.4, [P['wood2'], P['wood3'], P['wood4']], rim=P['wood1'])
    th = 0 if po['a'] is None else [-2, 3, 1][po['a']]
    x = 19
    c.vline(x, 0 + th, 22, P['wood3']); c.vline(x + 1, 0 + th, 22, P['wood1'])      # pole
    c.hline(x - 1, 5 + th + 14, 4, P['fe3']) if False else None
    # fork head (tines) at the front (south) end
    ty = 21 + th if th > -3 else 21
    ty = min(ty, 22)
    for dx in (-1, 0, 1, 2):
        c.px(x + dx, ty, P['fe3'] if dx in (-1, 2) else P['fe2'])
    c.px(x - 1, ty + 1, P['fe4']); c.px(x + 2, ty + 1, P['fe4'])
    c.hline(x - 1, ty - 1, 4, P['fe2'])
    return c


def swordsman(frame):
    po = pose(frame); c = Canvas(INF, INF)
    if po['dead']:
        dead_pose(c, TEAM, STEEL[:4]); return c
    b = po['bob']
    shadow(c, 12, 16, 8, 5); boots(c, po)
    body(c, 12, 13 + b, 6.2, 4.8, TEAM)
    c.hline(8, 11 + b, 8, STEEL[2])                      # mail collar
    hand(c, 6, 15 + b); hand(c, 18, 14 + b)
    toon_head(c, 12, 10 + b, 3.7, STEEL)
    c.vline(12, 7 + b, 3, P['bl4']); c.px(12, 6 + b, P['bl5'])        # plume stripe
    round_shield(c, 5, 14 + b, 4.0, TEAM)
    ang = [88, 88, 88, 88, 88, 15, 65, 118][FRAMES.index(frame)] if frame != 'idle' else 88
    if po['a'] is not None: ang = [15, 70, 125][po['a']]
    sx, sy = 18, 15 + b
    tx, ty = polar(sx, sy, ang, 9)
    c.line(sx, sy, tx, ty, P['fe5']); c.line(sx + 1, sy, tx + 1, ty, P['fe3'])
    c.line(sx - 1, sy, sx + 2, sy, P['gold2'])
    return c


def spearman(frame):
    po = pose(frame); c = Canvas(INF, INF)
    if po['dead']:
        dead_pose(c, TEAM, [P['fe2'], P['fe3'], P['fe4'], P['fe5']]); return c
    b = po['bob']
    shadow(c, 12, 16, 8, 5); boots(c, po)
    body(c, 12, 13 + b, 6, 4.6, [P['br2'], P['br3'], P['br4'], P['cl3']])
    c.hline(9, 11 + b, 6, TEAM[2])                         # team sash
    hand(c, 6, 13 + b); hand(c, 18, 13 + b)
    toon_head(c, 12, 10 + b, 3.7, [P['fe1'], P['fe2'], P['fe3'], P['fe4']])
    c.hline(8, 9 + b, 8, P['fe4'])                          # brim
    c.hline(8, 10 + b, 8, P['fe2'])
    round_shield(c, 4, 15 + b, 3.0, TEAM, boss=False)
    th = 0 if po['a'] is None else [-3, 4, 1][po['a']]
    x = 18
    c.vline(x, -3 + th, 25, P['wood3']); c.vline(x + 1, -3 + th, 25, P['wood1'])
    ty = 21 + th
    ty = min(ty, 22)
    c.px(x, ty + 1, P['fe5']); c.px(x, ty, P['fe4']); c.px(x + 1, ty, P['fe2'])
    c.px(x - 1, ty - 1, P['fe3']); c.px(x + 2, ty - 1, P['fe2'])
    c.px(x, ty + 2, P['fe5']) if ty + 2 < INF else None
    c.px(x + 1, ty - 1, P['fe2']); c.px(x, ty - 1, P['fe3'])
    return c


def archer(frame):
    po = pose(frame); c = Canvas(INF, INF)
    if po['dead']:
        dead_pose(c, [P['br2'], P['br3'], P['br4'], P['cl3']], [P['gr1'], P['gr2'], P['gr3'], P['gr4']]); return c
    b = po['bob']
    shadow(c, 12, 15, 7, 5); boots(c, po, y=17)
    body(c, 12, 12 + b, 5.6, 4.2, [P['br2'], P['br3'], P['br4'], P['cl3']])
    c.hline(8, 11 + b, 8, TEAM[2]); c.hline(8, 12 + b, 8, TEAM[1])           # team cape
    toon_head(c, 12, 9 + b, 3.6, [P['gr0'], P['gr1'], P['gr2'], P['gr3']])    # hood
    c.px(12, 6 + b, TEAM[3])
    draw = 0 if po['a'] is None else [2, 4, 0][po['a']]
    sy = 17 - draw
    # bow limbs (U-shape opening toward the archer)
    pts = [(-8, 16), (-7, 18), (-5, 20), (-3, 21), (-1, 21), (0, 21), (1, 21), (3, 21), (5, 20), (7, 18), (8, 16)]
    for i, (dx, y) in enumerate(pts):
        c.px(12 + dx, y, P['wood4'] if i % 2 else P['wood3'])
        c.px(12 + dx, y + 1, P['wood1']) if i not in (0, 10) else None
    c.px(4, 15, P['wood5']); c.px(20, 15, P['wood5'])
    c.line(4, 16, 12, sy, P['par3']); c.line(12, sy, 20, 16, P['par3'])         # string
    hand(c, 12, 20 + b if False else 19)                                         # bow hand
    hand(c, 12, max(14 + b, sy - 1))                                            # draw hand
    if po['a'] != 2:
        c.vline(12, sy, 22 - sy, P['wood4'])                                     # arrow shaft
        c.px(12, 23, P['fe5']); c.px(12, sy, P['red_roof4'])
    return c


def crossbowman(frame):
    po = pose(frame); c = Canvas(INF, INF)
    if po['dead']:
        dead_pose(c, TEAM, STEEL[:4]); return c
    b = po['bob']
    shadow(c, 12, 15, 8, 5); boots(c, po, y=17)
    body(c, 12, 12 + b, 6, 4.4, [P['fe2'], P['fe3'], P['fe4'], P['fe5']])
    c.hline(8, 11 + b, 8, TEAM[2]); c.hline(8, 12 + b, 8, TEAM[1])
    toon_head(c, 12, 9 + b, 3.7, STEEL)
    c.hline(10, 6 + b, 5, TEAM[3])
    rec = 0 if po['a'] is None else [0, -2, 1][po['a']]
    y0 = 15 + rec
    c.rect(11, y0, 3, 9, P['ink']); c.vline(12, y0, 9, P['wood3']); c.vline(13, y0, 9, P['wood1'])   # stock
    c.vline(12, y0, 3, P['wood4'])
    for dx, dy in ((-1, 0), (-2, 0), (-3, 0), (-4, -1), (-5, -1), (-6, -2)):                          # steel prod
        c.px(12 + dx, y0 + 5 + dy, P['fe4']); c.px(12 + dx, y0 + 6 + dy, P['fe1'])
        c.px(13 - dx, y0 + 5 + dy, P['fe4']); c.px(13 - dx, y0 + 6 + dy, P['fe1'])
    c.line(6, y0 + 3, 12, y0 + 3 + (2 if po['a'] == 1 else -2), P['par3'])
    c.line(12, y0 + 3 + (2 if po['a'] == 1 else -2), 19, y0 + 3, P['par3'])
    hand(c, 10, y0 + 1); hand(c, 15, y0 + 1)
    if po['a'] != 1:
        c.vline(12, y0 + 3, 8, P['fe4']); c.px(12, min(y0 + 11, 23), P['fe6'])                     # bolt
    return c


# ============================================================== cavalry (32x32 cell)
def horse(c, po, cx=16, cy=16, coat=None, bard=None):
    coat = coat or LEATH
    w = po['w']
    # legs (gallop)
    legs = [(-4, -7), (4, -7), (-4, 7), (4, 7)]
    for i, (dx, dy) in enumerate(legs):
        off = 0
        if w is not None:
            off = [(-2, 2, 2, -2), (0, 0, 0, 0), (2, -2, -2, 2), (0, 0, 0, 0)][w][i]
        c.rect(cx + dx - 1, cy + dy - 2 + off, 3, 4, P['ink'])
        c.rect(cx + dx - 1, cy + dy - 2 + off, 2, 3, coat[1])
        c.px(cx + dx - 1, cy + dy + 1 + off, P['fe1'])
    # body
    c.ellipse(cx, cy, 6.2, 10.4, P['ink'])
    for y in range(cy - 11, cy + 11):
        for x in range(cx - 7, cx + 7):
            d = ((x + .5 - cx) / 5.4) ** 2 + ((y + .5 - cy) / 9.6) ** 2
            if d <= 1:
                t = .66 - .28 * ((x - cx) / 5.4) * .5
                c.px(x, y, coat[max(0, min(3, int(t * 4)))])
    # tail (north) and neck/head (south)
    c.rect(cx - 1, cy - 12, 3, 4, P['ink']); c.rect(cx, cy - 12, 1, 3, coat[0])
    c.line(cx, cy - 12, cx + (1 if (w or 0) % 2 else -1), cy - 14, coat[0])
    c.ellipse(cx, cy + 11, 3.2, 4.2, P['ink'])
    c.ellipse(cx, cy + 11, 2.4, 3.4, coat[2])
    c.px(cx - 1, cy + 9, coat[3]); c.px(cx, cy + 14, P['sk2']); c.px(cx - 1, cy + 14, P['sk1'])
    c.vline(cx, cy + 5, 4, coat[0])                      # mane
    if bard:
        c.ellipse(cx, cy + 1, 5.6, 7, bard[1])
        c.frame(cx - 5, cy - 4, 11, 11, bard[0]) if False else None
        c.hline(cx - 5, cy - 4, 11, bard[2]); c.hline(cx - 5, cy + 6, 11, bard[0])
        c.vline(cx, cy - 5, 12, bard[0])


def light_cavalry(frame):
    po = pose(frame); c = Canvas(CAV, CAV)
    if po['dead']:
        c.ellipse(16, 18, 12, 6, (0, 0, 0, 50))
        c.ellipse(16, 17, 11, 5, P['ink'])
        c.ellipse(16, 17, 10, 4, shade(P['br2'], .8))
        c.circle(6, 15, 2.5, P['ink']); c.circle(6, 15, 1.6, P['br3'])
        c.ellipse(16, 15, 3, 3, TEAM[1]); c.circle(17, 14, 2, shade(P['fe3'], .8))
        c.line(8, 25, 25, 24, P['wood2'])
        return c
    b = po['bob']
    shadow(c, 16, 18, 8, 11)
    horse(c, po)
    # rider
    c.ellipse(16, 15 + b, 4.6, 3.8, P['ink'])
    c.disc_shaded(16, 15 + b, 3.9, TEAM, light=(-.5, -.6))
    hand(c, 11, 15 + b); hand(c, 21, 15 + b)
    toon_head(c, 16, 12 + b, 3.2, [P['cl1'], P['cl2'], P['cl3'], P['par3']])
    c.hline(13, 11 + b, 6, P['br1'])
    # sabre
    ang = 95 if po['a'] is None else [10, 60, 115][po['a']]
    tx, ty = polar(22, 16 + b, ang, 9)
    c.line(22, 16 + b, tx, ty, P['fe5']); c.line(23, 16 + b, tx + 1, ty, P['fe3'])
    return c


def heavy_cavalry(frame):
    po = pose(frame); c = Canvas(CAV, CAV)
    if po['dead']:
        c.ellipse(16, 18, 13, 7, (0, 0, 0, 50))
        c.ellipse(16, 17, 12, 6, P['ink'])
        c.ellipse(16, 17, 11, 5, shade(TEAM[1], .8))
        c.circle(5, 15, 3, P['ink']); c.circle(5, 15, 2.2, P['fe2'])
        c.line(6, 26, 29, 24, P['wood2'])
        return c
    b = po['bob']
    shadow(c, 16, 18, 9, 12)
    horse(c, po, bard=[TEAM[0], TEAM[2], TEAM[3]])
    # armoured rider
    c.ellipse(16, 14 + b, 4.8, 4.2, P['ink'])
    c.disc_shaded(16, 14 + b, 4.1, STEEL, light=(-.5, -.6))
    toon_head(c, 16, 11 + b, 3.4, STEEL, face=False)
    c.px(15, 9 + b, TEAM[3]); c.px(16, 8 + b, P['bl5']); c.px(16, 9 + b, TEAM[3]); c.px(17, 9 + b, TEAM[2])
    c.hline(15, 13 + b, 3, P['ink'])                       # visor slit
    hand(c, 21, 14 + b)
    # kite shield on the left
    for y in range(-5, 8):
        w = max(0, 3.2 - max(0, y - 1) * .4)
        c.hline(int(10 - w), 16 + y + b, int(w * 2) + 1, P['ink'])
    for y in range(-4, 7):
        w = max(0, 2.2 - max(0, y - 1) * .4)
        if w >= 0:
            c.hline(int(10 - w), 16 + y + b, int(w * 2) + 1, TEAM[2])
    c.vline(10, 12 + b, 8, TEAM[3]); c.px(10, 16 + b, STEEL[4])
    # lance
    th = 0 if po['a'] is None else [-2, 3, 1][po['a']]
    c.vline(22, 2 + th, 28, P['wood3']); c.vline(23, 2 + th, 28, P['wood1'])
    c.px(22, 29 + th, P['fe5']); c.px(22, 30 + th, P['fe5']) if 30 + th < CAV else None
    c.px(21, 28 + th, P['fe3']); c.px(23, 28 + th, P['fe2'])
    c.px(22, 3 + th, P['bl5']); c.px(23, 3 + th, TEAM[3]); c.px(23, 4 + th, TEAM[2])   # pennon
    return c


# ============================================================== supply wagon (48x48 cell)
def supply_cart(frame, loaded=True):
    """Horse-drawn supply wagon with driver. Frames: idle, walk0-3 (wheels + gallop), dead. attack* = idle."""
    po = pose(frame if not frame.startswith('attack') else 'idle')
    c = Canvas(48, 48)
    w = po['w']; b = po['bob']
    if po['dead']:
        c.ellipse(24, 26, 17, 18, (0, 0, 0, 50))
        c.rect(9, 7, 26, 22, P['ink']); c.rect(10, 8, 24, 20, shade(P['wood2'], .8))
        for y in range(9, 28, 4): c.hline(10, y, 24, shade(P['wood1'], .9))
        c.rect(30, 14, 12, 4, P['ink']); c.rect(31, 15, 10, 2, P['wood3'])                  # broken wheel plank
        c.circle(8, 14, 4, P['ink']); c.circle(8, 14, 3, P['wood2'])
        for (x, y, col) in ((14, 32, P['sd3']), (22, 35, P['sd2']), (30, 31, P['sd3'])):     # spilled sacks
            c.ellipse(x, y, 4, 3, P['ink']); c.ellipse(x, y, 3, 2, col)
        c.ellipse(24, 41, 10, 4.5, P['ink']); c.ellipse(24, 41, 9, 3.5, shade(P['br2'], .8))
        c.circle(14, 40, 2.6, P['ink']); c.circle(14, 40, 1.8, P['br3'])
        return c
    shadow(c, 24, 27, 15, 21)
    # horse (drawn on a 32 cell then placed in front)
    h = Canvas(32, 32); horse(h, po, coat=LEATH)
    h.rect(11, 10, 10, 4, TEAM[2]); h.hline(11, 10, 10, TEAM[3])                       # team saddle-cloth
    h.vline(16, 5, 14, P['br1'])
    c.blit(h, 8, 17)
    # shafts
    c.rect(19, 19, 2, 11, P['ink']); c.rect(27, 19, 2, 11, P['ink'])
    c.vline(19, 19, 11, P['wood4']); c.vline(28, 19, 11, P['wood3'])
    # wheels (spokes dashes scroll with phase)
    ph = 0 if w is None else [0, 3, 6, 9][w]
    for x in (7, 37):
        c.rect(x, 3, 5, 15, P['ink']); c.rect(x + 1, 4, 3, 13, P['wood2'])
        for y in range(4, 17):
            if (y + ph) % 6 < 2: c.hline(x + 1, y, 3, P['wood4'])
            elif (y + ph) % 6 == 3: c.hline(x + 1, y, 3, P['wood1'])
        c.vline(x + 2, 4, 13, P['fe2']) if False else None
    c.rect(12, 9, 24, 2, P['ink'])                                                       # axle
    # bed
    c.rect(11, 1 + b, 26, 22, P['ink']); c.rect(12, 2 + b, 24, 20, P['wood3'])
    for y in range(3 + b, 21 + b, 4): c.hline(12, y, 24, P['wood2'])
    c.vline(12, 2 + b, 20, P['wood1']); c.vline(35, 2 + b, 20, P['wood1']); c.hline(12, 2 + b, 24, P['wood5'])
    if loaded:
        for (x, y, col) in ((18, 8, P['sd3']), (26, 9, P['sd2']), (21, 14, P['sd3'])):
            c.ellipse(x, y + b, 4.2, 3.4, P['ink']); c.ellipse(x, y + b, 3.4, 2.7, col)
            c.px(x - 1, y - 1 + b, P['par5']); c.hline(x - 1, y + b, 3, P['gold1'])
        c.rect(28, 12 + b, 7, 7, P['ink']); c.rect(29, 13 + b, 5, 5, P['wood4']); c.line(29, 13 + b, 33, 17 + b, P['wood2'])      # crate
        c.rect(13, 3 + b, 22, 4, TEAM[2]); c.hline(13, 3 + b, 22, TEAM[3]); c.hline(13, 6 + b, 22, TEAM[1])                       # tarp
        for x in range(15, 34, 5): c.px(x, 5 + b, TEAM[4] if False else P['bl4'])
    else:
        rng = random.Random(4)
        for _ in range(14): c.px(rng.randrange(14, 34), 4 + rng.randrange(0, 17) + b, P['sd2'])
    # driver
    body(c, 24, 20 + b, 4.4, 2.8, TEAM, belt=False)
    toon_head(c, 24, 17 + b, 2.9, [P['cl1'], P['cl2'], P['cl3'], P['par3']], face=False)
    c.hline(17, 29, 1, P['par3']) if False else None
    c.line(21, 22 + b, 20, 28, P['par3']); c.line(27, 22 + b, 28, 28, P['par3'])            # reins
    return c


UNITS = {
    'militia': (militia, INF), 'swordsman': (swordsman, INF), 'spearman': (spearman, INF),
    'archer': (archer, INF), 'crossbowman': (crossbowman, INF),
    'light_cavalry': (light_cavalry, CAV), 'heavy_cavalry': (heavy_cavalry, CAV),
    'supply_cart': (lambda f: supply_cart(f, True), 48), 'supply_cart_empty': (lambda f: supply_cart(f, False), 48),
}


def finish(cv):
    """Final pass: auto outline then slight AO pass."""
    cv.outline(P['ink'])
    return cv


def unit_frame(name, frame, team='blue', direction='s'):
    fn, size = UNITS[name]
    cv = fn(frame)
    cv = finish(cv)
    cv = cv.recolor(TEAMS.get(team, {}))
    k = DIR_ROT[direction]
    return cv.rot(k) if k else cv
