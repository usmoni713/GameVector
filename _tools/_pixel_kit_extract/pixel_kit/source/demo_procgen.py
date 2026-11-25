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
SEED = int(sys.argv[2]) if len(sys.argv) > 2 else 7


# ================================================================== atlas readers
class Atlas_:
    def __init__(self, name):
        self.js = json.load(open(f'{KIT}/{name}.json'))
        self.sheet = np.array(Image.open(f'{KIT}/{name}.png').convert('RGBA'))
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
    def __init__(self, name='units_atlas'):
        self.js = json.load(open(f'{KIT}/{name}.json'))
        self.sheet = np.array(Image.open(f'{KIT}/{name}.png').convert('RGBA'))
        self.cache = {}

    def get(self, unit, team, d, frame):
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
            if rng.random() > .7: continue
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
                cv.blit(U.get(nm, 'blue', 'n', 'attack1' if i % 2 else 'idle'), 8 + i * 32 + int(px_) - 12 - (8 if level == 'exp' else 0) + (8 if level == 'exp' else 0) - 0, y + int(py_) - 12)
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


def units_chart():
    U = UnitAtlas()
    names = ['militia', 'swordsman', 'spearman', 'archer', 'crossbowman', 'light_cavalry', 'heavy_cavalry', 'supply_cart', 'supply_cart_empty']
    cv = Canvas(40 * 12 + 120, len(names) * 52 + 12, (84, 130, 66, 255))
    for r, n in enumerate(names):
        y = r * 52 + 4
        cv.blit(text(n.upper().replace('_', ' '), P['white'], P['ink']), 3, y + 22)
        x = 100
        cs = U.js['units'][n]['cell'][0]
        for f in ['idle', 'walk0', 'walk1', 'walk2', 'walk3', 'attack0', 'attack1', 'attack2', 'dead']:
            if n.startswith('supply') and f.startswith('attack'): continue
            cv.blit(U.get(n, 'blue', 's', f), x, y + (48 - cs) // 2); x += cs + 6
        for d in ('w', 'n', 'e'):
            cv.blit(U.get(n, 'red', d, 'walk1'), x + 6, y + (48 - cs) // 2); x += cs + 6
    return cv


if __name__ == '__main__':
    m = battle_scene(1152, 704, 320, 288, 15, 9, exp_sides=('n', 'e'), blue_sq=(12, 6), red_scale=1.0, river=True)
    m.save(f'{KIT}/preview_map.png', 2)
    print('map', m.stats)
    menu_battle().save(f'{KIT}/preview_menu.png', 2)
    walls_showcase().save(f'{KIT}/preview_walls.png', 3)
    mm = mass_5000(); mm.save(f'{KIT}/preview_mass5000.png', 2); print('mass units', mm.stats)
    hud_strip().save(f'{KIT}/preview_hud.png', 3)
    units_chart().save(f'{KIT}/preview_units.png', 3)
    print('previews written')
