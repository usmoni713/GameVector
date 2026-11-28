"""Character rig for top-down sprites (facing SOUTH, rotated for other directions).
Parts are attached to joints: arms are 2-bone IK chains ending at the hands, weapons and shields are
drawn from the hand positions, so nothing floats. Light comes from the top-left."""
import math
from .core import *

INK = P['ink']
TEAMR = [P['bl1'], P['bl2'], P['bl3'], P['bl4'], P['bl5']]            # exact team-colour ramp (recoloured later)
SKIN = [P['sk1'], P['sk2'], P['sk3'], P['sk4']]
STEEL = [P['fe1'], P['fe2'], P['fe3'], P['fe4'], P['fe5']]
LEATH = [P['br1'], P['br2'], P['br3'], P['br4']]
WOODR = [P['wood1'], P['wood2'], P['wood3'], P['wood4'], P['wood5']]
LD = (-0.62, -0.78)                                                    # light direction


def smooth(t):
    t = max(0.0, min(1.0, t)); return t * t * (3 - 2 * t)


def lerp(a, b, t): return a + (b - a) * t


def lerp2(a, b, t): return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


def _pick(ramp, v):
    """v in -1..1 (1 = lit) -> ramp colour."""
    n = len(ramp)
    return ramp[max(0, min(n - 1, int((v * .5 + .5) * n)))]


# ------------------------------------------------------------------ shaded primitives
def capsule(c, p0, p1, w, ramp, ink=True):
    x0, y0 = p0; x1, y1 = p1
    dx, dy = x1 - x0, y1 - y0; L2 = dx * dx + dy * dy or 1e-6
    r = w / 2
    for y in range(int(min(y0, y1) - r - 2), int(max(y0, y1) + r + 3)):
        for x in range(int(min(x0, x1) - r - 2), int(max(x0, x1) + r + 3)):
            px_, py_ = x + .5, y + .5
            t = max(0.0, min(1.0, ((px_ - x0) * dx + (py_ - y0) * dy) / L2))
            qx, qy = x0 + t * dx, y0 + t * dy
            d = math.hypot(px_ - qx, py_ - qy)
            if d <= r:
                nx, ny = (px_ - qx) / max(r, .01), (py_ - qy) / max(r, .01)
                c.px(x, y, _pick(ramp, -(nx * LD[0] + ny * LD[1])))
            elif ink and d <= r + 1.0:
                c.px(x, y, INK)


def capsule_ink(c, p0, p1, w):
    capsule(c, p0, p1, w + 2, [INK], ink=False)


def ell(c, cx, cy, rx, ry, ramp, ink=True, spec=True):
    for y in range(int(cy - ry - 2), int(cy + ry + 3)):
        for x in range(int(cx - rx - 2), int(cx + rx + 3)):
            dx, dy = (x + .5 - cx) / rx, (y + .5 - cy) / ry
            d = dx * dx + dy * dy
            if d <= 1:
                nx, ny = dx, dy
                c.px(x, y, _pick(ramp, -(nx * LD[0] + ny * LD[1])))
            elif ink and d <= ((rx + 1) / rx) ** 2 * (1 if rx >= ry else 1):
                if (abs(dx) * rx) ** 2 / (rx + 1) ** 2 + (abs(dy) * ry) ** 2 / (ry + 1) ** 2 <= 1.0 or d <= 1.25: c.px(x, y, INK)
    return c


def disc(c, cx, cy, r, ramp, ink=True):
    return ell(c, cx, cy, r, r, ramp, ink)


def line_px(c, p0, p1, col):
    c.line(int(round(p0[0])), int(round(p0[1])), int(round(p1[0])), int(round(p1[1])), col)


def ik2(S, H, l1, l2, side):
    """Two-bone chain. Returns (elbow, hand_clamped). side=-1 elbow bends toward -x (screen-left), +1 toward +x."""
    dx, dy = H[0] - S[0], H[1] - S[1]
    d = math.hypot(dx, dy) or 1e-6
    d = min(d, l1 + l2 - .05)
    ux, uy = dx / math.hypot(dx, dy or 1e-9) if math.hypot(dx, dy) else 0, dy / (math.hypot(dx, dy) or 1)
    a = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
    h = math.sqrt(max(0.0, l1 * l1 - a * a))
    ex1, ey1 = S[0] + ux * a - uy * h, S[1] + uy * a + ux * h
    ex2, ey2 = S[0] + ux * a + uy * h, S[1] + uy * a - ux * h
    E = (ex1, ey1) if (ex1 - ex2) * side > 0 else (ex2, ey2)
    return E, (S[0] + ux * d, S[1] + uy * d)


def vec(ang, ln=1.0):
    a = math.radians(ang); return (math.cos(a) * ln, math.sin(a) * ln)


def add(p, q): return (p[0] + q[0], p[1] + q[1])


def mul(p, k): return (p[0] * k, p[1] * k)


# ------------------------------------------------------------------ items (weapons etc.)
class Item:
    """z: 0 = behind torso, 1 = in front of arms, 2 = after head."""
    def __init__(self, z, fn): self.z, self.fn = z, fn

    def draw(self, c, ctx): self.fn(c, ctx)


def sword(hand, ang, ln=11, guard=True, ramp=[P['fe3'], P['fe4'], P['fe5'], P['fe6']]):
    def fn(c, ctx):
        d = vec(ang); n = (-d[1], d[0])
        tip = add(hand, mul(d, ln))
        pommel = add(hand, mul(d, -3.2))
        capsule(c, pommel, add(hand, mul(d, 1.2)), 2.2, WOODR)                       # grip
        c.px(int(pommel[0]), int(pommel[1]), P['gold3'])
        if guard: capsule(c, add(add(hand, mul(d, 1.8)), mul(n, -3.2)), add(add(hand, mul(d, 1.8)), mul(n, 3.2)), 1.8, [P['gold1'], P['gold2'], P['gold3']])
        capsule(c, add(hand, mul(d, 2.4)), tip, 2.3, ramp)
        c.px(int(tip[0]), int(tip[1]), P['fe6'])
        mid = add(hand, mul(d, ln * .6)); c.px(int(mid[0] - n[0] * .4 - d[0]), int(mid[1] - n[1] * .4 - d[1]), P['fe6'])
    return Item(1, fn)


def spear_item(back, front, tip_len=4.5, pennon=None):
    def fn(c, ctx):
        d = (front[0] - back[0], front[1] - back[1]); L = math.hypot(*d) or 1; d = (d[0] / L, d[1] / L)
        shaft_end = add(front, mul(d, -tip_len + .5))
        capsule(c, back, shaft_end, 2.0, WOODR)
        tip = add(front, mul(d, 1))
        n = (-d[1], d[0])
        base = add(front, mul(d, -tip_len))
        capsule(c, base, tip, 2.6, STEEL)                                      # leaf blade
        capsule(c, add(base, mul(n, -.2)), add(base, mul(n, .2)), 3.6, STEEL, ink=False) if False else None
        c.px(int(tip[0]), int(tip[1]), P['fe6'])
        if pennon:
            p0 = add(front, mul(d, -tip_len - 1))
            for k in range(1, 5):
                c.px(int(p0[0] - d[0] * k + n[0] * (k * .5)), int(p0[1] - d[1] * k + n[1] * (k * .5)), pennon)
    return Item(1, fn)


def fork_item(back, front):
    def fn(c, ctx):
        d = (front[0] - back[0], front[1] - back[1]); L = math.hypot(*d) or 1; d = (d[0] / L, d[1] / L); n = (-d[1], d[0])
        capsule(c, back, add(front, mul(d, -3)), 2.0, WOODR)
        b = add(front, mul(d, -3))
        capsule(c, add(b, mul(n, -2.4)), add(b, mul(n, 2.4)), 1.6, STEEL)                 # crossbar
        for k in (-2.4, 0, 2.4):
            capsule(c, add(b, mul(n, k)), add(add(b, mul(n, k)), mul(d, 5)), 1.5, STEEL)
    return Item(1, fn)


def hoe_item(back, front):
    def fn(c, ctx):
        d = (front[0] - back[0], front[1] - back[1]); L = math.hypot(*d) or 1; d = (d[0] / L, d[1] / L); n = (-d[1], d[0])
        capsule(c, back, front, 2.0, WOODR)
        capsule(c, add(front, mul(n, -.5)), add(add(front, mul(n, -.5)), mul(n, 4.5)), 2.4, STEEL)
        capsule(c, front, add(front, mul(d, 1.5)), 2.0, STEEL)
    return Item(1, fn)


def hammer_item(hand, ang, ln=8, head=4.2):
    def fn(c, ctx):
        d = vec(ang); n = (-d[1], d[0]); tip = add(hand, mul(d, ln))
        capsule(c, add(hand, mul(d, -2)), tip, 2.0, WOODR)
        hc = add(tip, mul(d, .5))
        capsule(c, add(hc, mul(n, -head / 2)), add(hc, mul(n, head / 2)), 3.2, STEEL)
    return Item(1, fn)


def staff_item(back, front, top=None):
    def fn(c, ctx):
        capsule(c, back, front, 2.0, WOODR)
        d = (front[0] - back[0], front[1] - back[1]); L = math.hypot(*d) or 1; d = (d[0] / L, d[1] / L)
        t = add(front, mul(d, 1.6))
        if top == 'gold':
            ell(c, t[0], t[1], 2.8, 2.8, [P['gold1'], P['gold2'], P['gold3'], P['gold4']]); c.px(int(t[0]), int(t[1]), INK)
        if top == 'cross':                                                      # crozier with a gold cross
            tx, ty = int(round(t[0])), int(round(t[1]))
            for (ox, oy) in ((0, -2), (0, -1), (0, 0), (0, 1), (0, 2), (-1, -1), (1, -1), (-2, -1), (2, -1)):
                for (ax, ay) in ((-1, 0), (1, 0), (0, -1), (0, 1)): c.px(tx + ox + ax, ty + oy + ay, INK)
            for (ox, oy) in ((0, -2), (0, -1), (0, 0), (0, 1), (0, 2), (-1, -1), (1, -1), (-2, -1), (2, -1)): c.px(tx + ox, ty + oy, P['gold3'])
            c.px(tx, ty - 2, P['gold4']); c.px(tx - 1, ty - 1, P['gold4']); c.px(tx, ty + 1, P['gold2'])
    return Item(1, fn)


def round_shield(center, r=5.6, ramp=None, boss=True, rim=STEEL, z=1.5, emblem=False):
    ramp = ramp or TEAMR[:4]

    def fn(c, ctx):
        cx, cy = center
        disc(c, cx, cy, r + .6, [rim[0], rim[1], rim[2], rim[3]])                 # rim
        disc(c, cx, cy, r - 1.2, ramp, ink=False)
        if emblem:
            c.hline(int(cx - 2), int(cy), 5, STEEL[4]); c.vline(int(cx), int(cy - 2), 5, STEEL[4])
        if boss:
            disc(c, cx, cy, 1.7, [rim[2], rim[3], rim[4]], ink=False); c.px(int(cx - 1), int(cy - 1), P['fe6'])
    return Item(z, fn)


def top_shield(center, half=6.0, thick=3.0, ang=0.0, bulge=1.6, ramp=None, rim=STEEL, boss=True, z=1.5, emblem=False):
    """Shield seen FROM ABOVE: a thin curved plank (edge-on cross-section), not a disc.
    center = middle of the plank; half = half length; ang = direction of the long axis (deg, 0 = along +x,
    90 = along +y); the face looks toward the local normal n = (-sin a, cos a) (for ang=0: south).
    bulge = how far the middle sticks out toward the face (dished shield)."""
    ramp = ramp or TEAMR[:4]

    def fn(c, ctx):
        cx, cy = center() if callable(center) else center
        a = math.radians(ang); dx_, dy_ = math.cos(a), math.sin(a); nx_, ny_ = -dy_, dx_
        R = int(half + thick + bulge + 4)
        fill = {}
        for y in range(int(cy) - R, int(cy) + R + 1):
            for x in range(int(cx) - R, int(cx) + R + 1):
                px_, py_ = x + .5 - cx, y + .5 - cy
                u = (px_ * dx_ + py_ * dy_) / half
                v = px_ * nx_ + py_ * ny_
                uc = max(-1.0, min(1.0, u))
                f = bulge * (1 - uc * uc)
                # rounded ends: distance to the arc end points
                if abs(u) > 1:
                    d = math.hypot((u - (1 if u > 0 else -1)) * half, v - 0.0)
                    if d > thick / 2: continue
                    s_ = (v) / (thick / 2)
                else:
                    s_ = (v - f) / (thick / 2)
                    if abs(s_) > 1: continue
                fill[(x, y)] = (u, s_)
        if not fill: return
        for (x, y), (u, s_) in fill.items():
            # lit side = away from the face (back of the shield), facing side carries the team colour
            if abs(u) > .88:
                col = rim[3] if u < 0 else rim[2]                                  # metal end caps
            elif s_ < -.52:
                col = rim[4] if u < 0.2 else rim[3]                                # steel top edge, catches the light
            elif s_ < .30:
                col = ramp[3] if u < 0.1 else ramp[2]                              # painted face (team colour)
            else:
                col = ramp[1] if u < 0.1 else ramp[0]                              # shaded lower edge
            fill[(x, y)] = col
        for (x, y) in list(fill):
            for ox in (-1, 0, 1):
                for oy in (-1, 0, 1):
                    if (ox or oy) and (x + ox, y + oy) not in fill and (x + ox, y + oy) not in ctx.setdefault('_ts_ink', set()):
                        ctx['_ts_ink'].add((x + ox, y + oy))
        ink = ctx.pop('_ts_ink', set())
        for (x, y) in ink:
            if (x, y) not in fill: c.px(x, y, INK)
        for (x, y), col in fill.items(): c.px(x, y, col)
        if boss:
            bx = cx + nx_ * (bulge + thick / 2 + .2); by = cy + ny_ * (bulge + thick / 2 + .2)
            ell(c, bx, by, 2.4 if abs(dx_) > .5 else 1.6, 1.6 if abs(dx_) > .5 else 2.4, [rim[2], rim[3], rim[4]], ink=True)
            c.px(int(bx - 1), int(by - 1), P['fe6'])
    return Item(z, fn)


def kite_shield(center, ang, w=8.0, h=13.0, ramp=None, z=1.5):
    ramp = ramp or TEAMR[:4]

    def fn(c, ctx):
        cx, cy = center
        a = math.radians(ang - 90); ca, sa = math.cos(a), math.sin(a)
        pts = []
        for v in range(int(-h), int(h) + 1):
            pass
        n = 24
        for yy in range(int(cy - h), int(cy + h) + 1):
            for xx in range(int(cx - h), int(cx + h) + 1):
                dx, dy = xx + .5 - cx, yy + .5 - cy
                u = dx * ca + dy * sa; v = -dx * sa + dy * ca        # u across, v along shield (v>0 = toward the point)
                t = (v + h / 2) / h                                  # 0 top .. 1 point
                if t < 0 or t > 1: continue
                hw = w / 2 * (1 if t < .45 else max(0.0, 1 - ((t - .45) / .55) ** 1.5) ** .6)
                if abs(u) <= hw + 1 and (abs(u) > hw or t < .02 or hw < 0.5):
                    c.px(xx, yy, INK)
                elif abs(u) <= hw:
                    val = -(-(u / max(hw, 1)) * LD[0] * -1 + (-0.3) * LD[1])
                    col = ramp[3] if u < -hw * .3 and t < .6 else (ramp[1] if u > hw * .35 else ramp[2])
                    if abs(u) > hw - 1.1 or t < .07: col = STEEL[3] if u < 0 else STEEL[1]
                    if abs(u) < .7 and .12 < t < .85: col = STEEL[4]       # centre stripe
                    c.px(xx, yy, col)
    return Item(z, fn)


def bow_item(center, draw, hand_r, span=8.0, ang=0, shot=False):
    """Bow across the facing axis at `center`; string pulled back to hand_r when draw>0."""
    def fn(c, ctx):
        cx, cy = center
        tips = [(cx - span, cy + 0.6), (cx + span, cy + 0.6)]
        # limbs: curved forward (south)
        pts = []
        for i in range(-8, 9):
            u = i / 8.0
            pts.append((cx + u * span, cy + .6 + (1 - u * u) * 3.2 - 1.8 * (1 - u * u) * 0 - 3.0 * (1 - u * u) * 0 + 0))
        for a_, b_ in zip(pts, pts[1:]): capsule(c, a_, b_, 2.3, WOODR, ink=True)
        for a_, b_ in zip(pts, pts[1:]): pass
        # string
        mid = (hand_r[0], hand_r[1]) if draw > 0.2 else (cx, cy + 1.0)
        line_px(c, tips[0], mid, P['par4']); line_px(c, mid, tips[1], P['par4'])
        c.px(int(tips[0][0]), int(tips[0][1]), P['gold3']); c.px(int(tips[1][0]), int(tips[1][1]), P['gold3'])
        c.hline(int(cx - 1.5), int(cy + 3.0), 3, P['wood1'])                       # grip wrap
        if not shot:
            tip = (cx + 0.5, cy + 5.5) if draw > .2 else (cx + .5, cy + 5.5)
            capsule(c, mid, (tip[0], tip[1] + 3.0), 1.0, [P['wood3'], P['wood4'], P['par4']], ink=False)
            c.px(int(tip[0]), int(tip[1] + 3.0), P['fe6']); c.px(int(tip[0]), int(tip[1] + 2.0), P['fe4'])
            c.px(int(mid[0]), int(mid[1] - 0), P['rd4'])
    return Item(1, fn)


def crossbow_item(base, shot_phase, recoil=0.0):
    def fn(c, ctx):
        bx, by = base[0], base[1] - recoil
        capsule(c, (bx, by - 1), (bx, by + 12), 2.6, WOODR)                       # stock
        c.px(int(bx - 1), int(by + 1), P['wood5'])
        prod_y = by + 10.5
        pts = [(bx - 8.0, prod_y - 1.2), (bx - 4.5, prod_y + .8), (bx, prod_y + 1.4), (bx + 4.5, prod_y + .8), (bx + 8.0, prod_y - 1.2)]
        for a_, b_ in zip(pts, pts[1:]): capsule(c, a_, b_, 1.8, STEEL, ink=True)
        s0 = (bx - 8.0, prod_y - 1.2); s1 = (bx + 8.0, prod_y - 1.2)
        s_mid = (bx, prod_y - 3.2) if shot_phase == 0 else (bx, prod_y - 1.0)
        line_px(c, s0, s_mid, P['par4']); line_px(c, s_mid, s1, P['par4'])
        if shot_phase == 0:
            capsule(c, (bx, prod_y - 3), (bx, by + 15), 1.0, [P['fe3'], P['fe4'], P['fe5']], ink=False)
            c.px(int(bx), int(by + 15.5), P['fe6'])
    return Item(1, fn)


def quiver_item(pos):
    def fn(c, ctx):
        x, y = pos
        capsule(c, (x - 3, y - 2), (x + 1, y + 4), 4.2, LEATH)
        for k in range(3): c.px(int(x - 4 + k * 2), int(y - 4 - k % 2), P['par4']); c.px(int(x - 4 + k * 2), int(y - 5 - k % 2), P['rd4'])
        c.hline(int(x - 4), int(y + 0), 5, P['gold1'])
    return Item(0, fn)


def sack_item(center, rx=4.6, ry=3.6, col=None):
    col = col or [P['sd1'], P['sd2'], P['sd3'], P['sd4']]

    def fn(c, ctx):
        ell(c, center[0], center[1], rx, ry, col)
        c.hline(int(center[0] - 2), int(center[1] - ry + 1), 4, P['gold1'])
    return Item(0, fn)


def basket_item(center, rx=4.6, ry=3.4, front=True):
    def fn(c, ctx):
        ell(c, center[0], center[1], rx, ry, [P['wood1'], P['wood2'], P['wood3'], P['wood4']])
        ell(c, center[0], center[1] - .6, rx - 1.2, ry - 1.3, [P['sd2'], P['sd3'], P['sd4']], ink=False)
        c.px(int(center[0] - 1), int(center[1] - 1), P['rd4']); c.px(int(center[0] + 1), int(center[1]), P['gr3'])
    return Item(1, fn)


def plank_item(p0, p1):
    def fn(c, ctx):
        capsule(c, p0, p1, 3.2, WOODR)
        for k in range(1, 4):
            q = lerp2(p0, p1, k / 4); c.px(int(q[0]), int(q[1]), P['wood1'])
    return Item(1, fn)


def backpack_item(center):
    def fn(c, ctx):
        ell(c, center[0], center[1], 6.2, 3.8, [P['br1'], P['br2'], P['br3'], P['br4']])
        c.hline(int(center[0] - 4), int(center[1] + 1), 8, P['gold1']); ell(c, center[0], center[1] - 3.6, 4.6, 1.7, [P['par2'], P['par3'], P['par4']])
    return Item(0, fn)


def ball_item(center, r=2.2):
    def fn(c, ctx): disc(c, center[0], center[1], r, [P['rd2'], P['rd3'], P['rd4'], P['rd5']])
    return Item(2, fn)


def coin_item(center):
    def fn(c, ctx):
        disc(c, center[0], center[1], 1.8, [P['gold1'], P['gold2'], P['gold3'], P['gold4']])
    return Item(2, fn)


def tongs_item(hand, ang):
    def fn(c, ctx):
        d = vec(ang); tip = add(hand, mul(d, 7)); n = (-d[1], d[0])
        capsule(c, hand, add(tip, mul(n, .6)), 1.2, STEEL, ink=False); capsule(c, hand, add(tip, mul(n, -.6)), 1.2, STEEL, ink=False)
        c.px(int(tip[0]), int(tip[1]), P['fire3'])
    return Item(1, fn)


def trail_item(center, a0, a1, rad, steps=7, col=(255, 255, 255, 120)):
    def fn(c, ctx):
        for i in range(steps):
            a = lerp(a0, a1, i / (steps - 1)); p = add(center, vec(a, rad))
            c.px(int(p[0]), int(p[1]), col)
            p2 = add(center, vec(a, rad - 1)); c.px(int(p2[0]), int(p2[1]), (col[0], col[1], col[2], col[3] // 2))
    return Item(2, fn)


# ------------------------------------------------------------------ heads
def _face(c, hx, hy, k, ramp=SKIN, eyes=True, w=2.6, h=1.9, dy=2.0):
    ell(c, hx, hy + dy * k, w * k, h * k, ramp, ink=False)
    if eyes:
        c.px(int(round(hx - 1.4 * k)), int(round(hy + (dy - .2) * k)), INK); c.px(int(round(hx + 1.3 * k)), int(round(hy + (dy - .2) * k)), INK)


def head_bare(c, hx, hy, k, hair, skin=SKIN):
    disc(c, hx, hy, 4.5 * k, skin)
    ell(c, hx, hy - 1.4 * k, 4.6 * k, 3.4 * k, hair, ink=False)                  # hair cap
    c.px(int(round(hx - 1.4 * k)), int(round(hy + 1.8 * k)), INK); c.px(int(round(hx + 1.3 * k)), int(round(hy + 1.8 * k)), INK)
    c.px(int(round(hx)), int(round(hy + 3.2 * k)), SKIN[0])


def head_bald(c, hx, hy, k, skin=SKIN):
    disc(c, hx, hy, 4.5 * k, skin)
    c.px(int(round(hx - 1.4 * k)), int(round(hy + 1.8 * k)), INK); c.px(int(round(hx + 1.3 * k)), int(round(hy + 1.8 * k)), INK)
    c.hline(int(hx - 2 * k), int(hy + 3.4 * k), int(4 * k), P['hr2'])                 # beard shade


def head_nasal(c, hx, hy, k, plume=None):
    disc(c, hx, hy, 4.9 * k, STEEL)
    _face(c, hx, hy, k, dy=2.7, w=2.4, h=1.5)
    c.vline(int(round(hx)), int(hy - 1 * k), int(4 * k), STEEL[3])                    # nasal bar
    c.hline(int(hx - 4 * k), int(hy + .4 * k), int(8 * k), STEEL[1])                  # rim
    for dx in (-3.2, 0, 3.2): c.px(int(round(hx + dx * k)), int(round(hy + .4 * k)), STEEL[4])
    c.px(int(round(hx - 2 * k)), int(round(hy - 2.6 * k)), P['fe6']); c.px(int(round(hx - 1 * k)), int(round(hy - 3 * k)), P['fe6'])
    if plume: c.vline(int(round(hx)), int(hy - 6 * k), int(4 * k), plume)


def head_kettle(c, hx, hy, k):
    ell(c, hx, hy + .8 * k, 6.4 * k, 5.6 * k, [STEEL[0], STEEL[1], STEEL[2], STEEL[3]])           # brim
    ell(c, hx, hy - .4 * k, 4.0 * k, 3.7 * k, STEEL, ink=True)
    c.px(int(round(hx - 1.5 * k)), int(round(hy - 2 * k)), P['fe6']); c.px(int(round(hx - 1 * k)), int(round(hy - 2.4 * k)), P['fe6'])
    c.hline(int(hx - 1 * k), int(hy + 5 * k), int(2 * k), SKIN[2])                         # chin peeks under the brim
    c.px(int(round(hx)), int(round(hy - .6 * k)), STEEL[4])


def head_hood(c, hx, hy, k, ramp=None):
    ramp = ramp or [P['gr0'], P['gr1'], P['gr2'], P['gr3']]
    ell(c, hx, hy - 2.4 * k, 4.2 * k, 3.4 * k, ramp)                              # hood tail behind (north)
    disc(c, hx, hy, 4.7 * k, ramp)
    _face(c, hx, hy, k, dy=2.6, w=2.3, h=1.6)
    c.hline(int(hx - 3 * k), int(hy + .6 * k), int(6 * k), ramp[0])


def head_sallet(c, hx, hy, k):
    ell(c, hx, hy - 3.2 * k, 3.6 * k, 3.0 * k, STEEL)                             # tail
    disc(c, hx, hy, 4.9 * k, STEEL)
    c.hline(int(hx - 3.4 * k), int(round(hy + 2.2 * k)), int(7 * k), INK)                 # visor slit
    c.hline(int(hx - 3 * k), int(round(hy + 3.2 * k)), int(6 * k), STEEL[1])
    c.px(int(round(hx - 2 * k)), int(round(hy - 2.4 * k)), P['fe6']); c.px(int(round(hx)), int(round(hy - 3 * k)), STEEL[4])
    c.hline(int(hx - 2 * k), int(hy - .4 * k), int(4 * k), TEAMR[2])


def head_straw(c, hx, hy, k, band=None):
    ell(c, hx, hy + .4 * k, 7.0 * k, 6.2 * k, [P['cl1'], P['cl2'], P['cl3'], P['par3']])
    for a in range(0, 360, 24):
        c.px(int(round(hx + math.cos(math.radians(a)) * 5.6 * k)), int(round(hy + .4 * k + math.sin(math.radians(a)) * 4.8 * k)), P['cl1'])
    ell(c, hx, hy - .3 * k, 3.7 * k, 3.4 * k, [P['cl2'], P['cl3'], P['par3'], P['par4']])
    ell(c, hx, hy + 1.6 * k, 3.6 * k, 1.0 * k, [band or P['br2']], ink=False)
    c.px(int(round(hx - 1.5 * k)), int(round(hy - 1.8 * k)), P['par5'])
    c.hline(int(hx - 1 * k), int(hy + 5.4 * k), int(2 * k), SKIN[2])


def head_cap(c, hx, hy, k, ramp):
    disc(c, hx, hy, 4.6 * k, SKIN)
    ell(c, hx, hy - .8 * k, 4.8 * k, 3.7 * k, ramp)
    ell(c, hx, hy + 1.2 * k, 4.2 * k, .9 * k, [ramp[0]], ink=False)
    c.px(int(round(hx - 1.4 * k)), int(round(hy + 2.2 * k)), INK); c.px(int(round(hx + 1.3 * k)), int(round(hy + 2.2 * k)), INK)
    c.px(int(round(hx - 1.5 * k)), int(round(hy - 2 * k)), ramp[-1])


def head_scarf(c, hx, hy, k, ramp):
    ell(c, hx, hy - 2.8 * k, 3.0 * k, 2.6 * k, ramp)                              # knot behind
    disc(c, hx, hy, 4.6 * k, SKIN)
    ell(c, hx, hy - 1.2 * k, 4.8 * k, 3.5 * k, ramp)
    c.hline(int(hx - 4 * k), int(round(hy + .6 * k)), int(8 * k), ramp[0])
    c.px(int(round(hx - 1.4 * k)), int(round(hy + 2.1 * k)), INK); c.px(int(round(hx + 1.3 * k)), int(round(hy + 2.1 * k)), INK)
    c.px(int(round(hx - 2 * k)), int(round(hy - 2.4 * k)), ramp[-1])


def head_great(c, hx, hy, k, plume=None):
    if plume:
        for i in range(5): c.px(int(round(hx - 1 + (i % 2))), int(round(hy - 4.4 * k - i)), plume[i % len(plume)]); c.px(int(round(hx + 1 - (i % 2))), int(round(hy - 4.4 * k - i)), plume[(i + 1) % len(plume)])
    disc(c, hx, hy, 5.2 * k, STEEL)
    c.hline(int(hx - 3.2 * k), int(round(hy + 1.8 * k)), int(6.4 * k), INK); c.hline(int(hx - 2 * k), int(round(hy + 3.0 * k)), int(4 * k), STEEL[1])
    c.vline(int(round(hx)), int(round(hy - 2 * k)), int(6 * k), STEEL[3])
    c.px(int(round(hx - 2 * k)), int(round(hy - 3 * k)), P['fe6']); c.px(int(round(hx - 1 * k)), int(round(hy - 3.4 * k)), P['fe6'])


def head_wide(c, hx, hy, k, ramp, feather=True):
    ell(c, hx, hy + .6 * k, 7.4 * k, 6.2 * k, ramp)
    ell(c, hx, hy - .4 * k, 3.8 * k, 3.3 * k, [ramp[1], ramp[2], ramp[3]])
    c.hline(int(hx - 3 * k), int(round(hy + 1 * k)), int(6 * k), P['gold3'])
    if feather:
        for i in range(5): c.px(int(round(hx + 3 + i * .6)), int(round(hy - 1 - i * .8)), P['rd4'] if i % 2 else P['rd5'])
    c.hline(int(hx - 1 * k), int(hy + 5.5 * k), int(2 * k), SKIN[2])


def head_robe_hood(c, hx, hy, k, ramp):
    ell(c, hx, hy - 2.2 * k, 4.8 * k, 3.6 * k, ramp)
    disc(c, hx, hy, 4.9 * k, ramp)
    ell(c, hx, hy + 1.8 * k, 2.4 * k, 1.8 * k, SKIN, ink=False)
    c.px(int(round(hx - 1.2 * k)), int(round(hy + 1.6 * k)), INK); c.px(int(round(hx + 1.1 * k)), int(round(hy + 1.6 * k)), INK)
    c.hline(int(hx - 3 * k), int(round(hy - .2 * k)), int(6 * k), ramp[0])


# ------------------------------------------------------------------ humanoid renderer
def render_humanoid(c, cx, cy, L, pose):
    """L = look dict, pose = dict(bob, lean, foot_l, foot_r, hand_r, hand_l, hx, hy, items)."""
    k = L.get('k', 1.0)
    bob = pose.get('bob', 0.0); lean = pose.get('lean', 0.0)
    tcx, tcy = cx + pose.get('tx', 0.0), cy + 2.6 * k + bob + lean
    sw = L.get('sw', 6.3) * k
    SR, SLf = (tcx - sw, tcy - 1.2 * k), (tcx + sw, tcy - 1.2 * k)
    head_c = (tcx + pose.get('hx', 0.0), tcy - 5.6 * k + pose.get('hy', 0.0))
    seated = pose.get('seated', False)
    c.ellipse(cx + 1.2, cy + 3.5, 9.5 * k, 7.5 * k, (0, 0, 0, 55)) if not pose.get('no_shadow') else None
    ctx = dict(SR=SR, SL=SLf, head=head_c, tc=(tcx, tcy), k=k)
    items = pose.get('items', [])
    for it in items:
        if it.z == 0: it.draw(c, ctx)
    cloth = L['cloth']; pants = L.get('pants', [P['cl1'], P['cl2'], P['cl3']])
    # legs + boots
    fl, fr = pose.get('foot_l', (0.0, 0.0)), pose.get('foot_r', (0.0, 0.0))
    if not L.get('skirt'):
        for side, f in ((-1, fr), (1, fl)):
            hip = (tcx + side * 2.8 * k, tcy + 2.2 * k)
            foot = (cx + side * 3.2 * k + f[0], cy + 7.2 * k + f[1])
            capsule(c, hip, foot, 3.2 * k, pants)
            if L.get('legwrap'):                                                # cross-gartered shins / knee pads
                for t_ in (.58, .8):
                    q = lerp2(hip, foot, t_); c.hline(int(round(q[0] - 1.5 * k)), int(round(q[1])), max(2, int(3 * k)), L['legwrap'])
            bx, by = foot
            ell(c, bx, by + 1.0 * k, 2.2 * k, 2.7 * k, [P['br1'], P['br2'], P['br3'], P['br4']])
            c.hline(int(bx - 1.5 * k), int(by + 2.8 * k), int(3 * k), P['ink'])
    else:
        for side, f in ((-1, fr), (1, fl)):
            foot = (cx + side * 3.0 * k + f[0], cy + 9.4 * k + f[1] * .6)
            ell(c, foot[0], foot[1], 2.1 * k, 1.8 * k, [P['br1'], P['br2'], P['br3']])
        skirt = L['skirt']
        ell(c, tcx, tcy + 3.4 * k, 7.6 * k, 6.0 * k, skirt)
        if L.get('hem'):                                                        # embroidered hem trim along the lower edge
            hm = L['hem']
            for n_, a_ in enumerate(range(18, 163, 9)):
                c.px(int(round(tcx + math.cos(math.radians(a_)) * 6.5 * k)), int(round(tcy + 3.4 * k + math.sin(math.radians(a_)) * 4.9 * k)), hm[n_ % len(hm)])
    # torso
    ell(c, tcx, tcy, 7.0 * k, 4.6 * k, cloth)
    if L.get('mail'):
        ell(c, tcx, tcy - .3 * k, 6.6 * k, 4.2 * k, L['mail'], ink=False)
        for i in range(-5, 6, 2): c.px(int(round(tcx + i * k)), int(round(tcy + 1 * k)), STEEL[1])
    if L.get('plate'):
        ell(c, tcx, tcy - .2 * k, 5.2 * k, 3.6 * k, L['plate'], ink=True)
        c.vline(int(round(tcx)), int(tcy - 3 * k), int(6 * k), STEEL[1]); c.px(int(round(tcx - 2 * k)), int(round(tcy - 2 * k)), P['fe6'])
    if L.get('collar'):
        ell(c, tcx, tcy - 3.0 * k, 3.6 * k, 1.6 * k, L['collar'], ink=False)
    # belt
    if L.get('belt', True):
        yb = int(round(tcy + 3.0 * k))
        c.hline(int(tcx - 5.8 * k), yb, int(11.6 * k), P['br1']); c.hline(int(tcx - 5.8 * k), yb + 1, int(11.6 * k), P['br2'])
        c.rect(int(round(tcx - 1)), yb - 0, 3, 2, P['gold3']); c.px(int(round(tcx)), yb, P['gold4'])
    # tabard / apron / skirt front in team colour
    if L.get('tabard'):
        tb = L['tabard']
        x0, x1 = int(round(tcx - 3.4 * k)), int(round(tcx + 3.4 * k))
        for yy in range(int(round(tcy - 1.4 * k)), int(round(tcy + 7.4 * k))):
            for xx in range(x0, x1 + 1):
                edge = xx in (x0, x1) or yy == int(round(tcy + 7.4 * k)) - 1
                c.px(xx, yy, INK if edge else (tb[3] if xx < tcx - 1 else (tb[1] if xx > tcx + 1 else tb[2])))
        c.hline(x0 + 1, int(round(tcy + 6.4 * k)), x1 - x0 - 1, P['gold2'])
        for i in range(x0 + 1, x1, 2): c.px(i, int(round(tcy + 7.4 * k)) - 2, INK)
    if L.get('apron'):
        ap = L['apron']
        x0, x1 = int(round(tcx - 3.8 * k)), int(round(tcx + 3.8 * k))
        for yy in range(int(round(tcy - 1.0 * k)), int(round(tcy + 7.0 * k))):
            for xx in range(x0, x1 + 1):
                edge = xx in (x0, x1) or yy == int(round(tcy + 7.0 * k)) - 1
                c.px(xx, yy, INK if edge else (ap[2] if xx < tcx else ap[1]))
        c.hline(x0 + 1, int(round(tcy + 1.4 * k)), x1 - x0 - 1, ap[3])
    if L.get('detail'): L['detail'](c, tcx, tcy, k)                               # extra clothing details (trim, stole, straps, pouches...)
    # arms
    sleeve = L.get('sleeve', cloth)
    hr = pose.get('hand_r', (-6.5 * k + tcx - cx, 5.0 * k)); hl = pose.get('hand_l', (6.5 * k + tcx - cx, 5.0 * k))
    HR_t = (cx + hr[0], cy + hr[1] + bob * .5); HL_t = (cx + hl[0], cy + hl[1] + bob * .5)
    arm = L.get('arm', 5.6) * k
    ER, HRc = ik2(SR, HR_t, arm, arm, -1)
    EL, HLc = ik2(SLf, HL_t, arm, arm, +1)
    ctx.update(HR=HRc, HL=HLc, ER=ER, EL=EL)
    front_items = [it for it in items if it.z == 1]
    behind_arm = [it for it in front_items if getattr(it, 'under_hands', False)]
    for side, S_, E_, H_ in ((-1, SR, ER, HRc), (1, SLf, EL, HLc)):
        capsule(c, S_, E_, 3.3 * k, sleeve)
        capsule(c, E_, H_, 3.0 * k, L.get('forearm', sleeve))
        if L.get('bracer'): capsule(c, lerp2(E_, H_, .45), lerp2(E_, H_, .85), 3.4 * k, L['bracer'], ink=False)
    for it in front_items: it.draw(c, ctx)
    for H_ in (HRc, HLc):                                                       # hands over the grips
        disc(c, H_[0], H_[1], 1.7 * k, L.get('glove', SKIN[:3]), ink=True)
    if L.get('pauldron'):
        for S_ in (SR, SLf): ell(c, S_[0], S_[1] - .3, 3.5 * k, 3.0 * k, L['pauldron'])
    for it in items:
        if it.z == 1.5: it.draw(c, ctx)
    # head
    shield_late = [it for it in items if it.z == 2]
    L['head'](c, head_c[0], head_c[1], k * L.get('hk', .84))
    for it in shield_late: it.draw(c, ctx)
    return ctx


# ------------------------------------------------------------------ fallen poses
def render_lying(c, cx, cy, L, stage, items_fn=None):
    """stage 0..2 : collapsing (approx), used for death frames 2-4 as a body lying across the cell."""
    k = L.get('k', 1.0)
    s = [0, 1, 2][min(stage, 2)]
    c.ellipse(cx + 1, cy + 2.5, 11 * k, 5.6 * k, (0, 0, 0, 50))
    cloth = L['cloth']
    off = (0, 0, 0.8)[s]
    # legs (to the right), torso, head (to the left)
    for dy_, f in ((-2.0, 0), (2.2, 1)):
        capsule(c, (cx + 3 * k, cy + dy_ * k), (cx + (9.5 + f * 1.2 - s * .6) * k, cy + (dy_ * 1.4) * k + 0.4), 3.6 * k, L.get('pants', [P['cl1'], P['cl2'], P['cl3']]))
        ell(c, cx + (11.2 + f * 1.2 - s * .6) * k, cy + dy_ * 1.4 * k + .4, 2.4 * k, 2.0 * k, [P['br1'], P['br2'], P['br3']])
    ell(c, cx - .5 * k, cy + .5, 6.4 * k, 5.2 * k, cloth)
    if L.get('mail'): ell(c, cx - .5 * k, cy + .5, 5.6 * k, 4.4 * k, L['mail'], ink=False)
    if L.get('tabard'):
        tb = L['tabard']; c.rect(int(cx - 1), int(cy - 2), 6, 5, tb[2]); c.hline(int(cx - 1), int(cy - 2), 6, tb[3])
    if L.get('lying'): L['lying'](c, cx, cy, k)
    arms = [((cx - 3 * k, cy - 4 * k), (cx - 7.5 * k, cy - 7.5 * k - s)), ((cx - 3 * k, cy + 5 * k), (cx - 7 * k + s, cy + 8.5 * k))]
    for (a_, b_) in arms:
        capsule(c, a_, b_, 3.2 * k, L.get('sleeve', cloth)); disc(c, b_[0], b_[1], 1.7 * k, SKIN[:3])
    hx, hy = cx - (9.6 - s * .4) * k, cy + (-.6 + s * .5) * k
    c.ellipse(hx + .8, hy + 1.8, 4.2 * k, 2.8 * k, (0, 0, 0, 40))
    L['head_lying'](c, hx, hy, k) if 'head_lying' in L else L['head'](c, hx, hy, k)
    if items_fn: items_fn(c, cx, cy)
