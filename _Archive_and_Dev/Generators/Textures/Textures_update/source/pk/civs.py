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
WORK_NAMES = {'farmer': 'вспашка мотыгой', 'peasant_man': 'подъём мешка', 'peasant_woman': 'сбор в корзину', 'child': 'игра с мячом',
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

# ------------------------------------------------------------------ clothing details
CASSOCK = [rgb('#34343c'), rgb('#4a4a55'), rgb('#62626f'), rgb('#7e7e8d')]       # dark priest's cassock
LINEN = [rgb('#8f96ab'), rgb('#b9bfd0'), rgb('#dde1ec'), rgb('#f4f6fb')]         # white surplice
GREYH = [rgb('#5e5e6a'), rgb('#8a8a98'), rgb('#b4b4c0'), rgb('#dcdce6')]         # grey hair / beard
LEATHER = [P['br1'], P['br2'], P['br3'], P['br4']]


def _p(c, x, y, col): c.px(int(round(x)), int(round(y)), col)


def d_farmer(c, tx, ty, k):
    for sx in (-3.3, 3.3):                                                       # suspenders with buttons
        c.vline(int(round(tx + sx * k)), int(round(ty - 3.2 * k)), int(7 * k), P['br2'])
        _p(c, tx + sx * k, ty + 2.6 * k, P['gold3'])
    c.rect(int(round(tx + 2.4 * k)), int(round(ty + .2 * k)), 3, 3, P['gr2'])      # green patch + stitches
    for (ox, oy) in ((2, 0), (4, 0), (2, 2), (4, 2)): _p(c, tx + ox * k + .4, ty + oy * k + .2, P['par4'])
    _p(c, tx - 4.2 * k, ty + 1.4 * k, P['cl1']); _p(c, tx - 3.4 * k, ty + 1.8 * k, P['cl1'])   # worn stains


def d_peasant(c, tx, ty, k):
    for n_, yy in enumerate(range(int(round(ty - .4 * k)), int(round(ty + 5.6 * k)), 3)):   # laced vest
        _p(c, tx - 1, yy, P['par4']); _p(c, tx + 1, yy, P['par4']); _p(c, tx, yy + 1, P['par3'])
    c.hline(int(round(tx - 3.4 * k)), int(round(ty - 1.4 * k)), 7, P['par4'])      # shirt neckline
    c.rect(int(round(tx + 3.8 * k)), int(round(ty + 3.8 * k)), 3, 3, LEATHER[1]); c.hline(int(round(tx + 3.8 * k)), int(round(ty + 3.8 * k)), 3, LEATHER[3]); _p(c, tx + 5 * k, ty + 4.8 * k, P['gold3'])


def d_woman(c, tx, ty, k):
    c.rect(int(round(tx - 3.0 * k)), int(round(ty + 3.8 * k)), 3, 3, P['par1'])    # apron pocket + stitching
    c.hline(int(round(tx - 3.0 * k)), int(round(ty + 3.8 * k)), 3, P['par5'])
    for xx in (-3, -1): _p(c, tx + xx * k, ty + 6.0 * k, P['par0'])
    for n_ in range(3):                                                           # bodice lacing
        yy = ty - 2.6 * k + n_ * 1.3 * k
        _p(c, tx - 1, yy, P['par5']); _p(c, tx + 1, yy, P['par5'])
    c.hline(int(round(tx - 3.2 * k)), int(round(ty + 1.2 * k)), 7, P['par5'])      # waist ties
    _p(c, tx + 4.2 * k, ty + 1.8 * k, P['par5']); _p(c, tx + 5.0 * k, ty + 2.6 * k, P['par5'])


def d_child(c, tx, ty, k):
    yb = int(round(ty + 2.6 * k))
    c.hline(int(round(tx - 5 * k)), yb, int(10 * k), P['br2']); c.hline(int(round(tx - 5 * k)), yb + 1, int(10 * k), P['br1'])   # rope belt
    _p(c, tx + 2 * k, yb + 2, P['br2']); _p(c, tx + 2 * k, yb + 3, P['br1'])
    c.rect(int(round(tx - 3.6 * k)), int(round(ty - .4 * k)), 2, 2, P['par3']); _p(c, tx - 3.6 * k, ty - .4 * k, P['par5'])      # patch


def d_merchant(c, tx, ty, k):
    for sx in (-1.8, 1.8):                                                       # gold trim down the coat front
        c.vline(int(round(tx + sx * k)), int(round(ty - 2.8 * k)), int(8.4 * k), P['gold2'])
    for n_ in range(4): _p(c, tx, ty - 2.0 * k + n_ * 1.9 * k, P['gold4'] if n_ % 2 else P['gold3'])   # buttons
    for n_ in range(6): _p(c, tx - 3.5 * k + n_ * .9 * k, ty - 2.4 * k + n_ * .75 * k, P['gold3'])          # gold chain
    ell(c, tx + 1.4 * k, ty + 2.0 * k, 1.5 * k, 1.5 * k, [P['gold1'], P['gold2'], P['gold3'], P['gold4']])   # medallion
    ell(c, tx - 5.0 * k, ty + 4.6 * k, 2.0 * k, 1.7 * k, LEATHER)                   # coin purse
    _p(c, tx - 5.0 * k, ty + 3.0 * k, P['gold3'])
    c.hline(int(round(tx - 6.5 * k)), int(round(ty + 6.0 * k)), int(13 * k), P['gold2'])                      # embroidered hem


def d_smith(c, tx, ty, k):
    for sx in (-3.2, 3.2):                                                       # apron straps with rivets
        c.vline(int(round(tx + sx * k)), int(round(ty - 4.0 * k)), int(3.2 * k), LEATHER[1]); _p(c, tx + sx * k, ty - 1.0 * k, P['fe5'])
    c.rect(int(round(tx - 2.4 * k)), int(round(ty + 3.4 * k)), 5, 3, LEATHER[1]); c.hline(int(round(tx - 2.4 * k)), int(round(ty + 3.4 * k)), 5, LEATHER[3])   # pocket
    _p(c, tx - 2.4 * k, ty + 6.0 * k, P['fe5']); _p(c, tx + 2.4 * k, ty + 6.0 * k, P['fe5'])
    c.vline(int(round(tx - 5.0 * k)), int(round(ty + 2.4 * k)), 5, P['fe3']); c.rect(int(round(tx - 6.0 * k)), int(round(ty + 6.4 * k)), 3, 1, P['fe4'])   # tongs on the belt
    for (ox, oy) in ((-3, -3), (2, -2), (4, 1), (-4, 1)): _p(c, tx + ox * k, ty + oy * k, P['fe1'])            # soot


def d_builder(c, tx, ty, k):
    for sx in (-3.3, 3.3):                                                       # suspenders
        c.vline(int(round(tx + sx * k)), int(round(ty - 3.2 * k)), int(6.4 * k), P['br2'])
    c.rect(int(round(tx - 6.0 * k)), int(round(ty + 3.6 * k)), 3, 3, LEATHER[1]); c.hline(int(round(tx - 6.0 * k)), int(round(ty + 3.6 * k)), 3, LEATHER[3])   # nail pouch
    for xx in (-5.6, -4.6): _p(c, tx + xx * k, ty + 3.0 * k, P['fe5'])
    c.vline(int(round(tx + 5.0 * k)), int(round(ty + 3.0 * k)), 4, P['wood3']); c.hline(int(round(tx + 4.0 * k)), int(round(ty + 3.0 * k)), 3, P['fe4'])   # hammer loop
    for (ox, oy) in ((-2, -2), (1, -1), (3, 1), (-3, 1)): _p(c, tx + ox * k, ty + oy * k, P['par5'])           # sawdust


def d_priest(c, tx, ty, k):
    ell(c, tx, ty - .6 * k, 6.4 * k, 3.5 * k, LINEN)                              # white surplice over the shoulders
    yb = int(round(ty + 3.4 * k))                                                 # rope cord
    for xx in range(int(round(tx - 5.6 * k)), int(round(tx + 5.6 * k)) + 1): c.px(xx, yb, LINEN[2] if xx % 2 else LINEN[1])
    c.vline(int(round(tx + 3.6 * k)), yb + 1, 4, LINEN[2]); _p(c, tx + 3.6 * k, yb + 5, LINEN[1])
    y0, y1 = int(round(ty - 3.4 * k)), int(round(ty + 9.4 * k))                   # stole in the team colour
    for yy in range(y0, y1 + 1):
        c.px(int(round(tx - 2)), yy, P['gold3']); c.px(int(round(tx + 2)), yy, P['gold2'])
        c.px(int(round(tx - 1)), yy, TEAMR[2]); c.px(int(round(tx)), yy, TEAMR[3]); c.px(int(round(tx + 1)), yy, TEAMR[1])
    c.hline(int(round(tx - 2)), y1 + 1, 5, P['gold3'])
    for xx in (-2, 0, 2): _p(c, tx + xx, y1 + 2, P['gold2'])                      # fringe
    for yy in (int(round(ty + 6.6 * k)),): _p(c, tx, yy, P['gold4']); _p(c, tx - 1, yy, P['gold3']); _p(c, tx + 1, yy, P['gold3']); _p(c, tx, yy - 1, P['gold3']); _p(c, tx, yy + 1, P['gold3'])
    _p(c, tx, ty - 2.2 * k, P['gold4']); _p(c, tx, ty - 1.2 * k, P['gold3']); _p(c, tx - 1, ty - 1.7 * k, P['gold3']); _p(c, tx + 1, ty - 1.7 * k, P['gold3'])   # pectoral cross


def lying_priest(c, cx, cy, k):
    for xx in range(int(cx - 5), int(cx + 6)):
        c.px(xx, int(cy), TEAMR[3]); c.px(xx, int(cy + 1), TEAMR[2]); c.px(xx, int(cy - 1), P['gold3']); c.px(xx, int(cy + 2), P['gold2'])
    _p(c, cx - 1, cy - 3, P['gold4'])


def head_priest(c, hx, hy, k):
    disc(c, hx, hy, 4.8 * k, GREYH)                                               # grey hair at the sides / back
    ell(c, hx, hy + 1.1 * k, 4.0 * k, 3.7 * k, SKIN, ink=False)                    # face
    ell(c, hx, hy - 2.0 * k, 3.1 * k, 1.9 * k, TEAMR[:4], ink=False)              # small zucchetto cap on the crown
    _p(c, hx - 1.3 * k, hy - 2.4 * k, TEAMR[4])
    _p(c, hx - 1.4 * k, hy + 1.2 * k, INK); _p(c, hx + 1.3 * k, hy + 1.2 * k, INK)
    c.hline(int(round(hx - 2.2 * k)), int(round(hy + .2 * k)), 2, GREYH[3]); c.hline(int(round(hx + .6 * k)), int(round(hy + .2 * k)), 2, GREYH[3])   # brows
    _p(c, hx - .5 * k, hy + 3.4 * k, GREYH[3]); _p(c, hx + .5 * k, hy + 3.4 * k, GREYH[2])       # chin tuft


def book_item():
    def fn(c, ctx):
        hx, hy = ctx['HL']; x0, y0 = int(round(hx - 2)), int(round(hy - 4))
        for yy in range(y0 - 1, y0 + 7):
            for xx in range(x0 - 1, x0 + 6): c.px(xx, yy, INK)
        for yy in range(y0, y0 + 6):
            for xx in range(x0, x0 + 5): c.px(xx, yy, P['br2'] if xx < x0 + 4 else P['par4'])
        c.hline(x0, y0, 4, P['br3']); c.vline(x0, y0, 6, P['br1'])
        c.px(x0 + 2, y0 + 2, P['gold4']); c.px(x0 + 1, y0 + 2, P['gold3']); c.px(x0 + 3, y0 + 2, P['gold3']); c.px(x0 + 2, y0 + 1, P['gold3']); c.px(x0 + 2, y0 + 3, P['gold3'])
    return Item(1, fn)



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
def L_farmer(): return dict(cloth=CLOTH_TAN, sleeve=CLOTH_TAN, bracer=[P['par2'], P['par3'], P['par4']], collar=TEAMR[:3], belt=True, pants=[P['gr0'], P['gr1'], P['gr2']], legwrap=P['br2'], detail=d_farmer, head=lambda c, x, y, k: head_straw(c, x, y, k, band=P['br2']), arm=5.6)
def L_peasant(): return dict(cloth=[P['br1'], P['br2'], P['br3'], P['br4']], sleeve=CLOTH_TAN, bracer=[P['par3'], P['par4'], P['par5']], tabard=TEAMR, belt=True, pants=[P['br1'], P['br2'], P['br3']], legwrap=P['par2'], detail=d_peasant, head=lambda c, x, y, k: head_bare(c, x, y, k, HAIR), arm=5.6)
def L_woman(): return dict(cloth=[P['par1'], P['par2'], P['par3'], P['par4']], sleeve=[P['par2'], P['par3'], P['par4']], bracer=[P['par4'], P['par5'], P['par5']], collar=[P['par3'], P['par4'], P['par5']], skirt=TEAMR[:4], hem=[P['par5'], P['par3']], apron=[P['par2'], P['par3'], P['par4'], P['par5']], belt=False, detail=d_woman, head=lambda c, x, y, k: head_scarf(c, x, y, k, TEAMR[:4]), arm=5.4)
def L_child(): return dict(cloth=TEAMR[:4], sleeve=TEAMR[:4], bracer=[P['par3'], P['par4'], P['par5']], collar=[P['par3'], P['par4'], P['par5']], belt=False, pants=[P['br1'], P['br2'], P['br3']], legwrap=P['br3'], detail=d_child, head=lambda c, x, y, k: head_bare(c, x, y, k, [P['hr2'], P['hr3'], P['sd2'], P['sd3']]), arm=5.4, k=.74, sw=6.4, hk=1.12)
def L_merchant(): return dict(cloth=MERCH, sleeve=MERCH, bracer=[P['gold1'], P['gold2'], P['gold3']], collar=[P['par2'], P['par4'], P['par5']], belt=True, pants=[P['fe1'], P['fe1'], P['fe2']], detail=d_merchant, head=lambda c, x, y, k: head_wide(c, x, y, k, [MERCH[0], MERCH[1], MERCH[2], MERCH[3]]), arm=5.6)
def L_smith(): return dict(cloth=[P['fe1'], P['fe2'], P['fe3'], P['fe3']], sleeve=[P['sk1'], P['sk2'], P['sk3']], bracer=LEATHER[:3], apron=[P['br1'], P['br2'], P['br3'], P['br4']], belt=True, pants=[P['fe1'], P['fe1'], P['fe2']], legwrap=P['br2'], detail=d_smith, head=lambda c, x, y, k: head_bald(c, x, y, k), arm=5.8, sw=6.8)
def L_builder(): return dict(cloth=CLOTH_TAN, sleeve=CLOTH_TAN, bracer=[P['br1'], P['br2'], P['br3']], belt=True, tabard=None, collar=TEAMR[:3], pants=[P['br1'], P['br2'], P['br3']], legwrap=P['br4'], detail=d_builder, head=lambda c, x, y, k: head_cap(c, x, y, k, TEAMR[:4]), arm=5.6)
def L_priest(): return dict(cloth=CASSOCK, sleeve=LINEN, forearm=LINEN, bracer=[P['gold2'], P['gold3'], P['gold4']], skirt=CASSOCK, hem=[P['gold3'], TEAMR[2]], pants=CASSOCK, belt=False, detail=d_priest, lying=lying_priest, head=head_priest, arm=5.6)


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
    p = _base(a, i); hr = (-5.0, 5.4); hl = (5.0, 5.4); items = []
    if a == 'work':
        by = [9.0, 3.5, -.5, 4.0, 9.0, 9.5][i]; bx = [7.5, 7.7, 7.9, 7.7, 7.5, 7.3][i]
        hl = (bx - 1.5, max(by - 2.5, 4.5)); items = [ball_item((16 + bx, 16 + by), 2.4)]
    elif a == 'walk': hr = (-5.0, 5.4 + .8 * _s(i)); hl = (5.0, 5.4 - .8 * _s(i))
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
    p = _base(a, i); hr = (-6.8, 5.5); hl = (5.8, 5.0)
    if a == 'work':
        hl = [(6, 4), (7, 1), (7, -3), (7.5, -5.5), (7, -3), (6, 2)][i]
    elif a == 'walk': hl = (5.8, 5.0 - .8 * _s(i))
    items = [staff_item((16 - 6.8, 16 - 9.0), (16 - 6.9, 16 + 10.0), top='cross'), book_item()]
    if a == 'work' and i in (3, 4):
        items.append(Item(2, lambda c, ctx: [c.px(int(16 + x), int(16 + y), P['gold4']) for (x, y) in ((8, -9), (11, -7), (5, -11), (13, -10))]))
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
