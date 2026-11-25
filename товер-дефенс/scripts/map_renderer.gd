class_name MapRenderer
extends Node2D
## Рендер процедурной локации: карта собирается попиксельно из атласов
## pixel_kit (terrain/props/structures) в один статичный Image → одна
## текстура на весь тайлсет. Вода анимируется поверх (4 кадра).
## Старая статичная карта castle_map_wood.png полностью удалена.

const TILE_SIZE := 32.0
const KIT_ROOT := "res://assets_improved/pixel_kit"
const SIEGE_ROOT := "res://assets_improved/pixel_native/siege"
const CELL := 16

var map_sprite: Sprite2D
var siege_nodes: Array[Sprite2D] = []
var gate_overlay: Sprite2D
var world_map: WorldMap

var frames: Dictionary = {}          # ключ кадра -> Rect2 (по всем атласам)
var atlas_textures: Dictionary = {}  # "terrain"/"props"/"structures" -> Texture2D
var blob_lookup: Array = []          # маска 256 -> индекс 0..46
var water_cells: Array[Vector2i] = []
var water_frame := 0
var anim_timer := 0.0
var map_width := 0
var map_height := 0


func setup(p_width: int, p_height: int) -> void:
	map_width = p_width
	map_height = p_height
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_clear_nodes(siege_nodes)
	world_map = null
	var parent := get_parent()
	if parent != null:
		var candidate: Variant = parent.get("world_map")
		if candidate is WorldMap:
			world_map = candidate
	if world_map == null:
		push_warning("MapRenderer: рядом нет WorldMap — карта не нарисована")
		return
	_load_atlases()
	_render_static()
	water_frame = 0
	anim_timer = 0.0
	queue_redraw()


func _load_atlases() -> void:
	frames.clear()
	atlas_textures.clear()
	blob_lookup.clear()
	for atlas_name in ["terrain", "props", "structures"]:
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
	var terrain_json := "%s/terrain.json" % KIT_ROOT
	if FileAccess.file_exists(terrain_json):
		var file := FileAccess.open(terrain_json, FileAccess.READ)
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		file.close()
		if typeof(parsed) == TYPE_DICTIONARY:
			blob_lookup = parsed.get("meta", {}).get("blob", {}).get("lookup_256_to_index", [])


func _render_static() -> void:
	water_cells.clear()
	var terrain_img := _atlas_image("terrain")
	var props_img := _atlas_image("props")
	var structures_img := _atlas_image("structures")
	if terrain_img == null:
		return
	var img := Image.create_empty(map_width * CELL, map_height * CELL, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = world_map.seed_value + 777
	for y in map_height:
		for x in map_width:
			_blit_cell(img, terrain_img, rng, x, y)
	if structures_img != null:
		_blit_walls_and_castle(img, structures_img)
	if props_img != null:
		_blit_props(img, props_img)
	var tex := ImageTexture.create_from_image(img)
	if is_instance_valid(map_sprite):
		map_sprite.queue_free()
	map_sprite = Sprite2D.new()
	map_sprite.texture = tex
	map_sprite.centered = false
	map_sprite.scale = Vector2(TILE_SIZE / float(CELL), TILE_SIZE / float(CELL))
	map_sprite.z_index = -10
	map_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(map_sprite)


func _atlas_image(atlas_name: String) -> Image:
	if not atlas_textures.has(atlas_name):
		return null
	var image: Image = (atlas_textures[atlas_name] as Texture2D).get_image()
	if image != null and image.is_compressed():
		image.decompress()
	return image


func _blit_cell(img: Image, terrain_img: Image, rng: RandomNumberGenerator, x: int, y: int) -> void:
	var tile: int = world_map.get_tile(x, y)
	var dst := Vector2i(x * CELL, y * CELL)
	# В атласе у каждой поверхности 3-4 кадра-варианта: ключ обязателен с /N.
	var ground_variant := rng.randi_range(0, 3)
	var wood_variant := rng.randi_range(0, 2)
	match tile:
		WorldMap.Tile.DRY_GRASS:
			_blit_key(img, terrain_img, "ground/dry_grass/%d" % ground_variant, dst)
			_blit_decal(img, terrain_img, rng, dst)
		WorldMap.Tile.FOREST:
			_blit_key(img, terrain_img, "ground/forest_floor/%d" % ground_variant, dst)
		WorldMap.Tile.DIRT:
			_blit_key(img, terrain_img, "ground/grass/%d" % ground_variant, dst)
			_blit_blob(img, terrain_img, "auto/dirt_on_grass", &"dirt", x, y, dst)
		WorldMap.Tile.SAND:
			_blit_key(img, terrain_img, "ground/grass/%d" % ground_variant, dst)
			_blit_blob(img, terrain_img, "auto/sand_on_grass", &"sand", x, y, dst)
		WorldMap.Tile.ROAD, WorldMap.Tile.COURTYARD, WorldMap.Tile.GATE, WorldMap.Tile.KEEP:
			_blit_key(img, terrain_img, "ground/grass/%d" % ground_variant, dst)
			_blit_blob(img, terrain_img, "auto/flag_on_grass", &"flag", x, y, dst)
		WorldMap.Tile.BRIDGE:
			# Мост: дощатый настил (края воды дорисует _draw()).
			_blit_key(img, terrain_img, "ground/grass/%d" % ground_variant, dst)
			_blit_key(img, terrain_img, "ground/woodfloor/%d" % wood_variant, dst)
		WorldMap.Tile.FIELD:
			# Поле: сухая трава с бороздами-полосами (mud через клетку).
			_blit_key(img, terrain_img, "ground/dry_grass/%d" % ground_variant, dst)
			if (x + y) % 2 == 0:
				_blit_key(img, terrain_img, "decal/mud/%d" % ((x + y) % 3), dst)
		WorldMap.Tile.BUILDING:
			# Основание под крышей (крышу рисует _blit_building).
			_blit_key(img, terrain_img, "ground/grass/%d" % ground_variant, dst)
			_blit_blob(img, terrain_img, "auto/flag_on_grass", &"flag", x, y, dst)
		WorldMap.Tile.PALISADE:
			# Ограда города: трава-земля, сами колья — в structures-проходе.
			_blit_key(img, terrain_img, "ground/grass/%d" % ground_variant, dst)
			_blit_decal(img, terrain_img, rng, dst)
		WorldMap.Tile.WATER:
			_blit_key(img, terrain_img, "ground/grass/%d" % ground_variant, dst)
			water_cells.append(Vector2i(x, y))
		_:
			_blit_key(img, terrain_img, "ground/grass/%d" % ground_variant, dst)
			_blit_decal(img, terrain_img, rng, dst)


func _blit_decal(img: Image, terrain_img: Image, rng: RandomNumberGenerator, dst: Vector2i) -> void:
	var roll := rng.randf()
	var key := ""
	if roll < 0.05:
		key = "decal/tuft/%d" % rng.randi_range(0, 3)
	elif roll < 0.08:
		key = "decal/pebbles/%d" % rng.randi_range(0, 2)
	elif roll < 0.10:
		var flowers := ["decal/flowers_red/%d", "decal/flowers_white/%d", "decal/flowers_yellow/%d"]
		key = str(flowers[rng.randi_range(0, 2)]) % rng.randi_range(0, 3)
	elif roll < 0.105:
		key = "decal/mud/%d" % rng.randi_range(0, 2)
	if not key.is_empty():
		_blit_key(img, terrain_img, key, dst)


func _blit_walls_and_castle(img: Image, structures_img: Image) -> void:
	# Стены: 4-битная маска (N=1 E=2 S=4 W=8) по соседям; палисад — своей маской.
	for y in map_height:
		for x in map_width:
			var tile: int = world_map.get_tile(x, y)
			if tile == WorldMap.Tile.WALL:
				var mask := 0
				if world_map.get_tile(x, y - 1) == WorldMap.Tile.WALL:
					mask += 1
				if world_map.get_tile(x + 1, y) == WorldMap.Tile.WALL:
					mask += 2
				if world_map.get_tile(x, y + 1) == WorldMap.Tile.WALL:
					mask += 4
				if world_map.get_tile(x - 1, y) == WorldMap.Tile.WALL:
					mask += 8
				_blit_key(img, structures_img, "wall_stone/%d" % mask, Vector2i(x * CELL, y * CELL))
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
	# Ворота: главные замковые (wood), прочие GATE-клетки — палисадные.
	if world_map.gate_cells.size() >= 1:
		var gate: Vector2i = world_map.gate_cells[0]
		_blit_key(img, structures_img, "gate/wood_open",
				Vector2i(gate.x * CELL, gate.y * CELL))
	var player_gates := {}
	for gate_cell in world_map.gate_cells:
		player_gates[gate_cell] = true
	for y in map_height:
		for x in map_width:
			var gate_tile: int = world_map.get_tile(x, y)
			if gate_tile == WorldMap.Tile.GATE and not player_gates.has(Vector2i(x, y)):
				_blit_key(img, structures_img, "gate/palisade_open", Vector2i(x * CELL, y * CELL))
	# Башни по карте: круглые у замка игрока, деревянные у внешних.
	for tower in world_map.towers:
		var tower_cell: Vector2i = tower["cell"]
		_blit_key(img, structures_img, "tower/%s" % str(tower.get("kind", "round_stone")),
				Vector2i(tower_cell.x * CELL - 8, tower_cell.y * CELL - 12))
	# Здания: крыша 9-slice + дверь (донжон — сланцевая крыша).
	for building in world_map.buildings:
		_blit_building(img, structures_img, building)


## Здание: крыша 9-slice (t/tl/tr/l/c/r/bl/b/br) на площади w x h + дверь.
func _blit_building(img: Image, structures_img: Image, building: Dictionary) -> void:
	var cell: Vector2i = building["cell"]
	var w: int = int(building.get("w", 2))
	var h: int = int(building.get("h", 2))
	var roof: String = str(building.get("roof", "thatch"))
	if not frames.has("roof/%s/c" % roof):
		roof = "thatch"
	for dy in h:
		for dx in w:
			var part := "c"
			if dy == 0 and dx == 0:
				part = "tl"
			elif dy == 0 and dx == w - 1:
				part = "tr"
			elif dy == h - 1 and dx == 0:
				part = "bl"
			elif dy == h - 1 and dx == w - 1:
				part = "br"
			elif dy == 0:
				part = "t"
			elif dy == h - 1:
				part = "b"
			elif dx == 0:
				part = "l"
			elif dx == w - 1:
				part = "r"
			_blit_key(img, structures_img, "roof/%s/%s" % [roof, part],
					Vector2i((cell.x + dx) * CELL, (cell.y + dy) * CELL))
	# Дверь по центру нижней грани.
	if frames.has("door/wood"):
		var door_x := cell.x + (w >> 1)
		_blit_key(img, structures_img, "door/wood",
				Vector2i(door_x * CELL, (cell.y + h - 1) * CELL))


func _blit_props(img: Image, props_img: Image) -> void:
	for prop in world_map.props:
		var cell: Vector2i = prop["cell"]
		var base_key: String = prop["kind"]
		var variant: int = int(prop.get("variant", 0))
		var key := "%s/%d" % [base_key, variant]
		if not frames.has(key):
			key = base_key
		if not frames.has(key):
			continue
		var rect: Rect2 = frames[key]
		var dst := Vector2i(cell.x * CELL + int((CELL - rect.size.x) / 2.0),
				cell.y * CELL + CELL - int(rect.size.y))
		# Тень под деревьями и большими объектами.
		if base_key.begins_with("tree/") and frames.has("shadow/medium"):
			var shadow: Rect2 = frames["shadow/medium"]
			_safe_blit(img, props_img, shadow, Vector2i(
					cell.x * CELL + int((CELL - shadow.size.x) / 2.0),
					cell.y * CELL + CELL - int(shadow.size.y)))
		_safe_blit(img, props_img, rect, dst)


func _blit_key(img: Image, src: Image, key: String, dst: Vector2i) -> void:
	if not frames.has(key):
		return
	_safe_blit(img, src, frames[key], dst)


## Блоб-автотайл (8 соседей): dirt/sand/flag поверх травы, вода — в _draw().
func _blit_blob(img: Image, terrain_img: Image, prefix: String, group: StringName,
		x: int, y: int, dst: Vector2i) -> void:
	var index := _blob_index(Vector2i(x, y), group)
	_blit_key(img, terrain_img, "%s/%d" % [prefix, index], dst)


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
			return tile == WorldMap.Tile.WATER
		&"dirt":
			return tile == WorldMap.Tile.DIRT
		&"sand":
			return tile == WorldMap.Tile.SAND
		&"flag":
			return tile in [WorldMap.Tile.ROAD, WorldMap.Tile.COURTYARD,
					WorldMap.Tile.GATE, WorldMap.Tile.KEEP, WorldMap.Tile.BUILDING]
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


## ---------- Анимация воды ----------

func _process(delta: float) -> void:
	if water_cells.is_empty():
		return
	anim_timer += delta
	if anim_timer >= 0.28:
		anim_timer = 0.0
		water_frame = (water_frame + 1) % 4
		queue_redraw()


func _draw() -> void:
	if water_cells.is_empty() or not atlas_textures.has("terrain"):
		return
	var tex: Texture2D = atlas_textures["terrain"]
	for cell in water_cells:
		var index := _blob_index(cell, &"water")
		var key := "auto/water_on_grass/%d/f%d" % [index, water_frame]
		if not frames.has(key):
			continue
		var rect: Rect2 = frames[key]
		draw_texture_rect_region(tex,
				Rect2(Vector2(cell.x * TILE_SIZE, cell.y * TILE_SIZE),
						rect.size * (TILE_SIZE / float(CELL))),
				rect)


## ---------- Ворота: закрытые створки поверх карты ----------

func set_gate_closed(closed: bool) -> void:
	if world_map == null or world_map.gate_cells.is_empty():
		return
	if closed:
		if not is_instance_valid(gate_overlay):
			gate_overlay = Sprite2D.new()
			var atlas := AtlasTexture.new()
			atlas.atlas = load(KIT_ROOT + "/structures.png")
			if frames.has("gate/wood_closed"):
				atlas.region = frames["gate/wood_closed"]
			gate_overlay.texture = atlas
			gate_overlay.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			gate_overlay.centered = false
			gate_overlay.z_index = -5
			add_child(gate_overlay)
		var gate: Vector2i = world_map.gate_cells[0]
		gate_overlay.position = Vector2(gate.x * TILE_SIZE, gate.y * TILE_SIZE)
		gate_overlay.scale = Vector2(TILE_SIZE / float(CELL), TILE_SIZE / float(CELL))
		gate_overlay.visible = true
	elif is_instance_valid(gate_overlay):
		gate_overlay.visible = false


## ---------- Осадные машины / бывшие здания ----------

func add_siege_equipment(wave: int, p_width: int, p_height: int) -> void:
	_clear_nodes(siege_nodes)
	var siege_root := SIEGE_ROOT + "/"
	var equipment := [
		["ram.png", Vector2(p_width * TILE_SIZE * 0.42, 70.0)],
		["siege_tower_red.png", Vector2(p_width * TILE_SIZE * 0.58, 95.0)],
	]
	if wave >= 2:
		equipment.append(["catapult.png", Vector2(90.0, p_height * TILE_SIZE * 0.25)])
	if wave >= 4:
		equipment.append(["trebuchet.png",
				Vector2(p_width * TILE_SIZE - 110.0, p_height * TILE_SIZE * 0.28)])
	for item in equipment:
		var sprite := Sprite2D.new()
		sprite.texture = load(siege_root + item[0])
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sprite.position = item[1]
		sprite.scale = Vector2(0.9, 0.9)
		sprite.z_index = 1
		add_child(sprite)
		siege_nodes.append(sprite)


func set_buildings(value: Array[Dictionary]) -> void:
	# Здания убраны из игры; метод оставлен для совместимости вызовов.
	pass


func _clear_nodes(nodes: Array) -> void:
	for node in nodes:
		if is_instance_valid(node):
			node.queue_free()
	nodes.clear()
