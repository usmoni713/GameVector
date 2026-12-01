"""A new, taller and more dramatic menu castle (200x210), drawn from code in the scene's moonlit-silhouette style.

Central keep with a needle spire + rose window, five conical-roofed towers, crenellated curtain walls with arcades,
lit gate, brazier on the right tower, rocky cliff base, moonlight rim from the upper left, glowing lancet windows
(warm gold - the castle_glow layer finds them by colour) and flag poles (flags are a separate animated part).
"""
import math
import numpy as np
from .core import Canvas
from .upgrade import hsh

W, H = 200, 210
GROUND = 178
FOOT = 198
ST = [(10, 10, 30), (18, 18, 44), (28, 28, 62), (40, 40, 84), (56, 56, 112), (82, 86, 148), (124, 130, 200)]
RF = [(14, 10, 36), (24, 18, 54), (38, 30, 80), (56, 46, 108), (82, 70, 142), (120, 106, 180)]
GOLD, GOLD_HI, GOLD_LO = (255, 198, 66), (255, 234, 156), (226, 150, 48)
FLAGS = [(31, 62), (76, 48), (128, 52), (102, 18), (150, 60)]          # pole tops (x, y) in castle coordinates


class _Art:
    def __init__(self):
        self.A = np.zeros((H, W, 4), np.uint8)

    def put(self, x, y, col, a=255):
        if 0 <= x < W and 0 <= y < H: self.A[y, x] = (*col[:3], a)

    def get(self, x, y):
        return tuple(int(v) for v in self.A[y, x]) if 0 <= x < W and 0 <= y < H else (0, 0, 0, 0)


def _cyl(t):
    return 5 if t < .10 else 4 if t < .24 else 3 if t < .42 else 2 if t < .70 else 1 if t < .88 else 0


def body(a, x0, x1, y0, y1, round_=True, dark=0, seed=1):
    w = x1 - x0
    for y in range(y0, y1):
        for x in range(x0, x1):
            t = (x - x0) / max(1, w - 1)
            idx = _cyl(t) if round_ else (4 if x - x0 < 2 else 1 if x1 - 1 - x < 3 else 2 if x - x0 < 5 else 2)
            r = y - y0
            if r % 5 == 0 and hsh(x, y, seed) < .75: idx -= 1                                  # mortar courses
            elif (x + (r // 5) * 3) % 8 == 0 and hsh(x, y, seed + 3) < .55: idx -= 1          # staggered joints
            elif hsh(x, y, seed + 5) < .05: idx += 1                                            # chipped stone
            if y > y1 - 14: idx -= 1 if hsh(x, y, seed + 7) < (y - (y1 - 14)) / 14 else 0       # darker at the foot
            a.put(x, y, ST[max(0, min(6, idx - dark))])


def crenel(a, x0, x1, y, mh=4, seed=2, round_=True, dark=0):
    w = x1 - x0
    for x in range(x0, x1):
        if (x - x0) % 6 < 4:
            for k in range(mh):
                t = (x - x0) / max(1, w - 1)
                idx = _cyl(t) if round_ else (4 if x - x0 < 2 else 2)
                if k == 0: idx = min(5, idx + 1)
                a.put(x, y - k, ST[max(0, idx - dark)])
    for x in range(x0, x1):                                                                     # machicolation shadows
        if (x - x0) % 6 in (1, 2, 3): a.put(x, y + 2, ST[0]); a.put(x, y + 3, ST[1])


def cone(a, cx, y_peak, y_base, hw, seed=4):
    for y in range(y_peak, y_base + 1):
        half = hw * (y - y_peak) / max(1, (y_base - y_peak)) + (2 if y >= y_base - 1 else 0)
        for x in range(int(cx - half), int(cx + half) + 1):
            t = (x - (cx - half)) / max(1, 2 * half)
            idx = _cyl(t)
            r = y - y_peak
            if r % 3 == 0: idx -= 1
            elif (x + (r // 3) * 2) % 4 == 0 and hsh(x, y, seed) < .6: idx -= 1
            if y >= y_base - 1: idx = 0
            a.put(x, y, RF[max(0, min(5, idx))])


def spire(a, cx, y_peak, y_base, hw, seed=6):
    for y in range(y_peak, y_base + 1):
        k = ((y - y_peak) / max(1, (y_base - y_peak))) ** 1.35
        half = hw * k
        for x in range(int(round(cx - half)), int(round(cx + half)) + 1):
            t = (x - (cx - half)) / max(1, 2 * half)
            idx = _cyl(t)
            if (y - y_peak) % 4 == 0: idx -= 1
            a.put(x, y, RF[max(0, min(5, idx))])
        if (y - y_peak) % 9 == 5 and y > y_peak + 6:                                           # crockets
            a.put(int(round(cx - half)) - 1, y, RF[4]); a.put(int(round(cx + half)) + 1, y, RF[1])


def finial(a, x, y):
    for k in range(7): a.put(x, y - k, RF[1])
    a.put(x, y - 7, GOLD_LO); a.put(x, y - 8, GOLD)


def lancet(a, cx, y0, h, w=3):
    hw = w // 2
    for y in range(y0 - 1, y0 + h + 1):
        for x in range(cx - hw - 1, cx + hw + 2): a.put(x, y, ST[0])                           # dark frame
    for dy in range(h):
        half = hw if dy >= (2 if w > 3 else 1) else max(0, hw - (2 if w > 3 else 1) + dy)
        for x in range(cx - half, cx + half + 1):
            core = abs(x - cx) <= (0 if w == 3 else 1)
            a.put(x, y0 + dy, GOLD_HI if core and dy > 1 else GOLD if dy < h - 1 else GOLD_LO)
    if w > 3 and h > 8:
        for x in range(cx - hw, cx + hw + 1): a.put(x, y0 + h // 2, ST[0])                       # transom
        for y in range(y0 + 2, y0 + h): a.put(cx, y, ST[0])


def slit(a, x, y, h=4):
    for k in range(h): a.put(x, y + k, ST[0])


def rose(a, cx, cy, r=4):
    for y in range(cy - r - 1, cy + r + 2):
        for x in range(cx - r - 1, cx + r + 2):
            d = math.hypot(x - cx, y - cy)
            if d <= r + 1: a.put(x, y, ST[0])
            if d <= r: a.put(x, y, GOLD_HI if d < 1.5 else GOLD)
    for k in range(8):
        ang = k * math.pi / 4
        for rr in range(2, r + 1): a.put(int(round(cx + math.cos(ang) * rr)), int(round(cy + math.sin(ang) * rr)), ST[0])


def gate(a, cx, y_bot, w=14, h=24):
    hw = w // 2
    for y in range(y_bot - h, y_bot):
        top = y - (y_bot - h)
        half = hw if top >= hw else int(math.sqrt(max(0, hw * hw - (hw - top) ** 2)))
        for x in range(cx - half - 1, cx + half + 2): a.put(x, y, ST[0])
        for x in range(cx - half, cx + half + 1):
            t = (y - (y_bot - h)) / h
            col = (int(150 + 105 * t), int(70 + 110 * t), int(30 + 40 * t))
            if (x - cx) % 3 == 0 or (top % 6 == 3 and top > hw): col = ST[0]                      # portcullis
            a.put(x, y, col)


def brazier(a, cx, y):
    for dx in range(-3, 4): a.put(cx + dx, y, ST[0])
    for dx in range(-2, 3): a.put(cx + dx, y + 1, ST[1])
    flame = [(0, -1, (255, 240, 150)), (0, -2, (255, 200, 80)), (-1, -1, (255, 170, 60)), (1, -1, (255, 170, 60)), (0, -3, (255, 150, 50)),
             (-1, -2, (240, 110, 40)), (1, -2, (240, 110, 40)), (-2, -1, (220, 90, 40)), (2, -1, (220, 90, 40)), (0, -4, (230, 100, 40)), (1, -3, (230, 100, 40))]
    for dx, dy, col in flame: a.put(cx + dx, y + dy, col)


def wall_torch(a, x, y):
    a.put(x, y + 1, ST[0]); a.put(x, y + 2, ST[0])
    a.put(x, y, (255, 236, 150)); a.put(x, y - 1, (255, 170, 60)); a.put(x - 1, y, (240, 120, 40)); a.put(x + 1, y, (240, 120, 40))


def arcade(a, x0, x1, y0, y1):
    for x in range(x0 + 2, x1 - 3, 7):
        for y in range(y0, y1):
            half = 2 if y - y0 > 2 else (1 if y - y0 > 0 else 0)
            for dx in range(-half, half + 1): a.put(x + dx, y, ST[0] if y - y0 < (y1 - y0) else ST[1])


def cliff(a, seed=9):
    ys = np.zeros(W)
    for k, (per, amp, ph) in enumerate(((2.3, 6, .3), (5.1, 3.5, 1.1), (11.0, 2.0, .7), (23.0, 1.1, 2.0))):
        ys += amp * np.sin(2 * math.pi * per * np.arange(W) / W + ph + seed)
    for x in range(W):
        top = int(GROUND + 2 + ys[x] + (max(0.0, abs(x - 100) - 86) / 14.0) ** 1.6 * 40 + 9 * math.exp(-((x - 102) / 10.0) ** 2))
        for y in range(top, H):
            r = y - top
            idx = 2 if r < 3 else 1
            if r % 6 == 0 and hsh(x, y, seed) < .5: idx = 0
            elif hsh(x // 2, y // 2, seed + 2) < .12: idx = 2
            if r < 2 and x < W * .8: idx = 3                                                     # moonlit ridge
            a.put(x, y, ST[idx])
    for k in range(6):                                                                           # worn steps down from the gate
        for dx in range(7): a.put(94 + dx - k * 2, 188 + k * 3 - 2, ST[3]) if 188 + k * 3 < H else None


def build():
    a = _Art()
    # --- distant towers (darker, no detail) for depth
    for (x0, x1, y0, py, hw) in ((44, 60, 112, 72, 11), (142, 158, 108, 66, 11)):
        body(a, x0, x1, y0, FOOT, dark=1, seed=11)
        cone(a, (x0 + x1) // 2, py, y0, hw)
    # --- curtain walls
    for (x0, x1) in ((38, 84), (120, 166)):
        body(a, x0, x1, 134, FOOT, round_=False, seed=21)
        crenel(a, x0, x1, 134, 4, round_=False)
        arcade(a, x0, x1, 150, 168)
    # --- towers
    towers = [(18, 44, 100, 64, 16), (64, 88, 92, 50, 14), (116, 140, 96, 54, 14)]
    for (x0, x1, y0, py, hw) in towers:
        body(a, x0, x1, y0, FOOT, seed=31 + x0)
        crenel(a, x0 - 1, x1 + 1, y0, 3)
        cone(a, (x0 + x1) // 2, py, y0 - 3, hw + 1)
    # right tower with brazier
    body(a, 158, 186, 108, FOOT, seed=61)
    crenel(a, 157, 187, 108, 4)
    brazier(a, 172, 104)
    # --- keep
    body(a, 82, 122, 80, FOOT, round_=False, seed=71)
    for x in range(78, 126):                                                                  # balcony ledge
        a.put(x, 119, ST[4] if x < 100 else ST[3]); a.put(x, 120, ST[1]); a.put(x, 121, ST[0])
    spire(a, 102, 22, 82, 17)
    for px in (84, 120):
        spire(a, px, 62, 82, 3)                                                                # corner pinnacles
    # --- openings
    for (cx, ys) in ((31, (116, 144)), (76, (68, 98, 126, 152)), (172, (126, 152))):
        for y in ys: lancet(a, cx, y, 7)
    for y in (72, 102, 132): lancet(a, 128, y, 7)
    lancet(a, 102, 96, 17, 5)
    rose(a, 102, 88 - 1, 4)
    for x in (92, 112): lancet(a, x, 130, 8)
    for x in (50, 62, 144, 156): slit(a, x, 142)
    lancet(a, 66, 142, 4, 3); lancet(a, 138, 144, 4, 3)
    gate(a, 102, GROUND + 2)
    wall_torch(a, 54, 160); wall_torch(a, 150, 160); wall_torch(a, 90, 168); wall_torch(a, 114, 168)
    # --- poles
    for (fx, fy) in FLAGS:
        for k in range(10): a.put(fx, fy + k - 0, RF[1])
        a.put(fx, fy - 1, GOLD)
    cliff(a)
    return _finish(a)


def _finish(a):
    """Moonlight rim from the upper left + soft shade on the lower right."""
    A = a.A; out = A.copy()
    for y in range(H):
        for x in range(W):
            if A[y, x, 3] == 0: continue
            L = x == 0 or A[y, x - 1, 3] == 0; U = y == 0 or A[y - 1, x, 3] == 0
            R = x == W - 1 or A[y, x + 1, 3] == 0; D = y == H - 1 or A[y + 1, x, 3] == 0
            c = A[y, x, :3].astype(float)
            if L or U:
                m = .55 if (L and U) else .42
                out[y, x, :3] = (c * (1 - m) + np.array((132, 140, 210)) * m).astype(np.uint8)
            elif R or D:
                out[y, x, :3] = (c * .72).astype(np.uint8)
    for y in range(H):
        for x in range(W):
            r_, g_, b_ = (int(v) for v in out[y, x, :3])
            if out[y, x, 3] and not (r_ > 200 and g_ > 90 and b_ < 140 and r_ > b_ + 60):
                out[y, x, :3] = (np.array(out[y, x, :3], float) * .86).astype(np.uint8)
    cv = Canvas(W, H); cv.a = out
    return cv


def flag(f, n=4, w=16, h=9):
    c = Canvas(w, h)
    for x in range(w):
        off = int(round(math.sin(x * .55 - f * math.pi / 2) * (1 + x / w * 1.4)))
        for y in range(1, h - 2):
            if x > w - 4 and abs(y - h // 2) < (x - (w - 5)) * .9: continue                      # swallow-tail
            col = (200, 40, 56) if y < 3 else (156, 24, 44) if y < h - 4 else (110, 16, 36)
            if y == 1: col = (255, 120, 120)
            c.px(x, y + 1 + off + 1, (*col, 255)) if 0 <= y + 2 + off < h + 3 else None
        c.px(x, 2 + off, (240, 200, 90, 255)) if x < 2 else None
    return c
