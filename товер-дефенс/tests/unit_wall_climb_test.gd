extends SceneTree


class FakeGame:
	extends Node
	var world_map: WorldMap


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var map := WorldMap.new()
	map.columns = 4
	map.rows = 4
	map.tiles.resize(map.rows)
	for y in range(map.rows):
		var row: Array = []
		row.resize(map.columns)
		row.fill(WorldMap.Tile.GRASS)
		map.tiles[y] = row
	map.set_tile(1, 1, WorldMap.Tile.WALL)

	var game := FakeGame.new()
	game.world_map = map
	root.add_child(game)
	var unit = load("res://scripts/unit.gd").new()
	unit.game_ref = game
	unit.position = map.to_world(Vector2i(1, 0))
	root.add_child(unit)

	if not unit._climb_onto_wall(map.to_world(Vector2i(1, 1))) \
			or not unit.climbing_wall or unit.visible \
			or unit.global_position != map.to_world(Vector2i(1, 1)) \
			or not is_equal_approx(unit.wall_climb_remaining, 5.0):
		push_error("Unit must enter the tower, disappear, and wait there for five seconds")
		quit(1)
		return

	var climb_delay: float = unit.wall_climb_remaining
	unit._tick_wall_climb(climb_delay * 0.5)
	if not unit.climbing_wall or unit.visible or unit.on_wall \
			or unit.global_position != map.to_world(Vector2i(1, 1)):
		push_error("Unit must remain hidden and off the wall during the climb delay")
		quit(1)
		return

	unit._tick_wall_climb(climb_delay * 0.5)
	if unit.climbing_wall or not unit.visible or not unit.on_wall \
			or map.to_grid(unit.global_position) != Vector2i(1, 1):
		push_error("Unit must appear on the wall after the climb delay")
		quit(1)
		return

	print("Unit wall climb delay test passed")
	quit(0)
