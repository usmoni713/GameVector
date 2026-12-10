"""Faith signs, faction banners / heraldry and political-focus icons (Vladimir campaign)."""
import math
from scipy import ndimage
from .core import *
from . import gamebtn as GB

G = [P['gold1'], P['gold2'], P['gold3'], P['gold4']]
CREAM = P['par5']


def _ink(c): return c.outline(P['ink'])


# ================================================================== faith symbols (20x20 detailed)
def sym_pagan(c):
    """Wooden idol of Perun: silver head, golden moustache, carved pillar."""
    for y in range(8, 19):
        for x in range(6, 14):
            col = P['wood3'] if (y // 3) % 2 else P['wood2']
            if x == 6: col = P['wood4']
            elif x == 13: col = P['wood1']
            c.px(x, y, col)
    c.hline(6, 12, 8, P['rd3']); c.hline(6, 15, 8, P['gold2'])                         # painted bands
    c.rect(4, 9, 2, 5, P['wood2']); c.rect(14, 9, 2, 5, P['wood2'])                    # arm stubs
    c.ellipse(10, 6, 4.2, 4.4, P['fe4']); c.ellipse(9, 5, 2, 2, P['fe5'])
    c.px(8, 5, P['ink']); c.px(11, 5, P['ink'])
    c.hline(7, 7, 6, P['gold3']); c.px(6, 8, P['gold3']); c.px(13, 8, P['gold3']); c.hline(8, 8, 4, P['gold2'])   # moustache
    c.rect(7, 18, 6, 2, P['st3']); c.hline(7, 18, 6, P['st5'])
    _ink(c)


def sym_orthodox(c):
    for (x0, y0, w, h) in ((9, 1, 3, 18), (6, 4, 9, 2), (3, 8, 15, 2)):
        c.rect(x0, y0, w, h, G[2]); c.hline(x0, y0, w, G[3]); c.hline(x0, y0 + h - 1, w, G[1])
    for i in range(8):                                                                   # slanted foot-rest
        c.hline(6 + i, 15 + (7 - i) // 4, 1, G[1]); c.px(6 + i, 14 + (7 - i) // 4, G[2]); c.px(6 + i, 16 + (7 - i) // 4, G[1])
    _ink(c)


def sym_islam(c):
    c.circle(9, 10, 7.6, G[2])
    c.circle(12.2, 9, 6.2, CLEAR)                                                        # cut-out -> crescent
    for y in range(20):
        for x in range(20):
            if (x - 12.2 + .5) ** 2 + (y - 9 + .5) ** 2 <= 6.2 ** 2: c.a[y, x] = 0
    for y in range(4, 16): c.px(4, y, G[3]) if c.a[y, 4][3] else None
    pts = [(15.5, 5.0), (16.4, 7.4), (18.8, 7.4), (16.8, 9.0), (17.6, 11.4), (15.5, 10.0), (13.4, 11.4), (14.2, 9.0), (12.2, 7.4), (14.6, 7.4)]
    for y in range(3, 14):
        for x in range(11, 20):
            ins = False; j = len(pts) - 1
            for i in range(len(pts)):
                if ((pts[i][1] > y + .5) != (pts[j][1] > y + .5)) and (x + .5 < (pts[j][0] - pts[i][0]) * (y + .5 - pts[i][1]) / (pts[j][1] - pts[i][1]) + pts[i][0]): ins = not ins
                j = i
            if ins: c.px(x, y, G[3])
    _ink(c)


def sym_judaism(c):
    base = G[2]
    c.rect(9, 5, 2, 12, base); c.rect(6, 17, 8, 2, G[1]); c.hline(6, 17, 8, G[3]); c.rect(8, 15, 4, 2, base)
    for k, (dx, top) in enumerate(((3, 6), (6, 5))):                                       # three arms on each side
        for sgn in (-1, 1):
            xs = 10 + sgn * dx
            for y in range(top + 4, 15):
                c.px(xs if y < 12 else int(round(10 + sgn * (dx * (15 - y) / 3.0 + 0))), y, base)
            for y in range(top + 3, 13): c.px(xs, y, base)
            c.hline(min(xs, 10 + sgn * 1), 13 - (0), abs(xs - 10) + 1, base) if False else None
    for y in (13, 14): c.hline(4, y, 12, base)
    for xs in (4, 7, 10, 13, 16) if False else (4, 7, 10, 13, 16):
        c.px(xs, 3, P['fire4']); c.px(xs, 4, P['fire3'])
    for xs in (4, 7, 13, 16): c.vline(xs, 5, 8, base)
    c.px(10, 2, P['fire4']); c.px(10, 3, P['fire3'])
    _ink(c)


def sym_latin(c):
    for (x0, y0, w, h) in ((9, 1, 3, 18), (4, 5, 13, 3)):
        c.rect(x0, y0, w, h, G[2]); c.hline(x0, y0, w, G[3]); c.hline(x0, y0 + h - 1, w, G[1]); c.vline(x0, y0, h, G[3])
    c.px(10, 11, P['rd3']); c.px(10, 6, P['rd3'])
    _ink(c)


SYMS = {'pagan': sym_pagan, 'orthodox': sym_orthodox, 'islam': sym_islam, 'judaism': sym_judaism, 'latin': sym_latin}
FAITH_NAMES = {'pagan': 'язычество (Перун)', 'orthodox': 'православие', 'islam': 'ислам', 'judaism': 'иудаизм', 'latin': 'латинское христианство'}
FAITH_BG = {'pagan': [rgb('#3a1410'), rgb('#5a2018'), rgb('#7a2c20')], 'orthodox': [rgb('#10204a'), rgb('#1a3470'), rgb('#2a4c98')],
            'islam': [rgb('#0e3a20'), rgb('#165a30'), rgb('#208040')], 'judaism': [rgb('#1a1a4a'), rgb('#2a2a70'), rgb('#3c3c98')], 'latin': [rgb('#4a1018'), rgb('#701a24'), rgb('#98283a')]}


def faith_symbol(name):
    c = Canvas(20, 20); SYMS[name](c); return c


def faith_icon(name):
    """16x16 UI icon (symbol shrunk by hand-picked crop of the detailed art)."""
    s = faith_symbol(name)
    im = s.to_image().resize((16, 16), Image.NEAREST)
    c = Canvas(16, 16); c.a = np.array(im); return c


def faith_medal(name, state='normal'):
    c = Canvas(40, 40); cx = cy = 20
    bg = FAITH_BG[name]
    gray = state == 'locked'
    rim = [P['gold1'], P['gold2'], P['gold3'], P['gold4']]
    if gray: rim = [rgb('#3a3a3a'), rgb('#5a5a5a'), rgb('#7a7a7a'), rgb('#9a9a9a')]
    if state == 'selected':
        for a in range(0, 360, 5):
            for r in (19.2, 18.4): c.px(int(cx + math.cos(math.radians(a)) * r), int(cy + math.sin(math.radians(a)) * r), rgb('#ffd83a'))
    c.circle(cx, cy, 18, P['ink']); c.circle(cx, cy, 17, rim[2]); c.circle(cx, cy, 15.4, rim[0]); c.circle(cx, cy, 14.4, P['ink'])
    for y in range(40):
        for x in range(40):
            d = math.hypot(x + .5 - cx, y + .5 - cy)
            if d <= 13.6:
                t = d / 13.6
                col = bg[0] if t > .7 else (bg[1] if t > .35 else bg[2])
                if gray: g = int(.3 * col[0] + .59 * col[1] + .11 * col[2]); col = (g, g, g, 255)
                c.px(x, y, col)
    for a in range(0, 360, 30):
        c.px(int(cx + math.cos(math.radians(a)) * 16.2), int(cy + math.sin(math.radians(a)) * 16.2), rim[3])
    sym = faith_symbol(name)
    if gray:
        for yy in range(20):
            for xx in range(20):
                p = sym.a[yy, xx]
                if p[3]: g = int(.3 * p[0] + .59 * p[1] + .11 * p[2]); sym.a[yy, xx] = (g, g, g, 255)
    c.blit(sym, 10, 10)
    return c


# ================================================================== banners
FACTIONS = {
    'rus':         dict(name='Русь (Владимир)',      field=[P['rd1'], P['rd2'], P['rd3'], P['rd4']], trim=G, sign='bident'),
    'novgorod':    dict(name='Новгород (Ярослав)',   field=[rgb('#102a4a'), rgb('#1a4678'), rgb('#2868a8'), rgb('#4890d0')], trim=G, sign='bident_cross'),
    'pecheneg':    dict(name='Печенеги',             field=[rgb('#4a3410'), rgb('#6a4a1a'), rgb('#8a6428'), rgb('#b08838')], trim=[P['ink'], rgb('#2a1c12'), rgb('#4a3422'), rgb('#6e5236')], sign='tamga_p'),
    'bulgar':      dict(name='Волжская Булгария',    field=[rgb('#12301a'), rgb('#1d5a2a'), rgb('#27803a'), rgb('#38a04a')], trim=[rgb('#a8a8a8'), rgb('#c8c8c8'), rgb('#e8e8e8'), P['white']], sign='tamga_b'),
    'khazar':      dict(name='Хазария',              field=[rgb('#1a3a78'), rgb('#2a5aa8'), rgb('#3a7ad0'), rgb('#6aa8f0')], trim=[rgb('#a8a8a8'), rgb('#c8c8c8'), rgb('#e8e8e8'), P['white']], sign='tamga_k'),
    'byzantium':   dict(name='Византия',             field=[rgb('#2a1236'), rgb('#431f56'), rgb('#5c2d74'), rgb('#7a4694')], trim=G, sign='chirho'),
    'varangian':   dict(name='Варяги',               field=[rgb('#101010'), rgb('#1c1c1c'), rgb('#2c2c2c'), rgb('#444444')], trim=[rgb('#a8a8a8'), rgb('#c8c8c8'), rgb('#e8e8e8'), P['white']], sign='raven'),
    'perun':       dict(name='Культ Перуна',         field=[P['rd0'], P['rd1'], P['rd2'], P['rd3']], trim=G, sign='lightning'),
}


def mark(sign, col, size=10):
    c = Canvas(size, size)
    if sign in ('bident', 'bident_cross'):
        c.vline(5, 2, 7, col); c.vline(2, 1, 5, col); c.vline(8, 1, 5, col); c.hline(2, 6, 7, col); c.hline(3, 9, 5, col); c.px(5, 1, col)
        c.px(1, 1, col) if False else None; c.px(3, 5, col); c.px(7, 5, col)
        if sign == 'bident_cross': c.hline(4, 0, 3, col)
    elif sign == 'tamga_p':
        c.circle(5, 3, 2.2, col); c.circle(5, 3, 1.0, CLEAR); c.vline(5, 5, 5, col); c.hline(2, 8, 7, col); c.px(2, 9, col); c.px(8, 9, col)
        for y in range(10):
            for x in range(10):
                if (x - 5 + .5) ** 2 + (y - 3 + .5) ** 2 <= 1.0: c.a[y, x] = 0
    elif sign == 'tamga_b':
        c.hline(1, 1, 8, col); c.vline(5, 1, 8, col); c.vline(1, 1, 3, col); c.vline(8, 1, 3, col); c.hline(3, 8, 5, col); c.px(3, 6, col); c.px(7, 6, col)
    elif sign == 'tamga_k':
        for x in (2, 5, 8): c.vline(x, 2, 6, col)
        c.hline(2, 8, 7, col); c.px(5, 0, col); c.px(5, 1, col)
    elif sign == 'chirho':
        c.line(1, 1, 8, 8, col); c.line(8, 1, 1, 8, col); c.vline(4, 0, 10, col); c.hline(4, 0, 3, col); c.px(6, 1, col); c.px(6, 2, col); c.hline(4, 3, 3, col)
    elif sign == 'raven':
        c.ellipse(5, 6, 3.4, 2.2, col); c.line(1, 3, 4, 5, col); c.line(9, 3, 6, 5, col); c.line(0, 2, 1, 3, col); c.line(9, 2, 9, 3, col)
        c.px(7, 4, col); c.px(8, 3, col); c.px(3, 8, col); c.px(5, 9, col); c.px(7, 8, col)
    elif sign == 'lightning':
        for (x, y) in ((6, 0), (5, 1), (4, 2), (3, 3), (4, 4), (5, 4), (4, 5), (3, 6), (2, 7), (1, 8), (2, 9)): c.px(x, y, col); c.px(x + 1, y, col)
    return c


def banner(faction, frame=0):
    """Hanging banner on a pole, 24x34, 4-frame wave."""
    F = FACTIONS[faction]; fld, trim = F['field'], F['trim']
    c = Canvas(24, 34)
    c.rect(2, 0, 2, 34, P['ink']); c.vline(2, 1, 32, P['wood4']); c.vline(3, 1, 32, P['wood1'])
    c.circle(3, 1.5, 2.0, trim[2]) if False else c.rect(1, 0, 4, 3, trim[2]); c.px(2, 0, trim[3])
    c.rect(4, 3, 18, 2, P['ink']); c.hline(4, 3, 18, trim[3]); c.hline(4, 4, 18, trim[1])                    # cross-bar
    wob = lambda y: int(round(math.sin((y * .38) + frame * 1.57) * 1.2))
    for y in range(5, 30):
        o = wob(y)
        tail = 0
        if y >= 24: tail = (y - 24) // 1                                                                   # swallow-tail
        x0, x1 = 5 + o, 21 + o
        for x in range(x0, x1 + 1):
            if y >= 24 and abs(x - (x0 + x1) / 2) < (y - 23) * 1.4: continue
            col = fld[2]
            if x == x0: col = fld[3]
            elif x >= x1 - 2: col = fld[1]
            if y == 29 or (y >= 24 and abs(abs(x - (x0 + x1) / 2) - (y - 23) * 1.4) < 1.0): col = trim[1]
            c.px(x, y, col)
        c.px(x0 - 1, y, P['ink']); c.px(x1 + 1, y, P['ink'])
    for x in range(4, 22): c.px(x + wob(5), 5, trim[2])
    m = mark(F['sign'], trim[3]); mo = mark(F['sign'], P['ink'])
    c.blit(mo, 8 + wob(14) + 1, 10 + 1); c.blit(m, 8 + wob(14), 10)
    for x in (8, 13, 18): c.px(x + wob(26) if False else x, 5, trim[3])
    return c


def heraldry(faction):
    """24x28 heater shield for UI lists."""
    F = FACTIONS[faction]; fld, trim = F['field'], F['trim']
    m = GB.mask_shield(24, 28)
    c = GB.render_plate(m, [fld[0], fld[1], fld[2], fld[3], fld[3]], 'normal')
    mk = mark(F['sign'], trim[3]); mo = mark(F['sign'], P['ink'])
    c.blit(mo, 7, 8); c.blit(mk, 6, 7)
    return c


# ================================================================== political focus icons (20x20 pictograms)
W_ = P['par5']; Y = P['gold3']; Yd = P['gold1']; Yl = P['gold4']; R_ = P['rd3']; B_ = P['bl3']; S_ = P['fe4']; Wd = P['wood3']; Gn = P['gr3']


def _P(fn):
    def make():
        c = Canvas(20, 20); fn(c); c.outline(P['ink']); return c
    return make


def _helm(c): c.ellipse(10, 10, 6.4, 6.4, S_); c.rect(4, 11, 12, 6, S_); c.vline(10, 4, 10, P['fe6']); c.rect(8, 11, 4, 2, P['ink']); c.px(6, 6, P['fe6'])
def _spear(c): c.line(3, 18, 16, 3, Wd); c.line(4, 18, 17, 3, Wd); c.px(17, 2, S_); c.px(16, 2, P['fe5']); c.px(17, 3, S_)
def _axe(c): c.line(4, 18, 14, 4, Wd); c.line(5, 18, 15, 4, Wd); c.ellipse(14.5, 6.0, 3.8, 3.2, S_); c.ellipse(15.5, 5.4, 2.0, 1.8, P['fe6']); c.px(10, 5, P['ink'])
def _bow(c):
    for i in range(-8, 9): c.px(int(5 + (1 - (i / 8.0) ** 2) * 4), int(10 + i), Wd); c.px(int(6 + (1 - (i / 8.0) ** 2) * 4), int(10 + i), P['wood1'])
    c.vline(5, 2, 17, W_); c.line(5, 10, 17, 10, Wd); c.px(18, 10, S_); c.px(17, 9, S_); c.px(17, 11, S_)
def _bogatyr(c): c.ellipse(10, 11, 6, 6, Y); c.rect(4, 12, 12, 5, Y); c.hline(4, 12, 12, Yl); c.rect(8, 12, 4, 2, P['ink']); c.vline(10, 1, 6, R_); c.vline(11, 2, 5, P['rd4']); c.px(7, 7, P['white'])
def _rampart(c):
    for y in range(7, 17):
        for x in range(0, 20):
            if y >= 17 - min(x, 19 - x) * .8 - 1 and y >= 8: c.px(x, y, P['dt3'] if (x + y) % 3 else P['dt2'])
    for x in range(2, 19, 3): c.vline(x, 3, 6, Wd); c.px(x, 2, S_)
    c.hline(0, 17, 20, P['dt1'])
def _tower(c): c.rect(5, 6, 10, 12, Wd); c.rect(4, 4, 12, 3, P['red_roof3']); c.hline(4, 4, 12, P['red_roof5']); c.rect(8, 11, 4, 7, P['wood1']); c.px(9, 8, P['fire4']); c.px(10, 8, P['fire3']); c.px(10, 1, P['fire3']); c.px(10, 2, P['fire4']); c.px(9, 2, P['fire3'])
def _ram(c): c.rect(2, 10, 14, 4, Wd); c.hline(2, 10, 14, P['wood5']); c.rect(14, 9, 4, 6, S_); c.circle(5, 16, 2.4, P['wood1']); c.circle(12, 16, 2.4, P['wood1']); c.rect(3, 6, 12, 3, P['red_roof3'])
def _fork(c): c.vline(10, 6, 13, Wd); c.vline(11, 6, 13, Wd); c.hline(6, 6, 10, S_); [c.vline(x, 1, 6, S_) for x in (6, 10, 15)]
def _armory(c): c.line(4, 16, 14, 4, P['fe5']); c.line(5, 16, 15, 4, P['fe4']); c.line(3, 12, 8, 17, Y); c.circle(14, 14, 4.6, B_); c.circle(14, 14, 2, S_)
def _horse(c): c.ellipse(9, 12, 5.2, 6.2, P['br3']); c.rect(10, 3, 4, 9, P['br3']); c.rect(8, 2, 8, 4, P['br4']); c.px(9, 4, P['ink']); c.vline(8, 4, 8, P['hr1']); c.px(15, 5, P['hr1'])
def _unite(c):
    for x in (6, 10, 14): c.line(x, 17, x + (-2 if x == 6 else (2 if x == 14 else 0)), 3, Wd); c.px(x + (-2 if x == 6 else (2 if x == 14 else 0)), 2, S_)
    c.rect(5, 10, 11, 3, R_); c.hline(5, 10, 11, P['rd4'])
def _vassal(c): c.rect(4, 4, 12, 4, Y); [c.px(x, 3, Yl) for x in (4, 8, 12, 15)]; c.hline(4, 4, 12, Yl); c.line(3, 15, 8, 12, W_); c.line(17, 15, 12, 12, W_); c.rect(8, 11, 4, 3, P['sk3'])
def _veche(c): c.ellipse(10, 10, 6, 6.4, Y); c.rect(4, 11, 12, 6, Y); c.hline(3, 17, 14, Yd); c.circle(10, 17, 1.4, P['fe3']); c.rect(9, 2, 2, 3, P['fe3']); c.hline(6, 8, 4, Yl)
def _pravda(c): c.rect(4, 3, 12, 15, W_); c.rect(3, 2, 14, 2, P['par3']); c.rect(3, 17, 14, 2, P['par3']); [c.hline(6, y, 8, P['wood2']) for y in (7, 9, 11)]; c.circle(13, 15, 2.4, R_); c.px(12, 14, P['rd5'])
def _tribute(c): c.ellipse(9, 14, 5.6, 4.6, P['sd2']); c.hline(6, 10, 6, P['gold1']); [c.ellipse(15, 14 - k * 3, 2.8, 1.6, Y) for k in range(3)]; c.px(14, 12, Yl)
def _succession(c):
    for (x, y) in ((10, 4), (5, 12), (15, 12), (3, 17), (7, 17)): c.circle(x, y, 2.2, Y); c.circle(x, y, 1.0, P['sk3'])
    c.vline(10, 6, 3, W_); c.hline(5, 9, 11, W_); c.vline(5, 9, 3, W_); c.vline(15, 9, 3, W_)
def _marry(c): c.circle(7, 10, 5, Y); c.circle(7, 10, 3.2, CLEAR); c.circle(13, 10, 5, P['fe4']); c.circle(13, 10, 3.2, CLEAR); c.px(10, 6, R_); c.px(10, 14, R_)
def _embassy(c): c.rect(3, 5, 14, 11, W_); c.hline(3, 5, 14, P['par3']); c.line(3, 5, 10, 11, P['par2']); c.line(17, 5, 10, 11, P['par2']); c.circle(10, 12, 2.2, R_); c.px(9, 11, P['rd5'])
def _mint(c): c.circle(10, 10, 7.4, Y); c.circle(10, 10, 5.8, Yd); c.circle(10, 10, 5.2, Y); m = mark('bident', Yd); c.blit(m, 5, 5)
def _throne(c): c.rect(5, 2, 10, 9, R_); c.rect(5, 2, 10, 2, Y); c.rect(4, 10, 12, 4, Wd); c.rect(4, 14, 3, 5, Wd); c.rect(13, 14, 3, 5, Wd); c.hline(5, 6, 10, P['rd4'])
def _key(c): c.circle(7, 7, 4.2, Y); c.circle(7, 7, 2, CLEAR); c.rect(10, 10, 3, 9, Y); c.rect(11, 14, 4, 2, Y); c.rect(11, 17, 3, 2, Y)
def _crown(c): c.rect(3, 9, 14, 7, Y); [c.px(x, 8 - (1 if x in (3, 17) else 0), Y) for x in range(3, 18)]; [c.vline(x, 4, 5, Y) for x in (4, 10, 16)]; c.px(4, 3, Yl); c.px(10, 3, Yl); c.px(16, 3, Yl); c.hline(3, 9, 14, Yl); c.px(7, 12, R_); c.px(10, 12, B_); c.px(13, 12, R_)
def _idol(c): from_ = sym_pagan; from_(c)
def _baptism(c): c.rect(9, 1, 3, 11, Y); c.rect(6, 4, 9, 2, Y); c.ellipse(10, 15, 7, 3.4, P['wa3']); c.ellipse(10, 14, 5, 1.6, P['wa5']); [c.px(x, y, P['wa4']) for (x, y) in ((4, 11), (16, 11), (10, 12))]
def _church(c): c.rect(4, 10, 12, 8, W_); c.rect(8, 13, 4, 5, Wd); c.ellipse(10, 7, 4.4, 4.6, Y); c.px(10, 1, Y); c.vline(10, 1, 4, Y); c.hline(9, 2, 3, Y); c.ellipse(5, 9, 2.2, 2.6, Y); c.ellipse(15, 9, 2.2, 2.6, Y); c.px(9, 5, Yl)
def _monastery(c): c.rect(7, 6, 6, 12, P['st4']); c.rect(6, 3, 8, 4, P['red_roof3']); c.vline(10, 0, 3, Y); c.hline(9, 1, 3, Y); c.rect(9, 10, 2, 8, P['ink']); c.ellipse(10, 13, 2, 2.4, Y); c.hline(5, 18, 10, P['st2'])
def _tithe(c): c.circle(7, 10, 5.4, Y); c.circle(7, 10, 3.6, Yd); c.circle(7, 10, 3.0, Y); c.rect(14, 4, 3, 13, W_); c.rect(11, 7, 9, 3, W_)
def _icon(c): c.rect(4, 2, 12, 16, P['wood3']); c.rect(5, 3, 10, 14, Y); c.circle(10, 8, 3.8, P['sk3']); c.circle(10, 8, 5.4, CLEAR) if False else None; c.hline(5, 14, 10, R_); c.hline(5, 15, 10, B_); c.circle(10, 8, 6.0, Yl) if False else None; [c.px(10 + int(math.cos(math.radians(a)) * 5.6), 8 + int(math.sin(math.radians(a)) * 5.6), Yl) for a in range(0, 360, 20)]
def _clergy(c): c.rect(4, 12, 12, 6, W_); [c.hline(10 - k - 1, 2 + k, 2 * (k + 1), W_) for k in range(10)]; c.hline(4, 12, 12, Y); c.vline(10, 5, 7, Y); c.hline(8, 8, 5, Y); c.hline(4, 17, 12, Y)
def _scales(c): c.vline(10, 3, 14, Yd); c.hline(3, 5, 14, Y); c.hline(6, 17, 8, Y); c.line(3, 5, 1, 11, Y); c.line(3, 5, 5, 11, Y); c.line(17, 5, 15, 11, Y); c.line(17, 5, 19, 11, Y); c.hline(1, 11, 5, Y); c.hline(15, 11, 5, Y)
def _boat(c): c.rect(2, 12, 16, 4, Wd); [c.hline(2 + k, 16 + (k if k < 2 else 0), 1, Wd) for k in range(2)]; c.hline(2, 12, 16, P['wood5']); c.vline(10, 2, 10, P['wood2']); [c.hline(10, 3 + y, 1 + y * 7 // 8, W_) for y in range(8)]; c.hline(0, 17, 20, P['wa3'])
def _market(c): c.rect(2, 4, 16, 5, R_); [c.rect(2 + k * 4, 4, 2, 5, W_) for k in range(4)]; c.rect(3, 9, 14, 8, Wd); c.rect(4, 11, 3, 3, Y); c.rect(9, 11, 3, 3, R_); c.rect(13, 11, 3, 3, Gn)
def _furs(c): c.ellipse(10, 10, 7, 5.4, P['br3']); c.ellipse(10, 9, 5.4, 3.6, P['br4']); c.rect(2, 6, 3, 3, P['br2']); c.rect(15, 6, 3, 3, P['br2']); c.rect(3, 13, 3, 4, P['br2']); c.rect(14, 13, 3, 4, P['br2']); c.px(8, 8, P['sd3'])
def _honey(c): c.ellipse(10, 13, 6.4, 5.4, P['wood3']); c.rect(5, 7, 10, 3, P['wood4']); c.ellipse(10, 7, 5, 1.8, P['gold2']); c.vline(8, 9, 5, P['gold3']); c.px(8, 14, P['gold4']); c.hline(6, 13, 8, P['wood1'])
def _grain(c): [c.line(10, 18, x, 3 + (k % 2), Y) for k, x in enumerate((4, 7, 10, 13, 16))]; c.hline(6, 12, 9, Wd); c.hline(6, 13, 9, P['wood1']); [c.px(x, 2 + (k % 2), Yl) for k, x in enumerate((4, 7, 10, 13, 16))]
def _amber(c): c.ellipse(10, 11, 6.6, 6.2, P['gold2']); c.ellipse(10, 10, 5, 4.6, P['gold3']); c.ellipse(8, 8, 2, 1.6, P['gold4']); c.px(12, 14, P['fire2'])
def _salt(c): c.ellipse(10, 13, 6.6, 5.4, W_); c.rect(5, 5, 10, 4, P['par3']); c.hline(5, 6, 10, P['wood2']); c.px(8, 12, P['fe4']); c.px(12, 14, P['fe4']); c.hline(6, 17, 8, P['par1'])
def _craft(c): c.rect(3, 12, 14, 3, S_); c.rect(5, 15, 10, 3, P['fe2']); c.rect(2, 10, 4, 3, S_); c.line(5, 3, 15, 9, Wd); c.rect(12, 4, 6, 4, S_); c.hline(12, 4, 6, P['fe6'])
def _road(c): [c.hline(8 - k // 2 + (1 if k > 6 else 0), 17 - k, 4 + k // 1 + (0), P['dt3'] if k % 2 else P['dt2']) for k in range(14)]; c.vline(16, 3, 8, Wd); c.rect(13, 3, 7, 3, P['wood4'])
def _greek(c): _boat(c); c.px(2, 8, R_); c.px(1, 7, R_); c.px(2, 6, R_); [c.px(x, 19, P['wa4']) for x in range(0, 20, 2)]; c.rect(15, 2, 3, 4, P['gold2'])
def _caravan(c): c.rect(4, 5, 12, 8, P['par4']); c.hline(4, 5, 12, W_); c.circle(7, 15, 2.8, Wd); c.circle(14, 15, 2.8, Wd); c.px(7, 15, P['fe2']); c.px(14, 15, P['fe2']); c.rect(15, 8, 4, 3, P['br3'])
def _towns(c): c.rect(2, 8, 16, 10, P['st4']); [c.rect(2 + k * 5, 6, 3, 3, P['st4']) for k in range(4)]; c.rect(8, 12, 4, 6, P['wood1']); c.rect(1, 3, 5, 6, P['st3']); c.rect(14, 3, 5, 6, P['st3']); c.hline(1, 3, 5, P['st5']); c.hline(14, 3, 5, P['st5'])
def _books(c): c.rect(3, 4, 14, 13, P['rd2']); c.rect(4, 5, 12, 11, P['par4']); c.vline(10, 5, 11, P['par2']); [c.hline(5, y, 4, P['wood2']) for y in (7, 9, 11)]; [c.hline(11, y, 4, P['wood2']) for y in (7, 9, 11)]; c.hline(3, 4, 14, P['rd4'])
def _chronicle(c): c.rect(3, 8, 11, 9, W_); c.hline(3, 8, 11, P['par3']); [c.hline(5, y, 7, P['wood2']) for y in (11, 13, 15)]; c.line(18, 1, 8, 12, P['fe5']); c.line(17, 1, 7, 12, P['par4']); c.px(7, 13, P['ink'])
def _gusli(c): c.rect(3, 6, 14, 3, Wd); c.ellipse(10, 13, 7.4, 5.6, Wd); c.ellipse(10, 13, 5.8, 4.2, P['wood4']); [c.vline(x, 7, 10, W_) for x in (6, 8, 10, 12, 14)]; c.circle(10, 15, 1.2, P['ink'])
def _feast(c): c.rect(8, 11, 4, 6, Y); c.hline(5, 18, 10, Y); [c.hline(4 + k // 2, 3 + k, 12 - k, Y) for k in range(8)]; c.hline(4, 3, 12, Yl); c.ellipse(10, 6, 4.4, 2, P['rd3']); c.px(8, 10, Yl)


FOCUS = {  # id: (title, category, drawer)
    'druzhina': ('Княжеская дружина', 'military', _helm), 'varangian_hire': ('Наём варягов', 'military', _axe), 'horse_archers': ('Конные лучники', 'military', _bow),
    'bogatyrs': ('Богатыри', 'military', _bogatyr), 'rampart_line': ('Земляные валы', 'military', _rampart), 'watchtowers': ('Сторожевые вышки', 'military', _tower),
    'siege_craft': ('Осадное дело', 'military', _ram), 'militia_levy': ('Ополчение', 'military', _fork), 'armory': ('Оружейные склады', 'military', _armory), 'cavalry_reform': ('Конница', 'military', _horse),
    'unite_tribes': ('Объединение племён', 'politics', _unite), 'vassals': ('Подчинение князей', 'politics', _vassal), 'veche': ('Вече', 'politics', _veche),
    'pravda': ('Закон (Правда)', 'politics', _pravda), 'tribute': ('Дань', 'politics', _tribute), 'succession': ('Наследование', 'politics', _succession),
    'marriage': ('Династические браки', 'politics', _marry), 'embassy': ('Посольство', 'politics', _embassy), 'mint': ('Монетный двор', 'politics', _mint),
    'throne': ('Княжий стол', 'politics', _throne), 'posadniks': ('Посадники', 'politics', _key), 'crown': ('Венец власти', 'politics', _crown),
    'pagan_pantheon': ('Пантеон', 'religion', _idol), 'baptism': ('Крещение', 'religion', _baptism), 'church_build': ('Строительство храмов', 'religion', _church),
    'monastery': ('Монастыри', 'religion', _monastery), 'tithe': ('Десятина', 'religion', _tithe), 'icons': ('Иконопись', 'religion', _icon),
    'clergy': ('Духовенство', 'religion', _clergy), 'toleration': ('Веротерпимость', 'religion', _scales),
    'river_trade': ('Речная торговля', 'economy', _boat), 'market': ('Торжища', 'economy', _market), 'furs': ('Меха', 'economy', _furs), 'honey_wax': ('Мёд и воск', 'economy', _honey),
    'grain': ('Зерно', 'economy', _grain), 'amber': ('Янтарь', 'economy', _amber), 'salt': ('Соль', 'economy', _salt), 'craft': ('Ремесло', 'economy', _craft),
    'roads': ('Дороги', 'economy', _road), 'greek_route': ('Путь из варяг в греки', 'economy', _greek), 'caravans': ('Караваны', 'economy', _caravan), 'fortress_towns': ('Города-крепости', 'economy', _towns),
    'books': ('Книжность', 'culture', _books), 'chronicle': ('Летопись', 'culture', _chronicle), 'gusli': ('Песни и гусли', 'culture', _gusli), 'feast': ('Княжьи пиры', 'culture', _feast),
}
CATEGORY_NAMES = {'military': 'военные', 'politics': 'политика', 'religion': 'религия', 'economy': 'экономика', 'culture': 'культура'}
CAT_COLOR = {'military': 'brown', 'politics': 'black', 'religion': 'white', 'economy': 'brown', 'culture': 'black'}


def focus_pictogram(fid):
    c = Canvas(20, 20); FOCUS[fid][2](c); c.outline(P['ink']); return c


def focus_icon(fid, state='normal'):
    """32x32 plaque (shape language of the game buttons) + pictogram. States: normal, available, done, locked."""
    cat = FOCUS[fid][1]
    col = CAT_COLOR[cat]
    st = {'normal': 'normal', 'available': 'hover', 'done': 'normal', 'locked': 'disabled'}[state]
    c = GB.render_plate(GB.mask_rrect(32, 32, 5), GB.COLORS[col], st)
    pic = focus_pictogram(fid)
    if state == 'locked':
        for y in range(20):
            for x in range(20):
                p = pic.a[y, x]
                if p[3]: g = int(.3 * p[0] + .59 * p[1] + .11 * p[2]); pic.a[y, x] = (g, g, g, 255)
    c.blit(pic, 6, 6)
    if state == 'available':
        for (x, y) in ((1, 1), (30, 1), (1, 30), (30, 30)): c.px(x, y, rgb('#ffd83a'))
    if state == 'done':
        b = Canvas(11, 11); b.circle(5.5, 5.5, 5.2, P['ink']); b.circle(5.5, 5.5, 4.2, P['gr2'])
        for (x, y) in ((2, 5), (3, 6), (4, 7), (5, 6), (6, 5), (7, 4), (8, 3)): b.px(x, y, P['white'])
        c.blit(b, 21, 21)
    if state == 'locked':
        b = Canvas(11, 11); b.circle(5.5, 5.5, 5.2, P['ink']); b.circle(5.5, 5.5, 4.2, rgb('#5a5a5a')); b.rect(3, 5, 5, 4, P['fe4']); b.hline(4, 3, 3, P['fe3']); b.vline(4, 3, 3, P['fe3']); b.vline(6, 3, 3, P['fe3'])
        c.blit(b, 21, 21)
    return c
