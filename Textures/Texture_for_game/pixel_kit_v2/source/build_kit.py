#!/usr/bin/env python3
"""Builds the whole pixel kit from code:  python3 build_kit.py [outdir]
Outputs PNG atlases (1x native pixels) + JSON frame data + preview images.
No source images are read - every pixel is generated here."""
import os, sys, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pk.core import *
from pk import terrain as TR, structures as ST, units as UN, props as PR, ui as UI, menu as MN, tools as TL, walls as WL, units_lod as LD, buildings as BD, gamebtn as GB, civilians as CV, worldmap as WM

OUT = sys.argv[1] if len(sys.argv) > 1 else 'out'
os.makedirs(OUT, exist_ok=True)
ROOT = os.path.dirname(os.path.abspath(OUT))
DIRS = {k: os.path.join(ROOT, k) for k in ('civilians', 'game_buttons', 'pause_trade')}
for _d in DIRS.values(): os.makedirs(_d, exist_ok=True)
INDEX = {}   # name -> description


def save_atlas(a, desc, extra=None, outdir=None):
    outdir = outdir or OUT
    sheet, js = a.save(outdir)
    if extra: js['meta'].update(extra)
    with open(f"{outdir}/{a.name}.json", 'w') as f:
        json.dump(js, f, indent=1)
    INDEX[a.name] = desc
    print(f"  {a.name}.png  {sheet.w}x{sheet.h}  {len(js['frames'])} frames")
    return js


# ======================================================================= terrain
def build_terrain():
    a = Atlas('terrain', 384)
    for kind in TR.GROUND:
        for i in range(4 if kind in ('grass', 'dry_grass', 'forest_floor', 'dirt', 'cobble', 'paving') else 3):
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
        a.add(f'decal/puddle/{i}', TR.decal_puddle(i)); a.add(f'decal/moss/{i}', TR.decal_moss(i))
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


# ======================================================================= city: buildings, warehouses, goods
def build_city():
    a = Atlas('buildings', 1024)
    for mat in BD.MATS:
        for i, t in enumerate(BD.roof_set(mat)):
            a.add(f'roof_auto/{mat}/{i}', t, mask=TR.BLOB_MASKS[i], material=mat)
    for key, cv, meta in BD.all_buildings():
        a.add(key, cv, **meta)
    for kind in BD.WAREHOUSES:
        for st, nm in enumerate(('empty', 'half', 'full')):
            cv, meta = BD.warehouse(kind, st)
            meta['stock_state'] = nm; meta.pop('capacity', None)
            a.add(f'warehouse/{kind}/{nm}', cv, **meta)
    save_atlas(a, 'Roof autotiles (6 materials, blob-47), houses of many shapes, chapel, round houses, 4 warehouses x 3 stock states.', extra={
        'tile': 16, 'facade_px': BD.FH, 'shadow_margin_px': BD.SH,
        'blob': {'note': 'same bit layout/lookup as terrain.json: meta.blob.lookup_256_to_index. Frame key roof_auto/<material>/<index>.'},
        'note': 'Buildings are drawn facing SOUTH. Sprite = roof tiles (footprint*16) + facade strip + 4px shadow. `footprint` lists occupied tiles, `entrance` is the door point in sprite px. Warehouses add a 2-tile loading yard with `stock_slots`.'})
    b = Atlas('city_props', 512)
    for k, fn in BD.GOODS.items():
        b.add(f'goods/{k}', fn())
    for f in range(2): b.add(f'street/lamp/{f}', BD.street_lamp(f), anim='lamp', frame_index=f)
    b.add('street/bench', BD.bench())
    for col in ('red', 'blue', 'green', 'yellow'): b.add(f'street/stall/{col}', BD.market_stall(col))
    for f in range(4): b.add(f'street/fountain/{f}', BD.fountain(f), anim='fountain', frame_index=f)
    b.add('street/flower_box', BD.flower_box())
    for f in range(4): b.add(f'fx/chimney_smoke/{f}', BD.chimney_smoke(f), anim='smoke', frame_index=f)
    for k in ('tavern', 'smith', 'bakery'): b.add(f'sign/{k}', BD.hanging_sign(k))
    for k in ('food', 'equipment', 'arrows', 'swords'): b.add(f'emblem/{k}', BD._emblem(k))
    save_atlas(b, 'Warehouse goods (sacks, crates, racks, shields...), street furniture, fountain, stalls, smoke.')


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


# ======================================================================= game buttons (separate folder)
def build_game_buttons():
    d = DIRS['game_buttons']
    a = Atlas('game_buttons', 1024)
    for shape in GB.SHAPES:
        for col in GB.COLORS:
            for st in GB.STATES:
                if shape == 'rect':
                    a.add(f'blank/rect/{col}/{st}', GB.rect_9slice(col, st), slice=[8, 8, 8, 8], center='stretch', note='9-slice, any width/height')
                    a.add(f'blank/rect_fixed/{col}/{st}', GB.blank('rect', col, st))
                else:
                    a.add(f'blank/{shape}/{col}/{st}', GB.blank(shape, col, st))
    for cmd in GB.CMDS:
        for mode in ('light', 'dark'):
            a.add(f'icon/{cmd}/{mode}', GB.icon(cmd, GB.ICON_PAL[mode]), note='light on black/brown, dark on white')
        for shape in GB.SHAPES:
            for col in GB.COLORS:
                for st in GB.STATES:
                    a.add(f'cmd/{cmd}/{shape}/{col}/{st}', GB.command_button(cmd, shape, col, st), command=cmd, shape=shape, color=col, state=st)
    save_atlas(a, 'Game buttons: shapes x colours x states + command buttons', outdir=d, extra={
        'shapes': {k: list(v) for k, v in GB.SHAPES.items()}, 'colors': list(GB.COLORS), 'states': GB.STATES,
        'commands': {k: GB.CMD_NAMES[k] for k in GB.CMDS},
        'note': 'blank/<shape>/<color>/<state> = empty button to assemble menus. cmd/<command>/<shape>/<color>/<state> = ready command buttons: attack (sword), defend (shield), gather (to a heap), scatter. All have a gold rim.'})


# ======================================================================= civilians (separate folder)
def build_civilians():
    d = DIRS['civilians']
    cols = len(CV.CFRAMES); names = CV.TYPES; cs = 24
    sheet = Canvas(cols * cs, len(names) * 16 * cs)
    frames = {}
    for ti, t in enumerate(names):
        for vi, v in enumerate('abcd'):
            for di, dr in enumerate(['s', 'w', 'n', 'e']):
                for fi, f in enumerate(CV.CFRAMES):
                    cv = CV.civ_frame(t, f, v, dr)
                    cell = Canvas(cs, cs); cell.blit(cv, (cs - cv.w) // 2, (cs - cv.h) // 2)
                    x, y = fi * cs, (ti * 16 + vi * 4 + di) * cs
                    sheet.blit(cell, x, y); frames[f'{t}/{v}/{dr}/{f}'] = [x, y, cs, cs]
    sheet.save(f'{d}/civilians_atlas.png')
    json.dump({'image': 'civilians_atlas.png', 'cell': [cs, cs], 'types': {k: CV.TYPE_NAMES[k] for k in names}, 'variants': list('abcd'),
               'directions': ['s', 'w', 'n', 'e'], 'frames_order': CV.CFRAMES,
               'animations': {'idle': [0], 'walk': [1, 2, 3, 4], 'work': [5, 6, 7], 'dead': [8]},
               'layout': 'rows = type*16 + variant*4 + direction (s,w,n,e); columns = frames; `frames` has exact [x,y,w,h]',
               'variant_palettes': {k: {'#%02x%02x%02x' % s[:3]: '#%02x%02x%02x' % t[:3] for s, t in v.items()} for k, v in CV.VARIANTS.items()},
               'work': {'farmer': 'hoeing', 'peasant_man': 'carrying a sack', 'peasant_woman': 'carrying a basket', 'child': 'playing with a ball',
                        'merchant': 'counting coins', 'blacksmith': 'hammering', 'builder': 'hammering a plank', 'priest': 'blessing'},
               'footprint_px': 12, 'frames': frames}, open(f'{d}/civilians_atlas.json', 'w'))
    print(f"  civilians/civilians_atlas.png  {sheet.w}x{sheet.h}  {len(frames)} frames")
    mc = 16; mcols = len(CV.MFRAMES)
    lod = Canvas(mcols * mc, len(names) * 16 * mc); lf = {}
    for ti, t in enumerate(names):
        for vi, v in enumerate('abcd'):
            for di, dr in enumerate(['s', 'w', 'n', 'e']):
                for fi, f in enumerate(CV.MFRAMES):
                    cv = CV.mini_civ(t, f, v, dr)
                    x, y = fi * mc, (ti * 16 + vi * 4 + di) * mc
                    lod.blit(cv, x, y); lf[f'{t}/{v}/{dr}/{f}'] = [x, y, mc, mc]
    lod.save(f'{d}/civilians_lod.png')
    json.dump({'image': 'civilians_lod.png', 'cell': [mc, mc], 'frames_order': CV.MFRAMES, 'frames': lf,
               'note': 'LOD1 minis for crowds (idle, walk0, walk1, work). Use the team-less dot markers from units_lod for LOD2.'}, open(f'{d}/civilians_lod.json', 'w'))
    print(f"  civilians/civilians_lod.png  {lod.w}x{lod.h}")


# ======================================================================= pause menu + trade routes / world map (separate folder)
def build_pause_trade():
    d = DIRS['pause_trade']
    a = Atlas('pause_trade', 1024)
    # --- pause
    for f in range(2):
        a.add(f'pause/focus_frame/{f}', WM.focus_frame(f), slice=[8, 8, 8, 8], center='tile', anim='focus', frame_index=f,
              note='yellow marching-ants frame; 9-slice it around the castle')
    a.add('pause/dim_dither', WM.dim_dither(), tile=True, note='retro dithered dim; or use dim_flat')
    a.add('pause/dim_flat', WM.dim_flat(150), tile=True)
    a.add('pause/panel', WM.pause_panel(), slice=[8, 8, 8, 8], center='stretch')
    for col in GB.COLORS:
        for st in GB.STATES:
            a.add(f'pause/button/{col}/{st}', GB.rect_9slice(col, st), slice=[8, 8, 8, 8], center='stretch')
    a.add('panel/parchment', UI.panel_parchment(), slice=[10, 10, 10, 10], center='tile')
    a.add('ribbon/red_left', UI.ribbon('left', 'red')); a.add('ribbon/red_mid', UI.ribbon('mid', 'red'), tile_x=True); a.add('ribbon/red_right', UI.ribbon('right', 'red'))
    for k, v in UI.icons().items():
        if k in ('play', 'pause', 'settings', 'save', 'load', 'exit', 'home', 'trade', 'map', 'fog', 'castle', 'close', 'check', 'help', 'sound_on', 'sound_off', 'music', 'gold', 'food', 'arrows', 'warehouse', 'flag'):
            a.add(f'icon/{k}', v)
    # --- world map ground
    for b in ('grass', 'forest', 'hills', 'mountain', 'desert', 'snow'):
        for i in range(4):
            a.add(f'map/{b}/{i}', WM.map_tile(b, i + 1), tile=True)
    for k in range(4): a.add(f'map/sea/{k}', TR.water(k, seed=5), tile=True, anim='sea', frame_index=k)
    sea0 = TR.water(0, seed=5)
    for b in ('grass', 'desert', 'snow'):
        inner = WM.map_tile(b, 1)
        for i, m in enumerate(TR.BLOB_MASKS):
            a.add(f'coast/{b}/{i}', WM.coast_autotile(m, inner, sea0, 3.0, seed=3 + i), mask=m, autotile=f'coast_{b}')
    # --- fog of war
    for f in range(4): a.add(f'fog/full/{f}', WM.fog_full(f), anim='fog', frame_index=f, tile=True)
    for i, m in enumerate(TR.BLOB_MASKS): a.add(f'fog/edge/{i}', WM.fog_edge(m), mask=m, autotile='fog')
    a.add('fog/dim', WM.fog_dim(), tile=True, note='explored but not currently visible')
    # --- kingdoms / routes / directions
    for col in WM.KCOL:
        a.add(f'marker/{col}/revealed', WM.castle_marker(col, 'revealed'))
        for f in range(2): a.add(f'marker/{col}/selected/{f}', WM.castle_marker(col, 'selected', f), anim=f'sel_{col}', frame_index=f)
    a.add('marker/hidden', WM.castle_marker('red', 'hidden')); a.add('marker/player', WM.castle_marker('blue', 'player'))
    for k in ('h', 'v', 'ne', 'nw', 'se', 'sw'):
        for f in range(2): a.add(f'route/{k}/{f}', WM.route_tile(k, f), anim='route', frame_index=f)
    for dr in 'enws':
        for f in range(2): a.add(f'caravan/{dr}/{f}', WM.caravan(dr, f), anim=f'caravan_{dr}', frame_index=f)
    a.add('route/waypoint', WM.waypoint())
    for dr in 'nesw':
        for st in ('normal', 'hover', 'selected', 'disabled'):
            a.add(f'dir/{dr}/{st}', WM.dir_card(dr, st))
    a.add('compass', WM.compass_rose())
    save_atlas(a, 'Pause menu pieces, world-map tiles, fog of war, kingdom markers, trade routes, direction cards', outdir=d, extra={
        'tile': 16, 'blob': {'note': 'fog/edge and coast/<biome> use the same 47-tile bit layout as atlases/terrain.json (lookup_256_to_index).',
                             'bits': {'N': 1, 'NE': 2, 'E': 4, 'SE': 8, 'S': 16, 'SW': 32, 'W': 64, 'NW': 128}},
        'fog_note': 'Fog cell = tile NOT visible. Neighbour bit set when the neighbour is also fog. Interior: fog/full/<0-3> (animated drift). Rim: fog/edge/<index> (stippled, feathered).',
        'directions': ['n', 'e', 's', 'w'], 'kingdom_colors': list(WM.KCOL),
        'pause_note': 'Pause: draw dim over the whole map except a rectangle around the castle (feather the edge), then 9-slice pause/focus_frame/<0|1> around that rectangle.'})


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
    build_terrain(); build_structures(); build_city(); build_props(); build_siege(); build_units()
    build_ui(); build_icons(); build_font(); build_menu(); build_menu_hd(); build_game_buttons(); build_civilians(); build_pause_trade()
    json.dump(INDEX, open(f'{OUT}/index.json', 'w'), indent=1, ensure_ascii=False)
    print('done')
