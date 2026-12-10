#!/usr/bin/env python3
"""Reference consumer. Builds previews using ONLY the generated atlases + JSON (what an engine would do).
   python3 demo_procgen.py [kitdir] [seed]"""
import os, sys, json, random, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pk.core import *
from pk.tools import nine_slice, text
from pk import terrain as TR
from PIL import ImageDraw, ImageFont

KIT = sys.argv[1] if len(sys.argv) > 1 else 'out'
ROOT = os.path.dirname(os.path.abspath(KIT))
D_CIV, D_GB, D_PT, D_CAMP = (os.path.join(ROOT, k) for k in ('civilians', 'game_buttons', 'pause_trade', 'campaign'))
SEED = int(sys.argv[2]) if len(sys.argv) > 2 else 7


# ================================================================== atlas readers
class Atlas_:
    def __init__(self, name, d=None):
        d = d or KIT
        self.js = json.load(open(f'{d}/{name}.json'))
        self.sheet = np.array(Image.open(f'{d}/{name}.png').convert('RGBA'))
        self.cache = {}

    def get(self, key):
        if key not in self.cache:
            f = self.js['frames'][key]['frame']
            c = Canvas(f['w'], f['h']); c.a = self.sheet[f['y']:f['y'] + f['h'], f['x']:f['x'] + f['w']].copy()
            self.cache[key] = c
        return self.cache[key]

    def meta(self, key): return self.js['frames'][key]

    def nine(self, key, w, h):
        m = self.meta(key)
        return nine_slice(self.get(key), m['slice'], w, h, m.get('center', 'tile') == 'tile')


class UnitAtlas:
    def __init__(self, name='units_atlas', d=None):
        d = d or KIT
        self.js = json.load(open(f'{d}/{name}.json'))
        self.sheet = np.array(Image.open(f'{d}/{name}.png').convert('RGBA'))
        self.cache = {}

    def get(self, unit, team, d, frame):
        fo = self.js.get('frames_order', [])
        if frame == 'idle' and 'idle' not in fo and 'idle0' in fo: frame = 'idle0'
        if frame == 'dead' and 'dead' not in fo: frame = [f for f in fo if f.startswith('dead')][-1]
        k = f'{unit}/{team}/{d}/{frame}'
        if k not in self.cache:
            x, y, w, h = self.js['frames'][k]
            c = Canvas(w, h); c.a = self.sheet[y:y + h, x:x + w].copy(); self.cache[k] = c
        return self.cache[k]


_FONTS = {}


def ttext(cv, s, x, y, size=9, col=None, shadow=P['ink'], bold=True, outline=False, center_w=None):
    """Crisp non-antialiased text (Cyrillic ok). Demo only - the game uses its own font."""
    col = col or P['par5']
    key = (size, bold)
    if key not in _FONTS:
        _FONTS[key] = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans%s.ttf' % ('-Bold' if bold else ''), size)
    f = _FONTS[key]
    bb = f.getbbox(s); w, h = bb[2] + 3, bb[3] + 3
    if center_w: x = x + (center_w - (bb[2] - bb[0])) // 2
    layer = Image.new('L', (w, h), 0); d = ImageDraw.Draw(layer); d.fontmode = '1'
    d.text((1, 1), s, font=f, fill=255)
    m = np.array(layer) > 127
    t = Canvas(w, h)
    if shadow is not None:
        sh = np.zeros_like(m)
        for dx, dy in ([(1, 0), (-1, 0), (0, 1), (0, -1), (1, 1)] if outline else [(0, 1)]):
            sh |= np.roll(np.roll(m, dy, 0), dx, 1)
        t.a[sh] = shadow
    t.a[m] = col
    cv.blit(t, x - 1, y - 1)


# ================================================================== siege scene
def battle_scene(W, H, ox, oy, cw, ch, seed=SEED, exp_sides=('n', 'e'), blue_sq=(10, 6), red_scale=1.0,
                 river=False, south_road=True, forest=True):
    """Procedural castle siege. ox/oy = castle top-left (multiples of 32), cw x ch = ring size in 32px cells."""
    rng = random.Random(seed)
    T = Atlas_('terrain'); S = Atlas_('structures'); Pr = Atlas_('props'); Sg = Atlas_('siege'); U = UnitAtlas()
    cv = Canvas(W, H)
    TW, TH = -(-W // 16), -(-H // 16)
    n1 = value_noise(TW, TH, 9, seed, 2); n2 = value_noise(TW, TH, 6, seed + 5, 2)
    kind = [['grass'] * TW for _ in range(TH)]
    for y in range(TH):
        for x in range(TW):
            if n1[y, x] > .64: kind[y][x] = 'dry_grass'
            elif n2[y, x] < .28: kind[y][x] = 'forest_floor'
    for y in range(TH):
        for x in range(TW):
            cv.blit(T.get(f'ground/{kind[y][x]}/{rng.randrange(4)}'), x * 16, y * 16)
    ix0, iy0, ix1, iy1 = ox + 32, oy + 32, ox + (cw - 1) * 32, oy + (ch - 1) * 32
    for ty in range(iy0 // 16, iy1 // 16):
        for tx in range(ix0 // 16, ix1 // 16):
            cv.blit(T.get(f'ground/flagstone/{rng.randrange(3)}'), tx * 16, ty * 16)
    gcx = ox + (cw // 2) * 32
    road = set(); water = set()
    for ty in range(0, oy // 16):
        off = int(math.sin(ty * .45 + seed) * 1.6) if ty < oy // 16 - 4 else 0
        for dx in (-1, 0): road.add((gcx // 16 + off + dx, ty))
    if south_road:
        for ty in range((oy + ch * 32) // 16, TH):
            off = int(math.sin(ty * .5 + seed) * 1.4)
            for dx in (-1, 0): road.add((gcx // 16 + off + dx, ty))
    if river:
        for ty in range(TH):
            cx = int(4 + math.sin(ty * .2 + seed) * 2.5 + ty * .05)
            for dx in range(-1, 2): water.add((cx + dx, ty))
    bits = [(0, -1, 1), (1, -1, 2), (1, 0, 4), (1, 1, 8), (0, 1, 16), (-1, 1, 32), (-1, 0, 64), (-1, -1, 128)]

    def autolay(cells, name, anim=False):
        for (x, y) in cells:
            if not (0 <= x < TW and 0 <= y < TH): continue
            m = 0
            for dx, dy, b in bits:
                nx, ny = x + dx, y + dy
                if (nx, ny) in cells or nx < 0 or nx >= TW or ny < 0 or ny >= TH: m |= b
            cv.blit(T.get(f'auto/{name}/{TR.BLOB_LOOKUP[m]}' + ('/f0' if anim else '')), x * 16, y * 16)
    autolay(water, 'water_on_grass', True); autolay(road, 'dirt_on_grass')
    for _ in range(TW * TH // 14):
        x, y = rng.randrange(TW), rng.randrange(TH)
        if (x, y) in water or (x, y) in road or (ix0 <= x * 16 < ix1 and iy0 <= y * 16 < iy1): continue
        cv.blit(T.get(f'decal/{rng.choice(["tuft", "tuft", "flowers_white", "flowers_yellow", "flowers_red", "pebbles"])}/{rng.randrange(3)}'), x * 16, y * 16)
    for _ in range(max(6, TW * TH // 60)):
        cv.blit(T.get(f'decal/scorch/{rng.randrange(3)}'), rng.randrange(TW) * 16, rng.randrange(max(1, oy // 16)) * 16)
    for _ in range(10):
        cv.blit(T.get(f'decal/cracks/{rng.randrange(3)}'), rng.randrange(ix0 // 16, ix1 // 16) * 16, rng.randrange(iy0 // 16, iy1 // 16) * 16)

    # ---- walls: 32px logic cells, sprite level (std/exp) per side
    ring = set()
    for x in range(cw): ring.add((x, 0)); ring.add((x, ch - 1))
    for y in range(ch): ring.add((0, y)); ring.add((cw - 1, y))
    gate_x = {cw // 2 - 1, cw // 2}
    lv = lambda side: 'exp' if side in exp_sides else 'std'
    objs = []
    slot_cells = []

    def side_of(c):
        x, y = c
        return 'n' if y == 0 else ('s' if y == ch - 1 else ('w' if x == 0 else 'e'))
    corners = {(0, 0): ('n', 'w'), (cw - 1, 0): ('n', 'e'), (0, ch - 1): ('s', 'w'), (cw - 1, ch - 1): ('s', 'e')}
    corner_level = {c: ('exp' if all(s in exp_sides for s in sides) else 'std') for c, sides in corners.items()}
    for (x, y) in sorted(ring):
        if y in (0, ch - 1) and x in gate_x: continue
        m = 0
        for b, dx, dy in ((1, 0, -1), (2, 1, 0), (4, 0, 1), (8, -1, 0)):
            if (x + dx, y + dy) in ring: m |= b
        side = side_of((x, y)); level = corner_level.get((x, y)) or lv(side)
        key = f'wall_{level}_stone/{m}'
        o = -8 if level == 'exp' else 0
        cv.blit(S.get(key), ox + x * 32 + o, oy + y * 32 + o)
        if (x, y) not in corners: slot_cells.append((key, ox + x * 32 + o, oy + y * 32 + o, side))
    for side, yy in (('n', 0), ('s', ch - 1)):
        level = lv(side)
        g = S.get(f'gate_{level}/' + ('reinforced_closed' if side == 'n' else 'wood_open'))
        cv.blit(g, ox + (cw // 2 - 1) * 32, oy + yy * 32 - (8 if level == 'exp' else 0))
    tower_slots = []
    for (x, y), c_lv in corner_level.items():
        key = f'tower_{c_lv}/round'
        tw = S.get(key); tm = S.meta(key)
        tx, ty = ox + x * 32 + 16 - tw.w // 2, oy + y * 32 + 16 - tw.h // 2
        cv.blit(tw, tx, ty)
        tower_slots.append((tx, ty, tm['slots'], tw.w))

    # ---- keep roof + skylights
    kw, kh = 7, 4
    kx = ox + (cw * 32) // 2 - (kw * 16) // 2; ky = iy1 - kh * 16 - 14
    for j in range(kh):
        for i in range(kw):
            part = ('t' if j == 0 else ('b' if j == kh - 1 else '')) + ('l' if i == 0 else ('r' if i == kw - 1 else ''))
            cv.blit(S.get(f'roof/red/{part or "c"}'), kx + i * 16, ky + j * 16)
    for i in range(1, kw - 1): cv.blit(S.get('roof/ridge'), kx + i * 16, ky + 24)
    cv.blit(S.get('door/wood'), kx + 3 * 16, ky + kh * 16 - 8)
    for (sx, sy) in ((ix0 + 14, iy0 + 14), (ix1 - 30, iy0 + 14), (ix0 + 14, iy1 - 30), (ix1 - 30, iy1 - 30)):
        cv.blit(S.get('roof/skylight'), sx, sy)

    def unit(name, team, d, f, cx, cy):
        im = U.get(name, team, d, f)
        objs.append((cy + im.h // 2, im, int(cx - im.w / 2), int(cy - im.h / 2)))

    def block(name, team, d, x, y, cols, rows, spx, spy, frames=('idle',)):
        for r in range(rows):
            for c_ in range(cols):
                unit(name, team, d, frames[(r * 3 + c_) % len(frames)], x + (c_ - (cols - 1) / 2) * spx, y + r * spy)

    # ---- defenders: every wall slot (2 abreast std / 3 abreast exp) + full towers
    n_wall = 0
    for key, sx, sy, side in slot_cells:
        for i, (px_, py_) in enumerate(S.meta(key)['slots']):
            if rng.random() > .42: continue
            nm = 'archer' if (i + (sx // 16)) % 3 else 'crossbowman'
            unit(nm, 'blue', side, rng.choice(['idle', 'idle', 'attack0', 'attack1', 'attack2']), sx + px_, sy + py_); n_wall += 1
    n_tower = 0
    for tx, ty, sl, D in tower_slots:
        for i, (px_, py_) in enumerate(sl):
            dx, dy = px_ - D / 2, py_ - D / 2
            d = ('e' if dx > 0 else 'w') if abs(dx) > abs(dy) else ('s' if dy > 0 else 'n')
            unit('crossbowman' if i % 3 == 0 else 'archer', 'blue', d, rng.choice(['idle', 'attack0', 'attack1', 'attack2']), tx + px_, ty + py_ + 2); n_tower += 1
    # ---- swordsmen SQUARE behind the north gate, spearmen flanks, cavalry reserve
    sq_c, sq_r = blue_sq
    block('swordsman', 'blue', 'n', gcx, iy0 + (30 if (iy1 - iy0) > 200 else 20), sq_c, sq_r, 14, 14, ('idle', 'idle', 'walk0', 'idle'))
    if (iy1 - iy0) > 200:
        block('spearman', 'blue', 'n', ix0 + 70, iy0 + 42, 4, 4, 14, 14)
        block('spearman', 'blue', 'n', ix1 - 70, iy0 + 42, 4, 4, 14, 14)
    for i in range(3): unit('heavy_cavalry', 'blue', 'n', 'idle', ix0 + 40 + i * 30, iy1 - 48)
    for i in range(3): unit('light_cavalry', 'blue', 'n', 'idle', ix1 - 40 - i * 28, iy1 - 48)
    # ---- supply wagons (new unit)
    unit('supply_cart', 'blue', 'w', 'walk1', kx - 36, ky + 34)
    unit('supply_cart_empty', 'blue', 'e', 'walk2', kx + kw * 16 + 36, ky + 30)
    if south_road:
        unit('supply_cart', 'blue', 'n', 'walk0', gcx - 8, oy + ch * 32 + 44)
        unit('supply_cart', 'blue', 'n', 'walk2', gcx - 10, oy + ch * 32 + 104)
        unit('militia', 'blue', 'n', 'walk1', gcx + 12, oy + ch * 32 + 34)
    for (x_, y_, k_) in ((ix0 + 14, iy0 + 62, 'barrel'), (ix0 + 14, iy0 + 78, 'barrel'), (ix1 - 24, iy0 + 62, 'crate'), (ix1 - 24, iy0 + 82, 'crate'), (kx - 14, ky - 2, 'haystack')):
        objs.append((y_ + 16, Pr.get(k_), x_, y_))
    objs.append((iy1 - 40, Pr.get('well'), ix0 + 12, iy1 - 72))
    for (tx, ty, sl, D) in tower_slots:
        objs.append((ty + D + 30, Pr.get('banner/blue/%d' % rng.randrange(4)), tx + D // 2 - 8, ty - 22))
    objs.append((oy + 40, Pr.get('banner/blue/1'), gcx - 46, oy - 26)); objs.append((oy + 40, Pr.get('banner/blue/3'), gcx + 30, oy - 26))

    # ---- besiegers: ram at the gate, catapults, squares, cavalry
    rs = red_scale
    ram = Sg.get('ram/1'); objs.append((oy + 2, ram, gcx - ram.w // 2, oy - ram.h + 8))
    for i in range(6): unit('militia', 'red', 's', ['walk0', 'walk1', 'walk2', 'walk3'][i % 4], gcx + (-26 if i % 2 else 26), oy - 56 + (i // 2) * 14)
    fy = oy * 0.55
    block('swordsman', 'red', 's', gcx - 130 * rs, fy, int(8 * rs) or 4, 4, 14, 14, ('walk0', 'walk1', 'walk2', 'walk3'))
    block('militia', 'red', 's', gcx + 130 * rs, fy + 4, int(8 * rs) or 4, 4, 14, 14, ('walk1', 'walk2', 'walk3', 'walk0'))
    block('spearman', 'red', 's', gcx - 20, oy * 0.36, int(10 * rs) or 4, 3, 14, 14, ('walk0', 'walk2'))
    block('archer', 'red', 's', gcx + 60, oy * 0.27, int(8 * rs) or 4, 2, 15, 15, ('attack0', 'attack1', 'idle'))
    block('crossbowman', 'red', 's', gcx - 110, oy * 0.24, int(6 * rs) or 3, 2, 15, 15, ('attack1', 'idle'))
    for i in range(3): unit('heavy_cavalry', 'red', 's', ['walk0', 'walk1', 'walk2'][i], gcx - 215 * rs + i * 34, oy * 0.5)
    for i in range(4): unit('light_cavalry', 'red', 's', ['walk1', 'walk2', 'walk3', 'walk0'][i], gcx + 215 * rs - i * 30, oy * 0.45)
    for dx, f in ((-80, 0), (30, 1), (110, 0)):
        c_ = Sg.get(f'catapult/{f}'); objs.append((oy * 0.2 + 20, c_, gcx + dx * rs - 20, oy * 0.14))
        for j in range(3): unit('militia', 'red', 's', 'idle', gcx + dx * rs + (j - 1) * 14, oy * 0.14 + 52)
    objs.append((oy * 0.1 + 56, Sg.get('trebuchet/0'), gcx - 180 * rs, oy * 0.02))
    objs.append((oy * .65 + 40, Sg.get('siege_tower/red'), gcx + 70 * rs, oy * .50))
    for dx in (-100, 108):
        objs.append((oy - 10, Sg.get('ladder'), gcx + dx, oy - 40))
        for j in range(3): unit('militia', 'red', 's', 'walk%d' % j, gcx + dx + 6, oy - 60 - j * 12)
    for (dx, dy, k_) in ((-250, 0.42, 'banner/red/0'), (250, 0.38, 'banner/red/2'), (-60, 0.6, 'banner/red/1'), (160, 0.55, 'banner/red/3')):
        objs.append((oy * dy + 40, Pr.get(k_), gcx + dx * rs, oy * dy - 20))
    objs.append((oy * .1 + 30, Pr.get('tent'), gcx + 280 * rs, oy * .08)); objs.append((oy * .1 + 60, Pr.get('campfire/2'), gcx + 252 * rs, oy * .13))
    # ---- projectiles + impact fx
    for i in range(26):
        objs.append((99999, Sg.get('projectile/arrow').rot(1), int(ox + 40 + rng.random() * (cw * 32 - 80)), int(oy - 20 - rng.random() * oy * .3)))
    for i in range(10):
        objs.append((99999, Sg.get('projectile/arrow').rot(3), int(gcx - 120 + rng.random() * 240), int(oy * .25 + rng.random() * oy * .3)))
    objs.append((99999, Sg.get('projectile/boulder'), gcx + 44, oy - 28)); objs.append((99999, Sg.get('projectile/fireball'), gcx - 60, oy - 20))
    objs.append((99999, Sg.get('fx/explosion/2'), gcx + 76, oy - 10)); objs.append((99999, Sg.get('fx/flame/1'), gcx - 4, oy - 24))
    objs.append((99999, Sg.get('fx/dust/1'), gcx - 20, oy - 8))
    if forest:
        for _ in range(TW * TH // 12):
            x, y = rng.randrange(TW), rng.randrange(TH)
            px_, py_ = x * 16, y * 16
            if (x, y) in water or (x, y) in road or (x - 1, y) in road: continue
            if ox - 24 <= px_ <= ox + cw * 32 + 24 and oy - 24 <= py_ <= oy + ch * 32 + 24: continue
            if abs(px_ - gcx) < 340 * rs and py_ < oy: continue
            k = rng.choice(['tree/oak/0', 'tree/oak/1', 'tree/oak/2', 'tree/pine/0', 'tree/pine/1', 'tree/small/0', 'bush/0', 'bush/1', 'rock/0', 'rock/1'])
            objs.append((py_ + 16, Pr.get(k), px_ - 4, py_ - 6))
    for _, im, x, y in sorted(objs, key=lambda o: o[0]):
        cv.blit(im, x, y)
    cv.stats = dict(wall_archers=n_wall, tower_archers=n_tower, objects=len(objs))
    return cv


# ================================================================== main menu over the siege scene
def menu_battle():
    cv = battle_scene(640, 360, 224, 128, 12, 7, seed=11, exp_sides=('n',), blue_sq=(8, 4), red_scale=.8)
    UIa = Atlas_('ui'); IC = Atlas_('icons'); W, H = cv.w, cv.h
    sh = Canvas(W, H)
    xs = np.arange(W)[None, :]; ys = np.arange(H)[:, None]
    a = np.clip(190 * (1 - xs / 250.0), 0, 190) + np.clip(60 * ((np.abs(xs - W / 2) / (W / 2)) ** 3 + (np.abs(ys - H / 2) / (H / 2)) ** 3), 0, 90)
    sh.a[..., 0] = 10; sh.a[..., 1] = 12; sh.a[..., 2] = 26; sh.a[..., 3] = np.clip(a, 0, 220).astype(np.uint8)
    cv.blit(sh, 0, 0)
    cv.blit(UIa.nine('panel/wood', 196, 64), 14, 12)
    ttext(cv, 'ЖЕЛЕЗНЫЕ ВРАТА', 14, 20, 16, P['gold4'], P['ink'], outline=True, center_w=196)
    ttext(cv, 'ОСАДА СЕВЕРА', 14, 46, 11, P['par4'], P['ink'], center_w=196)
    for i, (label, st) in enumerate([('ИГРАТЬ', 'green'), ('КАМПАНИЯ', 'wood'), ('НАСТРОЙКИ', 'wood'), ('ВЫХОД', 'red')]):
        x, y = 30, 100 + i * 40
        cv.blit(UIa.nine(f'button/{st}/{"hover" if i == 1 else "normal"}', 164, 30), x, y)
        ttext(cv, label, x, y + 9, 11, P['par5'], P['ink'], center_w=164)
    for i, ic in enumerate(['sound_on', 'music', 'fullscreen', 'help']):
        cv.blit(UIa.get(f'button_icon/wood/{"hover" if i == 2 else "normal"}'), 30 + i * 26, 320)
        cv.blit(IC.get(f'icon/{ic}'), 32 + i * 26, 322)
    return cv


# ================================================================== walls showcase
def walls_showcase():
    S = Atlas_('structures'); U = UnitAtlas(); M = UnitAtlas('units_lod')
    cv = Canvas(560, 330, (98, 148, 78, 255))
    ttext(cv, 'СТЕНА: ОБЫЧНАЯ (2 В РЯД)  →  РАСШИРЕННАЯ (3 В РЯД)', 8, 6, 10, P['white'], P['ink'])
    for level, y in (('std', 28), ('exp', 74)):
        key = f'wall_{level}_stone/10'
        n = 6
        for i in range(n):
            cv.blit(S.get(key), 8 + i * 32, y)
        sl = S.meta(key)['slots']; xs = sorted({p_[0] for p_ in sl}); xm = xs[len(xs) // 2]
        for i in range(n):
            for (px_, py_) in sl:
                if px_ != xm: continue                          # one column per cell = the cross-section
                nm = 'archer' if (int(py_) // 12 + i) % 2 else 'crossbowman'
                im_ = U.get(nm, 'blue', 'n', 'attack1' if i % 2 else 'idle'); cv.blit(im_, 8 + i * 32 + int(px_) - im_.w // 2, y + int(py_) - im_.h // 2)
    ttext(cv, 'обычная: клетка 32 px, дорожка 24 px = 2 юнита', 210, 40, 9, P['white'], P['ink'])
    ttext(cv, 'расширенная: спрайт 48 px, дорожка 40 px = 3 юнита', 210, 90, 9, P['white'], P['ink'])
    x = 8
    for lvl, y0 in (('std', 140), ('exp', 130)):
        for shape in ('round', 'square'):
            key = f'tower_{lvl}/{shape}'; t = S.get(key); m = S.meta(key)
            cv.blit(t, x, y0)
            for i, (px_, py_) in enumerate(m['slots']):
                dx, dy = px_ - t.w / 2, py_ - t.h / 2
                d = ('e' if dx > 0 else 'w') if abs(dx) > abs(dy) else ('s' if dy > 0 else 'n')
                cv.blit(M.get('crossbowman' if i % 3 == 0 else 'archer', 'blue', d, 'idle'), x + int(px_) - 8, y0 + int(py_) - 8)
            ttext(cv, f'{m["capacity"]} стрелков', x, y0 + t.h + 3, 9, P['white'], P['ink'])
            x += t.w + 8
    gx = 8
    for lvl in ('std', 'exp'):
        for op in ('closed', 'open'):
            cv.blit(S.get(f'gate_{lvl}/reinforced_{op}'), gx, 285 + (0 if lvl == 'std' else -6)); gx += 68
    return cv


# ================================================================== 5000 unit stress preview
def mass_5000(seed=3):
    """2 x 2500 units drawn from the LOD1 atlas in battalions (gaps between blocks)."""
    L = UnitAtlas('units_lod'); rng = random.Random(seed)
    W, H = 1280, 640
    cv = Canvas(W, H)
    T = Atlas_('terrain')
    for y in range(0, H, 16):
        for x in range(0, W, 16):
            cv.blit(T.get(f'ground/{rng.choice(["grass", "grass", "dry_grass"])}/{rng.randrange(4)}'), x, y)
    groups = [('swordsman', 10), ('militia', 6), ('spearman', 10), ('archer', 10), ('crossbowman', 8)]      # 44 columns
    objs = []; total = 0
    for team, d, x0, sgn in (('blue', 'e', 40, 1), ('red', 'w', W - 40, -1)):
        x = x0
        for gi, (nm, ncol) in enumerate(groups):
            for c_ in range(ncol):
                for r in range(50):
                    yy = 40 + r * 9.6 + (r // 10) * 8
                    xx = x + sgn * c_ * 8.5
                    im = L.get(nm, team, d, rng.choice(['idle', 'walk0', 'walk1']))
                    objs.append((yy, im, int(xx + rng.randint(-1, 1) - im.w / 2), int(yy + rng.randint(-1, 1) - im.h / 2))); total += 1
            x += sgn * (ncol * 8.5 + 8)
        x += sgn * 6
        for c_ in range(6):
            for r in range(50):
                yy = 36 + r * 9.8 + (r // 10) * 8
                im = L.get('heavy_cavalry' if c_ % 2 else 'light_cavalry', team, d, rng.choice(['idle', 'walk0', 'walk1']))
                objs.append((yy, im, int(x + sgn * c_ * 12 - im.w / 2), int(yy - im.h / 2))); total += 1
    for _, im, x, y in sorted(objs, key=lambda o: o[0]):
        cv.blit(im, x, y)
    cv.stats = total
    return cv


# ================================================================== city
def _lay_auto(cv, T, cells, name, tw, th, anim=False):
    bits = [(0, -1, 1), (1, -1, 2), (1, 0, 4), (1, 1, 8), (0, 1, 16), (-1, 1, 32), (-1, 0, 64), (-1, -1, 128)]
    for (x, y) in cells:
        if not (0 <= x < tw and 0 <= y < th): continue
        m = 0
        for dx, dy, b in bits:
            nx, ny = x + dx, y + dy
            if (nx, ny) in cells or nx < 0 or nx >= tw or ny < 0 or ny >= th: m |= b
        cv.blit(T.get(f'auto/{name}/{TR.BLOB_LOOKUP[m]}' + ('/f0' if anim else '')), x * 16, y * 16)


def city_scene(W=800, H=480, seed=5):
    """Procedural town: cobble streets (blob autotile), plaza with fountain, houses of random shape/roof,
    4 warehouses with stock, carts and people on the roads."""
    rng = random.Random(seed)
    T = Atlas_('terrain'); Bd = Atlas_('buildings'); Cp = Atlas_('city_props'); Pr = Atlas_('props'); U = UnitAtlas()
    cv = Canvas(W, H); TW, TH = W // 16, H // 16
    n1 = value_noise(TW, TH, 9, seed, 2)
    for y in range(TH):
        for x in range(TW):
            k = 'dry_grass' if n1[y, x] > .66 else 'grass'
            cv.blit(T.get(f'ground/{k}/{rng.randrange(4)}'), x * 16, y * 16)
    roads_h = [(5, 2), (14, 2), (23, 2)]; roads_v = [(11, 2), (25, 2), (38, 2)]
    plaza = (21, 11, 10, 8)                                  # x, y, w, h (tiles)
    road = set()
    for (ry, th_) in roads_h:
        for y in range(ry, ry + th_):
            for x in range(TW): road.add((x, y))
    for (rx, tw_) in roads_v:
        for x in range(rx, rx + tw_):
            for y in range(TH): road.add((x, y))
    for y in range(plaza[1], plaza[1] + plaza[3]):
        for x in range(plaza[0], plaza[0] + plaza[2]): road.add((x, y))
    _lay_auto(cv, T, road, 'cobble_on_grass', TW, TH)
    for y in range(plaza[1] + 1, plaza[1] + plaza[3] - 1):                    # paving inside the plaza
        for x in range(plaza[0] + 1, plaza[0] + plaza[2] - 1):
            cv.blit(T.get(f'ground/paving/{rng.randrange(4)}'), x * 16, y * 16)
    for _ in range(60):
        x, y = rng.randrange(TW), rng.randrange(TH)
        if (x, y) in road: cv.blit(T.get(f'decal/{rng.choice(["puddle", "moss", "pebbles"])}/{rng.randrange(3)}'), x * 16, y * 16)
    objs = []
    occupied = []

    def put(key, x, y, atlas=Bd, sort=None):
        im = atlas.get(key); objs.append(((y + im.h) if sort is None else sort, im, int(x), int(y))); occupied.append((x, y, x + im.w, y + im.h)); return im

    def free(x0, y0, x1, y1):
        return not any(x0 < b[2] and b[0] < x1 and y0 < b[3] and b[1] < y1 for b in occupied)
    shapes = ['hut', 'house_3x2', 'house_4x2', 'house_3x3', 'house_L', 'house_T', 'house_U', 'long_hall', 'inn', 'round']
    mats = list(['red', 'thatch', 'slate', 'brown', 'blue', 'green'])
    seg_x = [(0, 11), (13, 25), (27, 38), (40, TW)]
    cim = Bd.get('civic/chapel/slate'); put('civic/chapel/slate', 14 * 16 + 8, 14 * 16 - 8 - cim.h)
    wh_plan = {(0, 23): [('food', 'full'), ('equipment', 'half')], (1, 23): [('arrows', 'full'), ('swords', 'half')]}
    for (ry, _) in roads_h:
        bottom = ry * 16 - 8
        for si, (xa, xb) in enumerate(seg_x):
            x = xa * 16 + 6
            plan = wh_plan.get((si, ry))
            if plan: x = xa * 16 + 2
            if plan:
                for kind, st in plan:
                    im = Bd.get(f'warehouse/{kind}/{st}'); y0 = ry * 16 - 3 - im.h
                    if x + im.w <= xb * 16:
                        put(f'warehouse/{kind}/{st}', x, y0); x += im.w + 4
                continue
            while x < xb * 16 - 40:
                shp = rng.choice(shapes); mat = rng.choice(mats)
                if shp == 'inn' and rng.random() < .5: shp = 'house_3x2'
                key = f'house/{shp}/{mat}'
                if key not in Bd.js['frames']: continue
                im = Bd.get(key)
                if x + im.w > xb * 16: x += 16; continue
                y0 = bottom - im.h
                box = (x, y0, x + im.w, y0 + im.h)
                px0, py0, pw, ph = plaza[0] * 16, plaza[1] * 16, plaza[2] * 16, plaza[3] * 16
                if y0 < 0 or box[2] > px0 and box[0] < px0 + pw and box[3] > py0 and box[1] < py0 + ph or not free(*box):
                    x += 16; continue
                put(key, x, y0)
                if rng.random() < .5: put('street/flower_box', x + 6 + rng.randrange(max(1, im.w - 24)), bottom - 4, Cp)
                x += im.w + rng.choice([10, 18, 26])
    # chapel near the plaza (north side)
    # plaza: fountain, stalls, benches
    pcx, pcy = (plaza[0] + plaza[2] / 2) * 16, (plaza[1] + plaza[3] / 2) * 16
    objs.append((pcy + 26, Cp.get('street/fountain/1'), int(pcx - 24), int(pcy - 24)))
    for i, col in enumerate(['red', 'blue', 'green', 'yellow', 'red', 'blue']):
        sx = plaza[0] * 16 + 14 + (i % 3) * 52; sy = (plaza[1] + 1) * 16 + (0 if i < 3 else (plaza[3] - 3) * 16 - 4)
        objs.append((sy + 22, Cp.get(f'street/stall/{col}'), sx, sy))
    for dx in (-50, 30): objs.append((pcy + 40, Cp.get('street/bench'), int(pcx + dx), int(pcy + 30)))
    for (x, y) in ((plaza[0] * 16 + 4, plaza[1] * 16 + 4), ((plaza[0] + plaza[2]) * 16 - 14, plaza[1] * 16 + 4), (plaza[0] * 16 + 4, (plaza[1] + plaza[3]) * 16 - 20), ((plaza[0] + plaza[2]) * 16 - 14, (plaza[1] + plaza[3]) * 16 - 20)):
        objs.append((y + 16, Cp.get('street/lamp/0'), x, y))
    # lamps along streets
    for (ry, _) in roads_h:
        for x in range(40, W - 20, 96):
            if plaza[0] * 16 - 10 < x < (plaza[0] + plaza[2]) * 16 + 10 and abs(ry - 14) < 3: continue
            objs.append((ry * 16 + 40, Cp.get('street/lamp/%d' % (x // 96 % 2)), x, ry * 16 - 4))
    # trees / bushes in free gaps
    for _ in range(140):
        x, y = rng.randrange(TW), rng.randrange(TH)
        if (x, y) in road or (x - 1, y) in road or (x, y + 1) in road: continue
        px_, py_ = x * 16, y * 16
        im = Pr.get(rng.choice(['tree/oak/0', 'tree/oak/1', 'tree/small/0', 'tree/pine/0', 'bush/0', 'bush/1', 'bush/2']))
        if free(px_, py_ - 6, px_ + im.w, py_ - 6 + im.h):
            objs.append((py_ + im.h - 6, im, px_, py_ - 6)); occupied.append((px_, py_ - 6, px_ + im.w, py_ - 6 + im.h))
    # people and wagons on the streets
    main_y = 14 * 16 + 18
    for i, (x, f, d) in enumerate([(60, 'walk0', 'e'), (150, 'walk2', 'e'), (480, 'walk1', 'w'), (610, 'walk3', 'w'), (700, 'walk0', 'e')]):
        im = U.get('supply_cart' if i % 2 == 0 else 'supply_cart_empty', 'blue', d, f); objs.append((main_y + 30, im, x - 24, main_y - 24))
    for (x, y, d) in [(330, main_y - 6, 'e'), (350, main_y + 8, 'w'), (290, 8 * 16 + 20, 's'), (520, 24 * 16 + 14, 'e'), (200, 24 * 16 + 4, 'w'), (410, 6 * 16 + 6, 'e')]:
        im = U.get(rng.choice(['militia', 'swordsman', 'spearman', 'archer']), 'blue', d, rng.choice(['walk0', 'walk1', 'walk2', 'idle'])); objs.append((y + 12, im, x - im.w // 2, y - im.h // 2))
    for i in range(3):
        im = U.get('supply_cart', 'blue', 'n', 'walk%d' % i); objs.append((24 * 16 + 60, im, 80 + i * 150 - 24, 25 * 16 - 8)) if i == 0 else None
    # townsfolk (separate civilians atlas)
    Cv = UnitAtlas('civilians_atlas', D_CIV)
    weights = ['peasant_man'] * 4 + ['peasant_woman'] * 4 + ['child'] * 2 + ['merchant'] * 3 + ['farmer'] * 2 + ['builder'] * 2 + ['priest']
    road_cells = sorted(c for c in road if 1 <= c[0] < TW - 1 and 1 <= c[1] < TH - 1)
    for _ in range(46):
        (x, y) = rng.choice(road_cells)
        horiz = (x - 1, y) in road and (x + 1, y) in road and not ((x, y - 1) in road and (x, y + 1) in road)
        d = rng.choice(['e', 'w']) if horiz else rng.choice(['s', 'n'])
        im = Cv.get(rng.choice(weights), rng.choice('abcd'), d, rng.choice(['walk0', 'walk1', 'walk2', 'walk3', 'idle']))
        objs.append((y * 16 + 20, im, x * 16 + 8 - im.w // 2 + rng.randint(-3, 3), y * 16 + 8 - im.h // 2 + rng.randint(-3, 3)))
    px0, py0 = plaza[0] * 16, plaza[1] * 16
    for (t, x, y, d, f) in [('merchant', px0 + 26, py0 + 46, 's', 'work1'), ('merchant', px0 + 78, py0 + 46, 's', 'work0'), ('merchant', px0 + 130, py0 + 46, 's', 'work2'),
                            ('merchant', px0 + 36, py0 + 104, 'n', 'work1'), ('merchant', px0 + 88, py0 + 104, 'n', 'work0'),
                            ('priest', 17 * 16, 14 * 16 - 2, 's', 'work1'), ('child', px0 + 70, py0 + 70, 'e', 'work1'), ('child', px0 + 82, py0 + 78, 'w', 'work2'),
                            ('blacksmith', 4 * 16, 23 * 16 - 20, 'e', 'work1'), ('builder', 9 * 16, 23 * 16 - 18, 'w', 'work2'), ('farmer', 20 * 16, 26 * 16 + 4, 'e', 'work1'),
                            ('farmer', 24 * 16, 27 * 16, 'e', 'work2'), ('peasant_woman', 30 * 16, 25 * 16 + 8, 'n', 'walk1')]:
        im = Cv.get(t, rng.choice('abcd'), d, f); objs.append((y + 14, im, x - im.w // 2, y - im.h // 2))
    for _, im, x, y in sorted(objs, key=lambda o: o[0]):
        cv.blit(im, x, y)
    return cv


def buildings_showcase():
    Bd = Atlas_('buildings'); Cp = Atlas_('city_props'); T = Atlas_('terrain')
    cv = Canvas(900, 560, (92, 140, 72, 255))
    ttext(cv, 'ЗДАНИЯ РАЗНЫХ ФОРМ (6 материалов крыш)', 8, 4, 10, P['white'], P['ink'])
    shapes = ['hut', 'house_3x2', 'house_4x2', 'house_3x3', 'house_L', 'house_T', 'house_U', 'long_hall', 'inn']
    mats = ['red', 'thatch', 'slate', 'brown', 'blue', 'green']
    x = 8; y = 22; rowh = 0
    for i, shp in enumerate(shapes):
        im = Bd.get(f'house/{shp}/{mats[i % 6]}')
        if x + im.w > 890: x = 8; y += rowh + 8; rowh = 0
        cv.blit(im, x, y); x += im.w + 10; rowh = max(rowh, im.h)
    for key in ('civic/chapel/slate', 'house/round/thatch', 'house/round/slate'):
        im = Bd.get(key)
        if x + im.w > 890: x = 8; y += rowh + 8; rowh = 0
        cv.blit(im, x, y); x += im.w + 10; rowh = max(rowh, im.h)
    y += rowh + 8
    ttext(cv, 'СКЛАДЫ: еда, снаряжение, стрелы, мечи (заполнен) + состояния запаса', 8, y, 10, P['white'], P['ink']); y += 16
    x = 8
    for kind in ('food', 'equipment', 'arrows', 'swords'):
        im = Bd.get(f'warehouse/{kind}/full'); cv.blit(im, x, y); x += im.w + 6
    x = 8; y += 98
    for st in ('empty', 'half', 'full'):
        im = Bd.get(f'warehouse/arrows/{st}'); cv.blit(im, x, y); ttext(cv, st, x + 2, y + 2, 8, P['white'], P['ink']); x += im.w + 6
    gx = x + 10
    ttext(cv, 'ТОВАРЫ', gx, y, 10, P['white'], P['ink']); gy = y + 16
    for k in Bd and list(Cp.js['frames']):
        if not k.startswith('goods/'): continue
        im = Cp.get(k)
        if gx + im.w > 890: gx = x + 10; gy += 22
        cv.blit(im, gx, gy); gx += im.w + 6
    y += 98
    ttext(cv, 'КАМЕННЫЕ ДОРОГИ (булыжник, плиты) и уличный декор', 8, y, 10, P['white'], P['ink']); y += 16
    cells = {(x_, 2) for x_ in range(0, 12)} | {(x_, 3) for x_ in range(0, 12)} | {(5, y_) for y_ in range(0, 6)} | {(6, y_) for y_ in range(0, 6)}
    sub = Canvas(12 * 16, 6 * 16)
    for yy in range(6):
        for xx in range(12): sub.blit(T.get(f'ground/grass/{(xx + yy) % 4}'), xx * 16, yy * 16)
    _lay_auto(sub, T, cells, 'cobble_on_grass', 12, 6); cv.blit(sub, 8, y)
    sub2 = Canvas(8 * 16, 6 * 16)
    for yy in range(6):
        for xx in range(8): sub2.blit(T.get(f'ground/dry_grass/{(xx + yy) % 4}'), xx * 16, yy * 16)
    _lay_auto(sub2, T, {(x_, y_) for x_ in range(1, 7) for y_ in range(1, 5)}, 'paving_on_grass', 8, 6); cv.blit(sub2, 210, y)
    x = 350
    for key in ('street/fountain/2', 'street/stall/red', 'street/stall/blue', 'street/bench', 'street/lamp/0', 'street/flower_box', 'sign/tavern', 'sign/smith', 'sign/bakery'):
        im = Cp.get(key); cv.blit(im, x, y + (48 - im.h) // 2); x += im.w + 8
    return cv


# ================================================================== pause screen
def _spot_dim(cv, rect, alpha=150, feather=10):
    x0, y0, x1, y1 = rect
    H, W = cv.h, cv.w
    ys, xs = np.mgrid[0:H, 0:W]
    dx = np.maximum(np.maximum(x0 - xs, xs - (x1 - 1)), 0); dy = np.maximum(np.maximum(y0 - ys, ys - (y1 - 1)), 0)
    dist = np.hypot(dx, dy)
    bay = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]])[ys % 4, xs % 4] / 16.0
    t = np.clip(dist / feather, 0, 1)
    on = (dist > 0) & ((dist >= feather) | (t > bay))
    ov = Canvas(W, H); ov.a[..., 0] = 6; ov.a[..., 1] = 8; ov.a[..., 2] = 22; ov.a[..., 3] = np.where(on, alpha, 0).astype(np.uint8)
    cv.blit(ov, 0, 0)


def pause_scene():
    ox, oy, cw, ch = 224, 128, 12, 7
    cv = battle_scene(640, 360, ox, oy, cw, ch, seed=11, exp_sides=('n',), blue_sq=(8, 4), red_scale=.8)
    PT = Atlas_('pause_trade', D_PT)
    rect = (ox - 12, oy - 16, min(640, ox + cw * 32 + 12), min(360, oy + ch * 32 + 8))
    _spot_dim(cv, rect)
    cv.blit(PT.nine('pause/focus_frame/0', rect[2] - rect[0] + 8, rect[3] - rect[1] + 8), rect[0] - 4, rect[1] - 4)
    ttext(cv, 'ЗАМОК', rect[0] + 12, rect[1] - 12, 9, YEL3, P['ink'], outline=True) if False else None
    cv.blit(PT.nine('pause/panel', 178, 244), 18, 52)
    ttext(cv, 'ПАУЗА', 18, 62, 16, P['gold4'], P['ink'], outline=True, center_w=178)
    items = [('ПРОДОЛЖИТЬ', 'white', 'play', 'hover'), ('СОХРАНИТЬ', 'brown', 'save', 'normal'), ('ЗАГРУЗИТЬ', 'brown', 'load', 'normal'),
             ('НАСТРОЙКИ', 'brown', 'settings', 'normal'), ('ТОРГОВЫЕ ПУТИ', 'brown', 'trade', 'normal'), ('В МЕНЮ', 'black', 'exit', 'normal')]
    for i, (lab, col, ic, st) in enumerate(items):
        y = 92 + i * 33
        cv.blit(PT.nine(f'pause/button/{col}/{st}', 150, 28), 32, y)
        cv.blit(PT.get(f'icon/{ic}'), 40, y + 6)
        ttext(cv, lab, 58, y + 8, 10, P['wood1'] if col == 'white' else P['par5'], None if col == 'white' else P['ink'])
    return cv


YEL3 = P['gold4']


# ================================================================== world map: trade routes + fog of war
KINGDOMS = {
    'n': [('Норвальд', 'blue'), ('Ледомарк', 'white'), ('Скальград', 'teal')],
    'e': [('Эльдор', 'orange'), ('Сарканд', 'yellow'), ('Вайрам', 'purple')],
    's': [('Кальдара', 'red'), ('Мираж', 'orange'), ('Тарсис', 'green')],
    'w': [('Бриаль', 'green'), ('Эйвинд', 'teal'), ('Гленмор', 'purple')],
}
DIR_RU = {'n': 'СЕВЕР', 'e': 'ВОСТОК', 's': 'ЮГ', 'w': 'ЗАПАД'}
KPOS = {'n': [(6, 3), (14, 4), (22, 3)], 'e': [(25, 6), (23, 10), (25, 15)], 's': [(22, 16), (14, 15), (6, 16)], 'w': [(3, 14), (5, 10), (3, 6)]}
PLAYER = (14, 10)


def _route_cells(dr, idx, cast):
    px, py = PLAYER; cx, cy = cast
    if dr in 'ns':
        yb = py + ([-6, -5, -4][idx] if dr == 'n' else [6, 5, 4][idx])
        pts = [(cx, cy), (cx, yb), (px, yb), (px, py)]
    else:
        xb = px + ([8, 7, 6][idx] if dr == 'e' else [-8, -7, -6][idx])
        pts = [(cx, cy), (xb, cy), (xb, py), (px, py)]
    cells = [pts[0]]
    for (a, b) in zip(pts, pts[1:]):
        x, y = a
        while (x, y) != b:
            x += (b[0] > x) - (b[0] < x); y += (b[1] > y) - (b[1] < y)
            cells.append((x, y))
    out = []
    for c in cells:
        if not out or out[-1] != c: out.append(c)
    return out


def trade_scene(selected=None, frame=0, hover='n', seed=4):
    PT = Atlas_('pause_trade', D_PT); UIa = Atlas_('ui'); rng = random.Random(seed)
    cv = Canvas(640, 360, (26, 18, 14, 255))
    cv.blit(PT.nine('panel/parchment', 476, 352), 2, 4)
    mx0, my0, mw, mh = 16, 18, 28, 20
    n = value_noise(mw, mh, 7, seed, 3); n2 = value_noise(mw, mh, 5, seed + 1, 2); n3 = value_noise(mw, mh, 4, seed + 2, 2)
    land = np.zeros((mh, mw), bool)
    for y in range(mh):
        for x in range(mw):
            dist = math.hypot((x - mw / 2) / (mw / 2), (y - mh / 2) / (mh / 2))
            land[y, x] = n[y, x] * .8 + .55 * (1 - dist ** 1.4) > .5
    sites = [PLAYER] + [p for d_ in 'nesw' for p in KPOS[d_]]
    for (sx, sy) in sites:
        for y in range(mh):
            for x in range(mw):
                if math.hypot(x - sx, y - sy) <= 2.6: land[y, x] = True
    all_routes = {}
    for d_ in 'nesw':
        for i, cst in enumerate(KPOS[d_]):
            cells = _route_cells(d_, i, cst); all_routes[(d_, i)] = cells
            for (x, y) in cells:
                for dx, dy in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
                    if 0 <= x + dx < mw and 0 <= y + dy < mh: land[y + dy, x + dx] = True
    biome = [['grass'] * mw for _ in range(mh)]
    for y in range(mh):
        for x in range(mw):
            b = 'grass'
            if y <= 4: b = 'snow'
            elif y >= mh - 5: b = 'desert'
            if b == 'grass':
                if n3[y, x] > .8 or (y < 8 and n2[y, x] > .78): b = 'mountain'
                elif n2[y, x] > .6: b = 'forest'
                elif n3[y, x] > .68: b = 'hills'
            biome[y][x] = b
    bits = [(0, -1, 1), (1, -1, 2), (1, 0, 4), (1, 1, 8), (0, 1, 16), (-1, 1, 32), (-1, 0, 64), (-1, -1, 128)]
    for y in range(mh):
        for x in range(mw):
            px_, py_ = mx0 + x * 16, my0 + y * 16
            if not land[y, x]:
                cv.blit(PT.get(f'map/sea/{frame % 4}'), px_, py_); continue
            m = 0
            for dx, dy, b in bits:
                nx, ny = x + dx, y + dy
                if 0 <= nx < mw and 0 <= ny < mh and land[ny, nx]: m |= b
            b = biome[y][x]
            if m == 255: cv.blit(PT.get(f'map/{b}/{rng.randrange(4)}'), px_, py_)
            else:
                cb = 'snow' if b == 'snow' else ('desert' if b == 'desert' else 'grass')
                cv.blit(PT.get(f'coast/{cb}/{TR.BLOB_LOOKUP[m]}'), px_, py_)
    # visibility
    visible = np.zeros((mh, mw), bool)

    def disc(cx, cy, r):
        for y in range(mh):
            for x in range(mw):
                if math.hypot(x - cx, y - cy) <= r: visible[y, x] = True
    disc(*PLAYER, 4.6)
    sel_routes = []
    if selected:
        for i, cst in enumerate(KPOS[selected]):
            disc(*cst, 4.3)
            cells = all_routes[(selected, i)]; sel_routes.append(cells)
            for (x, y) in cells: disc(x, y, 1.8)
    # routes (selected direction only)
    for cells in sel_routes:
        for k, (x, y) in enumerate(cells):
            con = set()
            for nb in ((cells[k - 1] if k else None), (cells[k + 1] if k + 1 < len(cells) else None)):
                if nb is None: continue
                nx, ny = nb
                con.add('n' if ny < y else 's' if ny > y else 'e' if nx > x else 'w')
            if len(con) == 1: con |= {'s' if 'n' in con else 'n' if 's' in con else 'w' if 'e' in con else 'e'}
            kind = 'h' if con == {'e', 'w'} else 'v' if con == {'n', 's'} else ('n' if 'n' in con else 's') + ('e' if 'e' in con else 'w')
            cv.blit(PT.get(f'route/{kind}/{frame % 2}'), mx0 + x * 16, my0 + y * 16)
    # fog
    fog = ~visible
    for y in range(mh):
        for x in range(mw):
            if not fog[y, x]: continue
            m = 0
            for dx, dy, b in bits:
                nx, ny = x + dx, y + dy
                if not (0 <= nx < mw and 0 <= ny < mh) or fog[ny, nx]: m |= b
            if m == 255: cv.blit(PT.get(f'fog/full/{(frame + (x + y)) % 4}'), mx0 + x * 16, my0 + y * 16)
            else: cv.blit(PT.get(f'fog/edge/{TR.BLOB_LOOKUP[m]}'), mx0 + x * 16, my0 + y * 16)

    def mk(key, cx, cy): cv.blit(PT.get(key), mx0 + cx * 16 + 8 - 14, my0 + cy * 16 + 8 - 19)
    for d_ in 'nesw':
        for i, (cx, cy) in enumerate(KPOS[d_]):
            col = KINGDOMS[d_][i][1]
            if selected == d_: mk(f'marker/{col}/selected/{frame % 2}', cx, cy)
            else: mk('marker/hidden', cx, cy)
    mk('marker/player', *PLAYER)
    for cells in sel_routes:                                  # caravans
        for t in (.3, .65):
            k = int(len(cells) * t); (x, y) = cells[k]; (x2, y2) = cells[min(k + 1, len(cells) - 1)]
            d_ = 'e' if x2 > x else 'w' if x2 < x else 's' if y2 > y else 'n'
            cv.blit(PT.get(f'caravan/{d_}/{frame % 2}'), mx0 + x * 16 + 1, my0 + y * 16 + 3)
    # kingdom names under revealed markers
    if selected:
        for i, (cx, cy) in enumerate(KPOS[selected]):
            ttext(cv, KINGDOMS[selected][i][0], mx0 + cx * 16 - 36, my0 + cy * 16 - 24, 8, P['par5'], P['ink'], outline=True, center_w=88)
    # compass + direction cards
    cv.blit(PT.get('compass'), mx0 + 6, my0 + mh * 16 - 46)
    cards = {'n': (mx0 + mw * 8 - 24, my0 + 2), 's': (mx0 + mw * 8 - 24, my0 + mh * 16 - 50), 'w': (mx0 + 2, my0 + mh * 8 - 24), 'e': (mx0 + mw * 16 - 50, my0 + mh * 8 - 24)}
    for d_, (cx_, cy_) in cards.items():
        st = 'selected' if selected == d_ else ('hover' if (selected is None and hover == d_) else 'normal')
        cv.blit(PT.get(f'dir/{d_}/{st}'), cx_, cy_)
        ly = cy_ + 49 if d_ in ('n', 'w', 'e') else cy_ - 9
        ttext(cv, DIR_RU[d_], cx_ - 6, ly, 8, P['gold4'] if selected == d_ else P['par5'], P['ink'], outline=True, center_w=60)
    # right panel
    cv.blit(UIa.nine('panel/wood', 156, 352), 482, 4)
    ttext(cv, 'ТОРГОВЫЕ ПУТИ', 482, 14, 11, P['gold4'], P['ink'], outline=True, center_w=156)
    cv.blit(UIa.get('divider/line').crop(0, 0, 16, 7), 492, 32) if False else None
    for xx in range(492, 628, 16): cv.blit(UIa.get('divider/line'), xx, 31)
    if not selected:
        for i, line in enumerate(['Выберите направление.', 'Откроются 3 замка,', 'откуда пойдут', 'припасы в ваш замок.']):
            ttext(cv, line, 490, 46 + i * 14, 9, P['par4'], P['ink'])
        for i, (txt, ic) in enumerate([('Туман войны', 'fog'), ('Ваш замок', 'castle'), ('Торговый путь', 'trade')]):
            cv.blit(PT.get(f'icon/{ic}'), 490, 250 + i * 20); ttext(cv, txt, 512, 253 + i * 20, 9, P['par4'], P['ink'])
        cv.blit(PT.nine('pause/button/black/disabled', 136, 28), 492, 318)
        ttext(cv, 'ПОДТВЕРДИТЬ', 492, 326, 9, P['st3'], P['ink'], center_w=136)
    else:
        ttext(cv, DIR_RU[selected] + ': 3 замка', 482, 40, 10, P['par5'], P['ink'], center_w=156)
        goods = [[('food', 120), ('arrows', 80)], [('food', 200), ('gold', 60)], [('arrows', 140), ('food', 90)]]
        for i, (nm, col) in enumerate(KINGDOMS[selected]):
            y = 60 + i * 82
            cv.blit(UIa.nine('panel/inset', 140, 74), 490, y)
            cv.blit(PT.get(f'marker/{col}/revealed'), 494, y + 8)
            ttext(cv, nm, 526, y + 8, 10, P['gold4'], P['ink'])
            ttext(cv, f'{abs(KPOS[selected][i][0] - PLAYER[0]) + abs(KPOS[selected][i][1] - PLAYER[1])} дн. пути', 526, y + 24, 8, P['par4'], P['ink'])
            for j, (ic, val) in enumerate(goods[i]):
                cv.blit(PT.get(f'icon/{ic}'), 496 + j * 64, y + 46); ttext(cv, str(val), 514 + j * 64, y + 49, 9, P['par5'], P['ink'])
        cv.blit(PT.nine('pause/button/brown/hover', 136, 28), 492, 318)
        ttext(cv, 'ПОДТВЕРДИТЬ', 492, 326, 9, P['par5'], P['ink'], center_w=136)
    return cv


# ================================================================== game buttons + civilians previews
def game_buttons_preview():
    G = Atlas_('game_buttons', D_GB); UIa = Atlas_('ui')
    cv = Canvas(640, 468, (46, 36, 30, 255))
    ttext(cv, 'КНОПКИ ДЛЯ ИГРЫ: щит, круг, квадрат, прямоугольник × чёрная, белая, тёмно-коричневая', 8, 4, 10, P['par5'], P['ink'])
    y = 22
    for shape in ('round', 'square', 'shield', 'rect_fixed'):
        x = 8
        for col in ('black', 'white', 'brown'):
            for st in ('normal', 'hover', 'pressed', 'disabled'):
                im = G.get(f'blank/{shape}/{col}/{st}'); cv.blit(im, x, y); x += im.w + 5
            x += 8
        y += 44
    ttext(cv, 'КОМАНДЫ: атака (меч), защита (щит), сбор в кучу, врассыпную', 8, y + 2, 10, P['par5'], P['ink']); y += 20
    for cmd in ('attack', 'defend', 'gather', 'scatter'):
        x = 8
        for shape in ('round', 'shield', 'square', 'rect'):
            for col in ('black', 'white', 'brown'):
                im = G.get(f'cmd/{cmd}/{shape}/{col}/normal'); cv.blit(im, x, y); x += im.w + 4
            x += 8
        y += 40
    # assembled command bar
    cv.blit(UIa.nine('panel/wood', 300, 48), 8, y + 6) if False else None
    ttext(cv, 'ПРИМЕР ПАНЕЛИ КОМАНД', 8, y + 2, 10, P['par5'], P['ink'])
    bar = UIa.nine('panel/wood', 190, 44); cv.blit(bar, 8, y + 18)
    for i, (cmd, shape, col) in enumerate([('attack', 'round', 'brown'), ('defend', 'shield', 'black'), ('gather', 'square', 'white'), ('scatter', 'round', 'black')]):
        im = G.get(f'cmd/{cmd}/{shape}/{col}/{"hover" if i == 0 else "normal"}'); cv.blit(im, 20 + i * 42, y + 18 + (44 - im.h) // 2)
    return cv


def civilians_preview():
    C = UnitAtlas('civilians_atlas', D_CIV); M = UnitAtlas('civilians_lod', D_CIV)
    types = list(C.js['types'])
    cv = Canvas(560, len(types) * 30 + 28, (96, 144, 76, 255))
    ttext(cv, 'ЖИТЕЛИ: ожидание, ходьба ×4, работа ×3, смерть | варианты a-d | направления | LOD', 4, 4, 9, P['white'], P['ink'])
    for r, t in enumerate(types):
        y = 22 + r * 30
        ttext(cv, C.js['types'][t], 4, y + 8, 8, P['white'], P['ink'])
        x = 78
        for f in C.js['frames_order']:
            cv.blit(C.get(t, 'a', 's', f), x, y); x += 25
        x += 8
        for v in 'bcd':
            cv.blit(C.get(t, v, 's', 'walk1'), x, y); x += 25
        x += 8
        for d in 'wne':
            cv.blit(C.get(t, 'a', d, 'idle'), x, y); x += 25
        x += 8
        for f in ('idle', 'walk0', 'work'):
            cv.blit(M.get(t, 'a', 's', f), x, y + 4); x += 17
    return cv


# ================================================================== misc
def hud_strip():
    UIa = Atlas_('ui'); IC = Atlas_('icons')
    cv = Canvas(384, 64, (46, 80, 46, 255))
    cv.blit(UIa.nine('panel/wood', 150, 22), 4, 4)
    for i, (ic, v) in enumerate([('gold', '1240'), ('wood', '860'), ('stone', '420'), ('food', '300')]):
        cv.blit(IC.get(f'icon/{ic}'), 10 + i * 36, 7); cv.blit(text(v, P['par5'], P['ink']), 28 + i * 36, 12)
    for i, n in enumerate(['militia', 'swordsman', 'spearman', 'archer', 'crossbowman', 'light_cavalry', 'heavy_cavalry']):
        s = ['normal', 'hover', 'selected', 'normal', 'disabled', 'normal', 'normal'][i]
        cv.blit(UIa.get(f'card_slot/{s}'), 4 + i * 30, 30)
        pt = IC.get(f'portrait/{n}'); cv.blit(pt.crop(0, 0, min(22, pt.w), min(22, pt.h)), 7 + i * 30, 33)
        cv.blit(UIa.get('hp/frame'), 9 + i * 30, 54)
        cv.blit(UIa.get(f'hp/fill_{["green", "green", "yellow", "green", "red", "green", "green"][i]}').crop(0, 0, [14, 12, 8, 14, 4, 11, 14][i], 2), 10 + i * 30, 55)
    cv.blit(UIa.nine('panel/minimap_frame', 52, 52), 240, 6); cv.blit(UIa.nine('panel/inset', 36, 36), 248, 14)
    for i, c in enumerate(['red', 'blue', 'green']):
        cv.blit(UIa.nine('bar/frame', 60, 10), 308, 8 + i * 14)
        for xx in range(0, [40, 30, 50][i], 16): cv.blit(UIa.get(f'bar/fill_{c}').crop(0, 0, min(16, [40, 30, 50][i] - xx), 4), 311 + xx, 11 + i * 14)
    return cv


def units_chart(names=None, title='ЮНИТЫ: idle×4 | walk×8 | attack×6 | hurt×2 | dead×5'):
    names = names or ['militia', 'swordsman', 'spearman', 'archer', 'crossbowman', 'light_cavalry', 'heavy_cavalry', 'supply_cart', 'supply_cart_empty']
    D = os.path.join(ROOT, 'units')
    rows = []
    for n in names:
        A = UnitAtlas(n, D) if False else None
    cv = Canvas(25 * 50 + 110, sum(52 if json.load(open(f'{os.path.join(ROOT, "units")}/{n}.json'))['cell'][0] == 48 else 36 for n in names) + 30, (84, 130, 66, 255))
    ttext(cv, title, 4, 3, 9, P['white'], P['ink'])
    y = 20
    for n in names:
        js = json.load(open(f'{D}/{n}.json')); sheet = np.array(Image.open(f'{D}/{js["image"]}').convert('RGBA')); cs = js['cell'][0]

        def fr(team, d, f):
            x, yy, w, h = js['frames'][f'{team}/{d}/{f}']; c = Canvas(w, h); c.a = sheet[yy:yy + h, x:x + w].copy(); return c
        rowh = cs + 4
        ttext(cv, js['title'], 2, y + rowh // 2 - 6, 8, P['white'], P['ink'])
        x = 78
        for f in js['frames_order']:
            cv.blit(fr('blue', 's', f), x, y); x += cs + (2 if cs == 32 else 0)
            if cs == 48 and f in ('idle3', 'walk7', 'attack5', 'hurt1'): x += 6
        y += rowh
    return cv


def countryside_scene(W=640, H=400, seed=9):
    """River with wooden/stone bridges, a ford and reeds; ploughed fields in 4 growth stages; ruins, damaged walls, wells."""
    rng = random.Random(seed)
    T = Atlas_('terrain'); St = Atlas_('structures'); Bd = Atlas_('buildings'); Cp = Atlas_('city_props'); Pr = Atlas_('props')
    C = UnitAtlas('civilians_atlas', D_CIV); U = UnitAtlas()
    cv = Canvas(W, H); TW, TH = W // 16, -(-H // 16)
    for y in range(TH):
        for x in range(TW): cv.blit(T.get(f'ground/grass/{rng.randrange(4)}'), x * 16, y * 16)
    x0 = 10                                           # river columns x0..x0+2 (wobbles a little)
    water = set((x0 + dx + int(math.sin(y * .35) * 1.2), y) for y in range(TH) for dx in range(3))
    bits = [(0, -1, 1), (1, -1, 2), (1, 0, 4), (1, 1, 8), (0, 1, 16), (-1, 1, 32), (-1, 0, 64), (-1, -1, 128)]

    def autolay(cells, name, f0=False):
        for (x, y) in cells:
            m = 0
            for dx, dy, b in bits:
                nx, ny = x + dx, y + dy
                if (nx, ny) in cells or ny < 0 or ny >= TH: m |= b
            cv.blit(T.get(f'auto/{name}/{TR.BLOB_LOOKUP[m]}' + ('/f0' if f0 else '')), x * 16, y * 16)
    autolay(water, 'water_on_grass', True)
    # fords / bridges across the river
    ford_y = 4
    for (x, y) in sorted(water):
        if y == ford_y: cv.blit(T.get('ford/h/1'), x * 16, y * 16)
    for kind, yy in (('bridge', 10), ('bridge_stone', 17)):
        row = sorted(x for (x, y) in water if y == yy); xa, xb = row[0], row[-1]
        pre = 'bridge_part' if kind == 'bridge' else 'bridge_stone_part'
        cv.blit(St.get(f'{pre}/h_end_l'), (xa - 1) * 16, yy * 16)
        for x in range(xa, xb + 1): cv.blit(St.get(f'{pre}/h_mid'), x * 16, yy * 16)
        cv.blit(St.get(f'{pre}/h_end_r'), (xb + 1) * 16, yy * 16)
    # dirt road to the bridges
    for yy in (4, 10, 17):
        for x in range(0, 40):
            if (x, yy) in water: continue
            if yy == 4 or x < 8 or x > 14: cv.blit(T.get(f'ground/dirt/{rng.randrange(4)}'), x * 16, yy * 16)
    # reeds on the banks
    for (x, y) in sorted(water):
        if y in (4, 10, 17): continue
        for nx in (x - 1, x + 1):
            if (nx, y) not in water and rng.random() < .35: cv.blit(T.get(f'reed/{rng.randrange(4)}'), nx * 16, y * 16 - 8)
    # fields: 4 growth stages left to right
    fx0, fy0, fw, fh = 19, 2, 12, 6
    field = {(x, y) for x in range(fx0, fx0 + fw) for y in range(fy0, fy0 + fh)}
    for (x, y) in field:
        stage = min(3, (x - fx0) // 3)
        cv.blit(T.get(f'ground/field/{stage}'), x * 16, y * 16)
    for (x, y) in field:
        if any(((x + dx, y + dy) not in field) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
            m = 0
            for dx, dy, b in bits:
                if (x + dx, y + dy) in field: m |= b
            cv.blit(T.get(f'auto/field_on_grass/{TR.BLOB_LOOKUP[m]}'), x * 16, y * 16)
    objs = []
    objs.append((9 * 16, Bd.get('house/house_3x2/thatch'), 33 * 16 + 4, 4 * 16)) if False else None
    objs.append((fy0 * 16 + fh * 16 + 70, Bd.get('house/house_4x2/thatch'), 22 * 16, 9 * 16 + 2))
    objs.append((12 * 16 + 20, Cp.get('street/well_bucket/1'), 28 * 16, 11 * 16 + 4)); objs.append((12 * 16 + 20, Cp.get('street/well_roofed/0'), 30 * 16, 11 * 16 - 4))
    objs.append((9 * 16 + 10, Pr.get('haystack'), 26 * 16 + 6, 9 * 16 + 4))
    for i, (x, y, f) in enumerate([(fx0 * 16 + 24, fy0 * 16 + 30, 'work2'), (fx0 * 16 + 70, fy0 * 16 + 52, 'work4'), (fx0 * 16 + 120, fy0 * 16 + 36, 'work1'), (fx0 * 16 + 160, fy0 * 16 + 70, 'work3')]):
        im = C.get('farmer', 'abcd'[i], 's', f); objs.append((y + 14, im, x - im.w // 2, y - im.h // 2))
    # ruins corner (bottom right): ruined towers, damaged walls, rubble, destroyed gate, burnt houses, fallen soldiers
    rx, ry = 22 * 16, 14 * 16
    objs.append((ry + 80, St.get('tower/ruined/0'), rx, ry)); objs.append((ry + 90, St.get('tower/ruined/2'), rx + 150, ry - 8))
    objs.append((ry + 130, St.get('tower/ruined_wood/1'), rx + 60, ry + 64))
    for i, m in enumerate((10, 10, 10, 10)):
        key = f'wall_damaged/std/{m}' if i % 2 == 0 else f'wall_rubble/std/{i}'
        objs.append((ry + 180, St.get(key), rx - 30 + i * 32, ry + 136))
    objs.append((ry + 160, St.get('gate_destroyed/std'), rx + 100, ry + 130))
    objs.append((ry + 70, St.get('ruins/medium/0'), rx + 4, ry + 74 - 70)) if False else None
    objs.append((ry + 50, St.get('ruins/small/1'), 1 * 16, 21 * 16)); objs.append((ry + 60, St.get('ruins/medium/0'), 3 * 16 + 20, 20 * 16 + 4))
    objs.append((ry + 60, St.get('ruins/warehouse/0'), 6 * 16, 22 * 16 - 8)) if False else None
    for i, (n, d) in enumerate([('swordsman', 's'), ('spearman', 'e'), ('archer', 'n'), ('militia', 'w')]):
        im = U.get(n, 'blue' if i % 2 == 0 else 'red', d, 'dead4'); objs.append((ry + 140 + i, im, rx + 12 + i * 34 - im.w // 2, ry + 112 - im.h // 2 + (i % 2) * 6))
    for _ in range(14): cv.blit(T.get(f'decal/scorch/{rng.randrange(3)}'), rx + rng.randrange(-10, 220), ry + rng.randrange(0, 170))
    for _ in range(30):
        x, y = rng.randrange(TW), rng.randrange(TH)
        if (x, y) in water or (x - 1, y) in water or (x + 1, y) in water or (x, y) in field or y in (4, 10, 17): continue
        if x * 16 > 280 and y * 16 > 200: continue
        im = Pr.get(rng.choice(['tree/oak/0', 'tree/oak/1', 'tree/pine/0', 'bush/0', 'rock/1'])); objs.append((y * 16 + im.h, im, x * 16 - 4, y * 16 - 6))
    for _, im, x, y in sorted(objs, key=lambda o: o[0]):
        cv.blit(im, x, y)
    ttext(cv, 'брод', 4 * 16 + 8, 4 * 16 - 12, 8, P['white'], P['ink'], outline=True); ttext(cv, 'деревянный мост', 5 * 16, 10 * 16 - 12, 8, P['white'], P['ink'], outline=True)
    ttext(cv, 'каменный мост', 5 * 16, 17 * 16 - 12, 8, P['white'], P['ink'], outline=True); ttext(cv, 'пашня: 4 стадии', fx0 * 16, fy0 * 16 - 12, 8, P['white'], P['ink'], outline=True)
    ttext(cv, 'руины', rx + 50, ry - 18, 8, P['white'], P['ink'], outline=True)
    return cv


# ================================================================== campaign: events, emblems, focus, portraits, frontier
class Scn:
    def __init__(self, W, H):
        self.cv = Canvas(W, H); self.objs = []

    def spr(self, im, x, y, sort=None): self.objs.append((y + im.h if sort is None else sort, im, int(x), int(y)))

    def unit(self, U, name, team, d, f, cx, cy):
        im = U.get(name, team, d, f); self.objs.append((cy + im.h // 2, im, int(cx - im.w / 2), int(cy - im.h / 2)))

    def flush(self):
        for _, im, x, y in sorted(self.objs, key=lambda o: o[0]): self.cv.blit(im, x, y)


def _tint(cv, col, alpha):
    ov = Canvas(cv.w, cv.h); ov.a[..., :3] = col; ov.a[..., 3] = alpha; cv.blit(ov, 0, 0)


def _event_frame(cv, title, left, right, Pt):
    if left: cv.blit(Pt.get(f'portrait_mini/{left}'), 5, 5)
    if right: cv.blit(Pt.get(f'portrait_mini/{right}'), cv.w - 33, 5)
    x0, x1 = 8, cv.w - 8
    bar = Canvas(x1 - x0, 17); bar.a[...] = (16, 12, 24, 215)
    bar.frame(0, 0, x1 - x0, 17, P['gold2']); bar.hline(0, 0, x1 - x0, P['gold4'])
    cv.blit(bar, x0, cv.h - 21)
    ttext(cv, title, x0, cv.h - 19, 10, P['gold4'], P['ink'], center_w=x1 - x0)
    cv.frame(0, 0, cv.w, cv.h, P['ink']); cv.frame(1, 1, cv.w - 2, cv.h - 2, P['gold2']); cv.frame(2, 2, cv.w - 4, cv.h - 4, P['gold1'])


def events():
    T = Atlas_('terrain'); St = Atlas_('structures'); Bd = Atlas_('buildings'); Cp = Atlas_('city_props'); Pr = Atlas_('props'); Sg = Atlas_('siege')
    Em = Atlas_('emblems', D_CAMP); Pt = Atlas_('portraits', D_CAMP); Ic = Atlas_('icons'); U = UnitAtlas(); Cv = UnitAtlas('civilians_atlas', D_CIV); Fr = Atlas_('frontier')
    rng = random.Random(12)
    W, H = 224, 126
    out = {}

    def ground(sc, key, x0=0, y0=0, x1=W, y1=H):
        for y in range(y0, y1, 16):
            for x in range(x0, x1, 16): sc.cv.blit(T.get(f'ground/{key}/{rng.randrange(3 if key in ("flagstone", "woodfloor") else 4)}'), x, y)

    # ---------------- 1. ransom of the Varangians
    sc = Scn(W, H); ground(sc, 'dirt'); ground(sc, 'flagstone', 24, 18, 200, 112)
    sc.spr(Bd.get('house/house_4x2/brown'), 6, 0); sc.spr(Bd.get('house/inn/red'), 70, -6); sc.spr(Bd.get('house/house_3x2/slate'), 164, 0)
    for x in range(88, 140, 16):
        for y in (56, 64): sc.cv.blit(T.get('ground/woodfloor/1'), x, y)
    sc.cv.rect(86, 55, 54, 1, P['ink']); sc.cv.rect(86, 72, 54, 1, P['ink'])
    for i, k in enumerate(('goods/sack', 'goods/crate_apples', 'goods/sack', 'goods/crate', 'goods/sack')): sc.spr(Cp.get(k), 90 + i * 10, 58 + (i % 2) * 4, sort=70)
    for i in range(7): sc.spr(Ic.get('icon/gold'), 92 + i * 6, 62 + (i % 3) * 2, sort=75)
    for i in range(7): sc.unit(U, 'swordsman', 'blue', 's', 'idle', 70 + i * 14, 46)
    sc.unit(U, 'dobrynya', 'blue', 's', 'idle2', 112, 36)
    for r in range(2):
        for i in range(8): sc.unit(U, 'varangian', 'red', 'n', ['idle', 'walk0', 'idle2'][(i + r) % 3], 30 + i * 23 + r * 11, 86 + r * 14)
    sc.unit(U, 'supply_cart', 'blue', 'w', 'walk2', 40, 62); sc.unit(U, 'supply_cart', 'blue', 'e', 'walk4', 186, 62)
    for x in (58, 160): sc.spr(Em.get('banner/rus/1'), x, 36)
    for x in (8, 196): sc.spr(Em.get('banner/varangian/2'), x, 74)
    sc.flush(); _event_frame(sc.cv, 'ВЫКУП ВАРЯГОВ', 'vladimir', 'varangian_chief', Pt); out['ransom_varangians'] = (sc.cv, 'Выкуп варягов')

    # ---------------- 2. embassies of the four faiths
    sc = Scn(W, H); ground(sc, 'woodfloor')
    for x in range(0, W, 32): sc.cv.blit(St.get('wall_std_stone/10'), x, 56) if False else None
    sc.cv.rect(92, 58, 40, H - 58, P['rd2']); sc.cv.rect(92, 58, 3, H - 58, P['gold2']); sc.cv.rect(129, 58, 3, H - 58, P['gold2']); sc.cv.rect(95, 58, 34, H - 58, P['rd3'])
    for y in range(60, H, 8): sc.cv.hline(96, y, 32, P['rd2'])
    sc.cv.rect(86, 96, 52, 20, P['wood1']); sc.cv.rect(87, 97, 50, 18, P['wood3']); sc.cv.hline(87, 97, 50, P['wood5'])
    sc.cv.rect(104, 90, 16, 14, P['ink']); sc.cv.rect(105, 91, 14, 12, P['wood2']); sc.cv.rect(105, 97, 14, 6, P['rd3']); sc.cv.hline(105, 97, 14, P['rd4'])
    sc.unit(Cv, 'merchant', 'a', 's', 'idle', 112, 96) if False else None
    for dx, dy in ((-24, 72), (24, 72), (-24, 86), (24, 86)): sc.unit(U, 'swordsman', 'blue', 'e' if dx < 0 else 'w', 'idle', 112 + dx * 1.3, dy + 10)
    groups = [('islam', 34, 82, 'e', 'c'), ('judaism', 34, 108, 'e', 'a'), ('latin', 190, 82, 'w', 'd'), ('orthodox', 190, 108, 'w', 'a')]
    kinds = {'islam': ('merchant', 'peasant_man'), 'judaism': ('merchant', 'blacksmith'), 'latin': ('priest', 'builder'), 'orthodox': ('priest', 'peasant_man')}
    for n, x, y, d, v in groups:
        sc.unit(Cv, kinds[n][0], v, d, 'idle2', x, y); sc.unit(Cv, kinds[n][1], v, d, 'idle0', x + (-14 if d == 'e' else 14), y + 6)
        sc.spr(Em.get(f'faith/{n}/icon'), x - 8, y - 28, sort=y + 40)
    pos = [4, 60, 116, 172]
    for i, k in enumerate(('bulgar_envoy', 'khazar_envoy', 'latin_envoy', 'greek_envoy')): sc.cv.blit(Pt.get(f'portrait/{k}'), pos[i], 4)
    sc.flush()
    x0, x1 = 8, W - 8; bar = Canvas(x1 - x0, 17); bar.a[...] = (16, 12, 24, 215); bar.frame(0, 0, x1 - x0, 17, P['gold2']); sc.cv.blit(bar, x0, H - 21)
    ttext(sc.cv, 'ПОСОЛЬСТВА ЧЕТЫРЁХ ВЕР', x0, H - 19, 10, P['gold4'], P['ink'], center_w=x1 - x0)
    sc.cv.frame(0, 0, W, H, P['ink']); sc.cv.frame(1, 1, W - 2, H - 2, P['gold2']); sc.cv.frame(2, 2, W - 4, H - 4, P['gold1'])
    out['four_faiths'] = (sc.cv, 'Посольства четырёх вер')

    # ---------------- 3. Korsun
    sc = Scn(W, H); ground(sc, 'grass')
    water = {(x, y) for x in range(0, 6) for y in range(0, 8)}
    for (x, y) in water: sc.cv.blit(T.get(f'ground/water/{(x + y) % 4}'), x * 16, y * 16)
    _lay_auto(sc.cv, T, water, 'water_on_grass', 14, 8, True)
    for x in range(112, W, 32): sc.cv.blit(St.get('wall_std_stone/10'), x, 30)
    sc.spr(St.get('tower/round_stone') if False else St.get('tower_std/round'), 90, 14); sc.spr(St.get('tower_std/round'), 190, 14)
    cv_, _m = (St.get('gate_std/reinforced_closed'), None); sc.cv.blit(cv_, 144, 30)
    sc.spr(Bd.get('house/house_3x2/red'), 104, 0, sort=0); sc.spr(Bd.get('house/house_4x2/slate'), 164, -4, sort=0); sc.spr(Fr.get('church/0'), 130, -22, sort=1)
    for i in range(4): sc.unit(U, 'byzantine_toxotes', 'red', 's', ['attack2', 'attack3', 'idle'][i % 3], 124 + i * 20, 34)
    for i in range(3): sc.unit(U, 'byzantine_skutatos', 'red', 's', 'idle', 150 + i * 14, 56) if False else None
    sc.spr(St.get('wall_rubble/std/1'), 156, 44, sort=50)
    for dx in (126, 176): sc.spr(Sg.get('ladder'), dx, 40)
    sc.spr(Sg.get('catapult/1'), 108, 72); sc.spr(Sg.get('catapult/0'), 168, 78); sc.spr(Sg.get('ram/1'), 144, 46)
    for r in range(2):
        for i in range(6): sc.unit(U, 'swordsman', 'blue', 'n', ['walk0', 'walk2', 'walk4', 'walk6'][(i + r) % 4], 80 + i * 16, 68 + r * 14)
    for i in range(4): sc.unit(U, 'archer', 'blue', 'n', ['attack1', 'attack3', 'idle'][i % 3], 124 + i * 18, 100)
    sc.spr(Sg.get('fx/explosion/2'), 152, 26, sort=300); sc.spr(Sg.get('fx/flame/1'), 130, 28, sort=300); sc.spr(Sg.get('projectile/boulder').rot(1), 158, 62, sort=300)
    for x in (70, 198): sc.spr(Em.get('banner/rus/2'), x, 64)
    sc.flush(); _event_frame(sc.cv, 'ОСАДА КОРСУНЯ', 'vladimir', 'basil_ii', Pt); out['korsun'] = (sc.cv, 'Корсунь')

    # ---------------- 4. Belgorod kissel
    sc = Scn(W, H); ground(sc, 'flagstone', 0, 26, W, H); ground(sc, 'grass', 0, 0, W, 26)
    for x in range(0, W, 32): sc.cv.blit(St.get('wall_std_stone/10'), x, 4)
    sc.spr(St.get('tower_std/round'), -14, -10); sc.spr(St.get('tower_std/round'), W - 50, -10)
    for (wx, key) in ((44, 'street/well_roofed/0'), (156, 'street/well_bucket/1')):
        sc.spr(Cp.get(key), wx, 40)
        sc.cv.rect(wx - 14, 70, 44, 8, P['ink']); sc.cv.rect(wx - 13, 71, 42, 6, P['wood3']); sc.cv.rect(wx - 11, 72, 38, 3, rgb('#efe3b4')); sc.cv.hline(wx - 11, 72, 38, P['white'])
    for (x, y) in ((24, 56), (30, 62), (186, 58), (192, 64), (110, 44), (118, 50)): sc.spr(Pr.get('barrel'), x, y)
    for i, (t, v) in enumerate((('peasant_man', 'a'), ('peasant_woman', 'b'), ('farmer', 'c'), ('peasant_woman', 'd'), ('peasant_man', 'b'))): sc.unit(Cv, t, v, 's', 'work2' if t == 'peasant_woman' else 'idle2', 40 + i * 36, 66 + (i % 2) * 6)
    for i, (n, x) in enumerate((('pecheneg_horse_archer', 70), ('pecheneg_raider', 112), ('pecheneg_horse_archer', 154))): sc.unit(U, n, 'red', 'n', 'idle2', x, 98)
    sc.spr(Em.get('banner/pecheneg/1'), 100, 68); sc.spr(Em.get('banner/rus/3'), 126, 24, sort=40)
    sc.flush(); _tint(sc.cv, (255, 190, 110), 28); _event_frame(sc.cv, 'БЕЛГОРОДСКИЙ КИСЕЛЬ', 'pecheneg_khan', 'sveneld', Pt); out['belgorod_kissel'] = (sc.cv, 'Белгородский кисель')

    # ---------------- 5. dispute with Yaroslav (the bridge)
    sc = Scn(W, H); ground(sc, 'grass')
    water = {(x, y) for x in range(6, 9) for y in range(0, 8)}
    for (x, y) in water: sc.cv.blit(T.get(f'ground/water/{(x + y) % 4}'), 96 + (x - 6) * 16 - 96 + 96 - 96, y * 16) if False else None
    cells = {(x + 0, y) for x in range(6, 9) for y in range(0, 8)}
    for (x, y) in cells: sc.cv.blit(T.get(f'ground/water/{(x + y) % 4}'), x * 16, y * 16)
    _lay_auto(sc.cv, T, cells, 'water_on_grass', 14, 8, True)
    sc.cv.blit(St.get('bridge_part/h_end_l'), 80, 48); [sc.cv.blit(St.get('bridge_part/h_mid'), 96 + k * 16, 48) for k in range(3)]; sc.cv.blit(St.get('bridge_part/h_end_r'), 144, 48)
    for r in range(3):
        for i in range(5):
            sc.unit(U, 'swordsman', 'blue', 'e', ['idle', 'walk1', 'walk3'][(i + r) % 3], 18 + r * 15, 26 + i * 15 + (r % 2) * 5)
            sc.unit(U, 'spearman' if r < 2 else 'militia', 'red', 'w', ['idle', 'walk0', 'walk2'][(i + r) % 3], 206 - r * 15, 26 + i * 15 + (r % 2) * 5)
    for i in range(3): sc.unit(U, 'heavy_cavalry', 'blue', 'e', 'idle', 60, 20 + i * 36) if False else None
    sc.unit(U, 'dobrynya', 'blue', 'e', 'idle1', 82, 56); sc.unit(U, 'horse_archer', 'red', 'w', 'idle1', 150, 56)
    for (x, y) in ((50, 14), (50, 98)): sc.spr(Em.get('banner/rus/0'), x, y)
    for (x, y) in ((170, 14), (170, 98)): sc.spr(Em.get('banner/novgorod/0'), x, y)
    sc.spr(Pr.get('tent'), 6, 100); sc.spr(Pr.get('tent'), 188, 4)
    sc.flush(); _event_frame(sc.cv, 'СПОР С ЯРОСЛАВОМ', 'vladimir', 'yaroslav', Pt); out['yaroslav_dispute'] = (sc.cv, 'Спор с Ярославом')

    # ---------------- 6. Berestovo
    sc = Scn(W, H); ground(sc, 'grass')
    for x in range(0, W, 16): sc.cv.blit(T.get(f'ground/dirt/{rng.randrange(4)}'), x, 78)
    for x in range(0, W, 16): sc.cv.blit(T.get(f'ground/dirt/{rng.randrange(4)}'), x, 94)
    sc.spr(Bd.get('house/inn/brown'), 74, 12); sc.spr(Bd.get('house/long_hall/thatch'), 120, 4); sc.spr(Bd.get('civic/chapel/slate'), 6, 12)
    for (x, y) in ((6, 70), (198, 68), (150, 70), (56, 74)): sc.spr(Pr.get(rng.choice(['tree/pine/0', 'tree/oak/1', 'tree/pine/1'])), x, y)
    sc.spr(Cp.get('street/lamp/0'), 70, 70); sc.spr(Cp.get('street/lamp/1'), 150, 66)
    sc.unit(U, 'supply_cart_empty', 'blue', 'e', 'idle0', 110, 94)
    sc.cv.rect(96, 91, 10, 5, P['par4']); sc.cv.rect(96, 91, 10, 1, P['white']); sc.cv.rect(97, 92, 8, 1, P['gold3'])
    cast = [('priest', 'a', 's', 'work3', 88, 108), ('priest', 'd', 's', 'work4', 134, 108), ('peasant_woman', 'b', 'e', 'idle2', 78, 96), ('peasant_man', 'c', 'w', 'idle0', 142, 96), ('merchant', 'a', 'n', 'idle1', 100, 112),
            ('child', 'b', 'n', 'idle0', 120, 112), ('farmer', 'd', 'e', 'idle2', 64, 100), ('builder', 'a', 'w', 'idle0', 156, 102), ('peasant_woman', 'c', 'e', 'idle1', 58, 112), ('blacksmith', 'b', 'w', 'idle3', 164, 114)]
    for t, v, d, f, x, y in cast: sc.unit(Cv, t, v, d, f, x, y)
    for i in range(4): sc.unit(U, 'swordsman', 'blue', 's', 'idle', 70 + i * 28, 70)
    for x in (46, 180): sc.spr(Em.get('banner/rus/3'), x, 56)
    sc.flush()
    for (x, y) in ((92, 44), (148, 36), (30, 34)): sc.cv.rect(x, y, 3, 4, P['fire3']); sc.cv.px(x + 1, y, P['fire5'])
    _tint(sc.cv, (20, 26, 70), 105); _event_frame(sc.cv, 'БЕРЕСТОВО', 'vladimir', 'yaroslav', Pt); out['berestovo'] = (sc.cv, 'Берестово')
    return out


Fr = None


def emblems_preview():
    Em = Atlas_('emblems', D_CAMP)
    cv = Canvas(560, 260, (50, 40, 34, 255))
    ttext(cv, 'ЗНАКИ ВЕР (иконка, медальон: обычный / выбран / закрыт)', 4, 3, 9, P['white'], P['ink'])
    for i, n in enumerate(('pagan', 'orthodox', 'islam', 'judaism', 'latin')):
        x = 8 + i * 108
        cv.blit(Em.get(f'faith/{n}/icon'), x + 16, 20); cv.blit(Em.get(f'faith/{n}/medal/normal'), x, 40)
        cv.blit(Em.get(f'faith/{n}/medal/selected'), x + 50 - 4, 40) if False else None
        cv.blit(Em.get(f'faith/{n}/medal/locked'), x, 84) if False else None
        cv.blit(Em.get(f'faith/{n}/medal/selected'), x, 84); cv.blit(Em.get(f'faith/{n}/medal/locked'), x + 50 if False else x, 128) if False else None
        ttext(cv, Em.js['frames'][f'faith/{n}/icon']['title'], x - 6, 128, 8, P['par4'], P['ink'], bold=False, center_w=108)
    ttext(cv, 'ЗНАМЁНА ФРАКЦИЙ и ГЕРАЛЬДИКА', 4, 142, 9, P['white'], P['ink'])
    for i, f in enumerate(EM_FACTIONS):
        x = 6 + i * 68
        for k in range(2): cv.blit(Em.get(f'banner/{f}/{k * 2}'), x + k * 26, 156)
        cv.blit(Em.get(f'heraldry/{f}'), x + 4, 200)
        ttext(cv, Em.js['frames'][f'heraldry/{f}']['title'].split(' ')[0], x - 2, 232, 7, P['par4'], P['ink'], bold=False, center_w=60)
    return cv


EM_FACTIONS = ['rus', 'novgorod', 'pecheneg', 'bulgar', 'khazar', 'byzantium', 'varangian', 'perun']


def focus_preview():
    F = Atlas_('focus_icons', D_CAMP)
    ids = [k.split('/')[1] for k in F.js['frames'] if k.endswith('/normal')]
    cols = 12; rows = -(-len(ids) // cols)
    cv = Canvas(cols * 46 + 8, rows * 52 + 30, (50, 40, 34, 255))
    ttext(cv, f'ЗНАЧКИ ПОЛИТИЧЕСКИХ ФОКУСОВ ({len(ids)}): normal, available, done, locked по очереди', 4, 3, 9, P['white'], P['ink'])
    for i, fid in enumerate(ids):
        st = ['normal', 'available', 'done', 'locked'][i % 4]
        x, y = 6 + (i % cols) * 46, 20 + (i // cols) * 52
        cv.blit(F.get(f'focus/{fid}/{st}'), x + 4, y)
        ttext(cv, F.js['frames'][f'focus/{fid}/normal']['title'][:11], x - 1, y + 34, 6, P['par4'], P['ink'], bold=False, center_w=44)
    return cv


def portraits_preview():
    Pt = Atlas_('portraits', D_CAMP)
    keys = [k.split('/')[1] for k in Pt.js['frames'] if k.startswith('portrait/')]
    cv = Canvas(6 * 66 + 6, 2 * 80 + 16, (40, 30, 24, 255))
    for i, k in enumerate(keys):
        x, y = 4 + (i % 6) * 66, 14 + (i // 6) * 80
        cv.blit(Pt.get(f'portrait/{k}'), x, y); ttext(cv, Pt.js['frames'][f'portrait/{k}']['title'][:14], x - 2, y + 58, 7, P['par4'], P['ink'], bold=False, center_w=62)
        cv.blit(Pt.get(f'portrait_mini/{k}'), x + 34, y + 58) if False else None
    ttext(cv, 'ИСТОРИЧЕСКИЕ ПОРТРЕТЫ', 4, 2, 9, P['white'], P['ink'])
    return cv


def frontier_scene(W=480, H=300, seed=4):
    """Border line: abatis -> wet moat -> earth rampart with stakes -> log hillfort with towers, church, shrine, kurgans."""
    rng = random.Random(seed)
    T = Atlas_('terrain'); Fr_ = Atlas_('frontier'); Pr = Atlas_('props'); U = UnitAtlas(); Em = Atlas_('emblems', D_CAMP)
    sc = Scn(W, H)
    for y in range(0, H, 16):
        for x in range(0, W, 16): sc.cv.blit(T.get(f'ground/{"dry_grass" if y < 70 else "grass"}/{rng.randrange(4)}'), x, y)

    def mk(cells, pre):
        for (x, y) in cells:
            m = 0
            for bit, dx, dy in ((1, 0, -1), (2, 1, 0), (4, 0, 1), (8, -1, 0)):
                if (x + dx, y + dy) in cells: m |= bit
            sc.cv.blit(Fr_.get(f'{pre}/{m}'), x * 16, y * 16)
    mk({(x, 5) for x in range(0, 30)}, 'moat_wet')
    mk({(x, 6) for x in range(0, 30)}, 'rampart_stakes')
    mk({(x, 17) for x in range(0, 14)} | {(13, y) for y in range(17, 19)}, 'moat_dry')
    for k in range(13): sc.spr(Fr_.get(f'abatis/{k % 4}'), 2 + k * 36, 58 - (k % 2) * 3, sort=60)
    for k in range(6): sc.cv.blit(Fr_.get('wall_std_log/10'), 144 + k * 32, 128)
    sc.spr(Fr_.get('gate_std_log/closed'), 208, 128, sort=140)
    sc.spr(Fr_.get('watchtower_beacon/1'), 112, 118, sort=200); sc.spr(Fr_.get('watchtower/0'), 336, 118, sort=200)
    sc.spr(Fr_.get('church/0'), 222, 166, sort=300); sc.spr(Fr_.get('shrine/0'), 24, 206, sort=300)
    sc.spr(Fr_.get('kurgan/1'), 380, 214, sort=300); sc.spr(Fr_.get('kurgan/0'), 420, 240, sort=300)
    sc.spr(Fr_.get('beacon/2'), 60, 108, sort=200); sc.spr(Fr_.get('beacon/0'), 420, 106, sort=200)
    for i in range(7): sc.unit(U, 'pecheneg_horse_archer' if i % 2 else 'pecheneg_raider', 'red', 's', ['walk1', 'walk3', 'walk5'][i % 3], 40 + i * 62, 24 + (i % 2) * 16)
    for i in range(9): sc.unit(U, 'varangian' if i % 3 == 0 else 'swordsman', 'blue', 'n', ['idle2', 'attack1', 'idle0'][i % 3], 150 + i * 22, 112 + (i % 2) * 4)
    sc.unit(U, 'dobrynya', 'blue', 'n', 'idle1', 96, 146); sc.unit(U, 'horse_archer', 'blue', 'n', 'attack3', 392, 146)
    for (x, y) in ((24, 140), (440, 176), (300, 250), (70, 262)): sc.spr(Pr.get(rng.choice(['tree/pine/0', 'tree/pine/1', 'tree/oak/0'])), x, y)
    sc.spr(Em.get('banner/rus/1'), 190, 100, sort=300); sc.spr(Em.get('banner/rus/3'), 278, 100, sort=300)
    sc.flush()
    for (txt, x, y) in (('засека', 6, 44), ('ров с водой', 6, 70), ('вал с частоколом', 6, 100), ('городня (бревенчатая стена)', 150, 184), ('сторожевая вышка + маяк', 70, 96),
                        ('сухой ров', 6, 280), ('капище', 28, 196), ('курган', 384, 204), ('храм', 232, 158)):
        ttext(sc.cv, txt, x, y, 8, P['white'], P['ink'], outline=True)
    return sc.cv


def dirs_chart():
    names = ['militia', 'swordsman', 'spearman', 'archer', 'crossbowman', 'light_cavalry', 'heavy_cavalry', 'supply_cart']
    D = os.path.join(ROOT, 'units')
    cv = Canvas(8 * 4 * 50 + 14, 2 * 56 + 30, (84, 130, 66, 255))
    ttext(cv, 'НАПРАВЛЕНИЯ s, w, n, e: синие (верх) и красные (низ)', 4, 3, 9, P['white'], P['ink'])
    for ni, n in enumerate(names):
        js = json.load(open(f'{D}/{n}.json')); sheet = np.array(Image.open(f'{D}/{js["image"]}').convert('RGBA'))
        for ti, team in enumerate(('blue', 'red')):
            for di, d in enumerate('swne'):
                x, yy, w, h = js['frames'][f'{team}/{d}/walk2']; c = Canvas(w, h); c.a = sheet[yy:yy + h, x:x + w].copy()
                cv.blit(c, 6 + (ni * 4 + di) * 50, 20 + ti * 56)
    return cv


def civilians_preview():
    D = D_CIV
    types = ['farmer', 'peasant_man', 'peasant_woman', 'child', 'merchant', 'blacksmith', 'builder', 'priest']
    cv = Canvas(24 * 34 + 160, len(types) * 36 + 24, (96, 144, 76, 255))
    ttext(cv, 'ЖИТЕЛИ: idle×4 | walk×8 | work×6 | hurt×2 | dead×4', 4, 3, 9, P['white'], P['ink'])
    for r, t in enumerate(types):
        js = json.load(open(f'{D}/{t}.json')); sheet = np.array(Image.open(f'{D}/{js["image"]}').convert('RGBA'))

        def fr(v, d, f):
            x, yy, w, h = js['frames'][f'{v}/{d}/{f}']; c = Canvas(w, h); c.a = sheet[yy:yy + h, x:x + w].copy(); return c
        y = 20 + r * 36
        ttext(cv, f"{js['title']}", 2, y + 6, 8, P['white'], P['ink']); ttext(cv, js['work'], 2, y + 17, 7, P['par4'], P['ink'], bold=False)
        x = 84
        for f in js['frames_order']:
            cv.blit(fr('a', 's', f), x, y); x += 34
        for v in 'bcd':
            cv.blit(fr(v, 's', 'walk2'), x + 4, y); x += 34
    return cv


if __name__ == '__main__':
    m = battle_scene(1152, 704, 320, 288, 15, 9, exp_sides=('n', 'e'), blue_sq=(12, 6), red_scale=1.0, river=True)
    m.save(f'{KIT}/preview_map.png', 2)
    print('map', m.stats)
    menu_battle().save(f'{KIT}/preview_menu.png', 2)
    walls_showcase().save(f'{KIT}/preview_walls.png', 3)
    mm = mass_5000(); mm.save(f'{KIT}/preview_mass5000.png', 2); print('mass units', mm.stats)
    city_scene().save(f'{KIT}/preview_city.png', 2)
    buildings_showcase().save(f'{KIT}/preview_buildings.png', 2)
    pause_scene().save(f'{D_PT}/preview_pause.png', 2)
    trade_scene(None, 0, 'n').save(f'{D_PT}/preview_trade_fog.png', 2)
    trade_scene('n', 1).save(f'{D_PT}/preview_trade_selected.png', 2)
    game_buttons_preview().save(f'{D_GB}/preview_game_buttons.png', 2)
    civilians_preview().save(f'{D_CIV}/preview_civilians.png', 3)
    os.makedirs(f'{D_CAMP}/events', exist_ok=True)
    meta = {}
    for k, (im, title) in events().items():
        im.save(f'{D_CAMP}/events/{k}.png', 1); im.save(f'{D_CAMP}/events/{k}_x3.png', 3); meta[k] = {'title': title, 'file': f'events/{k}.png', 'size': [im.w, im.h]}
    json.dump(meta, open(f'{D_CAMP}/events/events.json', 'w'), ensure_ascii=False, indent=1)
    emblems_preview().save(f'{D_CAMP}/preview_emblems.png', 3); focus_preview().save(f'{D_CAMP}/preview_focus.png', 3); portraits_preview().save(f'{D_CAMP}/preview_portraits.png', 3)
    frontier_scene().save(f'{KIT}/preview_frontier.png', 2)
    hist = ['varangian', 'horse_archer', 'dobrynya', 'pecheneg_horse_archer', 'pecheneg_raider', 'bulgar_warrior', 'khazar_lancer', 'khazar_archer', 'byzantine_skutatos', 'byzantine_toxotes', 'byzantine_kataphract']
    units_chart(hist, 'ИСТОРИЧЕСКИЕ ЮНИТЫ: Русь, печенеги, булгары, хазары, Византия (25 кадров)').save(f'{os.path.join(ROOT, "units")}/preview_hist_units.png', 2)
    hud_strip().save(f'{KIT}/preview_hud.png', 3)
    os.makedirs(os.path.join(ROOT, 'units'), exist_ok=True)
    countryside_scene().save(f'{KIT}/preview_countryside.png', 2)
    units_chart().save(f'{os.path.join(ROOT, "units")}/preview_units.png', 2)
    dirs_chart().save(f'{os.path.join(ROOT, "units")}/preview_directions.png', 3)
    print('previews written')
