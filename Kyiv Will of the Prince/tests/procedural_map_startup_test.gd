extends Node

const MainScene = preload("res://scenes/main.tscn")


func _ready() -> void:
	call_deferred("_run_test")


func _run_test() -> void:
	var game := MainScene.instantiate()
	add_child(game)
	await get_tree().process_frame

	var world_map := game.get("world_map") as WorldMap
	var renderer := game.get_node("MapRenderer") as MapRenderer
	if world_map == null or renderer.world_map != world_map:
		push_error("Main scene did not generate and assign its procedural map")
		get_tree().quit(1)
		return
	if world_map.castle_wall_size().x < 49:
		push_error("Castle walls must be wide enough to keep corner towers spaced apart")
		get_tree().quit(1)
		return

	var sprite := renderer.get_node("MapSprite") as Sprite2D
	if sprite.texture == null:
		push_error("Procedural map renderer did not create its map texture")
		get_tree().quit(1)
		return
	for frame_key in ["ground/grass/0", "ground/grass_wet/0",
			"ground/grass_trampled/0", "decal/mud/0", "reeds/0",
			"ground/woodfloor/0"]:
		if not renderer.frames.has(frame_key):
			push_error("Map renderer did not load expected atlas frame: %s" % frame_key)
			get_tree().quit(1)
			return
	if not renderer.atlas_textures.has("terrain_details"):
		push_error("Map renderer did not load the v3 terrain detail atlas")
		get_tree().quit(1)
		return
	if not _castle_cell_matches_grass(renderer, world_map, WorldMap.Tile.COURTYARD):
		push_error("Castle courtyard must render as clean grass")
		get_tree().quit(1)
		return
	if not _castle_house_paths_reach_gate(world_map):
		push_error("Every castle house must have a trail connected to the gate road")
		get_tree().quit(1)
		return
	if not _castle_house_door_is_visible_path(renderer, world_map):
		push_error("Generated trails to castle houses must be visibly distinct from grass")
		get_tree().quit(1)
		return
	var oversized_source := Image.create_empty(32, 32, false, Image.FORMAT_RGBA8)
	oversized_source.fill(Color.RED)
	var fitted_cell := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	var oversized_test_key := "__test/oversized_cell"
	renderer.frames[oversized_test_key] = Rect2(0, 0, 32, 32)
	renderer._blit_cell_key(fitted_cell, oversized_source, oversized_test_key, Vector2i.ZERO)
	renderer.frames.erase(oversized_test_key)
	if fitted_cell.get_width() != 16 or fitted_cell.get_height() != 16 \
			or fitted_cell.get_pixel(15, 15).r < 0.99:
		push_error("Larger texture frames must fit within one generated map cell")
		get_tree().quit(1)
		return
	world_map.tiles[1][1] = WorldMap.Tile.BRIDGE
	world_map.tiles[1][0] = WorldMap.Tile.ROAD
	world_map.tiles[1][2] = WorldMap.Tile.ROAD
	if renderer._bridge_key_for_cell(1, 1) != "bridge/0":
		push_error("Horizontal road bridge must use the horizontal bridge frame")
		get_tree().quit(1)
		return
	world_map.tiles[1][0] = WorldMap.Tile.WATER
	world_map.tiles[1][2] = WorldMap.Tile.WATER
	world_map.tiles[0][1] = WorldMap.Tile.ROAD
	world_map.tiles[2][1] = WorldMap.Tile.ROAD
	if renderer._bridge_key_for_cell(1, 1) != "bridge/1":
		push_error("Vertical road bridge must use the vertical bridge frame")
		get_tree().quit(1)
		return
	var director: Variant = game.get("director")
	if director == null:
		push_error("Main scene did not create the AI director")
		get_tree().quit(1)
		return
	var existing_wagons: int = director.get_wagons().size()
	director.wave_active = true
	game.current_phase = &"siege"
	director._process(60.0)
	if director.get_wagons().size() != existing_wagons:
		push_error("Supply wagons must not spawn automatically during a siege")
		get_tree().quit(1)
		return
	var wagon_route: Dictionary = director._wagon_route_points()
	var gate_cell: Vector2i = world_map.gate_cells[0]
	var entry_cell: Vector2i = world_map.to_grid(wagon_route.get("entry", Vector2.ZERO))
	var arrival_cell: Vector2i = world_map.to_grid(
			wagon_route.get("destination", Vector2.ZERO))
	if wagon_route.is_empty() or entry_cell != Vector2i(gate_cell.x, world_map.rows - 1) \
			or arrival_cell != gate_cell + Vector2i.DOWN:
		push_error("Supply wagons must use the fixed south-road route to the gate")
		get_tree().quit(1)
		return

	print("Procedural main scene map startup passed")
	get_tree().quit(0)


func _castle_cell_matches_grass(renderer: MapRenderer, world_map: WorldMap,
		tile: int) -> bool:
	var target := Vector2i(-1, -1)
	for y in world_map.rows:
		for x in world_map.columns:
			var cell := Vector2i(x, y)
			if world_map.get_tile(x, y) == tile and world_map.castle_contains_cell(cell):
				target = cell
				break
		if target.x >= 0:
			break
	if target.x < 0:
		return false

	var terrain_img := renderer._atlas_image("terrain")
	var details_img := renderer._atlas_image("terrain_details")
	var structures_img := renderer._atlas_image("structures")
	var render_rng := RandomNumberGenerator.new()
	render_rng.seed = 321
	var detail_rng := RandomNumberGenerator.new()
	detail_rng.seed = 654
	var expected_rng := RandomNumberGenerator.new()
	expected_rng.seed = 321
	var grass_variant := expected_rng.randi_range(0, 3)
	var frame: Rect2 = renderer.frames["ground/grass/%d" % grass_variant]
	var expected_grass := terrain_img.get_region(Rect2i(
			int(frame.position.x), int(frame.position.y),
			int(frame.size.x), int(frame.size.y)))
	if expected_grass.get_width() != 16 or expected_grass.get_height() != 16:
		expected_grass.resize(16, 16, Image.INTERPOLATE_NEAREST)
	var rendered_map := Image.create_empty(world_map.columns * 16, world_map.rows * 16,
			false, Image.FORMAT_RGBA8)
	renderer._blit_cell(rendered_map, terrain_img, details_img, structures_img,
			render_rng, detail_rng, target.x, target.y)
	var rendered_cell := rendered_map.get_region(Rect2i(target.x * 16, target.y * 16,
			16, 16))
	return rendered_cell.get_data() == expected_grass.get_data()


func _castle_house_paths_reach_gate(world_map: WorldMap) -> bool:
	var house_count := 0
	for building in world_map.buildings:
		if not bool(building.get("residence", false)):
			continue
		house_count += 1
		var door_cell: Vector2i = building["door_cell"]
		if world_map.get_tile(door_cell.x, door_cell.y) != WorldMap.Tile.ROAD \
				or not _castle_road_reaches_gate(world_map, door_cell):
			return false
	return house_count > 0


func _castle_road_reaches_gate(world_map: WorldMap, start: Vector2i) -> bool:
	var queue: Array[Vector2i] = [start]
	var visited: Dictionary = {start: true}
	var gates := world_map.gate_cells.duplicate()
	gates.append_array(world_map.inner_gate_cells)
	while not queue.is_empty():
		var current: Vector2i = queue.pop_front()
		for offset in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var next_cell: Vector2i = current + offset
			if gates.has(next_cell):
				return true
			if visited.has(next_cell) \
					or world_map.get_tile(next_cell.x, next_cell.y) != WorldMap.Tile.ROAD:
				continue
			visited[next_cell] = true
			queue.append(next_cell)
	return false


func _castle_house_door_is_visible_path(renderer: MapRenderer, world_map: WorldMap) -> bool:
	var target := Vector2i(-1, -1)
	for building in world_map.buildings:
		if not bool(building.get("residence", false)):
			continue
		target = building["door_cell"]
		if world_map.get_tile(target.x, target.y) == WorldMap.Tile.ROAD:
			break
		target = Vector2i(-1, -1)
	if target.x < 0:
		return false

	var terrain_img := renderer._atlas_image("terrain")
	var details_img := renderer._atlas_image("terrain_details")
	var structures_img := renderer._atlas_image("structures")
	var render_rng := RandomNumberGenerator.new()
	render_rng.seed = 987
	var detail_rng := RandomNumberGenerator.new()
	detail_rng.seed = 654
	var rendered_map := Image.create_empty(world_map.columns * 16, world_map.rows * 16,
			false, Image.FORMAT_RGBA8)
	renderer._blit_cell(rendered_map, terrain_img, details_img, structures_img,
			render_rng, detail_rng, target.x, target.y)
	var rendered_cell := rendered_map.get_region(Rect2i(target.x * 16, target.y * 16,
			16, 16))
	for variant in 4:
		var frame: Rect2 = renderer.frames["ground/grass/%d" % variant]
		var grass := terrain_img.get_region(Rect2i(
				int(frame.position.x), int(frame.position.y),
				int(frame.size.x), int(frame.size.y)))
		if grass.get_width() != 16 or grass.get_height() != 16:
			grass.resize(16, 16, Image.INTERPOLATE_NEAREST)
		if rendered_cell.get_data() == grass.get_data():
			return false
	return true
