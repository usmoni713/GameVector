#!/usr/bin/env python3
"""v3: buildings + landscape upgrade (Buildings.docx, Landscape.docx).   python3 build_world.py
Input art = source_art/ (shipped atlases, never modified); output = atlases/ (+ export of previews)."""
import os, sys, json, shutil, hashlib
HERE = os.path.dirname(os.path.abspath(__file__)); KIT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import numpy as np
from PIL import Image
from pk.core import *
from pk import world_post as WP, world_assets as WA
from pk.units_post import Palette
ART = os.path.join(KIT, 'source_art'); OUT = os.path.join(KIT, 'atlases')
INDEX = json.load(open(f'{OUT}/index.json'))


def seed_of(k): return int(hashlib.md5(k.encode()).hexdigest()[:6], 16)
def save_png(a, p): Image.fromarray(a, 'RGBA').save(p)
def load(n):
    return np.array(Image.open(f'{ART}/{n}.png').convert('RGBA')), json.load(open(f'{ART}/{n}.json'))
def rect(v): f = v['frame']; return f['x'], f['y'], f['w'], f['h']
def cell_of(arr, v): x, y, w, h = rect(v); return arr[y:y + h, x:x + w].copy()
def put(arr, v, cell): x, y, w, h = rect(v); arr[y:y + h, x:x + w] = cell
def cv_of(cell): c = Canvas(cell.shape[1], cell.shape[0]); c.a = cell.copy(); return c


def write_atlas(name, arr, js, note=None, normal=True, tile_prefixes=()):
    save_png(arr, f'{OUT}/{name}.png')
    js = json.loads(json.dumps(js)); js.setdefault('meta', {})['image'] = f'{name}.png'
    if note: js['meta']['v3'] = note
    if normal:
        rects = [rect(v) for v in js['frames'].values()]; keys = list(js['frames'])
        save_png(WP.normal_sheet_v3(arr, rects, (lambda i: keys[i].startswith(tile_prefixes)) if tile_prefixes else None), f'{OUT}/{name}_n.png')
        js['meta']['normal_map'] = f'{name}_n.png'
    json.dump(js, open(f'{OUT}/{name}.json', 'w'), indent=1)


def map_frames(arr, js, fn, pal):
    out = arr.copy()
    for k, v in js['frames'].items(): put(out, v, fn(cell_of(arr, v), k, pal))
    return out


# ----------------------------------------------------------------------------- A. improved shipped atlases
STONEISH = ('wall_', 'tower_', 'gate_', 'palisade')


def improve_structures(c, k, pal, level=1, ivy=False):
    s = seed_of(k)
    if k.startswith('roof'): return WP.roof_relief(c, pal, s)
    if k.startswith(STONEISH):
        c = WP.improve(c, pal, s, level)
        if ivy and not k.startswith(('wall_low_wood', 'palisade')): c = WP.ivy(c, pal, s)
    return c


def improve_buildings(c, k, pal, level=1):
    s = seed_of(k)
    if k.startswith('roof_auto'): c = WP.roof_relief(c, pal, s); return WP.roof_moss(c, pal, s, .72) if level == 2 else c
    if k.startswith(('house', 'civic')):
        c = WP.roof_relief(c, pal, s)
        if level == 2: c = WP.roof_moss(c, pal, s, .62)
        return WP.improve(c, pal, s, level)
    if k.startswith('warehouse'): return WP.roof_relief(c, pal, s)
    return c


def improve_props(c, k, pal):
    if k.startswith(('tree', 'bush', 'shadow', 'select_ring', 'banner', 'campfire', 'torch')): return c
    return WP.improve(c, pal, seed_of(k), 1)


def improve_siege(c, k, pal):
    return WP.improve(c, pal, seed_of(k), 1) if k.startswith(('siege_tower', 'ram', 'catapult', 'trebuchet', 'ladder')) else c


def build_improved():
    st, sj = load('structures'); pst = Palette(st)
    write_atlas('structures', map_frames(st, sj, lambda c, k, p: improve_structures(c, k, p), pst), sj, 'masonry pores/moss/cracks, wood grain/patina, roof relief')
    write_atlas('structures_aged', map_frames(st, sj, lambda c, k, p: improve_structures(c, k, p, 2), pst), sj, 'heavily weathered variant: more moss, lichen, stains, cracks')
    write_atlas('structures_ivy', map_frames(st, sj, lambda c, k, p: improve_structures(c, k, p, 1, True), pst), sj, 'ivy growing along the base and sides of stone walls/towers/gates')
    bu, bj = load('buildings'); pb = Palette(bu)
    write_atlas('buildings', map_frames(bu, bj, lambda c, k, p: improve_buildings(c, k, p), pb), bj, 'roof shingle relief, masonry detail')
    write_atlas('buildings_aged', map_frames(bu, bj, lambda c, k, p: improve_buildings(c, k, p, 2), pb), bj, 'aged: mossy roofs, cracks')
    pr, pj = load('props'); write_atlas('props', map_frames(pr, pj, improve_props, Palette(pr)), pj, 'wood/stone detail on objects')
    sg, gj = load('siege'); write_atlas('siege', map_frames(sg, gj, improve_siege, Palette(sg)), gj, 'wood grain / patina')
    cp, cj = load('city_props'); write_atlas('city_props', cp, cj, 'normal map only')
    te, tj = load('terrain'); write_atlas('terrain', te, tj, 'unchanged colours; seamless normal map added (ground + autotiles)', tile_prefixes=('ground', 'auto', 'decal'))
    INDEX['structures'] += ' | v3: pores/moss/cracks, wood patina, roof relief, normal map (_n); variants: structures_aged, structures_ivy'
    INDEX['buildings'] += ' | v3: roof shingle relief, masonry detail, normal map; variant: buildings_aged'
    print('  improved: structures(+aged,+ivy) buildings(+aged) props siege city_props terrain (+_n normal maps)')
    return st, sj, bu, bj, te, tj, pr, pj


# ----------------------------------------------------------------------------- B. damage, factions, gates
def build_structure_variants(st, sj):
    pst = Palette(st); frames = sj['frames']
    # damage stages
    a = Atlas('structures_damaged', 1024); n = 0
    for k, v in frames.items():
        if k.startswith(('wall_std', 'wall_exp', 'wall_low', 'palisade/', 'tower_')):
            base = WP.improve(cell_of(st, v), pst, seed_of(k), 1)
            for stg in (1, 2, 3):
                meta = {kk: vv for kk, vv in v.items() if kk != 'frame'}; meta['stage'] = stg
                a.add(f'{k}/dmg{stg}', cv_of(WA.damage(base, pst, stg, seed_of(k))), **meta); n += 1
    sheet, js = a.save(OUT); write_normal('structures_damaged', sheet.a, js)
    INDEX['structures_damaged'] = 'v3: wall/tower/palisade damage stages 1-3 (cracks, chips, missing blocks, rubble breach), same keys + /dmg1..3'
    print(f'  structures_damaged: {n} frames')
    # faction styles
    a = Atlas('structures_factions', 1024); n = 0
    for style in ('brick', 'magic', 'sand'):
        for k, v in frames.items():
            if k.startswith(('wall_std_stone', 'wall_exp_stone', 'wall_low_stone', 'tower_', 'gate_std', 'gate_exp')):
                c = WA.restyle(cell_of(st, v), style, seed_of(k) % 3)
                c = WP.masonry(c, pst, seed_of(k), 1) if style != 'magic' else c
                meta = {kk: vv for kk, vv in v.items() if kk != 'frame'}; meta['style'] = style
                a.add(f'{style}/{k}', cv_of(c), **meta); n += 1
    for S in (32, 48):
        for f in range(4): a.add(f'magic_rune_glow/{S}/{f}', WA.rune_glow(S, f), anim=f'rune_{S}', frame_index=f, note='additive overlay, centred on the tile (same rune as the magic wall)')
    sheet, js = a.save(OUT); write_normal('structures_factions', sheet.a, js)
    INDEX['structures_factions'] = 'v3 faction styles: brick fortifications, magic (glowing runes + additive overlay), sandstone; keys <style>/<structures key>'
    print(f'  structures_factions: {n} frames + rune glow')
    # gate animation
    a = Atlas('gates_anim', 1024); n = 0
    pairs = []
    for k in frames:
        if k.endswith('_closed'): pairs.append((k, k[:-7] + '_open', k[:-7]))
        if k == 'gate_palisade/closed': pairs.append((k, 'gate_palisade/open', 'gate_palisade'))
    for kc, ko, base in pairs:
        if ko not in frames: continue
        cc = WP.improve(cell_of(st, frames[kc]), pst, seed_of(kc), 1); co = WP.improve(cell_of(st, frames[ko]), pst, seed_of(ko), 1)
        for i in range(6):
            meta = {kk: vv for kk, vv in frames[kc].items() if kk != 'frame'}; meta.update(anim=f'{base}_open', frame_index=i)
            a.add(f'{base}_anim/{i}', cv_of(WA.gate_anim(cc, co, i / 5)), **meta); n += 1
    sheet, js = a.save(OUT); js['meta']['note'] = 'frames 0..5 = closed -> open (play reversed to close), ~10 fps'; json.dump(js, open(f'{OUT}/gates_anim.json', 'w'), indent=1)
    INDEX['gates_anim'] = 'v3: gate opening/closing animation, 6 frames per gate (0 closed ... 5 open)'
    print(f'  gates_anim: {n} frames')


def write_normal(name, arr, js, tile_prefixes=()):
    rects = [rect(v) for v in js['frames'].values()]; keys = list(js['frames'])
    save_png(WP.normal_sheet_v3(arr, rects, (lambda i: keys[i].startswith(tile_prefixes)) if tile_prefixes else None), f'{OUT}/{name}_n.png')
    js['meta']['normal_map'] = f'{name}_n.png'; json.dump(js, open(f'{OUT}/{name}.json', 'w'), indent=1)


# ----------------------------------------------------------------------------- C. new assets
def build_fx_and_arch(pr, pj):
    a = Atlas('destruction_fx', 1024)
    for S in (16, 32, 48):
        for f in range(6): a.add(f'dust/{S}/{f}', WA.dust(S, f), anim=f'dust_{S}', frame_index=f, note='play once; alpha-blend')
    for kind in ('stone', 'wood'):
        for v in range(9):
            for r in range(4): a.add(f'particle/{kind}/{v}/{r}', WA.chunk(kind, v, r * 45), note='single debris particle; r = 45deg rotation steps')
        for f in range(6): a.add(f'burst/{kind}/{f}', WA.burst(kind, f), anim=f'burst_{kind}', frame_index=f, note='40px impact burst (play once at the hit point)')
    for S in (16, 32):
        for kind, nn in (('stone', 3), ('wood', 3), ('burnt', 2)):
            for v in range(nn): a.add(f'rubble/{kind}/{S}/{v}', WA.rubble(S, kind, v), note='decal left behind when a wall/house is destroyed')
    sheet, js = a.save(OUT)
    js['meta']['emitters'] = {'wall_hit': {'burst': 'burst/stone', 'dust': 'dust/32', 'particles': 'particle/stone/*', 'count': [5, 9], 'speed_px_s': [40, 110], 'gravity_px_s2': 260, 'life_s': [.5, 1.0]},
                              'wood_hit': {'burst': 'burst/wood', 'dust': 'dust/16', 'particles': 'particle/wood/*', 'count': [6, 12], 'speed_px_s': [50, 130], 'gravity_px_s2': 260, 'life_s': [.5, 1.0]},
                              'collapse': {'dust': 'dust/48', 'rubble': 'rubble/*/32', 'dust_count': 3}}
    json.dump(js, open(f'{OUT}/destruction_fx.json', 'w'), indent=1)
    INDEX['destruction_fx'] = 'v3: dust clouds (16/32/48, 6 frames), stone + wood debris particles, 40px impact bursts, rubble decals, emitter hints'
    print(f'  destruction_fx: {len(js["frames"])} frames')
    a = Atlas('architecture', 768)
    for kind in ('lancet', 'shutter', 'round'):
        for lit in (0, 1): a.add(f'window/{kind}/{"lit" if lit else "dark"}', WA.window(kind, bool(lit)))
    for kind in ('plain', 'banded'):
        for op in (0, 1): a.add(f'door/{kind}/{"open" if op else "closed"}', WA.door(kind, bool(op)))
    for mat in WA.ROOF_RAMPS:
        for v in range(3): a.add(f'roof_tile/{mat}/{["new", "worn", "mossy"][v]}', WA.roof_tile(mat, v, seed_of(mat)), tile=True, note='seamless 16x16')
    sheet, js = a.save(OUT); write_normal('architecture', sheet.a, js, ('roof_tile',))
    INDEX['architecture'] = 'v3: window frames (lancet/shutter/round, dark+lit), doorways (plain/banded, closed/open), seamless roof tile patterns x 6 materials x 3 wear levels'
    print(f'  architecture: {len(js["frames"])} frames')


def build_flora(pr, pj):
    tree = cell_of(pr, pj['frames']['tree/oak/0']); ramp = WA._ramp_from(tree)
    a = Atlas('flora', 1024); n = 0

    def add_sway(key, cv, amp=1.0, **meta):
        a.add(key, cv, **meta)
        for k in range(4): a.add(f'{key}/s{k}', WA.sway(cv, k, amp), anim=key.replace('/', '_') + '_sway', frame_index=k, note='wind sway (play ping-pong ~4 fps)')
    for i, kind in enumerate(('oak2', 'birch', 'apple', 'pine_s', 'pine_l', 'willow', 'dead')):
        add_sway(f'tree/{kind}', WA.tree_variant(kind, ramp, 100 + i), 1.0, category='tree', blocks=True)
    for i, kind in enumerate(('berry', 'blue', 'flower', 'heather', 'thorn', 'fern')):
        add_sway(f'bush/{kind}', WA.bush_variant(kind, ramp, 200 + i), 1.0, category='bush', slow=1.4)
    for col in ('white', 'yellow', 'red', 'blue', 'purple'):
        for sz in (0, 1):
            for v in range(2): add_sway(f'flower/{col}/{sz}/{v}', WA.flower(col, sz, v), .8, category='flower')
    for kind in ('green', 'dry'):
        for v in range(3): add_sway(f'tuft/{kind}/{v}', WA.tuft(kind, v), .8, category='grass')
    for kind in ('red', 'brown'): a.add(f'mushroom/{kind}', WA.mushroom(kind))
    for v in range(2): add_sway(f'reeds/{v}', WA.reeds(v), .8, category='water_plant')
    for v in range(2): a.add(f'lily/{v}', WA.lily(v), category='water_overlay')
    objs = {'obj/boulder': (WA.obj_boulder(32, 1), dict(blocks=True, footprint_tiles=[2, 2], note='blocks pathing')),
            'obj/rock_cluster': (WA.obj_boulder(24, 2), dict(blocks=True, footprint_tiles=[2, 1])),
            'obj/mound': (WA.obj_mound(32, 1), dict(slow=1.6, footprint_tiles=[2, 1], note='earth bump: passable, slows units')),
            'obj/log': (WA.obj_log(32), dict(slow=1.3, footprint_tiles=[2, 1], note='units climb over it')),
            'obj/thicket': (WA.obj_thicket(24, ramp), dict(slow=2.0, footprint_tiles=[2, 2], note='dense thorns: passable but very slow')),
            'obj/mud_pit': (WA.obj_mudpit(32), dict(slow=2.2, footprint_tiles=[2, 1], note='slows units'))}
    for k, (cv, meta) in objs.items(): a.add(k, cv, category='interactive', **meta)
    sheet, js = a.save(OUT); write_normal('flora', sheet.a, js)
    INDEX['flora'] = 'v3: tree/bush/flower/grass/mushroom/reed/lily overlay sprites with wind-sway frames; interactive objects (boulder, mound, log, thicket, mud pit) with pathing metadata'
    print(f'  flora: {len(js["frames"])} frames')
    return sheet.a, js


def build_terrain_details(te, tj):
    a = Atlas('terrain_details', 1024)
    for v in range(4): a.add(f'decal/mud/{v}', WA.mud_patch(v))
    for v in range(4):
        for f in range(4): a.add(f'decal/puddle/{v}/{f}', WA.puddle(v, f), anim=f'puddle_{v}', frame_index=f, note='ripple animation ~4 fps')
    for v in range(4): a.add(f'decal/crack/{v}', WA.crack_decal(v))
    for v in range(3): a.add(f'decal/wet_spot/{v}', WA.wet_spot(v))
    for v in range(2): a.add(f'decal/footprints/{v}', WA.footprints(v)); a.add(f'decal/ruts/{v}', WA.ruts(v))
    for v in range(4): a.add(f'snow_layer/{v}', WA.snow_layer(v), tile=True, note='seamless snow cover overlay (draw over ground tiles)')
    tf = tj['frames']
    for name, srcs, fn, tag in (('grass', ['grass'], WP.wet, 'wet'), ('dirt', ['dirt'], WP.wet, 'wet'), ('dirt', ['dirt'], WP.mud, 'mud'), ('dirt', ['dirt'], WP.cracked, 'cracked'), ('sand', ['sand'], WP.wet, 'wet'), ('grass', ['grass'], WP.mud, 'trampled')):
        for i in range(4):
            k = f'ground/{name}/{i}'
            if k in tf:
                c = cell_of(te, tf[k]); s = seed_of(k + tag)
                a.add(f'ground/{name}_{tag}/{i}', cv_of(fn(c, s)), tile=True)
    sheet, js = a.save(OUT); write_normal('terrain_details', sheet.a, js, ('ground', 'snow_layer'))
    INDEX['terrain_details'] = 'v3: mud patches, animated puddles, soil cracks, wet spots, footprints, ruts; seamless ground variants (wet/mud/cracked/trampled); snow layer overlay'
    print(f'  terrain_details: {len(js["frames"])} frames')


def build_weather_nav(te, tj):
    a = Atlas('weather_fx', 768)
    for sz in (1, 2, 3):
        for f in range(4): a.add(f'snow/{sz}/{f}', WA.snowflake(sz, f), anim=f'snow{sz}', frame_index=f)
    for col in ('orange', 'red', 'yellow', 'brown'):
        for r in range(8): a.add(f'leaf/{col}/{r}', WA.leaf(col, r), anim=f'leaf_{col}', frame_index=r, note='tumble: cycle the 8 rotations while falling')
    for i in range(3): a.add(f'dust_mote/{i}', WA.mote(i))
    for i in range(3): a.add(f'rain/{i}', WA.rain(i))
    for f in range(4): a.add(f'rain_splash/{f}', WA.splash(f), anim='splash', frame_index=f)
    for v in range(2): a.add(f'fog_puff/{v}', WA.fog_puff(v))
    sheet, js = a.save(OUT)
    js['meta']['emitters'] = {
        'snow': {'frames': 'snow/1-3/*', 'rate_per_screen': 160, 'fall_px_s': [18, 42], 'drift_px_s': [-10, 10], 'sway': True},
        'autumn_leaves': {'frames': 'leaf/*/*', 'rate_per_screen': 26, 'fall_px_s': [14, 30], 'drift_px_s': [8, 28], 'spin_fps': 6},
        'dust': {'frames': 'dust_mote/*', 'rate_per_screen': 40, 'drift_px_s': [3, 14], 'alpha': .6},
        'rain': {'frames': 'rain/*', 'splash': 'rain_splash/*', 'rate_per_screen': 220, 'fall_px_s': [260, 380], 'angle_deg': 12},
        'fog': {'frames': 'fog_puff/*', 'count': 8, 'drift_px_s': [2, 6], 'alpha': .5}}
    json.dump(js, open(f'{OUT}/weather_fx.json', 'w'), indent=1)
    INDEX['weather_fx'] = 'v3: snowflakes, tumbling leaves (4 colours x 8 rotations), dust motes, rain + splashes, fog puffs; emitter presets in meta'
    print(f'  weather_fx: {len(js["frames"])} frames')
    a = Atlas('nav_markers', 640); tf = tj['frames']
    dirs8 = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW']
    for d in dirs8: a.add(f'arrow/{d}', WA.nav_arrow(d))
    for d in 'NESW':
        for f in range(4): a.add(f'hint/{d}/{f}', WA.nav_hint(d, f), anim=f'hint_{d}', frame_index=f, note='marching chevrons, ~6 fps')
    for k in ('blocked', 'slow', 'goal', 'spawn', 'waypoint'): a.add(f'symbol/{k}', WA.nav_symbol(k))
    for gname in ('dirt', 'cobble'):
        k = f'ground/{gname}/0'
        if k in tf:
            base = cell_of(te, tf[k])
            for d in dirs8: a.add(f'tile/{gname}/{d}', cv_of(WA.tile_with_marker(base, d)), tile=True, note='ground tile with a subtle built-in direction chevron')
            for d in 'NESW':
                for f in range(4): a.add(f'tile_pulse/{gname}/{d}/{f}', cv_of(WA.tile_with_marker(base, d, f)), tile=True, anim=f'{gname}_{d}', frame_index=f)
    sheet, js = a.save(OUT)
    json.dump(js, open(f'{OUT}/nav_markers.json', 'w'), indent=1)
    INDEX['nav_markers'] = 'v3: path-finding markers - overlay arrows (8 dirs), marching hints, blocked/slow/goal/spawn/waypoint symbols, and ground tiles with built-in direction chevrons (static + pulse)'
    print(f'  nav_markers: {len(js["frames"])} frames')


# ----------------------------------------------------------------------------- D. seasons
def build_seasons(arrs):
    for name, (arr, js) in arrs.items():
        for season, fn in (('autumn', WP.autumn), ('winter', WP.winter)):
            out = arr.copy()
            for k, v in js['frames'].items():
                c = cell_of(arr, v)
                if name == 'terrain' and season == 'winter' and k.startswith('ground/water'):
                    pass
                put(out, v, fn(c, seed_of(k)))
            write_atlas(f'{name}_{season}', out, js, f'{season} set: same layout/keys as {name}', tile_prefixes=('ground', 'auto', 'decal') if name == 'terrain' else ())
    for s in ('autumn', 'winter'):
        INDEX[f'terrain_{s}'] = f'v3 seasonal set ({s}) of terrain - same layout/keys'; INDEX[f'props_{s}'] = f'v3 seasonal set ({s}) of props'; INDEX[f'flora_{s}'] = f'v3 seasonal set ({s}) of flora'
    print('  seasons: terrain/props/flora x autumn/winter')


def pathing_json():
    P_ = {'meta': {'note': 'cost multiplier per tile for path-finding (1 = normal). blocked = impassable. Edit freely.', 'version': 'v3'},
          'ground': {'grass': 1.0, 'dry_grass': 1.0, 'forest_floor': 1.15, 'dirt': .85, 'cobble': .7, 'paving': .65, 'flagstone': .7, 'woodfloor': .8, 'sand': 1.25,
                     'water': 'blocked', 'dirt_wet': 1.3, 'dirt_mud': 2.0, 'dirt_cracked': 1.0, 'grass_wet': 1.15, 'grass_trampled': 1.5, 'snow': 1.4, 'ice': .9},
          'props': {'tree/*': 'blocked', 'rock/*': 'blocked', 'stump': 'blocked', 'bush/*': 1.4, 'well': 'blocked', 'tent': 'blocked', 'cart': 'blocked', 'barrel': 'blocked', 'crate': 'blocked', 'haystack': 'blocked'},
          'flora': {'tree/*': 'blocked', 'bush/*': 1.4, 'bush/thorn': 1.8, 'flower/*': 1.0, 'tuft/*': 1.0, 'reeds/*': 1.5, 'mushroom/*': 1.0},
          'interactive': {'obj/boulder': 'blocked', 'obj/rock_cluster': 'blocked', 'obj/mound': 1.6, 'obj/log': 1.3, 'obj/thicket': 2.0, 'obj/mud_pit': 2.2}}
    json.dump(P_, open(f'{OUT}/pathing_v3.json', 'w'), indent=1)
    INDEX['pathing_v3'] = 'v3: terrain/prop/object movement costs for path-finding (JSON)'


if __name__ == '__main__':
    st, sj, bu, bj, te, tj, pr, pj = build_improved()
    build_structure_variants(st, sj)
    build_fx_and_arch(pr, pj)
    fl, fj = build_flora(pr, pj)
    build_terrain_details(te, tj)
    build_weather_nav(te, tj)
    build_seasons({'terrain': (te, tj), 'props': (pr, pj), 'flora': (fl, fj)})
    pathing_json()
    json.dump(INDEX, open(f'{OUT}/index.json', 'w'), indent=1, ensure_ascii=False)
    print('done')
