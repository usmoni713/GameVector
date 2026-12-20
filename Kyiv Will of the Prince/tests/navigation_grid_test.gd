extends SceneTree


func _initialize() -> void:
	var map_script = load("res://scripts/world_map.gd")
	var map: WorldMap = map_script.new()
	map.columns = 12
	map.rows = 10
	map.tiles.resize(map.rows)
	for y in range(map.rows):
		var row: Array = []
		row.resize(map.columns)
		row.fill(0)
		map.tiles[y] = row
	for y in range(map.rows):
		map.set_tile(6, y, WorldMap.Tile.WALL)
		map.set_tile(7, y, WorldMap.Tile.WALL)
	map.set_tile(6, 5, 9)
	map.set_tile(7, 5, WorldMap.Tile.GATE)
	map.set_tile(3, 3, 4)
	map.set_tile(3, 5, 4)
	map.set_tile(9, 8, WorldMap.Tile.BUILDING)
	var tower_center: Vector2 = map.to_world(Vector2i(2, 7))
	map.towers.append({
		"cell": Vector2i(2, 7),
		"world_position": tower_center,
		"kind": "round_wood",
		"collision_radius": 20.0,
	})
	map.wall_segments.append({
		"start": Vector2(8 * WorldMap.TILE_SIZE + 16,
				2 * WorldMap.TILE_SIZE + 16),
		"finish": Vector2(8 * WorldMap.TILE_SIZE + 16,
				4 * WorldMap.TILE_SIZE + 16),
		"thickness": 16.0,
	})
	map.refresh_navigation_obstacles()
	var nav_size = map.navigation_size()
	map.prepare_navigation()
	if map._path_grids.size() != 4 \
			or map._navigation_status.size() != nav_size.x * nav_size.y:
		push_error("Navigation data must be prepared for all movement modes before combat")
		quit(1)
		return

	var gate_cell = map.navigation_grid(map.to_world(Vector2i(6, 5)))
	var water_cell = map.navigation_grid(map.to_world(Vector2i(3, 3)))
	var wall_cell = map.navigation_grid(map.to_world(Vector2i(6, 4)))
	var tower_nav_cell = map.navigation_grid(tower_center)
	var building_center: Vector2 = map.to_world(Vector2i(9, 8))
	if nav_size != Vector2i(48, 40) or WorldMap.NAV_CELL_SIZE != 8 \
			or map.navigation_status_at(gate_cell) != 3 \
			or map.navigation_status_at(water_cell) != 2 \
			or map.navigation_status_at(wall_cell) != 1 \
			or map.navigation_status_at(tower_nav_cell) != WorldMap.NavigationStatus.WALL \
			or map.is_navigation_position_passable(building_center) \
			or map.is_navigation_position_passable(
					building_center - Vector2(24.0, 0.0), 12.0) \
			or not map.is_navigation_position_passable(
					building_center - Vector2(32.0, 0.0), 12.0):
		push_error("Fine navigation grid statuses are incorrect")
		quit(1)
		return

	var start = map.to_world(Vector2i(2, 5))
	var goal = map.to_world(Vector2i(10, 5))
	var closed_path = map.find_path_world(start, goal, false)
	var open_path = map.find_path_world(start, goal, true)
	if not closed_path.is_empty() or open_path.is_empty():
		push_error("A* must block a closed gate and route through an open gate")
		quit(1)
		return
	var passed_gate := false
	for waypoint in open_path:
		var status = map.navigation_status_at(map.navigation_grid(waypoint))
		if status == 1 or status == 2 or status == 4:
			push_error("A* routed through an occupied square")
			quit(1)
			return
		passed_gate = passed_gate or status == 3
	if not passed_gate:
		push_error("A* did not use the wall opening")
		quit(1)
		return

	var gate_collision_cells: Array[Vector2i] = []
	for gate_tile: Vector2i in [Vector2i(6, 5), Vector2i(7, 5)]:
		for y in range(gate_tile.y * WorldMap.NAV_CELLS_PER_TILE,
				(gate_tile.y + 1) * WorldMap.NAV_CELLS_PER_TILE):
			for x in range(gate_tile.x * WorldMap.NAV_CELLS_PER_TILE,
					(gate_tile.x + 1) * WorldMap.NAV_CELLS_PER_TILE):
				gate_collision_cells.append(Vector2i(x, y))
	map.set_navigation_status_cells(gate_collision_cells,
			WorldMap.NavigationStatus.WALL)
	var gate_status := map.navigation_status_at(gate_cell)
	var fortified_open_path := map.find_path_world(start, goal, true)
	var fortified_closed_path := map.find_path_world(start, goal, false)
	if gate_status != WorldMap.NavigationStatus.GATE \
			or fortified_open_path.is_empty() \
			or not fortified_closed_path.is_empty():
		push_error("Fortification collision footprints must not override gate navigation")
		quit(1)
		return
	map.set_navigation_status_cells(gate_collision_cells,
			WorldMap.NavigationStatus.FREE)

	var building_start: Vector2 = map.to_world(Vector2i(8, 8))
	var building_goal: Vector2 = map.to_world(Vector2i(10, 8))
	var building_path := map.find_path_world(building_start, building_goal, true)
	var snapped_building_goal: Vector2 = map.nearest_navigation_position(
			building_center, 10.0, true)
	if building_path.is_empty() or snapped_building_goal.x < 0.0 \
			or not map.is_navigation_position_passable(snapped_building_goal, 10.0):
		push_error("Units must receive a reachable path or safe endpoint around buildings")
		quit(1)
		return
	for waypoint: Vector2 in building_path:
		if map.navigation_status_at(map.navigation_grid(waypoint)) \
				== WorldMap.NavigationStatus.STRUCTURE:
			push_error("Building navigation must route around occupied cells")
			quit(1)
			return

	var gate_revision := map.navigation_revision
	map.set_gate_open(false)
	if map.navigation_revision == gate_revision \
			or map.is_navigation_position_passable(
					map.to_world(Vector2i(6, 5)), 0.0, false):
		push_error("Closing the gate must update navigation passability immediately")
		quit(1)
		return
	map.set_gate_open(true)
	var segment_midpoint: Vector2 = (
			map.wall_segments[0]["start"] + map.wall_segments[0]["finish"]) * 0.5
	var destroyed_segment: Dictionary = map.wall_segments[0]
	map.destroy_wall_segment(destroyed_segment)
	if map.is_fortification_world_point(segment_midpoint) \
			or map.navigation_status_at(map.navigation_grid(segment_midpoint)) \
					!= WorldMap.NavigationStatus.FREE:
		push_error("Destroying a wall section must clear its navigation footprint")
		quit(1)
		return
	map.destroy_tower(map.towers[0])
	if not map.is_navigation_position_passable(tower_center):
		push_error("Destroying a tower must clear its navigation footprint")
		quit(1)
		return

	var river_map: WorldMap = map_script.new()
	river_map.columns = 7
	river_map.rows = 5
	river_map.tiles.resize(river_map.rows)
	for y in range(river_map.rows):
		var row: Array = []
		row.resize(river_map.columns)
		row.fill(0)
		river_map.tiles[y] = row
		river_map.set_tile(3, y, WorldMap.Tile.WATER)
	var river_start: Vector2 = river_map.to_world(Vector2i(1, 2))
	var river_goal: Vector2 = river_map.to_world(Vector2i(5, 2))
	if not river_map.find_path_world(river_start, river_goal, true).is_empty():
		push_error("Friendly ground units must not path through a river")
		quit(1)
		return
	var river_path: PackedVector2Array = river_map.find_path_world(
			river_start, river_goal, true, true)
	var crossed_water := false
	for waypoint in river_path:
		crossed_water = crossed_water or river_map.navigation_status_at(
				river_map.navigation_grid(waypoint)) == WorldMap.NavigationStatus.WATER
	if river_path.is_empty() or not crossed_water:
		push_error("Enemy pathfinding must cross a river when no bridge is available")
		quit(1)
		return

	for y in range(river_map.rows):
		river_map.set_tile(3, y, WorldMap.Tile.DEEP_WATER)
	if not river_map.find_path_world(river_start, river_goal, true, true).is_empty():
		push_error("Deep river water must block every ground unit, including enemies")
		quit(1)
		return
	var deep_water_cell := river_map.navigation_grid(
			river_map.to_world(Vector2i(3, 2)))
	if river_map.navigation_status_at(deep_water_cell) \
			!= WorldMap.NavigationStatus.DEEP_WATER:
		push_error("Deep river cells need a distinct blocked navigation status")
		quit(1)
		return
	river_map.set_tile(3, 2, WorldMap.Tile.BRIDGE)
	if river_map.find_path_world(river_start, river_goal, true, true).is_empty():
		push_error("A bridge must reconnect navigation across deep water")
		quit(1)
		return
	for y in range(river_map.rows):
		river_map.set_tile(3, y, WorldMap.Tile.SHALLOW_WATER)
	var shallow_cell := river_map.navigation_grid(
			river_map.to_world(Vector2i(3, 2)))
	if river_map.navigation_status_at(shallow_cell) != WorldMap.NavigationStatus.FREE \
			or river_map.find_path_world(river_start, river_goal, true).is_empty():
		push_error("Shallow water must remain traversable without a bridge")
		quit(1)
		return

	map.set_tile(6, 5, WorldMap.Tile.WALL)
	map.set_tile(7, 5, WorldMap.Tile.WALL)
	if map.navigation_status_at(gate_cell) != WorldMap.NavigationStatus.WALL \
			or not map.find_path_world(start, goal, true).is_empty():
		push_error("Changing a gate must refresh occupancy and A* caches")
		quit(1)
		return
	print("Navigation grid and river crossing tests passed")
	quit(0)
