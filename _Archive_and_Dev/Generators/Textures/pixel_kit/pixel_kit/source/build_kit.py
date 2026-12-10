#!/usr/bin/env python3
"""Builds the whole pixel kit from code:  python3 build_kit.py [outdir]
Outputs PNG atlases (1x native pixels) + JSON frame data + preview images.
No source images are read - every pixel is generated here."""
import os, sys, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from pk.core import *
from pk import terrain as TR, structures as ST, units as UN, props as PR, ui as UI, menu as MN, tools as TL, walls as WL, units_lod as LD, buildings as BD, gamebtn as GB, civilians as CV, worldmap as WM, chars as CH, cav as CVY, civs as CS, extras as XT, rus as RU, emblems as EM, portraits as PT, frontier as FR

OUT = sys.argv[1] if len(sys.argv) > 1 else 'out'
os.makedirs(OUT, exist_ok=True)
ROOT = os.path.dirname(os.path.abspath(OUT))
DIRS = {k: os.path.join(ROOT, k) for k in ('civilians', 'game_buttons', 'pause_trade', 'units', 'campaign')}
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
    TR.GROUND['field'] = lambda i: XT.field(i)
    TR.AUTOTILES['field_on_grass'] = ('field', 'grass', 2.0, 'dirt')
    a = Atlas('terrain', 384)
    for kind in TR.GROUND:
        for i in range(4 if kind in ('grass', 'dry_grass', 'forest_floor', 'dirt', 'cobble', 'paving', 'field') else 3):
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
    for i, (v, sw) in enumerate(((0, 0), (1, 0), (0, 1), (1, -1))):
        a.add(f'reed/{i}', XT.reed(v, sw), note='16x24 overlay for water edges; 0-1 variants, 2-3 sway frames')
    for d_ in ('h', 'v'):
        for f in range(4): a.add(f'ford/{d_}/{f}', XT.ford(d_, f), anim='water', frame_index=f, note='shallow crossing over a water tile')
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
    # ---- bridges, ruins, damage
    a.add('bridge/0', XT.bridge_h('wood', 2), note='H 32x16, tiles seamlessly along x'); a.add('bridge/1', XT.bridge_v('wood', 2), note='V 16x32, tiles along y')
    a.add('bridge_stone/0', XT.bridge_h('stone', 2)); a.add('bridge_stone/1', XT.bridge_v('stone', 2))
    for kind in ('wood', 'stone'):
        pre = 'bridge_part' if kind == 'wood' else 'bridge_stone_part'
        a.add(f'{pre}/h_mid', XT.bridge_mid(kind)); a.add(f'{pre}/h_end_l', XT.bridge_end(kind)); a.add(f'{pre}/h_end_r', XT.bridge_end(kind, True))
        a.add(f'{pre}/v_mid', XT.bridge_mid(kind).rot(1)); a.add(f'{pre}/v_end_t', XT.bridge_end(kind).rot(1)); a.add(f'{pre}/v_end_b', XT.bridge_end(kind, True).rot(1))
    for v in range(2):
        a.add(f'tower/ruined/{v}', XT.ruined_tower('std', v), note='ruined round tower 64px'); a.add(f'tower/ruined/{v + 2}', XT.ruined_tower('exp', v), note='ruined round tower 80px (expanded)')
        a.add(f'tower/ruined_wood/{v}', XT.ruined_tower('std', v, wood=True)); a.add(f'tower/ruined_wood/{v + 2}', XT.ruined_tower('exp', v, wood=True))
    for lv in ('std', 'exp'):
        for m in range(16): a.add(f'wall_damaged/{lv}/{m}', XT.damaged_wall(m, lv, 'stone', m), mask=m, level=lv, note='damaged wall cell, same mask/offset as wall_<lv>_stone')
        for v in range(4): a.add(f'wall_rubble/{lv}/{v}', XT.wall_rubble(lv, v))
        a.add(f'gate_destroyed/{lv}', XT.destroyed_gate(lv))
    for nm, (w_, h_) in {'small': (2, 2), 'medium': (3, 2), 'large': (4, 3), 'warehouse': (5, 3)}.items():
        for v in range(2): a.add(f'ruins/{nm}/{v}', XT.building_ruin(w_, h_, v), note='burnt/rubble ruin of a building with this footprint')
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
    for f in range(2): b.add(f'street/well_bucket/{f}', XT.well_bucket(f)); b.add(f'street/well_roofed/{f}', XT.well_bucket(f, True))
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
UNIT_NAMES = list(CH.UNITS) + list(CVY.CAV) + list(CVY.CARTS)
UNIT_TITLES = {**{k: v['title'] for k, v in CH.UNITS.items()}, **{k: v['title'] for k, v in CVY.CAV.items()}, **{k: v['title'] for k, v in CVY.CARTS.items()}}


def new_unit_frame(name, frame, team='blue', direction='s'):
    return CH.unit_frame(name, frame, team, direction) if name in CH.UNITS else CVY.unit_frame(name, frame, team, direction)


def cell_of_unit(name):
    return CH.UNITS[name]['cell'] if name in CH.UNITS else CVY.CELL


def build_units():
    """One sprite sheet PER unit (units/<name>.png + .json) plus one combined atlas for batching."""
    d = os.path.join(ROOT, 'units'); os.makedirs(d, exist_ok=True)
    frames_order = CH.FRAMES; cols = len(frames_order)
    anim = {}; pos = 0
    for k, n in CH.ACTIONS.items(): anim[k] = list(range(pos, pos + n)); pos += n
    teams = ['blue', 'red']; dirs = ['s', 'w', 'n', 'e']
    sheets = {}
    for name in UNIT_NAMES:
        cs = cell_of_unit(name)
        sheet = Canvas(cols * cs, 8 * cs); fr = {}
        for fi, f in enumerate(frames_order):
            base = (CH.draw_unit(name, f) if name in CH.UNITS else (CVY.draw_cart(f, CVY.CARTS[name]['loaded']) if name in CVY.CARTS else CVY.draw_cav(name, f)))
            base.outline(CH.INK)
            for ti, team in enumerate(teams):
                tc = base.recolor(UN.TEAMS.get(team, {}))
                for di, dr in enumerate(dirs):
                    k = UN.DIR_ROT[dr]
                    cv = tc.rot(k) if k else tc
                    x, y = fi * cs, (ti * 4 + di) * cs
                    sheet.blit(cv, x, y); fr[f'{team}/{dr}/{f}'] = [x, y, cs, cs]
        sheet.save(f'{d}/{name}.png'); sheets[name] = (sheet, fr)
        json.dump({'image': f'{name}.png', 'name': name, 'title': UNIT_TITLES[name], 'cell': [cs, cs], 'cols': cols, 'rows': 8,
                   'frames_order': frames_order, 'animations': anim, 'directions': dirs, 'teams': teams,
                   'layout': 'column = frame, row = team*4 + direction (blue s,w,n,e then red s,w,n,e)',
                   'frames': fr}, open(f'{d}/{name}.json', 'w'))
    print(f"  units/<name>.png x{len(UNIT_NAMES)} ({cols} frames x 8 rows each)")
    # combined atlas
    W = max(sh.w for sh, _ in sheets.values()); H = sum(sh.h for sh, _ in sheets.values())
    atlas = Canvas(W, H); frames = {}; units = {}; y0 = 0
    for name in UNIT_NAMES:
        sh, fr = sheets[name]
        atlas.blit(sh, 0, y0)
        units[name] = {'cell': [cell_of_unit(name)] * 2, 'origin': [0, y0], 'cols': cols, 'rows': 8}
        for k_, (x, y, w, h) in fr.items(): frames[f'{name}/{k_}'] = [x, y + y0, w, h]
        y0 += sh.h
    atlas.save(f'{OUT}/units_atlas.png')
    meta = {'image': 'units_atlas.png', 'size': [atlas.w, atlas.h], 'frames_order': frames_order, 'directions': dirs, 'teams': teams, 'animations': anim,
            'footprint_px': WL.FOOT, 'units': units, 'frames': frames,
            'layout': 'combined atlas of units/<name>.png sheets stacked vertically; `frames["unit/team/dir/frame"] = [x,y,w,h]`',
            'team_palette_swap': {k: {'#%02x%02x%02x' % s_[:3]: '#%02x%02x%02x' % d_[:3] for s_, d_ in v.items()} for k, v in UN.TEAMS.items()},
            'note': 'Drawn facing SOUTH and rotated for other directions. Cavalry/carts use 48px cells, infantry 32px. supply_cart*: attack frames = idle pose.'}
    json.dump(meta, open(f'{OUT}/units_atlas.json', 'w'))
    INDEX['units_atlas'] = f'All units in ONE texture ({len(UNIT_NAMES)} units x 2 teams x 4 dirs x {cols} frames); per-unit sheets in units/'
    print(f"  units_atlas.png  {atlas.w}x{atlas.h}  {len(frames)} frames")
    # ---- LOD1 minis + LOD2 dots (unchanged)
    cols_l = len(LD.MFRAMES); names_l = list(UNIT_NAMES); y = 0; blocks = []
    for name in names_l:
        cs = LD.cell_of(name); blocks.append((name, cs, y)); y += cs * 8
    dot_h = 8
    lod = Canvas(cols_l * 32, y + dot_h * 2 + 4)
    lf = {}
    for name, cs, y0_ in blocks:
        for ti, team in enumerate(['blue', 'red']):
            for di, dr in enumerate(['s', 'w', 'n', 'e']):
                for fi, f in enumerate(LD.MFRAMES):
                    cv = LD.mini_frame(name, f, team, dr)
                    cell = Canvas(cs, cs); cell.blit(cv, (cs - cv.w) // 2, (cs - cv.h) // 2)
                    x, yy = fi * cs, y0_ + (ti * 4 + di) * cs
                    lod.blit(cell, x, yy); lf[f'{name}/{team}/{dr}/{f}'] = [x, yy, cs, cs]
    dots = {}
    for ti, team in enumerate(['blue', 'red']):
        x = 0
        for cls in LD.DOT_CLASSES:
            dcv = LD.dot(cls, team); lod.blit(dcv, x, y + 2 + ti * dot_h); dots[f'dot/{cls}/{team}'] = [x, y + 2 + ti * dot_h, dcv.w, dcv.h]; x += 8
    lod.save(f'{OUT}/units_lod.png')
    json.dump({'image': 'units_lod.png', 'frames_order': LD.MFRAMES, 'directions': ['s', 'w', 'n', 'e'], 'teams': ['blue', 'red'],
               'cells': {n: [c_, c_] for n, c_, _ in blocks}, 'frames': lf, 'dots': dots,
               'zoom_hint': 'zoom>=1.0 full sprites (units_atlas), 0.5..1.0 minis, <0.5 dots', 'note': 'LOD1 minis: 4 frames (idle, walk0, walk1, attack). LOD2 dots: 3-6 px team markers.'},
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
    for name in UNIT_NAMES:
        cv = new_unit_frame(name, 'idle0', 'blue', 's')
        sz = 24; ox_ = (cv.w - sz) // 2; oy_ = max(0, (cv.h - sz) // 2 - (4 if cv.w > 40 else 1))
        a.add(f'portrait/{name}', cv.crop(ox_, oy_, sz, sz))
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
    cols = len(CS.CFRAMES); names = CS.TYPES; cs = CS.CELL
    dirs = ['s', 'w', 'n', 'e']; variants = list('abcd')
    anim = {}; pos = 0
    for k, n_ in CS.CACTIONS.items(): anim[k] = list(range(pos, pos + n_)); pos += n_
    pal = {k: {'#%02x%02x%02x' % s_[:3]: '#%02x%02x%02x' % t_[:3] for s_, t_ in v.items()} for k, v in CS.VARIANTS.items()}
    sheets = {}
    for t in names:
        sheet = Canvas(cols * cs, 16 * cs); fr = {}
        for fi, f in enumerate(CS.CFRAMES):
            base = CS.draw_civ(t, f); base.outline(CS.INK)
            for vi, v in enumerate(variants):
                tc = base.recolor(CS.VARIANTS[v])
                for di, dr in enumerate(dirs):
                    k = CS.DIR_ROT[dr]; cv = tc.rot(k) if k else tc
                    x, y = fi * cs, (vi * 4 + di) * cs
                    sheet.blit(cv, x, y); fr[f'{v}/{dr}/{f}'] = [x, y, cs, cs]
        sheet.save(f'{d}/{t}.png'); sheets[t] = (sheet, fr)
        json.dump({'image': f'{t}.png', 'name': t, 'title': CS.TYPE_NAMES[t], 'work': CS.WORK_NAMES[t], 'cell': [cs, cs], 'cols': cols, 'rows': 16,
                   'frames_order': CS.CFRAMES, 'animations': anim, 'directions': dirs, 'variants': variants, 'variant_palettes': pal,
                   'layout': 'column = frame, row = variant*4 + direction', 'frames': fr}, open(f'{d}/{t}.json', 'w'))
    print(f"  civilians/<type>.png x{len(names)} ({cols} frames x 16 rows each)")
    W = cols * cs; H = sum(sh.h for sh, _ in sheets.values())
    atlas = Canvas(W, H); frames = {}; y0 = 0
    for t in names:
        sh, fr = sheets[t]; atlas.blit(sh, 0, y0)
        for k_, (x, y, w, h) in fr.items(): frames[f'{t}/{k_}'] = [x, y + y0, w, h]
        y0 += sh.h
    atlas.save(f'{d}/civilians_atlas.png')
    json.dump({'image': 'civilians_atlas.png', 'cell': [cs, cs], 'types': {k: CS.TYPE_NAMES[k] for k in names}, 'variants': variants, 'directions': dirs,
               'frames_order': CS.CFRAMES, 'animations': anim, 'work': CS.WORK_NAMES, 'variant_palettes': pal, 'footprint_px': 12,
               'layout': 'combined atlas; frames[`type/variant/dir/frame`] = [x,y,w,h]', 'frames': frames}, open(f'{d}/civilians_atlas.json', 'w'))
    print(f"  civilians/civilians_atlas.png  {atlas.w}x{atlas.h}  {len(frames)} frames")
    mc = 16; mcols = len(CV.MFRAMES)
    lod = Canvas(mcols * mc, len(names) * 16 * mc); lf = {}
    for ti, t in enumerate(names):
        for vi, v in enumerate(variants):
            for di, dr in enumerate(dirs):
                for fi, f in enumerate(CV.MFRAMES):
                    cv = CV.mini_civ(t, f, v, dr)
                    x, y = fi * mc, (ti * 16 + vi * 4 + di) * mc
                    lod.blit(cv, x, y); lf[f'{t}/{v}/{dr}/{f}'] = [x, y, mc, mc]
    lod.save(f'{d}/civilians_lod.png')
    json.dump({'image': 'civilians_lod.png', 'cell': [mc, mc], 'frames_order': CV.MFRAMES, 'frames': lf,
               'note': 'LOD1 minis for crowds (idle, walk0, walk1, work).'}, open(f'{d}/civilians_lod.json', 'w'))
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


# ======================================================================= frontier / fortifications (main atlases/)
def build_frontier():
    a = Atlas('frontier', 768)
    for m in range(16):
        a.add(f'rampart/{m}', FR.rampart(m, False, m), mask=m, note='earth bank, 4-bit mask N=1 E=2 S=4 W=8')
        a.add(f'rampart_stakes/{m}', FR.rampart(m, True, m), mask=m)
        a.add(f'moat_wet/{m}', FR.moat(m, True, m), mask=m); a.add(f'moat_dry/{m}', FR.moat(m, False, m), mask=m)
    from pk import walls as _WL
    for lv in ('std', 'exp'):
        for m in range(16): a.add(f'wall_{lv}_log/{m}', _WL.wall_cell(m, lv, 'log', m), mask=m, level=lv, cell=32, offset=[-_WL.OVER[lv]] * 2, slots=_WL.slots_for(m, lv), note='log (gorodnya) wall with pointed log tops')
        for op in (False, True): a.add(f'gate_{lv}_log/{"open" if op else "closed"}', _WL.gate('wood', op, lv, 'log'), level=lv, cells=[2, 1])
    for v in range(4): a.add(f'abatis/{v}', FR.abatis(v), note='32x16; rotate 90 for vertical')
    a.add('watchtower/0', FR.watchtower())
    for f in range(4): a.add(f'watchtower_beacon/{f}', FR.watchtower(f), anim='beacon_tower', frame_index=f); a.add(f'beacon/{f}', FR.beacon_stack(f), anim='beacon', frame_index=f)
    for v in range(2): a.add(f'kurgan/{v}', FR.kurgan(v))
    for v in range(3): a.add(f'idol/{v}', FR.idol(v))
    a.add('shrine/0', FR.shrine())
    for v in range(2):
        cv, meta = FR.church(v); a.add(f'church/{v}', cv, **meta)
    save_atlas(a, 'Frontier and fortifications: ramparts, moats, log walls, abatis, watchtowers, beacons, kurgans, pagan shrine, church.', extra={
        'wall_mask_bits': {'N': 1, 'E': 2, 'S': 4, 'W': 8}, 'note': 'rampart/moat tiles are 16px 4-bit autotiles. Log walls use the same masks/offsets/slots as wall_<lv>_stone.'})


# ======================================================================= campaign (Vladimir): faiths, banners, focus icons, portraits
def build_campaign():
    d = DIRS['campaign']
    a = Atlas('emblems', 512)
    for n in EM.SYMS:
        a.add(f'faith/{n}/icon', EM.faith_icon(n), title=EM.FAITH_NAMES[n])
        a.add(f'faith/{n}/symbol', EM.faith_symbol(n))
        for st in ('normal', 'selected', 'locked'): a.add(f'faith/{n}/medal/{st}', EM.faith_medal(n, st))
    for f, F in EM.FACTIONS.items():
        for k in range(4): a.add(f'banner/{f}/{k}', EM.banner(f, k), anim=f'banner_{f}', frame_index=k, title=F['name'])
        a.add(f'heraldry/{f}', EM.heraldry(f), title=F['name'])
    save_atlas(a, 'Faith signs (5), faction banners (8, animated) and heraldry shields', outdir=d, extra={
        'faiths': EM.FAITH_NAMES, 'factions': {k: v['name'] for k, v in EM.FACTIONS.items()}})
    b = Atlas('focus_icons', 1024)
    for fid, (title, cat, _fn) in EM.FOCUS.items():
        for st in ('normal', 'available', 'done', 'locked'):
            b.add(f'focus/{fid}/{st}', EM.focus_icon(fid, st), title=title, category=cat, state=st)
        b.add(f'focus_pictogram/{fid}', EM.focus_pictogram(fid), title=title, category=cat)
    save_atlas(b, 'Political focus tree icons: 46 focuses x 4 states (+ bare 20px pictograms)', outdir=d, extra={
        'states': ['normal', 'available', 'done', 'locked'], 'categories': EM.CATEGORY_NAMES, 'titles': {k: v[0] for k, v in EM.FOCUS.items()}})
    c = Atlas('portraits', 512)
    for k, spec in PT.CAST.items():
        p = PT.portrait(spec)
        c.add(f'portrait/{k}', p, title=spec['title']); c.add(f'portrait_mini/{k}', PT.mini(p), title=spec['title'])
    save_atlas(c, 'Historical portraits (56px framed + 28px minis): Vladimir, Yaroslav, Dobrynya, Sveneld, Basil II, Anna, envoys, khan, Varangian', outdir=d,
               extra={'cast': {k: v['title'] for k, v in PT.CAST.items()}})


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
    build_ui(); build_icons(); build_font(); build_menu(); build_menu_hd(); build_frontier(); build_campaign(); build_game_buttons(); build_civilians(); build_pause_trade()
    json.dump(INDEX, open(f'{OUT}/index.json', 'w'), indent=1, ensure_ascii=False)
    print('done')
