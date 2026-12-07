"""Units for the Vladimir campaign (Kievan Rus, 10th-11th c.): Varangian, Rus horse archer, Dobrynya Nikitich,
Pecheneg / Bulgar / Khazar / Byzantine troops. Built on the same rig, same 25-frame sets and 4 directions,
registered into chars.UNITS / cav so the build treats them like every other unit."""
import math
from .core import *
from .rig import *
from . import chars as CH
from . import cav as CVY
from .cav import horse, COAT, CELL as CAVCELL

CK = 32
MAIL = CH.MAIL
RED = [P['rd0'], P['rd1'], P['rd2'], P['rd3'], P['rd4']]
GOLDR = [P['gold1'], P['gold2'], P['gold3'], P['gold4']]
PURP = [rgb('#2a1236'), rgb('#431f56'), rgb('#5c2d74'), rgb('#7a4694'), rgb('#a878c8')]
GREEN = [rgb('#12301a'), rgb('#1d5a2a'), rgb('#27803a'), rgb('#38a04a'), rgb('#6ac47a')]
BLUEK = [rgb('#102a4a'), rgb('#1a4678'), rgb('#2868a8'), rgb('#4890d0'), rgb('#9ac8f0')]
OCHRE = [rgb('#4a3410'), rgb('#6a4a1a'), rgb('#8a6428'), rgb('#b08838'), rgb('#d0a85a')]
FUR = [rgb('#2a1c12'), rgb('#4a3422'), rgb('#6e5236'), rgb('#98764e')]
GREYH = [rgb('#6a6a74'), rgb('#9a9aa6'), rgb('#c4c4cc'), rgb('#e6e6ee')]
BLOND = [rgb('#7a5a22'), rgb('#a8802e'), rgb('#d0a848'), rgb('#e8c868')]
GREY = [rgb('#5a5a5a'), rgb('#8a8a8a'), rgb('#b8b8b8'), rgb('#e0e0e0')]


# ------------------------------------------------------------------ new head types
def _beard(c, hx, hy, k, ramp, long=False):
    ell(c, hx, hy + 3.4 * k, 3.6 * k, 2.8 * k + (2.0 * k if long else 0), ramp, ink=False)
    c.hline(int(hx - 1.5 * k), int(round(hy + 2.4 * k)), int(3 * k), SKIN[1])                  # mouth gap


def head_varangian(c, hx, hy, k):
    ell(c, hx, hy + 1.6 * k, 4.9 * k, 4.4 * k, SKIN)
    _beard(c, hx, hy, k, BLOND, long=True)
    c.px(int(round(hx - 1.5 * k)), int(round(hy + 1.2 * k)), INK); c.px(int(round(hx + 1.4 * k)), int(round(hy + 1.2 * k)), INK)
    ell(c, hx, hy - 1.2 * k, 4.4 * k, 3.4 * k, [STEEL[1], STEEL[2], STEEL[3], STEEL[4]])             # conical helm (top view)
    c.vline(int(round(hx)), int(hy - 1.0 * k), int(4 * k), STEEL[3])                               # nasal
    c.hline(int(hx - 4 * k), int(round(hy + .2 * k)), int(8 * k), STEEL[1])
    c.px(int(round(hx - 2 * k)), int(round(hy - 3 * k)), P['fe6'])


def head_pointed_cap(c, hx, hy, k, ramp, fur=FUR):
    disc(c, hx, hy, 4.6 * k, SKIN)
    c.px(int(round(hx - 1.4 * k)), int(round(hy + 2.2 * k)), INK); c.px(int(round(hx + 1.3 * k)), int(round(hy + 2.2 * k)), INK)
    ell(c, hx, hy - 1.0 * k, 4.9 * k, 4.1 * k, fur)
    ell(c, hx, hy - 1.8 * k, 3.4 * k, 3.0 * k, ramp)
    c.px(int(round(hx)), int(round(hy - 2.2 * k)), ramp[-1]); c.px(int(round(hx - 1 * k)), int(round(hy - 3 * k)), ramp[-1])
    c.hline(int(hx - 3 * k), int(round(hy + .4 * k)), int(6 * k), fur[1])


def head_aventail(c, hx, hy, k, plume=None):
    ell(c, hx, hy + 1.4 * k, 5.4 * k, 5.0 * k, MAIL)                                        # chain aventail around the face
    ell(c, hx, hy + 2.2 * k, 2.8 * k, 2.2 * k, SKIN, ink=False)
    c.px(int(round(hx - 1.3 * k)), int(round(hy + 1.9 * k)), INK); c.px(int(round(hx + 1.2 * k)), int(round(hy + 1.9 * k)), INK)
    disc(c, hx, hy - 1.0 * k, 3.9 * k, STEEL)
    c.vline(int(round(hx)), int(hy - 1.0 * k), int(3 * k), STEEL[3])
    c.px(int(round(hx - 1.5 * k)), int(round(hy - 2.8 * k)), P['fe6'])
    if plume:
        for i in range(4): c.px(int(round(hx)), int(round(hy - 4 * k - i)), plume[i % len(plume)]); c.px(int(round(hx + 1)), int(round(hy - 4 * k - i)), plume[(i + 1) % len(plume)])


def head_byz(c, hx, hy, k, crest=PURP):
    for i in range(7): c.px(int(round(hx - 1)), int(round(hy - 4.2 * k - i * .8)), crest[3]); c.px(int(round(hx)), int(round(hy - 4.2 * k - i * .8)), crest[2]); c.px(int(round(hx + 1)), int(round(hy - 4 * k - i * .8)), crest[1])
    disc(c, hx, hy, 4.9 * k, STEEL)
    ell(c, hx, hy + 2.6 * k, 2.5 * k, 1.6 * k, SKIN, ink=False)
    c.px(int(round(hx - 1.2 * k)), int(round(hy + 2.3 * k)), INK); c.px(int(round(hx + 1.1 * k)), int(round(hy + 2.3 * k)), INK)
    c.hline(int(hx - 4 * k), int(round(hy + .8 * k)), int(8 * k), GOLDR[1])
    c.px(int(round(hx - 2 * k)), int(round(hy - 2.8 * k)), P['fe6'])


def head_gold_helm(c, hx, hy, k):
    ell(c, hx, hy + 1.4 * k, 5.4 * k, 5.0 * k, MAIL)
    ell(c, hx, hy + 2.4 * k, 2.7 * k, 2.0 * k, SKIN, ink=False)
    c.px(int(round(hx - 1.3 * k)), int(round(hy + 2.1 * k)), INK); c.px(int(round(hx + 1.2 * k)), int(round(hy + 2.1 * k)), INK)
    disc(c, hx, hy - 1.0 * k, 4.1 * k, GOLDR)
    c.vline(int(round(hx)), int(hy - 2.5 * k), int(5 * k), GOLDR[3]); c.hline(int(hx - 3.5 * k), int(round(hy - .2 * k)), int(7 * k), GOLDR[0])
    c.px(int(round(hx - 1.6 * k)), int(round(hy - 3 * k)), P['white'])
    for i in range(5): c.px(int(round(hx)), int(round(hy - 5 * k - i * .8)), RED[3 + (i % 2)]); c.px(int(round(hx + 1)), int(round(hy - 4.6 * k - i * .8)), RED[2])


# ------------------------------------------------------------------ items
def axe_item(back, front):
    def fn(c, ctx):
        d = (front[0] - back[0], front[1] - back[1]); L = math.hypot(*d) or 1; d = (d[0] / L, d[1] / L); n = (-d[1], d[0])
        capsule(c, back, front, 2.0, WOODR)
        hd = add(front, mul(d, -1.5))
        for t in range(-4, 5):                              # broad crescent blade on one side
            u = t / 4.0
            p0 = add(add(hd, mul(n, 1.0)), mul(d, u * 3.6)); p1 = add(add(hd, mul(n, 1.0 + 4.6 * (1 - u * u))), mul(d, u * 4.2))
            capsule(c, p0, p1, 1.6, STEEL, ink=(abs(t) == 4))
        capsule(c, add(hd, mul(n, -1.0)), add(hd, mul(n, 1.4)), 2.8, [STEEL[0], STEEL[1], STEEL[2]], ink=True)
        c.px(int(front[0] + n[0] * 3), int(front[1] + n[1] * 3), P['fe6'])
    return Item(1, fn)


def spear_one(ang, ln=15.0, back=4.5, pennon=None):
    def fn(c, ctx):
        h = ctx['HR']; d = vec(ang)
        spear_item(add(h, mul(d, -back)), add(h, mul(d, ln)), pennon=pennon).fn(c, ctx)
    return Item(1, fn)


def sabre(ang, ln=10.5):
    def fn(c, ctx):
        h = ctx['HR']; d = vec(ang); n = (-d[1], d[0])
        pts = [add(add(h, mul(d, t)), mul(n, .12 * t * t / 4.0)) for t in (1, 3, 5, 7, 9, ln)]
        for a_, b_ in zip(pts, pts[1:]): capsule(c, a_, b_, 2.1, [P['fe3'], P['fe4'], P['fe5'], P['fe6']])
        capsule(c, add(h, mul(d, -3)), add(h, mul(d, 1)), 2.0, WOODR); capsule(c, add(add(h, mul(d, 1.6)), mul(n, -2.6)), add(add(h, mul(d, 1.6)), mul(n, 2.6)), 1.6, GOLDR[:3])
    return Item(1, fn)


def cape_item(color, spread=7.5, length=9.0, sway=0.0):
    def fn(c, ctx):
        x, y = ctx['tc']
        ell(c, x + sway, y + length * .45, spread, length, color)
        c.hline(int(x - spread + 1), int(y + length), int(2 * spread - 2), color[0])
    return Item(0, fn)


def round_shield_pat(center, r, a, b, rim=STEEL, z=1.5, boss=True):
    """Round shield with a quartered / segmented pattern (colours a,b)."""
    def fn(c, ctx):
        cx, cy = center
        disc(c, cx, cy, r + .6, [rim[0], rim[1], rim[2], rim[3]])
        for y in range(int(cy - r), int(cy + r) + 1):
            for x in range(int(cx - r), int(cx + r) + 1):
                dx, dy = x + .5 - cx, y + .5 - cy
                if dx * dx + dy * dy <= (r - 1.0) ** 2:
                    q = (dx >= 0) ^ (dy >= 0)
                    col = a[2] if q else b[2]
                    if dx * LD[0] + dy * LD[1] < -r * .25: col = a[3] if q else b[3]
                    elif dx * LD[0] + dy * LD[1] > r * .35: col = a[1] if q else b[1]
                    c.px(x, y, col)
        if boss: disc(c, cx, cy, 1.6, [rim[2], rim[3], rim[4]], ink=False); c.px(int(cx - 1), int(cy - 1), P['fe6'])
    return Item(z, fn)


def shield_cross(center, r, base, cross):
    def fn(c, ctx):
        cx, cy = center
        disc(c, cx, cy, r + .6, [GOLDR[0], GOLDR[1], GOLDR[2], GOLDR[3]])
        disc(c, cx, cy, r - 1.0, base, ink=False)
        c.rect(int(cx - 1), int(cy - r + 2), 3, int(2 * r - 3), cross[2]); c.rect(int(cx - r + 2), int(cy - 1), int(2 * r - 3), 3, cross[2])
        c.px(int(cx), int(cy), GOLDR[3])
    return Item(1.5, fn)


# ------------------------------------------------------------------ infantry looks and poses
def look_varangian():
    return dict(cloth=MAIL, sleeve=MAIL, forearm=[P['br2'], P['br3'], P['br4']], tabard=None, belt=True, pants=[P['fe1'], P['fe1'], P['fe2']], collar=[P['fe2'], P['fe3'], P['fe4']],
                head=lambda c, x, y, k: head_varangian(c, x, y, k), arm=5.8, sw=5.6)


def pose_varangian(a, i):
    R0 = (-4.8, 1.2)
    if a == 'idle': p, s = CH.idle_base(i); ang, off = 96 + 2 * s, 0.0
    elif a == 'walk': p, s = CH.walk_base(i); ang, off = 100 + 4 * s, .6 * s
    elif a == 'attack':
        ang = [260, 235, 160, 105, 88, 98][i]; off = [-1.5, -2.0, 0.6, 2.8, 2.0, .4][i]
        p = dict(bob=0, lean=[-1.0, -1.6, .8, 2.2, 1.4, .2][i], foot_l=[(0, 0), (0, -1), (0, 1.6), (0, 2.4), (0, 1), (0, 0)][i], foot_r=[(0, 0), (0, 1.4), (0, -1.6), (0, -2), (0, -1), (0, 0)][i])
    elif a == 'hurt': p, _ = CH.hurt_base(i); ang, off = 125, -1
    else:
        j = min(i, 1); p = dict(lean=[-2.6, 1.2][j], bob=[1.5, 3.2][j], foot_l=(0, [1.5, -3][j]), foot_r=(0, [-1.5, -2][j]), hy=[1.0, 2.0][j]); ang, off = [150, 175][j], [-1, 0][j]
    d = vec(ang); R = (R0[0] + d[0] * off, R0[1] + d[1] * off); hl = (R[0] + d[0] * 4.6, R[1] + d[1] * 4.6)
    back = (16 + R[0] - d[0] * 7, 16 + R[1] - d[1] * 7 + p.get('bob', 0) * .5); front = (16 + R[0] + d[0] * 9.5, 16 + R[1] + d[1] * 9.5 + p.get('bob', 0) * .5)
    items = [round_shield_pat((16 + 1.6, 16 - 3.2), 6.2, [P['rd1'], P['rd2'], P['rd3'], P['rd4']], [P['par1'], P['par2'], P['par3'], P['par4']], z=0), axe_item(back, front)]
    if a == 'attack' and i in (2, 3): items.append(trail_item((16 + R[0], 16 + R[1]), [190, 140][i - 2], [120, 80][i - 2], 8.5))
    p.update(hand_r=R, hand_l=hl, items=items); return p


def look_bulgar():
    return dict(cloth=[P['fe1'], P['fe2'], P['fe3'], P['fe4']], sleeve=[GREEN[1], GREEN[2], GREEN[3]], forearm=[P['br2'], P['br3'], P['br4']], tabard=GREEN, belt=True,
                pants=[GREEN[0], GREEN[1], GREEN[2]], collar=[P['fe2'], P['fe3'], P['fe4']], head=lambda c, x, y, k: head_aventail(c, x, y, k, plume=None), arm=5.6)


def pose_bulgar(a, i):
    p = CH.pose_swordsman(a, i)
    hr = p['hand_r']; hl = p['hand_l']
    ang = {'idle': 112, 'walk': 114, 'hurt': 150}.get(a, [190, 150, 95, 35, 60, 108][i] if a == 'attack' else 165)
    p['items'] = [Item(1, lambda c, ctx, ang=ang: sabre(ang).fn(c, ctx)),
                  Item(1.5, lambda c, ctx: round_shield_pat((ctx['HL'][0] + .9, ctx['HL'][1] - .3), 5.6, GREEN[:4] + [GREEN[4]], [P['par1'], P['par2'], P['par3'], P['par4']]).fn(c, ctx))] + \
                 ([trail_item((16 + hr[0], 16 + hr[1]), [150, 120][i - 2], [95, 20][i - 2], 8.5)] if a == 'attack' and i in (2, 3) else [])
    return p


def look_skutatos():
    return dict(cloth=[P['fe1'], P['fe2'], P['fe3'], P['fe4']], sleeve=[PURP[1], PURP[2], PURP[3]], forearm=[P['br2'], P['br3'], P['br4']], tabard=PURP, belt=True,
                pants=[P['cl1'], P['cl2'], P['cl3']], collar=GOLDR[:3], head=lambda c, x, y, k: head_byz(c, x, y, k, PURP), arm=5.6)


def pose_skutatos(a, i):
    p = CH.pose_swordsman(a, i)
    if a == 'attack':
        hr = [(-6.0, 3.0), (-6.4, 1.6), (-4.2, 7.0), (-2.8, 9.0), (-4.6, 6.0), (-6.0, 4.5)][i]; ang = [100, 102, 96, 92, 98, 102][i]
    else:
        hr = p['hand_r']; ang = 100 if a != 'hurt' else 125
    p['hand_r'] = hr
    p['items'] = [spear_one(ang, ln=15.0, pennon=PURP[3]),
                  Item(1.5, lambda c, ctx: shield_cross((ctx['HL'][0] + 1.2, ctx['HL'][1] - .2), 6.6, PURP[:4], GOLDR).fn(c, ctx))]
    return p


def look_toxotes():
    return dict(cloth=[PURP[1], PURP[2], PURP[3], PURP[4]], sleeve=[PURP[1], PURP[2], PURP[3]], forearm=[P['br2'], P['br3'], P['br4']], bracer=[P['br1'], P['br2'], P['br3']], belt=True,
                pants=[P['cl1'], P['cl2'], P['cl3']], collar=GOLDR[:3], head=lambda c, x, y, k: head_nasal(c, x, y, k), arm=5.8)


def look_khazar_archer():
    return dict(cloth=[BLUEK[1], BLUEK[2], BLUEK[3], BLUEK[4]], sleeve=[BLUEK[1], BLUEK[2], BLUEK[3]], forearm=[P['br2'], P['br3'], P['br4']], bracer=[P['br1'], P['br2'], P['br3']], belt=True,
                pants=[P['br1'], P['br2'], P['br3']], collar=[P['par2'], P['par3'], P['par4']], head=lambda c, x, y, k: head_pointed_cap(c, x, y, k, BLUEK[1:], [P['par1'], P['par2'], P['par3'], P['par4']]), arm=5.8)


UNITS_NEW = {
    'varangian':          dict(look=look_varangian, pose=pose_varangian, title='варяг (секира)', ground='spear'),
    'bulgar_warrior':     dict(look=look_bulgar, pose=pose_bulgar, title='булгарский воин', ground='sword'),
    'byzantine_skutatos': dict(look=look_skutatos, pose=pose_skutatos, title='византийский скутат', ground='spear'),
    'byzantine_toxotes':  dict(look=look_toxotes, pose=CH.pose_archer, title='византийский лучник', ground='bow'),
    'khazar_archer':      dict(look=look_khazar_archer, pose=CH.pose_archer, title='хазарский лучник', ground='bow'),
}
for _n, _s in UNITS_NEW.items():
    CH.UNITS[_n] = dict(look=_s['look'], pose=_s['pose'], cell=CK, title=_s['title'])
    CH.GROUND[_n] = _s['ground']


# ------------------------------------------------------------------ cavalry
def _seat(**kw):
    d = dict(seated=True, no_shadow=True, foot_l=(0, 0), foot_r=(0, 0)); d.update(kw); return d


def look_rider(cloth, head, sleeve=None, pants=None, **kw):
    d = dict(cloth=cloth, sleeve=sleeve or cloth[:3], forearm=[P['br2'], P['br3'], P['br4']], belt=True, pants=pants or [P['br1'], P['br2'], P['br3']], head=head, arm=5.8)
    d.update(kw); return d


def pose_rider_bow(a, i):
    hl = (2.6, 9.8); hr = (3.2, 8.4); draw = 0.0; shot = False
    p = _seat()
    if a == 'idle': pass
    elif a == 'walk': hr = (3.2, 8.4 + .9 * math.sin(2 * math.pi * i / 8))
    elif a == 'attack':
        hr = [(3.0, 8.4), (1.6, 6.6), (-0.6, 3.6), (-0.8, 3.4), (-2.6, 2.8), (1.5, 7.0)][i]; draw = [0, .5, 1, 1, 0, 0][i]; shot = i in (4, 5)
    elif a == 'hurt': hr = (3.0, 8.0); p['lean'] = -1.5
    else: hr = (-6.5, 7.0); hl = (6.5, 5.0); shot = True; p['lean'] = [-2.5, 1.0][min(i, 1)]

    def bow_fn(c, ctx, draw=draw, shot=shot):
        bow_item((ctx['HL'][0] + .4, ctx['HL'][1] + .3), draw, ctx['HR'], span=8.0, shot=shot).fn(c, ctx)
    p.update(hand_r=hr, hand_l=hl, items=[quiver_item((24 + 4.6, 24 - 4.5)), Item(1, bow_fn)])
    return p


def _cav_frame(frame, coat, bard, look, pose_fn, mane=None):
    a, i = CH.split(frame)
    c = Canvas(CAVCELL, CAVCELL); cx = cy = CAVCELL // 2
    if a == 'dead' and i >= 2:
        h = Canvas(CAVCELL, CAVCELL); horse(h, cx, cy, 0, 'dead', coat, bard, mane=mane); c.blit(h.rot(1), 0, 6)
        render_lying(c, cx + 2, cy - 12, look, i - 2)
        return c
    st = 0.0; hu = 0.0; lunge = 0.0
    if a == 'dead': st = [3.5, 5.5][min(i, 1)]; hu = 1.0
    if a == 'attack': lunge = [-.4, -.6, .8, 1.2, .6, 0][i]; hu = [.2, .6, 0, 0, 0, 0][i]
    if a == 'hurt': lunge = -1.2; hu = 1.5
    horse(c, cx, cy, i, a if a in ('idle', 'walk', 'attack') else 'idle', coat, bard, mane=mane, lunge=lunge, stumble=st, head_up=hu)
    pose = pose_fn(a if a != 'dead' else 'hurt', i if a != 'dead' else 0)
    if a == 'dead': pose['lean'] = [-2.5, 1.0][min(i, 1)]
    render_humanoid(c, cx, cy - 1.0 + lunge, look, pose)
    if a == 'hurt' and i == 0:
        m = c.a[..., 3] == 255; c.a[m, :3] = (c.a[m, :3].astype(int) * .6 + 255 * .4).astype(np.uint8)
    return c


# Rus horse archer
def draw_horse_archer(frame):
    look = look_rider([BLUEK[1], BLUEK[2], BLUEK[3], BLUEK[4]], lambda c, x, y, k: head_cap(c, x, y, k, [FUR[1], FUR[2], FUR[3], P['par3']]), collar=TEAMR[:3])
    return _cav_frame(frame, [P['br2'], P['br3'], P['br4'], P['cl3']], None, look, pose_rider_bow)


# Pecheneg horse archer / raider
def draw_pecheneg_archer(frame):
    look = look_rider([OCHRE[1], OCHRE[2], OCHRE[3], OCHRE[4]], lambda c, x, y, k: head_pointed_cap(c, x, y, k, OCHRE[1:], FUR), pants=[FUR[0], FUR[1], FUR[2]])
    return _cav_frame(frame, [P['hr1'], P['br1'], P['br2'], P['br3']], None, look, pose_rider_bow, mane=[P['ink'], P['hr1'], P['hr1'], P['hr2']])


def pose_pecheneg_raider(a, i):
    p = CVY._rider_pose(False, a, i)
    items = [it for it in p['items'] if it.z != 1.5]
    items[0] = Item(1, lambda c, ctx, a=a, i=i: sabre([112, 112, 112, 112][0] if a != 'attack' else [190, 150, 95, 35, 60, 108][i]).fn(c, ctx))
    items.append(Item(1.5, lambda c, ctx: round_shield_pat((ctx['HL'][0] + .8, ctx['HL'][1] - .2), 5.2, [P['wood2'], P['wood3'], P['wood4'], P['wood5']], [P['rd1'], P['rd2'], P['rd3'], P['rd4']], rim=[P['wood1'], P['wood2'], P['wood3'], P['wood4'], P['wood5']]).fn(c, ctx)))
    p['items'] = items; return p


def draw_pecheneg_raider(frame):
    look = look_rider([OCHRE[1], OCHRE[2], OCHRE[3], OCHRE[4]], lambda c, x, y, k: head_pointed_cap(c, x, y, k, [rgb('#3a2a1a'), rgb('#5a4028'), rgb('#7a5a38'), rgb('#9a7a50')], FUR), pants=[FUR[0], FUR[1], FUR[2]])
    return _cav_frame(frame, [P['br1'], P['br2'], P['br3'], P['br4']], None, look, pose_pecheneg_raider, mane=[P['ink'], P['hr1'], P['hr1'], P['hr2']])


# Dobrynya Nikitich: gilded helm, red cloak, white horse, kite shield, sword
def pose_dobrynya(a, i):
    p = CVY._rider_pose(False, a, i)
    ang = {'idle': 112, 'walk': 114, 'hurt': 150}.get(a, [190, 150, 95, 35, 60, 108][i] if a == 'attack' else 150)
    hr = p['hand_r']
    cape_sway = 1.2 * math.sin(2 * math.pi * i / 8) if a == 'walk' else 0
    items = [cape_item(RED[:4], 8.0, 10.0, cape_sway), Item(1, lambda c, ctx: sword(ctx['HR'], ang, 12, ramp=[P['fe3'], P['fe4'], P['fe5'], P['fe6']]).fn(c, ctx)),
             Item(1.5, lambda c, ctx: kite_shield((ctx['HL'][0] + 1.0, ctx['HL'][1] + 1.2), 100, 8.4, 13.5, RED[:4]).fn(c, ctx))]
    if a == 'attack' and i in (2, 3): items.append(trail_item((24 + hr[0], 24 + hr[1]), [150, 120][i - 2], [95, 20][i - 2], 10))
    p['items'] = items; return p


def draw_dobrynya(frame):
    look = look_rider([P['fe1'], P['fe2'], P['fe3'], P['fe4']], lambda c, x, y, k: head_gold_helm(c, x, y, k), sleeve=MAIL, tabard=RED,
                      pauldron=[GOLDR[0], GOLDR[1], GOLDR[2], GOLDR[3]], collar=GOLDR[:3], pants=[P['fe1'], P['fe2'], P['fe3']])
    return _cav_frame(frame, GREYH, [RED[1], RED[2], RED[3], RED[4]], look, pose_dobrynya, mane=[GREYH[0], GREYH[1], GREYH[2], GREYH[2]])


# Khazar lancer / Byzantine kataphract: heavy lance riders
def _lancer_pose(shield_fn):
    def f(a, i):
        p = CVY._rider_pose(True, a, i)
        p['items'] = [p['items'][0], Item(1.5, shield_fn)]
        return p
    return f


def draw_khazar_lancer(frame):
    look = look_rider([BLUEK[0], BLUEK[1], BLUEK[2], BLUEK[3]], lambda c, x, y, k: head_aventail(c, x, y, k), sleeve=[BLUEK[1], BLUEK[2], BLUEK[3]], plate=[P['st2'], P['st3'], P['st4'], P['st5']],
                      pauldron=[P['st2'], P['st3'], P['st4'], P['st5']], collar=[P['par2'], P['par3'], P['par4']], pants=[BLUEK[0], BLUEK[1], BLUEK[2]])
    sf = lambda c, ctx: round_shield_pat((ctx['HL'][0] + 1.0, ctx['HL'][1] + .8), 6.0, BLUEK[1:], [P['par1'], P['par2'], P['par3'], P['par4']]).fn(c, ctx)
    return _cav_frame(frame, [P['br1'], P['br2'], P['br3'], P['br4']], [BLUEK[1], BLUEK[2], BLUEK[3], BLUEK[4]], look, _lancer_pose(sf))


def draw_kataphract(frame):
    look = look_rider([P['fe1'], P['fe2'], P['fe3'], P['fe4']], lambda c, x, y, k: head_byz(c, x, y, k, PURP), sleeve=MAIL, tabard=PURP, plate=[P['fe2'], P['fe3'], P['fe4'], P['fe5']],
                      pauldron=[GOLDR[0], GOLDR[1], GOLDR[2], GOLDR[3]], collar=GOLDR[:3], pants=[P['fe1'], P['fe2'], P['fe3']])
    sf = lambda c, ctx: shield_cross((ctx['HL'][0] + 1.0, ctx['HL'][1] + 1.0), 6.8, PURP[:4], GOLDR).fn(c, ctx)
    return _cav_frame(frame, [P['br1'], P['br2'], P['br3'], P['br4']], [PURP[1], PURP[2], PURP[3], PURP[4]], look, _lancer_pose(sf))


CAV_NEW = {
    'horse_archer': (draw_horse_archer, 'конный лучник'),
    'dobrynya': (draw_dobrynya, 'Добрыня Никитич'),
    'pecheneg_horse_archer': (draw_pecheneg_archer, 'печенежский конный лучник'),
    'pecheneg_raider': (draw_pecheneg_raider, 'печенежский всадник'),
    'khazar_lancer': (draw_khazar_lancer, 'хазарский копейщик'),
    'byzantine_kataphract': (draw_kataphract, 'византийский катафракт'),
}
for _n, (_fn, _t) in CAV_NEW.items():
    CVY.CAV[_n] = dict(cell=CAVCELL, title=_t)
    CVY.EXTRA[_n] = _fn

HIST_UNITS = list(UNITS_NEW) + list(CAV_NEW)
FACTION = {'varangian': 'rus', 'horse_archer': 'rus', 'dobrynya': 'rus', 'pecheneg_horse_archer': 'pecheneg', 'pecheneg_raider': 'pecheneg',
           'bulgar_warrior': 'bulgar', 'khazar_lancer': 'khazar', 'khazar_archer': 'khazar', 'byzantine_skutatos': 'byzantium', 'byzantine_toxotes': 'byzantium', 'byzantine_kataphract': 'byzantium'}
