class_name MapRenderer
extends Node2D
## Рендер процедурной локации: карта собирается попиксельно из атласов
## pixel_kit (terrain/props/structures/buildings) в один статичный Image → одна
## текстура на весь тайлсет. Вода анимируется поверх (4 кадра).
## Старая статичная карта castle_map_wood.png полностью удалена.

const TILE_SIZE := 32.0
const KIT_ROOT := "res://assets_improved/pixel_kit_v3/atlases"
const RESIDENTIAL_HOUSE_ROOT := \
		"res://assets_improved/pixel_native/structures/houses"
const RESIDENTIAL_ROOF_TILESET_ROOT := \
		"res://assets_improved/pixel_native/structures/houses/roof_tileset"
const RESIDENTIAL_HOUSE_SPRITES := [
	"house_diamond_1x",
	"house_chamfer_1x",
	"house_diagonal_fwd_1x",
	"house_diagonal_back_1x",
]
const RESIDENTIAL_ROOF_TILESET_SPRITES := [
	"L_corner_ES", "L_corner_NE", "L_corner_SW", "L_corner_WN",
	"T_junction_open_E", "T_junction_open_N", "T_junction_open_S",
	"T_junction_open_W", "cross_junction",
	"prop_chimney", "prop_dormer", "prop_vent_turret",
]
const PixelThemeScript = preload("res://scripts/pixel_art_theme.gd")
const FortificationSystem = preload("res://scripts/worldgen/fortification_system.gd")
const CELL := 16
const WALL_RENDER_SCALE := 0.5
const TOWER_WALL_OUTSET_PIXELS := 3
const FOG_FADE_RADIUS_CELLS := 9 # Fades to full opacity about half a tower beyond it.
const FOG_EDGE_ALPHA := 0.12
const FOG_FULL_ALPHA := 0.96
const SIEGE_LADDER_SHADER = preload("res://scripts/siege_ladder.gdshader")
const LADDER_APPROACH_OFFSET := 4.0
const LADDER_SHADOW_OFFSET := Vector2(8.0, 10.0)
const LADDER_SHADOW_BASE_OFFSET := 4.0
const LADDER_SHADOW_ANGLE := 0.12
const LADDER_SHADOW_SCALE := Vector2(0.9, 0.55)
const LADDER_Z_INDEX := -5
const LADDER_SHADOW_Z_INDEX := -9

var map_sprite: Sprite2D
var water_overlay_sprite: Sprite2D
var gate_overlay: Sprite2D
var inner_gate_overlay: Sprite2D
var navigation_debug_overlay: Sprite2D
var fortification_layer: Node2D
var siege_ladder_layer: Node2D
var fog_overlay: Sprite2D
var terrain_atlas_image: Image
var water_overlay_image: Image
var water_overlay_texture: ImageTexture
var world_map: WorldMap
var siege_ladders: Dictionary = {}
var climb_occupants: Dictionary = {}

var frames: Dictionary = {}          # ключ кадра -> Rect2 (по всем атласам)
var atlas_textures: Dictionary = {}  # atlas name -> Texture2D
var residential_roof_images: Dictionary = {}
var residential_roof_modules: Array[Image] = []
var residential_roof_tileset_images: Dictionary = {}
var blob_lookup: Array = []          # маска 256 -> индекс 0..46
var water_cells: Array[Vector2i] = []
var water_blob_indices: Array[int] = []
var water_frame := 0
var anim_timer := 0.0
var map_width := 0
var map_height := 0
var navigation_debug_enabled := false
var navigation_debug_revision := -1
var navigation_debug_gate_open := true
var siege_ladder_material: ShaderMaterial
var residential_roof_assets_loaded := false


func setup(p_width: int, p_height: int) -> void:
	if world_map != null \
			and world_map.fortifications_changed.is_connected(_on_fortifications_changed):
		world_map.fortifications_changed.disconnect(_on_fortifications_changed)
	map_width = p_width
	map_height = p_height
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	map_sprite = get_node("MapSprite") as Sprite2D
	water_overlay_sprite = get_node("WaterOverlay") as Sprite2D
	gate_overlay = get_node("GateOverlay") as Sprite2D
	inner_gate_overlay = get_node("InnerGateOverlay") as Sprite2D
	fortification_layer = get_node("FortificationLayer") as Node2D
	siege_ladder_layer = get_node("SiegeLadders") as Node2D
	_get_siege_ladder_material()
	_ensure_navigation_debug_overlay()
	set_process_unhandled_key_input(true)
	for ladder in siege_ladder_layer.get_children():
		ladder.free()
	siege_ladders.clear()
	climb_occupants.clear()
	world_map = null
	var parent := get_parent()
	if parent != null:
		var candidate: Variant = parent.get("world_map")
		if candidate is WorldMap:
			world_map = candidate
	if world_map == null:
		push_warning("MapRenderer: рядом нет WorldMap — карта не нарисована")
		return
	world_map.fortifications_changed.connect(_on_fortifications_changed)
	_load_atlases()
	water_frame = 0
	anim_timer = 0.0
	_render_static()
	_render_fog_of_war()
	_update_navigation_debug_overlay(true)


func add_siege_ladder(cell: Vector2i,
		approach_cell: Vector2i = Vector2i.ZERO) -> void:
	if world_map == null or siege_ladders.has(cell):
		return
	if not world_map.is_wall_climb_cell(cell):
		return
	var approach_direction := Vector2(approach_cell - cell)
	if approach_direction.length_squared() <= 0.0:
		approach_direction = Vector2.DOWN
	else:
		approach_direction = approach_direction.normalized()
	var inward_direction := -approach_direction
	var ladder := Sprite2D.new()
	ladder.name = "Ladder_%d_%d" % [cell.x, cell.y]
	ladder.texture = PixelThemeScript.frame_texture(&"siege", "ladder")
	ladder.position = world_map.to_world(cell) \
			+ approach_direction * LADDER_APPROACH_OFFSET
	ladder.rotation = inward_direction.angle() + PI * 0.5
	ladder.z_index = LADDER_Z_INDEX
	ladder.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ladder.material = _get_siege_ladder_material()

	var shadow := Sprite2D.new()
	shadow.name = "LadderShadow_%d_%d" % [cell.x, cell.y]
	shadow.texture = ladder.texture
	shadow.position = ladder.position + LADDER_SHADOW_OFFSET \
			+ approach_direction * LADDER_SHADOW_BASE_OFFSET
	shadow.rotation = ladder.rotation + LADDER_SHADOW_ANGLE
	shadow.scale = LADDER_SHADOW_SCALE
	shadow.modulate = Color(0.0, 0.0, 0.0, 0.35)
	shadow.z_index = LADDER_SHADOW_Z_INDEX
	shadow.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	shadow.material = _get_siege_ladder_material()
	siege_ladder_layer.add_child(shadow)
	siege_ladder_layer.add_child(ladder)
	siege_ladders[cell] = ladder


func _get_siege_ladder_material() -> ShaderMaterial:
	if siege_ladder_material == null:
		siege_ladder_material = ShaderMaterial.new()
		siege_ladder_material.shader = SIEGE_LADDER_SHADER
	return siege_ladder_material


func try_claim_climb_cell(cell: Vector2i, unit: BattleUnit) -> bool:
	if world_map == null or unit == null:
		return false
	if not world_map.is_tower_climb_cell(cell) \
			and (not world_map.is_wall_climb_cell(cell) or not siege_ladders.has(cell)):
		return false
	if is_climb_cell_busy(cell, unit):
		return false
	climb_occupants[cell] = unit
	return true


func is_climb_cell_busy(cell: Vector2i, unit: BattleUnit = null) -> bool:
	var occupant := climb_occupants.get(cell) as BattleUnit
	if world_map == null or not is_instance_valid(occupant) or occupant == unit \
			or occupant.v2_dying >= 0.0:
		return false
	var still_on_entry := occupant.on_wall \
			and occupant.global_position.distance_to(world_map.to_world(cell)) <= 16.0
	return occupant.climbing_wall or still_on_entry


func release_climb_cell(cell: Vector2i, unit: BattleUnit) -> void:
	if climb_occupants.get(cell) == unit:
		climb_occupants.erase(cell)


func set_selected_gatehouse(index: int) -> void:
	if fortification_layer != null \
			and fortification_layer.has_method("set_selected_gatehouse"):
		fortification_layer.call("set_selected_gatehouse", index)


func _load_atlases() -> void:
	frames.clear()
	atlas_textures.clear()
	blob_lookup.clear()
	for atlas_name in ["terrain", "terrain_details", "props", "city_props",
			"structures", "buildings", "flora"]:
		var texture_path := "%s/%s.png" % [KIT_ROOT, atlas_name]
		var json_path := "%s/%s.json" % [KIT_ROOT, atlas_name]
		if not ResourceLoader.exists(texture_path) or not FileAccess.file_exists(json_path):
			push_warning("MapRenderer: нет атласа %s" % atlas_name)
			continue
		atlas_textures[atlas_name] = load(texture_path)
		var file := FileAccess.open(json_path, FileAccess.READ)
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		file.close()
		if typeof(parsed) != TYPE_DICTIONARY:
			continue
		var atlas_frames: Dictionary = parsed.get("frames", {})
		for key in atlas_frames:
			var f: Dictionary = atlas_frames[key].get("frame", {})
			frames[str(key)] = Rect2(float(f.get("x", 0)), float(f.get("y", 0)),
					float(f.get("w", 0)), float(f.get("h", 0)))
	_load_residential_roof_assets()
	var terrain_json := "%s/terrain.json" % KIT_ROOT
	if FileAccess.file_exists(terrain_json):
		var file := FileAccess.open(terrain_json, FileAccess.READ)
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		file.close()
		if typeof(parsed) == TYPE_DICTIONARY:
			blob_lookup = parsed.get("meta", {}).get("blob", {}).get("lookup_256_to_index", [])


func _load_residential_roof_assets() -> void:
	if residential_roof_assets_loaded:
		return
	for sprite_key in RESIDENTIAL_HOUSE_SPRITES:
		var image := _load_residential_roof_image("%s/%s.png" % [
				RESIDENTIAL_HOUSE_ROOT, sprite_key])
		if image == null:
			return
		residential_roof_images[sprite_key] = image
	var modules := _load_residential_roof_image(
			"%s/roof_modules_new_1x.png" % RESIDENTIAL_HOUSE_ROOT)
	if modules == null:
		return
	if modules.get_width() != 768 or modules.get_height() != 192:
		push_error("MapRenderer: неожиданный размер roof_modules_new_1x.png")
		return
	for module_index in 3:
		residential_roof_modules.append(modules.get_region(Rect2i(
				module_index * 256, 0, 256, 192)))
	residential_roof_images["roof_modules_new_1x"] = modules
	for sprite_key in RESIDENTIAL_ROOF_TILESET_SPRITES:
		var image := _load_residential_roof_image("%s/%s.png" % [
				RESIDENTIAL_ROOF_TILESET_ROOT, sprite_key])
		if image == null:
			return
		residential_roof_tileset_images[sprite_key] = image
	residential_roof_assets_loaded = true


func _load_residential_roof_image(path: String) -> Image:
	if not ResourceLoader.exists(path):
		push_error("MapRenderer: отсутствует текстура жилого дома %s" % path)
		return null
	var texture := load(path) as Texture2D
	if texture == null:
		push_error("MapRenderer: не удалось загрузить текстуру жилого дома %s" % path)
		return null
	var image := texture.get_image()
	if image == null:
		push_error("MapRenderer: текстура жилого дома не содержит Image: %s" % path)
		return null
	if image.is_compressed():
		var error := image.decompress()
		if error != OK:
			push_error("MapRenderer: не удалось распаковать текстуру жилого дома %s" % path)
			return null
	return image


func _render_static() -> void:
	water_cells.clear()
	water_blob_indices.clear()
	var terrain_img := _atlas_image("terrain")
	terrain_atlas_image = terrain_img
	var terrain_details_img := _atlas_image("terrain_details")
	var props_img := _atlas_image("props")
	var city_props_img := _atlas_image("city_props")
	var flora_img := _atlas_image("flora")
	var structures_img := _atlas_image("structures")
	var buildings_img := _atlas_image("buildings")
	if terrain_img == null:
		return
	var img := Image.create_empty(map_width * CELL, map_height * CELL, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = world_map.seed_value + 777
	var detail_rng := RandomNumberGenerator.new()
	detail_rng.seed = world_map.seed_value + 991
	for y in map_height:
		for x in map_width:
			_blit_cell(img, terrain_img, terrain_details_img, structures_img,
					rng, detail_rng, x, y)
	_blit_water_edge_reeds(img, flora_img, rng)
	if structures_img != null:
		_blit_walls_and_castle(img, structures_img, buildings_img)
	if props_img != null:
		_blit_props(img, props_img, city_props_img)
	for cell in water_cells:
		water_blob_indices.append(_blob_index(cell, &"water"))
	if water_overlay_image != null:
		water_overlay_image.fill(Color.TRANSPARENT)
	var tex := ImageTexture.create_from_image(img)
	map_sprite.texture = tex
	map_sprite.centered = false
	map_sprite.scale = Vector2(TILE_SIZE / float(CELL), TILE_SIZE / float(CELL))
	map_sprite.z_index = -10
	map_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_update_water_overlay()
	if fortification_layer != null:
		fortification_layer.call("configure", world_map,
				atlas_textures.get("structures"), frames)


func refresh_fortifications() -> void:
	if world_map == null:
		return
	_render_static()
	_update_navigation_debug_overlay(true)


func _on_fortifications_changed() -> void:
	refresh_fortifications()


func _render_fog_of_war() -> void:
	var image := Image.create_empty(map_width, map_height, false, Image.FORMAT_RGBA8)
	var fog_color := Color(0.015, 0.02, 0.035)
	var clear_color := Color(0.0, 0.0, 0.0, 0.0)
	var fog_alphas := PackedFloat32Array()
	fog_alphas.resize(map_width * map_height)
	fog_alphas.fill(FOG_FULL_ALPHA)
	for y in map_height:
		for x in map_width:
			if world_map.castle_contains_cell(Vector2i(x, y)):
				fog_alphas[y * map_width + x] = 0.0
	for wall_cell in world_map.castle_wall_cells():
		for dy in range(-FOG_FADE_RADIUS_CELLS, FOG_FADE_RADIUS_CELLS + 1):
			for dx in range(-FOG_FADE_RADIUS_CELLS, FOG_FADE_RADIUS_CELLS + 1):
				var distance_squared := dx * dx + dy * dy
				if distance_squared >= FOG_FADE_RADIUS_CELLS * FOG_FADE_RADIUS_CELLS:
					continue
				var cell := wall_cell + Vector2i(dx, dy)
				if cell.x < 0 or cell.y < 0 or cell.x >= map_width or cell.y >= map_height:
					continue
				var index := cell.y * map_width + cell.x
				fog_alphas[index] = minf(fog_alphas[index],
						_fog_alpha_for_distance_squared(distance_squared))
	for y in map_height:
		for x in map_width:
			var alpha := fog_alphas[y * map_width + x]
			image.set_pixel(x, y, clear_color if alpha <= 0.0 else Color(
					fog_color.r, fog_color.g, fog_color.b, alpha))
	if fog_overlay == null:
		fog_overlay = Sprite2D.new()
		fog_overlay.name = "FogOfWar"
		fog_overlay.centered = false
		fog_overlay.z_index = 100
		fog_overlay.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(fog_overlay)
	fog_overlay.texture = ImageTexture.create_from_image(image)
	fog_overlay.scale = Vector2(TILE_SIZE, TILE_SIZE)
	fog_overlay.visible = true


func _fog_alpha_for_distance_squared(distance_squared: int) -> float:
	if distance_squared >= FOG_FADE_RADIUS_CELLS * FOG_FADE_RADIUS_CELLS:
		return FOG_FULL_ALPHA
	var distance_ratio := clampf(
			sqrt(float(distance_squared)) / float(FOG_FADE_RADIUS_CELLS),
			0.0, 1.0)
	var smooth_ratio := distance_ratio * distance_ratio * (3.0 - 2.0 * distance_ratio)
	return lerpf(FOG_EDGE_ALPHA, FOG_FULL_ALPHA, smooth_ratio)


func reveal_entire_map() -> void:
	if fog_overlay != null:
		fog_overlay.visible = false


func _atlas_image(atlas_name: String) -> Image:
	if not atlas_textures.has(atlas_name):
		return null
	var image: Image = (atlas_textures[atlas_name] as Texture2D).get_image()
	if image != null and image.is_compressed():
		image.decompress()
	return image


func _blit_cell(img: Image, terrain_img: Image, details_img: Image,
		structures_img: Image, rng: RandomNumberGenerator,
		detail_rng: RandomNumberGenerator, x: int, y: int) -> void:
	var tile: int = world_map.get_tile(x, y)
	var dst := Vector2i(x * CELL, y * CELL)
	var moisture := _moisture_at(x, y)
	var inside_castle := world_map.castle_contains_cell(Vector2i(x, y))
	var cell := Vector2i(x, y)
	if world_map.castle_plaza_cells.has(cell):
		if world_map.castle_plaza_paved_cells.has(cell):
			var plaza_variant := rng.randi_range(0, 2)
			_blit_cell_key(img, terrain_img, "ground/flagstone/%d" % plaza_variant, dst)
		elif tile in [WorldMap.Tile.ROAD, WorldMap.Tile.GATE]:
			var trampled_variant := rng.randi_range(0, 3)
			var trampled_key := "ground/grass_trampled/%d" % trampled_variant
			if not frames.has(trampled_key):
				trampled_key = "ground/grass/%d" % trampled_variant
			_blit_ground_key(img, terrain_img, details_img, trampled_key, dst)
			_blit_blob(img, terrain_img, "auto/dirt_on_grass", &"dirt", x, y, dst)
		else:
			var grass_variant := rng.randi_range(0, 3)
			_blit_cell_key(img, terrain_img, "ground/grass/%d" % grass_variant, dst)
		return
	# В атласе у каждой поверхности 3-4 кадра-варианта: ключ обязателен с /N.
	var ground_variant := rng.randi_range(0, 3)
	var wood_variant := rng.randi_range(0, 2)
	var grass_key := "ground/grass/%d" % ground_variant
	if moisture >= 0.60 and frames.has("ground/grass_wet/%d" % ground_variant):
		grass_key = "ground/grass_wet/%d" % ground_variant
	var trampled_key := "ground/grass_trampled/%d" % ground_variant
	if not frames.has(trampled_key):
		trampled_key = grass_key
	if inside_castle and not WorldMap.is_water_tile(tile) \
			and tile != WorldMap.Tile.BRIDGE:
		if tile in [WorldMap.Tile.ROAD, WorldMap.Tile.GATE]:
			_blit_ground_key(img, terrain_img, details_img, trampled_key, dst)
			_blit_blob(img, terrain_img, "auto/dirt_on_grass", &"dirt", x, y, dst)
		else:
			_blit_cell_key(img, terrain_img, "ground/grass/%d" % ground_variant, dst)
		return
	match tile:
		WorldMap.Tile.DRY_GRASS:
			_blit_cell_key(img, terrain_img, "ground/dry_grass/%d" % ground_variant, dst)
			_blit_decal(img, terrain_img, rng, dst)
		WorldMap.Tile.FOREST:
			_blit_cell_key(img, terrain_img, "ground/forest_floor/%d" % ground_variant, dst)
		WorldMap.Tile.DIRT:
			_blit_ground_key(img, terrain_img, details_img, grass_key, dst)
			_blit_blob(img, terrain_img, "auto/dirt_on_grass", &"dirt", x, y, dst)
		WorldMap.Tile.SAND:
			var sand_key := grass_key
			var wet_sand_key := "ground/sand_wet/%d" % (ground_variant % 2)
			if moisture >= 0.55 and frames.has(wet_sand_key):
				sand_key = wet_sand_key
			_blit_ground_key(img, terrain_img, details_img, sand_key, dst)
			_blit_blob(img, terrain_img, "auto/sand_on_grass", &"sand", x, y, dst)
		WorldMap.Tile.ROAD, WorldMap.Tile.GATE:
			_blit_ground_key(img, terrain_img, details_img, trampled_key, dst)
			_blit_blob(img, terrain_img, "auto/dirt_on_grass", &"dirt", x, y, dst)
		WorldMap.Tile.COURTYARD, WorldMap.Tile.KEEP:
			_blit_cell_key(img, terrain_img, grass_key, dst)
		WorldMap.Tile.BRIDGE:
			_blit_ground_key(img, terrain_img, details_img, grass_key, dst)
			var bridge_key := _bridge_key_for_cell(x, y)
			if structures_img != null and frames.has(bridge_key):
				var bridge_frame: Rect2 = frames[bridge_key]
				var bridge_offset := Vector2i(
						roundi((CELL - bridge_frame.size.x) * 0.5),
						roundi((CELL - bridge_frame.size.y) * 0.5))
				_safe_blit(img, structures_img, bridge_frame, dst + bridge_offset)
			else:
				_blit_cell_key(img, terrain_img, "ground/woodfloor/%d" % wood_variant, dst)
		WorldMap.Tile.FIELD:
			var field_key := "ground/dirt/%d" % ground_variant
			if moisture >= 0.72 and frames.has("ground/dirt_mud/%d" % ground_variant):
				field_key = "ground/dirt_mud/%d" % ground_variant
			_blit_ground_key(img, terrain_img, details_img, field_key, dst)
		WorldMap.Tile.BUILDING:
			# Основание под готовым спрайтом здания.
			_blit_ground_key(img, terrain_img, details_img, grass_key, dst)
		WorldMap.Tile.PALISADE:
			# Ограда города: трава-земля, сами колья — в structures-проходе.
			_blit_ground_key(img, terrain_img, details_img, grass_key, dst)
			_blit_decal(img, terrain_img, rng, dst)
		WorldMap.Tile.WATER, WorldMap.Tile.SHALLOW_WATER, WorldMap.Tile.DEEP_WATER:
			_blit_ground_key(img, terrain_img, details_img, grass_key, dst)
			water_cells.append(Vector2i(x, y))
		_:
			_blit_ground_key(img, terrain_img, details_img, grass_key, dst)
			_blit_decal(img, terrain_img, rng, dst)
	if details_img != null:
		var detail_key := _surface_detail_key(tile, moisture, detail_rng)
		if not detail_key.is_empty():
			_blit_cell_key(img, details_img, detail_key, dst)


func _blit_ground_key(img: Image, terrain_img: Image, details_img: Image,
		key: String, dst: Vector2i) -> void:
	var source := terrain_img
	if key.begins_with("ground/grass_wet/") or key.begins_with("ground/grass_trampled/") \
			or key.begins_with("ground/dirt_mud/") or key.begins_with("ground/sand_wet/"):
		if details_img != null:
			source = details_img
	_blit_cell_key(img, source, key, dst)


func _moisture_at(x: int, y: int) -> float:
	if y < 0 or y >= world_map.moisture.size():
		return 0.5
	var row: Array = world_map.moisture[y]
	if x < 0 or x >= row.size():
		return 0.5
	return float(row[x])


func _surface_detail_key(tile: int, moisture: float,
		rng: RandomNumberGenerator) -> String:
	var roll := rng.randf()
	match tile:
		WorldMap.Tile.DRY_GRASS:
			if roll < 0.14:
				return "decal/crack/%d" % rng.randi_range(0, 3)
		WorldMap.Tile.DIRT:
			if moisture >= 0.84 and roll < 0.16:
				return ""
			if roll < 0.12:
				return "decal/wet_spot/%d" % rng.randi_range(0, 1)
		WorldMap.Tile.SAND:
			if moisture >= 0.55 and roll < 0.10:
				return "decal/wet_spot/%d" % rng.randi_range(0, 1)
		WorldMap.Tile.ROAD:
			if roll < 0.24:
				return "decal/ruts/%d" % rng.randi_range(0, 1)
			if roll < 0.34:
				return "decal/footprints/%d" % rng.randi_range(0, 1)
	return ""


func _bridge_key_for_cell(x: int, y: int) -> String:
	var horizontal_road := world_map.get_tile(x - 1, y) in [WorldMap.Tile.ROAD,
			WorldMap.Tile.GATE] or world_map.get_tile(x + 1, y) in [
			WorldMap.Tile.ROAD, WorldMap.Tile.GATE]
	if horizontal_road:
		return "bridge/0"
	var vertical_road := world_map.get_tile(x, y - 1) in [WorldMap.Tile.ROAD,
			WorldMap.Tile.GATE] or world_map.get_tile(x, y + 1) in [
			WorldMap.Tile.ROAD, WorldMap.Tile.GATE]
	if vertical_road:
		return "bridge/1"
	var vertical_water := int(WorldMap.is_water_tile(world_map.get_tile(x, y - 1))) \
			+ int(WorldMap.is_water_tile(world_map.get_tile(x, y + 1)))
	var horizontal_water := int(WorldMap.is_water_tile(world_map.get_tile(x - 1, y))) \
			+ int(WorldMap.is_water_tile(world_map.get_tile(x + 1, y)))
	return "bridge/0" if vertical_water >= horizontal_water else "bridge/1"


func _blit_water_edge_reeds(img: Image, flora_img: Image,
		rng: RandomNumberGenerator) -> void:
	if flora_img == null or not frames.has("reeds/0"):
		return
	var blocked_tiles: Array[int] = [
		WorldMap.Tile.ROAD, WorldMap.Tile.GATE, WorldMap.Tile.BRIDGE,
		WorldMap.Tile.BUILDING, WorldMap.Tile.WALL, WorldMap.Tile.PALISADE,
	]
	for y in map_height:
		for x in map_width:
			var tile: int = world_map.get_tile(x, y)
			if WorldMap.is_water_tile(tile) or tile in blocked_tiles \
					or world_map.castle_contains_cell(Vector2i(x, y)):
				continue
			var touches_water := WorldMap.is_water_tile(world_map.get_tile(x - 1, y)) \
					or WorldMap.is_water_tile(world_map.get_tile(x + 1, y)) \
					or WorldMap.is_water_tile(world_map.get_tile(x, y - 1)) \
					or WorldMap.is_water_tile(world_map.get_tile(x, y + 1))
			if not touches_water or rng.randf() >= 0.22:
				continue
			var key := "reeds/%d" % rng.randi_range(0, 1)
			var reed_frame: Rect2 = frames[key]
			var dst := Vector2i(
					x * CELL + roundi((CELL - reed_frame.size.x) * 0.5),
					(y + 1) * CELL - int(reed_frame.size.y))
			_safe_blit(img, flora_img, reed_frame, dst)


func _blit_decal(img: Image, terrain_img: Image, rng: RandomNumberGenerator, dst: Vector2i) -> void:
	var roll := rng.randf()
	var key := ""
	if roll < 0.05:
		key = "decal/tuft/%d" % rng.randi_range(0, 3)
	elif roll < 0.08:
		return
	elif roll < 0.10:
		var flowers := ["decal/flowers_red/%d", "decal/flowers_white/%d", "decal/flowers_yellow/%d"]
		key = str(flowers[rng.randi_range(0, 2)]) % rng.randi_range(0, 3)
	if not key.is_empty():
		_blit_cell_key(img, terrain_img, key, dst)


func _blit_walls_and_castle(img: Image, structures_img: Image,
		buildings_img: Image) -> void:
	var perimeter_cells: Dictionary = {}
	for cell in world_map.castle_wall_cells():
		perimeter_cells[cell] = true
	# Стены: 4-битная маска (N=1 E=2 S=4 W=8) по соседям; палисад — своей маской.
	for y in map_height:
		for x in map_width:
			var tile: int = world_map.get_tile(x, y)
			if tile == WorldMap.Tile.WALL:
				var wall_cell := Vector2i(x, y)
				if not world_map.wall_segments.is_empty() \
						and (perimeter_cells.has(wall_cell) \
								or world_map.wall_geometry_cells.has(wall_cell)):
					continue
				var mask := 0
				if world_map.get_tile(x, y - 1) == WorldMap.Tile.WALL:
					mask += 1
				if world_map.get_tile(x + 1, y) == WorldMap.Tile.WALL:
					mask += 2
				if world_map.get_tile(x, y + 1) == WorldMap.Tile.WALL:
					mask += 4
				if world_map.get_tile(x - 1, y) == WorldMap.Tile.WALL:
					mask += 8
				var wall_family := "wall_exp_stone" \
						if world_map.fortification_level >= 2 else "wall_exp_wood"
				_blit_scaled_key(img, structures_img, "%s/%d" % [wall_family, mask],
						Vector2i(x * CELL, y * CELL), WALL_RENDER_SCALE)
			elif tile == WorldMap.Tile.PALISADE:
				var mask := 0
				if world_map.get_tile(x, y - 1) == WorldMap.Tile.PALISADE:
					mask += 1
				if world_map.get_tile(x + 1, y) == WorldMap.Tile.PALISADE:
					mask += 2
				if world_map.get_tile(x, y + 1) == WorldMap.Tile.PALISADE:
					mask += 4
				if world_map.get_tile(x - 1, y) == WorldMap.Tile.PALISADE:
					mask += 8
				_blit_key(img, structures_img, "palisade/%d" % mask, Vector2i(x * CELL, y * CELL))
	# Главные ворота рисуются геометрическим FortificationRenderer.
	var player_gates := {}
	var gate_groups: Array = [world_map.gate_cells, world_map.inner_gate_cells]
	for gate_group in gate_groups:
		for gate_cell in gate_group:
			player_gates[gate_cell] = true
	for y in map_height:
		for x in map_width:
			var gate_tile: int = world_map.get_tile(x, y)
			if gate_tile == WorldMap.Tile.GATE and not player_gates.has(Vector2i(x, y)):
				_blit_key(img, structures_img, "gate_palisade/open", Vector2i(x * CELL, y * CELL))
	# Особые здания берутся из buildings, крыши жилых домов — из pixel_native.
	for building in world_map.buildings:
		_blit_building_sprite(img, buildings_img, building)


func _tower_render_offset(cell: Vector2i, outer_wall_cells: Dictionary) -> Vector2i:
	if not outer_wall_cells.has(cell):
		return Vector2i.ZERO
	var outward := (Vector2(cell) - Vector2(world_map.castle_position)).normalized()
	return Vector2i(
			roundi(outward.x * TOWER_WALL_OUTSET_PIXELS),
			roundi(outward.y * TOWER_WALL_OUTSET_PIXELS))


func _blit_building_sprite(img: Image, buildings_img: Image,
		building: Dictionary) -> void:
	if bool(building.get("residence", false)):
		_blit_residential_house(img, building)
		return
	if buildings_img == null:
		push_error("MapRenderer: отсутствует атлас buildings")
		return
	var key := str(building.get("sprite_key", ""))
	if not frames.has(key):
		push_error("MapRenderer: в атласе buildings нет спрайта для здания %s: %s" % [
				str(building.get("kind", "unknown")), key])
		return
	var cell: Vector2i = building["cell"]
	_safe_blit(img, buildings_img, frames[key], Vector2i(cell.x * CELL, cell.y * CELL))


func _blit_residential_house(img: Image, building: Dictionary) -> void:
	var roof_sprite := str(building.get("roof_sprite", ""))
	var module_index := int(building.get("roof_module_index", -1))
	var source: Image
	if module_index >= 0:
		if module_index >= residential_roof_modules.size():
			push_error("MapRenderer: неверный индекс модуля крыши: %d" % module_index)
			return
		source = residential_roof_modules[module_index]
	else:
		source = residential_roof_images.get(roof_sprite) as Image
	if source == null:
		push_error("MapRenderer: отсутствует текстура жилого дома %s" % roof_sprite)
		return
	var cell: Vector2i = building["cell"]
	var footprint := Vector2i(int(building["w"]), int(building["h"])) * CELL
	var sprite_scale := float(building.get("sprite_scale", 1.0))
	if sprite_scale <= 0.0:
		push_error("MapRenderer: неверный масштаб жилого дома %s" % roof_sprite)
		return
	var fit_scale := minf(footprint.x / float(source.get_width()),
			footprint.y / float(source.get_height()))
	var draw_size := Vector2i(
			maxi(1, roundi(source.get_width() * fit_scale * sprite_scale)),
			maxi(1, roundi(source.get_height() * fit_scale * sprite_scale)))
	var destination := Vector2i(cell.x * CELL, cell.y * CELL) \
			+ (footprint - draw_size) / 2
	var resized := source.duplicate() as Image
	resized.resize(draw_size.x, draw_size.y, Image.INTERPOLATE_NEAREST)
	_safe_blit_image(img, resized, destination)
	var addon_key := str(building.get("roof_addon", ""))
	if not addon_key.is_empty():
		var addon := residential_roof_tileset_images.get(addon_key) as Image
		if addon == null:
			push_error("MapRenderer: отсутствует модуль крыши %s" % addon_key)
			return
		var addon_size := mini(CELL, maxi(1,
				floori(float(mini(draw_size.x, draw_size.y)) * 0.5)))
		var resized_addon := addon.duplicate() as Image
		resized_addon.resize(addon_size, addon_size, Image.INTERPOLATE_NEAREST)
		var anchor: Vector2i = building.get("roof_addon_anchor", Vector2i.ZERO)
		_safe_blit_image(img, resized_addon, _house_detail_position(
				destination, draw_size, Vector2i(addon_size, addon_size), anchor))
	var prop_key := str(building.get("roof_prop", ""))
	if not prop_key.is_empty():
		var prop := residential_roof_tileset_images.get(prop_key) as Image
		if prop == null:
			push_error("MapRenderer: отсутствует декор крыши %s" % prop_key)
			return
		var prop_size := maxi(4, roundi(CELL * 0.55))
		var resized_prop := prop.duplicate() as Image
		resized_prop.resize(prop_size, prop_size, Image.INTERPOLATE_NEAREST)
		var prop_anchor: Vector2i = building.get("roof_prop_anchor", Vector2i.ZERO)
		_safe_blit_image(img, resized_prop, _house_detail_position(
				destination, draw_size, Vector2i(prop_size, prop_size), prop_anchor))


func _house_detail_position(origin: Vector2i, roof_size: Vector2i,
		detail_size: Vector2i, anchor: Vector2i) -> Vector2i:
	var available := roof_size - detail_size
	return origin + Vector2i(
			roundi(available.x * (0.35 if anchor.x == 0 else 0.65)),
			roundi(available.y * (0.35 if anchor.y == 0 else 0.65)))


func _blit_props(img: Image, props_img: Image, city_props_img: Image) -> void:
	for prop in world_map.props:
		var cell: Vector2i = prop["cell"]
		var base_key: String = prop["kind"]
		var variant: int = int(prop.get("variant", 0))
		var key := "%s/%d" % [base_key, variant]
		if not frames.has(key):
			key = base_key
		if not frames.has(key):
			continue
		var source_img := props_img
		if base_key.begins_with("street/"):
			source_img = city_props_img
		if source_img == null:
			push_error("MapRenderer: нет атласа для декора %s" % base_key)
			continue
		var rect: Rect2 = frames[key]
		var dst: Vector2i
		if base_key == "street/fountain":
			dst = Vector2i(cell.x * CELL + int((CELL - rect.size.x) / 2.0),
					cell.y * CELL + int((CELL - rect.size.y) / 2.0))
		else:
			dst = Vector2i(cell.x * CELL + int((CELL - rect.size.x) / 2.0),
					cell.y * CELL + CELL - int(rect.size.y))
		# Тень под деревьями и большими объектами.
		if base_key.begins_with("tree/") and frames.has("shadow/medium"):
			var shadow: Rect2 = frames["shadow/medium"]
			_safe_blit(img, props_img, shadow, Vector2i(
					cell.x * CELL + int((CELL - shadow.size.x) / 2.0),
					cell.y * CELL + CELL - int(shadow.size.y)))
		_safe_blit(img, source_img, rect, dst)


func _blit_key(img: Image, src: Image, key: String, dst: Vector2i) -> void:
	if not frames.has(key):
		return
	_safe_blit(img, src, frames[key], dst)


func _blit_cell_key(img: Image, src: Image, key: String, dst: Vector2i) -> void:
	if src == null or not frames.has(key):
		return
	var frame: Rect2 = frames[key]
	var source := src.get_region(Rect2i(int(frame.position.x), int(frame.position.y),
			int(frame.size.x), int(frame.size.y)))
	if source.get_width() != CELL or source.get_height() != CELL:
		source.resize(CELL, CELL, Image.INTERPOLATE_NEAREST)
	img.blend_rect(source, Rect2i(Vector2i.ZERO, Vector2i(CELL, CELL)), dst)


func _blit_scaled_key(img: Image, src: Image, key: String,
		dst: Vector2i, scale: float) -> void:
	if not frames.has(key):
		return
	var frame: Rect2 = frames[key]
	var source := src.get_region(Rect2i(int(frame.position.x), int(frame.position.y),
			int(frame.size.x), int(frame.size.y)))
	var scaled_size := Vector2i(roundi(frame.size.x * scale),
			roundi(frame.size.y * scale))
	source.resize(scaled_size.x, scaled_size.y, Image.INTERPOLATE_NEAREST)
	var offset := Vector2i(roundi((CELL - scaled_size.x) * 0.5),
			roundi((CELL - scaled_size.y) * 0.5))
	img.blend_rect(source, Rect2i(Vector2i.ZERO, scaled_size), dst + offset)


## Блоб-автотайл (8 соседей): dirt/sand/flag поверх травы, вода — в overlay.
func _blit_blob(img: Image, terrain_img: Image, prefix: String, group: StringName,
		x: int, y: int, dst: Vector2i) -> void:
	var index := _blob_index(Vector2i(x, y), group)
	_blit_cell_key(img, terrain_img, "%s/%d" % [prefix, index], dst)


func _blob_index(cell: Vector2i, group: StringName) -> int:
	var mask := 0
	var offsets := [
		[Vector2i(0, -1), 1], [Vector2i(1, -1), 2], [Vector2i(1, 0), 4],
		[Vector2i(1, 1), 8], [Vector2i(0, 1), 16], [Vector2i(-1, 1), 32],
		[Vector2i(-1, 0), 64], [Vector2i(-1, -1), 128],
	]
	for pair in offsets:
		if _in_group(cell + pair[0], group):
			mask += int(pair[1])
	if mask >= 0 and mask < blob_lookup.size():
		return int(blob_lookup[mask])
	return 0


func _in_group(cell: Vector2i, group: StringName) -> bool:
	var tile := world_map.get_tile(cell.x, cell.y)
	match group:
		&"water":
			return WorldMap.is_water_tile(tile)
		&"dirt":
			return tile == WorldMap.Tile.DIRT or tile == WorldMap.Tile.ROAD \
					or tile == WorldMap.Tile.GATE
		&"sand":
			return tile == WorldMap.Tile.SAND
	return false


## blend_rect с ручной обрезкой — не падает на краях карты и уважает альфу.
func _safe_blit(img: Image, src: Image, rect: Rect2, dst: Vector2i) -> void:
	var src_rect := Rect2i(int(rect.position.x), int(rect.position.y),
			int(rect.size.x), int(rect.size.y))
	var left := maxi(dst.x, 0)
	var top := maxi(dst.y, 0)
	var right := mini(dst.x + src_rect.size.x, img.get_width())
	var bottom := mini(dst.y + src_rect.size.y, img.get_height())
	if right <= left or bottom <= top:
		return
	var clipped := Rect2i(src_rect.position + Vector2i(left - dst.x, top - dst.y),
			Vector2i(right - left, bottom - top))
	img.blend_rect(src, clipped, Vector2i(left, top))


func _safe_blit_image(img: Image, source: Image, dst: Vector2i) -> void:
	var left := maxi(dst.x, 0)
	var top := maxi(dst.y, 0)
	var right := mini(dst.x + source.get_width(), img.get_width())
	var bottom := mini(dst.y + source.get_height(), img.get_height())
	if right <= left or bottom <= top:
		return
	var source_rect := Rect2i(Vector2i(left - dst.x, top - dst.y),
			Vector2i(right - left, bottom - top))
	img.blend_rect(source, source_rect, Vector2i(left, top))


## ---------- Анимация воды ----------

func _process(delta: float) -> void:
	if not water_cells.is_empty():
		anim_timer += delta
		if anim_timer >= 0.28:
			anim_timer = 0.0
			water_frame = (water_frame + 1) % 4
			_update_water_overlay()
	if navigation_debug_enabled:
		_update_navigation_debug_overlay()


func _update_water_overlay() -> void:
	if water_cells.is_empty() or terrain_atlas_image == null:
		water_overlay_sprite.visible = false
		return
	if water_overlay_image == null \
			or water_overlay_image.get_width() != map_width * CELL \
			or water_overlay_image.get_height() != map_height * CELL:
		water_overlay_image = Image.create_empty(
				map_width * CELL, map_height * CELL, false, Image.FORMAT_RGBA8)
		water_overlay_texture = ImageTexture.create_from_image(water_overlay_image)
		water_overlay_sprite.texture = water_overlay_texture
	for water_index in water_cells.size():
		var cell: Vector2i = water_cells[water_index]
		var index := water_blob_indices[water_index]
		var key := "auto/water_on_grass/%d/f%d" % [index, water_frame]
		var destination := Vector2i(cell.x * CELL, cell.y * CELL)
		water_overlay_image.fill_rect(
				Rect2i(destination, Vector2i(CELL, CELL)), Color.TRANSPARENT)
		if not frames.has(key):
			continue
		var rect: Rect2 = frames[key]
		_safe_blit(water_overlay_image, terrain_atlas_image, rect, destination)
	water_overlay_texture.update(water_overlay_image)
	water_overlay_sprite.centered = false
	water_overlay_sprite.scale = Vector2(TILE_SIZE / float(CELL),
			TILE_SIZE / float(CELL))
	water_overlay_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	water_overlay_sprite.visible = true


## ---------- Ворота: закрытые створки поверх карты ----------

func set_gate_closed(closed: bool) -> void:
	if world_map == null or world_map.gate_cells.is_empty():
		return
	FortificationSystem.set_gates_open(world_map, not closed)
	gate_overlay.visible = false
	inner_gate_overlay.visible = false
	if fortification_layer != null:
		fortification_layer.call("refresh")
	_update_navigation_debug_overlay(true)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo \
			or event.keycode != KEY_F8:
		return
	navigation_debug_enabled = not navigation_debug_enabled
	if navigation_debug_overlay != null:
		navigation_debug_overlay.visible = navigation_debug_enabled
	_update_navigation_debug_overlay(true)
	get_viewport().set_input_as_handled()


func _ensure_navigation_debug_overlay() -> void:
	if navigation_debug_overlay != null:
		return
	navigation_debug_overlay = Sprite2D.new()
	navigation_debug_overlay.name = "NavigationDebug"
	navigation_debug_overlay.centered = false
	navigation_debug_overlay.z_index = 110
	navigation_debug_overlay.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	navigation_debug_overlay.visible = false
	add_child(navigation_debug_overlay)


func _update_navigation_debug_overlay(force: bool = false) -> void:
	if not navigation_debug_enabled or world_map == null \
			or navigation_debug_overlay == null:
		return
	if not force and navigation_debug_revision == world_map.navigation_revision \
			and navigation_debug_gate_open == world_map.gates_open:
		return
	var size := world_map.navigation_size()
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y in range(size.y):
		for x in range(size.x):
			var cell := Vector2i(x, y)
			var walkable := world_map.is_navigation_position_passable(
					world_map.navigation_world(cell),
					WorldMap.NAVIGATION_PATH_CLEARANCE_RADIUS,
					world_map.gates_open)
			var color := Color(0.12, 0.85, 0.2, 0.48) if walkable \
					else Color(0.95, 0.12, 0.1, 0.58)
			image.set_pixel(x, y, color)
	navigation_debug_overlay.texture = ImageTexture.create_from_image(image)
	navigation_debug_overlay.position = Vector2.ZERO
	navigation_debug_overlay.scale = Vector2.ONE * WorldMap.NAV_CELL_SIZE
	navigation_debug_overlay.visible = true
	navigation_debug_revision = world_map.navigation_revision
	navigation_debug_gate_open = world_map.gates_open


## ---------- Осадные машины / бывшие здания ----------

func add_siege_equipment(wave: int, p_width: int, p_height: int) -> void:
	var names := ["Ram", "SiegeTower", "Catapult", "Trebuchet"]
	var root := get_node("SiegeEquipment")
	for node in root.get_children():
		(node as Sprite2D).visible = false
	var equipment := [
		["ram/0", Vector2(p_width * TILE_SIZE * 0.42, 70.0)],
		["siege_tower/red", Vector2(p_width * TILE_SIZE * 0.58, 95.0)],
	]
	if wave >= 2:
		equipment.append(["catapult/0", Vector2(90.0, p_height * TILE_SIZE * 0.25)])
	if wave >= 4:
		equipment.append(["trebuchet/0",
				Vector2(p_width * TILE_SIZE - 110.0, p_height * TILE_SIZE * 0.28)])
	for index in equipment.size():
		var item: Array = equipment[index]
		var sprite := root.get_node(names[index]) as Sprite2D
		if sprite.texture == null:
			sprite.texture = PixelThemeScript.frame_texture(&"siege", str(item[0]))
		sprite.position = item[1]
		sprite.scale = Vector2(0.9, 0.9)
		sprite.z_index = 1
		sprite.visible = true
