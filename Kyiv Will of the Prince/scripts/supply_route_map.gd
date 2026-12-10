class_name SupplyRouteMapView
extends Control

signal city_selected(route_id: String)

const PixelThemeScript = preload("res://scripts/pixel_art_theme.gd")
const CASTLE_POSITION := Vector2(0.5, 0.5)
const TILE_SIZE := 16.0
const ROUTE_TILE_SIZE := 16.0
const BIOMES := ["sea", "grass", "forest", "hills", "mountain", "desert", "snow"]

var route_manager
var map_rect := Rect2()
var world_seed := 0
var terrain_grid: Array = []
var world_columns := 0
var world_rows := 0
var castle_texture: Texture2D
var terrain_textures: Dictionary = {}
var coast_textures: Dictionary = {}
var fog_full_textures: Array[Texture2D] = []
var fog_edge_textures: Dictionary = {}


func setup(_game_node, manager) -> void:
	route_manager = manager
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	castle_texture = PixelThemeScript.frame_texture(&"icons", "icon/castle")
	for biome in BIOMES:
		var textures: Array[Texture2D] = []
		for variant in range(4):
			textures.append(PixelThemeScript.frame_texture(&"pause_trade",
					"map/%s/%d" % [biome, variant]))
		terrain_textures[biome] = textures
	for variant in range(4):
		fog_full_textures.append(PixelThemeScript.frame_texture(&"pause_trade",
				"fog/full/%d" % variant))
	_load_masked_frames()
	queue_redraw()


func set_world(world_data: Dictionary) -> void:
	world_seed = int(world_data.get("seed", 0))
	terrain_grid = world_data.get("terrain", [])
	world_rows = terrain_grid.size()
	world_columns = 0
	if world_rows > 0:
		world_columns = terrain_grid[0].size()
	queue_redraw()


func _load_masked_frames() -> void:
	var metadata_path := "res://Textures/UI/HUD/Atlases/HUD_and_Windows__Atlases__pixel_kit_v3__pause_trade__pause_trade.json"
	var file := FileAccess.open(metadata_path, FileAccess.READ)
	if file == null:
		push_error("Could not open map atlas metadata: " + metadata_path)
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Invalid map atlas metadata: " + metadata_path)
		return
	var frames: Dictionary = parsed.get("frames", {})
	for key in frames:
		var frame: Variant = frames[key]
		if typeof(frame) != TYPE_DICTIONARY:
			continue
		var frame_name := str(key)
		var mask := int(frame.get("mask", -1))
		if mask < 0:
			continue
		if frame_name.begins_with("fog/edge/"):
			fog_edge_textures[mask] = PixelThemeScript.frame_texture(
					&"pause_trade", frame_name)
		elif frame_name.begins_with("coast/"):
			var biome := frame_name.trim_prefix("coast/").get_slice("/", 0)
			var biome_frames: Dictionary = coast_textures.get(biome, {})
			biome_frames[mask] = PixelThemeScript.frame_texture(
					&"pause_trade", frame_name)
			coast_textures[biome] = biome_frames


func _draw() -> void:
	if route_manager == null or terrain_grid.is_empty() \
			or world_columns <= 0 or world_rows <= 0:
		return
	map_rect = Rect2(Vector2(8.0, 8.0), size - Vector2(16.0, 16.0))
	if map_rect.size.x <= 0.0 or map_rect.size.y <= 0.0:
		return
	var columns := ceili(map_rect.size.x / TILE_SIZE)
	var rows := ceili(map_rect.size.y / TILE_SIZE)
	var terrain_rows: Array = []
	var fog_cells: Array = []
	for y in range(rows):
		var terrain_row: Array[String] = []
		var fog_row := PackedByteArray()
		for x in range(columns):
			var world_cell := _world_cell_for_grid(x, y, columns, rows)
			terrain_row.append(str(terrain_grid[world_cell.y][world_cell.x]))
			var point := Vector2((float(x) + 0.5) / float(columns),
					(float(y) + 0.5) / float(rows))
			fog_row.append(0 if _is_revealed(point) else 1)
		terrain_rows.append(terrain_row)
		fog_cells.append(fog_row)

	var fog_frame := int(Time.get_ticks_msec() / 360) % fog_full_textures.size()
	for y in range(rows):
		for x in range(columns):
			var destination := Rect2(map_rect.position + Vector2(x, y) * TILE_SIZE,
					Vector2.ONE * TILE_SIZE)
			var biome: String = terrain_rows[y][x]
			var terrain_frames: Array = terrain_textures.get(
					biome, terrain_textures["sea"])
			if not terrain_frames.is_empty():
				var texture_index := posmod(
						x * 31 + y * 17 + world_seed, terrain_frames.size())
				_draw_texture(terrain_frames[texture_index], destination)
			if biome != "sea":
				_draw_coast(terrain_rows, x, y, destination)
			if int(fog_cells[y][x]) == 1:
				var mask := _fog_mask(fog_cells, x, y, columns, rows)
				var fog_texture: Texture2D = fog_full_textures[fog_frame]
				if mask != 255 and fog_edge_textures.has(mask):
					fog_texture = fog_edge_textures[mask]
				_draw_texture(fog_texture, destination)

	var route_frame := int(Time.get_ticks_msec() / 420) % 2
	for route in route_manager.routes:
		var city := _point(route["position"])
		if bool(route["revealed"]):
			_draw_trade_route(route, route_frame)
			_draw_castle(city, 30.0)
		else:
			_draw_question_marker(city)
	_draw_castle(_point(CASTLE_POSITION), 38.0)


func _world_cell_for_grid(x: int, y: int, columns: int, rows: int) -> Vector2i:
	return Vector2i(
			clampi(floori((float(x) + 0.5) / float(columns) * world_columns),
					0, world_columns - 1),
			clampi(floori((float(y) + 0.5) / float(rows) * world_rows),
					0, world_rows - 1))


func _draw_coast(terrain_rows: Array, x: int, y: int,
		destination: Rect2) -> void:
	var mask := _water_neighbor_mask(terrain_rows, x, y)
	if mask == 0:
		return
	var biome: String = terrain_rows[y][x]
	var coast_biome := "grass"
	if biome == "desert" or biome == "snow":
		coast_biome = biome
	var frames: Dictionary = coast_textures.get(coast_biome, {})
	if frames.has(mask):
		_draw_texture(frames[mask], destination)


func _water_neighbor_mask(terrain_rows: Array, x: int, y: int) -> int:
	var mask := 0
	var offsets: Array[Vector2i] = [
		Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1),
		Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1)
	]
	for index in range(offsets.size()):
		var neighbor := Vector2i(x, y) + offsets[index]
		if _is_sea_cell(terrain_rows, neighbor.x, neighbor.y):
			mask |= 1 << index
	return mask


func _is_sea_cell(terrain_rows: Array, x: int, y: int) -> bool:
	if x < 0 or y < 0 or y >= terrain_rows.size():
		return true
	var row: Array = terrain_rows[y]
	if x >= row.size():
		return true
	return str(row[x]) == "sea"


func _is_revealed(point: Vector2) -> bool:
	if _inside_ellipse(point, CASTLE_POSITION, Vector2(0.13, 0.16)):
		return true
	for route in route_manager.routes:
		if not bool(route["revealed"]):
			continue
		var destination: Vector2 = route["position"]
		var points := points_for_route(route, CASTLE_POSITION, destination)
		for index in range(points.size() - 1):
			if _is_near_route(point, points[index], points[index + 1], 22.0):
				return true
		if _inside_ellipse(point, destination, Vector2(0.09, 0.11)):
			return true
	return false


func _inside_ellipse(point: Vector2, center: Vector2, radius: Vector2) -> bool:
	return ((point - center) / radius).length_squared() <= 1.0


func _is_near_route(point: Vector2, start: Vector2, finish: Vector2,
		radius_pixels: float) -> bool:
	var segment := finish - start
	var segment_length_squared := segment.length_squared()
	var progress := 0.0
	if segment_length_squared > 0.0:
		progress = clampf((point - start).dot(segment) / segment_length_squared, 0.0, 1.0)
	var nearest := start + segment * progress
	var pixel_offset := (point - nearest) * map_rect.size
	return pixel_offset.length_squared() <= radius_pixels * radius_pixels


func _fog_mask(fog_cells: Array, x: int, y: int,
		columns: int, rows: int) -> int:
	var mask := 0
	if _is_fog_cell(fog_cells, x, y - 1, columns, rows):
		mask |= 1
	if _is_fog_cell(fog_cells, x + 1, y - 1, columns, rows):
		mask |= 2
	if _is_fog_cell(fog_cells, x + 1, y, columns, rows):
		mask |= 4
	if _is_fog_cell(fog_cells, x + 1, y + 1, columns, rows):
		mask |= 8
	if _is_fog_cell(fog_cells, x, y + 1, columns, rows):
		mask |= 16
	if _is_fog_cell(fog_cells, x - 1, y + 1, columns, rows):
		mask |= 32
	if _is_fog_cell(fog_cells, x - 1, y, columns, rows):
		mask |= 64
	if _is_fog_cell(fog_cells, x - 1, y - 1, columns, rows):
		mask |= 128
	return mask


func _is_fog_cell(fog_cells: Array, x: int, y: int,
		columns: int, rows: int) -> bool:
	if x < 0 or y < 0 or x >= columns or y >= rows:
		return false
	return int(fog_cells[y][x]) == 1


static func route_points(start: Vector2, finish: Vector2) -> Array[Vector2]:
	var delta := finish - start
	var corner := Vector2(finish.x, start.y) \
			if absf(delta.x) >= absf(delta.y) else Vector2(start.x, finish.y)
	return [start, corner, finish]


static func points_for_route(route: Dictionary, start: Vector2,
		finish: Vector2) -> Array[Vector2]:
	var saved_points: Variant = route.get("path", [])
	if typeof(saved_points) == TYPE_ARRAY:
		var points: Array[Vector2] = []
		for point in saved_points:
			if typeof(point) == TYPE_VECTOR2:
				points.append(point)
		if points.size() >= 2:
			return points
	return route_points(start, finish)


static func sample_route(points: Array[Vector2], progress: float) -> Vector2:
	if points.is_empty():
		return Vector2.ZERO
	var total_length := 0.0
	for index in range(points.size() - 1):
		total_length += points[index].distance_to(points[index + 1])
	if total_length <= 0.0:
		return points[0]
	var remaining := clampf(progress, 0.0, 1.0) * total_length
	for index in range(points.size() - 1):
		var start := points[index]
		var finish := points[index + 1]
		var segment_length := start.distance_to(finish)
		if segment_length <= 0.0:
			continue
		if remaining <= segment_length:
			return start.lerp(finish, remaining / segment_length)
		remaining -= segment_length
	return points[points.size() - 1]


func _draw_trade_route(route: Dictionary, frame_index: int) -> void:
	var normalized_points := points_for_route(
			route, CASTLE_POSITION, route["position"])
	var points: Array[Vector2] = []
	for point in normalized_points:
		points.append(_point(point))
	var cells: Array[Vector2i] = []
	for index in range(points.size() - 1):
		var segment_start := _grid_cell(points[index])
		var segment_finish := _grid_cell(points[index + 1])
		if cells.is_empty():
			cells.append(segment_start)
		_append_grid_segment(cells, segment_start, segment_finish)
	for index in range(cells.size()):
		var direction := "h"
		if index > 0:
			direction = "h" if cells[index].y == cells[index - 1].y else "v"
		elif cells.size() > 1:
			direction = "h" if cells[index].y == cells[index + 1].y else "v"
		if index > 0 and index < cells.size() - 1:
			var before := cells[index - 1] - cells[index]
			var after := cells[index + 1] - cells[index]
			if (before.x == 0) != (after.x == 0):
				_draw_route_corner(cells[index], before, after, frame_index)
				continue
		_draw_route_tile(cells[index], direction, frame_index)


func _grid_cell(point: Vector2) -> Vector2i:
	var local := point - map_rect.position
	var columns := ceili(map_rect.size.x / ROUTE_TILE_SIZE)
	var rows := ceili(map_rect.size.y / ROUTE_TILE_SIZE)
	return Vector2i(
			clampi(roundi(local.x / ROUTE_TILE_SIZE - 0.5), 0, columns - 1),
			clampi(roundi(local.y / ROUTE_TILE_SIZE - 0.5), 0, rows - 1))


func _append_grid_segment(cells: Array[Vector2i],
		start: Vector2i, finish: Vector2i) -> void:
	var delta := finish - start
	var steps := absi(delta.x) + absi(delta.y)
	if steps == 0:
		return
	var step := Vector2i(
			1 if delta.x > 0 else -1 if delta.x < 0 else 0,
			1 if delta.y > 0 else -1 if delta.y < 0 else 0)
	for index in range(1, steps + 1):
		cells.append(start + step * index)


func _draw_route_tile(cell: Vector2i, direction: String,
		frame_index: int) -> void:
	var texture := PixelThemeScript.frame_texture(&"pause_trade",
			"route/%s/%d" % [direction, frame_index])
	if texture == null:
		return
	var destination := Rect2(map_rect.position + Vector2(cell) * ROUTE_TILE_SIZE,
			Vector2.ONE * ROUTE_TILE_SIZE)
	draw_texture_rect(texture, destination, false)


func _draw_route_corner(cell: Vector2i, before: Vector2i,
		after: Vector2i, frame_index: int) -> void:
	for side: Vector2i in [before, after]:
		var direction := "h" if side.x != 0 else "v"
		var texture := PixelThemeScript.frame_texture(&"pause_trade",
				"route/%s/%d" % [direction, frame_index])
		if texture == null:
			continue
		var cell_rect := Rect2(map_rect.position + Vector2(cell) * ROUTE_TILE_SIZE,
				Vector2.ONE * ROUTE_TILE_SIZE)
		var source := Rect2()
		var destination := Rect2()
		if side.x < 0:
			source = Rect2(0.0, 0.0, ROUTE_TILE_SIZE * 0.5, ROUTE_TILE_SIZE)
			destination = Rect2(cell_rect.position,
					Vector2(ROUTE_TILE_SIZE * 0.5, ROUTE_TILE_SIZE))
		elif side.x > 0:
			source = Rect2(ROUTE_TILE_SIZE * 0.5, 0.0,
					ROUTE_TILE_SIZE * 0.5, ROUTE_TILE_SIZE)
			destination = Rect2(cell_rect.position + Vector2(ROUTE_TILE_SIZE * 0.5, 0.0),
					Vector2(ROUTE_TILE_SIZE * 0.5, ROUTE_TILE_SIZE))
		elif side.y < 0:
			source = Rect2(0.0, 0.0, ROUTE_TILE_SIZE, ROUTE_TILE_SIZE * 0.5)
			destination = Rect2(cell_rect.position,
					Vector2(ROUTE_TILE_SIZE, ROUTE_TILE_SIZE * 0.5))
		else:
			source = Rect2(0.0, ROUTE_TILE_SIZE * 0.5, ROUTE_TILE_SIZE,
					ROUTE_TILE_SIZE * 0.5)
			destination = Rect2(
					cell_rect.position + Vector2(0.0, ROUTE_TILE_SIZE * 0.5),
					Vector2(ROUTE_TILE_SIZE, ROUTE_TILE_SIZE * 0.5))
		draw_texture_rect_region(texture, destination, source)


func _draw_question_marker(center: Vector2) -> void:
	draw_circle(center, 9.0, Color(0.08, 0.10, 0.16, 0.94))
	draw_arc(center, 9.0, 0.0, TAU, 24, Color(0.35, 0.38, 0.48), 1.5)
	draw_string(ThemeDB.fallback_font, center + Vector2(-3.5, 4.5),
			"?", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, Color(0.76, 0.79, 0.87))


func _draw_castle(center: Vector2, marker_size: float) -> void:
	if castle_texture == null:
		return
	var rect := Rect2(center - Vector2.ONE * marker_size * 0.5,
			Vector2.ONE * marker_size)
	draw_texture_rect(castle_texture, rect, false)


func _draw_texture(texture: Texture2D, destination: Rect2) -> void:
	if texture != null:
		draw_texture_rect(texture, destination, false)


func _point(normalized: Vector2) -> Vector2:
	return map_rect.position + normalized * map_rect.size


func _gui_input(event: InputEvent) -> void:
	if event is not InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT \
			or not event.pressed or route_manager == null:
		return
	for route in route_manager.routes:
		var city := _point(route["position"])
		if event.position.distance_to(city) <= 16.0:
			city_selected.emit(str(route["id"]))
			accept_event()
			return
