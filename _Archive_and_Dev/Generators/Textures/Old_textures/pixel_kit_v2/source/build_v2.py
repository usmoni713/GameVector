#!/usr/bin/env python3
"""Builds the v2 texture upgrade on top of the kit:   python3 build_v2.py
Regenerates units / ui / buttons / pause atlases with the upgraded renderers and writes the new atlases.
Needs: Python 3, numpy, Pillow, scipy."""
import os, sys, json
HERE = os.path.dirname(os.path.abspath(__file__))
KIT = os.path.dirname(HERE)
OUT = os.path.join(KIT, 'atlases')
sys.argv = [sys.argv[0], OUT]
sys.path.insert(0, HERE)
import build_kit as BK
from pk.core import *
from pk import units as UN, gamebtn as GB, ui as UI
UN_ORIG_FRAME = UN.unit_frame
from pk import upgrade as UP, assets_v2 as AS
UP.install_patches()

INDEX = json.load(open(f'{OUT}/index.json'))


def save_png(arr, path):
    Image.fromarray(arr, 'RGBA').save(path)


def sheet_arr(path):
    return np.array(Image.open(path).convert('RGBA'))


# ============================================================ units (v2: raster post-process of the shipped atlas)
ART = os.path.join(KIT, 'source_art')       # untouched shipped art = input; outputs go to atlases/ and units/


def build_units_v2():
    from pk import units_post as UPo
    js = json.load(open(f'{ART}/units_atlas.json'))
    arr = np.array(Image.open(f'{ART}/units_atlas.png').convert('RGBA'))
    frames = {k: tuple(v) for k, v in js['frames'].items()}
    seed = lambda k: sum(ord(ch) for ch in k.split('/')[0]) * 7
    out = UPo.process_sheet(arr, frames, seed)
    save_png(out, f'{OUT}/units_atlas.png')
    save_png(UP.normal_sheet(out, list(frames.values())), f'{OUT}/units_atlas_n.png')
    js['normal_map'] = 'units_atlas_n.png'
    js['normal_map_note'] = 'OpenGL tangent space (Y+ up) - Unity/Godot default. Same layout as the colour atlas. Light from the upper left looks best.'
    js['v2'] = 'chain-mail weave + rivets on larger metal areas, fabric noise/twill, dirt stains, sun fade, rust, scratches, mud at the feet, upper-left rim light. Palette is preserved (colours snapped to existing atlas colours).'
    json.dump(js, open(f'{OUT}/units_atlas.json', 'w'))
    print(f'  units_atlas.png {out.shape[1]}x{out.shape[0]} polished + _n normal map')
    # faction recolours of the blue team (green, yellow, purple, black)
    teams = list(UPo.FACTION_HUE)
    H = 0; blocks = {}
    for n, u in js['units'].items():
        blocks[n] = H; H += u['cell'][1] * 4 * len(teams)
    W = out.shape[1]; fa = np.zeros((H, W, 4), np.uint8); ff = {}; units = {}
    for n, u in js['units'].items():
        cs = u['cell'][0]; units[n] = {'cell': u['cell'], 'origin': [0, blocks[n]], 'cols': u['cols'], 'rows': 4 * len(teams)}
        for ti, t in enumerate(teams):
            for di, d in enumerate(js['directions']):
                for fi, f in enumerate(js['frames_order']):
                    x, y, w, h = frames[f'{n}/blue/{d}/{f}']
                    nx, ny = fi * cs, blocks[n] + (ti * 4 + di) * cs
                    fa[ny:ny + h, nx:nx + w] = UPo.faction_cell(out[y:y + h, x:x + w], t)
                    ff[f'{n}/{t}/{d}/{f}'] = [nx, ny, w, h]
    save_png(fa, f'{OUT}/units_factions_atlas.png')
    save_png(UP.normal_sheet(fa, list(ff.values())), f'{OUT}/units_factions_atlas_n.png')
    meta = {k: js[k] for k in ('frames_order', 'directions', 'animations', 'footprint_px') if k in js}
    meta.update({'image': 'units_factions_atlas.png', 'normal_map': 'units_factions_atlas_n.png', 'size': [W, H], 'teams': teams,
                 'layout': 'same as units_atlas, rows = team*4 + direction (s,w,n,e); teams = green, yellow, purple, black',
                 'units': units, 'frames': ff})
    json.dump(meta, open(f'{OUT}/units_factions_atlas.json', 'w'))
    print(f'  units_factions_atlas.png {W}x{H} {len(ff)} frames (+ _n)')
    # the per-unit sheets in units/ get the same polish
    for f in sorted(os.listdir(f'{ART}/units')):
        if f.endswith('.png'):
            nm = f[:-4]; uj = json.load(open(f'{ART}/units/{nm}.json')); a2 = np.array(Image.open(f'{ART}/units/{f}').convert('RGBA'))
            cw, ch = uj['cell']; fr = {f'{nm}/{r}/{c}': (c * cw, r * ch, cw, ch) for r in range(uj['rows']) for c in range(uj['cols'])}
            save_png(UPo.process_sheet(a2, fr, lambda k: sum(ord(c_) for c_ in nm) * 7), os.path.join(KIT, 'units', f))
    INDEX['units_atlas'] = 'units (v2 polish: mail/rivets, fabric noise, weathering, rim light) + units_atlas_n.png normal map; 25 frames per unit (idle0-3, walk0-7, attack0-5, hurt0-1, dead0-4)'
    INDEX['units_factions_atlas'] = 'same units for 4 more factions (green, yellow, purple, black) + _n normal map'


def restore_untouched(png, js_path, orig_png, orig_js, keep_prefixes):
    """Keep shipped pixels for every frame except the ones the v2 renderers changed."""
    new = np.array(Image.open(png).convert('RGBA')); old = np.array(Image.open(orig_png).convert('RGBA'))
    nj = json.load(open(js_path))['frames']; oj = json.load(open(orig_js))['frames']
    for k, v in nj.items():
        if k.startswith(keep_prefixes) or k not in oj: continue
        f, g = v['frame'], oj[k]['frame']
        new[f['y']:f['y'] + f['h'], f['x']:f['x'] + f['w']] = old[g['y']:g['y'] + g['h'], g['x']:g['x'] + g['w']]
    save_png(new, png)


# ============================================================ new UI atlas
def build_ui_v2():
    a = AS.Atlas if False else Atlas('ui_v2', 640)
    # ---- resource icons (HUD 16 px, menu 32 px)
    for nm, fn in AS.RES.items():
        a.add(f'res/{nm}/16', fn(16)); a.add(f'res/{nm}/32', fn(32))
    # ---- bars: frame, animated segmented fills, assembled examples, low-hp pulse
    a.add('bar/frame', AS.bar_frame_v2(48, 11), slice=[3, 3, 3, 3], center='stretch', note='health/mana/xp bar background; fill goes inside with 3px inset')
    for kind in AS.BAR:
        for f in range(6):
            a.add(f'bar/fill/{kind}/{f}', AS.bar_fill_tile(kind, f), tile_x=True, anim=f'bar_{kind}', frame_index=f,
                  note='24px tile = 4 segments x 6px; shine sweeps across, loops over 6 frames (~10 fps)')
    for kind in ('hp', 'mana', 'xp', 'stamina'):
        for n in (0, 2, 4, 6, 8):
            a.add(f'bar/example/{kind}/{n}', AS.bar_full(kind, n / 8))
    for k in range(4):
        a.add(f'bar/lowhp_pulse/{k}', AS.lowhp_overlay(48, 11, k), anim='lowhp', frame_index=k, note='red alarm overlay for hp < 25%')
    for n in range(9):
        a.add(f'xp_bar/{n}', AS.bar_full('xp', n / 8, w=54, h=9), note='segmented XP bar, n/8 filled')
    for f in range(4):
        a.add(f'xp_bar/full/{f}', AS.bar_full('xp', 1.0, w=54, h=9, f=f * 2 % 6), anim='xp_full', frame_index=f)
    # ---- tooltips
    a.add('tooltip/parchment', AS.tooltip_v2(26, 22), slice=[5, 5, 5, 5], center='tile')
    a.add('tooltip/dark', AS.tooltip_v2(26, 22, dark=True), slice=[5, 5, 5, 5], center='tile')
    for d in 'udlr':
        a.add(f'tooltip/tail_{d}/parchment', AS.tooltip_tail(d)); a.add(f'tooltip/tail_{d}/dark', AS.tooltip_tail(d, dark=True))
    # ---- ranks / level up
    for n in range(1, 6): a.add(f'rank/{n}', AS.rank_icon(n))
    a.add('icon/level_up', AS.levelup_icon(12))
    # ---- faction emblems and banners
    for t, F in UP.FACTIONS.items():
        a.add(f'faction/{t}/emblem', AS.emblem(F['emblem'], F['trim'], 12)); a.add(f'faction/{t}/banner', AS.banner(t))
    # ---- pulsing active icons
    icons = UI.icons()
    for nm in ('play', 'pause', 'settings', 'help', 'trade', 'map', 'castle', 'food', 'arrows', 'warehouse', 'flag', 'gold'):
        if nm in icons:
            for f, fr in enumerate(AS.pulse_frames(icons[nm])): a.add(f'pulse/icon_{nm}/{f}', fr, anim=f'pulse_{nm}', frame_index=f, pad=3)
    for nm, fn in AS.RES.items():
        for f, fr in enumerate(AS.pulse_frames(fn(16))): a.add(f'pulse/{nm}/16/{f}', fr, anim=f'pulse_{nm}16', frame_index=f, pad=3)
        for f, fr in enumerate(AS.pulse_frames(fn(32), pad=4)): a.add(f'pulse/{nm}/32/{f}', fr, anim=f'pulse_{nm}32', frame_index=f, pad=4)
    for f, fr in enumerate(AS.pulse_frames(AS.hint_icon(12), pad=3)): a.add(f'pulse/hint/{f}', fr, anim='pulse_hint', frame_index=f, pad=3)
    # ---- outer glow variants for hover / pressed
    n = 0
    for shape in GB.SHAPES:
        for col in GB.COLORS:
            a.add(f'glow/{shape}/{col}/hover', UP.glow_variant(GB.blank(shape, col, 'hover'), P['gold3'], 3), pad=3,
                  note='gentle outer glow; draw centred over the normal button (pad px bigger each side)')
            a.add(f'glow/{shape}/{col}/pressed', UP.glow_variant(GB.blank(shape, col, 'pressed'), P['gold2'], 2, alphas=(120, 56)), pad=2)
            for cmd in GB.CMDS:
                a.add(f'glow/cmd/{cmd}/{shape}/{col}/hover', UP.glow_variant(GB.command_button(cmd, shape, col, 'hover'), P['gold3'], 3), pad=3)
    for st in UI.BTN_STYLES:
        a.add(f'glow/button/{st}/hover', UP.glow_variant(UI.button(st, 'hover'), P['gold3'], 3), pad=3, slice=[9, 9, 9, 9])
        a.add(f'glow/button/{st}/pressed', UP.glow_variant(UI.button(st, 'pressed'), P['gold2'], 2, alphas=(120, 56)), pad=2, slice=[8, 8, 8, 8])
    sheet, js = a.save(OUT)
    nrm = UP.normal_sheet(sheet.a, [(f['frame']['x'], f['frame']['y'], f['frame']['w'], f['frame']['h']) for f in js['frames'].values()])
    save_png(nrm, f'{OUT}/ui_v2_n.png')
    js['meta']['normal_map'] = 'ui_v2_n.png'
    json.dump(js, open(f'{OUT}/ui_v2.json', 'w'), indent=1)
    INDEX['ui_v2'] = 'v2 UI: resource icons (gold/crystal/mana), animated segmented hp/mana/xp bars, tooltips, rank + level-up icons, faction emblems/banners, pulsing icons, hover/pressed glow'
    print(f'  ui_v2.png {sheet.w}x{sheet.h} {len(js["frames"])} frames')


def build_fx_v2():
    a = Atlas('units_fx', 512)
    for kind in AS.AURA:
        for S in (40, 56):
            for f in range(6):
                a.add(f'aura/{kind}/{S}/{f}', AS.aura(kind, S, f), anim=f'aura_{kind}_{S}', frame_index=f,
                      note='top-down ground aura; 40 px for infantry, 56 px for cavalry/carts; draw UNDER the unit, additive blend looks best (~10 fps)')
    for f in range(6): a.add(f'levelup/burst/{f}', AS.levelup_burst(f), anim='levelup', frame_index=f, note='play once, centred on the unit')
    save = a.save(OUT)
    INDEX['units_fx'] = 'v2: magic auras (heal, buff, curse, frost, fire; 6 frames; 40/56 px) + level-up burst'
    print(f'  units_fx.png {save[0].w}x{save[0].h} {len(save[1]["frames"])} frames')


def build_font_v2():
    a = Atlas('font_medieval', 768)
    meta = {}
    for size, tag in ((12, 'sm'), (18, 'lg')):
        for style in ('gold', 'light', 'ink'):
            gl = AS.font_glyphs(size, style)
            for ch, (cv, adv, asc) in gl.items():
                a.add(f'{tag}_{style}/{ord(ch)}', cv, char=ch, advance=adv, ascent=asc, size=size, style=style)
    sheet, js = a.save(OUT)
    js['meta']['note'] = 'Medieval serif pixel font (Latin + Cyrillic), rendered from Liberation Serif Bold (SIL OFL). Sets: sm (12px HUD), lg (18px titles) x gold (gradient+outline+shadow), light (parchment+outline), ink (dark text for parchment). Draw glyph frame at (cursor-1, y-1); advance in px.'
    json.dump(js, open(f'{OUT}/font_medieval.json', 'w'), indent=1, ensure_ascii=False)
    INDEX['font_medieval'] = 'v2 medieval pixel font, Latin + Cyrillic, 3 styles x 2 sizes'
    print(f'  font_medieval.png {sheet.w}x{sheet.h} {len(js["frames"])} glyphs')


def normals_for(png, js_path, out_png):
    arr = sheet_arr(png); js = json.load(open(js_path))
    rects = [(f['frame']['x'], f['frame']['y'], f['frame']['w'], f['frame']['h']) for f in js['frames'].values()]
    save_png(UP.normal_sheet(arr, rects), out_png)
    js['meta']['normal_map'] = os.path.basename(out_png)
    json.dump(js, open(js_path, 'w'), indent=1)


def export_256():
    d = os.path.join(KIT, 'export_256'); os.makedirs(d, exist_ok=True)
    gl = AS.font_glyphs(12, 'gold')

    def put(name, cv, scale=None):
        s = scale or max(1, 256 // max(cv.w, cv.h))
        big = Image.fromarray(cv.a, 'RGBA').resize((cv.w * s, cv.h * s), Image.NEAREST)
        out = Image.new('RGBA', (256, 256), (0, 0, 0, 0)); out.paste(big, ((256 - big.width) // 2, (256 - big.height) // 2))
        out.save(f'{d}/{name}.png')
    for nm, fn in AS.RES.items(): put(nm, fn(32))
    put('pause_icon', UI.icons()['pause'])
    put('health_bar_bg', AS.bar_frame_v2(48, 11))
    put('health_bar_full', AS.bar_full('hp', 1.0))
    put('mana_bar_full', AS.bar_full('mana', 1.0))
    for st in ('normal', 'hover', 'pressed'):
        for col in ('brown',):
            plate = GB.render_plate(GB.mask_rrect(56, 20, 4), GB.COLORS[col], st)
            w = AS.text_width('Start Game', gl)
            AS.draw_text(plate, (56 - w) // 2 + 1, 6 + (1 if st == 'pressed' else 0), 'Start Game', gl)
            put(f'start_game_{st}', plate if st == 'normal' else UP.glow_variant(plate, P['gold3'] if st == 'hover' else P['gold2'], 3 if st == 'hover' else 2,
                                                                                  alphas=(150, 86, 38) if st == 'hover' else (120, 56)))
    print('  export_256/ ->', len(os.listdir(d)), 'files')


if __name__ == '__main__':
    print('v2 upgrade ->', OUT)
    build_units_v2()
    BK.build_ui(); BK.build_menu_hd(); BK.build_game_buttons(); BK.build_pause_trade()
    restore_untouched(f'{KIT}/pause_trade/pause_trade.png', f'{KIT}/pause_trade/pause_trade.json', f'{ART}/pause_trade.png', f'{ART}/pause_trade.json', ('pause/button/', 'panel/', 'ribbon/'))
    build_ui_v2(); build_fx_v2(); build_font_v2()
    normals_for(f'{OUT}/ui.png', f'{OUT}/ui.json', f'{OUT}/ui_n.png')
    normals_for(f'{KIT}/game_buttons/game_buttons.png', f'{KIT}/game_buttons/game_buttons.json', f'{KIT}/game_buttons/game_buttons_n.png')
    export_256()
    json.dump(INDEX, open(f'{OUT}/index.json', 'w'), indent=1, ensure_ascii=False)
    print('done')
