extends Node


class FakeGame:
	extends Node
	var world_map: WorldMap
	var gate_open := false


func _ready() -> void:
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
	get_tree().root.add_child(game)
	var unit := load("res://scripts/unit.gd").new() as BattleUnit
	unit.game_ref = game
	unit.position = map.to_world(Vector2i(1, 0))
	get_tree().root.add_child(unit)

	unit.faction = &"enemy"
	var target: BattleUnit = load("res://scripts/unit.gd").new() as BattleUnit
	target.on_wall = false
	if unit._should_scale_wall(target):
		push_error("Enemy must not climb a wall to reach a ground target")
		_finish_test(1, game, unit, target)
		return
	target.on_wall = true
	if not unit._should_scale_wall(target):
		push_error("Enemy must still climb to reach a target on the wall")
		_finish_test(1, game, unit, target)
		return
	game.gate_open = true
	if unit._should_scale_wall(target):
		push_error("Enemy must use the open gate instead of climbing")
		_finish_test(1, game, unit, target)
		return
	game.gate_open = false

	if not unit._climb_onto_wall(map.to_world(Vector2i(1, 1))) \
			or not unit.climbing_wall or unit.visible \
			or unit.global_position != map.to_world(Vector2i(1, 1)) \
			or not is_equal_approx(unit.wall_climb_remaining, 5.0):
		push_error("Unit must enter the tower, disappear, and wait there for five seconds")
		_finish_test(1, game, unit, target)
		return

	var climb_delay: float = unit.wall_climb_remaining
	unit._tick_wall_climb(climb_delay * 0.5)
	if not unit.climbing_wall or unit.visible or unit.on_wall \
			or unit.global_position != map.to_world(Vector2i(1, 1)):
		push_error("Unit must remain hidden and off the wall during the climb delay")
		_finish_test(1, game, unit, target)
		return

	unit._tick_wall_climb(climb_delay * 0.5)
	if unit.climbing_wall or not unit.visible or not unit.on_wall \
			or map.to_grid(unit.global_position) != Vector2i(1, 1):
		push_error("Unit must appear on the wall after the climb delay")
		_finish_test(1, game, unit, target)
		return

	unit.target = target
	target.free()
	target = null
	if unit._acquire_target(true) != null:
		push_error("Unit must safely reacquire when its current target has been freed")
		_finish_test(1, game, unit, target)
		return

	print("Unit wall climb delay test passed")
	_finish_test(0, game, unit, target)


func _finish_test(exit_code: int, game: Node, unit: BattleUnit,
		target: BattleUnit) -> void:
	if is_instance_valid(target):
		target.free()
	unit.free()
	game.free()
	get_tree().quit(exit_code)
