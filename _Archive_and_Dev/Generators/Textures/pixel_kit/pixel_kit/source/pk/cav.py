"""Horse rig, light/heavy cavalry and supply cart. 48px cell, facing SOUTH."""
import math
from .core import *
from .rig import *
from .chars import split, ACTIONS, FRAMES, MAIL, GAMB, PANTS, JERKIN, look_swordsman, _ground_items
from .units import TEAMS, DIR_ROT

CELL = 48
COAT = [P['br1'], P['br2'], P['br3'], P['br4']]
COAT_DARK = [P['hr1'], P['br1'], P['br2'], P['br3']]


def horse(c, cx, cy, i, a, coat=COAT, bard=None, mane=None, lunge=0.0, tail_flick=0.0, stumble=0.0, head_up=0.0, draft=False):
    """Draw a horse facing south, centred at (cx, cy). i = frame index within action a."""
    mane = mane or [P['hr1'], P['hr1'], P['hr2'], P['hr2']]
    ph = 2 * math.pi * (i % 8) / 8 if a in ('walk', 'attack') else 0.0
    sw = 4.2 * math.sin(ph) if a == 'walk' else (2.4 * math.sin(ph) if a == 'attack' else 0.0)
    if stumble: sw = -stumble
    breath = .35 * math.sin(2 * math.pi * i / 4) if a == 'idle' else 0.0
    bob = (.7 * abs(math.sin(ph)) if a == 'walk' else 0.0) - .0
    cy = cy - bob + lunge
    rx = 6.8 + breath * .5; ry = 11.4
    c.ellipse(cx + 1.4, cy + 2.5, 8.6, 15.5, (0, 0, 0, 55))
    # legs (drawn first, they poke out from the flanks)
    legs = [(-1, 7.2, sw), (1, 7.2, -sw), (-1, -7.4, -sw), (1, -7.4, sw)]
    for side, hy_, s_ in legs:
        hip = (cx + side * 4.4, cy + hy_)
        hoof = (cx + side * 6.4, cy + hy_ + s_ + (1.4 if hy_ > 0 else -0.8))
        capsule(c, hip, hoof, 3.0, coat)
        ell(c, hoof[0], hoof[1] + 1.2, 1.9, 1.7, [P['fe1'], P['fe1'], P['fe2']])
    # tail
    tx = cx + 2.2 * math.sin(ph + 1) * (1 if a in ('walk', 'attack') else 0) + tail_flick
    for t in range(4):
        u = t / 3
        ell(c, cx + (tx - cx) * u, cy - 11 - 1.8 * t, 2.0 - u * .4, 2.2, [mane[0], mane[1], mane[2], mane[3]], ink=(t == 3))
    # body
    ell(c, cx, cy, rx, ry, coat)
    ell(c, cx, cy + 5, rx - .8, 4.2, [coat[1], coat[2], coat[3]], ink=False)           # chest highlight
    ell(c, cx - .2, cy - 6, rx - .7, 4.0, [coat[0], coat[1], coat[2]], ink=False)         # haunch
    c.vline(int(cx), int(cy - 8), 16, coat[1])
    # neck + head
    hb = (-1.6 * head_up) + (1.0 * math.sin(ph * 2) * .5 if a == 'walk' else 0) + breath
    neck0 = (cx, cy + 9.2); neck1 = (cx, cy + 15.4 + hb)
    capsule(c, neck0, neck1, 5.4, coat)
    capsule(c, (cx, cy + 9.0), (cx, cy + 15.0 + hb), 2.0, mane, ink=False)                  # mane
    ell(c, cx, cy + 19.3 + hb, 3.3, 4.4, [coat[1], coat[2], coat[3], coat[3]])
    ell(c, cx, cy + 22.2 + hb, 2.3, 1.7, [P['hr1'], P['br1'], P['br2']], ink=False)        # muzzle
    for sx_ in (-1, 1):
        c.px(int(cx + sx_ * 1.7), int(cy + 18.4 + hb), INK)                              # eyes
        capsule(c, (cx + sx_ * 2.2, cy + 15.6 + hb), (cx + sx_ * 2.6, cy + 14.2 + hb), 1.7, coat, ink=True)   # ears
    if bard:
        ell(c, cx, cy + 1.5, rx + .4, 8.2, bard, ink=True)
        c.hline(int(cx - 6), int(cy - 3), 12, bard[3]); c.hline(int(cx - 6), int(cy + 5), 12, bard[0])
        c.vline(int(cx), int(cy - 5), 12, STEEL[3]); c.hline(int(cx - 2), int(cy + 1), 5, P['gold3'])
        ell(c, cx, cy + 19.0 + hb, 3.0, 3.2, [STEEL[1], STEEL[2], STEEL[3], STEEL[4]], ink=False)       # chamfron
        c.px(int(cx), int(cy + 17.8 + hb), P['gold3'])
    else:
        ell(c, cx, cy + 1.5, 4.4, 2.6, [P['br1'], P['br2'], P['br3']], ink=True)         # saddle blanket / saddle
        c.hline(int(cx - 3), int(cy + 1), 6, P['gold1'])


def rider_look(heavy):
    if heavy:
        return dict(cloth=[P['fe1'], P['fe2'], P['fe3'], P['fe4']], sleeve=MAIL, forearm=[P['fe2'], P['fe3'], P['fe4']], tabard=TEAMR, belt=True, pants=[P['fe1'], P['fe2'], P['fe3']],
                    pauldron=[P['fe2'], P['fe3'], P['fe4'], P['fe5']], collar=[P['fe3'], P['fe4']], head=lambda c, x, y, k: head_great(c, x, y, k, plume=[TEAMR[3], TEAMR[4], TEAMR[2]]), arm=5.8)
    return dict(cloth=[P['br2'], P['br3'], P['br4'], P['cl3']], sleeve=[P['cl1'], P['cl2'], P['cl3']], tabard=None, collar=TEAMR[:3], belt=True, pants=[P['br1'], P['br2'], P['br3']],
                head=lambda c, x, y, k: head_cap(c, x, y, k, [P['fe2'], P['fe3'], P['fe4'], P['fe5']]), arm=5.6)


def _rider_pose(heavy, a, i):
    seat = dict(seated=True, no_shadow=True, foot_l=(0, 0), foot_r=(0, 0))
    hr = (-6.2, 4.5); hl = (6.0, 3.6)
    if heavy:
        # couched lance: butt under the right arm, tip far ahead
        ang = 93; off = 0.0
        if a == 'attack': off = [-3, -4.5, 1.5, 4.0, 2.0, 0.0][i]; ang = 93 + [-6, -9, 2, 0, -2, 0][i]
        elif a == 'hurt': off = -1; ang = 110
        d = vec(ang); R = (-6.0 + d[0] * off, 2.0 + d[1] * off)
        back = (24 + R[0] - d[0] * 6, 24 + R[1] - d[1] * 6); front = (24 + R[0] + d[0] * 17, 24 + R[1] + d[1] * 17)
        hr = R; hl = (4.8, 5.4)
        items = [spear_item(back, front, tip_len=5.5, pennon=TEAMR[3]), Item(1.5, lambda c, ctx: kite_shield((ctx['HL'][0] + 1.0, ctx['HL'][1] + 1.2), 100, 8.2, 13.0, TEAMR[:4]).fn(c, ctx))]
    else:
        ang = [112, 112][0]
        if a == 'attack':
            ang = [190, 150, 95, 35, 60, 108][i]; hr = [(-9.2, 0.5), (-8.2, 2.8), (-4.6, 8.2), (2.2, 8.4), (-2.4, 6.6), (-6.2, 5.0)][i]
        elif a == 'walk': ang = 114 + 4 * math.sin(2 * math.pi * i / 8)
        elif a == 'hurt': ang = 150
        items = [Item(1, lambda c, ctx, ang=ang: sword(ctx['HR'], ang, 11, ramp=[P['fe3'], P['fe4'], P['fe5'], P['fe6']]).fn(c, ctx))]
        if a == 'attack' and i in (2, 3): items.append(trail_item((24 + hr[0], 24 + hr[1]), [150, 120][i - 2], [95, 20][i - 2], 9))
        hl = (6.4, 4.2)
    p = dict(seat); p.update(hand_r=hr, hand_l=hl, items=items)
    p['lean'] = {'attack': [-.5, -.8, 1.2, 1.8, .8, 0][i] if a == 'attack' else 0}.get('attack', 0) if a == 'attack' else (-1.5 if a == 'hurt' else 0)
    return p


def _lying_rider(c, cx, cy, heavy, stage):
    L = rider_look(heavy)
    render_lying(c, cx, cy, L, stage)


EXTRA = {}          # name -> draw(frame) for additional riders (registered by pk.rus)


def draw_cav(name, frame):
    if name in EXTRA: return EXTRA[name](frame)
    heavy = name == 'heavy_cavalry'
    a, i = split(frame)
    c = Canvas(CELL, CELL); cx = cy = CELL // 2
    bard = TEAMR[:4] if heavy else None
    coat = COAT if heavy else [P['br2'], P['br3'], P['br4'], P['cl3']]
    if a == 'dead' and i >= 2:
        h = Canvas(CELL, CELL)
        horse(h, cx, cy, 0, 'dead', coat, bard, stumble=0)
        h = h.rot(1)
        c.blit(h, 0, 6)
        _lying_rider(c, cx + 2, cy - 12, heavy, i - 2)
        return c
    st = 0.0; hu = 0.0; lunge = 0.0
    if a == 'dead': st = [3.5, 5.5][min(i, 1)]; hu = 1.0
    if a == 'attack': lunge = [-.4, -.6, .8, 1.2, .6, 0][i]; hu = [.2, .6, 0, 0, 0, 0][i]
    if a == 'hurt': lunge = -1.2; hu = 1.5
    horse(c, cx, cy, i, a if a in ('idle', 'walk', 'attack') else 'idle', coat, bard, lunge=lunge, stumble=st, head_up=hu)
    pose = _rider_pose(heavy, a if a != 'dead' else 'hurt', i if a != 'dead' else 0)
    if a == 'dead':
        pose['lean'] = [-2.5, 1.0][min(i, 1)]
    render_humanoid(c, cx, cy - 1.0 + lunge, rider_look(heavy), pose)
    if a == 'hurt' and i == 0:
        m = c.a[..., 3] == 255
        c.a[m, :3] = (c.a[m, :3].astype(int) * .6 + 255 * .4).astype(np.uint8)
    return c


# ------------------------------------------------------------------ supply cart
def _wheel(c, x, y, ph):
    c.rect(x - 1, y - 8, 6, 17, INK); c.rect(x, y - 7, 4, 15, P['wood2'])
    for k in range(-7, 8):
        if (k + ph) % 5 == 0: c.hline(x, y + k, 4, P['wood5'])
        elif (k + ph) % 5 == 2: c.hline(x, y + k, 4, P['wood1'])
    c.vline(x + 1, y - 7, 15, P['fe2']); c.vline(x + 2, y - 7, 15, P['fe1'])


def draw_cart(frame, loaded=True):
    a, i = split(frame)
    c = Canvas(CELL, CELL); cx = 24
    ph = 0 if a != 'walk' else i * 2
    if a == 'dead' and i >= 2:
        c.ellipse(24, 26, 17, 18, (0, 0, 0, 50))
        c.rect(9, 7, 26, 22, INK); c.rect(10, 8, 24, 20, [P['wood1'], P['wood2'], P['wood2'], P['wood2']][i - 2])
        for y in range(9, 28, 4): c.hline(10, y, 24, P['wood1'])
        c.rect(30, 14, 12, 4, INK); c.rect(31, 15, 10, 2, P['wood3']); disc(c, 8, 14, 4, WOODR)
        for (x, y) in ((14, 32), (22, 36), (30, 31)): ell(c, x, y, 4, 3, [P['sd1'], P['sd2'], P['sd3'], P['sd4']])
        h = Canvas(CELL, CELL); horse(h, 24, 24, 0, 'dead', COAT_DARK); h = h.rot(1); c.blit(h.crop(0, 0, 48, 48), 0, 12)
        return c
    stumble = [2.0, 4.0][i] if a == 'dead' else 0.0
    h = Canvas(CELL, CELL)
    horse(h, 24, 24, i, 'walk' if a == 'walk' else 'idle', COAT_DARK, None, stumble=stumble, draft=True)
    h.rect(18, 20, 12, 4, TEAMR[2]); h.hline(18, 20, 12, TEAMR[3]); h.hline(18, 23, 12, TEAMR[1])
    c.blit(h.crop(0, 0, 48, 36), 0, 12)                          # horse in front (south), cart behind
    c.rect(19, 18, 2, 12, INK); c.rect(27, 18, 2, 12, INK); c.vline(19, 18, 12, P['wood4']); c.vline(28, 18, 12, P['wood3'])
    for x in (6, 37): _wheel(c, x, 10, ph)
    c.rect(12, 9, 24, 2, INK)
    b = int(round(-.8 * abs(math.sin(2 * math.pi * i / 8)))) if a == 'walk' else 0
    c.rect(10, 0 + b + 1, 28, 24, INK); c.rect(11, 1 + b + 1, 26, 22, P['wood3'])
    for y in range(3 + b, 23 + b, 4): c.hline(11, y, 26, P['wood2'])
    c.vline(11, 2 + b, 22, P['wood1']); c.vline(36, 2 + b, 22, P['wood1']); c.hline(11, 2 + b, 26, P['wood5'])
    if loaded:
        for (x, y, col) in ((18, 9, [P['sd1'], P['sd2'], P['sd3'], P['sd4']]), (26, 10, [P['sd1'], P['sd2'], P['sd3'], P['sd4']]), (21, 15, [P['sd1'], P['sd2'], P['sd3'], P['sd4']])):
            ell(c, x, y + b, 4.4, 3.6, col); c.hline(x - 2, y - 2 + b, 4, P['gold1'])
        c.rect(29, 12 + b, 7, 7, INK); c.rect(30, 13 + b, 5, 5, P['wood4']); c.line(30, 13 + b, 34, 17 + b, P['wood2'])
        c.rect(12, 3 + b, 24, 4, TEAMR[2]); c.hline(12, 3 + b, 24, TEAMR[3]); c.hline(12, 6 + b, 24, TEAMR[1])
    else:
        rng = random.Random(4)
        for _ in range(16): c.px(rng.randrange(12, 36), 4 + rng.randrange(0, 18) + b, P['sd2'])
    drv = Canvas(CELL, CELL)
    L = dict(cloth=TEAMR[:4], sleeve=TEAMR[:4], tabard=None, belt=False, pants=PANTS, head=lambda c_, x, y, k: head_cap(c_, x, y, k, [P['cl1'], P['cl2'], P['cl3'], P['par3']]), arm=5.4, k=.82, sw=6.0)
    ph_ = math.sin(2 * math.pi * i / 8) if a == 'walk' else 0
    render_humanoid(drv, 24, 15 + b, L, dict(seated=True, no_shadow=True, hand_r=(-4, 9.5 + 1.0 * ph_), hand_l=(4, 9.5 - 1.0 * ph_), items=[], bob=0))
    c.blit(drv, 0, 0)
    c.line(21, 24 + b, 20, 31, P['par3']); c.line(27, 24 + b, 28, 31, P['par3'])
    return c


CAV = {'light_cavalry': dict(cell=CELL, title='лёгкая конница'), 'heavy_cavalry': dict(cell=CELL, title='тяжёлая конница')}
CARTS = {'supply_cart': dict(cell=CELL, title='повозка с припасами', loaded=True), 'supply_cart_empty': dict(cell=CELL, title='пустая повозка', loaded=False)}


def unit_frame(name, frame, team='blue', direction='s'):
    cv = draw_cart(frame, CARTS[name]['loaded']) if name in CARTS else draw_cav(name, frame)
    cv.outline(INK)
    cv = cv.recolor(TEAMS.get(team, {}))
    k = DIR_ROT[direction]
    return cv.rot(k) if k else cv
