class_name ProceduralHouseGenerator
extends Node2D
## Размещает цельные спрайты домов из листа и соединяет входы с улицами.

const HOUSE_TEXTURE_PATHS := {
	"atlas": "res://assets_improved/pixel_native/structures/houses/houses_sheet_2x.png",
	"farmhouse": "res://assets_improved/pixel_native/structures/houses/house2_farmhouse.png",
	"diamond": "res://assets_improved/pixel_native/structures/houses/house_diamond_1x.png",
	"chamfered": "res://assets_improved/pixel_native/structures/houses/house_chamfer_1x.png",
	"diagonal_forward": "res://assets_improved/pixel_native/structures/houses/house_diagonal_fwd_1x.png",
	"diagonal_backward": "res://assets_improved/pixel_native/structures/houses/house_diagonal_back_1x.png",
}
const HOUSE_TEXTURE_SIZES := {
	"atlas": Vector2i(1856, 928),
	"farmhouse": Vector2i(128, 112),
	"diamond": Vector2i(256, 256),
	"chamfered": Vector2i(448, 256),
	"diagonal_forward": Vector2i(320, 320),
	"diagonal_backward": Vector2i(320, 320),
}
const HOUSE_DEFINITIONS := [
	{"source": "atlas", "region": Rect2i(64, 104, 128, 184),
		"shape": "cottage", "weight": 5, "door": Vector2i(64, 184),
		"collision_regions": [Rect2i(8, 142, 44, 42), Rect2i(76, 142, 44, 42)]},
	{"source": "atlas", "region": Rect2i(288, 64, 256, 224),
		"shape": "two_story", "weight": 3, "door": Vector2i(160, 224),
		"collision_regions": [Rect2i(16, 188, 132, 36), Rect2i(172, 188, 68, 36)]},
	{"source": "atlas", "region": Rect2i(640, 104, 512, 184),
		"shape": "longhall", "weight": 2, "door": Vector2i(160, 184),
		"collision_regions": [Rect2i(0, 140, 148, 44), Rect2i(172, 140, 340, 44)]},
	{"source": "atlas", "region": Rect2i(64, 384, 384, 480),
		"shape": "compound_l", "weight": 1, "door": Vector2i(304, 220),
		"collision_regions": [
			Rect2i(128, 184, 164, 36), Rect2i(316, 184, 68, 36),
			Rect2i(0, 438, 52, 42), Rect2i(76, 438, 52, 42),
		]},
	{"source": "atlas", "region": Rect2i(544, 384, 640, 440),
		"shape": "compound_t", "weight": 1, "door": Vector2i(320, 440),
		"collision_regions": [
			Rect2i(0, 188, 188, 36), Rect2i(212, 188, 44, 36),
			Rect2i(384, 188, 32, 36), Rect2i(440, 188, 200, 36),
			Rect2i(256, 408, 52, 32), Rect2i(332, 408, 52, 32),
		]},
	{"source": "atlas", "region": Rect2i(1280, 384, 512, 480),
		"shape": "compound_u", "weight": 1, "door": Vector2i(64, 480),
		"collision_regions": [
			Rect2i(128, 184, 32, 40), Rect2i(184, 184, 200, 40),
			Rect2i(0, 438, 52, 42), Rect2i(76, 438, 52, 42),
			Rect2i(384, 438, 52, 42), Rect2i(460, 438, 52, 42),
		]},
	{"source": "farmhouse", "region": Rect2i(0, 0, 128, 112),
		"shape": "farmhouse", "weight": 6, "door": Vector2i(64, 112),
		"collision_regions": [Rect2i(8, 74, 44, 38), Rect2i(76, 74, 44, 38)]},
	{"source": "diamond", "region": Rect2i(0, 0, 256, 256),
		"shape": "diamond_roof", "weight": 1, "door": Vector2i(128, 256),
		"collision_regions": [Rect2i(48, 224, 160, 32)]},
	{"source": "chamfered", "region": Rect2i(0, 0, 448, 256),
		"shape": "chamfered_roof", "weight": 1, "door": Vector2i(224, 256),
		"collision_regions": [Rect2i(96, 224, 256, 32)]},
	{"source": "diagonal_forward", "region": Rect2i(0, 0, 320, 320),
		"shape": "diagonal_forward", "weight": 1, "door": Vector2i(64, 320),
		"collision_regions": [Rect2i(32, 288, 64, 32)]},
	{"source": "diagonal_backward", "region": Rect2i(0, 0, 320, 320),
		"shape": "diagonal_backward", "weight": 1, "door": Vector2i(256, 320),
		"collision_regions": [Rect2i(224, 288, 64, 32)]},
]
const ATTEMPTS_PER_HOUSE := 180
const HOUSE_Z_INDEX := -9
const HOUSE_TARGET_COUNT := 30
const MAX_HOUSE_PATH_LENGTH_TILES := 24
const CLEAR_TILES := [
	WorldMap.Tile.GRASS,
	WorldMap.Tile.DRY_GRASS,
	WorldMap.Tile.DIRT,
	WorldMap.Tile.SAND,
	WorldMap.Tile.COURTYARD,
]
const WALKABLE_TILES := [
	WorldMap.Tile.GRASS,
	WorldMap.Tile.DRY_GRASS,
	WorldMap.Tile.DIRT,
	WorldMap.Tile.SAND,
	WorldMap.Tile.COURTYARD,
	WorldMap.Tile.ROAD,
	WorldMap.Tile.BRIDGE,
]
const BLOCKING_TILES := [
	WorldMap.Tile.WATER,
	WorldMap.Tile.SHALLOW_WATER,
	WorldMap.Tile.DEEP_WATER,
	WorldMap.Tile.FOREST,
	WorldMap.Tile.WALL,
	WorldMap.Tile.GATE,
	WorldMap.Tile.KEEP,
	WorldMap.Tile.BUILDING,
	WorldMap.Tile.PALISADE,
	WorldMap.Tile.FIELD,
]
const DIRECTIONS: Array[Vector2i] = [
	Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT,
]

@export_range(0, 8, 1) var path_margin := 1
@export_range(4, 12, 1) var min_house_spacing_pixels := 8

var _house_textures: Array[Texture2D] = []
var _house_regions: Array[Rect2i] = []
var _house_shapes: Array[String] = []
var _house_weights: Array[int] = []
var _generated_sprites: Array[Sprite2D] = []
var _changed_tiles: Dictionary = {}
var _connected_roads: Dictionary = {}
var _prop_collision_bounds: Array[Rect2] = []
var _navigation_blocked_cells: Array[Vector2i] = []
var _active_map: WorldMap
var _active_map_revision := -1


## sectors задаются прямоугольниками жилых районов в клетках карты.
func generate(map: WorldMap, sectors: Array[Rect2i],
		requested_count: int = HOUSE_TARGET_COUNT, random_seed: int = 0,
		sector_ids: Array[String] = []) -> int:
	if map == null or sectors.is_empty() or requested_count <= 0:
		push_error("ProceduralHouseGenerator: карта, жилые секторы и число домов обязательны")
		return 0
	if not sector_ids.is_empty() and sector_ids.size() != sectors.size():
		push_error("ProceduralHouseGenerator: число идентификаторов секторов не совпадает")
		return 0
	for sector in sectors:
		if sector.size.x <= 0 or sector.size.y <= 0 \
				or sector.position.x < 0 or sector.position.y < 0 \
				or sector.end.x > map.columns or sector.end.y > map.rows:
			push_error("ProceduralHouseGenerator: неверные границы жилого сектора %s" \
					% str(sector))
			return 0
	if not _load_house_textures():
		return 0

	var restore_previous_tiles := is_instance_valid(_active_map) \
			and _active_map == map \
			and _active_map_revision == map.generation_revision
	_clear_previous_generation(restore_previous_tiles)
	_active_map = map
	_active_map_revision = map.generation_revision
	_clear_legacy_residences(map)
	_connected_roads = _connected_road_cells(map)
	_prop_collision_bounds.clear()
	for prop: Dictionary in map.props:
		var cell: Vector2i = prop.get("cell", Vector2i(-1, -1))
		if cell.x < 0 or cell.y < 0:
			continue
		var prop_bounds := Rect2(
				Vector2(cell) * float(WorldMap.TILE_SIZE),
				Vector2(WorldMap.TILE_SIZE, WorldMap.TILE_SIZE))
		_prop_collision_bounds.append(prop_bounds)

	var random := RandomNumberGenerator.new()
	random.seed = map.seed_value if random_seed == 0 else random_seed
	var placed_bounds: Array[Rect2] = []
	var placed_collision_bounds: Array[Rect2] = []
	var placed_cells: Array[Vector2i] = []
	var castle_sector_indices: Array[int] = []
	var other_sector_indices: Array[int] = []
	for index in sectors.size():
		var zone_id := sector_ids[index] if not sector_ids.is_empty() \
				else "procedural_residential"
		if zone_id.begins_with("residential_"):
			castle_sector_indices.append(index)
		else:
			other_sector_indices.append(index)

	var castle_target := mini(requested_count, ceili(requested_count * 0.75))
	if castle_sector_indices.is_empty():
		other_sector_indices = []
		for index in sectors.size():
			other_sector_indices.append(index)
	else:
		_place_dense_batch(map, sectors, sector_ids, castle_sector_indices,
				castle_target, random, placed_bounds, placed_collision_bounds,
				placed_cells)
	if placed_cells.size() < requested_count:
		if other_sector_indices.is_empty() and castle_sector_indices.is_empty():
			push_error("ProceduralHouseGenerator: нет подходящих жилых секторов")
			return 0
		var remaining_indices := other_sector_indices
		if remaining_indices.is_empty():
			remaining_indices = castle_sector_indices
		_place_dense_batch(map, sectors, sector_ids, remaining_indices,
				requested_count - placed_cells.size(), random, placed_bounds,
				placed_collision_bounds, placed_cells)

	_mark_house_collision_cells(map)
	print("ProceduralHouseGenerator: создано домов %d/%d; координаты: %s" % [
			placed_cells.size(), requested_count, str(placed_cells)])
	if placed_cells.size() < mini(5, requested_count):
		push_warning("ProceduralHouseGenerator: удалось разместить только %d домов; проверьте площадь жилых секторов" % placed_cells.size())
	return placed_cells.size()


func _load_house_textures() -> bool:
	if not _house_textures.is_empty():
		return true
	var textures_by_source: Dictionary = {}
	for source_value in HOUSE_TEXTURE_PATHS:
		var source := str(source_value)
		var path := str(HOUSE_TEXTURE_PATHS[source])
		if not ResourceLoader.exists(path):
			push_error("ProceduralHouseGenerator: отсутствует текстура домов %s" % path)
			return false
		var texture := load(path) as Texture2D
		if texture == null:
			push_error("ProceduralHouseGenerator: не удалось загрузить текстуру %s" % path)
			return false
		var expected_size: Vector2i = HOUSE_TEXTURE_SIZES[source]
		if Vector2i(texture.get_size()) != expected_size:
			push_error("ProceduralHouseGenerator: неверный размер текстуры %s: %s, ожидалось %s" % [
					path, str(Vector2i(texture.get_size())), str(expected_size)])
			return false
		textures_by_source[source] = texture
	var loaded_textures: Array[Texture2D] = []
	var loaded_regions: Array[Rect2i] = []
	var loaded_shapes: Array[String] = []
	var loaded_weights: Array[int] = []
	for definition: Dictionary in HOUSE_DEFINITIONS:
		var source := str(definition["source"])
		var texture := textures_by_source[source] as Texture2D
		var region: Rect2i = definition["region"]
		if region.position.x < 0 or region.position.y < 0 \
				or region.size.x <= 0 or region.size.y <= 0 \
				or region.end.x > int(texture.get_size().x) \
				or region.end.y > int(texture.get_size().y):
			push_error("ProceduralHouseGenerator: неверная область спрайта %s" % [
					str(definition["shape"])])
			return false
		loaded_textures.append(texture)
		loaded_regions.append(region)
		loaded_shapes.append(str(definition["shape"]))
		loaded_weights.append(int(definition["weight"]))
		print("ProceduralHouseGenerator: загружен %s (%dx%d)" % [
				str(definition["shape"]), region.size.x, region.size.y])
	_house_textures = loaded_textures
	_house_regions = loaded_regions
	_house_shapes = loaded_shapes
	_house_weights = loaded_weights
	return true


func _place_dense_batch(map: WorldMap, sectors: Array[Rect2i],
		sector_ids: Array[String], sector_indices: Array[int], target_count: int,
		random: RandomNumberGenerator, placed_bounds: Array[Rect2],
		placed_collision_bounds: Array[Rect2],
		placed_cells: Array[Vector2i]) -> void:
	if target_count <= 0 or sector_indices.is_empty():
		return
	var target_total := placed_cells.size() + target_count
	var definition_order: Array[int] = []
	var total_weight := 0
	for index in HOUSE_DEFINITIONS.size():
		definition_order.append(index)
		total_weight += _house_weights[index]
	definition_order.sort_custom(func(a: int, b: int) -> bool:
		return _house_regions[a].get_area() > _house_regions[b].get_area()
	)
	for definition_index in definition_order:
		if placed_cells.size() >= target_total:
			return
		var quota := maxi(1, ceili(float(target_count) \
				* float(_house_weights[definition_index]) / float(total_weight)))
		_try_place_house_type(map, sectors, sector_ids, sector_indices,
				definition_index, mini(quota, target_total - placed_cells.size()),
				random, placed_bounds, placed_collision_bounds, placed_cells)
	var fallback_order := definition_order.duplicate()
	fallback_order.reverse()
	for definition_index in fallback_order:
		if placed_cells.size() >= target_total:
			return
		_try_place_house_type(map, sectors, sector_ids, sector_indices,
				definition_index, target_total - placed_cells.size(), random,
				placed_bounds, placed_collision_bounds, placed_cells, 2)


func _try_place_house_type(map: WorldMap, sectors: Array[Rect2i],
		sector_ids: Array[String], sector_indices: Array[int],
		definition_index: int, requested: int,
		random: RandomNumberGenerator, placed_bounds: Array[Rect2],
		placed_collision_bounds: Array[Rect2],
		placed_cells: Array[Vector2i], attempt_multiplier: int = 1) -> void:
	var size := _house_regions[definition_index].size
	var attempt_limit := maxi(ATTEMPTS_PER_HOUSE,
			requested * ATTEMPTS_PER_HOUSE)
	attempt_limit = mini(attempt_limit, 10000) * attempt_multiplier
	var accepted := 0
	for _attempt in attempt_limit:
		if accepted >= requested:
			return
		var sector_index := _pick_sector_index(random, sectors, sector_ids,
				sector_indices, size)
		if sector_index < 0:
			return
		var sector := sectors[sector_index]
		var gap := clampi(min_house_spacing_pixels, 4, 12)
		var inset := ceili(float(gap) * 0.5)
		var min_x := sector.position.x * WorldMap.TILE_SIZE + inset
		var min_y := sector.position.y * WorldMap.TILE_SIZE + inset
		var max_x := sector.end.x * WorldMap.TILE_SIZE - size.x - inset
		var max_y := sector.end.y * WorldMap.TILE_SIZE - size.y - inset
		if min_x > max_x or min_y > max_y:
			continue
		var top_left := Vector2i(random.randi_range(min_x, max_x),
				random.randi_range(min_y, max_y))
		var bounds := Rect2(Vector2(top_left), Vector2(size))
		var spaced_bounds := bounds.grow(float(gap) * 0.5)
		var obstacle_clearance := maxf(float(gap) * 0.5,
				float(path_margin * WorldMap.TILE_SIZE))
		var sector_bounds := Rect2(Vector2(sector.position) * WorldMap.TILE_SIZE,
				Vector2(sector.size) * WorldMap.TILE_SIZE)
		if not sector_bounds.encloses(spaced_bounds) \
				or not _terrain_is_clear(map, bounds) \
				or not _clearance_has_no_blockers(map,
						bounds.grow(obstacle_clearance)) \
				or _overlaps_placed(spaced_bounds, placed_bounds) \
				or _overlaps_placed(spaced_bounds, _prop_collision_bounds):
			continue

		var footprint := _bounds_footprint(map, bounds)
		var zone_id := sector_ids[sector_index] if not sector_ids.is_empty() \
				else "procedural_residential"
		if zone_id.begins_with("roadside_") \
				and _footprint_intersects_castle(map, footprint):
			continue
		if zone_id.begins_with("residential_") \
				and not _footprint_is_inside_castle(map, footprint):
			continue
		var definition: Dictionary = HOUSE_DEFINITIONS[definition_index]
		var door_offset: Vector2i = definition["door"]
		var door_cell := map.to_grid(Vector2(top_left + door_offset))
		if not sector.has_point(door_cell):
			continue
		var collision_bounds := _house_collision_bounds(
				definition, Vector2(top_left))
		var route_blockers := placed_collision_bounds.duplicate()
		route_blockers.append_array(_prop_collision_bounds)
		route_blockers.append_array(collision_bounds)
		var route := _find_path_to_road(map, sector, door_cell, random,
				_connected_roads, route_blockers)
		if route.is_empty():
			continue

		_place_house(map, definition_index, bounds, footprint, door_cell,
				route, zone_id, collision_bounds)
		placed_bounds.append(spaced_bounds)
		placed_collision_bounds.append_array(collision_bounds)
		placed_cells.append(footprint.position)
		accepted += 1


func _pick_sector_index(random: RandomNumberGenerator,
		sectors: Array[Rect2i], sector_ids: Array[String],
		sector_indices: Array[int], house_size: Vector2i) -> int:
	var eligible_indices: Array[int] = []
	var total_weight := 0.0
	for index in sector_indices:
		var sector := sectors[index]
		var gap := clampi(min_house_spacing_pixels, 4, 12)
		if sector.size.x * WorldMap.TILE_SIZE < house_size.x + gap \
				or sector.size.y * WorldMap.TILE_SIZE < house_size.y + gap:
			continue
		eligible_indices.append(index)
		var zone_id := sector_ids[index] if not sector_ids.is_empty() \
				else "procedural_residential"
		if zone_id.begins_with("residential_"):
			total_weight += 4.0
		elif zone_id.begins_with("settlement_"):
			total_weight += 1.0
		else:
			total_weight += 0.35
	if eligible_indices.is_empty():
		return -1
	var roll := random.randf_range(0.0, total_weight)
	for index in eligible_indices:
		var zone_id := sector_ids[index] if not sector_ids.is_empty() \
				else "procedural_residential"
		var weight := 4.0 if zone_id.begins_with("residential_") else 1.0
		if not zone_id.begins_with("residential_") \
				and not zone_id.begins_with("settlement_"):
			weight = 0.35
		roll -= weight
		if roll <= 0.0:
			return index
	return eligible_indices.back()


func _bounds_footprint(map: WorldMap, bounds: Rect2) -> Rect2i:
	var first := map.to_grid(bounds.position)
	var last := map.to_grid(bounds.end - Vector2.ONE)
	return Rect2i(first, last - first + Vector2i.ONE)


func _house_collision_bounds(definition: Dictionary,
		top_left: Vector2) -> Array[Rect2]:
	var result: Array[Rect2] = []
	for region_value: Variant in definition["collision_regions"]:
		var region: Rect2i = region_value
		result.append(Rect2(top_left + Vector2(region.position),
				Vector2(region.size)))
	return result


func _clear_legacy_residences(map: WorldMap) -> void:
	for cell: Vector2i in map.castle_residential_road_cells:
		if map.get_tile(cell.x, cell.y) == WorldMap.Tile.ROAD:
			map.set_tile(cell.x, cell.y,
					int(map.castle_residential_road_cells[cell]))
			map.castle_road_cells.erase(cell)
	map.castle_residential_road_cells.clear()

	var buildings: Array[Dictionary] = []
	for building: Dictionary in map.buildings:
		var is_procedural_house := bool(building.get("procedural_house", false))
		var is_legacy_castle_residence := bool(building.get("residence", false)) \
				and str(building.get("district", "")) == "castle"
		var is_legacy_settlement_house := str(building.get("kind", "")) \
				in ["house_a", "house_b"]
		if not is_procedural_house \
				and (is_legacy_castle_residence or is_legacy_settlement_house):
			var top_left: Vector2i = building["cell"]
			for y in int(building.get("h", 1)):
				for x in int(building.get("w", 1)):
					var cell := top_left + Vector2i(x, y)
					if map.get_tile(cell.x, cell.y) == WorldMap.Tile.BUILDING:
						var replacement_tile := WorldMap.Tile.COURTYARD \
								if map.castle_contains_cell(cell) else WorldMap.Tile.GRASS
						map.set_tile(cell.x, cell.y, replacement_tile)
			continue
		buildings.append(building)
	map.buildings = buildings


func _connected_road_cells(map: WorldMap) -> Dictionary:
	var connected: Dictionary = {}
	var queue: Array[Vector2i] = []
	var gates: Array[Vector2i] = []
	gates.append_array(map.gate_cells)
	gates.append_array(map.inner_gate_cells)
	for gate in gates:
		if not connected.has(gate):
			connected[gate] = true
			queue.append(gate)
	var queue_head := 0
	while queue_head < queue.size():
		var current: Vector2i = queue[queue_head]
		queue_head += 1
		for direction in DIRECTIONS:
			var neighbor := current + direction
			if connected.has(neighbor):
				continue
			var tile := map.get_tile(neighbor.x, neighbor.y)
			if tile not in [WorldMap.Tile.ROAD, WorldMap.Tile.BRIDGE,
					WorldMap.Tile.GATE]:
				continue
			connected[neighbor] = true
			queue.append(neighbor)
	return connected


func _footprint_intersects_castle(map: WorldMap, footprint: Rect2i) -> bool:
	for y in range(footprint.position.y, footprint.end.y):
		for x in range(footprint.position.x, footprint.end.x):
			if map.castle_contains_cell(Vector2i(x, y)):
				return true
	return false


func _footprint_is_inside_castle(map: WorldMap, footprint: Rect2i) -> bool:
	for y in range(footprint.position.y, footprint.end.y):
		for x in range(footprint.position.x, footprint.end.x):
			if not map.castle_contains_cell(Vector2i(x, y)):
				return false
	return true


func _terrain_is_clear(map: WorldMap, bounds: Rect2) -> bool:
	var first := map.to_grid(bounds.position)
	var last := map.to_grid(bounds.end - Vector2.ONE)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			if map.get_tile(x, y) not in CLEAR_TILES:
				return false
	return true


func _clearance_has_no_blockers(map: WorldMap, bounds: Rect2) -> bool:
	var first := map.to_grid(bounds.position)
	var last := map.to_grid(bounds.end - Vector2.ONE)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			if map.get_tile(x, y) in BLOCKING_TILES \
					or map.get_tile(x, y) in [WorldMap.Tile.ROAD, WorldMap.Tile.BRIDGE]:
				return false
	return true


func _overlaps_placed(candidate: Rect2, placed: Array[Rect2]) -> bool:
	for existing in placed:
		if candidate.intersects(existing):
			return true
	return false


func _find_path_to_road(map: WorldMap, sector: Rect2i, start: Vector2i,
		random: RandomNumberGenerator, connected_roads: Dictionary,
		blocked_bounds: Array[Rect2]) -> Array[Vector2i]:
	if not sector.has_point(start):
		return []
	var path_bounds := sector.grow(15).intersection(
			Rect2i(1, 1, map.columns - 2, map.rows - 2))
	var starts_inside_castle := map.castle_contains_cell(start)
	var start_tile := map.get_tile(start.x, start.y)
	if start_tile not in WALKABLE_TILES:
		return []
	if connected_roads.has(start):
		return [start]

	var came_from: Dictionary = {start: Vector2i(-1, -1)}
	var distance_by_cell: Dictionary = {start: 0}
	var queue: Array[Vector2i] = [start]
	var target := Vector2i(-1, -1)
	var direction_offset := random.randi_range(0, DIRECTIONS.size() - 1)
	var queue_head := 0
	while queue_head < queue.size():
		var queue_cell: Vector2i = queue[queue_head]
		queue_head += 1
		var distance := int(distance_by_cell[queue_cell])
		if distance >= MAX_HOUSE_PATH_LENGTH_TILES:
			continue
		for index in DIRECTIONS.size():
			var next_cell := queue_cell + DIRECTIONS[
					(index + direction_offset) % DIRECTIONS.size()]
			if not path_bounds.has_point(next_cell) \
					or _cell_overlaps_bounds(next_cell, blocked_bounds) \
					or (starts_inside_castle and not map.castle_contains_cell(next_cell)) \
					or (not starts_inside_castle \
							and map.castle_contains_cell(next_cell)) \
					or came_from.has(next_cell):
				continue
			var tile := map.get_tile(next_cell.x, next_cell.y)
			if connected_roads.has(next_cell) \
					and tile in [WorldMap.Tile.ROAD, WorldMap.Tile.BRIDGE]:
				came_from[next_cell] = queue_cell
				target = next_cell
				break
			if tile not in WALKABLE_TILES:
				continue
			came_from[next_cell] = queue_cell
			distance_by_cell[next_cell] = distance + 1
			queue.append(next_cell)
		if target.x >= 0:
			break
	if target.x < 0:
		return []

	var path: Array[Vector2i] = []
	var path_cell: Vector2i = target
	while path_cell != Vector2i(-1, -1):
		path.append(path_cell)
		path_cell = came_from[path_cell]
	path.reverse()
	return path


func _cell_overlaps_bounds(cell: Vector2i, bounds_list: Array[Rect2]) -> bool:
	var cell_bounds := Rect2(Vector2(cell) * WorldMap.TILE_SIZE,
			Vector2.ONE * WorldMap.TILE_SIZE)
	for bounds in bounds_list:
		if cell_bounds.intersects(bounds):
			return true
	return false


func _place_house(map: WorldMap, definition_index: int, bounds: Rect2,
		footprint: Rect2i, door_cell: Vector2i, route: Array[Vector2i],
		zone_id: String, collision_bounds: Array[Rect2]) -> void:
	var sprite := Sprite2D.new()
	sprite.name = "House_%s_%d" % [
			_house_shapes[definition_index], _generated_sprites.size()]
	sprite.texture = _house_textures[definition_index]
	sprite.region_enabled = true
	var region := _house_regions[definition_index]
	sprite.region_rect = Rect2(Vector2(region.position), Vector2(region.size))
	sprite.centered = false
	sprite.position = bounds.position + Vector2(bounds.size.x * 0.5,
			bounds.size.y)
	sprite.offset = Vector2(-bounds.size.x * 0.5, -bounds.size.y)
	sprite.scale = Vector2.ONE
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(sprite)
	_generated_sprites.append(sprite)

	for cell in route:
		if map.get_tile(cell.x, cell.y) == WorldMap.Tile.ROAD:
			continue
		var original_tile := map.get_tile(cell.x, cell.y)
		_set_tile_remembering_original(map, cell, WorldMap.Tile.ROAD)
		_connected_roads[cell] = true
		if map.castle_contains_cell(cell):
			map.castle_road_cells[cell] = true
			map.castle_residential_road_cells[cell] = original_tile

	var in_castle := map.castle_contains_cell(footprint.position)
	var building := {
		"kind": "house_a",
		"cell": footprint.position,
		"w": footprint.size.x,
		"h": footprint.size.y,
		"district": "castle" if in_castle else "settlement",
		"section": "residential",
		"zone_id": zone_id,
		"residence": in_castle,
		"procedural_house": true,
		"door_cell": door_cell,
		"sprite_shape": _house_shapes[definition_index],
		"visual_bounds": bounds,
		"collision_bounds": collision_bounds,
	}
	map.buildings.append(building)


func _mark_house_collision_cells(map: WorldMap) -> void:
	_navigation_blocked_cells.clear()
	for building: Dictionary in map.buildings:
		if not bool(building.get("procedural_house", false)):
			continue
		for collision_value: Variant in building.get("collision_bounds", []):
			var bounds: Rect2 = collision_value
			var first := map.navigation_grid(bounds.position)
			var last := map.navigation_grid(bounds.end - Vector2.ONE)
			for y in range(first.y, last.y + 1):
				for x in range(first.x, last.x + 1):
					_navigation_blocked_cells.append(Vector2i(x, y))
	map.set_navigation_status_cells(_navigation_blocked_cells,
			WorldMap.NavigationStatus.STRUCTURE)


func _set_tile_remembering_original(map: WorldMap, cell: Vector2i,
		tile: int) -> void:
	if not _changed_tiles.has(cell):
		_changed_tiles[cell] = map.get_tile(cell.x, cell.y)
	map.set_tile(cell.x, cell.y, tile)


func _clear_previous_generation(restore_tiles: bool) -> void:
	if restore_tiles and is_instance_valid(_active_map):
		for cell: Vector2i in _changed_tiles:
			_active_map.set_tile(cell.x, cell.y, int(_changed_tiles[cell]))
			if int(_changed_tiles[cell]) != WorldMap.Tile.ROAD:
				_active_map.castle_road_cells.erase(cell)
				_active_map.castle_residential_road_cells.erase(cell)
		_active_map.set_navigation_status_cells(_navigation_blocked_cells,
				WorldMap.NavigationStatus.FREE)
		for index in range(_active_map.buildings.size() - 1, -1, -1):
			if bool(_active_map.buildings[index].get("procedural_house", false)):
				_active_map.buildings.remove_at(index)
	for sprite in _generated_sprites:
		if is_instance_valid(sprite):
			sprite.free()
	_generated_sprites.clear()
	_changed_tiles.clear()
	_navigation_blocked_cells.clear()
