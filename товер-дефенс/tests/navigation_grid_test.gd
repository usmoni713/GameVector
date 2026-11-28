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

	map.set_tile(6, 5, 8)
	if map.navigation_status_at(gate_cell) != 1 \
			or not map.find_path_world(start, goal, true).is_empty():
		push_error("Changing a gate must refresh occupancy and A* caches")
		quit(1)
		return
	print("Navigation grid tests passed")
	quit(0)
