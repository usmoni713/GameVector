"""Townsfolk on the shared rig. Frames: idle0-3, walk0-7, work0-5, hurt0-1, dead0-3 (24)."""
import math
from .core import *
from .rig import *
from .chars import idle_base, walk_base, hurt_base, PANTS, GAMB
from .units import TEAMS, DIR_ROT

CELL = 32
CFRAMES = [f'idle{i}' for i in range(4)] + [f'walk{i}' for i in range(8)] + [f'work{i}' for i in range(6)] + \
          [f'hurt{i}' for i in range(2)] + [f'dead{i}' for i in range(4)]
CACTIONS = {'idle': 4, 'walk': 8, 'work': 6, 'hurt': 2, 'dead': 4}
TYPES = ['farmer', 'peasant_man', 'peasant_woman', 'child', 'merchant', 'blacksmith', 'builder', 'priest']
TYPE_NAMES = {'farmer': 'земледелец', 'peasant_man': 'крестьянин', 'peasant_woman': 'крестьянка', 'child': 'ребёнок',
              'merchant': 'купец', 'blacksmith': 'кузнец', 'builder': 'строитель', 'priest': 'священник'}
WORK_NAMES = {'farmer': 'вспашка мотыгой', 'peasant_man': 'подъём мешка', 'peasant_woman': 'сбор в корзину', 'child': 'игра с деревянным мечом и крышкой-щитом',
              'merchant': 'счёт монет', 'blacksmith': 'ковка молотом', 'builder': 'забивание гвоздей', 'priest': 'благословение'}

SKIN_TONES = {
    'light': {P['sk1']: rgb('#b87850'), P['sk2']: rgb('#e0a07a'), P['sk3']: rgb('#f6cfae'), P['sk4']: rgb('#ffe2c6')},
    'tan':   {P['sk1']: rgb('#8a5230'), P['sk2']: rgb('#b87848'), P['sk3']: rgb('#d89c6c'), P['sk4']: rgb('#eebc90')},
    'dark':  {P['sk1']: rgb('#4a2a1a'), P['sk2']: rgb('#6e4028'), P['sk3']: rgb('#8e5a3c'), P['sk4']: rgb('#a87050')},
}
VARIANTS = {'a': {**TEAMS['blue']}, 'b': {**TEAMS['red'], **SKIN_TONES['tan']}, 'c': {**TEAMS['green'], **SKIN_TONES['dark']}, 'd': {**TEAMS['yellow'], **SKIN_TONES['light']}}
MERCH = [rgb('#2a1236'), rgb('#431f56'), rgb('#5c2d74'), rgb('#7a4694')]
HAIR = [P['hr1'], P['hr2'], P['hr3'], P['sd2']]
CLOTH_TAN = [P['cl1'], P['cl2'], P['cl3'], P['par3']]
ROBE = [P['par1'], P['par2'], P['par3'], P['par4']]


def csplit(frame):
    for a in CACTIONS:
        if frame.startswith(a): return a, int(frame[len(a):])
    raise ValueError(frame)


def _base(a, i):
    if a == 'idle': return idle_base(i)[0]
    if a == 'walk': return walk_base(i)[0]
    if a == 'hurt': return hurt_base(i)[0]
    if a == 'dead':
        j = min(i, 1); return dict(lean=[-2.2, 1.0][j], bob=[1.4, 3.0][j], foot_l=(0, [1.5, -3][j]), foot_r=(0, [-1.5, -2][j]), hy=[1.0, 2.0][j])
    return dict(bob=0, foot_l=(0, 0), foot_r=(0, 0))


def _s(i): return math.sin(2 * math.pi * i / 8)


# ------------------------------------------------------------------ looks
def L_farmer(): return dict(cloth=CLOTH_TAN, sleeve=CLOTH_TAN, collar=TEAMR[:3], belt=True, pants=[P['gr0'], P['gr1'], P['gr2']], head=lambda c, x, y, k: head_straw(c, x, y, k, band=P['br2']), arm=5.6)
def L_peasant(): return dict(cloth=[P['br1'], P['br2'], P['br3'], P['br4']], sleeve=CLOTH_TAN, tabard=TEAMR, belt=True, pants=[P['br1'], P['br2'], P['br3']], head=lambda c, x, y, k: head_bare(c, x, y, k, HAIR), arm=5.6)
def L_woman(): return dict(cloth=[P['par1'], P['par2'], P['par3'], P['par4']], sleeve=[P['par2'], P['par3'], P['par4']], skirt=TEAMR[:4], apron=[P['par2'], P['par3'], P['par4'], P['par5']], belt=False, head=lambda c, x, y, k: head_scarf(c, x, y, k, TEAMR[:4]), arm=5.4)
def L_child(): return dict(cloth=TEAMR[:4], sleeve=TEAMR[:4], belt=False, pants=[P['br1'], P['br2'], P['br3']], head=lambda c, x, y, k: head_bare(c, x, y, k, [P['hr2'], P['hr3'], P['sd2'], P['sd3']]), arm=5.4, k=.74, sw=6.4, hk=1.12)
def L_merchant(): return dict(cloth=MERCH, sleeve=MERCH, collar=[P['gold1'], P['gold2'], P['gold3']], belt=True, pants=[P['fe1'], P['fe1'], P['fe2']], head=lambda c, x, y, k: head_wide(c, x, y, k, [MERCH[0], MERCH[1], MERCH[2], MERCH[3]]), arm=5.6)
def L_smith(): return dict(cloth=[P['fe1'], P['fe2'], P['fe3'], P['fe3']], sleeve=[P['sk1'], P['sk2'], P['sk3']], apron=[P['br1'], P['br2'], P['br3'], P['br4']], belt=True, pants=[P['fe1'], P['fe1'], P['fe2']], head=lambda c, x, y, k: head_bald(c, x, y, k), arm=5.8, sw=6.8)
def L_builder(): return dict(cloth=CLOTH_TAN, sleeve=CLOTH_TAN, belt=True, tabard=None, collar=TEAMR[:3], pants=[P['br1'], P['br2'], P['br3']], head=lambda c, x, y, k: head_cap(c, x, y, k, TEAMR[:4]), arm=5.6)
ROBE_D = [rgb('#1c110c'), rgb('#2a1a10'), rgb('#3a2416'), rgb('#4a2e1c')]
STOLE = [rgb('#2a1236'), rgb('#431f56'), rgb('#7a4694'), rgb('#a878c8')]


def L_priest():
    return dict(cloth=ROBE_D, sleeve=[ROBE_D[1], ROBE_D[2], ROBE_D[3]], forearm=[P['par2'], P['par3'], P['par4']], skirt=ROBE_D, stole=STOLE, collar=[P['par3'], P['par4'], P['par5']], belt=False,
                head=lambda c, x, y, k: head_tonsure(c, x, y, k, [P['hr1'], P['hr2'], P['hr3'], P['hr3']]), arm=5.6)


LOOKS = {'farmer': L_farmer, 'peasant_man': L_peasant, 'peasant_woman': L_woman, 'child': L_child, 'merchant': L_merchant, 'blacksmith': L_smith, 'builder': L_builder, 'priest': L_priest}


# ------------------------------------------------------------------ poses
def pose_farmer(a, i):
    p = _base(a, i); R0 = (-5.0, 1.2)
    if a == 'work':
        ang = [255, 235, 195, 135, 100, 120][i]; off = [-1, 0, 1.5, 3.0, 2.2, 0.5][i]; p['lean'] = [-.6, -1.0, 0, 1.2, 1.8, .6][i]
    else:
        ang = 98 + (4 * _s(i) if a == 'walk' else 0); off = 0
    d = vec(ang); R = (R0[0] + d[0] * off, R0[1] + d[1] * off)
    hl = (R[0] + d[0] * 4.5, R[1] + d[1] * 4.5)
    back = (16 + R[0] - d[0] * 8, 16 + R[1] - d[1] * 8); front = (16 + R[0] + d[0] * 11, 16 + R[1] + d[1] * 11)
    p.update(hand_r=R, hand_l=hl, items=[hoe_item(back, front)]); return p


def pose_peasant(a, i):
    p = _base(a, i); sack_c = (16 + 0.5, 16 - 4.2)
    hr, hl = (-6.2, 6.0), (6.2, 6.0)
    items = []
    if a == 'work':
        sy = [10.5, 8.5, 5.0, 0.5, -3.0, -4.2][i]; sack_c = (16.0, 16 + sy)
        hr = (-4.5, sy + 1.5); hl = (4.5, sy + 1.5); p['lean'] = [1.8, 1.8, .8, 0, 0, 0][i]
        items = [Item(1, lambda c, ctx, sc=sack_c: sack_item(sc, 4.6, 3.6).fn(c, ctx))]
    else:
        items = [sack_item(sack_c, 4.8, 3.6)]
        if a == 'walk': hr = (-6.0, 6.0 + 1.0 * _s(i)); hl = (6.0, 6.0 - 1.0 * _s(i))
    p.update(hand_r=hr, hand_l=hl, items=items); return p


def pose_woman(a, i):
    p = _base(a, i); hr = (-5.8, 7.0); hl = (6.2, 8.0)
    bc = [16 + 8.0, 16 + 9.0]
    items = []
    if a == 'work':
        j = [0, 1, 2, 3, 2, 1][i]
        hr = [(-4, 9), (-1, 11), (2.5, 11.5), (5, 10.5), (2.5, 11), (-1, 10)][i]; p['lean'] = [.8, 1.4, 2.0, 1.4, 1.0, .8][i]
        hl = (7.0, 8.0)
    elif a == 'walk': hr = (-5.8, 7.0 + .9 * _s(i)); hl = (6.2, 8.0 - .8 * _s(i))
    items = [Item(1, lambda c, ctx: basket_item((ctx['HL'][0] + .8, ctx['HL'][1] + .6), 4.6, 3.4).fn(c, ctx))]
    p.update(hand_r=hr, hand_l=hl, items=items); return p


def pose_child(a, i):
    """Child with a wooden toy sword and a pot-lid shield (medieval play-fighting)."""
    p = _base(a, i); hr = (-5.0, 6.2); hl = (5.0, 6.0)
    ang = 105 + (3 * _s(i) if a == 'walk' else 0)
    if a == 'work':
        ang = [200, 160, 110, 60, 90, 130][i]; hr = [(-7, 2.5), (-6.5, 4.5), (-4.5, 8), (0.5, 8), (-3, 6.5), (-5.2, 5.5)][i]; p['lean'] = [-.4, 0, .8, 1.2, .6, 0][i]
        hl = [(5.5, 5.0), (5.5, 5.0), (4.5, 6.0), (4.0, 6.0), (4.5, 6.0), (5.2, 5.0)][i]
    elif a == 'walk': hr = (-5.0, 6.2 + .8 * _s(i)); hl = (5.0, 6.0 - .8 * _s(i))
    items = [Item(1, lambda c, ctx, ang=ang: stick_item(ctx['HR'], ang, 7.5).fn(c, ctx)),
             Item(1.5, lambda c, ctx: lid_shield((ctx['HL'][0] + .6, ctx['HL'][1] - .2), 3.5).fn(c, ctx))]
    p.update(hand_r=hr, hand_l=hl, items=items); return p


def pose_merchant(a, i):
    p = _base(a, i); hr, hl = (-6.0, 6.0), (4.0, 6.6); items = [backpack_item((16, 16 - 5.0))]
    if a == 'work':
        hr = [(-5, 7), (-3, 5), (0, 2.5), (1, 3), (-1, 6), (-5, 7)][i]; hl = (3.2, 5.0)
        cc = [(16 - 5, 16 + 7), (16 - 3, 16 + 5), (16 + 0, 16 + 2), (16 + 1.5, 16 + 3.4), (16 + 2, 16 + 6.5), (16 + 3, 16 + 6.2)][i]
        items.append(coin_item(cc))
    elif a == 'walk': hr = (-6.0, 6.0 + _s(i)); hl = (4.0, 6.6 - .8 * _s(i))
    items.append(Item(2, lambda c, ctx: disc(c, ctx['HL'][0] + 1.4, ctx['HL'][1] + 1.2, 2.0, [P['br1'], P['br2'], P['br3'], P['br4']])))
    p.update(hand_r=hr, hand_l=hl, items=items); return p


def pose_smith(a, i):
    p = _base(a, i); hr, hl = (-6.2, 5.6), (5.0, 7.5); ang = 100
    items = []
    if a == 'work':
        ang = [255, 225, 140, 92, 100, 200][i]; hr = [(-8.5, -2), (-8, 0.5), (-5.0, 6.5), (-3.8, 9.0), (-5, 7.5), (-8.2, 1)][i]
        p['lean'] = [-1.0, -.5, 1.0, 1.8, 1.0, 0][i]; hl = (3.0, 10.5)
        if i in (2, 3):
            items.append(Item(2, lambda c, ctx: [c.px(int(16 + x), int(16 + y), col) for (x, y, col) in ((-1, 14, P['fire4']), (2, 15, P['fire5']), (-3, 15, P['fire3']), (1, 13, P['fire4']), (4, 14, P['fire3']))]))
        items.append(Item(1, lambda c, ctx: [capsule(c, (16 + 1.5, 16 + 12.5), (16 + 7.5, 16 + 13.5), 2.6, [P['fe1'], P['fe2'], P['fe3']])]))
    elif a == 'walk': hr = (-6.2, 5.6 + _s(i)); hl = (5.0, 7.5 - _s(i))
    items.append(Item(1, lambda c, ctx, ang=ang: hammer_item(ctx['HR'], ang, 8.0, 4.4).fn(c, ctx)))
    p.update(hand_r=hr, hand_l=hl, items=items); return p


def pose_builder(a, i):
    p = _base(a, i); items = []
    hr, hl = (-8.2, -1.0), (8.2, -1.0)
    if a == 'work':
        ang = [255, 225, 140, 95, 110, 210][i]; hr = [(-8.5, -2), (-8, 0.5), (-5.0, 6.5), (-3.8, 9.0), (-5, 7.5), (-8.2, 1)][i]; hl = (2.5, 10.0)
        p['lean'] = [-1.0, -.5, 1.0, 1.8, 1.0, 0][i]
        items.append(Item(1, lambda c, ctx: capsule(c, (16 - 9, 16 + 12), (16 + 9, 16 + 12.5), 3.2, WOODR)))
        items.append(Item(1, lambda c, ctx, ang=ang: hammer_item(ctx['HR'], ang, 7.0, 4.0).fn(c, ctx)))
    else:
        if a == 'walk': hr = (-8.2, -1.0 + .6 * _s(i)); hl = (8.2, -1.0 - .6 * _s(i))
        items.append(plank_item((16 - 11, 16 - 1.5 + (.5 * _s(i) if a == 'walk' else 0)), (16 + 11, 16 - 2.5)))
    p.update(hand_r=hr, hand_l=hl, items=items); return p


def pose_priest(a, i):
    """Priest with a prayer book; work = blessing with a raised hand."""
    p = _base(a, i); hr = (-3.0, 5.6); hl = (3.4, 6.2)
    if a == 'work':
        hr = [(-3, 5.6), (-5, 3), (-6.5, -1), (-5.5, -4.5), (-6, -2), (-4, 4)][i]
    elif a == 'walk': hr = (-3.0, 5.6 + .5 * _s(i)); hl = (3.4, 6.2 - .5 * _s(i))
    items = [Item(1.5, lambda c, ctx: book_item((ctx['HL'][0] - .5, ctx['HL'][1] + .6), open_=(a == 'work')).fn(c, ctx))]
    if a == 'work' and i in (3, 4):
        items.append(Item(2, lambda c, ctx: [c.px(int(16 + x), int(16 + y), col) for (x, y, col) in ((-9, -9, P['gold4']), (-12, -6, P['gold3']), (-7, -12, P['gold4']), (-3, -11, P['par5']), (-11, -11, P['gold3']))]))
    p.update(hand_r=hr, hand_l=hl, items=items); return p


POSES = {'farmer': pose_farmer, 'peasant_man': pose_peasant, 'peasant_woman': pose_woman, 'child': pose_child,
         'merchant': pose_merchant, 'blacksmith': pose_smith, 'builder': pose_builder, 'priest': pose_priest}


def draw_civ(name, frame):
    a, i = csplit(frame)
    L = LOOKS[name](); c = Canvas(CELL, CELL); cx = cy = CELL // 2
    if a == 'dead' and i >= 2:
        L2 = dict(L); L2['pants'] = L.get('pants', PANTS)
        render_lying(c, cx, cy + 1, L2, i - 2)
        return c
    pose = POSES[name](a if a != 'dead' else 'idle', i)
    base = _base(a, i)
    if a in ('hurt', 'dead'):
        pose.update({k: v for k, v in base.items() if k in ('bob', 'lean', 'hy', 'foot_l', 'foot_r', 'tx')})
    render_humanoid(c, cx, cy, L, pose)
    if a == 'hurt' and i == 0:
        m = c.a[..., 3] == 255
        c.a[m, :3] = (c.a[m, :3].astype(int) * .6 + 255 * .4).astype(np.uint8)
    return c


def civ_frame(name, frame, variant='a', direction='s'):
    cv = draw_civ(name, frame)
    cv.outline(INK)
    cv = cv.recolor(VARIANTS[variant])
    k = DIR_ROT[direction]
    return cv.rot(k) if k else cv
