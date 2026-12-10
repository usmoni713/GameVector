"""48x48 bust portraits (front view) with a 56x56 ornate frame. Parametric: face, hair, beard, headgear, clothing."""
import math
from .core import *
from . import gamebtn as GB

S3 = [P['sk1'], P['sk2'], P['sk3'], P['sk4']]
TAN = [rgb('#7a4a2a'), rgb('#a8683a'), rgb('#c88a58'), rgb('#e0a878')]
OLIVE = [rgb('#7a5a34'), rgb('#a07a48'), rgb('#c09a64'), rgb('#dcba84')]
PALE = [rgb('#c09070'), rgb('#e0b090'), rgb('#f2cdb0'), rgb('#fbe3cf')]
H_BLOND = [rgb('#8a6424'), rgb('#b88a34'), rgb('#dcb050'), rgb('#f0cc70')]
H_BROWN = [rgb('#2a1a10'), rgb('#4a2e1a'), rgb('#6e4426'), rgb('#8a5a32')]
H_BLACK = [rgb('#0c0a0c'), rgb('#1a1618'), rgb('#2a2428'), rgb('#3a3238')]
H_GREY = [rgb('#6a6a6a'), rgb('#8e8e8e'), rgb('#b4b4b4'), rgb('#d8d8d8')]
H_RED = [rgb('#7a2a14'), rgb('#a04020'), rgb('#c85a2c'), rgb('#e07a40')]
H_WHITE = [rgb('#9a9a9a'), rgb('#c0c0c0'), rgb('#e0e0e0'), rgb('#f6f6f6')]


def _shade(ramp, x, y, cx, cy, rx, ry):
    dx, dy = (x + .5 - cx) / rx, (y + .5 - cy) / ry
    v = -(dx * -.62 + dy * -.78)
    return ramp[max(0, min(len(ramp) - 1, int((v * .5 + .5) * len(ramp))))]


def _ell(c, cx, cy, rx, ry, ramp):
    for y in range(int(cy - ry - 1), int(cy + ry + 2)):
        for x in range(int(cx - rx - 1), int(cx + rx + 2)):
            if ((x + .5 - cx) / rx) ** 2 + ((y + .5 - cy) / ry) ** 2 <= 1: c.px(x, y, _shade(ramp, x, y, cx, cy, rx, ry))


def bust(spec):
    """spec keys: skin, hair, hair_style, beard, beard_style, hat, cloth, trim, bg, extras, age"""
    c = Canvas(48, 48)
    skin = spec['skin']; hair = spec.get('hair', H_BROWN); cloth = spec['cloth']; trim = spec.get('trim', [P['gold1'], P['gold2'], P['gold3'], P['gold4']])
    hs = spec.get('hair_style', 'short'); bs = spec.get('beard_style', 'none'); beard = spec.get('beard', hair); hat = spec.get('hat')
    # long hair behind head / shoulders
    if hs in ('long', 'braids', 'veil'): _ell(c, 24, 25, 12.6, 14.4, hair)
    # clothing / shoulders
    _ell(c, 24, 50, 22, 17, cloth)
    if spec.get('collar') == 'fur':
        _ell(c, 24, 38, 15, 5.6, [rgb('#9a9a9a'), rgb('#c0c0c0'), rgb('#e4e4e4'), P['white']])
        for x in range(10, 38, 3): c.px(x, 36 + (x % 2), rgb('#7a7a7a'))
    elif spec.get('collar') == 'mail':
        _ell(c, 24, 38, 15, 5.8, [P['fe1'], P['fe2'], P['fe3'], P['fe4']])
        for x in range(10, 38, 2):
            for y in range(34, 43, 2): c.px(x + (y // 2) % 2, y, P['fe5'])
    elif spec.get('collar') == 'gold':
        _ell(c, 24, 38, 14, 5.0, trim)
        for x in range(11, 37, 4): c.px(x, 37, P['rd3']); c.px(x + 2, 39, P['bl3'])
    elif spec.get('collar') == 'white':
        _ell(c, 24, 38, 11, 4.0, [P['par3'], P['par4'], P['par5'], P['white']])
    c.rect(19, 31, 10, 7, skin[1]); c.hline(19, 31, 10, skin[0]); c.rect(19, 31, 4, 6, skin[2])
    if spec.get('fibula'): _ell(c, 33, 41, 3.0, 3.0, trim); c.px(32, 40, P['white'])
    if spec.get('stole'):
        for sx in (17, 29): c.rect(sx, 38, 3, 10, spec['stole'][2]); c.vline(sx, 38, 10, spec['stole'][3]); c.px(sx + 1, 44, trim[3])
    if spec.get('chain'): 
        for k in range(-6, 7): c.px(24 + k, 40 + abs(k) // 2, trim[3])
    if spec.get('cross_pendant'):
        c.rect(23, 41, 2, 5, trim[3]); c.rect(21, 43, 6, 2, trim[3])
    # ears + head
    for sx in (-1, 1): _ell(c, 24 + sx * 9.6, 24, 1.9, 2.8, skin)
    _ell(c, 24, 22.5, 9.2, 11.4, skin)
    # eyes
    for sx in (-1, 1):
        ex = 24 + sx * 4.4
        c.rect(int(ex - 2), 21, 4, 2, P['white']); c.rect(int(ex - 1 + (0)), 21, 2, 2, spec.get('eye', P['bl3'])); c.px(int(ex - 1), 21, P['ink']) if False else None
        c.px(int(ex), 22, P['ink']); c.hline(int(ex - 2), 20, 4, hair[1] if bs != 'none' or hs != 'bald' else skin[0]); c.hline(int(ex - 2), 19, 3, hair[0])
        c.px(int(ex - 2), 23, skin[0]); c.px(int(ex + 1), 23, skin[0])
    # nose + mouth
    c.vline(24, 22, 4, skin[1]); c.px(23, 26, skin[0]); c.px(25, 26, skin[0]); c.px(24, 21, skin[3]); c.vline(23, 23, 2, skin[3])
    if spec.get('age', 0) > 0:
        for (x, y) in ((17, 24), (31, 24), (20, 27), (28, 27)): c.px(x, y, skin[0])
        c.hline(19, 18, 10, skin[0])
    # beard / moustache
    if bs in ('full', 'long', 'short', 'forked'):
        ln = {'short': 4.4, 'full': 8.4, 'long': 14.0, 'forked': 12.0}[bs]
        for y in range(25, 25 + int(ln) + 8):
            for x in range(13, 36):
                dx, dy = (x + .5 - 24) / 9.6, (y + .5 - 25) / (ln + 5.0)
                if dx * dx + dy * dy <= 1.0 and y > 25 + (abs(x - 24) * .3):
                    if bs == 'forked' and y > 25 + ln * .55 and abs(x - 24) < (y - (25 + ln * .55)) * .5: continue
                    c.px(x, y, _shade(beard, x, y, 24, 28, 9.6, ln + 5))
        c.hline(22, 29, 5, skin[0]) if bs == 'short' else None
    if bs in ('moustache', 'full', 'long', 'forked', 'short'):
        c.hline(18, 27, 6, beard[1]); c.hline(25, 27, 6, beard[1]); c.hline(17, 28, 3, beard[2]); c.hline(28, 28, 3, beard[2]); c.hline(19, 26, 4, beard[1]); c.hline(26, 26, 4, beard[1])
        c.hline(21, 29, 6, rgb('#8a3a30')) if bs in ('moustache',) else c.hline(22, 29, 4, rgb('#7a3028'))
    if bs == 'none': c.hline(21, 29, 6, rgb('#a04a40')); c.hline(22, 30, 4, skin[1])
    # hair (top)
    if hs in ('short', 'long', 'braids', 'veil', 'fringe'):
        for y in range(9, 21):
            for x in range(13, 36):
                dx, dy = (x + .5 - 24) / 10.6, (y + .5 - 20.0) / 11.6
                if dx * dx + dy * dy <= 1.0 and (y < 15 + abs(x - 24) * .28 - (0 if hs != 'fringe' else -2)):
                    c.px(x, y, _shade(hair, x, y, 24, 17, 10.6, 9))
        for k in range(3): c.px(16 + k * 2, 16 + k, hair[0]); c.px(32 - k * 2, 16 + k, hair[0])
    if hs == 'braids':
        for sx in (-1, 1):
            for k in range(14): c.px(int(24 + sx * 12.4 + (k % 2) * sx), 28 + k, hair[1 + k % 2]); c.px(int(24 + sx * 12.4 + (k % 2) * sx + sx), 28 + k, hair[0])
            c.rect(int(24 + sx * 12.4) - (1 if sx < 0 else 0), 42, 3, 2, P['gold3'])
    if hs == 'tonsure':
        for y in range(13, 21):
            for x in range(14, 35):
                dx, dy = (x + .5 - 24) / 9.8, (y + .5 - 22) / 10.6
                if dx * dx + dy * dy <= 1.0 and abs(x - 24) > 5.8 - (y - 13) * .1: c.px(x, y, _shade(hair, x, y, 24, 17, 10, 9))
    # head-gear
    if hat == 'circlet':
        c.rect(14, 12, 20, 3, trim[2]); c.hline(14, 12, 20, trim[3]); c.hline(14, 14, 20, trim[1])
        for x, col in ((17, P['rd3']), (24, P['bl3']), (31, P['rd3'])): c.rect(x - 1, 11, 3, 4, P['ink']); c.rect(x, 11, 2, 3, col); c.px(x, 11, P['white'])
    elif hat == 'fur_cap':
        _ell(c, 24, 11, 12.4, 7.0, [rgb('#2a1c12'), rgb('#4a3422'), rgb('#6e5236'), rgb('#98764e')]); _ell(c, 24, 8, 8.4, 6.0, spec.get('cap_top', [rgb('#6a1a1a'), rgb('#902828'), rgb('#b53434'), rgb('#d24f4f')]))
        c.hline(13, 15, 22, rgb('#2a1c12'))
    elif hat == 'pointed':
        for y in range(1, 16):
            w = 5 + (y - 1) * .78
            for x in range(int(24 - w), int(24 + w) + 1): c.px(x, y, spec['cap'][3 if x < 22 else (1 if x > 27 else 2)])
        _ell(c, 24, 14, 12.4, 3.2, [rgb('#2a1c12'), rgb('#4a3422'), rgb('#6e5236'), rgb('#98764e')]); c.px(24, 0, spec['cap'][3])
    elif hat == 'turban':
        for k in range(4): _ell(c, 24, 13 - k * 2.2, 13.4 - k * 1.2, 4.4 - k * .3, [P['par2'], P['par3'], P['par4'], P['white']])
        c.rect(22, 11, 4, 4, trim[2]); c.px(23, 12, P['gr3']); c.px(24, 12, P['gr4'])
    elif hat == 'kippah':
        _ell(c, 24, 10, 11, 5.0, [rgb('#0a1030'), rgb('#101c4a'), rgb('#1a2c70'), rgb('#2a4098')]); c.hline(13, 13, 22, trim[1])
    elif hat == 'mitre':
        for y in range(-4, 14):
            w = 11 - max(0, (y + 4)) * .46 + (0 if y > 8 else 0)
            for x in range(int(24 - w), int(24 + w) + 1): c.px(x, y + 4, [P['par3'], P['par4'], P['white']][0 if x > 28 else (2 if x < 21 else 1)] if 0 <= y + 4 < 48 else P['ink'])
        c.hline(13, 14, 22, trim[2]); c.hline(13, 15, 22, trim[1]); c.rect(23, 3, 2, 8, trim[2]); c.rect(21, 5, 6, 2, trim[2])
    elif hat == 'kamilavka':
        c.rect(14, 0, 20, 14, rgb('#1a1a20')); c.rect(14, 0, 4, 14, rgb('#30303a')); c.rect(30, 0, 4, 14, rgb('#0c0c10')); c.hline(13, 13, 22, rgb('#101018')); c.hline(14, 1, 20, rgb('#3a3a46'))
        c.rect(12, 3, 24, 16, CLEAR) if False else None
        for x in range(10, 14): c.vline(x, 8, 22, rgb('#16161c'))
        for x in range(34, 38): c.vline(x, 8, 22, rgb('#16161c'))
    elif hat == 'crown_imperial':
        c.rect(13, 8, 22, 6, trim[2]); c.hline(13, 8, 22, trim[3]); c.hline(13, 13, 22, trim[1])
        for x in (13, 18, 24, 30, 35): c.rect(x - 1, 3, 3, 6, trim[2]); c.px(x, 2, P['white']); c.px(x, 3, trim[3])
        for x, col in ((16, P['rd3']), (24, P['bl3']), (32, P['rd3'])): c.rect(x - 1, 9, 3, 4, P['ink']); c.rect(x, 9, 2, 3, col); c.px(x, 9, P['white'])
        for sx in (-1, 1):
            for k in range(7): c.px(int(24 + sx * 12.6), 15 + k * 2, P['white']); c.px(int(24 + sx * 12.6), 16 + k * 2, trim[3])
    elif hat == 'tiara':
        c.rect(14, 9, 20, 4, trim[2]); c.hline(14, 9, 20, trim[3])
        for x in (16, 20, 24, 28, 32): c.px(x, 8, P['white']); c.px(x, 7, P['white']); c.px(x, 9, P['white'])
        for y in range(10, 40): c.px(11, y, rgb('#e8e0f0')); c.px(36, y, rgb('#e8e0f0'))
    elif hat == 'helm_gold':
        _ell(c, 24, 11, 12.6, 9.0, [trim[0], trim[1], trim[2], trim[3]]); c.rect(23, 11, 2, 14, trim[3]); c.hline(12, 17, 24, trim[0])
        for k in range(8): c.px(23 + k % 2, 0 + k, P['rd3']); c.px(24 + k % 2, 1 + k, P['rd2'])
        _ell(c, 24, 28, 12, 7, [P['fe1'], P['fe2'], P['fe3'], P['fe4']]) if False else None
    elif hat == 'helm_cone':
        for y in range(2, 18):
            w = 5 + (y - 2) * .62
            for x in range(int(24 - w), int(24 + w) + 1): c.px(x, y, [P['fe2'], P['fe3'], P['fe5']][0 if x > 26 else (2 if x < 22 else 1)])
        c.rect(23, 14, 2, 12, P['fe3']); c.hline(13, 17, 22, P['fe1']); c.px(20, 8, P['fe6'])
    elif hat == 'headband':
        c.hline(13, 14, 22, spec.get('band', P['rd3'])); c.hline(13, 15, 22, spec.get('band', P['rd3']))
    # extra scar / details
    if spec.get('scar'): c.line(28, 17, 31, 26, rgb('#a04a40'))
    # outline
    c.outline(P['ink'])
    return c


def portrait(spec, name=None):
    """56x56 framed portrait."""
    bg = spec.get('bg', [rgb('#2a2a40'), rgb('#3a3a58')])
    c = Canvas(56, 56)
    m = GB.mask_rrect(56, 56, 4)
    inner = Canvas(48, 48)
    for y in range(48):
        t = y / 47.0
        for x in range(48):
            d = math.hypot(x - 24, y - 20) / 34.0
            col = mix(bg[1], bg[0], min(1.0, d * 1.2 + t * .25))
            if (x + y) % 4 == 0 and d > .5: col = mix(col, bg[0], .3)
            inner.px(x, y, col)
    # frame
    for y in range(56):
        for x in range(56):
            if not m[y, x]: continue
            d = min(x, y, 55 - x, 55 - y)
            lit = (x + y) < 56
            if d == 0: col = P['ink']
            elif d == 1: col = P['gold4'] if lit else P['gold2']
            elif d == 2: col = P['gold3'] if lit else P['gold1']
            elif d == 3: col = P['wood1']
            else: col = None
            if col: c.px(x, y, col)
    c.blit(inner, 4, 4)
    c.blit(bust(spec), 4, 4)
    c.frame(3, 3, 50, 50, P['ink'])
    return c


# ------------------------------------------------------------------ cast
ROYAL = [rgb('#4a0e10'), rgb('#701a1c'), rgb('#a02a2c'), rgb('#c43c3c')]
BLUE = [rgb('#10264a'), rgb('#1a3c70'), rgb('#2a5aa0'), rgb('#4a80d0')]
PURPLE = [rgb('#2a1236'), rgb('#431f56'), rgb('#6a3a8a'), rgb('#8a5aae')]
GREEN = [rgb('#12301a'), rgb('#1d5a2a'), rgb('#2a8040'), rgb('#44a858')]
OCHRE = [rgb('#4a3410'), rgb('#6a4a1a'), rgb('#8a6428'), rgb('#b08838')]
BLACKR = [rgb('#0c0c10'), rgb('#1a1a22'), rgb('#2a2a36'), rgb('#3c3c4c')]
WHITER = [rgb('#8a8a90'), rgb('#b4b4ba'), rgb('#dcdce0'), rgb('#f4f4f8')]
BROWNR = [rgb('#1c110c'), rgb('#2a1a10'), rgb('#3a2416'), rgb('#4a2e1c')]
GOLD = [P['gold1'], P['gold2'], P['gold3'], P['gold4']]

CAST = {
    'vladimir':        dict(title='Владимир Святославич', skin=S3, hair=H_BROWN, hair_style='long', beard=H_BROWN, beard_style='full', hat='circlet', cloth=ROYAL, collar='fur', fibula=True, bg=[rgb('#3a1418'), rgb('#6a2428')], age=0),
    'yaroslav':        dict(title='Ярослав Мудрый', skin=PALE, hair=H_BLOND, hair_style='long', beard=H_BLOND, beard_style='short', hat=None, cloth=BLUE, collar='gold', fibula=False, bg=[rgb('#10264a'), rgb('#2a4a80')], eye=P['bl4']),
    'dobrynya':        dict(title='Добрыня Никитич', skin=S3, hair=H_RED, hair_style='short', beard=H_RED, beard_style='full', hat='helm_gold', cloth=[P['fe1'], P['fe2'], P['fe3'], P['fe4']], collar='mail', trim=GOLD, bg=[rgb('#3a1c10'), rgb('#6a3a20')], scar=True),
    'sveneld':         dict(title='Свенельд, воевода', skin=PALE, hair=H_GREY, hair_style='short', beard=H_GREY, beard_style='long', hat='fur_cap', cloth=BROWNR, collar='fur', bg=[rgb('#20242a'), rgb('#404a54')], age=1),
    'varangian_chief': dict(title='Конунг варягов', skin=PALE, hair=H_BLOND, hair_style='braids', beard=H_BLOND, beard_style='forked', hat='helm_cone', cloth=[P['fe1'], P['fe2'], P['fe3'], P['fe4']], collar='mail', bg=[rgb('#1a2230'), rgb('#3a4a60')], eye=P['bl4'], scar=True),
    'basil_ii':        dict(title='Василий II, василевс', skin=OLIVE, hair=H_BROWN, hair_style='short', beard=H_BROWN, beard_style='full', hat='crown_imperial', cloth=PURPLE, collar='gold', trim=GOLD, bg=[rgb('#2a1236'), rgb('#4a2a6a')]),
    'anna':            dict(title='Анна Порфирородная', skin=PALE, hair=H_BLACK, hair_style='veil', hat='tiara', cloth=PURPLE, collar='gold', trim=GOLD, chain=True, bg=[rgb('#3a1a4a'), rgb('#6a3a7a')]),
    'pecheneg_khan':   dict(title='Хан печенегов', skin=TAN, hair=H_BLACK, hair_style='braids', beard=H_BLACK, beard_style='moustache', hat='pointed', cap=OCHRE, cloth=OCHRE, collar='fur', scar=True, bg=[rgb('#3a2a10'), rgb('#6a5020')]),
    'bulgar_envoy':    dict(title='Посол булгар (ислам)', skin=OLIVE, hair=H_BLACK, hair_style='bald', beard=H_BLACK, beard_style='full', hat='turban', cloth=GREEN, collar='gold', trim=GOLD, bg=[rgb('#0e3a20'), rgb('#208040')]),
    'khazar_envoy':    dict(title='Посол хазар (иудаизм)', skin=OLIVE, hair=H_GREY, hair_style='bald', beard=H_GREY, beard_style='long', hat='kippah', cloth=BLUE, collar='white', trim=[rgb('#a8a8a8'), rgb('#c8c8c8'), rgb('#e8e8e8'), P['white']], age=1, bg=[rgb('#1a1a4a'), rgb('#3c3c98')]),
    'latin_envoy':     dict(title='Посол немцев (латинская вера)', skin=PALE, hair=H_BROWN, hair_style='bald', beard=H_BROWN, beard_style='none', hat='mitre', cloth=WHITER, collar='gold', trim=GOLD, stole=ROYAL, cross_pendant=True, bg=[rgb('#4a1018'), rgb('#98283a')]),
    'greek_envoy':     dict(title='Греческий философ (православие)', skin=OLIVE, hair=H_GREY, hair_style='bald', beard=H_GREY, beard_style='long', hat='kamilavka', cloth=BLACKR, collar='white', trim=GOLD, cross_pendant=True, age=1, bg=[rgb('#10204a'), rgb('#2a4c98')]),
}


def all_portraits():
    return {k: portrait(v) for k, v in CAST.items()}


def mini(p):
    """28x28 version for lists (nearest 56->28 loses detail, so crop+scale the 48px bust)."""
    im = p.to_image().resize((28, 28), Image.NEAREST); c = Canvas(28, 28); c.a = np.array(im); return c
