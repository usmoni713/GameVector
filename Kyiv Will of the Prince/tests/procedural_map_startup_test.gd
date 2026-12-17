extends Node

const MainScene = preload("res://scenes/main.tscn")
const FortificationSystem = preload("res://scripts/worldgen/fortification_system.gd")
const CASTLE_WALL_BUILDING_CLEARANCE := 3
const GATE_TOWER_BUILDING_CLEARANCE := 3
const HOUSE_TEXTURE_SIZE := Vector2(128.0, 112.0)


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
	if not _procedural_houses_are_native(renderer):
		push_error("Procedural houses must use the native farmhouse sprite")
		get_tree().quit(1)
		return
	if not _political_points_use_compact_resource_stat(game):
		push_error("Political points must use a compact non-wrapping resource stat")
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
			"ground/woodfloor/0", "ground/flagstone/0"]:
		if not renderer.frames.has(frame_key):
			push_error("Map renderer did not load expected atlas frame: %s" % frame_key)
			get_tree().quit(1)
			return
	if not renderer.atlas_textures.has("terrain_details"):
		push_error("Map renderer did not load the v3 terrain detail atlas")
		get_tree().quit(1)
		return
	for object_key in ["fountain", "well", "bench_horizontal", "bench_vertical",
			"flowerbed_small", "flowerbed_long", "stall_red", "stall_blue"]:
		if not renderer.city_object_frames.has(object_key):
			push_error("Map renderer did not load expected city object: %s" % object_key)
			get_tree().quit(1)
			return
	if not renderer.atlas_textures.has("city_objects"):
		push_error("Map renderer did not load the new city objects atlas")
		get_tree().quit(1)
		return
	if renderer.path_tile_images.size() != 96 \
			or renderer.path_tile_variants.get("dirt", []).size() != 3 \
			or renderer.path_tile_variants.get("cobble", []).size() != 3:
		push_error("Map renderer did not load the complete road autotile set")
		get_tree().quit(1)
		return
	if renderer.atlas_textures.has("props") \
			or renderer.atlas_textures.has("city_props"):
		push_error("Map renderer still loads the old object atlases")
		get_tree().quit(1)
		return
	for prop: Dictionary in world_map.props:
		var prop_cell: Vector2i = prop.get("cell", Vector2i.ZERO)
		var object_key: String = renderer._city_object_sprite_name(
				str(prop.get("kind", "")), int(prop.get("variant", 0)),
				prop_cell)
		if object_key.is_empty() or not renderer.city_object_frames.has(object_key):
			push_error("New city object atlas cannot render prop kind %s" % [
					str(prop.get("kind", ""))])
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
	var convoy_manager := game.get("convoy_manager") as SupplyConvoyManager
	if convoy_manager == null:
		push_error("Main scene did not create the supply convoy manager")
		get_tree().quit(1)
		return
	var existing_wagons: int = convoy_manager.get_wagons().size()
	director.wave_active = true
	game.current_phase = &"siege"
	director._process(60.0)
	if convoy_manager.get_wagons().size() != existing_wagons:
		push_error("Supply wagons must not spawn automatically during a siege")
		get_tree().quit(1)
		return
	var wagon_route: Dictionary = convoy_manager.get_wagon_route_points()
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
		if game.get("world_map") is WorldMap:
			return true
		await get_tree().process_frame
	return game.get("world_map") is WorldMap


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
	renderer._blit_cell(rendered_map, terrain_img, render_rng, target.x, target.y)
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
	if int(section_counts.get("residential", 0)) < 15 \
			or int(section_counts.get("residential", 0)) > 30 \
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
		if str(building.get("district", "")) != "castle":
			continue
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
			if footprint.intersects(other):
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
		if str(prop.get("kind", "")) in ["rock", "mud_pit", "obj/mud_pit"]:
			return false

	var terrain_img := renderer._atlas_image("terrain")
	var excluded_detail_images: Array[Image] = []
	for frame_key in renderer.frames:
		var key := str(frame_key)
		if not key.begins_with("decal/pebbles/") \
				and not key.begins_with("decal/mud/") \
				and not key.begins_with("decal/puddle/"):
			continue
		var excluded_image := Image.create_empty(
				16, 16, false, Image.FORMAT_RGBA8)
		excluded_image.fill(Color.TRANSPARENT)
		renderer._blit_key(excluded_image, terrain_img, key, Vector2i.ZERO)
		excluded_detail_images.append(excluded_image)
	for seed in 256:
		var decal_rng := RandomNumberGenerator.new()
		decal_rng.seed = seed
		var decal_image := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
		decal_image.fill(Color.TRANSPARENT)
		renderer._blit_decal(decal_image, terrain_img, decal_rng, Vector2i.ZERO)
		for excluded_image in excluded_detail_images:
			if decal_image.get_data() == excluded_image.get_data():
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
	renderer._blit_cell(rendered_map, terrain_img, render_rng, center.x, center.y)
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


func _political_points_use_compact_resource_stat(game: Node) -> bool:
	var hud := game.get_node("UI/GameHUD") as GameHUD
	var course_manager := game.get_node(
			"PoliticalCourseManager") as PoliticalCourseManager
	var resource_row := hud.opk_stat.get_parent()
	var previous_enabled := course_manager.enabled
	course_manager.enabled = true
	hud.update_course_display()
	var opk_value := hud.opk_value_label
	var compact_stat_is_ready := opk_value.get_parent().get_parent() == resource_row \
			and opk_value.text == course_manager.get_opk_text().replace(" ОПК", "") \
			and opk_value.tooltip_text.contains("ОПК") \
			and hud.opk_stat.visible \
			and opk_value.autowrap_mode == TextServer.AUTOWRAP_OFF
	course_manager.enabled = previous_enabled
	hud.update_course_display()
	return compact_stat_is_ready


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
	renderer._blit_cell(rendered_map, terrain_img, render_rng, target.x, target.y)
	var rendered_cell := rendered_map.get_region(Rect2i(target.x * 16, target.y * 16,
			16, 16))
	return rendered_cell.get_data() == expected.get_data()


func _castle_plaza_roads_render_as_trails(renderer: MapRenderer,
		world_map: WorldMap) -> bool:
	var target := Vector2i(-1, -1)
	for cell: Vector2i in world_map.castle_plaza_cells:
		if not world_map.castle_plaza_paved_cells.has(cell) \
				and world_map.get_tile(cell.x, cell.y) == WorldMap.Tile.ROAD:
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
	renderer._blit_cell(rendered_map, terrain_img, render_rng, target.x, target.y)
	renderer._blit_path_tiles(rendered_map, render_rng)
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
	var city_objects_img := renderer._atlas_image("city_objects")
	var frame: Rect2i = renderer.city_object_frames["fountain"]
	var fountain := city_objects_img.get_region(frame)
	var scaled_size := frame.size
	var source_center := fountain.get_pixel(
			int(scaled_size.x / 2.0), int(scaled_size.y / 2.0))
	if source_center.a <= 0.0:
		return false
	var props_layer := Image.create_empty(world_map.columns * 16,
			world_map.rows * 16, false, Image.FORMAT_RGBA8)
	props_layer.fill(Color.TRANSPARENT)
	renderer._blit_props(props_layer, city_objects_img)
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
		if bool(tower.get("gate_support", false)) \
				and str(tower.get("kind", "")).begins_with("square"):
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
		if str(tower.get("kind", "")) != "square_wood" \
				or bool(tower.get("gate_support", false)):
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
		print("Water diagnostic: lakes=%d rivers=%d" % [
				world_map.lakes.size(), world_map.rivers.size()])
		return false

	var lake_cell_count := 0
	for lake: Array in world_map.lakes:
		if lake.is_empty() or not _water_cells_are_connected(lake):
			print("Water diagnostic: disconnected or empty lake")
			return false
		lake_cell_count += lake.size()
	var map_area := world_map.columns * world_map.rows
	if float(lake_cell_count) > float(map_area) * 0.15:
		print("Water diagnostic: lakes exceed area limit")
		return false

	var total_water_cells := 0
	for y in world_map.rows:
		for x in world_map.columns:
			if WorldMap.is_water_tile(world_map.get_tile(x, y)):
				total_water_cells += 1
	if float(total_water_cells) > float(map_area) * 0.18:
		print("Water diagnostic: total water exceeds area limit")
		return false

	var river_script: GDScript = load("res://scripts/worldgen/river_generator.gd")
	var river_generator = river_script.new()
	var river_exclusion: Dictionary = river_generator._river_exclusion(world_map)
	var road_script: GDScript = load("res://scripts/worldgen/road_generator.gd")
	var road_generator = road_script.new()
	for river_index in world_map.rivers.size():
		var river: Array = world_map.rivers[river_index]
		if river.size() < 8:
			print("Water diagnostic: river too short (%d)" % river.size())
			return false
		var start: Vector2i = river[0]
		var finish: Vector2i = river[river.size() - 1]
		var start_edge := _map_edge(start, world_map)
		var finish_edge := _map_edge(finish, world_map)
		if start_edge < 0 or finish_edge < 0 \
				or (absi(start_edge - finish_edge) != 1 \
						and absi(start_edge - finish_edge) != 3):
			print("Water diagnostic: river edges %d -> %d" % [
					start_edge, finish_edge])
			return false
		var visited: Dictionary = {start: true}
		for index in range(1, river.size()):
			var previous: Vector2i = river[index - 1]
			var current: Vector2i = river[index]
			if absi(previous.x - current.x) + absi(previous.y - current.y) != 1:
				print("Water diagnostic: river has a non-cardinal step")
				return false
			if visited.has(current) or river_exclusion.has(current):
				print("Water diagnostic: river loops or intersects castle exclusion")
				return false
			visited[current] = true
		if river_index < world_map.river_depths.size() \
				and world_map.river_depths[river_index] == RiverGenerator.Depth.DEEP:
			if not road_generator.river_has_required_bridges(world_map, river) \
					or not _river_bridge_connects_to_gate_road(world_map, river):
				print("Water diagnostic: deep river is missing a connected bridge")
				return false
	for y in world_map.rows:
		for x in world_map.columns:
			var tile := world_map.get_tile(x, y)
			if tile in [WorldMap.Tile.DEEP_WATER, WorldMap.Tile.SHALLOW_WATER] \
					and river_exclusion.has(Vector2i(x, y)):
				print("Water diagnostic: water intersects castle exclusion at %s" % [
						str(Vector2i(x, y))])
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
	if world_map.towers.size() != vertices.size() + midpoint_cells.size() + 2:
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
	var gate_edge := FortificationSystem._nearest_edge(world_map,
			world_map.to_world(world_map.gate_cells[0]))
	for edge_index in vertices.size():
		var start := world_map.to_world(vertices[edge_index])
		var finish := world_map.to_world(vertices[(edge_index + 1) % vertices.size()])
		var qualifies := edge_index != gate_edge \
				and start.distance_to(finish) \
						>= CastleGenerator.MIN_WALL_LENGTH_FOR_SQUARE_TOWER
		var square_towers_on_edge := 0
		for tower: Dictionary in world_map.towers:
			if int(tower.get("edge_index", -1)) == edge_index \
					and str(tower.get("kind", "")).begins_with("square") \
					and not bool(tower.get("gate_support", false)):
				square_towers_on_edge += 1
				var midpoint := start.lerp(finish, 0.5)
				if not qualifies \
						or Vector2(tower.get("world_position", Vector2.ZERO)) \
								.distance_to(midpoint) > 0.01:
					return false
		if square_towers_on_edge != (1 if qualifies else 0):
			return false
	return true


func _navigation_data_is_prepared(world_map: WorldMap) -> bool:
	var size := world_map.navigation_size()
	return world_map._navigation_status.size() == size.x * size.y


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
	return house_count > 0 and house_count <= 30


func _procedural_houses_are_native(renderer: MapRenderer) -> bool:
	var generator := renderer.get_node_or_null("ProceduralHouses") as Node2D
	if generator == null:
		return false
	if not generator.y_sort_enabled:
		return false
	var farmhouse_region := Rect2(Vector2.ZERO, HOUSE_TEXTURE_SIZE)
	var house_count := 0
	var house_bounds: Array[Rect2] = []
	for child in generator.get_children():
		var sprite := child as Sprite2D
		if sprite == null:
			return false
		if sprite.name.begins_with("House_"):
			house_count += 1
			if sprite.texture == null or not sprite.region_enabled \
					or sprite.scale != Vector2.ONE \
					or sprite.region_rect != farmhouse_region \
					or sprite.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST \
					or sprite.texture.resource_path.get_file() != "house2_farmhouse.png":
				return false
			var house_texture_size := Vector2(sprite.texture.get_size())
			if not Rect2(Vector2.ZERO, house_texture_size).encloses(
					sprite.region_rect):
				return false
		else:
			return false
	if house_count <= 0 or house_count > 30:
		return false
	for building: Dictionary in renderer.world_map.buildings:
		if str(building.get("kind", "")) in ["house_a", "house_b"] \
				and not bool(building.get("procedural_house", false)):
			return false
		if not bool(building.get("procedural_house", false)):
			continue
		var bounds: Rect2 = building["visual_bounds"]
		if not bounds.size.is_equal_approx(HOUSE_TEXTURE_SIZE):
			return false
		for placed_bounds in house_bounds:
			if bounds.intersects(placed_bounds):
				return false
		house_bounds.append(bounds)
		var collision_bounds: Array = building.get("collision_bounds", [])
		if collision_bounds.is_empty():
			return false
		var nav_size := renderer.world_map.navigation_size()
		for collision_value: Variant in collision_bounds:
			if typeof(collision_value) != TYPE_RECT2:
				return false
			var collision_rect: Rect2 = collision_value
			if not bounds.encloses(collision_rect):
				return false
			var collision_cell := renderer.world_map.navigation_grid(
					collision_rect.get_center())
			var nav_index := collision_cell.y * nav_size.x + collision_cell.x
			if nav_index < 0 or nav_index >= renderer.world_map._navigation_status.size() \
					or renderer.world_map._navigation_status[nav_index] \
							!= WorldMap.NavigationStatus.STRUCTURE:
				return false
		var roof_point := bounds.position + Vector2(bounds.size.x * 0.5,
				bounds.size.y * 0.35)
		var roof_cell := renderer.world_map.navigation_grid(roof_point)
		var roof_index := roof_cell.y * nav_size.x + roof_cell.x
		if roof_index < 0 or roof_index >= renderer.world_map._navigation_status.size() \
				or renderer.world_map._navigation_status[roof_index] \
						!= WorldMap.NavigationStatus.FREE:
			return false
		var door_cell: Vector2i = building["door_cell"]
		if renderer.world_map.get_tile(door_cell.x, door_cell.y) != WorldMap.Tile.ROAD:
			return false
		var footprint: Rect2i = Rect2i(building["cell"],
				Vector2i(int(building["w"]), int(building["h"])))
		var occupied_bounds := Rect2(
				Vector2(footprint.position) * WorldMap.TILE_SIZE,
				Vector2(footprint.size) * WorldMap.TILE_SIZE)
		if not occupied_bounds.encloses(bounds):
			return false
		for y in range(footprint.position.y, footprint.end.y):
			for x in range(footprint.position.x, footprint.end.x):
				if renderer.world_map.get_tile(x, y) == WorldMap.Tile.BUILDING:
					return false
	if house_bounds.size() != house_count:
		return false
	return true


func _castle_plaza_has_required_props(world_map: WorldMap) -> bool:
	var center := world_map.castle_position
	var required: Array[Dictionary] = [
		{"kind": "street/fountain", "cell": center},
		{"kind": "street/bench", "cell": center + Vector2i(-5, 0)},
		{"kind": "street/bench", "cell": center + Vector2i(5, 0)},
		{"kind": "street/bench", "cell": center + Vector2i(0, -4)},
		{"kind": "street/bench", "cell": center + Vector2i(0, 4)},
		{"kind": "lamp_post", "cell": center + Vector2i(-3, -3)},
		{"kind": "lamp_post", "cell": center + Vector2i(3, -3)},
		{"kind": "lamp_post", "cell": center + Vector2i(-3, 3)},
		{"kind": "lamp_post", "cell": center + Vector2i(3, 3)},
		{"kind": "stall_red", "cell": center + Vector2i(-3, 1)},
		{"kind": "stall_blue", "cell": center + Vector2i(3, 1)},
		{"kind": "tree/small", "cell": center + Vector2i(-5, -4)},
		{"kind": "tree/small", "cell": center + Vector2i(5, -4)},
		{"kind": "tree/small", "cell": center + Vector2i(-5, 4)},
		{"kind": "tree/small", "cell": center + Vector2i(5, 4)},
	]
	for expected: Dictionary in required:
		var found := false
		for prop: Dictionary in world_map.props:
			if str(prop.get("kind", "")) == str(expected["kind"]) \
					and prop.get("cell", Vector2i(-1, -1)) == expected["cell"]:
				found = true
				break
		if not found:
			return false
	return true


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
	renderer._blit_cell(rendered_map, terrain_img, render_rng, target.x, target.y)
	renderer._blit_path_tiles(rendered_map, render_rng)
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
			print("Castle wall ring has a dangling cell at %s (%d cardinal neighbors)" % [
					str(cell), neighbors])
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
		print("Castle wall ring has %d disconnected cells" % remaining.size())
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
	var atlas: Image = renderer.terrain_atlas_image
	var initial_frame := renderer.water_frame
	for animation_step in 2:
		for cell in renderer.water_cells.slice(0, mini(renderer.water_cells.size(), 3)):
			var index := renderer._blob_index(cell, &"water")
			var key := "auto/water_on_grass/%d/f%d" % [index, renderer.water_frame]
			if not renderer.frames.has(key):
				return false
			var frame: Rect2 = renderer.frames[key]
			var source: Image = atlas.get_region(Rect2i(int(frame.position.x),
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
