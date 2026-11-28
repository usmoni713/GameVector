extends Node


class FakeGame:
	extends Node
	var world_map: WorldMap
	var map_renderer: MapRenderer
	var gate_open := false

	func deploy_siege_ladder(cell: Vector2i,
			approach_cell: Vector2i = Vector2i.ZERO) -> void:
		map_renderer.add_siege_ladder(cell, approach_cell)

	func enemy_ladder_climb_multiplier() -> float:
		return 1.0


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var map := WorldMap.new()
	map.columns = 4
	map.rows = 4
	map.castle_position = Vector2i(2, 2)
	map.tiles.resize(map.rows)
	for y in range(map.rows):
		var row: Array = []
		row.resize(map.columns)
		row.fill(WorldMap.Tile.GRASS)
		map.tiles[y] = row
	map._castle_vertices = [
		Vector2i(1, 1), Vector2i(3, 1), Vector2i(3, 3), Vector2i(1, 3)
	]
	var wall_cell := Vector2i(1, 1)
	map.towers.append({"cell": wall_cell})
	map.set_tile(wall_cell.x, wall_cell.y, WorldMap.Tile.WALL)

	var game := FakeGame.new()
	game.world_map = map
	get_tree().root.add_child(game)
	var map_renderer_scene := load("res://scenes/world/map_renderer.tscn") as PackedScene
	var map_renderer := map_renderer_scene.instantiate() as MapRenderer
	game.add_child(map_renderer)
	game.map_renderer = map_renderer
	map_renderer.setup(map.columns, map.rows)
	var unit := load("res://scripts/unit.gd").new() as BattleUnit
	unit.game_ref = game
	unit.position = map.to_world(Vector2i(1, 0))
	unit.ai_assault_point = unit.global_position
	unit.add_to_group("battle_units")
	get_tree().root.add_child(unit)

	unit.faction = &"enemy"
	var target: BattleUnit = load("res://scripts/unit.gd").new() as BattleUnit
	target.on_wall = false
	target.position = map.to_world(Vector2i(0, 0))
	if unit._should_scale_wall(target):
		push_error("Enemy must not climb a wall to reach a ground target")
		_finish_test(1, game, unit, target)
		return
	target.position = map.to_world(Vector2i(2, 2))
	if not unit._should_scale_wall(target):
		push_error("Enemy must climb to reach a ground target inside closed walls")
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

	var route := unit.nearest_climb_route(unit.global_position)
	if route.is_empty() or not unit._tile_passable(route["approach"]):
		push_error("Enemy ladder approach must be on a traversable cell outside the castle")
		_finish_test(1, game, unit, target)
		return
	if unit._acquire_target(true) != null:
		push_error("Siege test requires an enemy with no nearby defender target")
		_finish_test(1, game, unit, target)
		return
	unit._process(0.01)
	if not unit.climbing_wall or unit.visible \
			or unit.global_position != map.to_world(wall_cell) \
			or not is_equal_approx(unit.wall_climb_remaining, BattleUnit.ENEMY_WALL_CLIMB_DELAY):
		push_error("Enemy must reach the accessible ladder approach and begin climbing")
		_finish_test(1, game, unit, target)
		return
	var ladder := map_renderer.siege_ladders.get(wall_cell) as Sprite2D
	if ladder == null or not ladder.visible \
			or ladder.texture != preload("res://assets_improved/pixel_native/siege/ladder.png") \
			or map.get_tile(wall_cell.x, wall_cell.y) != WorldMap.Tile.WALL:
		push_error("Enemy climbing must deploy the ladder texture without damaging the wall")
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
			or map.to_grid(unit.global_position) != wall_cell \
			or map.get_tile(wall_cell.x, wall_cell.y) != WorldMap.Tile.WALL:
		push_error("Unit must appear on the wall after the climb delay")
		_finish_test(1, game, unit, target)
		return

	target.on_wall = false
	unit._tick_scale_wall(0.1)
	if unit.on_wall or map.to_grid(unit.global_position) != Vector2i(2, 2) \
			or unit._should_scale_wall(target):
		push_error("Climbers must descend inside and not climb the same wall again")
		_finish_test(1, game, unit, target)
		return

	unit.target = target
	var sprite := Sprite2D.new()
	unit.add_child(sprite)
	unit.unit_sprite = sprite
	unit.anim_last_pos = unit.global_position
	unit.facing_sample_position = unit.global_position
	unit.facing_sample_initialized = true
	unit.facing_sample_timer = 0.0
	unit.v2_facing = &"s"
	for _index in range(3):
		var still_position := unit.global_position
		unit.global_position = still_position + Vector2(1.0, 0.0)
		unit._tick_visuals(0.04)
		unit.global_position = still_position
		unit._tick_visuals(0.04)
	if unit.v2_facing != &"s":
		push_error("Tiny blocked movement must not make units spin between facings")
		_finish_test(1, game, unit, target)
		return
	for _index in range(3):
		unit.global_position += Vector2(0.6, 0.0)
		unit._tick_visuals(0.04)
	if unit.v2_facing != &"e":
		push_error("Facing must still follow sustained movement")
		_finish_test(1, game, unit, target)
		return
	target.free()
	target = null
	if unit._acquire_target(true) != null:
		push_error("Unit must safely reacquire when its current target has been freed")
		_finish_test(1, game, unit, target)
		return

	print("Enemy ladder deployment and wall climb test passed")
	_finish_test(0, game, unit, target)


func _finish_test(exit_code: int, game: Node, unit: BattleUnit,
		target: BattleUnit) -> void:
	if is_instance_valid(target):
		target.free()
	unit.free()
	game.free()
	get_tree().quit(exit_code)
