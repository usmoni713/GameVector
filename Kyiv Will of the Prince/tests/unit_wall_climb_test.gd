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

	func get_units_near(center: Vector2, radius: float,
			faction_filter: StringName = &"") -> Array:
		var nearby: Array = []
		for candidate in get_tree().get_nodes_in_group("battle_units"):
			if candidate is BattleUnit \
					and (faction_filter == &"" or candidate.faction == faction_filter) \
					and candidate.global_position.distance_squared_to(center) \
							<= radius * radius:
				nearby.append(candidate)
		return nearby


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var map := WorldMap.new()
	map.columns = 6
	map.rows = 6
	map.castle_position = Vector2i(3, 3)
	map.tiles.resize(map.rows)
	for y in range(map.rows):
		var row: Array = []
		row.resize(map.columns)
		row.fill(WorldMap.Tile.GRASS)
		map.tiles[y] = row
	map._castle_vertices = [
		Vector2i(1, 1), Vector2i(5, 1), Vector2i(5, 5), Vector2i(1, 5)
	]
	var outer_tower_cell := Vector2i(1, 1)
	var inner_tower_cell := Vector2i(3, 3)
	var gate_cell := Vector2i(3, 5)
	for cell in map.castle_wall_cells():
		map.set_tile(cell.x, cell.y, WorldMap.Tile.WALL)
	map.towers.append({
		"cell": outer_tower_cell,
		"collision_radius": 16.0,
		"entry_direction": Vector2(1.0, 1.0).normalized(),
	})
	map.towers.append({"cell": inner_tower_cell, "collision_radius": 16.0})
	map.set_tile(inner_tower_cell.x, inner_tower_cell.y, WorldMap.Tile.WALL)
	map.set_tile(gate_cell.x, gate_cell.y, WorldMap.Tile.GATE)

	var game := FakeGame.new()
	game.world_map = map
	get_tree().root.add_child(game)
	var map_renderer_scene := load("res://scenes/world/map_renderer.tscn") as PackedScene
	var map_renderer := map_renderer_scene.instantiate() as MapRenderer
	game.add_child(map_renderer)
	game.map_renderer = map_renderer
	map_renderer.setup(map.columns, map.rows)
	var outer_wall_lookup: Dictionary = {}
	for cell in map.castle_wall_cells():
		outer_wall_lookup[cell] = true
	var unit := load("res://scripts/unit.gd").new() as BattleUnit
	unit.game_ref = game
	unit.position = map.to_world(Vector2i(2, 0))
	unit.ai_assault_point = unit.global_position
	unit.add_to_group("battle_units")
	get_tree().root.add_child(unit)
	unit.position = map.to_world(Vector2i(0, 0))
	unit._update_wall_state()
	map.set_tile(0, 0, WorldMap.Tile.WALL)
	unit._update_wall_state()
	if not unit.on_wall:
		push_error("Wall state cache must invalidate after the map navigation revision changes")
		_finish_test(1, game, unit, null)
		return
	map.set_tile(0, 0, WorldMap.Tile.GRASS)
	unit._update_wall_state()
	if unit.on_wall:
		push_error("Wall state cache must update when a wall tile is removed")
		_finish_test(1, game, unit, null)
		return
	unit.position = map.to_world(Vector2i(2, 0))
	var outward := (Vector2(outer_tower_cell) - Vector2(map.castle_position)).normalized()
	var tower_offset: Vector2i = map_renderer._tower_render_offset(
			outer_tower_cell, outer_wall_lookup)
	if Vector2(tower_offset).dot(outward) <= 0.0 \
			or map_renderer._tower_render_offset(inner_tower_cell,
					outer_wall_lookup) != Vector2i.ZERO:
		push_error("Outer towers must overhang the wall; interior towers must stay in place")
		_finish_test(1, game, unit, null)
		return

	unit.faction = &"enemy"
	var target: BattleUnit = load("res://scripts/unit.gd").new() as BattleUnit
	target.on_wall = false
	target.position = map.to_world(Vector2i(0, 0))
	if unit._should_scale_wall(target):
		push_error("Enemy must not climb a wall to reach a ground target")
		_finish_test(1, game, unit, target)
		return
	target.position = map.to_world(Vector2i(3, 2))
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

	var climb_cells := map.wall_climb_cells()
	if climb_cells.is_empty() or climb_cells.has(outer_tower_cell) \
			or climb_cells.has(inner_tower_cell) or climb_cells.has(gate_cell):
		push_error("Only ordinary outside wall cells must accept siege ladders")
		_finish_test(1, game, unit, target)
		return
	var route := unit.nearest_climb_route(unit.global_position)
	if route.is_empty() or not unit._tile_passable(route["approach"]) \
			or not climb_cells.has(map.to_grid(route["climb"])):
		push_error("Enemy ladder approach must be on a traversable cell outside the castle")
		_finish_test(1, game, unit, target)
		return
	unit.position = map.tower_entry_point(outer_tower_cell, false,
			unit.navigation_collision_radius())
	if not unit._climb_onto_wall(map.to_world(outer_tower_cell)):
		push_error("An outer tower must be climbable without a ladder")
		_finish_test(1, game, unit, target)
		return
	if unit.visible or unit.on_wall or not unit.climbing_wall \
			or unit.vertical_state != BattleUnit.VerticalState.CLIMBING \
			or not is_equal_approx(unit.wall_climb_remaining, BattleUnit.TOWER_CLIMB_DELAY):
		push_error("A unit must disappear immediately when it enters a tower")
		_finish_test(1, game, unit, target)
		return
	var hp_before_tower_climb_hit := unit.hp
	unit.take_damage(100.0, unit.global_position, &"melee")
	if not is_equal_approx(unit.hp, hp_before_tower_climb_hit):
		push_error("Units inside a tower must be protected from melee damage")
		_finish_test(1, game, unit, target)
		return
	unit._tick_wall_climb(BattleUnit.TOWER_CLIMB_DELAY - 0.1)
	if unit.visible or unit.on_wall or not unit.climbing_wall:
		push_error("A unit must stay hidden inside the tower during the climb")
		_finish_test(1, game, unit, target)
		return
	unit._tick_wall_climb(0.2)
	if not unit.visible or not unit.on_wall or unit.climbing_wall \
			or unit.height_layer != BattleUnit.HeightLayer.WALL_TOP \
			or unit.z_index <= 0 \
			or map.to_grid(unit.global_position) != outer_tower_cell:
		push_error("A unit must emerge from the tower onto its wall cell")
		_finish_test(1, game, unit, target)
		return
	map_renderer.release_climb_cell(outer_tower_cell, unit)
	unit.on_wall = false
	unit.position = map.to_world(Vector2i(2, 0))
	if unit._climb_onto_wall(map.to_world(inner_tower_cell)) \
			or unit._climb_onto_wall(map.to_world(gate_cell)):
		push_error("Interior towers and gate tiles must not be climb points")
		_finish_test(1, game, unit, target)
		return
	unit.faction = &"defender"
	unit.position = map.to_world(climb_cells[0] + Vector2i.UP)
	if unit._climb_onto_wall(map.to_world(climb_cells[0])):
		push_error("Defenders must not climb an ordinary wall without a ladder")
		_finish_test(1, game, unit, target)
		return
	unit.faction = &"enemy"
	unit.position = route["approach"]
	unit.ai_assault_point = route["approach"]
	unit.wall_entry_point = route["climb"]
	unit.wall_approach_point = route["approach"]
	var climb_cell := map.to_grid(route["climb"])
	var climb_sprite := Sprite2D.new()
	climb_sprite.scale = Vector2(1.2, 0.8)
	unit.add_child(climb_sprite)
	unit.unit_sprite = climb_sprite
	unit.wall_climb_base_scale = climb_sprite.scale
	if unit._acquire_target(true) != null:
		push_error("Siege test requires an enemy with no nearby defender target")
		_finish_test(1, game, unit, target)
		return
	unit._tick_scale_wall(0.01)
	if not unit.climbing_wall or not unit.visible \
			or unit.global_position != route["approach"] \
			or unit.wall_climb_cell != climb_cell \
			or not is_equal_approx(unit.wall_climb_remaining, BattleUnit.ENEMY_WALL_CLIMB_DELAY):
		push_error("Enemy must start climbing from the accessible ladder approach")
		_finish_test(1, game, unit, target)
		return
	unit._tick_visuals(0.0)
	if not is_equal_approx(unit.unit_sprite.scale.x, 1.02) \
			or not is_equal_approx(unit.unit_sprite.scale.y, 0.68):
		push_error("A ladder climber must start at 85% of its normal scale")
		_finish_test(1, game, unit, target)
		return
	var ladder := map_renderer.siege_ladders.get(climb_cell) as Sprite2D
	var ladder_texture := ladder.texture as AtlasTexture if ladder != null else null
	var approach_direction := Vector2(unit.wall_climb_approach_cell - climb_cell).normalized()
	var expected_ladder_position := map.to_world(climb_cell) + approach_direction * 4.0
	var expected_shadow_position := expected_ladder_position \
			+ Vector2(8.0, 10.0) + approach_direction * 4.0
	var shadow := map_renderer.siege_ladder_layer.get_node_or_null(
			"LadderShadow_%d_%d" % [climb_cell.x, climb_cell.y]) as Sprite2D
	if ladder == null or not ladder.visible \
			or ladder_texture == null \
			or ladder_texture.atlas.resource_path \
					!= "res://Textures/Buildings/Siege/Atlases/Siege__Atlases__pixel_kit_v3__Atlases__siege.png" \
			or ladder_texture.region.size != Vector2(12.0, 40.0) \
			or ladder.position.distance_to(expected_ladder_position) > 0.01 \
			or not is_equal_approx(ladder.rotation,
					(-approach_direction).angle() + PI * 0.5) \
			or ladder.z_index <= map_renderer.fortification_layer.z_index \
			or ladder.z_index >= 0 \
			or not ladder.material is ShaderMaterial \
			or shadow == null or shadow.texture != ladder.texture \
			or shadow.position.distance_to(expected_shadow_position) > 0.01 \
			or shadow.z_index >= map_renderer.fortification_layer.z_index \
			or shadow.z_index <= -10 \
			or shadow.modulate != Color(0.0, 0.0, 0.0, 0.35) \
			or map.get_tile(climb_cell.x, climb_cell.y) != WorldMap.Tile.WALL \
			or map_renderer.siege_ladders.has(outer_tower_cell) \
			or map_renderer.siege_ladders.has(inner_tower_cell) \
			or map_renderer.siege_ladders.has(gate_cell):
		push_error("Enemy climbing must deploy layered ladder visuals without damaging the wall")
		_finish_test(1, game, unit, target)
		return
	var queued_unit := load("res://scripts/unit.gd").new() as BattleUnit
	queued_unit.game_ref = game
	queued_unit.faction = &"enemy"
	queued_unit.position = route["approach"]
	queued_unit.add_to_group("battle_units")
	get_tree().root.add_child(queued_unit)
	if queued_unit._climb_onto_wall(route["climb"]):
		push_error("Only one unit may occupy a ladder or tower entrance")
		queued_unit.free()
		_finish_test(1, game, unit, target)
		return
	var alternate_route := queued_unit.nearest_climb_route(route["approach"])
	if alternate_route.is_empty() \
			or map.to_grid(alternate_route["climb"]) == climb_cell:
		push_error("Waiting units should choose another available wall entrance")
		queued_unit.free()
		_finish_test(1, game, unit, target)
		return
	queued_unit.free()

	var climb_delay: float = unit.wall_climb_remaining
	var climb_start := unit.global_position
	unit._tick_wall_climb(climb_delay * 0.5)
	var wall_position := map.to_world(climb_cell)
	if not unit.climbing_wall or not unit.visible or unit.on_wall \
			or unit.global_position == climb_start \
			or unit.global_position.distance_to(wall_position) \
					>= climb_start.distance_to(wall_position) \
			or not is_equal_approx(unit.unit_sprite.scale.x, 1.11) \
			or not is_equal_approx(unit.unit_sprite.scale.y, 0.74):
		push_error("Unit must visibly climb and scale smoothly toward the selected wall cell")
		_finish_test(1, game, unit, target)
		return

	unit._tick_wall_climb(climb_delay * 0.5)
	if unit.climbing_wall or not unit.visible or not unit.on_wall \
			or map.to_grid(unit.global_position) != climb_cell \
			or map.get_tile(climb_cell.x, climb_cell.y) != WorldMap.Tile.WALL \
			or not is_equal_approx(unit.unit_sprite.scale.x, 1.2) \
			or not is_equal_approx(unit.unit_sprite.scale.y, 0.8):
		push_error("Unit must finish the climb at full scale on the wall")
		_finish_test(1, game, unit, target)
		return

	unit.speed = 120.0
	var position_before_wall_travel := unit.global_position
	unit._tick_scale_wall(0.01, target)
	if not unit.on_wall or unit.global_position.distance_to(position_before_wall_travel) > 2.0:
		push_error("A unit must walk the wall instead of jumping between tower points")
		_finish_test(1, game, unit, target)
		return
	target.on_wall = false
	for _index in range(100):
		unit._tick_scale_wall(0.1, target)
		if not unit.on_wall:
			break
	var ended_at_tower := false
	for tower_cell in map.tower_climb_cells():
		var door := map.tower_entry_point(tower_cell, true,
				unit.navigation_collision_radius())
		if unit.global_position.distance_to(door) < 12.0:
			ended_at_tower = true
			break
	var ended_inside := map.castle_contains_cell(map.to_grid(unit.global_position))
	var should_scale_again := unit._should_scale_wall(target)
	if unit.on_wall or not ended_inside or ended_at_tower or should_scale_again:
		push_error("Climbers must descend through a tower and emerge at its inner door")
		_finish_test(1, game, unit, target)
		return

	unit.faction = &"defender"
	unit.issue_wall_order(map.to_world(outer_tower_cell))
	unit._tick_garrison(0.01)
	if not unit.climbing_wall or unit.visible:
		push_error("A direct wall order must route the unit through a hidden tower climb")
		_finish_test(1, game, unit, target)
		return
	unit._tick_wall_climb(BattleUnit.TOWER_CLIMB_DELAY)
	if not unit.on_wall or unit.height_layer != BattleUnit.HeightLayer.WALL_TOP:
		push_error("A unit sent to a wall must emerge at the WALL_TOP height")
		_finish_test(1, game, unit, target)
		return
	var ground_goal := map.to_world(Vector2i(3, 2))
	unit.issue_ground_order(ground_goal)
	unit._descend_toward(0.01, ground_goal)
	if not unit.climbing_wall or unit.visible:
		push_error("A ground order from the wall must descend through a tower")
		_finish_test(1, game, unit, target)
		return
	for _index in range(ceili(BattleUnit.TOWER_CLIMB_DELAY / 0.1)):
		unit._tick_wall_climb(0.1)
	if unit.on_wall or unit.height_layer != BattleUnit.HeightLayer.GROUND \
			or not unit.visible:
		push_error("A descending unit must appear at the ground-side tower door")
		_finish_test(1, game, unit, target)
		return

	unit.target = target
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
	var blocker := load("res://scripts/unit.gd").new() as BattleUnit
	blocker.position = Vector2(112.0, 100.0)
	blocker.faction = unit.faction
	blocker.add_to_group("battle_units")
	get_tree().root.add_child(blocker)
	unit.position = Vector2(100.0, 100.0)
	blocker.position = Vector2(124.0, 100.0)
	if unit._calculate_separation().length_squared() < 0.001:
		push_error("Nearby allies must receive a spacing direction")
		_finish_test(1, game, unit, blocker)
		return
	blocker.position = Vector2(112.0, 100.0)
	if unit._can_move_without_crossing(Vector2(124.0, 100.0)):
		push_error("Units must not cross through another unit")
		_finish_test(1, game, unit, blocker)
		return
	unit._try_step(Vector2(24.0, 0.0))
	if unit.global_position != Vector2(100.0, 100.0):
		push_error("Ground movement must stop before crossing another unit")
		_finish_test(1, game, unit, blocker)
		return
	blocker.free()

	unit.position = map.tower_entry_point(outer_tower_cell, true,
			unit.navigation_collision_radius())
	unit.issue_wall_order(map.to_world(outer_tower_cell))
	unit._tick_garrison(0.01)
	if not unit.climbing_wall:
		push_error("A unit must be able to climb the tower before testing collapse")
		_finish_test(1, game, unit, target)
		return
	unit._tick_wall_climb(BattleUnit.TOWER_CLIMB_DELAY)
	var hp_before_tower_collapse := unit.hp
	map.destroy_tower(map.towers[0])
	unit._process(0.01)
	if unit.on_wall or unit.climbing_wall \
			or unit.height_layer != BattleUnit.HeightLayer.GROUND \
			or unit.hp >= hp_before_tower_collapse:
		push_error("A unit on a destroyed tower must fall safely to the ground")
		_finish_test(1, game, unit, target)
		return

	var river_map := WorldMap.new()
	river_map.columns = 3
	river_map.rows = 1
	river_map.tiles = [[WorldMap.Tile.GRASS, WorldMap.Tile.WATER, WorldMap.Tile.GRASS]]
	game.world_map = river_map
	unit.position = river_map.to_world(Vector2i.ZERO)
	var position_before_river_step := unit.global_position
	unit._try_step(Vector2(32.0, 0.0))
	if unit.global_position.distance_to(position_before_river_step) <= 0.0 \
			or unit.global_position.distance_to(position_before_river_step) >= 32.0:
		push_error("Enemies must cross water at a reduced movement speed")
		_finish_test(1, game, unit, target)
		return
	river_map.set_tile(1, 0, WorldMap.Tile.SHALLOW_WATER)
	unit.faction = &"defender"
	unit.position = river_map.to_world(Vector2i.ZERO)
	position_before_river_step = unit.global_position
	unit._try_step(Vector2(32.0, 0.0))
	var shallow_step_distance := unit.global_position.distance_to(
			position_before_river_step)
	if shallow_step_distance <= 0.0 or shallow_step_distance >= 32.0:
		push_error("Friendly units must wade through shallow water at reduced speed")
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
