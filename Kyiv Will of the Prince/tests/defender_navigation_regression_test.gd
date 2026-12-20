extends Node


class FakeGame:
	extends Node
	var world_map: WorldMap
	var map_renderer: MapRenderer
	var course_manager: Node
	var gate_open := true
	var status_label: Label

	func get_units_near(_center: Vector2, _radius: float,
			_faction_filter: StringName = &"") -> Array[BattleUnit]:
		return []


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var map := WorldMap.new()
	map.columns = 18
	map.rows = 16
	map.castle_position = Vector2i(8, 7)
	map.tiles.resize(map.rows)
	for y in range(map.rows):
		var row: Array = []
		row.resize(map.columns)
		row.fill(WorldMap.Tile.GRASS)
		map.tiles[y] = row
	map._castle_vertices = [
		Vector2i(3, 3), Vector2i(14, 3), Vector2i(14, 11), Vector2i(3, 11),
	]
	for cell: Vector2i in map.castle_wall_cells():
		map.set_tile(cell.x, cell.y, WorldMap.Tile.WALL)
	map.gate_cells = [Vector2i(8, 11), Vector2i(9, 11)]
	for cell: Vector2i in map.gate_cells:
		map.set_tile(cell.x, cell.y, WorldMap.Tile.GATE)
	for y in range(6, 8):
		for x in range(7, 9):
			map.set_tile(x, y, WorldMap.Tile.BUILDING)
	var tower_cell := Vector2i(3, 3)
	map.towers.append({
		"cell": tower_cell,
		"world_position": map.to_world(tower_cell),
		"collision_radius": 46.0,
	})
	map.refresh_navigation_obstacles()

	var gate_collision_cells: Array[Vector2i] = []
	for gate_tile: Vector2i in map.gate_cells:
		for y in range(gate_tile.y * WorldMap.NAV_CELLS_PER_TILE,
				(gate_tile.y + 1) * WorldMap.NAV_CELLS_PER_TILE):
			for x in range(gate_tile.x * WorldMap.NAV_CELLS_PER_TILE,
					(gate_tile.x + 1) * WorldMap.NAV_CELLS_PER_TILE):
				gate_collision_cells.append(Vector2i(x, y))
	map.set_navigation_status_cells(gate_collision_cells,
			WorldMap.NavigationStatus.WALL)
	var start := map.to_world(Vector2i(8, 8))
	var outside := map.to_world(Vector2i(8, 14))
	if map.navigation_status_at(map.navigation_grid(map.to_world(map.gate_cells[0]))) \
			!= WorldMap.NavigationStatus.GATE \
			or map.find_path_world(start, outside, true).is_empty() \
			or not map.find_path_world(start, outside, false).is_empty():
		_fail("Open gates must remain traversable after fortification navigation is built")
		return

	var building_start := map.to_world(Vector2i(5, 7))
	var building_goal := map.to_world(Vector2i(11, 7))
	var building_path := map.find_path_world(building_start, building_goal, true)
	if building_path.is_empty():
		_fail("The route through town must go around building footprints")
		return
	for waypoint: Vector2 in building_path:
		if map.navigation_status_at(map.navigation_grid(waypoint)) \
				== WorldMap.NavigationStatus.STRUCTURE:
			_fail("The town route crossed a blocked building cell")
			return
	var building_center := map.to_world(Vector2i(7, 6))
	var safe_goal := map.nearest_navigation_position(building_center, 10.0, true)
	if safe_goal.x < 0.0 \
			or not map.is_navigation_position_passable(safe_goal, 10.0):
		_fail("A move order on a house must be snapped to reachable ground")
		return

	var game := FakeGame.new()
	game.world_map = map
	game.status_label = Label.new()
	add_child(game)
	game.add_child(game.status_label)
	game.map_renderer = MapRenderer.new()
	game.add_child(game.map_renderer)
	var unit := BattleUnit.new()
	unit.faction = &"defender"
	unit.position = building_start
	add_child(unit)
	unit.game_ref = game

	var controller := UnitCommandController.new()
	add_child(controller)
	controller.setup(game)
	controller.selected_units.append(unit)
	controller._issue_move_order(outside)
	var reached_gate_exit := false
	for _step in 900:
		unit._step_toward(unit.move_destination, 0.1)
		if unit.global_position.distance_squared_to(unit.move_destination) <= 64.0:
			reached_gate_exit = true
			break
	if not reached_gate_exit \
			or map.castle_contains_cell(map.to_grid(unit.global_position)):
		_fail("A defender move order must carry the unit through an open gate "
				+ "(position=%s goal=%s path=%d index=%d failed=%s)" % [
					str(unit.global_position), str(unit.move_destination),
					unit.path_waypoints.size(), unit.path_index, str(unit.path_failed)])
		return

	unit.position = building_start
	controller._issue_move_order(building_center)
	var snapped_destination := unit.move_destination
	var reached_house_order := false
	for _step in 900:
		unit._step_toward(unit.move_destination, 0.1)
		if unit.global_position.distance_squared_to(unit.move_destination) <= 64.0:
			reached_house_order = true
			break
	if not reached_house_order \
			or not map.is_navigation_position_passable(snapped_destination,
					unit.navigation_collision_radius()):
		_fail("A defender must finish a move order near, not inside, a house")
		return

	unit.position = map.to_world(Vector2i(6, 7))
	var wall_target := map.to_world(Vector2i(3, 5))
	unit.move_destination = outside
	unit.move_destination_active = true
	controller._issue_move_order(wall_target)
	if unit.order_mode != &"garrison" or unit.move_destination_active:
		_fail("Clicking a wall must issue a climb-and-garrison order")
		return
	var reached_wall := false
	for _step in 1200:
		if unit.climbing_wall:
			unit._tick_wall_climb(0.1)
		else:
			unit._tick_garrison(0.1)
		if unit.on_wall and unit.global_position.distance_to(unit.garrison_point) < 20.0:
			reached_wall = true
			break
	if not reached_wall:
		_fail("A defender must reach the wall through an accessible tower entrance")
		return

	print("Defender gate, wall, and town navigation regression test passed")
	controller.free()
	unit.free()
	game.free()
	get_tree().quit(0)


func _fail(message: String) -> void:
	push_error(message)
	get_tree().quit(1)
