"""nine_slice() composer + a tiny 3x5 bitmap font (Latin, digits, basic punctuation)."""
from .core import *


def nine_slice(src, border, w, h, tile=True):
    """Compose a w x h widget from a nominal frame.
    border = (l, t, r, b). Edges/centre are tiled (tile=True) or stretched (False), corners copied."""
    l, t, r, b = border
    out = Canvas(w, h)
    sw, sh = src.w, src.h

    def part(x, y, pw, ph): return src.crop(x, y, pw, ph)

    def fill(piece, x, y, tw, th):
        if tw <= 0 or th <= 0: return
        for yy in range(0, th, piece.h):
            for xx in range(0, tw, piece.w):
                cw, ch = min(piece.w, tw - xx), min(piece.h, th - yy)
                out.blit(piece.crop(0, 0, cw, ch), x + xx, y + yy)

    def stretch(piece, x, y, tw, th):
        if tw <= 0 or th <= 0: return
        im = piece.to_image().resize((tw, th), Image.NEAREST)
        c = Canvas(tw, th); c.a = np.array(im); out.blit(c, x, y)
    f = fill if tile else stretch
    out.blit(part(0, 0, l, t), 0, 0)
    out.blit(part(sw - r, 0, r, t), w - r, 0)
    out.blit(part(0, sh - b, l, b), 0, h - b)
    out.blit(part(sw - r, sh - b, r, b), w - r, h - b)
    f(part(l, 0, sw - l - r, t), l, 0, w - l - r, t)
    f(part(l, sh - b, sw - l - r, b), l, h - b, w - l - r, b)
    f(part(0, t, l, sh - t - b), 0, t, l, h - t - b)
    f(part(sw - r, t, r, sh - t - b), w - r, t, r, h - t - b)
    f(part(l, t, sw - l - r, sh - t - b), l, t, w - l - r, h - t - b)
    return out


_G = {
    'A': '.#./#.#/###/#.#/#.#', 'B': '##./#.#/##./#.#/##.', 'C': '.##/#../#../#../.##', 'D': '##./#.#/#.#/#.#/##.',
    'E': '###/#../##./#../###', 'F': '###/#../##./#../#..', 'G': '.##/#../#.#/#.#/.##', 'H': '#.#/#.#/###/#.#/#.#',
    'I': '###/.#./.#./.#./###', 'J': '..#/..#/..#/#.#/.#.', 'K': '#.#/#.#/##./#.#/#.#', 'L': '#../#../#../#../###',
    'M': '#.#/###/###/#.#/#.#', 'N': '##./#.#/#.#/#.#/#.#', 'O': '.#./#.#/#.#/#.#/.#.', 'P': '##./#.#/##./#../#..',
    'Q': '.#./#.#/#.#/##./.##', 'R': '##./#.#/##./#.#/#.#', 'S': '.##/#../.#./..#/##.', 'T': '###/.#./.#./.#./.#.',
    'U': '#.#/#.#/#.#/#.#/###', 'V': '#.#/#.#/#.#/#.#/.#.', 'W': '#.#/#.#/###/###/#.#', 'X': '#.#/#.#/.#./#.#/#.#',
    'Y': '#.#/#.#/.#./.#./.#.', 'Z': '###/..#/.#./#../###',
    '0': '###/#.#/#.#/#.#/###', '1': '.#./##./.#./.#./###', '2': '##./..#/.#./#../###', '3': '##./..#/.#./..#/##.',
    '4': '#.#/#.#/###/..#/..#', '5': '###/#../##./..#/##.', '6': '.##/#../###/#.#/###', '7': '###/..#/.#./.#./.#.',
    '8': '###/#.#/###/#.#/###', '9': '###/#.#/###/..#/##.',
    ' ': '.../.../.../.../...', '.': '.../.../.../.../.#.', ',': '.../.../.../.#./#..', ':': '.../.#./.../.#./...',
    '-': '.../.../###/.../...', '+': '.../.#./###/.#./...', '/': '..#/..#/.#./#../#..', '!': '.#./.#./.#./.../.#.',
    '?': '##./..#/.#./.../.#.', '%': '#.#/..#/.#./#../#.#', '(': '.#./#../#../#../.#.', ')': '.#./..#/..#/..#/.#.',
    '>': '#../.#./..#/.#./#..', '<': '..#/.#./#../.#./..#', 'x': '.../#.#/.#./#.#/...', '*': '.../#.#/.#./#.#/...',
}


def text(s, col=None, shadow=None, scale=1):
    col = col or P['par5']
    s = s.upper() if False else s
    w = len(s) * 4 - 1
    c = Canvas(w + (1 if shadow else 0), 5 + (1 if shadow else 0))
    for i, ch in enumerate(s):
        g = _G.get(ch if ch in _G else ch.upper(), _G['?']).split('/')
        for y, row in enumerate(g):
            for x, v in enumerate(row):
                if v == '#':
                    if shadow: c.px(i * 4 + x + 1, y + 1, shadow)
        for y, row in enumerate(g):
            for x, v in enumerate(row):
                if v == '#': c.px(i * 4 + x, y, col)
    if scale != 1:
        im = c.to_image().resize((c.w * scale, c.h * scale), Image.NEAREST)
        c2 = Canvas(im.width, im.height); c2.a = np.array(im); return c2
    return c


def font_atlas():
    """Returns dict glyph -> Canvas (3x5)."""
    out = {}
    for ch, rows in _G.items():
        c = Canvas(3, 5)
        for y, row in enumerate(rows.split('/')):
            for x, v in enumerate(row):
                if v == '#': c.px(x, y, P['white'])
        out[ch] = c
    return out
