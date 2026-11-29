"""Detailed characters built on pk.rig. 32px cell for infantry/civilians, 48px for cavalry and carts.
Frames per unit: idle0-3, walk0-7, attack0-5, hurt0-1, dead0-4 (25).  Directions via raster rotation."""
import math
from .core import *
from .rig import *
from .units import TEAMS, DIR_ROT

CELL = 32
FRAMES = [f'idle{i}' for i in range(4)] + [f'walk{i}' for i in range(8)] + [f'attack{i}' for i in range(6)] + \
         [f'hurt{i}' for i in range(2)] + [f'dead{i}' for i in range(5)]
ACTIONS = {'idle': 4, 'walk': 8, 'attack': 6, 'hurt': 2, 'dead': 5}


def split(frame):
    for a in ACTIONS:
        if frame.startswith(a): return a, int(frame[len(a):])
    raise ValueError(frame)


PANTS = [P['cl1'], P['cl2'], P['cl3']]
MAIL = [P['fe1'], P['fe2'], P['fe3'], P['fe4']]
JERKIN = [P['br1'], P['br2'], P['br3'], P['br4']]
GAMB = [P['cl1'], P['cl2'], P['cl3'], P['par3']]


# ------------------------------------------------------------------ shared pose helpers
def walk_base(i):
    s = math.sin(2 * math.pi * i / 8)
    return dict(bob=-.7 + .9 * abs(s), foot_l=(0.0, 3.6 * s), foot_r=(0.0, -3.6 * s)), s


def idle_base(i):
    s = math.sin(2 * math.pi * i / 4)
    return dict(bob=.35 * s, foot_l=(0, 0), foot_r=(0, 0), hy=.25 * s), s


def hurt_base(i):
    return dict(bob=1.0, lean=[-2.0, -1.0][i], hy=[1.2, .6][i], foot_l=(0, 1.2), foot_r=(0, -.8), tx=[0, 0][i]), i


# ------------------------------------------------------------------ swordsman
def look_swordsman():
    return dict(cloth=MAIL, sleeve=[P['cl1'], P['cl2'], P['cl3'], P['par3']], forearm=[P['br2'], P['br3'], P['br4']], tabard=TEAMR, belt=True, pants=PANTS, bracer=None, pauldron=None,
                head=lambda c, x, y, k: head_nasal(c, x, y, k), collar=[P['fe2'], P['fe3'], P['fe4']], arm=5.6)


def pose_swordsman(a, i):
    if a == 'idle': p, s = idle_base(i); ang, hr, hl = 112 + 1.5 * s, (-6.2, 5.0 + .3 * s), (6.0, 4.2)
    elif a == 'walk': p, s = walk_base(i); ang, hr, hl = 114 + 5 * s, (-6.2, 5.0 + 1.1 * s), (6.0, 4.2 - .9 * s)
    elif a == 'attack':
        ang = [190, 150, 95, 35, 60, 108][i]; hr = [(-9.2, 0.5), (-8.2, 2.8), (-4.6, 8.2), (2.2, 8.4), (-2.4, 6.6), (-6.2, 5.0)][i]
        hl = [(6.0, 3.6), (6.0, 3.4), (5.4, 4.6), (4.8, 5.2), (5.6, 4.6), (6.0, 4.2)][i]
        p = dict(bob=0, lean=[-.6, 0, 1.4, 2.0, 1.0, .2][i], foot_l=[(0, 0), (0, -1), (0, 1.5), (0, 2.2), (0, 1), (0, 0)][i], foot_r=[(0, 0), (0, 1.4), (0, -1.4), (0, -2), (0, -1), (0, 0)][i])
    elif a == 'hurt': p, _ = hurt_base(i); ang, hr, hl = 150, (-7.5, 3.5), (6.5, 3.0)
    else: p = dict(lean=[-2.6, 1.2][min(i, 1)], bob=[1.5, 3.2][min(i, 1)], foot_l=(0, [1.5, -3][min(i, 1)]), foot_r=(0, [-1.5, -2][min(i, 1)]), hy=[1.0, 2.0][min(i, 1)]); ang, hr, hl = [165, 190][min(i, 1)], [(-8.5, 2.5), (-9, 6)][min(i, 1)], [(7.5, 2.0), (7.8, 6.5)][min(i, 1)]
    items = [sword((16 + hr[0], 16 + hr[1] + (p.get('bob', 0) * .5)), ang, 10.5)]
    items[0] = _anchor_sword(hr, ang, p)
    items.append(_shield_at(hl, p, 5.6))
    if a == 'attack' and i in (2, 3): items.append(trail_item((16 + hr[0], 16 + hr[1]), [150, 120][i - 2], [95, 20][i - 2], 8.5))
    p.update(hand_r=hr, hand_l=hl, items=items)
    return p


def _anchor_sword(hr, ang, p, ln=10.5):
    holder = {}

    def fn(c, ctx):
        sword(ctx['HR'], ang, ln).fn(c, ctx)
    return Item(1, fn)


def _shield_at(hl, p, r=5.6, ramp=None, emblem=True):
    def fn(c, ctx):
        h = ctx['HL']
        top_shield((h[0] + .2, h[1] + 1.4), half=r + 1.0, thick=4.0, ang=-16, bulge=2.2, ramp=ramp or TEAMR[:4], boss=True, z=1.5).fn(c, ctx)
    return Item(1.5, fn)


# ------------------------------------------------------------------ spearman / militia (two-handed pole weapons)
def _pole_pose(a, i, back_len=9.0, fwd_len=11.0, kind='spear'):
    R0 = (-5.0, 1.2); base_ang = 98
    if a == 'idle': p, s = idle_base(i); ang, off = base_ang + 1.5 * s, 0.0
    elif a == 'walk': p, s = walk_base(i); ang, off = base_ang + 4 * s, .8 * s
    elif a == 'attack':
        ang = base_ang + [-10, -14, 0, 2, -2, 0][i]; off = [-2.5, -4.0, 2.5, 5.0, 3.0, 0.6][i]
        p = dict(bob=0, lean=[-.8, -1.4, 1.2, 2.2, 1.0, .2][i], foot_l=[(0, 0), (0, -1), (0, 1.8), (0, 2.4), (0, 1), (0, 0)][i], foot_r=[(0, 0), (0, 1.4), (0, -1.6), (0, -2), (0, -1), (0, 0)][i])
    elif a == 'hurt': p, _ = hurt_base(i); ang, off = base_ang + 25, -1.5
    else:
        j = min(i, 1); p = dict(lean=[-2.6, 1.2][j], bob=[1.5, 3.2][j], foot_l=(0, [1.5, -3][j]), foot_r=(0, [-1.5, -2][j]), hy=[1.0, 2.0][j]); ang, off = [140, 170][j], [-1, 0][j]
    d = vec(ang)
    R = (R0[0] + d[0] * off, R0[1] + d[1] * off)
    hr = R; hl = (R[0] + d[0] * 5.0, R[1] + d[1] * 5.0)
    return p, ang, d, R, hr, hl


def pose_spearman(a, i):
    p, ang, d, R, hr, hl = _pole_pose(a, i)
    back = (16 + R[0] - d[0] * 9, 16 + R[1] - d[1] * 9 + p.get('bob', 0) * .5); front = (16 + R[0] + d[0] * 11.5, 16 + R[1] + d[1] * 11.5 + p.get('bob', 0) * .5)
    items = [top_shield((16 + 2.6, 16 - 1.6), half=8.0, thick=4.0, ang=180 + 32, bulge=2.0, ramp=TEAMR[:4], boss=False, z=0), spear_item(back, front, pennon=TEAMR[3])]
    p.update(hand_r=hr, hand_l=hl, items=items)
    return p


def look_spearman():
    return dict(cloth=GAMB, sleeve=GAMB, tabard=None, belt=True, pants=PANTS, bracer=LEATH, collar=TEAMR[:3], head=lambda c, x, y, k: head_kettle(c, x, y, k), arm=5.6, mail=None)


def pose_militia(a, i):
    p, ang, d, R, hr, hl = _pole_pose(a, i)
    back = (16 + R[0] - d[0] * 8, 16 + R[1] - d[1] * 8 + p.get('bob', 0) * .5); front = (16 + R[0] + d[0] * 11.5, 16 + R[1] + d[1] * 11.5 + p.get('bob', 0) * .5)
    items = [top_shield((16 + 2.6, 16 - 1.6), half=7.4, thick=4.0, ang=180 + 32, bulge=2.0, ramp=[P['wood1'], P['wood2'], P['wood3'], P['wood4']], rim=[P['wood1'], P['wood2'], P['wood3'], P['wood4'], P['wood5']], boss=False, z=0), fork_item(back, front)]
    p.update(hand_r=hr, hand_l=hl, items=items)
    return p


def look_militia():
    return dict(cloth=[P['br1'], P['br2'], P['br3'], P['br4']], sleeve=[P['cl1'], P['cl2'], P['cl3']], tabard=None, collar=TEAMR[:3], belt=True, pants=[P['br1'], P['br2'], P['br3']],
                head=lambda c, x, y, k: head_straw(c, x, y, k, band=P['bl2']), arm=5.6)


# ------------------------------------------------------------------ archer
def look_archer():
    return dict(cloth=JERKIN, sleeve=[P['gr0'], P['gr1'], P['gr2'], P['gr3']], forearm=[P['gr0'], P['gr1'], P['gr2']], bracer=[P['br1'], P['br2'], P['br3']], tabard=None, collar=TEAMR[:3], belt=True,
                pants=[P['gr0'], P['gr1'], P['gr2']], head=lambda c, x, y, k: head_hood(c, x, y, k), arm=5.8)


def pose_archer(a, i):
    bow_c = (3.0, 10.3); hl = (2.6, 9.8); hr = (-1.0 + 2.5, 8.0)
    draw = 0.0; shot = False
    if a == 'idle': p, s = idle_base(i); hr = (3.0, 8.5 + .3 * s)
    elif a == 'walk': p, s = walk_base(i); hr = (3.2, 8.5 + 1.0 * s); hl = (2.6, 9.8 - .8 * s)
    elif a == 'attack':
        p = dict(bob=0, lean=[0, .2, .4, .4, -.4, 0][i], foot_l=(0, 0), foot_r=(0, 0))
        hr = [(3.0, 8.4), (1.6, 6.6), (-0.6, 3.6), (-0.8, 3.4), (-2.6, 2.8), (1.5, 7.0)][i]; draw = [0, .5, 1, 1, 0, 0][i]; shot = (i in (4, 5))
        if i == 4: bow_c = (3.0, 10.9)
    elif a == 'hurt': p, _ = hurt_base(i); hr = (3.0, 8.0); bow_c = (3.0, 9.0)
    else:
        j = min(i, 1); p = dict(lean=[-2.6, 1.2][j], bob=[1.5, 3.2][j], foot_l=(0, [1.5, -3][j]), foot_r=(0, [-1.5, -2][j]), hy=[1.0, 2.0][j]); hr = (-6.5, 7.0 + j); hl = (6.5, 5.0 + j); bow_c = (8.0, 8 + 2 * j); shot = True
    handR_abs = (16 + hr[0], 16 + hr[1])
    cur = {'hr': handR_abs}
    items = [quiver_item((16 + 4.2, 16 - 4.0))]

    def bow_fn(c, ctx, bow_c=bow_c, draw=draw, shot=shot):
        hr_ = ctx['HR']; hl_ = ctx['HL']
        bow_item((hl_[0] + 0.4, hl_[1] + .3), draw, hr_, span=8.0, shot=shot).fn(c, ctx)
    items.append(Item(1, bow_fn))
    p.update(hand_r=hr, hand_l=hl, items=items)
    return p


# ------------------------------------------------------------------ crossbowman
def look_crossbow():
    return dict(cloth=[P['fe1'], P['fe2'], P['fe3'], P['cl3']], sleeve=GAMB, forearm=GAMB, tabard=TEAMR, collar=[P['fe2'], P['fe3'], P['fe4']], belt=True, pants=PANTS, bracer=LEATH,
                head=lambda c, x, y, k: head_sallet(c, x, y, k), arm=5.8)


def pose_crossbow(a, i):
    hr = (-1.4, 5.0); hl = (1.6, 11.2)
    shot_phase = 0; recoil = 0.0
    if a == 'idle': p, s = idle_base(i)
    elif a == 'walk': p, s = walk_base(i); hr = (-1.4, 5.0 + .6 * s)
    elif a == 'attack':
        p = dict(bob=0, lean=[0, 0, 0, -.8, 0, .4][i], foot_l=(0, 0), foot_r=(0, 0))
        shot_phase = [0, 0, 1, 1, 1, 1][i]; recoil = [0, 0, 0, 1.4, .6, 0][i]
        if i == 4: hl = (-3.0, 7.5); hr = (-1.4, 5.0)
        if i == 5: hl = (-2.0, 6.5)
    elif a == 'hurt': p, _ = hurt_base(i); hl = (3.0, 8.0)
    else:
        j = min(i, 1); p = dict(lean=[-2.6, 1.2][j], bob=[1.5, 3.2][j], foot_l=(0, [1.5, -3][j]), foot_r=(0, [-1.5, -2][j]), hy=[1.0, 2.0][j]); hr = (-6.5, 7.0 + j); hl = (6.5, 6.0 + j); shot_phase = 1
    items = [crossbow_item((16 - .2, 16 + 3.0), shot_phase, recoil)]
    if a == 'attack' and i == 2: items.append(Item(2, lambda c, ctx: [c.px(15, 16 + 17, P['fire4']), c.px(16, 16 + 18, P['fire5'])]))
    p.update(hand_r=hr, hand_l=hl, items=items)
    return p


UNITS = {
    'militia':     dict(look=look_militia, pose=pose_militia, cell=CELL, title='ополченец'),
    'swordsman':   dict(look=look_swordsman, pose=pose_swordsman, cell=CELL, title='мечник'),
    'spearman':    dict(look=look_spearman, pose=pose_spearman, cell=CELL, title='копейщик'),
    'archer':      dict(look=look_archer, pose=pose_archer, cell=CELL, title='лучник'),
    'crossbowman': dict(look=look_crossbow, pose=pose_crossbow, cell=CELL, title='арбалетчик'),
}


# ------------------------------------------------------------------ death helpers (lying)
def _ground_items(kind):
    def fn(c, cx, cy):
        if kind == 'sword':
            capsule(c, (cx + 9, cy + 9), (cx + 17, cy + 5), 2.0, STEEL); c.px(cx + 9, cy + 9, P['gold3'])
            round_shield((cx - 2, cy + 11), 5.0, TEAMR[:4], z=1).fn(c, {})
        elif kind == 'spear':
            capsule(c, (cx - 12, cy + 10), (cx + 14, cy + 8), 2.0, WOODR); capsule(c, (cx + 11, cy + 8.2), (cx + 15, cy + 8), 2.4, STEEL)
        elif kind == 'fork':
            capsule(c, (cx - 12, cy + 10), (cx + 12, cy + 9), 2.0, WOODR)
            for k in (-2, 0, 2): capsule(c, (cx + 12, cy + 9 + k), (cx + 15, cy + 9 + k), 1.4, STEEL)
        elif kind == 'bow':
            for i in range(-6, 7): c.px(int(cx - 1 + i), int(cy + 11 + (1 - (i / 6) ** 2) * 2.5), P['wood3'])
            c.hline(int(cx - 7), int(cy + 11), 14, P['par3'])
        elif kind == 'xbow':
            capsule(c, (cx - 3, cy + 11), (cx + 11, cy + 11), 2.4, WOODR); capsule(c, (cx + 8, cy + 8), (cx + 8, cy + 14), 1.6, STEEL)
    return fn


GROUND = {'swordsman': 'sword', 'spearman': 'spear', 'militia': 'fork', 'archer': 'bow', 'crossbowman': 'xbow'}


def draw_unit(name, frame):
    spec = UNITS[name]; L = spec['look'](); a, i = split(frame)
    c = Canvas(CELL, CELL); cx = cy = CELL // 2
    if a == 'dead' and i >= 2:
        render_lying(c, cx, cy + 1, L, i - 2, _ground_items(GROUND[name]))
        return c
    pose = spec['pose'](a, i)
    render_humanoid(c, cx, cy, L, pose)
    if a == 'hurt' and i == 0:
        m = c.a[..., 3] == 255
        c.a[m, :3] = (c.a[m, :3].astype(int) * .6 + 255 * .4).astype(np.uint8)
    return c


def unit_frame(name, frame, team='blue', direction='s'):
    cv = draw_unit(name, frame)
    cv.outline(INK)
    cv = cv.recolor(TEAMS.get(team, {}))
    k = DIR_ROT[direction]
    return cv.rot(k) if k else cv
