"""LOD1 'mini' unit sprites (14-24px) and LOD2 dot markers for 5000-unit battles.
Same API as units.py: drawn facing SOUTH, rotated for other directions, team via palette swap."""
from .core import *
from .units import TEAM, TEAMS, DIR_ROT, STEEL

MFRAMES = ['idle', 'walk0', 'walk1', 'attack']
CELLS = {'inf': 16, 'cav': 24, 'cart': 32}

HEAD = {'militia': [P['cl1'], P['cl2'], P['cl3']], 'swordsman': [P['fe2'], P['fe3'], P['fe5']],
        'spearman': [P['fe2'], P['fe3'], P['fe4']], 'archer': [P['gr1'], P['gr2'], P['gr3']],
        'crossbowman': [P['fe2'], P['fe4'], P['fe5']]}
BODY = {'militia': TEAM, 'swordsman': TEAM, 'spearman': [P['br2'], P['br3'], P['br4']],
        'archer': [P['br2'], P['br3'], P['br4']], 'crossbowman': [P['fe2'], P['fe3'], P['fe4']]}


def _mini_top_shield(c, x, y, w, col, vertical=False):
    """Tiny top-down shield: a thin plank (edge-on) with a bulging middle and a steel top edge."""
    if vertical:
        for dy in range(-w // 2, w // 2 + 1):
            bx = 1 if abs(dy) <= w // 4 else 0
            c.rect(x - 1, y + dy, 3 + bx, 1, P['ink']) if False else None
        c.rect(x - 2, y - w // 2 - 1, 5, w + 3, P['ink'])
        c.rect(x - 1, y - w // 2, 1, w + 1, STEEL[3]); c.rect(x, y - w // 2, 2, w + 1, col)
        c.rect(x + 2, y - 1, 1, 3, STEEL[4])
    else:
        c.rect(x - w // 2 - 1, y - 2, w + 3, 5, P['ink'])
        c.hline(x - w // 2, y - 1, w + 1, STEEL[3]); c.hline(x - w // 2, y, w + 1, col); c.hline(x - w // 2, y + 1, w + 1, col)
        c.rect(x - 1, y + 2, 3, 1, STEEL[4])


def _inf(name, frame):
    c = Canvas(16, 16)
    cx, cy = 8, 8
    walk = {'idle': 0, 'walk0': 1, 'walk1': -1, 'attack': 0}[frame]
    atk = 2 if frame == 'attack' else 0
    c.ellipse(cx, cy + 2, 6, 4, (0, 0, 0, 50))
    c.rect(cx - 3, cy + 4 + (1 if walk > 0 else 0), 2, 2, P['br1'])
    c.rect(cx + 1, cy + 4 + (1 if walk < 0 else 0), 2, 2, P['br1'])
    b = BODY[name]
    c.ellipse(cx, cy + 1, 4.6, 3.6, P['ink'])
    c.ellipse(cx, cy + 1, 3.8, 2.9, b[1]); c.hline(cx - 3, cy - 1, 6, b[2]) if False else c.hline(cx - 2, cy - 1, 4, b[2] if len(b) > 2 else b[1])
    c.hline(cx - 3, cy + 3, 7, b[0])
    if name in ('archer', 'crossbowman', 'spearman'):
        c.hline(cx - 2, cy + 1, 5, TEAM[2])
    h = HEAD[name]
    c.circle(cx, cy - 1.5, 3.0, P['ink']); c.circle(cx, cy - 1.5, 2.3, h[1]); c.px(cx - 1, cy - 2, h[2]); c.px(cx, cy - 3, h[2])
    x = cx + 5
    if name == 'militia':
        c.vline(x, 1 + atk * -1, 13, P['wood3']); c.px(x - 1, 13 + 0 + atk * -1, P['fe3']); c.px(x + 1, 13 + atk * -1, P['fe3'])
        _mini_top_shield(c, cx - 4, cy + 3, 4, P['wood3'])
    elif name == 'swordsman':
        _mini_top_shield(c, cx - 4, cy + 3, 5, TEAM[2])
        c.line(x, cy + 1, x, cy + 6 + atk, P['fe5']); c.px(x, cy + 1, P['gold2'])
    elif name == 'spearman':
        c.vline(x - 1, 0 - atk, 15, P['wood3']); c.px(x - 1, 15 - atk if 15 - atk < 16 else 15, P['fe5'])
        _mini_top_shield(c, cx - 4, cy + 3, 4, TEAM[2])
    elif name == 'archer':
        for i, (dx, dy) in enumerate(((-4, 10), (-3, 12), (-1, 13), (1, 13), (3, 12), (4, 10))): c.px(cx + dx, dy, P['wood3'])
        c.vline(cx, 9 + (1 if atk else 0), 6 - (1 if atk else 0), P['wood4'])
    else:
        c.hline(cx - 4, 11, 9, P['fe3']); c.vline(cx, 9, 5, P['wood3']); c.px(cx, 14 + (-1 if atk else 0), P['fe5'])
    return c


def _cav(name, frame):
    c = Canvas(24, 24); cx = 12
    walk = {'idle': 0, 'walk0': 1, 'walk1': -1, 'attack': 0}[frame]
    c.ellipse(cx, 13, 6, 9, (0, 0, 0, 50))
    for dx, dy, w in ((-3, 5, walk), (3, 5, -walk), (-3, 15, -walk), (3, 15, walk)):
        c.rect(cx + dx - 1, dy + w, 2, 3, P['ink'])
    c.ellipse(cx, 12, 4.4, 7.6, P['ink']); c.ellipse(cx, 12, 3.6, 6.8, P['br3']); c.vline(cx - 2, 8, 8, P['br4']); c.vline(cx + 2, 8, 8, P['br2'])
    c.ellipse(cx, 20, 2.6, 3, P['ink']); c.ellipse(cx, 20, 1.8, 2.2, P['br4'])
    c.ellipse(cx, 11, 3.2, 3, P['ink']); c.ellipse(cx, 11, 2.5, 2.3, TEAM[2]); c.circle(cx, 9, 2.3, P['ink']); c.circle(cx, 9, 1.6, STEEL[3])
    if name == 'heavy_cavalry':
        c.ellipse(cx, 13, 3.8, 5.6, TEAM[1]); c.hline(cx - 3, 11, 7, TEAM[3])
        _mini_top_shield(c, cx - 5, 12, 6, TEAM[3], vertical=True)
        c.vline(cx + 5, 0 - (2 if frame == 'attack' else 0), 22, P['wood3']); c.px(cx + 5, 21, P['fe5'])
    else:
        c.line(cx + 5, 10, cx + 5, 16 + (2 if frame == 'attack' else 0), P['fe5'])
    return c


def _cart(frame):
    c = Canvas(32, 32); walk = {'idle': 0, 'walk0': 1, 'walk1': -1, 'attack': 0}[frame]
    c.ellipse(16, 17, 9, 14, (0, 0, 0, 50))
    c.rect(6, 3, 3, 8, P['ink']); c.rect(23, 3, 3, 8, P['ink'])
    c.rect(8, 1, 16, 14, P['ink']); c.rect(9, 2, 14, 12, P['wood3']); c.hline(9, 2, 14, P['wood5'])
    c.rect(10, 3, 12, 3, TEAM[2]); c.ellipse(13, 9, 2.4, 2, P['sd3']); c.ellipse(19, 10, 2.4, 2, P['sd2'])
    c.rect(15, 15, 2, 4, P['ink'])
    c.ellipse(16, 24, 3.4, 6, P['ink']); c.ellipse(16, 24, 2.6, 5.2, P['br3'])
    for dx, w in ((-2, walk), (2, -walk)): c.rect(16 + dx - 1, 28 + w, 2, 3, P['ink'])
    c.circle(16, 12, 2.2, P['ink']); c.circle(16, 12, 1.5, TEAM[3])
    return c


def mini_frame(name, frame, team='blue', direction='s'):
    if name in ('militia', 'swordsman', 'spearman', 'archer', 'crossbowman'): cv = _inf(name, frame)
    elif name in ('light_cavalry', 'heavy_cavalry'): cv = _cav(name, frame)
    else: cv = _cart(frame)
    cv.outline(P['ink'])
    cv = cv.recolor(TEAMS.get(team, {}))
    k = DIR_ROT[direction]
    return cv.rot(k) if k else cv


def cell_of(name):
    if name in ('light_cavalry', 'heavy_cavalry'): return CELLS['cav']
    if name.startswith('supply'): return CELLS['cart']
    return CELLS['inf']


DOT_CLASSES = {'infantry': 3, 'ranged': 3, 'cavalry': 4, 'siege': 6, 'cart': 4}


def dot(cls, team):
    n = DOT_CLASSES[cls]; c = Canvas(n, n)
    base = P['bl3'] if team == 'blue' else P['rd3']; hi = P['bl5'] if team == 'blue' else P['rd5']; lo = P['bl1'] if team == 'blue' else P['rd1']
    c.rect(0, 0, n, n, base); c.hline(0, 0, n, hi); c.hline(0, n - 1, n, lo)
    if cls == 'ranged': c.px(n // 2, n // 2, P['white'])
    if cls == 'cart': c.px(n // 2, n // 2, P['gold3'])
    return c
