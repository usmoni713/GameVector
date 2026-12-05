class_name CastleGenerator
extends RefCounted
## Подсистема 3: процедурная крепость игрока и её внутренние кварталы.

const FortificationSystem = preload("res://scripts/worldgen/fortification_system.gd")
const KIND_ROUND_WOOD := "round_wood"
const KIND_SQUARE_WOOD := "square_wood"
const CASTLE_WALL_CLEARANCE := 4
const GATE_TOWER_BUILDING_CLEARANCE := 6
const MIN_WALL_TOWER_SPAN_CELLS := 24.0
const MIN_WALL_TOWER_SPAN := MIN_WALL_TOWER_SPAN_CELLS * WorldMap.TILE_SIZE
const CASTLE_BUILDING_SPACING := 1
const WAREHOUSE_BUILDING_SPACING := 2
const GATEHOUSE_DEPTH := 7
const PLAZA_HALF_SIZE := Vector2i(6, 5)
const SPECIAL_SECTION_HALF_WIDTH := 5
const WAREHOUSE_SECTION_OFFSET := 11
const WAREHOUSE_SECTION_WIDTH := 6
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
const RESIDENTIAL_ROW_SPACING := 4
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
	var warehouse_zone := _warehouse_zone(bounds, center, plaza_rect)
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
	_generate_castle_roads(map, random, gate_y, bounds)
	var occupied: Array[Rect2i] = []
	var chapel_cell := _find_building_cell(map, random, CHAPEL_SIZE, CHAPEL_DOOR_X,
			CHAPEL_FOOTPRINT, wall_clearance, occupied, special_zone)
	if chapel_cell == Vector2i(-1, -1):
		push_error("CastleGenerator: cannot place atlas chapel inside castle")
		return
	_add_atlas_building(map, chapel_cell, "chapel", CHAPEL_SPRITE, CHAPEL_SIZE,
			CHAPEL_DOOR_X, CHAPEL_FOOTPRINT, "special")
	occupied.append(Rect2i(chapel_cell, CHAPEL_SIZE).grow(CASTLE_BUILDING_SPACING))

	var warehouse_footprint := _rect_cells(WAREHOUSE_SIZE)
	var warehouse_occupied := occupied.duplicate()
	for warehouse_sprite_value in WAREHOUSE_SPRITES:
		var warehouse_sprite: String = str(warehouse_sprite_value)
		var warehouse_cell := _find_building_cell(map, random, WAREHOUSE_SIZE,
				WAREHOUSE_DOOR_X, warehouse_footprint, wall_clearance, warehouse_occupied,
				warehouse_zone, true)
		if warehouse_cell == Vector2i(-1, -1):
			push_error("CastleGenerator: cannot place required atlas warehouse %s inside castle" \
					% warehouse_sprite)
			return
		_add_atlas_building(map, warehouse_cell, "warehouse", warehouse_sprite,
				WAREHOUSE_SIZE, WAREHOUSE_DOOR_X, warehouse_footprint, "warehouse")
		var warehouse_rect := Rect2i(warehouse_cell, WAREHOUSE_SIZE)
		warehouse_occupied.append(warehouse_rect.grow(WAREHOUSE_BUILDING_SPACING))
		occupied.append(warehouse_rect.grow(CASTLE_BUILDING_SPACING))

	_generate_residential_district(map, random, occupied, wall_clearance,
			[plaza_rect, special_zone])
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
			"kind": KIND_ROUND_WOOD,
			"size": "large",
			"level": FortificationSystem.WOOD_LEVEL,
			"hp": FortificationSystem.TOWER_WOOD_HP,
			"max_hp": FortificationSystem.TOWER_WOOD_HP,
			"armor": FortificationSystem.WOOD_ARMOR,
		})
	for edge_data in _midpoint_wall_tower_positions(map):
		var tower_cell: Vector2i = edge_data["cell"]
		map.towers.append({
			"cell": tower_cell,
			"world_position": edge_data["world_position"],
			"kind": KIND_SQUARE_WOOD,
			"size": "large",
			"level": FortificationSystem.WOOD_LEVEL,
			"hp": FortificationSystem.TOWER_WOOD_HP,
			"max_hp": FortificationSystem.TOWER_WOOD_HP,
			"armor": FortificationSystem.WOOD_ARMOR,
		})
	for tower_cell in _gatehouse_tower_cells(map):
		map.towers.append({
			"cell": tower_cell,
			"world_position": map.to_world(tower_cell),
			"kind": KIND_ROUND_WOOD,
			"size": "large",
			"level": FortificationSystem.WOOD_LEVEL,
			"hp": FortificationSystem.TOWER_WOOD_HP,
			"max_hp": FortificationSystem.TOWER_WOOD_HP,
			"armor": FortificationSystem.WOOD_ARMOR,
		})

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
		Vector2i(map.gate_cells[0].x - 3, gate_y),
		Vector2i(map.gate_cells[1].x + 3, gate_y),
		Vector2i(map.inner_gate_cells[0].x - 3, inner_gate_y),
		Vector2i(map.inner_gate_cells[1].x + 3, inner_gate_y),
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
					"cell": nearest_cell,
					"world_position": midpoint,
				})
	return tower_data


func _vertex_world(_map: WorldMap, vertex: Vector2i) -> Vector2:
	return Vector2(vertex) * WorldMap.TILE_SIZE \
			+ Vector2.ONE * WorldMap.TILE_SIZE * 0.5


func _generate_residential_district(map: WorldMap, random: RandomNumberGenerator,
		occupied: Array[Rect2i], wall_clearance: Dictionary,
		restricted_zones: Array[Rect2i]) -> void:
	var candidates_by_row: Dictionary = {}
	var bounds := map.castle_cell_bounds()
	for house in RESIDENTIAL_HOUSES:
		var width: int = house["w"]
		var height: int = house["h"]
		for y in range(bounds.position.y + 1, bounds.end.y - height + 1):
			for x in range(bounds.position.x + 1, bounds.end.x - width + 1):
				var cell := Vector2i(x, y)
				var door := Vector2i(x + int(house["door_x"]), y + height)
				if _building_intersects_zones(cell, Vector2i(width, height), door,
						restricted_zones):
					continue
				if not map.castle_contains_cell(door):
					continue
				var clear := true
				for dy in height:
					for dx in width:
						var footprint := Vector2i(x + dx, y + dy)
						if not map.castle_contains_cell(footprint) \
								or wall_clearance.has(footprint) \
								or map.get_tile(footprint.x, footprint.y) != WorldMap.Tile.COURTYARD:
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
				for weight in int(house["weight"]):
					row_candidates.append({
						"cell": cell,
						"door_cell": door,
						"house": house,
					})

	var candidate_rows: Array[int] = []
	for row_y in candidates_by_row.keys():
		candidate_rows.append(int(row_y))
	candidate_rows.shuffle()
	var residential_rows: Array[int] = []
	for row_y in candidate_rows:
		var has_neighboring_row := false
		for selected_row_y in residential_rows:
			if absi(row_y - selected_row_y) < RESIDENTIAL_ROW_SPACING:
				has_neighboring_row = true
				break
		if not has_neighboring_row:
			residential_rows.append(row_y)

	var house_count := random.randi_range(32, 40)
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
		var next_allowed_x := bounds.position.x + 1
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
				var reserved_footprint := Rect2i(cell, Vector2i(width, height)).grow(1)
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
				_add_house(map, cell, width, height, kind, roof,
						door_cell, str(house["shape"]))
				occupied.append(reserved_footprint)
				next_allowed_x = cell.x + width + 2
				placed += 1
				break


func _connect_house_doors_to_roads(map: WorldMap,
		random: RandomNumberGenerator) -> void:
	for building in map.buildings:
		if not bool(building.get("residence", false)):
			continue
		var door_cell: Vector2i = building["door_cell"]
		if map.get_tile(door_cell.x, door_cell.y) == WorldMap.Tile.ROAD:
			continue
		var path := _find_path_to_castle_road(map, random, door_cell)
		if path.is_empty():
			push_error("CastleGenerator: cannot connect house at %s to a road" % str(
					building["cell"]))
			continue
		for cell in path:
			if map.get_tile(cell.x, cell.y) == WorldMap.Tile.COURTYARD:
				map.set_tile(cell.x, cell.y, WorldMap.Tile.ROAD)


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
	var side_x := [map.gate_cells[0].x - 1, map.gate_cells[1].x + 1]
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


func _generate_castle_roads(map: WorldMap, random: RandomNumberGenerator,
		gate_y: int, bounds: Rect2i) -> void:
	var center := map.castle_position
	var main_road_cells: Array[Vector2i] = []
	var road_x: int = map.gate_cells[0].x
	for y in range(gate_y - 1, bounds.position.y + 1, -1):
		var main_cell := Vector2i(road_x, y)
		if _set_castle_road(map, main_cell):
			main_road_cells.append(main_cell)
		if y == gate_y - 1:
			var other_gate_approach := Vector2i(map.gate_cells[1].x, y)
			if _set_castle_road(map, other_gate_approach):
				main_road_cells.append(other_gate_approach)
		if y < gate_y - GATEHOUSE_DEPTH and y > bounds.position.y + 5 \
				and random.randf() < 0.18:
			var next_x := clampi(road_x + random.randi_range(-1, 1),
					center.x - 2, center.x + 2)
			if next_x != road_x \
					and map.castle_contains_cell(Vector2i(next_x, y - 1)):
				var step := 1 if next_x > road_x else -1
				var connector_x := road_x
				while connector_x != next_x:
					connector_x += step
					var connector := Vector2i(connector_x, y)
					if _set_castle_road(map, connector):
						main_road_cells.append(connector)
				road_x = next_x

	var cross_y := center.y + random.randi_range(-4, 4)
	var cross_half_width := random.randi_range(7, maxi(8, bounds.size.x / 4))
	for x in range(center.x - cross_half_width, center.x + cross_half_width + 1):
		_set_castle_road(map, Vector2i(x, cross_y))

	var branch_origins: Array[Vector2i] = []
	for road_cell in main_road_cells:
		if absi(road_cell.y - center.y) <= 10:
			branch_origins.append(road_cell)
	if branch_origins.is_empty():
		return
	for branch in random.randi_range(2, 4):
		var start: Vector2i = branch_origins[
				random.randi_range(0, branch_origins.size() - 1)]
		var direction := Vector2i.LEFT if random.randf() < 0.5 else Vector2i.RIGHT
		var current := start
		for step in random.randi_range(7, 14):
			if step > 0 and step % 3 == 0 and random.randf() < 0.65:
				var vertical_step := Vector2i.UP if random.randf() < 0.5 else Vector2i.DOWN
				var side_cell := current + vertical_step
				if not _set_castle_road(map, side_cell):
					break
				current = side_cell
			var next_cell := current + direction
			if not _set_castle_road(map, next_cell):
				break
			current = next_cell


func _set_castle_road(map: WorldMap, cell: Vector2i) -> bool:
	if not map.castle_contains_cell(cell):
		return false
	var tile := map.get_tile(cell.x, cell.y)
	if tile == WorldMap.Tile.COURTYARD:
		map.set_tile(cell.x, cell.y, WorldMap.Tile.ROAD)
		return true
	return tile == WorldMap.Tile.ROAD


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
					or cell.y + size.y >= zone.end.y:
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
		footprint: Array[Vector2i], section: String) -> void:
	for offset in footprint:
		map.set_tile(cell.x + offset.x, cell.y + offset.y, WorldMap.Tile.BUILDING)
	var building := {
		"kind": kind,
		"cell": cell,
		"w": size.x,
		"h": size.y,
		"district": "castle",
		"section": section,
		"sprite_key": sprite_key,
		"door_cell": cell + Vector2i(door_x, size.y),
	}
	map.buildings.append(building)


func _add_house(map: WorldMap, cell: Vector2i, width: int, height: int,
		kind: String, roof: String, door_cell: Vector2i, sprite_shape: String) -> void:
	for dy in height:
		for dx in width:
			map.set_tile(cell.x + dx, cell.y + dy, WorldMap.Tile.BUILDING)
	var building := {
		"kind": kind,
		"cell": cell,
		"w": width,
		"h": height,
		"roof": roof,
		"district": "castle",
		"section": "residential",
		"residence": true,
		"door_cell": door_cell,
		"sprite_shape": sprite_shape,
	}
	map.buildings.append(building)


func _special_buildings_zone(center: Vector2i, plaza: Rect2i) -> Rect2i:
	var top := plaza.position.y - 8
	var bottom := plaza.position.y - 1
	return Rect2i(Vector2i(center.x - SPECIAL_SECTION_HALF_WIDTH, top),
			Vector2i(SPECIAL_SECTION_HALF_WIDTH * 2 + 1, maxi(0, bottom - top)))


func _warehouse_zone(bounds: Rect2i, center: Vector2i,
		plaza: Rect2i) -> Rect2i:
	var top := plaza.position.y
	var bottom := bounds.end.y - CASTLE_WALL_CLEARANCE - 1
	return Rect2i(Vector2i(center.x + WAREHOUSE_SECTION_OFFSET, top),
			Vector2i(WAREHOUSE_SECTION_WIDTH, maxi(0, bottom - top)))


func _building_intersects_zones(cell: Vector2i, size: Vector2i, door: Vector2i,
		zones: Array[Rect2i]) -> bool:
	var footprint := Rect2i(cell, size)
	for zone in zones:
		if zone.intersects(footprint) or zone.has_point(door):
			return true
	return false
