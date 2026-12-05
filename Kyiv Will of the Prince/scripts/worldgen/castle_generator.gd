class_name CastleGenerator
extends RefCounted
## Подсистема 3: процедурная крепость игрока и её внутренние кварталы.

const FortificationSystem = preload("res://scripts/worldgen/fortification_system.gd")
const KIND_ROUND_WOOD := "round_wood"
const KIND_SQUARE_WOOD := "square_wood"
## Настройки города указаны в тайлах; складской квартал расположен у южных ворот.
const CITY_WALL_SETBACK_TILES := 5
const PERIMETER_TRAIL_WIDTH_TILES := 1
const INTERNAL_TRAIL_WIDTH_TILES := 1
const CITY_REGION_MARGIN_TILES := CITY_WALL_SETBACK_TILES \
		+ PERIMETER_TRAIL_WIDTH_TILES + 1
const CASTLE_WALL_CLEARANCE := CITY_WALL_SETBACK_TILES
const GATE_TOWER_BUILDING_CLEARANCE := 3
const MIN_WALL_TOWER_SPAN_CELLS := 24.0
const MIN_WALL_TOWER_SPAN := MIN_WALL_TOWER_SPAN_CELLS * WorldMap.TILE_SIZE
const CASTLE_BUILDING_SPACING := 1
const GATEHOUSE_DEPTH := FortificationSystem.GATEHOUSE_DEPTH_CELLS
const PLAZA_HALF_SIZE := Vector2i(6, 5)
const SPECIAL_SECTION_HALF_WIDTH := 5
const WAREHOUSE_SECTION_OFFSET := PLAZA_HALF_SIZE.x + 1 + INTERNAL_TRAIL_WIDTH_TILES
const WAREHOUSE_SECTION_TOP_OFFSET := PLAZA_HALF_SIZE.y + 1 + INTERNAL_TRAIL_WIDTH_TILES
const MIN_DISTRICT_SIZE := Vector2i(8, 8)
const WAREHOUSE_DISTRICT_RATIO := 0.28
const RESIDENTIAL_DENSITY := 0.85
const RESIDENTIAL_MIN_HOUSES := 32
const RESIDENTIAL_MAX_HOUSES := 40
const CHAPEL_SPRITE := "civic/chapel/slate"
const CHAPEL_SIZE := Vector2i(4, 4)
const CHAPEL_DOOR_X := 1
const CHAPEL_FOOTPRINT: Array[Vector2i] = [
	Vector2i(0, 1), Vector2i(0, 2),
	Vector2i(1, 0), Vector2i(1, 1), Vector2i(1, 2), Vector2i(1, 3),
	Vector2i(2, 0), Vector2i(2, 1), Vector2i(2, 2), Vector2i(2, 3),
	Vector2i(3, 1), Vector2i(3, 2),
]
const WAREHOUSE_SPRITES := [
	"warehouse/food/full",
	"warehouse/equipment/full",
	"warehouse/arrows/full",
]
const WAREHOUSE_SIZE := Vector2i(5, 3)
const WAREHOUSE_DOOR_X := 2
const RESIDENTIAL_ROW_SPACING := 5
## Ширина тропы — в клетках, отступ до домов — в мировых пикселях.
const RESIDENTIAL_PATH_WIDTH_TILES := 2
const RESIDENTIAL_PATH_MARGIN_PIXELS := 24.0
const MIN_HOUSE_SPACING := 1
const COMPOUND_HOUSE_CHANCE := 0.22
## Вес определяет относительную частоту появления соответствующей крыши.
const RESIDENTIAL_ROOF_WEIGHTS := {
	"house_diamond_1x": 4,
	"house_chamfer_1x": 3,
	"house_diagonal_fwd_1x": 2,
	"house_diagonal_back_1x": 2,
}
const RESIDENTIAL_ROOF_ADDONS := [
	"L_corner_ES", "L_corner_NE", "L_corner_SW", "L_corner_WN",
	"T_junction_open_E", "T_junction_open_N", "T_junction_open_S",
	"T_junction_open_W", "cross_junction",
]
const RESIDENTIAL_ROOF_PROPS := [
	"prop_chimney", "prop_dormer", "prop_vent_turret",
]
const RESIDENTIAL_SPRITE_SIZES := {
	"house_diamond_1x": Vector2i(256, 256),
	"house_chamfer_1x": Vector2i(448, 256),
	"house_diagonal_fwd_1x": Vector2i(320, 320),
	"house_diagonal_back_1x": Vector2i(320, 320),
	"roof_modules_new_1x": Vector2i(256, 192),
}
const RESIDENTIAL_HOUSES := [
	{"shape": "hut", "w": 2, "h": 2, "door_x": 1, "weight": 6},
	{"shape": "house_3x2", "w": 3, "h": 2, "door_x": 1, "weight": 4},
	{"shape": "house_4x2", "w": 4, "h": 2, "door_x": 2, "weight": 2},
	{"shape": "house_3x3", "w": 3, "h": 3, "door_x": 1, "weight": 2},
	{"shape": "round", "w": 3, "h": 3, "door_x": 1, "weight": 2},
	{"shape": "long_hall", "w": 6, "h": 2, "door_x": 3, "weight": 1},
	{"shape": "inn", "w": 5, "h": 3, "door_x": 2, "weight": 1},
]
const RESIDENTIAL_ROOFS := ["thatch", "red", "brown", "slate", "blue", "green"]


func generate(map: WorldMap, random: RandomNumberGenerator) -> void:
	_build_player_castle(map, random)


func _build_player_castle(map: WorldMap, random: RandomNumberGenerator) -> void:
	var center := map.castle_position
	var bounds := map.castle_cell_bounds()
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var cell := Vector2i(x, y)
			if map.castle_contains_cell(cell):
				map.set_tile(x, y, WorldMap.Tile.COURTYARD)
	for cell in map.castle_wall_cells():
		map.set_tile(cell.x, cell.y, WorldMap.Tile.WALL)

	var gate_left_cells := _gate_left_cell_candidates(map)
	if gate_left_cells.is_empty():
		push_error("CastleGenerator: shape %s has no valid gatehouse position" % map.castle_shape)
		return
	var gate_left := gate_left_cells[0]
	var best_gate_distance := INF
	for cell in gate_left_cells:
		var distance := absf(float(cell.x + 1 - center.x))
		if distance < best_gate_distance:
			best_gate_distance = distance
			gate_left = cell
	map.gate_cells = [gate_left, gate_left + Vector2i.RIGHT]
	if map.gate_cells.size() != 2:
		push_error("CastleGenerator: shape %s has no valid south gate" % map.castle_shape)
		return
	var gate_y: int = map.gate_cells[0].y
	for cell in map.gate_cells:
		map.set_tile(cell.x, cell.y, WorldMap.Tile.GATE)
	map.inner_gate_cells = [
		Vector2i(gate_left.x, gate_y - GATEHOUSE_DEPTH),
		Vector2i(gate_left.x + 1, gate_y - GATEHOUSE_DEPTH),
	]
	for cell in map.inner_gate_cells:
		map.set_tile(cell.x, cell.y, WorldMap.Tile.GATE)
	FortificationSystem.initialize(map)

	var gatehouse_walls := _build_gatehouse(map)
	for gatehouse_wall: Vector2i in gatehouse_walls:
		map.wall_geometry_cells[gatehouse_wall] = true
	var clearance_walls := map.castle_wall_cells()
	clearance_walls.append_array(gatehouse_walls)
	var wall_clearance := _wall_clearance_cells(clearance_walls)
	var plaza_rect := Rect2i(center - PLAZA_HALF_SIZE, PLAZA_HALF_SIZE * 2 + Vector2i.ONE)
	var special_zone := _special_buildings_zone(center, plaza_rect)
	var inner_bounds := _inner_city_bounds(bounds)
	var warehouse_zone := _warehouse_zone(inner_bounds, center)
	var warehouse_zone_bounds: Rect2i = warehouse_zone["bounds"]
	var residential_zones := _residential_zones(inner_bounds, center, warehouse_zone)
	_add_district(map, "plaza", "plaza", plaza_rect)
	_add_district(map, "special_north", "special", special_zone)
	_add_district(map, str(warehouse_zone["id"]), "warehouse", warehouse_zone_bounds)
	for zone_data: Dictionary in residential_zones:
		_add_district(map, str(zone_data["id"]), "residential", zone_data["bounds"])
	for y in range(plaza_rect.position.y, plaza_rect.end.y):
		for x in range(plaza_rect.position.x, plaza_rect.end.x):
			var plaza_cell := Vector2i(x, y)
			if map.castle_contains_cell(plaza_cell):
				map.castle_plaza_cells[plaza_cell] = true
				if absi(x - center.x) <= 2 and absi(y - center.y) <= 2:
					map.castle_plaza_paved_cells[plaza_cell] = true
				wall_clearance[plaza_cell] = true
	for tower_cell in _gatehouse_tower_cells(map):
		for dy in range(-GATE_TOWER_BUILDING_CLEARANCE,
				GATE_TOWER_BUILDING_CLEARANCE + 1):
			for dx in range(-GATE_TOWER_BUILDING_CLEARANCE,
					GATE_TOWER_BUILDING_CLEARANCE + 1):
				wall_clearance[tower_cell + Vector2i(dx, dy)] = true
	_generate_perimeter_trail(map, clearance_walls)
	_generate_castle_roads(map, gate_y, bounds, inner_bounds)
	var occupied: Array[Rect2i] = []
	var chapel_cell := _find_building_cell(map, random, CHAPEL_SIZE, CHAPEL_DOOR_X,
			CHAPEL_FOOTPRINT, wall_clearance, occupied, special_zone)
	if chapel_cell == Vector2i(-1, -1):
		push_error("CastleGenerator: cannot place atlas chapel inside castle")
		return
	_add_atlas_building(map, chapel_cell, "chapel", CHAPEL_SPRITE, CHAPEL_SIZE,
			CHAPEL_DOOR_X, CHAPEL_FOOTPRINT, "special", "special_north")
	occupied.append(Rect2i(chapel_cell, CHAPEL_SIZE).grow(CASTLE_BUILDING_SPACING))

	var warehouse_footprint := _rect_cells(WAREHOUSE_SIZE)
	var warehouse_occupied := occupied.duplicate()
	for warehouse_sprite_value in WAREHOUSE_SPRITES:
		var warehouse_sprite: String = str(warehouse_sprite_value)
		var warehouse_cell := _find_building_cell(map, random, WAREHOUSE_SIZE,
				WAREHOUSE_DOOR_X, warehouse_footprint, wall_clearance,
				warehouse_occupied, warehouse_zone_bounds, true)
		if warehouse_cell == Vector2i(-1, -1):
			push_error("CastleGenerator: cannot place required atlas warehouse %s inside castle" \
					% warehouse_sprite)
			return
		_add_atlas_building(map, warehouse_cell, "warehouse", warehouse_sprite,
				WAREHOUSE_SIZE, WAREHOUSE_DOOR_X, warehouse_footprint, "warehouse",
				str(warehouse_zone["id"]))
		var warehouse_rect := Rect2i(warehouse_cell, WAREHOUSE_SIZE)
		warehouse_occupied.append(warehouse_rect)
		occupied.append(warehouse_rect.grow(CASTLE_BUILDING_SPACING))

	_generate_residential_district(map, random, occupied, wall_clearance,
			residential_zones)
	_connect_house_doors_to_roads(map, random)
	map.props.append({"kind": "street/fountain", "cell": center, "variant": 0})
	for offset in [Vector2i(-5, 0), Vector2i(5, 0),
			Vector2i(0, -4), Vector2i(0, 4)]:
		map.props.append({"kind": "street/bench", "cell": center + offset})
	for offset in [Vector2i(-5, -4), Vector2i(5, -4),
			Vector2i(-5, 4), Vector2i(5, 4)]:
		map.props.append({"kind": "street/flower_box", "cell": center + offset})

	for vertex in map.castle_wall_vertices():
		map.towers.append({
			"cell": vertex,
			"world_position": _vertex_world(map, vertex),
			"entry_direction": (map.castle_center_world()
					- _vertex_world(map, vertex)).normalized(),
			"kind": KIND_ROUND_WOOD,
			"size": "large",
			"collision_radius": FortificationSystem.ROUND_TOWER_RADIUS,
			"level": FortificationSystem.MaterialTier.WOOD,
			"material_tier": FortificationSystem.MaterialTier.WOOD,
			"hp": FortificationSystem.TOWER_WOOD_HP,
			"max_hp": FortificationSystem.TOWER_WOOD_HP,
			"armor": FortificationSystem.WOOD_ARMOR,
		})
	for edge_data in _midpoint_wall_tower_positions(map):
		var tower_cell: Vector2i = edge_data["cell"]
		map.towers.append({
			"cell": tower_cell,
			"world_position": edge_data["world_position"],
			"entry_direction": _wall_edge_inward_direction(map,
					int(edge_data["edge_index"])),
			"kind": KIND_SQUARE_WOOD,
			"size": "large",
			"collision_size": FortificationSystem.SQUARE_TOWER_SIZE,
			"level": FortificationSystem.MaterialTier.WOOD,
			"material_tier": FortificationSystem.MaterialTier.WOOD,
			"hp": FortificationSystem.TOWER_WOOD_HP,
			"max_hp": FortificationSystem.TOWER_WOOD_HP,
			"armor": FortificationSystem.WOOD_ARMOR,
		})
	FortificationSystem.rebuild_wall_segments(map)

	map.cities.append({
		"name": "Столичный посад",
		"cell": center,
		"layout": "castle",
		"shape": map.castle_shape,
		"area": map.castle_area_cells,
	})
	map.reserved_rects.append(bounds)
	for y in range(gate_y + 1, map.rows):
		for gate_cell in map.gate_cells:
			var tile := map.get_tile(gate_cell.x, y)
			if WorldMap.is_water_tile(tile):
				map.set_tile(gate_cell.x, y,
						WorldMap.Tile.ROAD if tile == WorldMap.Tile.SHALLOW_WATER \
								else WorldMap.Tile.BRIDGE)
			else:
				map.set_tile(gate_cell.x, y, WorldMap.Tile.ROAD)


func _gate_left_cell_candidates(map: WorldMap) -> Array[Vector2i]:
	var candidates: Array[Vector2i] = []
	var wall_cells := map.castle_wall_cells()
	if wall_cells.is_empty():
		return candidates
	var bottom_y: int = wall_cells[0].y
	for cell in wall_cells:
		bottom_y = maxi(bottom_y, cell.y)
	for cell in wall_cells:
		if cell.y != bottom_y or not wall_cells.has(cell + Vector2i.RIGHT):
			continue
		if not wall_cells.has(cell + Vector2i.LEFT * 2) \
				or not wall_cells.has(cell + Vector2i.RIGHT * 3):
			continue
		var valid := true
		for depth in range(1, GATEHOUSE_DEPTH + 1):
			var wall_y := bottom_y - depth
			for x in range(cell.x - 3, cell.x + 5):
				if not map.castle_contains_cell(Vector2i(x, wall_y)):
					valid = false
					break
			if not valid:
				break
		if not wall_cells.has(cell + Vector2i.LEFT * 3) \
				or not wall_cells.has(cell + Vector2i.RIGHT * 4):
			continue
		if valid:
			candidates.append(cell)
	return candidates


func _gatehouse_tower_cells(map: WorldMap) -> Array[Vector2i]:
	if map.gate_cells.size() != 2:
		return []
	var gate_y: int = map.gate_cells[0].y
	var inner_gate_y: int = map.inner_gate_cells[0].y
	return [
		Vector2i(map.gate_cells[0].x - 2, gate_y),
		Vector2i(map.gate_cells[1].x + 2, gate_y),
		Vector2i(map.inner_gate_cells[0].x - 2, inner_gate_y),
		Vector2i(map.inner_gate_cells[1].x + 2, inner_gate_y),
	]


func _midpoint_wall_tower_cells(map: WorldMap) -> Array[Vector2i]:
	var tower_cells: Array[Vector2i] = []
	for tower_data in _midpoint_wall_tower_positions(map):
		tower_cells.append(tower_data["cell"])
	return tower_cells


func _midpoint_wall_tower_positions(map: WorldMap) -> Array[Dictionary]:
	var tower_data: Array[Dictionary] = []
	var vertices := map.castle_wall_vertices()
	var wall_cells := map.castle_wall_cells()
	for index in vertices.size():
		var start := _vertex_world(map, vertices[index])
		var finish := _vertex_world(map, vertices[(index + 1) % vertices.size()])
		var edge := finish - start
		var length := edge.length()
		if length <= 0.0:
			continue
		var direction := edge / length
		var wall_ranges: Array[Vector2] = [Vector2(0.0, length)]
		for gatehouse: Dictionary in map.fortification_gatehouses:
			if int(gatehouse.get("edge_index", -1)) != index:
				continue
			var center: Vector2 = gatehouse["outer_center"]
			var center_distance := clampf((center - start).dot(direction), 0.0, length)
			var half_width := float(gatehouse.get("width", FortificationSystem.GATE_WIDTH)) \
					* 0.5 + FortificationSystem.GATE_CLEARANCE
			var remaining_ranges: Array[Vector2] = []
			for section in wall_ranges:
				if center_distance + half_width <= section.x \
						or center_distance - half_width >= section.y:
					remaining_ranges.append(section)
					continue
				if center_distance - half_width > section.x:
					remaining_ranges.append(Vector2(section.x,
							center_distance - half_width))
				if center_distance + half_width < section.y:
					remaining_ranges.append(Vector2(center_distance + half_width,
							section.y))
			wall_ranges = remaining_ranges

		for section in wall_ranges:
			if section.y - section.x < MIN_WALL_TOWER_SPAN:
				continue
			var midpoint := start + direction * (section.x + section.y) * 0.5
			var midpoint_cell := map.to_grid(midpoint)
			var nearest_cell := Vector2i(-1, -1)
			var nearest_distance := INF
			for cell in wall_cells:
				if map.get_tile(cell.x, cell.y) != WorldMap.Tile.WALL:
					continue
				var distance := Vector2(cell).distance_squared_to(midpoint_cell)
				if distance < nearest_distance:
					nearest_cell = cell
					nearest_distance = distance
			if nearest_cell.x >= 0:
				tower_data.append({
					"edge_index": index,
					"cell": nearest_cell,
					"world_position": midpoint,
				})
	return tower_data


func _vertex_world(_map: WorldMap, vertex: Vector2i) -> Vector2:
	return Vector2(vertex) * WorldMap.TILE_SIZE \
			+ Vector2.ONE * WorldMap.TILE_SIZE * 0.5


func _wall_edge_inward_direction(map: WorldMap, edge_index: int) -> Vector2:
	var vertices := map.castle_wall_vertices()
	if edge_index < 0 or edge_index >= vertices.size():
		return Vector2.ZERO
	var start := _vertex_world(map, vertices[edge_index])
	var finish := _vertex_world(map, vertices[(edge_index + 1) % vertices.size()])
	var inward := (finish - start).normalized().rotated(PI * 0.5)
	if not map.castle_contains_cell(map.to_grid(
			(start + finish) * 0.5 + inward * WorldMap.TILE_SIZE)):
		inward = -inward
	return inward


func _generate_residential_district(map: WorldMap, random: RandomNumberGenerator,
		occupied: Array[Rect2i], wall_clearance: Dictionary,
		zones: Array[Dictionary]) -> void:
	_generate_residential_paths(map, zones, wall_clearance)
	var candidates_by_row: Dictionary = {}
	for house in RESIDENTIAL_HOUSES:
		var width: int = house["w"]
		var height: int = house["h"]
		for zone_data: Dictionary in zones:
			var zone_bounds: Rect2i = zone_data["bounds"]
			var inset := ceili(RESIDENTIAL_PATH_MARGIN_PIXELS / WorldMap.TILE_SIZE)
			var building_area := Rect2i(
					zone_bounds.position + Vector2i.ONE * inset,
					zone_bounds.size - Vector2i.ONE * inset * 2)
			for y in range(building_area.position.y,
					building_area.end.y - height + 1):
				for x in range(building_area.position.x,
						building_area.end.x - width + 1):
					var cell := Vector2i(x, y)
					var footprint_bounds := Rect2i(cell, Vector2i(width, height))
					var door := Vector2i(x + int(house["door_x"]), y + height)
					if not building_area.encloses(footprint_bounds) \
							or not map.castle_contains_cell(door):
						continue
					var clear := true
					for dy in height:
						for dx in width:
							var footprint := cell + Vector2i(dx, dy)
							if not map.castle_contains_cell(footprint) \
									or wall_clearance.has(footprint) \
									or map.get_tile(footprint.x, footprint.y) \
											!= WorldMap.Tile.COURTYARD:
								clear = false
								break
						if not clear:
							break
					if wall_clearance.has(door):
						continue
					if not clear or map.get_tile(door.x, door.y) \
							not in [WorldMap.Tile.COURTYARD, WorldMap.Tile.ROAD]:
						continue
					if not candidates_by_row.has(y):
						candidates_by_row[y] = []
					var row_candidates: Array = candidates_by_row[y]
					for _weight in int(house["weight"]):
						row_candidates.append({
							"cell": cell,
							"door_cell": door,
							"house": house,
							"zone_id": zone_data["id"],
						})

	var candidate_rows: Array[int] = []
	for row_y in candidates_by_row.keys():
		candidate_rows.append(int(row_y))
	candidate_rows.sort()
	var residential_rows: Array[int] = []
	var next_residential_row := -1000000
	for row_y in candidate_rows:
		if row_y >= next_residential_row:
			residential_rows.append(row_y)
			next_residential_row = row_y + RESIDENTIAL_ROW_SPACING

	var density := clampf(RESIDENTIAL_DENSITY, 0.0, 1.0)
	var minimum_house_count := clampi(
			roundi(RESIDENTIAL_MAX_HOUSES * density),
			RESIDENTIAL_MIN_HOUSES, RESIDENTIAL_MAX_HOUSES)
	var house_count := random.randi_range(
			minimum_house_count, RESIDENTIAL_MAX_HOUSES)
	var placed := 0
	for row_y in residential_rows:
		if placed >= house_count:
			break
		var row_candidates: Array = candidates_by_row[row_y]
		row_candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var cell_a: Vector2i = a["cell"]
			var cell_b: Vector2i = b["cell"]
			return cell_a.x < cell_b.x
		)
		var next_allowed_x := map.castle_cell_bounds().position.x + 1
		var candidate_index := 0
		while candidate_index < row_candidates.size() and placed < house_count:
			var candidate_cell: Vector2i = row_candidates[candidate_index]["cell"]
			var alternatives: Array[Dictionary] = []
			while candidate_index < row_candidates.size():
				var candidate: Dictionary = row_candidates[candidate_index]
				var cell: Vector2i = candidate["cell"]
				if cell.x != candidate_cell.x:
					break
				alternatives.append(candidate)
				candidate_index += 1
			if candidate_cell.x < next_allowed_x:
				continue
			alternatives.shuffle()
			for candidate in alternatives:
				var cell: Vector2i = candidate["cell"]
				var door_cell: Vector2i = candidate["door_cell"]
				var house: Dictionary = candidate["house"]
				var width: int = house["w"]
				var height: int = house["h"]
				var reserved_footprint := Rect2i(cell,
						Vector2i(width, height)).grow(MIN_HOUSE_SPACING)
				var overlaps := false
				for reserved in occupied:
					if reserved_footprint.intersects(reserved):
						overlaps = true
						break
				if overlaps:
					continue
				var kind := "house_a" if random.randf() < 0.5 else "house_b"
				var roof: String = RESIDENTIAL_ROOFS[random.randi_range(
						0, RESIDENTIAL_ROOFS.size() - 1)]
				var compound := random.randf() < COMPOUND_HOUSE_CHANCE
				var roof_sprite := "roof_modules_new_1x" if compound \
						else _pick_residential_roof(random)
				if not RESIDENTIAL_SPRITE_SIZES.has(roof_sprite):
					push_error("CastleGenerator: unknown residential roof %s" % roof_sprite)
					continue
				var roof_module_index := random.randi_range(0, 2) if compound else -1
				var roof_addon: String = RESIDENTIAL_ROOF_ADDONS[random.randi_range(
						0, RESIDENTIAL_ROOF_ADDONS.size() - 1)] if compound else ""
				var roof_addon_anchor := Vector2i(
						random.randi_range(0, 1), random.randi_range(0, 1))
				var roof_prop: String = RESIDENTIAL_ROOF_PROPS[random.randi_range(
						0, RESIDENTIAL_ROOF_PROPS.size() - 1)] \
						if random.randf() < 0.45 else ""
				var roof_prop_anchor := Vector2i(
						random.randi_range(0, 1), random.randi_range(0, 1))
				var sprite_scale := random.randf_range(0.85, 1.25)
				_add_house(map, cell, width, height, kind, roof,
						door_cell, str(house["shape"]), str(candidate["zone_id"]),
						roof_sprite, roof_module_index, roof_addon,
						roof_addon_anchor, roof_prop, roof_prop_anchor, sprite_scale)
				occupied.append(Rect2i(cell, Vector2i(width, height)))
				next_allowed_x = cell.x + width + MIN_HOUSE_SPACING
				placed += 1
				break


func _generate_residential_paths(map: WorldMap, zones: Array[Dictionary],
		wall_clearance: Dictionary) -> void:
	for zone_data: Dictionary in zones:
		var bounds: Rect2i = zone_data["bounds"]
		var path_bounds := bounds.grow(RESIDENTIAL_PATH_WIDTH_TILES)
		for y in range(path_bounds.position.y, path_bounds.end.y):
			for x in range(path_bounds.position.x, path_bounds.end.x):
				var cell := Vector2i(x, y)
				if bounds.has_point(cell) or wall_clearance.has(cell):
					continue
				if _set_castle_road(map, cell):
					map.castle_road_cells[cell] = true


func _pick_residential_roof(random: RandomNumberGenerator) -> String:
	var total_weight := 0
	for weight_value in RESIDENTIAL_ROOF_WEIGHTS.values():
		total_weight += int(weight_value)
	if total_weight <= 0:
		push_error("CastleGenerator: residential roof weights must be positive")
		return ""
	var roll := random.randi_range(1, total_weight)
	for sprite_key in RESIDENTIAL_ROOF_WEIGHTS:
		roll -= int(RESIDENTIAL_ROOF_WEIGHTS[sprite_key])
		if roll <= 0:
			return str(sprite_key)
	push_error("CastleGenerator: residential roof weights have no selectable sprite")
	return ""


func _connect_house_doors_to_roads(map: WorldMap,
		random: RandomNumberGenerator) -> void:
	for building in map.buildings:
		var door_cell: Vector2i = building["door_cell"]
		if map.get_tile(door_cell.x, door_cell.y) == WorldMap.Tile.ROAD:
			map.castle_road_cells[door_cell] = true
			continue
		var path := _find_path_to_castle_road(map, random, door_cell)
		if path.is_empty():
			push_error("CastleGenerator: cannot connect building at %s to a road" % str(
					building["cell"]))
			continue
		for cell in path:
			if map.get_tile(cell.x, cell.y) == WorldMap.Tile.COURTYARD:
				map.set_tile(cell.x, cell.y, WorldMap.Tile.ROAD)
				map.castle_road_cells[cell] = true


func _find_path_to_castle_road(map: WorldMap, random: RandomNumberGenerator,
		start: Vector2i) -> Array[Vector2i]:
	if map.get_tile(start.x, start.y) not in [
			WorldMap.Tile.COURTYARD, WorldMap.Tile.ROAD]:
		return []
	var came_from: Dictionary = {start: Vector2i(-1, -1)}
	var queue: Array[Vector2i] = [start]
	var target := Vector2i(-1, -1)
	var directions: Array[Vector2i] = [
		Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT,
	]
	while not queue.is_empty():
		var current: Vector2i = queue.pop_front()
		if map.get_tile(current.x, current.y) == WorldMap.Tile.ROAD:
			target = current
			break
		var direction_offset := random.randi_range(0, directions.size() - 1)
		for index in directions.size():
			var next_cell := current + directions[
					(index + direction_offset) % directions.size()]
			if came_from.has(next_cell) or not map.castle_contains_cell(next_cell):
				continue
			var next_tile := map.get_tile(next_cell.x, next_cell.y)
			if next_tile not in [WorldMap.Tile.COURTYARD, WorldMap.Tile.ROAD]:
				continue
			came_from[next_cell] = current
			queue.append(next_cell)
	if target == Vector2i(-1, -1):
		return []
	var path: Array[Vector2i] = []
	var current := target
	while current != Vector2i(-1, -1):
		path.append(current)
		current = came_from[current]
	path.reverse()
	return path


func _wall_clearance_cells(wall_cells: Array[Vector2i]) -> Dictionary:
	var blocked: Dictionary = {}
	for wall_cell in wall_cells:
		for dy in range(-CASTLE_WALL_CLEARANCE, CASTLE_WALL_CLEARANCE + 1):
			for dx in range(-CASTLE_WALL_CLEARANCE, CASTLE_WALL_CLEARANCE + 1):
				blocked[wall_cell + Vector2i(dx, dy)] = true
	return blocked


func _build_gatehouse(map: WorldMap) -> Array[Vector2i]:
	var gatehouse_walls: Array[Vector2i] = []
	if map.gate_cells.size() != 2:
		return gatehouse_walls
	var gate_y: int = map.gate_cells[0].y
	var side_x := [map.gate_cells[0].x - 2, map.gate_cells[1].x + 2]
	for depth in range(1, GATEHOUSE_DEPTH + 1):
		for x in side_x:
			var wall_cell := Vector2i(int(x), gate_y - depth)
			if map.castle_contains_cell(wall_cell) \
					and map.get_tile(wall_cell.x, wall_cell.y) \
							in [WorldMap.Tile.COURTYARD, WorldMap.Tile.ROAD]:
				map.set_tile(wall_cell.x, wall_cell.y, WorldMap.Tile.WALL)
				gatehouse_walls.append(wall_cell)
	var inner_gate_y: int = map.inner_gate_cells[0].y
	for x in range(map.gate_cells[0].x - 2, map.gate_cells[1].x + 3):
		var connector_cell := Vector2i(x, inner_gate_y)
		if connector_cell in map.inner_gate_cells:
			continue
		if map.castle_contains_cell(connector_cell) \
				and map.get_tile(connector_cell.x, connector_cell.y) \
						in [WorldMap.Tile.COURTYARD, WorldMap.Tile.ROAD]:
			map.set_tile(connector_cell.x, connector_cell.y, WorldMap.Tile.WALL)
			gatehouse_walls.append(connector_cell)
	for tower_cell in _gatehouse_tower_cells(map):
		if map.castle_contains_cell(tower_cell) \
				and map.get_tile(tower_cell.x, tower_cell.y) \
						in [WorldMap.Tile.COURTYARD, WorldMap.Tile.ROAD]:
			map.set_tile(tower_cell.x, tower_cell.y, WorldMap.Tile.WALL)
			gatehouse_walls.append(tower_cell)
	return gatehouse_walls


func _generate_perimeter_trail(map: WorldMap, wall_cells: Array[Vector2i]) -> void:
	var distance_by_cell: Dictionary = {}
	var queue: Array[Vector2i] = []
	for wall_cell in wall_cells:
		distance_by_cell[wall_cell] = 0
		queue.append(wall_cell)
	var directions: Array[Vector2i] = [
		Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT,
	]
	var max_distance := CITY_WALL_SETBACK_TILES \
			+ PERIMETER_TRAIL_WIDTH_TILES - 1
	var head := 0
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		var distance := int(distance_by_cell[cell])
		if distance >= max_distance:
			continue
		for offset in directions:
			var neighbor := cell + offset
			if distance_by_cell.has(neighbor) or not map.castle_contains_cell(neighbor):
				continue
			distance_by_cell[neighbor] = distance + 1
			queue.append(neighbor)
	for cell: Vector2i in distance_by_cell:
		var distance := int(distance_by_cell[cell])
		if distance < CITY_WALL_SETBACK_TILES \
				or distance > max_distance:
			continue
		if _set_castle_road(map, cell):
			map.castle_ring_road_cells[cell] = true


func _generate_castle_roads(map: WorldMap, gate_y: int, bounds: Rect2i,
		inner_bounds: Rect2i) -> void:
	var center := map.castle_position
	var road_x: int = map.gate_cells[0].x
	for y in range(gate_y - 1, bounds.position.y + 1, -1):
		for lane in 2:
			_set_castle_road(map, Vector2i(road_x + lane, y))

	var left_divider_x := center.x - PLAZA_HALF_SIZE.x - 1
	var right_divider_x := center.x + PLAZA_HALF_SIZE.x + 1
	for y in range(bounds.position.y + 1, bounds.end.y - 1):
		for lane in INTERNAL_TRAIL_WIDTH_TILES:
			_set_castle_road(map, Vector2i(left_divider_x + lane, y))
			_set_castle_road(map, Vector2i(right_divider_x + lane, y))

	for horizontal_offset: int in [
			-PLAZA_HALF_SIZE.y - INTERNAL_TRAIL_WIDTH_TILES,
			PLAZA_HALF_SIZE.y + 1,
	]:
		var road_y: int = center.y + horizontal_offset
		for x in range(inner_bounds.position.x, inner_bounds.end.x):
			for lane in INTERNAL_TRAIL_WIDTH_TILES:
				_set_castle_road(map, Vector2i(x, road_y + lane))

	for cell: Vector2i in map.castle_ring_road_cells:
		if map.get_tile(cell.x, cell.y) == WorldMap.Tile.ROAD:
			map.castle_road_cells[cell] = true


func _set_castle_road(map: WorldMap, cell: Vector2i) -> bool:
	if not map.castle_contains_cell(cell):
		return false
	var tile := map.get_tile(cell.x, cell.y)
	if tile == WorldMap.Tile.COURTYARD:
		map.set_tile(cell.x, cell.y, WorldMap.Tile.ROAD)
		map.castle_road_cells[cell] = true
		return true
	if tile == WorldMap.Tile.ROAD:
		map.castle_road_cells[cell] = true
		return true
	return false


func _find_building_cell(map: WorldMap, random: RandomNumberGenerator, size: Vector2i,
		door_x: int, footprint: Array[Vector2i], wall_clearance: Dictionary,
		occupied: Array[Rect2i], zone: Rect2i, prefer_top: bool = false) -> Vector2i:
	var candidates: Array[Vector2i] = []
	var bounds := map.castle_cell_bounds()
	for y in range(bounds.position.y + 1, bounds.end.y - size.y + 1):
		for x in range(bounds.position.x + 1, bounds.end.x - size.x + 1):
			var cell := Vector2i(x, y)
			var door := cell + Vector2i(door_x, size.y)
			if cell.x < zone.position.x or cell.y < zone.position.y \
					or cell.x + size.x > zone.end.x \
					or cell.y + size.y > zone.end.y:
				continue
			if not map.castle_contains_cell(door) or wall_clearance.has(door):
				continue
			if map.get_tile(door.x, door.y) not in [
					WorldMap.Tile.COURTYARD, WorldMap.Tile.ROAD]:
				continue
			var clear := true
			for dy in size.y:
				for dx in size.x:
					var bounds_cell := cell + Vector2i(dx, dy)
					if not map.castle_contains_cell(bounds_cell) \
							or wall_clearance.has(bounds_cell):
						clear = false
						break
				if not clear:
					break
			if not clear:
				continue
			for offset in footprint:
				var building_cell := cell + offset
				if wall_clearance.has(building_cell) \
						or not map.castle_contains_cell(building_cell) \
						or map.get_tile(building_cell.x, building_cell.y) \
								!= WorldMap.Tile.COURTYARD:
					clear = false
					break
			if not clear:
				continue
			var reserved := Rect2i(cell, size).grow(CASTLE_BUILDING_SPACING)
			for occupied_rect in occupied:
				if reserved.intersects(occupied_rect):
					clear = false
					break
			if clear:
				candidates.append(cell)
	if candidates.is_empty():
		return Vector2i(-1, -1)
	if prefer_top:
		var topmost := candidates[0]
		for candidate in candidates:
			if candidate.y < topmost.y or (candidate.y == topmost.y
					and candidate.x < topmost.x):
				topmost = candidate
		return topmost
	return candidates[random.randi_range(0, candidates.size() - 1)]


func _rect_cells(size: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in size.y:
		for x in size.x:
			cells.append(Vector2i(x, y))
	return cells


func _add_atlas_building(map: WorldMap, cell: Vector2i, kind: String,
		sprite_key: String, size: Vector2i, door_x: int,
		footprint: Array[Vector2i], section: String, zone_id: String) -> void:
	for offset in footprint:
		map.set_tile(cell.x + offset.x, cell.y + offset.y, WorldMap.Tile.BUILDING)
	var building := {
		"kind": kind,
		"cell": cell,
		"w": size.x,
		"h": size.y,
		"district": "castle",
		"section": section,
		"zone_id": zone_id,
		"sprite_key": sprite_key,
		"door_cell": cell + Vector2i(door_x, size.y),
	}
	map.buildings.append(building)


func _add_house(map: WorldMap, cell: Vector2i, width: int, height: int,
		kind: String, roof: String, door_cell: Vector2i, sprite_shape: String,
		zone_id: String, roof_sprite: String, roof_module_index: int,
		roof_addon: String, roof_addon_anchor: Vector2i, roof_prop: String,
		roof_prop_anchor: Vector2i, sprite_scale: float) -> void:
	for dy in height:
		for dx in width:
			map.set_tile(cell.x + dx, cell.y + dy, WorldMap.Tile.BUILDING)
	var footprint_size := Vector2(width, height) * WorldMap.TILE_SIZE
	var source_size := Vector2(RESIDENTIAL_SPRITE_SIZES[roof_sprite])
	var fit_scale := minf(footprint_size.x / source_size.x,
			footprint_size.y / source_size.y)
	var visual_size := source_size * fit_scale * sprite_scale
	var visual_bounds := Rect2(
			Vector2(cell) * WorldMap.TILE_SIZE
					+ (footprint_size - visual_size) * 0.5,
			visual_size)
	var building := {
		"kind": kind,
		"cell": cell,
		"w": width,
		"h": height,
		"roof": roof,
		"district": "castle",
		"section": "residential",
		"zone_id": zone_id,
		"residence": true,
		"door_cell": door_cell,
		"sprite_shape": sprite_shape,
		"roof_sprite": roof_sprite,
		"roof_module_index": roof_module_index,
		"roof_addon": roof_addon,
		"roof_addon_anchor": roof_addon_anchor,
		"roof_prop": roof_prop,
		"roof_prop_anchor": roof_prop_anchor,
		"sprite_scale": sprite_scale,
		"visual_bounds": visual_bounds,
	}
	map.buildings.append(building)


func _special_buildings_zone(center: Vector2i, plaza: Rect2i) -> Rect2i:
	var top := plaza.position.y - 8
	var bottom := plaza.position.y - 1
	return Rect2i(Vector2i(center.x - SPECIAL_SECTION_HALF_WIDTH, top),
			Vector2i(SPECIAL_SECTION_HALF_WIDTH * 2 + 1, maxi(0, bottom - top)))


func _inner_city_bounds(bounds: Rect2i) -> Rect2i:
	var margin := CITY_REGION_MARGIN_TILES
	return Rect2i(
			bounds.position + Vector2i.ONE * margin,
			Vector2i(
					maxi(0, bounds.size.x - margin * 2),
					maxi(0, bounds.size.y - margin * 2)))


func _warehouse_zone(inner_bounds: Rect2i, center: Vector2i) -> Dictionary:
	var position := Vector2i(
			center.x + WAREHOUSE_SECTION_OFFSET,
			center.y + WAREHOUSE_SECTION_TOP_OFFSET)
	var available := inner_bounds.end - position
	var minimum_size := Vector2i(
			maxi(MIN_DISTRICT_SIZE.x, WAREHOUSE_SIZE.x * 2 + 1),
			maxi(MIN_DISTRICT_SIZE.y, WAREHOUSE_SIZE.y * 2 + 1))
	var target_size := Vector2i(
			maxi(minimum_size.x, roundi(inner_bounds.size.x * WAREHOUSE_DISTRICT_RATIO)),
			maxi(minimum_size.y, roundi(inner_bounds.size.y * WAREHOUSE_DISTRICT_RATIO)))
	var bounds := Rect2i(position, Vector2i(
			mini(maxi(0, available.x), target_size.x),
			mini(maxi(0, available.y), target_size.y)))
	return {"id": "warehouse_southeast", "bounds": bounds}


func _residential_zones(inner_bounds: Rect2i, center: Vector2i,
		warehouse_zone: Dictionary) -> Array[Dictionary]:
	var zones: Array[Dictionary] = []
	var west_end_x := center.x - PLAZA_HALF_SIZE.x - 1
	var east_start_x := center.x + PLAZA_HALF_SIZE.x + 1 \
			+ INTERNAL_TRAIL_WIDTH_TILES
	var warehouse_bounds: Rect2i = warehouse_zone["bounds"]
	var warehouse_top := warehouse_bounds.position.y
	var west_bounds := Rect2i(
			inner_bounds.position,
			Vector2i(maxi(0, west_end_x - inner_bounds.position.x),
					inner_bounds.size.y))
	var east_bounds := Rect2i(
			Vector2i(east_start_x, inner_bounds.position.y),
			Vector2i(maxi(0, inner_bounds.end.x - east_start_x),
					maxi(0, warehouse_top - inner_bounds.position.y)))
	if west_bounds.size.x >= MIN_DISTRICT_SIZE.x \
			and west_bounds.size.y >= MIN_DISTRICT_SIZE.y:
		zones.append({"id": "residential_west", "bounds": west_bounds})
	if east_bounds.size.x >= MIN_DISTRICT_SIZE.x \
			and east_bounds.size.y >= MIN_DISTRICT_SIZE.y:
		zones.append({"id": "residential_east", "bounds": east_bounds})
	return zones


func _add_district(map: WorldMap, district_id: String, kind: String,
		bounds: Rect2i) -> void:
	if bounds.size.x <= 0 or bounds.size.y <= 0:
		return
	map.castle_districts.append({
		"id": district_id,
		"kind": kind,
		"bounds": bounds,
	})
