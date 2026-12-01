extends SceneTree


func _initialize() -> void:
	var map_script = load("res://scripts/world_map.gd")
	var map = map_script.new()
	map.columns = 12
	map.rows = 10
	map.tiles.resize(map.rows)
	for y in range(map.rows):
		var row: Array = []
		row.resize(map.columns)
		row.fill(0)
		map.tiles[y] = row
	for y in range(map.rows):
		map.set_tile(6, y, 8)
	map.set_tile(6, 5, 9)
	map.set_tile(3, 3, 4)
	map.set_tile(3, 5, 4)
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
	if nav_size != Vector2i(24, 20) \
			or map.navigation_status_at(gate_cell) != 3 \
			or map.navigation_status_at(water_cell) != 2 \
			or map.navigation_status_at(wall_cell) != 1:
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

	var river_map = map_script.new()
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

	map.set_tile(6, 5, 8)
	if map.navigation_status_at(gate_cell) != 1 \
			or not map.find_path_world(start, goal, true).is_empty():
		push_error("Changing a gate must refresh occupancy and A* caches")
		quit(1)
		return
	print("Navigation grid and river crossing tests passed")
	quit(0)
