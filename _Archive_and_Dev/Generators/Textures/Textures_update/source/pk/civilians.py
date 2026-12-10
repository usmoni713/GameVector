"""Peaceful townsfolk. Drawn facing SOUTH (rotated for other directions), top-down, same scale as soldiers.
Frames: idle, walk0-3, work0-2, dead. Variants a-d = clothing colour + skin tone palette swap."""
import math
from .core import *
from .units import (INF, TEAM, TEAMS, DIR_ROT, shadow, toon_head, body, hand, boots, dead_pose, pose, foot_off)

CFRAMES = ['idle', 'walk0', 'walk1', 'walk2', 'walk3', 'work0', 'work1', 'work2', 'dead']
TYPES = ['farmer', 'peasant_man', 'peasant_woman', 'child', 'merchant', 'blacksmith', 'builder', 'priest']
TYPE_NAMES = {'farmer': 'земледелец', 'peasant_man': 'крестьянин', 'peasant_woman': 'крестьянка', 'child': 'ребёнок',
              'merchant': 'купец', 'blacksmith': 'кузнец', 'builder': 'строитель', 'priest': 'священник'}

SKIN_TONES = {
    'light': {P['sk1']: rgb('#b87850'), P['sk2']: rgb('#e0a07a'), P['sk3']: rgb('#f6cfae')},
    'tan':   {P['sk1']: rgb('#8a5230'), P['sk2']: rgb('#b87848'), P['sk3']: rgb('#d89c6c')},
    'dark':  {P['sk1']: rgb('#4a2a1a'), P['sk2']: rgb('#6e4028'), P['sk3']: rgb('#8e5a3c')},
}
VARIANTS = {
    'a': {**TEAMS['blue']},
    'b': {**TEAMS['red'], **SKIN_TONES['tan']},
    'c': {**TEAMS['green'], **SKIN_TONES['dark']},
    'd': {**TEAMS['yellow'], **SKIN_TONES['light']},
}
STRAW = [P['cl2'], P['cl3'], P['par3'], P['par4']]
MERCH = [rgb('#2a1236'), rgb('#431f56'), rgb('#5c2d74'), rgb('#7a4694')]
HAIR = [P['hr1'], P['hr2'], P['hr3'], P['hr3']]


def cpose(frame):
    return pose(frame.replace('work', 'attack'))


def _skin_head(c, cx, cy, r, hair=HAIR):
    toon_head(c, cx, cy, r, hair, face=True)


def farmer(frame):
    po = cpose(frame); c = Canvas(INF, INF)
    if po['dead']: dead_pose(c, [P['cl1'], P['cl2'], P['cl3'], P['par3']], STRAW, weapon=False); return c
    b = po['bob']; shadow(c, 12, 16, 7, 5); boots(c, po)
    body(c, 12, 13 + b, 5.8, 4.5, [P['cl1'], P['cl2'], P['cl3'], P['par3']])
    c.hline(8, 11 + b, 8, TEAM[2])                                        # kerchief
    hand(c, 5, 14 + b); hand(c, 18, 14 + b)
    c.ellipse(12, 10 + b, 5.6, 4.6, P['ink']); c.disc_shaded(12, 10 + b, 4.9, STRAW, light=(-.5, -.6))
    c.circle(12, 10 + b, 2.2, shade(P['cl2'], .85))                       # hat crown
    c.hline(10, 13 + b, 4, P['sk3'])
    a = po['a']; ty = [8, 17, 22][a] if a is not None else 19
    c.vline(19, ty - 18, 19, P['wood3']); c.vline(20, ty - 18, 19, P['wood1'])
    c.rect(17, ty, 5, 2, P['fe3']); c.hline(17, ty, 5, P['fe5'])           # hoe blade
    return c


def peasant_man(frame):
    po = cpose(frame); c = Canvas(INF, INF)
    if po['dead']: dead_pose(c, [P['br2'], P['br3'], P['br4'], P['cl3']], HAIR, weapon=False); return c
    b = po['bob']; shadow(c, 12, 15, 7, 5)
    sb = 0 if po['a'] is None else [0, -1, 1][po['a']]
    c.ellipse(12, 5 + b + sb, 5, 3.6, P['ink']); c.ellipse(12, 5 + b + sb, 4.2, 2.9, P['sd2']); c.hline(9, 4 + b + sb, 6, P['sd3'])   # sack on the back
    boots(c, po, y=18)
    body(c, 12, 12 + b, 5.8, 4.4, [P['br2'], P['br3'], P['br4'], P['cl3']])
    c.vline(12, 9 + b, 6, TEAM[2]); c.hline(9, 11 + b, 6, TEAM[1])           # vest
    hand(c, 5, 12 + b); hand(c, 19, 12 + b)
    _skin_head(c, 12, 9 + b, 3.6)
    return c


def peasant_woman(frame):
    po = cpose(frame); c = Canvas(INF, INF)
    if po['dead']: dead_pose(c, [P['bl1'], P['bl2'], P['bl3'], P['bl4']], [P['bl2'], P['bl3'], P['bl4'], P['bl5']], weapon=False); return c
    b = po['bob']; shadow(c, 12, 16, 7.5, 5.5); boots(c, po, y=19)
    c.ellipse(12, 14 + b, 7.4, 5.8, P['ink']); c.disc_shaded(12, 14 + b, 6.6, TEAM, light=(-.4, -.6))       # long skirt
    c.vline(12, 11 + b, 8, P['par4']); c.vline(11, 11 + b, 8, P['par3']); c.vline(13, 11 + b, 8, P['par3'])   # apron
    body(c, 12, 11 + b, 4.8, 3.2, [TEAM[1], TEAM[2], TEAM[3], TEAM[3]], belt=False)
    hand(c, 6, 14 + b); hand(c, 18, 13 + b)
    toon_head(c, 12, 8 + b, 3.4, [TEAM[1], TEAM[2], TEAM[3], P['bl5']])      # headscarf
    c.hline(10, 10 + b, 4, P['sk3'])
    wob = 0 if po['a'] is None else [0, -2, 1][po['a']]
    c.ellipse(5, 18 + wob, 4.4, 3.2, P['ink']); c.ellipse(5, 18 + wob, 3.6, 2.5, P['wood4'])
    c.ellipse(5, 17 + wob, 2.6, 1.6, P['sd3']); c.px(4, 17 + wob, P['rd4']); c.px(6, 17 + wob, P['gr3'])
    return c


def child(frame):
    po = cpose(frame); c = Canvas(INF, INF)
    if po['dead']: dead_pose(c, [P['br2'], P['br3'], P['br4'], P['cl3']], HAIR, weapon=False); return c
    b = po['bob']; shadow(c, 12, 15, 5, 4)
    lf, rf = foot_off(po)
    for dx, off in ((-2, lf), (2, rf)): c.rect(12 + dx - 1, 17 + off, 2, 3, P['ink']); c.rect(12 + dx - 1, 17 + off, 2, 2, P['br2'])
    body(c, 12, 14 + b, 4.0, 3.2, [TEAM[1], TEAM[2], TEAM[3], TEAM[3]], belt=False)
    hand(c, 7, 14 + b); hand(c, 17, 14 + b)
    _skin_head(c, 12, 10 + b, 3.2, [P['hr2'], P['hr3'], P['sd2'], P['sd3']])
    a = po['a']
    by = [14, 9, 14][a] if a is not None else None                            # ball bounce while playing
    if by is not None:
        c.circle(19, by, 2.4, P['ink']); c.circle(19, by, 1.7, P['rd4']); c.px(18, by - 1, P['rd5'])
    return c


def merchant(frame):
    po = cpose(frame); c = Canvas(INF, INF)
    if po['dead']: dead_pose(c, MERCH, [P['fe1'], P['fe2'], P['fe3'], P['fe4']], weapon=False); return c
    b = po['bob']; shadow(c, 12, 16, 8, 5.5)
    c.ellipse(12, 5 + b, 6.4, 3.8, P['ink']); c.ellipse(12, 5 + b, 5.6, 3.1, P['br3']); c.hline(8, 4 + b, 8, P['br4']); c.vline(12, 2 + b, 6, P['br1'])   # big pack
    c.rect(6, 7 + b, 12, 2, P['par3'])                                                       # bedroll
    boots(c, po, y=19)
    body(c, 12, 13 + b, 6.2, 4.8, MERCH)
    c.hline(7, 15 + b, 10, P['gold3']); c.px(12, 15 + b, P['gold4'])                          # sash
    hand(c, 5, 14 + b); hand(c, 19, 14 + b)
    c.ellipse(12, 10 + b, 5.6, 4.2, P['ink']); c.disc_shaded(12, 10 + b, 4.9, [P['fe1'], MERCH[0], MERCH[1], MERCH[2]], light=(-.5, -.6))
    c.hline(8, 11 + b, 8, P['gold3']); c.px(14, 8 + b, P['rd4']); c.px(15, 7 + b, P['rd5']); c.px(16, 6 + b, P['rd4'])   # hat band + feather
    c.hline(10, 13 + b, 4, P['sk3'])
    a = po['a']; cy = [17, 12, 15][a] if a is not None else 16
    c.circle(19, cy + 1, 2, P['ink']); c.circle(19, cy + 1, 1.3, P['gold3']); c.px(18, cy, P['gold4'])      # coin / purse
    return c


def blacksmith(frame):
    po = cpose(frame); c = Canvas(INF, INF)
    if po['dead']: dead_pose(c, [P['fe1'], P['fe2'], P['br1'], P['br2']], [P['sk1'], P['sk2'], P['sk3'], P['sk3']], weapon=False); return c
    b = po['bob']; shadow(c, 12, 16, 8, 5.5); boots(c, po)
    body(c, 12, 13 + b, 6.6, 5.0, [P['fe1'], P['fe2'], P['fe3'], P['fe3']])
    c.rect(8, 11 + b, 8, 7, P['ink']); c.rect(9, 12 + b, 6, 6, P['br1']); c.hline(9, 12 + b, 6, P['br3'])       # leather apron
    hand(c, 4, 14 + b); hand(c, 19, 14 + b)
    toon_head(c, 12, 9 + b, 3.7, [P['sk1'], P['sk2'], P['sk3'], P['sk3']])
    c.hline(9, 8 + b, 6, P['br2']); c.hline(9, 7 + b, 6, P['br1'])                                              # cap
    a = po['a']
    hy = [6, 17, 15][a] if a is not None else 18
    c.vline(19, hy, 6 if a is None else 7, P['wood3']); c.rect(17, hy - 2 if a != 1 else hy + 5, 5, 3, P['fe2'])
    c.hline(17, hy - 2 if a != 1 else hy + 5, 5, P['fe5'])
    if a == 1:
        for (x, y) in ((16, 22), (22, 21), (19, 23), (14, 20)): c.px(x, y, P['fire4'])                        # sparks
    return c


def builder(frame):
    po = cpose(frame); c = Canvas(INF, INF)
    if po['dead']: dead_pose(c, [P['cl1'], P['cl2'], P['cl3'], P['par3']], [TEAM[1], TEAM[2], TEAM[3], P['bl5']], weapon=False); return c
    b = po['bob']; shadow(c, 12, 16, 8, 5); boots(c, po)
    body(c, 12, 13 + b, 6, 4.6, [P['cl1'], P['cl2'], P['cl3'], P['par3']])
    c.hline(8, 12 + b, 8, TEAM[2]); c.hline(8, 13 + b, 8, TEAM[1])
    hand(c, 7, 15 + b); hand(c, 17, 15 + b)
    toon_head(c, 12, 9 + b, 3.6, [TEAM[1], TEAM[2], TEAM[3], P['bl5']])
    c.hline(10, 12 + b, 4, P['sk3'])
    c.rect(3, 17, 18, 4, P['ink']); c.rect(4, 18, 16, 2, P['wood4']); c.hline(4, 18, 16, P['wood5']); c.vline(8, 18, 2, P['wood1']); c.vline(15, 18, 2, P['wood1'])     # plank
    a = po['a']
    if a is not None:
        hy = [8, 13, 14][a]
        c.vline(20, hy, 6, P['wood3']); c.rect(18, hy - 2, 5, 3, P['fe3']); c.hline(18, hy - 2, 5, P['fe5'])
    return c


def priest(frame):
    po = cpose(frame); c = Canvas(INF, INF)
    if po['dead']: dead_pose(c, [P['par1'], P['par2'], P['par3'], P['par4']], [P['par1'], P['par2'], P['par3'], P['par4']], weapon=False); return c
    b = po['bob']; shadow(c, 12, 16, 7.4, 5.6)
    body(c, 12, 14 + b, 6.6, 5.6, [P['par1'], P['par2'], P['par3'], P['par4']], belt=False)
    c.hline(7, 15 + b, 10, P['br2']); c.vline(12, 15 + b, 4, P['br2']); c.px(12, 19 + b, P['gold3'])     # rope belt
    a = po['a']
    if a is None: hand(c, 5, 14 + b); hand(c, 18, 14 + b)
    else:
        up = [0, 3, 1][a]; hand(c, 5, 11 - up + b); hand(c, 19, 11 - up + b)
        if a == 1: c.px(4, 6, P['gold4']); c.px(20, 6, P['gold4']); c.px(12, 3, P['gold4'])               # blessing sparkle
    c.ellipse(12, 9 + b, 4.6, 4.2, P['ink']); c.disc_shaded(12, 9 + b, 3.9, [P['par1'], P['par2'], P['par3'], P['par4']], light=(-.5, -.6))   # hood
    c.hline(10, 11 + b, 4, P['sk3']); c.px(11, 12 + b, P['sk2'])
    c.vline(20, 2, 20, P['wood3']); c.vline(21, 2, 20, P['wood1']); c.circle(20, 3, 2.2, P['gold3']); c.circle(20, 3, 1, P['ink'])      # staff
    return c


CIVS = {'farmer': farmer, 'peasant_man': peasant_man, 'peasant_woman': peasant_woman, 'child': child,
        'merchant': merchant, 'blacksmith': blacksmith, 'builder': builder, 'priest': priest}


def civ_frame(name, frame, variant='a', direction='s'):
    cv = CIVS[name](frame)
    cv.outline(P['ink'])
    cv = cv.recolor(VARIANTS[variant])
    k = DIR_ROT[direction]
    return cv.rot(k) if k else cv


# ---------------------------------------------------------------- LOD minis (16x16)
MFRAMES = ['idle', 'walk0', 'walk1', 'work']


def mini_civ(name, frame, variant='a', direction='s'):
    c = Canvas(16, 16); cx, cy = 8, 8
    w = {'idle': 0, 'walk0': 1, 'walk1': -1, 'work': 0}[frame]; work = frame == 'work'
    c.ellipse(cx, cy + 2, 5, 3.6, (0, 0, 0, 50))
    c.rect(cx - 3, cy + 4 + (1 if w > 0 else 0), 2, 2, P['br1']); c.rect(cx + 1, cy + 4 + (1 if w < 0 else 0), 2, 2, P['br1'])
    cloth = {'farmer': [P['cl1'], P['cl2'], P['cl3']], 'peasant_man': [P['br2'], P['br3'], P['br4']], 'peasant_woman': [TEAM[1], TEAM[2], TEAM[3]],
             'child': [TEAM[1], TEAM[2], TEAM[3]], 'merchant': MERCH[1:], 'blacksmith': [P['fe1'], P['fe2'], P['fe3']],
             'builder': [P['cl1'], P['cl2'], P['cl3']], 'priest': [rgb('#4a4a55'), rgb('#62626f'), rgb('#7e7e8d')]}[name]
    rw, rh = (5.4, 4.2) if name in ('peasant_woman', 'priest', 'merchant') else ((3.6, 3) if name == 'child' else (4.4, 3.4))
    c.ellipse(cx, cy + 1, rw + .8, rh + .8, P['ink']); c.ellipse(cx, cy + 1, rw, rh, cloth[1]); c.hline(cx - 2, cy - 1, 4, cloth[2])
    head = {'farmer': STRAW[1], 'peasant_man': P['hr2'], 'peasant_woman': TEAM[3], 'child': P['hr3'], 'merchant': MERCH[1],
            'blacksmith': P['sk2'], 'builder': TEAM[3], 'priest': P['sk3']}[name]
    c.circle(cx, cy - 1.5, 2.9, P['ink']); c.circle(cx, cy - 1.5, 2.2, head); c.px(cx - 1, cy - 2, shade(head, 1.2))
    c.hline(cx - 1, cy + (0 if name != 'farmer' else 0), 3, P['sk3']) if False else None
    if name == 'farmer': c.vline(cx + 5, 1 if not work else 5, 12, P['wood3']); c.rect(cx + 4, 12 + (2 if work else 0), 3, 1, P['fe4']); c.hline(cx - 4, cy - 3, 9, STRAW[2])
    if name == 'blacksmith': c.vline(cx + 5, 6 + (3 if work else 0), 5, P['wood3']); c.rect(cx + 4, 5 + (4 if work else 0), 3, 2, P['fe3'])
    if name == 'builder': c.rect(cx - 5, 13, 10, 2, P['wood4'])
    if name == 'priest': c.vline(cx + 5, 1, 13, P['wood3']); c.rect(cx + 4, 2, 3, 1, P['gold3']); c.vline(cx + 5, 0, 4, P['gold3']); c.vline(cx, cy - 1, 6, TEAM[3]); c.vline(cx - 1, cy - 1, 6, P['gold3']); c.hline(cx - 3, cy - 3, 7, rgb('#dde1ec')); c.hline(cx - 2, cy - 4, 5, GREY_HAIR) if False else c.hline(cx - 1, cy - 4, 3, rgb('#b4b4c0'))
    if name == 'merchant': c.ellipse(cx, 3, 4.4, 2.4, P['br3'])
    if name == 'peasant_man': c.ellipse(cx, 3, 3.6, 2.4, P['sd2'])
    if name == 'peasant_woman': c.ellipse(cx - 5, 12, 2.6, 2, P['wood4'])
    c.outline(P['ink'])
    cv = c.recolor(VARIANTS[variant])
    k = DIR_ROT[direction]
    return cv.rot(k) if k else cv
