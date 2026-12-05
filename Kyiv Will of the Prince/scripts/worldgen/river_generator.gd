class_name RiverGenerator
extends RefCounted
## Подсистема воды: компактные озёра с гладким берегом и 1–2 плавных русла.
## Вода создаётся здесь, а не напрямую из шума рельефа.

const LAKE_COUNT_MIN := 1
const LAKE_COUNT_MAX := 3
const LAKE_RADIUS_MIN := 4.0
const LAKE_RADIUS_MAX := 7.0
const LAKE_ASPECT_MIN := 0.72
const LAKE_ASPECT_MAX := 1.28
const LAKE_EDGE_NOISE := 0.14
const LAKE_MIN_SPACING := 4.0
const LAKE_MAX_COVERAGE := 0.14

enum Depth { SHALLOW, DEEP }

const RIVER_COUNT_MIN := 1
const RIVER_COUNT_MAX := 2
const RIVER_DEPTH := Depth.DEEP
const RIVER_WIDTH_TILES_MIN := 2
const RIVER_WIDTH_TILES_MAX := 3
const RIVER_MEANDER_MIN := 3.0
const RIVER_MEANDER_MAX := 7.0
const RIVER_CASTLE_CLEARANCE_CELLS := 8
const EDGE_MARGIN := 1
const MAX_RIVER_ATTEMPTS := 48
const MAX_RIVER_STEPS := 700
const MAX_WATER_COVERAGE := 0.18

const SIDE_EAST := 1
const SIDE_WEST := 3

const CARDINALS := [
	Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT,
]
const DIAGONALS := [
	Vector2i(1, -1), Vector2i(1, 1),
	Vector2i(-1, 1), Vector2i(-1, -1),
]


func generate(map: WorldMap, random: RandomNumberGenerator) -> void:
	map.rivers.clear()
	map.river_cells.clear()
	map.lakes.clear()
	map.river_depths.clear()
	_generate_lakes(map, random)
	_generate_rivers(map, random)
	_make_banks(map)
	for y in map.rows:
		for x in map.columns:
			if WorldMap.is_water_tile(map.get_tile(x, y)):
				map.river_cells.append(Vector2i(x, y))


func _generate_lakes(map: WorldMap, random: RandomNumberGenerator) -> void:
	var exclusion := map.castle_wall_buffer_cells()
	var requested_count := random.randi_range(LAKE_COUNT_MIN, LAKE_COUNT_MAX)
	var maximum_lake_cells := int(
			float(map.columns * map.rows) * LAKE_MAX_COVERAGE)
	var used_lake_cells := 0
	var lake_noise := FastNoiseLite.new()
	lake_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	lake_noise.frequency = 0.35

	for lake_index in requested_count:
		var placed := false
		for attempt in 100:
			var radius_x := random.randf_range(LAKE_RADIUS_MIN, LAKE_RADIUS_MAX)
			var radius_y := radius_x * random.randf_range(
					LAKE_ASPECT_MIN, LAKE_ASPECT_MAX)
			var center := Vector2i(
					random.randi_range(
							int(ceil(radius_x)) + EDGE_MARGIN,
							map.columns - int(ceil(radius_x)) - EDGE_MARGIN - 1),
					random.randi_range(
							int(ceil(radius_y)) + EDGE_MARGIN,
							map.rows - int(ceil(radius_y)) - EDGE_MARGIN - 1))
			lake_noise.seed = map.seed_value + lake_index * 7919
			var lake := _rasterize_lake(map, center, radius_x, radius_y, lake_noise)
			if lake.is_empty() or not _lake_site_is_clear(map, center,
					radius_x, radius_y, lake, exclusion):
				continue
			if used_lake_cells + lake.size() > maximum_lake_cells:
				continue
			for cell in lake:
				map.set_tile(cell.x, cell.y, WorldMap.Tile.WATER)
			map.lakes.append(lake)
			used_lake_cells += lake.size()
			placed = true
			break
		if not placed:
			map.validation_log.append("Водоём %d не удалось разместить вне замковой зоны" \
					% (lake_index + 1))


func _lake_site_is_clear(map: WorldMap, center: Vector2i,
		radius_x: float, radius_y: float, lake: Array[Vector2i],
		exclusion: Dictionary) -> bool:
	var spacing := maxf(radius_x, radius_y) + LAKE_MIN_SPACING
	for cell: Vector2i in lake:
		if not _in_bounds(map, cell) or exclusion.has(cell):
			return false
	for existing_lake: Array in map.lakes:
		for existing_cell: Vector2i in existing_lake:
			if center.distance_to(existing_cell) < spacing:
				return false
	return true


func _rasterize_lake(map: WorldMap, center: Vector2i, radius_x: float,
		radius_y: float, noise: FastNoiseLite) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var min_x := int(floor(float(center.x) - radius_x - 1.0))
	var max_x := int(ceil(float(center.x) + radius_x + 1.0))
	var min_y := int(floor(float(center.y) - radius_y - 1.0))
	var max_y := int(ceil(float(center.y) + radius_y + 1.0))
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			var normalized_x := (float(x - center.x) + 0.5) / radius_x
			var normalized_y := (float(y - center.y) + 0.5) / radius_y
			var distance := sqrt(normalized_x * normalized_x
					+ normalized_y * normalized_y)
			var angle := atan2(normalized_y, normalized_x)
			var boundary_noise := noise.get_noise_2d(
					cos(angle) * 2.0 + 17.0, sin(angle) * 2.0 + 17.0)
			if distance <= 1.0 + boundary_noise * LAKE_EDGE_NOISE:
				cells.append(Vector2i(x, y))
	return cells


func _generate_rivers(map: WorldMap, random: RandomNumberGenerator) -> void:
	var requested_count := random.randi_range(RIVER_COUNT_MIN, RIVER_COUNT_MAX)
	var exclusion := _river_exclusion(map)
	var max_water_cells := int(
			float(map.columns * map.rows) * MAX_WATER_COVERAGE)
	for river_index in requested_count:
		var remaining_water_cells := max_water_cells - _count_water_cells(map)
		if remaining_water_cells < map.columns / 2:
			break
		var path := _generate_river(map, random, exclusion,
				remaining_water_cells, max_water_cells)
		if path.size() < 8:
			continue
		map.rivers.append(path)
		map.river_depths.append(RIVER_DEPTH)
	if map.rivers.is_empty():
		map.validation_log.append("Не удалось провести реку между соседними краями карты")


func _generate_river(map: WorldMap, random: RandomNumberGenerator,
		exclusion: Dictionary, remaining_water_cells: int,
		max_water_cells: int) -> Array[Vector2i]:
	for attempt in MAX_RIVER_ATTEMPTS:
		var start_side := SIDE_EAST if random.randf() < 0.5 else SIDE_WEST
		var castle_bounds := map.castle_cell_bounds()
		var channel_margin := ceili(float(RIVER_WIDTH_TILES_MAX) * 0.5)
		var start_y_min := clampi(
				castle_bounds.end.y + RIVER_CASTLE_CLEARANCE_CELLS + channel_margin,
				EDGE_MARGIN, map.rows - EDGE_MARGIN - 1)
		var start := Vector2(
				map.columns - 1 if start_side == SIDE_EAST else 0,
				random.randi_range(start_y_min, map.rows - EDGE_MARGIN - 1))
		var gate_offset := random.randi_range(1, 6)
		var finish_x := map.castle_position.x - gate_offset \
				if start_side == SIDE_EAST \
				else map.castle_position.x + gate_offset
		var finish := Vector2(
				clampi(finish_x,
						EDGE_MARGIN, map.columns - EDGE_MARGIN - 1),
				map.rows - 1)
		var direction := (finish - start).normalized()
		var normal := Vector2(-direction.y, direction.x)
		var midpoint := (start + finish) * 0.5
		if normal.dot(Vector2(map.castle_position) - midpoint) > 0.0:
			normal = -normal
		var bend_a := random.randf_range(RIVER_MEANDER_MIN, RIVER_MEANDER_MAX)
		var bend_b := random.randf_range(RIVER_MEANDER_MIN, RIVER_MEANDER_MAX)
		var control_a := _clamp_to_map(
				start.lerp(finish, 0.33) + normal * bend_a, map)
		var control_b := _clamp_to_map(
				start.lerp(finish, 0.67) + normal * bend_b, map)
		var candidate := _rasterize_curve(map, start, control_a, control_b,
				finish, normal,
				random.randf_range(RIVER_MEANDER_MIN, RIVER_MEANDER_MAX))
		if candidate.size() < 8 or candidate.size() > MAX_RIVER_STEPS:
			continue
		var width := random.randi_range(
				RIVER_WIDTH_TILES_MIN, RIVER_WIDTH_TILES_MAX)
		var footprint := _river_footprint(map, candidate, width)
		if footprint.size() > remaining_water_cells:
			continue
		if not _river_path_is_clear(map, candidate, footprint, exclusion):
			continue
		if _count_water_cells(map) + footprint.size() > max_water_cells:
			continue
		var river_tile := WorldMap.Tile.DEEP_WATER \
				if RIVER_DEPTH == Depth.DEEP else WorldMap.Tile.SHALLOW_WATER
		for cell: Vector2i in footprint:
			map.set_tile(cell.x, cell.y, river_tile)
		return candidate
	return []


func _rasterize_curve(map: WorldMap, start: Vector2, control_a: Vector2,
		control_b: Vector2, finish: Vector2, normal: Vector2,
		meander_amplitude: float) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var distance := start.distance_to(finish)
	var samples := maxi(32, ceili(distance * 2.0))
	var previous := Vector2i(roundi(start.x), roundi(start.y))
	result.append(previous)
	for sample_index in range(1, samples + 1):
		var t := float(sample_index) / float(samples)
		var point := _cubic_bezier(start, control_a, control_b, finish, t)
		point += normal * sin(PI * t) * meander_amplitude * 0.35
		point = _clamp_to_map(point, map)
		var next := Vector2i(roundi(point.x), roundi(point.y))
		_append_orthogonal_line(result, previous, next)
		previous = next
	return result


func _river_footprint(map: WorldMap, path: Array[Vector2i],
		width: int) -> Array[Vector2i]:
	var footprint: Array[Vector2i] = []
	var included: Dictionary = {}
	for index in path.size():
		var before: Vector2i = path[maxi(0, index - 1)]
		var after: Vector2i = path[mini(path.size() - 1, index + 1)]
		var tangent := after - before
		var across := Vector2i.UP if absi(tangent.x) >= absi(tangent.y) \
				else Vector2i.LEFT
		for offset in range(-floori(float(width) * 0.5),
				ceili(float(width) * 0.5)):
			var cell := path[index] + across * offset
			if _in_bounds(map, cell) and not included.has(cell):
				included[cell] = true
				footprint.append(cell)
	return footprint


func _river_exclusion(map: WorldMap) -> Dictionary:
	var exclusion: Dictionary = {}
	var extra_clearance := maxi(
			0, RIVER_CASTLE_CLEARANCE_CELLS - WorldMap.CASTLE_WALL_CLEARANCE_CELLS)
	for wall_buffer_cell: Vector2i in map.castle_wall_buffer_cells():
		for dy in range(-extra_clearance, extra_clearance + 1):
			for dx in range(-extra_clearance, extra_clearance + 1):
				if dx * dx + dy * dy > extra_clearance * extra_clearance:
					continue
				exclusion[wall_buffer_cell + Vector2i(dx, dy)] = true
	return exclusion


func _clamp_to_map(point: Vector2, map: WorldMap) -> Vector2:
	return Vector2(
			clampf(point.x, 0.0, float(map.columns - 1)),
			clampf(point.y, 0.0, float(map.rows - 1)))


func _cubic_bezier(start: Vector2, control_a: Vector2,
		control_b: Vector2, finish: Vector2, t: float) -> Vector2:
	var inverse := 1.0 - t
	return start * inverse * inverse * inverse \
			+ control_a * 3.0 * inverse * inverse * t \
			+ control_b * 3.0 * inverse * t * t \
			+ finish * t * t * t


func _append_orthogonal_line(result: Array[Vector2i],
		start: Vector2i, finish: Vector2i) -> void:
	var current := start
	while current != finish:
		var delta := finish - current
		if absi(delta.x) >= absi(delta.y) and delta.x != 0:
			current.x += 1 if delta.x > 0 else -1
		elif delta.y != 0:
			current.y += 1 if delta.y > 0 else -1
		if result.is_empty() or result.back() != current:
			result.append(current)


func _river_path_is_clear(map: WorldMap, path: Array[Vector2i],
		footprint: Array[Vector2i], exclusion: Dictionary) -> bool:
	if path.is_empty():
		return false
	for cell: Vector2i in footprint:
		if not _in_bounds(map, cell) or exclusion.has(cell) \
				or WorldMap.is_water_tile(map.get_tile(cell.x, cell.y)):
			return false
	for cell: Vector2i in path:
		if cell.x != 0 and cell.y != 0 \
				and cell.x != map.columns - 1 and cell.y != map.rows - 1:
			continue
		var touches_adjacent_edge := (cell.x == 0 or cell.x == map.columns - 1) \
				and (cell.y == 0 or cell.y == map.rows - 1)
		if touches_adjacent_edge:
			return false
	return true


func _count_water_cells(map: WorldMap) -> int:
	var count := 0
	for y in map.rows:
		for x in map.columns:
			if WorldMap.is_water_tile(map.get_tile(x, y)):
				count += 1
	return count


func _make_banks(map: WorldMap) -> void:
	var banks: Dictionary = {}
	for y in map.rows:
		for x in map.columns:
			if not WorldMap.is_water_tile(map.get_tile(x, y)):
				continue
			var cell := Vector2i(x, y)
			for offset in CARDINALS + DIAGONALS:
				var neighbor: Vector2i = cell + offset
				if not _in_bounds(map, neighbor):
					continue
				var tile: int = map.get_tile(neighbor.x, neighbor.y)
				if tile in [WorldMap.Tile.GRASS, WorldMap.Tile.DRY_GRASS,
						WorldMap.Tile.DIRT]:
					banks[neighbor] = true
	for cell: Vector2i in banks:
		map.set_tile(cell.x, cell.y, WorldMap.Tile.SAND)


func _in_bounds(map: WorldMap, cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 \
			and cell.x < map.columns and cell.y < map.rows
