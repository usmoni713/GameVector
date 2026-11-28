extends SceneTree


class FakeGame:
	extends Node
	var world_map
	var gate_open := false


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var map = load("res://scripts/world_map.gd").new()
	map.columns = 12
	map.rows = 10
	map.tiles.resize(map.rows)
	for y in range(map.rows):
		var row: Array = []
		row.resize(map.columns)
		row.fill(WorldMap.Tile.GRASS)
		map.tiles[y] = row
	for y in range(map.rows):
		map.set_tile(6, y, WorldMap.Tile.WALL)

	var game = FakeGame.new()
	game.world_map = map
	root.add_child(game)
	var unit = load("res://scripts/unit.gd").new()
	unit.game_ref = game
	unit.order_mode = &"rally"
	unit.position = map.to_world(Vector2i(2, 5))
	unit.ai_rally_point = map.to_world(Vector2i(10, 5))
	root.add_child(unit)
	var start_position: Vector2 = unit.global_position

	for frame in range(10):
		await process_frame
	if not unit.path_failed:
		push_error("Unit must cache an unreachable rally route")
		quit(1)
		return
	if unit.global_position != start_position:
		push_error("Unit must remain in place when the rally point is unreachable")
		quit(1)
		return
	print("Unreachable rally point test passed")
	quit(0)
