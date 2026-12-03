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


def build_menu_layers_v2():
    """More layers for the menu scene: new atlas menu_layers_hd + ordered scene file + one PNG per layer."""
    from pk import menu_layers as ML
    from pk.tools import text as ttxt
    base = np.array(Image.open(f'{OUT}/menu_parts_hd.png').convert('RGBA')); bj = json.load(open(f'{OUT}/menu_parts_hd.json'))
    bfr = bj['frames']; sc = bj['meta']['scene']

    def basepart(k):
        f = bfr[k]['frame']; return base[f['y']:f['y'] + f['h'], f['x']:f['x'] + f['w']].copy()
    NEWP = {'mountains_far': ML.mountains_far(), 'moon_rays': ML.moon_rays(), 'horizon_glow': ML.horizon_glow(),
            'fg_ground': ML.fg_ground(), 'fg_branch/left': ML._branch(5), 'vignette': ML.vignette(),
            'ui_shade_left': ML.ui_shade_left(), 'ornament/corner': ML.orn_corner(), 'ornament/divider': ML.orn_divider(),
            'ornament/ribbon': ML.orn_ribbon(), 'panel_shadow': ML.panel_shadow(), 'grain': ML.grain()}
    NEWP['fg_branch/right'] = NEWP['fg_branch/left'].flip_h()
    NEWP['ui_shade_right'] = NEWP['ui_shade_left'].flip_h()
    for k in ('far', 'mid', 'near'): NEWP[f'fog/{k}'] = ML.fog(k)
    from pk import castle_v2 as CV
    NEWP['castle_v2'] = CV.build()
    for f in range(4): NEWP[f'castle_flag/{f}'] = CV.flag(f)
    castle = NEWP['castle_v2'].a
    for f in range(4):
        NEWP[f'bird/{f}'] = ML.bird(f); NEWP[f'torch_glow/{f}'] = ML.torch_glow(f); NEWP[f'ember/{f}'] = ML.ember(f)
        NEWP[f'firefly/{f}'] = ML.firefly(f); NEWP[f'twinkle/{f}'] = ML.twinkle(f)
    for f in range(3): NEWP[f'castle_glow/{f}'] = ML.castle_glow(castle, f)
    gfull = Canvas(ML.W, ML.H)
    for y in range(0, ML.H, 64):
        for x in range(0, ML.W, 64): gfull.blit(NEWP['grain'], x, y)
    NEWP['grain_full'] = gfull
    ANIM = {'castle_flag': 4, 'bird': 4, 'torch_glow': 4, 'castle_glow': 3, 'ember': 4, 'firefly': 4, 'twinkle': 4, 'torch': 4}

    def getter(name, t):
        if name in ANIM: name = f'{name}/{t % ANIM[name]}'
        return NEWP[name].a if name in NEWP else basepart(name)
    L = []

    def lay(name, part, x=0, y=0, **kw): L.append(dict(name=name, part=part, x=x, y=y, **kw))
    lay('sky', 'sky_tile', repeat_x=True, parallax=0)
    lay('stars', 'stars', parallax=.01)
    lay('twinkle', 'twinkle', instances=[(x - 3, y - 3, i) for i, (x, y) in enumerate(ML.TWINKLES)], anim='twinkle', parallax=.01)
    lay('moon', 'moon', 236, 14, parallax=.02)
    lay('moon_rays', 'moon_rays', blend='add', parallax=.02, opacity=1.0)
    for i, c_ in enumerate(sc['layers']):
        if c_['part'].startswith('cloud'): lay(f'cloud_{i}', c_['part'], c_['x'], c_['y'], parallax=.06)
    lay('mountains_far', 'mountains_far', 0, 118, repeat_x=True, parallax=.04)
    lay('horizon_glow', 'horizon_glow', 0, 190, blend='add', parallax=0)
    lay('hills_far', 'hills/far', 0, 196, repeat_x=True, parallax=.08)
    lay('fog_far', 'fog/far', 0, 208, repeat_x=True, parallax=.10)
    lay('birds', 'bird', instances=ML.BIRD_FLOCK, anim='bird', parallax=.05)
    lay('hills_mid', 'hills/mid', 0, 226, repeat_x=True, parallax=.15)
    lay('fog_mid', 'fog/mid', 0, 238, repeat_x=True, parallax=.20)
    lay('castle', 'castle_v2', 211, 102, parallax=.20)
    lay('castle_glow', 'castle_glow', 211, 102, blend='add', anim='castle_glow', parallax=.20)
    lay('castle_flags', 'castle_flag', instances=[(211 + fx + 1, 102 + fy - 2, i) for i, (fx, fy) in enumerate(CV.FLAGS)], anim='castle_flag', parallax=.20)
    lay('hills_near', 'hills/near', 0, 262, repeat_x=True, parallax=.25)
    lay('fog_near', 'fog/near', 0, 266, repeat_x=True, parallax=.30)
    for i, c_ in enumerate([c for c in sc['layers'] if c['part'].startswith('pine')]): lay(f'pine_{i}', c_['part'], c_['x'], c_['y'], parallax=.30)
    lay('torch', 'torch', 176, 240, anim='menu_torch', parallax=.30)
    lay('torch_glow', 'torch_glow', 191 - 48, 250 - 48, blend='add', anim='torch_glow', parallax=.30)
    lay('embers', 'ember', instances=[(188, 232, 0), (194, 222, 1), (186, 212, 2), (197, 204, 3), (190, 194, 1), (183, 184, 2), (199, 176, 0)], anim='ember', parallax=.30)
    lay('ground', 'ground', 0, 306, repeat_x=True, parallax=.40)
    lay('fireflies', 'firefly', instances=[(int(30 + 580 * ML.hsh(i, 1, 3)), int(252 + 80 * ML.hsh(i, 2, 3)), i) for i in range(12)], anim='firefly', parallax=.50)
    lay('fg_ground', 'fg_ground', 0, 314, repeat_x=True, parallax=.60)
    lay('fg_branch_left', 'fg_branch/left', 0, 0, parallax=.80)
    lay('fg_branch_right', 'fg_branch/right', 470, 0, parallax=.80)
    lay('ui_shade_left', 'ui_shade_left', 0, 0, parallax=0, hidden=True)
    lay('ui_shade_right', 'ui_shade_right', 390, 0, parallax=0)
    lay('vignette', 'vignette', 0, 0, parallax=0)
    lay('grain', 'grain_full', 0, 0, parallax=0, opacity=1.0)
    # --- atlas of the new parts
    a = Atlas('menu_layers_hd', 1024)
    for k, cv in NEWP.items():
        if k == 'grain_full': continue
        meta = {}
        if k == 'panel_shadow': meta = dict(slice=[10, 10, 10, 10], center='stretch')
        a.add(k, cv, **meta)
    sheet, js = a.save(OUT)
    # --- scene file
    newset = set(NEWP)
    scene = {'size': [ML.W, ML.H], 'order': 'back to front', 'blend': {'alpha': 'normal', 'add': 'additive (screen-like): RGB is the light colour, A the intensity'},
             'parallax': 'fraction of camera scroll (0 = fixed to screen, 1 = moves with camera)',
             'atlases': {'menu_parts_hd': 'existing parts', 'menu_layers_hd': 'new parts (this file)'},
             'fps': {'twinkle': 4, 'bird': 8, 'torch_glow': 8, 'castle_glow': 3, 'castle_flag': 6, 'ember': 8, 'firefly': 4, 'menu_torch': 8},
             'emitters': {'ember': {'origin': [191, 250], 'rate': 6, 'rise_px': [40, 110], 'drift_px': 12, 'life_s': [1.2, 2.6], 'frames': 'ember/0-3'},
                          'firefly': {'area': [0, 250, 640, 90], 'count': 14, 'speed_px_s': [4, 12], 'life_s': [4, 9], 'frames': 'firefly/0-3'}},
             'layers': []}
    for sp in L:
        d = {k: v for k, v in sp.items() if k != 'instances'}
        base_part = sp['part']
        d['atlas'] = 'menu_layers_hd' if (base_part in newset or f'{base_part}/0' in newset or base_part == 'grain_full') else 'menu_parts_hd'
        if sp.get('instances'): d['instances'] = [{'x': i[0], 'y': i[1], 'frame_offset': i[2]} for i in sp['instances']]
        if base_part == 'grain_full': d['part'] = 'grain'; d['tile'] = [64, 64]
        scene['layers'].append(d)
    json.dump(scene, open(f'{OUT}/menu_scene_v2.json', 'w'), indent=1)
    # --- one PNG per layer (640x360, transparent)
    ld = os.path.join(KIT, 'menu_layers'); os.makedirs(ld, exist_ok=True)
    for f in os.listdir(ld): os.remove(os.path.join(ld, f))
    thumbs = []
    for i, sp in enumerate(L):
        arr = ML.render_layer(sp, getter, t=1)
        save_png(arr, f'{ld}/{i + 1:02d}_{sp["name"]}{"_ADD" if sp.get("blend") == "add" else ""}.png')
        thumbs.append((sp['name'], sp.get('blend'), arr))
    # --- composite preview: scene + UI
    comp = ML.composite(L, getter, t=1, only=[s_['name'] for s_ in L if s_['name'] not in ('vignette', 'grain')])
    cv = Canvas(ML.W, ML.H); cv.a = comp
    gl = AS.font_glyphs(12, 'gold'); gs = AS.font_glyphs(12, 'light')
    ui = np.array(Image.open(f'{OUT}/ui.png').convert('RGBA')); uj = json.load(open(f'{OUT}/ui.json'))['frames']

    def nine(key, w, h):
        f = uj[key]; r = f['frame']; sl = f['slice'][0]; src = Canvas(r['w'], r['h']); src.a = ui[r['y']:r['y'] + r['h'], r['x']:r['x'] + r['w']].copy()
        out = Canvas(w, h); iw, ih = src.w - 2 * sl, src.h - 2 * sl
        for y in range(h):
            for x in range(w):
                sx = x if x < sl else (src.w - (w - x) if x >= w - sl else sl + (x - sl) % iw)
                sy = y if y < sl else (src.h - (h - y) if y >= h - sl else sl + (y - sl) % ih)
                out.px(x, y, tuple(int(v) for v in src.a[sy, sx]))
        return out
    PX, PY, PW, PH = 412, 36, 214, 300
    sh = NEWP['panel_shadow']
    shadow = Canvas(PW + 14, PH + 14)
    for yy in range(PH + 14):
        for xx in range(PW + 14):
            sx = xx if xx < 10 else (sh.w - (PW + 14 - xx) if xx >= PW + 14 - 10 else 10 + (xx - 10) % (sh.w - 20))
            sy = yy if yy < 10 else (sh.h - (PH + 14 - yy) if yy >= PH + 14 - 10 else 10 + (yy - 10) % (sh.h - 20))
            shadow.px(xx, yy, tuple(int(v) for v in sh.a[sy, sx]))
    cv.blit(shadow, PX - 6, PY + 2)
    cv.blit(nine('panel/wood', PW, PH), PX, PY)
    rb = NEWP['ornament/ribbon']; cv.blit(rb, PX + (PW - rb.w) // 2, PY + 10)
    t1 = 'ЖЕЛЕЗНЫЕ ВРАТА'; w_ = AS.text_width(t1, gl); AS.draw_text(cv, PX + (PW - w_) // 2, PY + 17, t1, gl)
    t2 = 'ОСАДА СЕВЕРА'; w_ = AS.text_width(t2, gs); AS.draw_text(cv, PX + (PW - w_) // 2, PY + 50, t2, gs)
    cv.blit(NEWP['ornament/divider'], PX + (PW - 96) // 2, PY + 68)
    for i, (label, st) in enumerate([('ИГРАТЬ', 'green'), ('КАМПАНИЯ', 'wood'), ('НАСТРОЙКИ', 'wood'), ('ВЫХОД', 'red')]):
        x, y = PX + 16, PY + 90 + i * 48
        cv.blit(nine(f'button/{st}/{"hover" if i == 1 else "normal"}', PW - 32, 34), x, y)
        w_ = AS.text_width(label, gs); AS.draw_text(cv, x + (PW - 32 - w_) // 2, y + 11, label, gs)
    for (cx, cy, fx, fy) in ((PX + 3, PY + 3, 0, 0), (PX + PW - 19, PY + 3, 1, 0), (PX + 3, PY + PH - 19, 0, 1), (PX + PW - 19, PY + PH - 19, 1, 1)):
        c_ = NEWP['ornament/corner']; c_ = c_.flip_h() if fx else c_; c_ = c_.flip_v() if fy else c_
        cv.blit(c_, cx, cy)
    final = ML.composite([s_ for s_ in L if s_['name'] in ('vignette', 'grain')], getter, t=1)
    out = cv.a.copy(); ML.over(out, final, 0, 0)
    save_png(np.array(Image.fromarray(out).resize((ML.W * 2, ML.H * 2), Image.NEAREST)), os.path.join(KIT, 'previews', 'v2_menu_scene.png'))
    # --- contact sheet of all layers
    cols, tw, th = 4, 320, 180
    rows = (len(thumbs) + cols - 1) // cols
    sheet_img = Image.new('RGBA', (cols * tw, rows * (th + 14)), (30, 24, 36, 255))
    for i, (nm, bl, arr) in enumerate(thumbs):
        bg = Image.new('RGBA', (ML.W, ML.H), (0, 0, 0, 255) if bl == 'add' else (60, 52, 74, 255))
        for yy in range(0, ML.H, 16):
            for xx in range(0, ML.W, 16):
                if ((xx + yy) // 16) % 2 == 0 and bl != 'add': bg.paste((72, 64, 88, 255), (xx, yy, xx + 16, yy + 16))
        im = Image.fromarray(arr); bg.alpha_composite(im) if bl != 'add' else bg.paste(Image.fromarray(np.clip(arr[..., :3].astype(float) * arr[..., 3:4] / 255 * 2.2, 0, 255).astype(np.uint8)), (0, 0))
        sheet_img.paste(bg.resize((tw, th), Image.NEAREST), ((i % cols) * tw, (i // cols) * (th + 14) + 14))
        lbl = ttxt(f'{i + 1:02d} {nm}' + (' (add)' if bl == 'add' else ''), P['par5'], P['ink'])
        sheet_img.alpha_composite(Image.fromarray(lbl.a), ((i % cols) * tw + 3, (i // cols) * (th + 14) + 3))
    sheet_img.save(os.path.join(KIT, 'previews', 'v2_menu_layers_sheet.png'))
    INDEX['menu_layers_hd'] = 'v2 menu: extra scene layers (far mountains, moon rays, horizon glow, 3 fog bands, birds, torch/window glow, embers, fireflies, twinkles, foreground, branches, vignette, grain) + ornaments; order/parallax/blend in menu_scene_v2.json; per-layer PNGs in menu_layers/'
    print(f'  menu_layers_hd.png {sheet.w}x{sheet.h} {len(js["frames"])} parts; {len(L)} layers -> menu_layers/')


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
    build_ui_v2(); build_fx_v2(); build_font_v2(); build_menu_layers_v2()
    normals_for(f'{OUT}/ui.png', f'{OUT}/ui.json', f'{OUT}/ui_n.png')
    normals_for(f'{KIT}/game_buttons/game_buttons.png', f'{KIT}/game_buttons/game_buttons.json', f'{KIT}/game_buttons/game_buttons_n.png')
    export_256()
    json.dump(INDEX, open(f'{OUT}/index.json', 'w'), indent=1, ensure_ascii=False)
    print('done')
