extends Node

const FortificationSystem = preload("res://scripts/worldgen/fortification_system.gd")
const GATEHOUSE_DEPTH := FortificationSystem.GATEHOUSE_DEPTH_CELLS
const CASTLE_WALL_BUILDING_CLEARANCE := CastleGenerator.CITY_WALL_SETBACK_TILES
const GATE_TOWER_BUILDING_CLEARANCE := CastleGenerator.GATE_TOWER_BUILDING_CLEARANCE


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var test_maps := [
		{"width": 108, "height": 78, "seed": 1101},
		{"width": 144, "height": 102, "seed": 2202},
		{"width": 192, "height": 132, "seed": 3303},
		{"width": 108, "height": 78, "seed": 4404},
		{"width": 108, "height": 78, "seed": 5505},
		{"width": 108, "height": 78, "seed": 6606},
		{"width": 128, "height": 92, "seed": 7707},
	]
	var shapes_seen: Dictionary = {}
	for test_map in test_maps:
		if not _check_map(test_map, shapes_seen):
			get_tree().quit(1)
			return
	if shapes_seen.size() < 3:
		push_error("Procedural castle generator did not produce enough distinct shapes")
		get_tree().quit(1)
		return
	print("Procedural castle generation tests passed")
	get_tree().quit(0)


func _check_map(test_map: Dictionary, shapes_seen: Dictionary) -> bool:
	var map := WorldMap.new()
	map.generate(test_map["width"], test_map["height"], test_map["seed"])
	shapes_seen[map.castle_shape] = true
	var atlas_file := FileAccess.open("res://assets_improved/pixel_kit_v3/atlases/buildings.json",
			FileAccess.READ)
	if atlas_file == null:
		push_error("Buildings atlas metadata is missing")
		return false
	var atlas_json: Variant = JSON.parse_string(atlas_file.get_as_text())
	atlas_file.close()
	if typeof(atlas_json) != TYPE_DICTIONARY:
		push_error("Buildings atlas metadata is invalid")
		return false
	var atlas_frames: Dictionary = atlas_json.get("frames", {})
	var structures_file := FileAccess.open("res://assets_improved/pixel_kit_v3/atlases/structures.json",
			FileAccess.READ)
	if structures_file == null:
		push_error("Structures atlas metadata is missing")
		return false
	var structures_json: Variant = JSON.parse_string(structures_file.get_as_text())
	structures_file.close()
	if typeof(structures_json) != TYPE_DICTIONARY:
		push_error("Structures atlas metadata is invalid")
		return false
	var structure_frames: Dictionary = structures_json.get("frames", {})
	var standard_tower_data: Dictionary = structure_frames.get("tower_std/round", {})
	var expanded_tower_data: Dictionary = structure_frames.get("tower_exp/round", {})
	var standard_tower_frame: Dictionary = standard_tower_data.get("frame", {})
	var expanded_tower_frame: Dictionary = expanded_tower_data.get("frame", {})
	var gate_data: Dictionary = structure_frames.get("gate_std/wood_open", {})
	var gate_cells: Array = gate_data.get("cells", [])
	if gate_cells.size() != 2 or int(gate_cells[0]) != 2 \
			or int(gate_cells[1]) != 1:
		push_error("Gate sprite must fit its two-cell opening without stretching")
		return false
	if int(expanded_tower_frame.get("w", 0)) <= int(standard_tower_frame.get("w", 0)) \
			or int(expanded_tower_frame.get("h", 0)) <= int(standard_tower_frame.get("h", 0)):
		push_error("Expanded castle tower sprite must be larger than the standard one")
		return false
	var tower_wall_ratio := FortificationSystem.ROUND_TOWER_DIAMETER \
			/ FortificationSystem.WALL_THICKNESS
	if tower_wall_ratio < 1.5 or tower_wall_ratio > 1.8 \
			or not FileAccess.file_exists(
					"res://assets_improved/pixel_native/structures/tower_wood.png"):
		push_error("Wooden towers must match the configured wall proportions")
		return false
	var wall_thickness_in_tiles := FortificationSystem.WALL_THICKNESS \
			/ WorldMap.TILE_SIZE
	var gate_width_in_tiles := FortificationSystem.GATE_WIDTH \
			/ WorldMap.TILE_SIZE
	if wall_thickness_in_tiles < 1.875 \
			or FortificationSystem.FORTIFICATION_SCALE < 2.5 \
			or gate_width_in_tiles < 3.0 or gate_width_in_tiles > 4.0 \
			or FortificationSystem.GATE_SUPPORT_DIAMETER \
					< FortificationSystem.WALL_THICKNESS:
		push_error("Castle fortifications must use the enlarged wall, tower, and gate scale")
		return false
	var bounds := map.castle_cell_bounds()
	var castle_wall_buffer: Dictionary = map.castle_wall_buffer_cells()
	if map.castle_wall_size() != bounds.size:
		push_error("Castle wall size does not match its generated bounds")
		return false
	if map.castle_shape == "square" and bounds.size.x != bounds.size.y:
		push_error("Generated square castle is not square")
		return false
	if map.castle_area_cells < WorldMap.CASTLE_MIN_AREA_CELLS \
			or map.castle_area_cells > WorldMap.CASTLE_MAX_AREA_CELLS \
			or map.castle_target_area_cells < WorldMap.CASTLE_MIN_AREA_CELLS \
			or map.castle_target_area_cells > WorldMap.CASTLE_MAX_AREA_CELLS \
			or map.castle_area_cells < map.castle_target_area_cells:
		push_error("Castle area did not grow to its target within the configured limits")
		return false
	if bounds.position.x < 0 or bounds.position.y < 0 \
			or bounds.end.x > map.columns or bounds.end.y > map.rows:
		push_error("Enlarged castle does not fit on the map")
		return false
	if map.cities.size() != 1:
		push_error("Map must contain only the player's castle, not random settlements")
		return false
	for message in map.validation_log:
		if str(message).begins_with("Путь от южного края отсутствовал"):
			push_error("The moved castle gate is disconnected from the southern road")
			return false
	for prop in map.props:
		if str(prop.get("kind", "")) in ["campfire", "tent"]:
			push_error("Random roadside camps must not be generated")
			return false
	for y in map.rows:
		for x in map.columns:
			var buffer_cell := Vector2i(x, y)
			var tile := map.get_tile(x, y)
			if tile == WorldMap.Tile.WATER and castle_wall_buffer.has(buffer_cell):
				push_error("Water spawned inside the castle's wall clearance zone")
				return false
			if tile == WorldMap.Tile.FOREST and castle_wall_buffer.has(buffer_cell):
				push_error("Forest spawned inside the castle's wall clearance zone")
				return false
	for prop in map.props:
		if str(prop.get("kind", "")).begins_with("tree/") \
				and castle_wall_buffer.has(prop.get("cell", Vector2i(-1, -1))):
			push_error("A tree spawned inside the castle's wall clearance zone")
			return false
	var vertices := map.castle_wall_vertices()
	var midpoint_tower_cells := CastleGenerator.new()._midpoint_wall_tower_cells(map)
	if vertices.size() < 4 \
			or map.towers.size() != vertices.size() + midpoint_tower_cells.size() + 4:
		push_error("Castle corners, long wall midpoints, and gatehouse sides must have towers")
		return false
	if map.castle_shape in ["square", "rectangle"] and midpoint_tower_cells.is_empty():
		push_error("Long castle walls must receive midpoint towers")
		return false
	if map.cities[0].get("shape", "") != map.castle_shape:
		push_error("Castle city metadata does not match its generated shape")
		return false
	if map.gate_cells.size() != 2:
		push_error("Castle must have a two-cell southern gate")
		return false
	var wall_cells := map.castle_wall_cells()
	for vertex_value in vertices:
		var vertex: Vector2i = vertex_value
		if not wall_cells.has(vertex) or map.get_tile(vertex.x, vertex.y) != WorldMap.Tile.WALL:
			push_error("Corner tower does not sit on a wall vertex")
			return false
		var found_corner_tower := false
		for tower: Dictionary in map.towers:
			if tower["cell"] == vertex and str(tower.get("kind", "")) == "round_wood":
				found_corner_tower = true
				break
		if not found_corner_tower:
			push_error("A corner tower is missing")
			return false
	for cell in wall_cells:
		if cell in map.gate_cells:
			if map.get_tile(cell.x, cell.y) != WorldMap.Tile.GATE:
				push_error("A castle gate is missing from the wall ring")
				return false
		elif map.get_tile(cell.x, cell.y) != WorldMap.Tile.WALL:
			push_error("A castle wall segment is missing")
			return false
	for midpoint_cell in midpoint_tower_cells:
		var found_tower := false
		for tower in map.towers:
			if tower["cell"] == midpoint_cell and str(tower.get("size", "")) == "large":
				found_tower = true
				break
		if not wall_cells.has(midpoint_cell) \
				or map.get_tile(midpoint_cell.x, midpoint_cell.y) != WorldMap.Tile.WALL \
				or not found_tower:
			push_error("A long castle wall is missing its midpoint tower")
			return false
	if not _wall_loop_is_connected(wall_cells):
		push_error("Castle wall ring is disconnected")
		return false
	if map.gate_cells[0].y != map.gate_cells[1].y \
			or absi(map.gate_cells[0].x - map.gate_cells[1].x) != 1 \
			or not wall_cells.has(map.gate_cells[0]) \
			or not wall_cells.has(map.gate_cells[1]):
		push_error("Castle gate is not a two-cell opening in the southern wall")
		return false
	if absi(map.gate_cells[0].x + 1 - map.castle_position.x) > 0:
		push_error("Castle gate and recessed passage are not centered on the south wall")
		return false
	if map.inner_gate_cells.size() != 2 \
			or map.inner_gate_cells[0].y != map.gate_cells[0].y - GATEHOUSE_DEPTH \
			or map.inner_gate_cells[0].x != map.gate_cells[0].x \
			or map.inner_gate_cells[1] != map.inner_gate_cells[0] + Vector2i.RIGHT:
		push_error("Castle inner gate is not positioned at the end of the deepened passage")
		return false
	for cell in map.inner_gate_cells:
		if map.get_tile(cell.x, cell.y) != WorldMap.Tile.GATE \
				or not map.castle_contains_cell(cell):
			push_error("Castle inner gate is missing or outside the wall")
			return false
	for x in range(map.inner_gate_cells[0].x - 2,
			map.inner_gate_cells[1].x + 3):
		var frontage_cell := Vector2i(x, map.inner_gate_cells[0].y)
		var expected_tile := WorldMap.Tile.GATE if frontage_cell in map.inner_gate_cells \
				else WorldMap.Tile.WALL
		if map.get_tile(frontage_cell.x, frontage_cell.y) != expected_tile:
			push_error("Inner gate must be set into a continuous wall frontage")
			return false
	var gate_tower_cells := []
	for depth in [0, GATEHOUSE_DEPTH]:
		gate_tower_cells.append(Vector2i(
				map.gate_cells[0].x - 2, map.gate_cells[0].y - depth))
		gate_tower_cells.append(Vector2i(
				map.gate_cells[1].x + 2, map.gate_cells[1].y - depth))
	for tower_cell in gate_tower_cells:
		var found_tower := false
		for tower in map.towers:
			if tower["cell"] == tower_cell \
					and str(tower.get("kind", "")) == "gate_support_round":
				found_tower = true
				break
		if not found_tower or map.get_tile(tower_cell.x, tower_cell.y) != WorldMap.Tile.WALL:
			push_error("Gatehouse flank tower is missing or not grounded on a wall")
			return false
	var outer_wall_lookup: Dictionary = {}
	var tower_cells: Dictionary = {}
	for cell in wall_cells:
		outer_wall_lookup[cell] = true
	for tower in map.towers:
		tower_cells[tower["cell"]] = true
	var climb_cells := map.wall_climb_cells()
	if climb_cells.is_empty():
		push_error("Castle must expose climbable wall sections")
		return false
	for cell in climb_cells:
		if not outer_wall_lookup.has(cell) or tower_cells.has(cell) \
				or map.get_tile(cell.x, cell.y) != WorldMap.Tile.WALL:
			push_error("Ladder climb points must be ordinary outer wall tiles")
			return false
	var renderer := MapRenderer.new()
	renderer.world_map = map
	var corner_offset := renderer._tower_render_offset(vertices[0], outer_wall_lookup)
	var outward := (Vector2(vertices[0]) - Vector2(map.castle_position)).normalized()
	var inner_tower_cell := Vector2i(-1, -1)
	for tower: Dictionary in map.towers:
		if str(tower.get("kind", "")) == "gate_support_round" \
				and int(tower["cell"].y) == map.inner_gate_cells[0].y:
			inner_tower_cell = tower["cell"]
			break
	if Vector2(corner_offset).dot(outward) <= 0.0 \
			or renderer._tower_render_offset(inner_tower_cell,
					outer_wall_lookup) != Vector2i.ZERO:
		push_error("Only outer castle towers should overhang the wall")
		renderer.free()
		return false
	renderer.free()
	for depth in range(1, GATEHOUSE_DEPTH + 1):
		var wall_y: int = map.gate_cells[0].y - depth
		if map.get_tile(map.gate_cells[0].x - 2, wall_y) != WorldMap.Tile.WALL \
				or map.get_tile(map.gate_cells[1].x + 2, wall_y) != WorldMap.Tile.WALL:
			push_error("Castle gatehouse side walls are incomplete")
			return false
		if depth < GATEHOUSE_DEPTH \
				and map.get_tile(map.gate_cells[0].x, wall_y) != WorldMap.Tile.ROAD:
			push_error("Castle gatehouse passage is blocked or disconnected")
			return false
	if map.get_tile(map.inner_gate_cells[0].x, map.inner_gate_cells[0].y - 1) \
			!= WorldMap.Tile.ROAD:
		push_error("The inner gate is disconnected from the castle's internal road network")
		return false
	var castle_road_cells := 0
	var castle_grass_cells := 0
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var cell := Vector2i(x, y)
			if not map.castle_contains_cell(cell):
				continue
			if map.get_tile(x, y) == WorldMap.Tile.ROAD:
				castle_road_cells += 1
			elif map.get_tile(x, y) == WorldMap.Tile.COURTYARD:
				castle_grass_cells += 1
	if castle_road_cells < 50 or castle_road_cells > map.castle_area_cells / 3 \
			or castle_grass_cells < map.castle_area_cells / 3:
		push_error("Castle must have procedural roads and a larger grass area")
		return false
	var gate_has_city_road := false
	for gate_cell in map.gate_cells:
		if map.get_tile(gate_cell.x, gate_cell.y - 1) == WorldMap.Tile.ROAD:
			gate_has_city_road = true
	if not gate_has_city_road:
		push_error("The castle's internal road network must connect to its gate")
		return false
	var residents := 0
	var special_buildings := 0
	var chapel_count := 0
	var warehouse_count := 0
	var warehouse_sprites: Dictionary = {}
	var houses_per_row: Dictionary = {}
	var residential_zone_bounds: Dictionary = {}
	var all_castle_walls: Array[Vector2i] = []
	for district: Dictionary in map.castle_districts:
		if str(district.get("kind", "")) == "residential":
			residential_zone_bounds[str(district.get("id", ""))] = \
					district.get("bounds", Rect2i())
	for y in map.rows:
		for x in map.columns:
			if map.get_tile(x, y) == WorldMap.Tile.WALL:
				all_castle_walls.append(Vector2i(x, y))
	for building in map.buildings:
		if building.get("district", "") != "castle":
			push_error("No buildings may be generated outside the castle")
			return false
		var building_cell: Vector2i = building["cell"]
		for dy in int(building.get("h", 1)):
			for dx in int(building.get("w", 1)):
				var footprint_cell := building_cell + Vector2i(dx, dy)
				if not map.castle_contains_cell(footprint_cell):
					push_error("Castle building extends beyond its walls")
					return false
				if _near_gate_tower(footprint_cell, gate_tower_cells):
					push_error("A castle building spawned too close to a gatehouse tower")
					return false
				for wall_cell in all_castle_walls:
					if absi(footprint_cell.x - wall_cell.x) <= CASTLE_WALL_BUILDING_CLEARANCE \
							and absi(footprint_cell.y - wall_cell.y) \
									<= CASTLE_WALL_BUILDING_CLEARANCE:
						push_error("A castle building spawned too close to a wall")
						return false
		if _near_gate_tower(building["door_cell"], gate_tower_cells):
			push_error("A castle building entrance spawned too close to a gatehouse tower")
			return false
		for wall_cell in all_castle_walls:
			var door_cell: Vector2i = building["door_cell"]
			if absi(door_cell.x - wall_cell.x) <= CASTLE_WALL_BUILDING_CLEARANCE \
					and absi(door_cell.y - wall_cell.y) <= CASTLE_WALL_BUILDING_CLEARANCE:
				push_error("A castle building entrance spawned too close to a wall")
				return false
		if building.get("district", "") == "castle" \
				and bool(building.get("residence", false)):
			residents += 1
			var house_row_cell: Vector2i = building["cell"]
			var row_y: int = house_row_cell.y
			houses_per_row[row_y] = int(houses_per_row.get(row_y, 0)) + 1
			var roof_sprite := str(building.get("roof_sprite", ""))
			var roof_module_index := int(building.get("roof_module_index", -1))
			var roof_path := "res://assets_improved/pixel_native/structures/houses/%s.png" \
					% roof_sprite
			var sprite_scale := float(building.get("sprite_scale", 0.0))
			if not FileAccess.file_exists(roof_path):
				push_error("Castle house has no matching residential roof texture: %s" % roof_path)
				return false
			if sprite_scale < 0.85 or sprite_scale > 1.25 \
					or (roof_module_index >= 0 and roof_module_index > 2) \
					or (roof_sprite == "roof_modules_new_1x" \
							and roof_module_index < 0) \
					or (roof_sprite != "roof_modules_new_1x" \
							and roof_module_index != -1):
				push_error("Castle house has invalid roof scale or module selection")
				return false
			var roof_addon := str(building.get("roof_addon", ""))
			var roof_prop := str(building.get("roof_prop", ""))
			if (not roof_addon.is_empty() and not FileAccess.file_exists(
					"res://assets_improved/pixel_native/structures/houses/roof_tileset/%s.png"
							% roof_addon)) \
					or (not roof_prop.is_empty() and not FileAccess.file_exists(
					"res://assets_improved/pixel_native/structures/houses/roof_tileset/%s.png"
							% roof_prop)):
				push_error("Castle house uses a missing roof-tileset component")
				return false
			var house_cell: Vector2i = building["cell"]
			var zone_id := str(building.get("zone_id", ""))
			if not residential_zone_bounds.has(zone_id):
				push_error("Castle house has no residential district")
				return false
			var zone_bounds: Rect2i = residential_zone_bounds[zone_id]
			var buffer_bounds := Rect2i(
					zone_bounds.position + Vector2i.ONE,
					zone_bounds.size - Vector2i.ONE * 2)
			if not buffer_bounds.encloses(Rect2i(house_cell,
					Vector2i(int(building["w"]), int(building["h"])))):
				push_error("Castle house does not preserve the path-side grass margin")
				return false
			var door_cell: Vector2i = building["door_cell"]
			if door_cell.y != house_cell.y + int(building["h"]) \
					or door_cell.x < house_cell.x \
					or door_cell.x >= house_cell.x + int(building["w"]):
				push_error("Castle house doorway is outside its footprint")
				return false
			if not map.is_cell_passable(door_cell, true):
				push_error("Castle house at %s has blocked doorway %s (tile %d)" % [
						str(building["cell"]), str(door_cell),
						map.get_tile(door_cell.x, door_cell.y)])
				return false
			if map.get_tile(door_cell.x, door_cell.y) != WorldMap.Tile.ROAD:
				push_error("Castle house entrance has no connecting road")
				return false
			if not _road_reaches_gate(map, door_cell):
				push_error("Castle house entrance is disconnected from the gate roads")
				return false
			var house_nav_cell := map.navigation_grid(map.to_world(house_cell))
			if map.navigation_status_at(house_nav_cell) \
					!= WorldMap.NavigationStatus.STRUCTURE:
				push_error("Castle house footprint is not blocked in navigation")
				return false
		else:
			special_buildings += 1
			var special_sprite_key := str(building.get("sprite_key", ""))
			if not atlas_frames.has(special_sprite_key):
				push_error("Castle building has no matching building-atlas sprite: %s" % special_sprite_key)
				return false
			var special_sprite_data: Dictionary = atlas_frames[special_sprite_key]
			var special_sprite_size: Array = special_sprite_data.get("size_tiles", [])
			if special_sprite_size.size() != 2 \
					or int(special_sprite_size[0]) != int(building["w"]) \
					or int(special_sprite_size[1]) != int(building["h"]):
				push_error("Castle building footprint does not match atlas sprite %s" % special_sprite_key)
				return false
			var special_entrance: Array = special_sprite_data.get("entrance", [])
			if special_entrance.size() != 2:
				push_error("Castle building atlas sprite has no valid entrance: %s" % special_sprite_key)
				return false
			var special_door_x: int = int(special_sprite_data.get(
					"door_x", int(special_entrance[0] / 16)))
			var special_expected_door: Vector2i = building["cell"] + Vector2i(
					special_door_x, int(building["h"]))
			var special_door_cell: Vector2i = building["door_cell"]
			if special_door_cell != special_expected_door \
					or not map.is_cell_passable(special_door_cell, true):
				push_error("Castle building has a blocked or misplaced entrance: %s" % special_sprite_key)
				return false
			if str(building.get("kind", "")) == "warehouse":
				warehouse_count += 1
				warehouse_sprites[special_sprite_key] = true
				if special_sprite_key not in [
						"warehouse/food/full",
						"warehouse/equipment/full",
						"warehouse/arrows/full",
				] \
						or str(special_sprite_data.get("stock_state", "")) != "full":
					push_error("Castle warehouses must use the three filled storage textures")
					return false
			elif str(building.get("kind", "")) == "chapel":
				chapel_count += 1
	print("Map %dx%d: %d castle houses, %d special buildings, %d warehouse(s)" % [
			test_map["width"], test_map["height"], residents,
			special_buildings, warehouse_count])
	if residents < 32:
		push_error("Procedural castle town has fewer than 32 houses")
		return false
	if special_buildings != 4 or chapel_count != 1 or warehouse_count != 3 \
			or warehouse_sprites.size() != 3:
		push_error("Castle must contain one atlas chapel and three distinct filled warehouses")
		return false
	var house_rows: Array[int] = []
	var largest_row := 0
	for row_y in houses_per_row.keys():
		house_rows.append(int(row_y))
		largest_row = maxi(largest_row, int(houses_per_row[row_y]))
	house_rows.sort()
	if house_rows.size() > 1:
		for index in range(1, house_rows.size()):
			if house_rows[index] - house_rows[index - 1] < 5:
				push_error("Castle houses must be arranged in separate horizontal rows")
				return false
	if largest_row < 4:
		push_error("Castle houses are not arranged in visible rows")
		return false
	if not _residential_path_rings_are_valid(map):
		return false
	var inside := map.castle_center_world()
	var outside := map.to_world(Vector2i(map.castle_position.x, bounds.end.y + 2))
	if not map.find_path_world(inside, outside, true).size() \
			or map.find_path_world(inside, outside, false).size():
		push_error("Castle gate must be the only passage through the wall")
		return false
	var gatehouse_cell := map.gate_cells[0] + Vector2i(0, -3)
	var inner_courtyard_cell := map.inner_gate_cells[0] + Vector2i(0, -2)
	if not map.find_path_world(map.to_world(gatehouse_cell),
			map.to_world(inner_courtyard_cell), true).size() \
			or map.find_path_world(map.to_world(gatehouse_cell),
					map.to_world(inner_courtyard_cell), false).size():
		push_error("Both gate sets must open and close the passage through the inner gate")
		return false
	return true


func _residential_path_rings_are_valid(map: WorldMap) -> bool:
	var residential_districts := 0
	for district: Dictionary in map.castle_districts:
		if str(district.get("kind", "")) != "residential":
			continue
		residential_districts += 1
		var bounds: Rect2i = district["bounds"]
		var path_bounds := bounds.grow(CastleGenerator.RESIDENTIAL_PATH_WIDTH_TILES)
		var has_path := false
		for y in range(path_bounds.position.y, path_bounds.end.y):
			for x in range(path_bounds.position.x, path_bounds.end.x):
				var cell := Vector2i(x, y)
				if not bounds.has_point(cell) \
						and map.get_tile(x, y) == WorldMap.Tile.ROAD:
					has_path = true
					break
			if has_path:
				break
		if not has_path:
			push_error("Residential district has no surrounding trail")
			return false
	if residential_districts == 0:
		push_error("Castle has no residential district")
		return false
	return true


func _road_reaches_gate(map: WorldMap, start: Vector2i) -> bool:
	var queue: Array[Vector2i] = [start]
	var visited: Dictionary = {start: true}
	var all_gates := map.gate_cells.duplicate()
	all_gates.append_array(map.inner_gate_cells)
	while not queue.is_empty():
		var current: Vector2i = queue.pop_front()
		for offset in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var next_cell: Vector2i = current + offset
			if all_gates.has(next_cell):
				return true
			if visited.has(next_cell) \
					or map.get_tile(next_cell.x, next_cell.y) != WorldMap.Tile.ROAD:
				continue
			visited[next_cell] = true
			queue.append(next_cell)
	return false


func _near_gate_tower(cell: Vector2i, tower_cells: Array) -> bool:
	for tower_cell in tower_cells:
		if absi(cell.x - tower_cell.x) <= GATE_TOWER_BUILDING_CLEARANCE \
				and absi(cell.y - tower_cell.y) <= GATE_TOWER_BUILDING_CLEARANCE:
			return true
	return false


func _wall_loop_is_connected(wall_cells: Array[Vector2i]) -> bool:
	if wall_cells.is_empty():
		return false
	var remaining: Dictionary = {}
	for cell in wall_cells:
		remaining[cell] = true
	var queue: Array[Vector2i] = [wall_cells[0]]
	remaining.erase(wall_cells[0])
	while not queue.is_empty():
		var current: Vector2i = queue.pop_front()
		for offset in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var neighbor: Vector2i = current + offset
			if remaining.has(neighbor):
				remaining.erase(neighbor)
				queue.append(neighbor)
	return remaining.is_empty()
