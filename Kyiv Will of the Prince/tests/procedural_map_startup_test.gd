extends Node

const MainScene = preload("res://scenes/main.tscn")
const FortificationSystem = preload("res://scripts/worldgen/fortification_system.gd")
const CASTLE_WALL_BUILDING_CLEARANCE := 3
const GATE_TOWER_BUILDING_CLEARANCE := 3


func _ready() -> void:
	call_deferred("_run_test")


func _run_test() -> void:
	var game := MainScene.instantiate()
	add_child(game)
	var initialized: bool = await _wait_for_game_initialization(game)
	if not initialized:
		push_error("Game loading did not finish within the test timeout")
		get_tree().quit(1)
		return

	var world_map := game.get("world_map") as WorldMap
	var renderer := game.get_node("MapRenderer") as MapRenderer
	if world_map == null or renderer.world_map != world_map:
		push_error("Main scene did not generate and assign its procedural map")
		get_tree().quit(1)
		return
	if not _course_status_panel_uses_resource_panel(game):
		push_error("Historical course resources must stay in the top-left resource panel")
		get_tree().quit(1)
		return
	if not _navigation_data_is_prepared(world_map):
		push_error("Navigation data must be ready before units enter the map")
		get_tree().quit(1)
		return
	if not _fortification_geometry_is_valid(world_map):
		push_error("Castle walls and midpoint towers must use straight geometric segments")
		get_tree().quit(1)
		return
	if not _water_generation_is_compact(world_map):
		push_error("Water must contain compact lakes and one or two connected rivers")
		get_tree().quit(1)
		return
	if world_map.castle_wall_size().x < 49:
		push_error("Castle walls must be wide enough to keep corner towers spaced apart")
		get_tree().quit(1)
		return
	if not _castle_wall_ring_is_valid(world_map):
		push_error("Generated castle wall ring must not contain gaps or dangling segments")
		get_tree().quit(1)
		return
	if not _random_rocks_and_pits_are_removed(renderer, world_map):
		push_error("Random rocks, pebble patches, and puddle pits must not be generated")
		get_tree().quit(1)
		return
	if not _castle_sections_are_distinct(world_map):
		push_error("Castle must have separate residential, warehouse, special, and plaza areas")
		get_tree().quit(1)
		return
	if not _castle_sections_survive_map_sizes():
		push_error("Castle sections must remain valid across supported map sizes and shapes")
		get_tree().quit(1)
		return
	if not _castle_midpoint_towers_are_present(world_map):
		push_error("Long castle walls must have enlarged midpoint towers")
		get_tree().quit(1)
		return
	if not _castle_clearance_has_no_nature_or_water(world_map):
		push_error("Water, trees, bushes, and rocks must stay outside the castle wall buffer")
		get_tree().quit(1)
		return
	if not _castle_buildings_respect_wall_clearance(world_map):
		push_error("Castle buildings must keep clear of the walls and gatehouse towers")
		get_tree().quit(1)
		return
	if not _city_sites_respect_castle_clearance(world_map):
		push_error("Generated settlement sites must stay outside the castle wall buffer")
		get_tree().quit(1)
		return

	var sprite := renderer.get_node("MapSprite") as Sprite2D
	if sprite.texture == null:
		push_error("Procedural map renderer did not create its map texture")
		get_tree().quit(1)
		return
	if not _rendered_map_has_no_transparent_pixels(renderer):
		push_error("Procedural map contains transparent terrain pixels")
		get_tree().quit(1)
		return
	if not _water_overlay_is_batched(renderer):
		push_error("Animated water must render through a single pixel-correct overlay")
		get_tree().quit(1)
		return
	if not _expanded_wall_frames_render_at_cell_scale(renderer):
		push_error("Expanded stone wall textures must exist and align to the map cell")
		get_tree().quit(1)
		return
	var tower_wall_ratio := FortificationSystem.ROUND_TOWER_DIAMETER \
			/ FortificationSystem.WALL_THICKNESS
	if tower_wall_ratio < 1.5 or tower_wall_ratio > 1.8:
		push_error("Castle towers must keep the configured wall proportions")
		get_tree().quit(1)
		return
	var fortification_renderer := renderer.get_node(
			"FortificationLayer") as FortificationRenderer
	if not _fortification_layers_are_ordered(fortification_renderer):
		push_error("Walls, gates, and towers must use the configured Z order")
		get_tree().quit(1)
		return
	for frame_key in ["ground/grass/0", "ground/grass_wet/0",
			"ground/grass_trampled/0", "reeds/0",
			"ground/woodfloor/0", "ground/flagstone/0", "street/fountain/0",
			"street/bench", "street/flower_box"]:
		if not renderer.frames.has(frame_key):
			push_error("Map renderer did not load expected atlas frame: %s" % frame_key)
			get_tree().quit(1)
			return
	if not renderer.atlas_textures.has("terrain_details"):
		push_error("Map renderer did not load the v3 terrain detail atlas")
		get_tree().quit(1)
		return
	if not renderer.atlas_textures.has("city_props"):
		push_error("Map renderer did not load the city props atlas")
		get_tree().quit(1)
		return
	if not _castle_plaza_renders_as_flagstone(renderer, world_map):
		push_error("The fountain area must render as flagstone")
		get_tree().quit(1)
		return
	if not _castle_outer_plaza_renders_as_grass(renderer, world_map):
		push_error("The non-paved castle plaza must render as clean grass")
		get_tree().quit(1)
		return
	if not _castle_plaza_roads_render_as_trails(renderer, world_map):
		push_error("Castle roads crossing the plaza must render as visible trails")
		get_tree().quit(1)
		return
	if not _castle_fountain_is_centered(renderer, world_map):
		push_error("The castle fountain must render centered on the plaza")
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


func _wait_for_game_initialization(game: Node) -> bool:
	for _frame in 180:
		if bool(game.get("initialization_complete")):
			return true
		await get_tree().process_frame
	return bool(game.get("initialization_complete"))


func _castle_cell_matches_grass(renderer: MapRenderer, world_map: WorldMap,
		tile: int) -> bool:
	var target := Vector2i(-1, -1)
	for y in world_map.rows:
		for x in world_map.columns:
			var cell := Vector2i(x, y)
			if world_map.get_tile(x, y) == tile and world_map.castle_contains_cell(cell) \
					and not world_map.castle_plaza_cells.has(cell):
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


func _castle_sections_are_distinct(world_map: WorldMap) -> bool:
	if world_map.castle_plaza_cells.size() < 100 or world_map.cities.is_empty():
		return false
	if world_map.castle_plaza_paved_cells.size() != 25:
		return false
	if not _castle_districts_are_valid(world_map) \
			or not _castle_ring_road_reaches_gate(world_map):
		return false
	for paved_cell in world_map.castle_plaza_paved_cells:
		if not world_map.castle_plaza_cells.has(paved_cell):
			return false
	var center: Vector2i = world_map.cities[0]["cell"]
	var section_counts: Dictionary = {}
	var warehouse_rects: Array[Rect2i] = []
	for building in world_map.buildings:
		var section := str(building.get("section", ""))
		section_counts[section] = int(section_counts.get(section, 0)) + 1
		var cell: Vector2i = building["cell"]
		if section == "warehouse":
			warehouse_rects.append(Rect2i(cell, Vector2i(
					int(building.get("w", 1)), int(building.get("h", 1)))))
		for dy in int(building.get("h", 1)):
			for dx in int(building.get("w", 1)):
				if world_map.castle_plaza_cells.has(cell + Vector2i(dx, dy)):
					return false
		var door_cell: Vector2i = building["door_cell"]
		if world_map.castle_plaza_cells.has(door_cell):
			return false
		if bool(building.get("residence", false)) and section != "residential":
			return false
	if int(section_counts.get("residential", 0)) < 32 \
			or int(section_counts.get("warehouse", 0)) != 3 \
			or int(section_counts.get("special", 0)) != 1:
		return false
	for i in range(warehouse_rects.size()):
		for j in range(i + 1, warehouse_rects.size()):
			if warehouse_rects[i].grow(1).intersects(warehouse_rects[j]):
				return false

	var found_fountain := false
	var bench_count := 0
	var flower_box_count := 0
	for prop in world_map.props:
		var kind := str(prop.get("kind", ""))
		var cell: Vector2i = prop.get("cell", Vector2i(-1, -1))
		if kind == "street/fountain":
			if cell != center or not world_map.castle_plaza_cells.has(cell):
				return false
			found_fountain = true
		elif kind == "street/bench":
			if not world_map.castle_plaza_cells.has(cell):
				return false
			bench_count += 1
		elif kind == "street/flower_box":
			if not world_map.castle_plaza_cells.has(cell):
				return false
			flower_box_count += 1
	return found_fountain and bench_count == 4 and flower_box_count == 4


func _castle_districts_are_valid(world_map: WorldMap) -> bool:
	var district_bounds: Dictionary = {}
	var district_kinds: Dictionary = {}
	var footprints: Array[Rect2i] = []
	for district: Dictionary in world_map.castle_districts:
		var district_id := str(district.get("id", ""))
		var bounds: Rect2i = district.get("bounds", Rect2i())
		if district_id.is_empty() or bounds.size.x <= 0 or bounds.size.y <= 0 \
				or district_bounds.has(district_id):
			return false
		district_bounds[district_id] = bounds
		district_kinds[district_id] = str(district.get("kind", ""))
	for index in world_map.castle_districts.size():
		var first: Rect2i = world_map.castle_districts[index]["bounds"]
		for other_index in range(index + 1, world_map.castle_districts.size()):
			var second: Rect2i = world_map.castle_districts[other_index]["bounds"]
			if first.intersects(second):
				return false
	for building: Dictionary in world_map.buildings:
		var district_id := str(building.get("zone_id", ""))
		if not district_bounds.has(district_id):
			return false
		var expected_kind := "special"
		if bool(building.get("residence", false)):
			expected_kind = "residential"
		elif str(building.get("kind", "")) == "warehouse":
			expected_kind = "warehouse"
		if district_kinds[district_id] != expected_kind:
			return false
		var bounds: Rect2i = district_bounds[district_id]
		var footprint := Rect2i(building["cell"], Vector2i(
				int(building.get("w", 1)), int(building.get("h", 1))))
		if not bounds.encloses(footprint):
			return false
		for other: Rect2i in footprints:
			if footprint.grow(1).intersects(other):
				return false
		footprints.append(footprint)
		for y in range(footprint.position.y, footprint.end.y):
			for x in range(footprint.position.x, footprint.end.x):
				var cell := Vector2i(x, y)
				if world_map.castle_road_cells.has(cell) \
						or world_map.castle_ring_road_cells.has(cell):
					return false
	return true


func _castle_ring_road_reaches_gate(world_map: WorldMap) -> bool:
	if world_map.castle_ring_road_cells.is_empty():
		return false
	var pending: Array[Vector2i] = []
	var visited: Dictionary = {}
	for cell: Vector2i in world_map.castle_ring_road_cells:
		pending.append(cell)
		visited[cell] = true
		break
	var gates := world_map.gate_cells.duplicate()
	gates.append_array(world_map.inner_gate_cells)
	var reached_gate := false
	while not pending.is_empty():
		var current: Vector2i = pending.pop_front()
		if gates.has(current):
			reached_gate = true
		for offset in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var neighbor: Vector2i = current + offset
			if visited.has(neighbor) or not world_map.castle_road_cells.has(neighbor):
				continue
			visited[neighbor] = true
			pending.append(neighbor)
	if not reached_gate:
		for gate_cell in gates:
			for offset in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
				if visited.has(gate_cell + offset):
					reached_gate = true
					break
			if reached_gate:
				break
	if not reached_gate:
		return false
	for ring_cell: Vector2i in world_map.castle_ring_road_cells:
		if not visited.has(ring_cell) \
				or world_map.get_tile(ring_cell.x, ring_cell.y) != WorldMap.Tile.ROAD:
			return false
	return true


func _random_rocks_and_pits_are_removed(renderer: MapRenderer,
		world_map: WorldMap) -> bool:
	for prop in world_map.props:
		if str(prop.get("kind", "")) == "rock":
			return false
	for frame_key in renderer.frames:
		if str(frame_key).begins_with("decal/mud/") or frame_key == "obj/mud_pit":
			return false

	var detail_rng := RandomNumberGenerator.new()
	detail_rng.seed = 192
	for _attempt in 256:
		if renderer._surface_detail_key(WorldMap.Tile.DIRT, 1.0,
				detail_rng).begins_with("decal/puddle/"):
			return false
	var muddy_rng := RandomNumberGenerator.new()
	muddy_rng.seed = 192
	for _attempt in 256:
		if renderer._surface_detail_key(WorldMap.Tile.DIRT, 1.0,
				muddy_rng).begins_with("decal/mud/"):
			return false

	var terrain_img := renderer._atlas_image("terrain")
	var pebble_images: Array[Image] = []
	for variant in 3:
		var pebble_image := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
		pebble_image.fill(Color.TRANSPARENT)
		renderer._blit_cell_key(pebble_image, terrain_img,
				"decal/pebbles/%d" % variant, Vector2i.ZERO)
		pebble_images.append(pebble_image)
	for seed in 256:
		var decal_rng := RandomNumberGenerator.new()
		decal_rng.seed = seed
		var decal_image := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
		decal_image.fill(Color.TRANSPARENT)
		renderer._blit_decal(decal_image, terrain_img, decal_rng, Vector2i.ZERO)
		for pebble_image in pebble_images:
			if decal_image.get_data() == pebble_image.get_data():
				return false
	return true


func _castle_plaza_renders_as_flagstone(renderer: MapRenderer,
		world_map: WorldMap) -> bool:
	if world_map.cities.is_empty():
		return false
	var center: Vector2i = world_map.cities[0]["cell"]
	if not world_map.castle_plaza_cells.has(center):
		return false
	var terrain_img := renderer._atlas_image("terrain")
	var details_img := renderer._atlas_image("terrain_details")
	var structures_img := renderer._atlas_image("structures")
	var render_rng := RandomNumberGenerator.new()
	render_rng.seed = 246
	var detail_rng := RandomNumberGenerator.new()
	detail_rng.seed = 135
	var rendered_map := Image.create_empty(world_map.columns * 16, world_map.rows * 16,
			false, Image.FORMAT_RGBA8)
	renderer._blit_cell(rendered_map, terrain_img, details_img, structures_img,
			render_rng, detail_rng, center.x, center.y)
	var rendered_cell := rendered_map.get_region(Rect2i(center.x * 16, center.y * 16,
			16, 16))
	for variant in 3:
		var frame: Rect2 = renderer.frames["ground/flagstone/%d" % variant]
		var expected := terrain_img.get_region(Rect2i(
				int(frame.position.x), int(frame.position.y),
				int(frame.size.x), int(frame.size.y)))
		if expected.get_width() != 16 or expected.get_height() != 16:
			expected.resize(16, 16, Image.INTERPOLATE_NEAREST)
		if rendered_cell.get_data() == expected.get_data():
			return true
	return false


func _course_status_panel_uses_resource_panel(game: Node) -> bool:
	var resource_row := game.get_node(
			"UI/GameHUD/HUDRoot/MainMargin/MainLayout/ResourcePanel/ResourceRow")
	var course_panel_path := (
			"UI/GameHUD/HUDRoot/MainMargin/MainLayout/ResourcePanel/ResourceRow/CourseStatusPanel")
	var course_panel := game.get_node_or_null(course_panel_path) as PanelContainer
	if course_panel == null or course_panel.get_parent() != resource_row:
		return false
	var hud := game.get_node("UI/GameHUD") as GameHUD
	var course_manager := game.get_node("PoliticalCourseManager") as PoliticalCourseManager
	var course_label := course_panel.get_node("CourseStatusLabel") as Label
	course_manager.enabled = true
	hud.update_course_display()
	var shown_in_campaign := course_panel.visible \
			and course_label.text.contains("Воля:") \
			and course_label.text.contains("Дружина:") \
			and course_label.text.contains("Земля:") \
			and course_label.text.contains("Церковь:")
	course_manager.enabled = false
	hud.update_course_display()
	return shown_in_campaign and not course_panel.visible \
			and course_label.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT


func _castle_outer_plaza_renders_as_grass(renderer: MapRenderer,
		world_map: WorldMap) -> bool:
	if world_map.cities.is_empty():
		return false
	var target := Vector2i(-1, -1)
	for cell: Vector2i in world_map.castle_plaza_cells:
		if not world_map.castle_plaza_paved_cells.has(cell) \
				and world_map.get_tile(cell.x, cell.y) == WorldMap.Tile.COURTYARD:
			target = cell
			break
	if target.x < 0:
		return false
	var terrain_img := renderer._atlas_image("terrain")
	var details_img := renderer._atlas_image("terrain_details")
	var structures_img := renderer._atlas_image("structures")
	var render_rng := RandomNumberGenerator.new()
	render_rng.seed = 246
	var expected_rng := RandomNumberGenerator.new()
	expected_rng.seed = 246
	var grass_variant := expected_rng.randi_range(0, 3)
	var frame: Rect2 = renderer.frames["ground/grass/%d" % grass_variant]
	var expected := terrain_img.get_region(Rect2i(int(frame.position.x),
			int(frame.position.y), int(frame.size.x), int(frame.size.y)))
	if expected.get_width() != 16 or expected.get_height() != 16:
		expected.resize(16, 16, Image.INTERPOLATE_NEAREST)
	var detail_rng := RandomNumberGenerator.new()
	detail_rng.seed = 135
	var rendered_map := Image.create_empty(world_map.columns * 16, world_map.rows * 16,
			false, Image.FORMAT_RGBA8)
	renderer._blit_cell(rendered_map, terrain_img, details_img, structures_img,
			render_rng, detail_rng, target.x, target.y)
	var rendered_cell := rendered_map.get_region(Rect2i(target.x * 16, target.y * 16,
			16, 16))
	return rendered_cell.get_data() == expected.get_data()


func _castle_plaza_roads_render_as_trails(renderer: MapRenderer,
		world_map: WorldMap) -> bool:
	var target := Vector2i(-1, -1)
	for cell: Vector2i in world_map.castle_plaza_cells:
		if not world_map.castle_plaza_paved_cells.has(cell) \
				and world_map.get_tile(cell.x, cell.y) in [
					WorldMap.Tile.ROAD, WorldMap.Tile.GATE]:
			target = cell
			break
	if target.x < 0:
		return false
	var terrain_img := renderer._atlas_image("terrain")
	var details_img := renderer._atlas_image("terrain_details")
	var structures_img := renderer._atlas_image("structures")
	var render_rng := RandomNumberGenerator.new()
	render_rng.seed = 246
	var detail_rng := RandomNumberGenerator.new()
	detail_rng.seed = 135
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


func _castle_fountain_is_centered(renderer: MapRenderer,
		world_map: WorldMap) -> bool:
	var center: Vector2i = world_map.cities[0]["cell"]
	var props_img := renderer._atlas_image("props")
	var city_props_img := renderer._atlas_image("city_props")
	var frame: Rect2 = renderer.frames["street/fountain/0"]
	var source_center := city_props_img.get_pixel(
			int(frame.position.x + frame.size.x / 2.0),
			int(frame.position.y + frame.size.y / 2.0))
	if source_center.a <= 0.0:
		return false
	var props_layer := Image.create_empty(world_map.columns * 16,
			world_map.rows * 16, false, Image.FORMAT_RGBA8)
	props_layer.fill(Color.TRANSPARENT)
	renderer._blit_props(props_layer, props_img, city_props_img)
	var rendered_center := props_layer.get_pixel(center.x * 16 + 8,
			center.y * 16 + 8)
	return rendered_center == source_center


func _castle_sections_survive_map_sizes() -> bool:
	var test_maps := [
		{"width": 108, "height": 78, "seed": 1101},
		{"width": 144, "height": 102, "seed": 2202},
		{"width": 192, "height": 132, "seed": 3303},
		{"width": 108, "height": 78, "seed": 4404},
		{"width": 108, "height": 78, "seed": 5505},
		{"width": 108, "height": 78, "seed": 6606},
		{"width": 128, "height": 92, "seed": 7707},
	]
	for test_case in test_maps:
		var test_map := WorldMap.new()
		test_map.generate(test_case["width"], test_case["height"], test_case["seed"])
		if not _tile_grid_is_complete(test_map):
			push_error("Generated terrain grid contains empty or invalid cells for seed %d" % [
					test_case["seed"]])
			return false
		if not _water_generation_is_compact(test_map):
			push_error("Water generation failed compactness checks for seed %d" % [
					test_case["seed"]])
			return false
		if not _castle_sections_are_distinct(test_map):
			push_error("Castle sections failed for shape %s and seed %d" % [
					test_map.castle_shape, test_case["seed"]])
			return false
		if not _castle_midpoint_towers_are_present(test_map):
			push_error("Castle wall midpoint towers failed for shape %s and seed %d" % [
					test_map.castle_shape, test_case["seed"]])
			return false
		if not _fortification_geometry_is_valid(test_map):
			push_error("Fortification geometry failed for seed %d" % test_case["seed"])
			return false
		if int(test_case["width"]) == 192:
			test_map.prepare_navigation()
			if not _navigation_data_is_prepared(test_map):
				push_error("Largest supported map did not prepare navigation data")
				return false
	return true


func _fortification_geometry_is_valid(world_map: WorldMap) -> bool:
	var vertices := world_map.castle_wall_vertices()
	if world_map.fortification_level != FortificationSystem.WOOD_LEVEL \
			or world_map.wall_segments.is_empty() \
			or world_map.fortification_gatehouses.size() != 1:
		return false
	for vertex in vertices:
		var found_round_tower := false
		for tower: Dictionary in world_map.towers:
			if tower.get("cell", Vector2i(-1, -1)) == vertex \
					and str(tower.get("kind", "")) == "round_wood":
				found_round_tower = true
				break
		if not found_round_tower:
			return false
	var support_towers := 0
	for tower: Dictionary in world_map.towers:
		if str(tower.get("kind", "")) == "gate_support_round":
			support_towers += 1
			if int(tower.get("level", 0)) != FortificationSystem.WOOD_LEVEL:
				return false
	if support_towers != 4:
		return false
	for segment: Dictionary in world_map.wall_segments:
		var start: Vector2 = segment["start"]
		var finish: Vector2 = segment["finish"]
		var edge_length := start.distance_to(finish)
		if edge_length < 1.0 or int(segment.get("level", 0)) != 1 \
				or float(segment.get("armor", -1.0)) != FortificationSystem.WOOD_ARMOR:
			return false
		if str(segment.get("kind", "")) != "perimeter":
			continue
		var edge_index := int(segment["edge_index"])
		var edge_start := world_map.to_world(vertices[edge_index])
		var edge_finish := world_map.to_world(
				vertices[(edge_index + 1) % vertices.size()])
		var edge := edge_finish - edge_start
		var offset_a := start - edge_start
		var offset_b := finish - edge_start
		if absf(offset_a.cross(edge.normalized())) > 0.01 \
				or absf(offset_b.cross(edge.normalized())) > 0.01:
			return false
	for tower in world_map.towers:
		if str(tower.get("kind", "")) != "square_wood":
			continue
		var position: Vector2 = tower["world_position"]
		var wall_ends_at_tower := false
		for segment: Dictionary in world_map.wall_segments:
			if int(segment["edge_index"]) == int(tower["edge_index"]) \
					and (position.distance_to(segment["start"]) <= 0.01 \
							or position.distance_to(segment["finish"]) <= 0.01):
				wall_ends_at_tower = true
				break
		if not wall_ends_at_tower:
			return false
	return true


func _fortification_layers_are_ordered(renderer: FortificationRenderer) -> bool:
	var walls := renderer.get_node("Walls") as Node2D
	var gates := renderer.get_node("Gates") as Node2D
	var towers := renderer.get_node("Towers") as Node2D
	var tower_texture: Texture2D = towers.get("round_wood_tower_texture")
	var gate_textures: Dictionary = gates.get("wood_gate_textures")
	return renderer.z_index == -8 and walls.z_index == 0 \
			and gates.z_index == 1 and towers.z_index == 2 \
			and tower_texture != null and gate_textures.size() == 2


func _water_generation_is_compact(world_map: WorldMap) -> bool:
	if world_map.lakes.is_empty() or world_map.lakes.size() > 3 \
			or world_map.rivers.is_empty() or world_map.rivers.size() > 2:
		return false

	var lake_cell_count := 0
	for lake: Array in world_map.lakes:
		if lake.is_empty() or not _water_cells_are_connected(lake):
			return false
		lake_cell_count += lake.size()
	var map_area := world_map.columns * world_map.rows
	if float(lake_cell_count) > float(map_area) * 0.15:
		return false

	var total_water_cells := 0
	for y in world_map.rows:
		for x in world_map.columns:
			if WorldMap.is_water_tile(world_map.get_tile(x, y)):
				total_water_cells += 1
	if float(total_water_cells) > float(map_area) * 0.18:
		return false

	var river_script: GDScript = load("res://scripts/worldgen/river_generator.gd")
	var river_generator = river_script.new()
	var river_exclusion: Dictionary = river_generator._river_exclusion(world_map)
	var road_script: GDScript = load("res://scripts/worldgen/road_generator.gd")
	var road_generator = road_script.new()
	for river_index in world_map.rivers.size():
		var river: Array = world_map.rivers[river_index]
		if river.size() < 8:
			return false
		var start: Vector2i = river[0]
		var finish: Vector2i = river[river.size() - 1]
		var start_edge := _map_edge(start, world_map)
		var finish_edge := _map_edge(finish, world_map)
		if start_edge < 0 or finish_edge < 0 \
				or (absi(start_edge - finish_edge) != 1 \
						and absi(start_edge - finish_edge) != 3):
			return false
		var visited: Dictionary = {start: true}
		for index in range(1, river.size()):
			var previous: Vector2i = river[index - 1]
			var current: Vector2i = river[index]
			if absi(previous.x - current.x) + absi(previous.y - current.y) != 1:
				return false
			if visited.has(current) or river_exclusion.has(current):
				return false
			visited[current] = true
		if river_index < world_map.river_depths.size() \
				and world_map.river_depths[river_index] == RiverGenerator.Depth.DEEP:
			if not road_generator.river_has_required_bridges(world_map, river) \
					or not _river_bridge_connects_to_gate_road(world_map, river):
				return false
	for y in world_map.rows:
		for x in world_map.columns:
			var tile := world_map.get_tile(x, y)
			if tile in [WorldMap.Tile.DEEP_WATER, WorldMap.Tile.SHALLOW_WATER] \
					and river_exclusion.has(Vector2i(x, y)):
				return false
	return true


func _river_bridge_connects_to_gate_road(world_map: WorldMap,
		river: Array) -> bool:
	var queue: Array[Vector2i] = []
	var visited: Dictionary = {}
	for cell: Vector2i in river:
		if world_map.get_tile(cell.x, cell.y) != WorldMap.Tile.BRIDGE:
			continue
		queue.append(cell)
		visited[cell] = true
	while not queue.is_empty():
		var current: Vector2i = queue.pop_front()
		if world_map.gate_cells.has(current):
			return true
		for offset in [Vector2i.UP, Vector2i.RIGHT,
				Vector2i.DOWN, Vector2i.LEFT]:
			var neighbor: Vector2i = current + offset
			if visited.has(neighbor) or neighbor.x < 0 or neighbor.y < 0 \
					or neighbor.x >= world_map.columns \
					or neighbor.y >= world_map.rows:
				continue
			var tile := world_map.get_tile(neighbor.x, neighbor.y)
			if tile not in [WorldMap.Tile.ROAD, WorldMap.Tile.BRIDGE,
					WorldMap.Tile.GATE]:
				continue
			visited[neighbor] = true
			queue.append(neighbor)
	return false


func _map_edge(cell: Vector2i, world_map: WorldMap) -> int:
	if cell.y == 0:
		return 0
	if cell.x == world_map.columns - 1:
		return 1
	if cell.y == world_map.rows - 1:
		return 2
	if cell.x == 0:
		return 3
	return -1


func _water_cells_are_connected(cells: Array) -> bool:
	var cell_set: Dictionary = {}
	for cell: Vector2i in cells:
		cell_set[cell] = true
	var pending: Array[Vector2i] = [cells[0]]
	var visited: Dictionary = {cells[0]: true}
	while not pending.is_empty():
		var cell: Vector2i = pending.pop_back()
		for offset in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var neighbor: Vector2i = cell + offset
			if cell_set.has(neighbor) and not visited.has(neighbor):
				visited[neighbor] = true
				pending.append(neighbor)
	return visited.size() == cell_set.size()


func _castle_midpoint_towers_are_present(world_map: WorldMap) -> bool:
	var midpoint_cells := CastleGenerator.new()._midpoint_wall_tower_cells(world_map)
	var vertices := world_map.castle_wall_vertices()
	if world_map.towers.size() != vertices.size() + midpoint_cells.size() + 4:
		return false
	if world_map.castle_shape in ["square", "rectangle"] and midpoint_cells.is_empty():
		return false
	var wall_cells := world_map.castle_wall_cells()
	for cell in midpoint_cells:
		if not wall_cells.has(cell) \
				or world_map.get_tile(cell.x, cell.y) != WorldMap.Tile.WALL:
			return false
		var found_tower := false
		for tower in world_map.towers:
			if tower.get("cell", Vector2i(-1, -1)) == cell \
					and str(tower.get("size", "")) == "large":
				found_tower = true
				break
		if not found_tower:
			return false
	return true


func _navigation_data_is_prepared(world_map: WorldMap) -> bool:
	var size := world_map.navigation_size()
	return world_map._navigation_status.size() == size.x * size.y \
			and world_map._path_grids.size() == 4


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
	return house_count >= 32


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


func _castle_clearance_has_no_nature_or_water(world_map: WorldMap) -> bool:
	var clearance := world_map.castle_wall_buffer_cells()
	for cell: Vector2i in clearance:
		if cell.x < 0 or cell.y < 0 or cell.x >= world_map.columns \
				or cell.y >= world_map.rows:
			continue
		if WorldMap.is_water_tile(world_map.get_tile(cell.x, cell.y)) \
				or world_map.get_tile(cell.x, cell.y) == WorldMap.Tile.FOREST:
			return false
	for prop in world_map.props:
		var kind := str(prop.get("kind", ""))
		if kind.begins_with("tree/") or kind in ["bush", "rock"]:
			if clearance.has(prop.get("cell", Vector2i(-1, -1))):
				return false
	return true


func _castle_buildings_respect_wall_clearance(world_map: WorldMap) -> bool:
	var walls: Array[Vector2i] = []
	for y in world_map.rows:
		for x in world_map.columns:
			if world_map.get_tile(x, y) == WorldMap.Tile.WALL:
				walls.append(Vector2i(x, y))
	var gatehouse_towers: Array[Vector2i] = []
	if world_map.gate_cells.size() == 2 and world_map.inner_gate_cells.size() == 2:
		gatehouse_towers = [
			world_map.gate_cells[0] + Vector2i.LEFT,
			world_map.gate_cells[1] + Vector2i.RIGHT,
			world_map.inner_gate_cells[0] + Vector2i.LEFT,
			world_map.inner_gate_cells[1] + Vector2i.RIGHT,
		]
	for building in world_map.buildings:
		var building_cell: Vector2i = building["cell"]
		for dy in int(building.get("h", 1)):
			for dx in int(building.get("w", 1)):
				var cell := building_cell + Vector2i(dx, dy)
				if _within_square_clearance(cell, walls, CASTLE_WALL_BUILDING_CLEARANCE) \
						or _within_square_clearance(cell, gatehouse_towers,
								GATE_TOWER_BUILDING_CLEARANCE):
					return false
		var door_cell: Vector2i = building["door_cell"]
		if _within_square_clearance(door_cell, walls, CASTLE_WALL_BUILDING_CLEARANCE) \
				or _within_square_clearance(door_cell, gatehouse_towers,
						GATE_TOWER_BUILDING_CLEARANCE):
			return false
	return true


func _within_square_clearance(cell: Vector2i, centers: Array[Vector2i],
		radius: int) -> bool:
	for center in centers:
		if absi(cell.x - center.x) <= radius and absi(cell.y - center.y) <= radius:
			return true
	return false


func _city_sites_respect_castle_clearance(world_map: WorldMap) -> bool:
	var city_generator_script: Script = load("res://scripts/worldgen/city_generator.gd")
	var city_generator: RefCounted = city_generator_script.new()
	for cell: Vector2i in world_map.castle_wall_buffer_cells():
		if cell.x < 1 or cell.y < 1 or cell.x >= world_map.columns - 1 \
				or cell.y >= world_map.rows - 1 or world_map.castle_contains_cell(cell):
			continue
		return not city_generator._site_clear(world_map, cell, 0, "village")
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


func _castle_wall_ring_is_valid(world_map: WorldMap) -> bool:
	var wall_cells := world_map.castle_wall_cells()
	if wall_cells.is_empty():
		return false
	var wall_lookup: Dictionary = {}
	for cell in wall_cells:
		wall_lookup[cell] = true
	for cell in wall_cells:
		var neighbors := 0
		for offset in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			if wall_lookup.has(cell + offset):
				neighbors += 1
		if neighbors < 2:
			return false
	var remaining: Dictionary = wall_lookup.duplicate()
	var queue: Array[Vector2i] = [wall_cells[0]]
	remaining.erase(wall_cells[0])
	while not queue.is_empty():
		var current: Vector2i = queue.pop_front()
		for offset in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var neighbor: Vector2i = current + offset
			if remaining.has(neighbor):
				remaining.erase(neighbor)
				queue.append(neighbor)
	if not remaining.is_empty():
		return false
	return true


func _expanded_wall_frames_render_at_cell_scale(renderer: MapRenderer) -> bool:
	for mask in range(16):
		var frame: Rect2 = renderer.frames.get("wall_exp_stone/%d" % mask, Rect2())
		if frame.size != Vector2(48, 48):
			return false
	var source := Image.create_empty(48, 48, false, Image.FORMAT_RGBA8)
	source.fill(Color.RED)
	var target := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	target.fill(Color.TRANSPARENT)
	var test_key := "__test/wall_cell_fit"
	renderer.frames[test_key] = Rect2(0, 0, 48, 48)
	renderer._blit_scaled_key(target, source, test_key, Vector2i(16, 16),
			MapRenderer.WALL_RENDER_SCALE)
	renderer.frames.erase(test_key)
	return target.get_pixel(11, 24).a < 0.1 \
			and target.get_pixel(12, 24).r > 0.9 \
			and target.get_pixel(35, 24).r > 0.9 \
			and target.get_pixel(36, 24).a < 0.1 \
			and target.get_pixel(24, 11).a < 0.1 \
			and target.get_pixel(24, 12).r > 0.9 \
			and target.get_pixel(24, 35).r > 0.9 \
			and target.get_pixel(24, 36).a < 0.1


func _water_overlay_is_batched(renderer: MapRenderer) -> bool:
	var overlay := renderer.get_node("WaterOverlay") as Sprite2D
	if renderer.water_cells.is_empty():
		return not overlay.visible
	if not overlay.visible or overlay.texture == null \
			or renderer.water_overlay_image == null:
		return false
	if renderer.water_overlay_image.get_width() != renderer.map_width * MapRenderer.CELL \
			or renderer.water_overlay_image.get_height() != renderer.map_height * MapRenderer.CELL:
		return false
	var atlas := renderer.terrain_atlas_image
	var initial_frame := renderer.water_frame
	for animation_step in 2:
		for cell in renderer.water_cells.slice(0, mini(renderer.water_cells.size(), 3)):
			var index := renderer._blob_index(cell, &"water")
			var key := "auto/water_on_grass/%d/f%d" % [index, renderer.water_frame]
			if not renderer.frames.has(key):
				return false
			var frame: Rect2 = renderer.frames[key]
			var source := atlas.get_region(Rect2i(int(frame.position.x),
					int(frame.position.y), int(frame.size.x), int(frame.size.y)))
			var destination := Vector2i(
					cell.x * MapRenderer.CELL, cell.y * MapRenderer.CELL)
			for y in source.get_height():
				for x in source.get_width():
					if not renderer.water_overlay_image.get_pixel(
							destination.x + x, destination.y + y).is_equal_approx(
							source.get_pixel(x, y)):
						return false
		if animation_step == 0:
			renderer._process(0.28)
	return renderer.water_frame == (initial_frame + 1) % 4


func _rendered_map_has_no_transparent_pixels(renderer: MapRenderer) -> bool:
	var texture := (renderer.map_sprite.texture as Texture2D).get_image()
	for y in texture.get_height():
		for x in texture.get_width():
			if texture.get_pixel(x, y).a < 0.99:
				push_error("Transparent terrain pixel at (%d, %d)" % [x, y])
				return false
	return true


func _tile_grid_is_complete(world_map: WorldMap) -> bool:
	if world_map.tiles.size() != world_map.rows:
		return false
	for y in world_map.rows:
		var row: Array = world_map.tiles[y]
		if row.size() != world_map.columns:
			return false
		for tile in row:
			if int(tile) < WorldMap.Tile.GRASS or int(tile) > WorldMap.Tile.FIELD:
				return false
	return true
