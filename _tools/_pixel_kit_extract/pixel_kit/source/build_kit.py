#!/usr/bin/env python3
"""Builds the whole pixel kit from code:  python3 build_kit.py [outdir]
Outputs PNG atlases (1x native pixels) + JSON frame data + preview images.
No source images are read - every pixel is generated here."""
import os, sys, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pk.core import *
from pk import terrain as TR, structures as ST, units as UN, props as PR, ui as UI, menu as MN, tools as TL, walls as WL, units_lod as LD

OUT = sys.argv[1] if len(sys.argv) > 1 else 'out'
os.makedirs(OUT, exist_ok=True)
INDEX = {}   # name -> description


def save_atlas(a, desc, extra=None):
    sheet, js = a.save(OUT)
    if extra: js['meta'].update(extra)
    with open(f"{OUT}/{a.name}.json", 'w') as f:
        json.dump(js, f, indent=1)
    INDEX[a.name] = desc
    print(f"  {a.name}.png  {sheet.w}x{sheet.h}  {len(js['frames'])} frames")
    return js


# ======================================================================= terrain
def build_terrain():
    a = Atlas('terrain', 256)
    for kind in TR.GROUND:
        for i in range(4 if kind in ('grass', 'dry_grass', 'forest_floor', 'dirt') else 3):
            a.add(f'ground/{kind}/{i}', TR.GROUND[kind](i), tile=True)
    for k in range(4):
        a.add(f'ground/water/{k}', TR.water(k), tile=True, anim='water', frame_index=k)
    for i in range(4):
        a.add(f'decal/flowers_white/{i}', TR.decal_flowers(i, P['white']))
        a.add(f'decal/flowers_yellow/{i}', TR.decal_flowers(i + 10, P['gold3']))
        a.add(f'decal/flowers_red/{i}', TR.decal_flowers(i + 20, P['rd3']))
        a.add(f'decal/tuft/{i}', TR.decal_tuft(i))
    for i in range(3):
        a.add(f'decal/pebbles/{i}', TR.decal_pebbles(i)); a.add(f'decal/cracks/{i}', TR.decal_cracks(i))
        a.add(f'decal/mud/{i}', TR.decal_blood_mud(i)); a.add(f'decal/scorch/{i}', TR.decal_scorch(i))
    for name in TR.AUTOTILES:
        frames = 4 if name == 'water_on_grass' else 1
        for f in range(frames):
            for i, t in enumerate(TR.build_autotile_set(name, f)):
                key = f'auto/{name}/{i}' + (f'/f{f}' if frames > 1 else '')
                a.add(key, t, autotile=name, index=i, mask=TR.BLOB_MASKS[i])
    return save_atlas(a, 'Seamless ground tiles, decals and 47-tile blob autotiles (16px).', extra={
        'tile': 16,
        'blob': {'bits': {'N': 1, 'NE': 2, 'E': 4, 'SE': 8, 'S': 16, 'SW': 32, 'W': 64, 'NW': 128},
                 'masks_by_index': TR.BLOB_MASKS, 'lookup_256_to_index': TR.BLOB_LOOKUP,
                 'note': 'mask bit = neighbour is the SAME terrain. frame key = auto/<set>/<index>[/f<anim>]'},
        'autotile_sets': {k: {'inner': v[0], 'outer': v[1]} for k, v in TR.AUTOTILES.items()},
        'water_anim': {'frames': 4, 'fps': 4}})


# ======================================================================= structures
def build_structures():
    a = Atlas('structures', 640)
    # ---- big modular walls: std (32px cell, 2 units abreast) and exp (48px sprite on the same 32px logic cell, 3 abreast)
    for lv in ('std', 'exp'):
        for mat in ('stone', 'wood'):
            for m in range(16):
                a.add(f'wall_{lv}_{mat}/{m}', WL.wall_cell(m, lv, mat, m), mask=m, level=lv, material=mat,
                      cell=32, offset=[-WL.OVER[lv], -WL.OVER[lv]], slots=WL.slots_for(m, lv),
                      lanes=2 if lv == 'std' else 3)
        for shape, fn in (('round', WL.tower_round), ('square', WL.tower_square)):
            cv, sl = fn(lv)
            a.add(f'tower_{lv}/{shape}', cv, level=lv, size=[cv.w, cv.h], capacity=len(sl), slots=sl,
                  note='centre the sprite on a wall corner/junction cell')
        for kind in ('wood', 'reinforced'):
            for op in (False, True):
                g = WL.gate(kind, op, lv, 'stone')
                a.add(f'gate_{lv}/{kind}_{"open" if op else "closed"}', g, level=lv, cells=[2, 1], opening=[14, 50])
    # ---- low light walls (16px tiles) kept for fences / outposts
    for nm, sty in (('wall_low_stone', ST.STONE), ('wall_low_wood', ST.WOOD)):
        for m in range(16):
            a.add(f'{nm}/{m}', ST.wall_tile(m, sty, m), mask=m)
    for m in range(16):
        a.add(f'palisade/{m}', ST.palisade_tile(m), mask=m)
    pbase = Canvas(32, 16)
    for k in range(2): pbase.blit(ST.palisade_tile(ST.CE | ST.CW), k * 16, 0)
    for op in (False, True):
        a.add(f'gate_palisade/{"open" if op else "closed"}', ST.gate('wood', op, pbase), size_tiles=[2, 1])
    for nm, ramp in ST.ROOFS.items():
        for k, cv in ST.roof_set(ramp).items():
            a.add(f'roof/{nm}/{k}', cv)
    a.add('roof/ridge', ST.roof_ridge()); a.add('roof/skylight', ST.skylight())
    a.add('door/wood', ST.door()); a.add('window/shutter', ST.window_shutter())
    return save_atlas(a, 'Walls std/exp (autotile mask N=1 E=2 S=4 W=8, with unit slots), towers (>=13 / >=20 archers), gates, low fences, roofs.', extra={
        'wall_mask_bits': {'N': 1, 'E': 2, 'S': 4, 'W': 8},
        'unit_footprint_px': WL.FOOT,
        'levels': {'std': {'cell': 32, 'walkway': 24, 'abreast': 2, 'sprite': 32, 'tower': 64},
                   'exp': {'cell': 32, 'walkway': 40, 'abreast': 3, 'sprite': 48, 'tower': 80}},
        'note': ('Logic grid is 32px. Upgrade std->exp = swap the sprite (exp frames carry a negative offset to stay centred on the cell). '
                 'Each frame has `slots`: standing points in sprite px. Tower sprites are centred on a corner cell. Vertical gates: rotate 90.')})


# ======================================================================= props / siege / fx
def build_props():
    a = Atlas('props', 384)
    for i in range(3): a.add(f'tree/oak/{i}', PR.tree(i + 1, 24))
    for i in range(2): a.add(f'tree/small/{i}', PR.tree(i + 10, 18))
    for i in range(2): a.add(f'tree/pine/{i}', PR.pine(i + 1))
    for i in range(3): a.add(f'bush/{i}', PR.bush(i + 1))
    for i in range(3): a.add(f'rock/{i}', PR.rock(i + 1, [16, 12, 20][i]))
    a.add('stump', PR.stump())
    for f in range(4): a.add(f'campfire/{f}', PR.campfire(f), anim='campfire', frame_index=f)
    for f in range(4): a.add(f'torch/{f}', PR.torch_prop(f), anim='torch', frame_index=f)
    a.add('barrel', PR.barrel()); a.add('crate', PR.crate()); a.add('haystack', PR.haystack())
    a.add('well', PR.well()); a.add('sign', PR.sign_post()); a.add('tent', PR.tent()); a.add('cart', PR.cart())
    for team in ('blue', 'red'):
        for f in range(4):
            a.add(f'banner/{team}/{f}', PR.banner_pole(f).recolor(UN.TEAMS[team]), anim=f'banner_{team}', frame_index=f)
    a.add('shadow/small', PR.shadow_blob(12, 6)); a.add('shadow/medium', PR.shadow_blob(20, 10)); a.add('shadow/large', PR.shadow_blob(36, 16))
    for r in (8, 10, 12):
        for f in range(2): a.add(f'select_ring/{r}/{f}', PR.select_ring(f, r))
    return save_atlas(a, 'World props: trees, rocks, objects, tents, banners, shadows, selection rings.')


def build_siege():
    a = Atlas('siege', 384)
    for team in ('blue', 'red'):
        a.add(f'siege_tower/{team}', PR.siege_tower().recolor(UN.TEAMS[team]))
    for f in range(2):
        a.add(f'ram/{f}', PR.ram(f), anim='ram', frame_index=f)
        a.add(f'catapult/{f}', PR.catapult(f), anim='catapult', frame_index=f)
        a.add(f'trebuchet/{f}', PR.trebuchet(f), anim='trebuchet', frame_index=f)
    a.add('ladder', PR.ladder())
    for k in ('arrow', 'bolt', 'fire_arrow', 'stone', 'boulder', 'fireball'):
        a.add(f'projectile/{k}', PR.proj(k), facing='east')
    for f in range(4):
        a.add(f'fx/hit/{f}', PR.fx_hit(f)); a.add(f'fx/dust/{f}', PR.fx_dust(f)); a.add(f'fx/smoke/{f}', PR.fx_smoke(f))
    for f in range(4): a.add(f'fx/flame/{f}', PR.fx_flame(f))
    for f in range(5): a.add(f'fx/explosion/{f}', PR.fx_explosion(f))
    return save_atlas(a, 'Siege machines (2 states each), projectiles (face EAST - rotate in engine), effects.')


# ======================================================================= units
def build_units():
    """One combined atlas (single texture -> single draw call / GPU instancing)."""
    names = list(UN.UNITS)
    cols = len(UN.FRAMES)
    W = cols * 48
    blocks = []; y = 0
    for name in names:
        size = UN.UNITS[name][1]
        blocks.append((name, size, y)); y += size * 8
    sheet = Canvas(W, y)
    frames = {}; units = {}
    for name, size, y0 in blocks:
        units[name] = {'cell': [size, size], 'origin': [0, y0], 'cols': cols, 'rows': 8}
        for ti, team in enumerate(['blue', 'red']):
            for di, d in enumerate(['s', 'w', 'n', 'e']):
                for fi, f in enumerate(UN.FRAMES):
                    cv = UN.unit_frame(name, f, team, d)
                    cell = Canvas(size, size); cell.blit(cv, (size - cv.w) // 2, (size - cv.h) // 2)
                    x, yy = fi * size, y0 + (ti * 4 + di) * size
                    sheet.blit(cell, x, yy)
                    frames[f'{name}/{team}/{d}/{f}'] = [x, yy, size, size]
    sheet.save(f'{OUT}/units_atlas.png')
    meta = {'image': 'units_atlas.png', 'size': [sheet.w, sheet.h], 'frames_order': UN.FRAMES, 'directions': ['s', 'w', 'n', 'e'],
            'teams': ['blue', 'red'], 'animations': {'idle': [0], 'walk': [1, 2, 3, 4], 'attack': [5, 6, 7], 'dead': [8]},
            'footprint_px': WL.FOOT,
            'layout': 'unit block at origin; column = frame; row = team*4 + direction (blue s,w,n,e then red s,w,n,e). `frames` gives exact [x,y,w,h].',
            'team_palette_swap': {k: {'#%02x%02x%02x' % s[:3]: '#%02x%02x%02x' % d[:3] for s, d in v.items()} for k, v in UN.TEAMS.items()},
            'units': units, 'frames': frames,
            'note': 'Drawn facing SOUTH, rotated for other directions. supply_cart* have no attack frames (attack* = idle).'}
    json.dump(meta, open(f'{OUT}/units_atlas.json', 'w'))
    INDEX['units_atlas'] = f'All unit sprites in ONE texture: {len(names)} units x 2 teams x 4 dirs x 9 frames'
    print(f"  units_atlas.png  {sheet.w}x{sheet.h}  {len(frames)} frames")
    # ---- LOD1 minis + LOD2 dots
    cols = len(LD.MFRAMES); names_l = list(UN.UNITS); y = 0; blocks = []
    for name in names_l:
        cs = LD.cell_of(name); blocks.append((name, cs, y)); y += cs * 8
    dot_h = 8
    lod = Canvas(cols * 32, y + dot_h * 2 + 4)
    lf = {}
    for name, cs, y0 in blocks:
        for ti, team in enumerate(['blue', 'red']):
            for di, d in enumerate(['s', 'w', 'n', 'e']):
                for fi, f in enumerate(LD.MFRAMES):
                    cv = LD.mini_frame(name, f, team, d)
                    cell = Canvas(cs, cs); cell.blit(cv, (cs - cv.w) // 2, (cs - cv.h) // 2)
                    x, yy = fi * cs, y0 + (ti * 4 + di) * cs
                    lod.blit(cell, x, yy); lf[f'{name}/{team}/{d}/{f}'] = [x, yy, cs, cs]
    dots = {}
    for ti, team in enumerate(['blue', 'red']):
        x = 0
        for cls in LD.DOT_CLASSES:
            dcv = LD.dot(cls, team); lod.blit(dcv, x, y + 2 + ti * dot_h); dots[f'dot/{cls}/{team}'] = [x, y + 2 + ti * dot_h, dcv.w, dcv.h]; x += 8
    lod.save(f'{OUT}/units_lod.png')
    json.dump({'image': 'units_lod.png', 'frames_order': LD.MFRAMES, 'directions': ['s', 'w', 'n', 'e'], 'teams': ['blue', 'red'],
               'cells': {n: [c, c] for n, c, _ in blocks}, 'frames': lf, 'dots': dots,
               'zoom_hint': 'zoom>=1.0 full sprites (units_atlas), 0.5..1.0 minis, <0.5 dots',
               'note': 'LOD1 minis: 4 frames (idle, walk0, walk1, attack). LOD2 dots: 3-6 px team markers.'},
              open(f'{OUT}/units_lod.json', 'w'))
    INDEX['units_lod'] = 'LOD sprites for mass battles: minis (LOD1) + dot markers (LOD2)'
    print(f"  units_lod.png  {lod.w}x{lod.h}  {len(lf)} frames + dots")
    return meta


# ======================================================================= UI
def build_ui():
    a = Atlas('ui', 512)

    def add9(key, cv, slice_, center='tile', **kw):
        a.add(key, cv, slice=list(slice_), center=center, **kw)

    for st in UI.BTN_STYLES:
        for s in UI.STATES:
            add9(f'button/{st}/{s}', UI.button(st, s), (6, 6, 6, 6))
    for s in UI.STATES:
        add9(f'button_small/wood/{s}', UI.button('wood', s, big=False), (4, 4, 4, 4))
        add9(f'button_small/stone/{s}', UI.button('stone', s, big=False), (4, 4, 4, 4))
    for st in ('wood', 'red', 'green', 'stone'):
        for s in UI.STATES:
            a.add(f'button_round/{st}/{s}', UI.round_button(st, s))
    for st in ('wood', 'stone', 'red', 'green'):
        for s in UI.STATES:
            add9(f'button_icon/{st}/{s}', UI.icon_button(st, s), (6, 6, 6, 6))
    # tabs (top + left side variants)
    for s in UI.TAB_STATES:
        t = UI.tab(s)
        add9(f'tab_top/{s}', t, (8, 5, 8, 4))
        add9(f'tab_left/{s}', t.rot(1), (5, 8, 4, 8))
        add9(f'tab_right/{s}', t.rot(3), (4, 8, 5, 8))
        add9(f'tab_bottom/{s}', t.rot(2), (8, 4, 8, 5))
    add9('tab_rail', UI.tab_rail(), (0, 0, 0, 0))
    # panels
    add9('panel/parchment', UI.panel_parchment(), (10, 10, 10, 10))
    add9('panel/wood', UI.panel_wood(28, 28), (8, 8, 8, 8))
    add9('panel/stone', UI.panel_stone(28, 28), (8, 8, 8, 8))
    add9('panel/dark', UI.panel_dark(), (4, 4, 4, 4), center='stretch')
    add9('panel/tooltip', UI.tooltip(), (3, 3, 3, 3))
    add9('panel/inset', UI.inset(), (3, 3, 3, 3))
    add9('panel/minimap_frame', UI.minimap_frame(), (8, 8, 8, 8))
    a.add('ribbon/red_left', UI.ribbon('left', 'red')); a.add('ribbon/red_mid', UI.ribbon('mid', 'red'), tile_x=True)
    a.add('ribbon/red_right', UI.ribbon('right', 'red'))
    a.add('ribbon/blue_left', UI.ribbon('left', 'blue')); a.add('ribbon/blue_mid', UI.ribbon('mid', 'blue'), tile_x=True)
    a.add('ribbon/blue_right', UI.ribbon('right', 'blue'))
    a.add('divider/line', UI.divider_h(), tile_x=True); a.add('divider/ornament', UI.divider_center())
    # controls
    for on in (0, 1):
        for s in ('normal', 'hover', 'disabled'):
            a.add(f'checkbox/{"on" if on else "off"}/{s}', UI.checkbox(on, s))
            a.add(f'radio/{"on" if on else "off"}/{s}', UI.radio(on, s))
    a.add('toggle/off', UI.toggle(False)); a.add('toggle/on', UI.toggle(True))
    add9('slider/track', UI.slider_track(), (3, 0, 3, 0))
    for col in ('gold', 'green', 'red', 'blue'):
        a.add(f'slider/fill_{col}', UI.slider_fill(16, 8, col), tile_x=True)
    for s in ('normal', 'hover', 'pressed'):
        a.add(f'slider/handle/{s}', UI.slider_handle(s))
    add9('bar/frame', UI.bar_frame(), (3, 3, 3, 3), center='stretch')
    for col in UI.BAR_COLORS:
        a.add(f'bar/fill_{col}', UI.bar_fill(col), tile_x=True)
    a.add('hp/frame', UI.hp_bar_frame())
    for col in ('green', 'yellow', 'red'):
        a.add(f'hp/fill_{col}', UI.hp_fill(col))
    add9('scroll/track_v', UI.scroll_track(), (0, 3, 0, 3)); add9('scroll/track_h', UI.scroll_track().rot(1), (3, 0, 3, 0))
    for s in ('normal', 'hover', 'pressed'):
        add9(f'scroll/thumb_v/{s}', UI.scroll_thumb(s), (0, 3, 0, 3)); add9(f'scroll/thumb_h/{s}', UI.scroll_thumb(s).rot(1), (3, 0, 3, 0))
        for d in ('up', 'down', 'left', 'right'):
            a.add(f'scroll/arrow_{d}/{s}', UI.arrow_btn(d, s))
    for s in ('normal', 'focus', 'disabled'):
        add9(f'textbox/{s}', UI.textbox(s), (4, 4, 4, 4))
    for s in ('normal', 'hover', 'pressed'):
        a.add(f'dropdown/arrow_btn/{s}', UI.dropdown_arrow(s))
    for s in ('normal', 'hover', 'selected'):
        add9(f'list_item/{s}', UI.list_item(s), (2, 2, 2, 2), center='stretch')
    for s in ('normal', 'hover', 'selected', 'disabled'):
        add9(f'card_slot/{s}', UI.card_slot(s), (4, 4, 4, 4))
    a.add('badge/red', UI.badge(10, 'red')); a.add('badge/blue', UI.badge(10, 'blue')); a.add('badge/green', UI.badge(10, 'green'))
    a.add('keycap', UI.keycap())
    return save_atlas(a, 'UI widgets. Frames with "slice" are 9-slice (l,t,r,b border px; center = tile|stretch).', extra={
        'nine_slice_note': 'slice=[left,top,right,bottom]; center "tile" repeats the middle piece (grain stays crisp), "stretch" scales it.',
        'states': {'button': UI.STATES, 'tab': UI.TAB_STATES}})


def build_icons():
    a = Atlas('icons', 256)
    for k, v in UI.icons().items():
        a.add(f'icon/{k}', v)
    for k, (cv, hot) in UI.cursors().items():
        a.add(k, cv, hotspot=list(hot))
    # unit portrait icons: idle frame cropped from the sprites
    for name, (fn, size) in UN.UNITS.items():
        cv = UN.unit_frame(name, 'idle', 'blue', 's')
        a.add(f'portrait/{name}', cv.crop((cv.w - 24) // 2 if cv.w >= 24 else 0, 0, min(cv.w, 24), min(cv.h, 24)) if cv.w >= 24 else cv)
    return save_atlas(a, 'Icons (16px), cursors (with hotspots) and small unit portraits.')


def build_font():
    a = Atlas('font_3x5', 128)
    for ch, cv in TL.font_atlas().items():
        a.add(f'glyph/{ord(ch)}', cv, char=ch)
    return save_atlas(a, 'Tiny 3x5 bitmap font (Latin, digits, punctuation) - demo/debug text only.')


# ======================================================================= menu scene
SCENE_W, SCENE_H = 384, 216


def build_menu():
    a = Atlas('menu_parts', 512)
    a.add('sky_tile', MN.sky_tile(16, SCENE_H), tile_x=True, parallax=0.0)
    a.add('stars', MN.stars(SCENE_W, 120), parallax=0.02)
    for f in range(4): a.add(f'twinkle/{f}', MN.stars_twinkle(f))
    a.add('moon', MN.moon())
    a.add('cloud/0', MN.cloud(86, 14, 3), parallax=0.05); a.add('cloud/1', MN.cloud(56, 10, 8), parallax=0.08); a.add('cloud/2', MN.cloud(110, 12, 5), parallax=0.06)
    a.add('hills/far', MN.hills(SCENE_W, 90, 5, 34, 26, rgb('#3a3566'), rgb('#5a5288')), tile_x=True, parallax=0.15)
    a.add('hills/mid', MN.hills(SCENE_W, 80, 7, 30, 20, rgb('#2c2a58'), rgb('#443f78')), tile_x=True, parallax=0.3)
    a.add('hills/near', MN.hills(SCENE_W, 60, 11, 22, 14, rgb('#1f1e44'), rgb('#33316a')), tile_x=True, parallax=0.5)
    a.add('castle', MN.castle())
    for i, h in enumerate((26, 34, 22, 30)): a.add(f'pine/{i}', MN.pine_sil(h, i))
    for f in range(4): a.add(f'torch/{f}', MN.torch_menu(f), anim='menu_torch', frame_index=f)
    for f in range(4): a.add(f'ember/{f}', MN.ember(f))
    a.add('ground', MN.ground_strip(SCENE_W, 40), tile_x=True, parallax=1.0)
    a.add('title_plate', MN.title_plate(64, 32), slice=[12, 12, 12, 12], center='tile')
    layout = [  # back to front; y = top of the layer in the 384x216 scene
        {'part': 'sky_tile', 'x': 0, 'y': 0, 'repeat_x': True},
        {'part': 'stars', 'x': 0, 'y': 0}, {'part': 'moon', 'x': 150, 'y': 10}, {'part': 'cloud/0', 'x': 100, 'y': 40},
        {'part': 'cloud/1', 'x': 20, 'y': 100}, {'part': 'cloud/2', 'x': 180, 'y': 58},
        {'part': 'hills/far', 'x': 0, 'y': 118, 'repeat_x': True}, {'part': 'hills/mid', 'x': 0, 'y': 136, 'repeat_x': True},
        {'part': 'castle', 'x': 148, 'y': 72}, {'part': 'hills/near', 'x': 0, 'y': 154, 'repeat_x': True},
        {'part': 'pine/0', 'x': 18, 'y': 128}, {'part': 'pine/1', 'x': 40, 'y': 118}, {'part': 'pine/2', 'x': 62, 'y': 132},
        {'part': 'pine/3', 'x': 126, 'y': 126}, {'part': 'pine/0', 'x': 134, 'y': 136},
        {'part': 'torch/0', 'x': 112, 'y': 128, 'anim': 'menu_torch'}, {'part': 'ground', 'x': 0, 'y': 176, 'repeat_x': True}]
    js = save_atlas(a, 'Main menu background split into parallax layers + animated torch (384x216 scene).',
                    extra={'scene': {'w': SCENE_W, 'h': SCENE_H, 'layers': layout}})
    return js


def build_menu_hd():
    W, H = 640, 360
    a = Atlas('menu_parts_hd', 700)
    for key, cv, meta in MN.build_hd_layers(W, H):
        a.add(key, cv, **meta)
    from pk import ui as _ui
    a.add('title_plate', _ui.panel_wood(28, 28), slice=[8, 8, 8, 8], center='tile')
    layout = [
        {'part': 'sky_tile', 'x': 0, 'y': 0, 'repeat_x': True}, {'part': 'stars', 'x': 0, 'y': 0},
        {'part': 'moon', 'x': 236, 'y': 14}, {'part': 'cloud/0', 'x': 190, 'y': 70}, {'part': 'cloud/1', 'x': 30, 'y': 160},
        {'part': 'cloud/2', 'x': 330, 'y': 112},
        {'part': 'hills/far', 'x': 0, 'y': 196, 'repeat_x': True}, {'part': 'hills/mid', 'x': 0, 'y': 226, 'repeat_x': True},
        {'part': 'castle', 'x': 236, 'y': 128}, {'part': 'hills/near', 'x': 0, 'y': 262, 'repeat_x': True},
        {'part': 'pine/0', 'x': 16, 'y': 238}, {'part': 'pine/1', 'x': 52, 'y': 222}, {'part': 'pine/2', 'x': 92, 'y': 246},
        {'part': 'pine/3', 'x': 196, 'y': 232}, {'part': 'pine/0', 'x': 214, 'y': 250}, {'part': 'pine/2', 'x': 396, 'y': 244},
        {'part': 'torch/0', 'x': 176, 'y': 240, 'anim': 'menu_torch'}, {'part': 'ground', 'x': 0, 'y': 306, 'repeat_x': True}]
    return save_atlas(a, 'Main menu background, HD density (640x360 scene, show at x2): parallax layers + torch.',
                      extra={'scene': {'w': W, 'h': H, 'layers': layout}})


if __name__ == '__main__':
    print('Building kit ->', OUT)
    build_terrain(); build_structures(); build_props(); build_siege(); build_units()
    build_ui(); build_icons(); build_font(); build_menu(); build_menu_hd()
    json.dump(INDEX, open(f'{OUT}/index.json', 'w'), indent=1, ensure_ascii=False)
    print('done')
