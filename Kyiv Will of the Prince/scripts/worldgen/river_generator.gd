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

const RIVER_COUNT_MIN := 1
const RIVER_COUNT_MAX := 2
const RIVER_WIDTH_MIN := 1
const RIVER_WIDTH_MAX := 2
const RIVER_WIDENING_CHANCE := 0.10
const RIVER_MEANDER_MIN := 1.0
const RIVER_MEANDER_MAX := 2.0
const RIVER_BEND_MIN := 1.5
const RIVER_BEND_MAX := 4.0
const EDGE_MARGIN := 2
const MAX_RIVER_ATTEMPTS := 48
const MAX_RIVER_STEPS := 700
const MAX_WATER_COVERAGE := 0.18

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
	_generate_lakes(map, random)
	_generate_rivers(map, random)
	_make_banks(map)
	for y in map.rows:
		for x in map.columns:
			if map.get_tile(x, y) == WorldMap.Tile.WATER:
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
	var exclusion := map.castle_wall_buffer_cells()
	var max_water_cells := int(
			float(map.columns * map.rows) * MAX_WATER_COVERAGE)
	for _river in requested_count:
		var remaining_water_cells := max_water_cells - _count_water_cells(map)
		if remaining_water_cells < map.columns / 2:
			break
		var path := _generate_river(map, random, exclusion,
				remaining_water_cells, max_water_cells)
		if path.size() < 8:
			continue
		map.rivers.append(path)
	if map.rivers.is_empty():
		map.validation_log.append("Не удалось провести русло вне замковой зоны")


func _generate_river(map: WorldMap, random: RandomNumberGenerator,
		exclusion: Dictionary, remaining_water_cells: int,
		max_water_cells: int) -> Array[Vector2i]:
	for attempt in MAX_RIVER_ATTEMPTS:
		var horizontal := random.randf() < 0.5
		var start: Vector2
		var finish: Vector2
		var control_a: Vector2
		var control_b: Vector2
		if horizontal:
			start = Vector2(EDGE_MARGIN, random.randf_range(
					EDGE_MARGIN, map.rows - EDGE_MARGIN - 1))
			finish = Vector2(map.columns - EDGE_MARGIN - 1, random.randf_range(
					EDGE_MARGIN, map.rows - EDGE_MARGIN - 1))
			var direction := finish.x - start.x
			control_a = start + Vector2(direction * 0.33,
					random.randf_range(-LAKE_RADIUS_MAX, LAKE_RADIUS_MAX))
			control_b = start + Vector2(direction * 0.67,
					random.randf_range(-LAKE_RADIUS_MAX, LAKE_RADIUS_MAX))
		else:
			start = Vector2(random.randf_range(
					EDGE_MARGIN, map.columns - EDGE_MARGIN - 1), EDGE_MARGIN)
			finish = Vector2(random.randf_range(
					EDGE_MARGIN, map.columns - EDGE_MARGIN - 1),
					map.rows - EDGE_MARGIN - 1)
			var direction := finish.y - start.y
			control_a = start + Vector2(
					random.randf_range(-LAKE_RADIUS_MAX, LAKE_RADIUS_MAX),
					direction * 0.33)
			control_b = start + Vector2(
					random.randf_range(-LAKE_RADIUS_MAX, LAKE_RADIUS_MAX),
					direction * 0.67)

		var meander_amplitude := random.randf_range(
				RIVER_MEANDER_MIN, RIVER_MEANDER_MAX)
		var meander_cycles := random.randf_range(RIVER_BEND_MIN, RIVER_BEND_MAX)
		var meander_phase := random.randf_range(0.0, TAU)
		var candidate := _rasterize_curve(start, control_a, control_b, finish,
				horizontal, meander_amplitude, meander_cycles, meander_phase)
		if candidate.size() < 8 or candidate.size() > MAX_RIVER_STEPS:
			continue
		if candidate.size() > remaining_water_cells:
			continue
		if not _river_path_is_clear(map, candidate, exclusion):
			continue
		var river_width := random.randi_range(RIVER_WIDTH_MIN, RIVER_WIDTH_MAX)
		return _carve_river(map, candidate, horizontal, random, exclusion,
				max_water_cells, river_width)
	return _fallback_river(map, random, exclusion, remaining_water_cells,
			max_water_cells)


func _fallback_river(map: WorldMap, random: RandomNumberGenerator,
		exclusion: Dictionary, remaining_water_cells: int,
		max_water_cells: int) -> Array[Vector2i]:
	for x in range(EDGE_MARGIN, map.columns - EDGE_MARGIN):
		var vertical_path: Array[Vector2i] = []
		for y in range(EDGE_MARGIN, map.rows - EDGE_MARGIN):
			vertical_path.append(Vector2i(x, y))
		if vertical_path.size() <= remaining_water_cells \
				and _river_path_is_clear(map, vertical_path, exclusion):
			var start := Vector2(x, EDGE_MARGIN)
			var finish := Vector2(x, map.rows - EDGE_MARGIN - 1)
			var span := finish.y - start.y
			for attempt in 8:
				var candidate := _rasterize_curve(start,
						start + Vector2(0.0, span * 0.33),
						start + Vector2(0.0, span * 0.67), finish, false,
						random.randf_range(RIVER_MEANDER_MIN, RIVER_MEANDER_MAX),
						random.randf_range(RIVER_BEND_MIN, RIVER_BEND_MAX),
						random.randf_range(0.0, TAU))
				if candidate.size() <= remaining_water_cells \
						and _river_path_is_clear(map, candidate, exclusion):
					return _carve_river(map, candidate, false, random, exclusion,
							max_water_cells,
							random.randi_range(RIVER_WIDTH_MIN, RIVER_WIDTH_MAX))
			return _carve_river(map, vertical_path, false, random, exclusion,
					max_water_cells,
					random.randi_range(RIVER_WIDTH_MIN, RIVER_WIDTH_MAX))

	for y in range(EDGE_MARGIN, map.rows - EDGE_MARGIN):
		var horizontal_path: Array[Vector2i] = []
		for x in range(EDGE_MARGIN, map.columns - EDGE_MARGIN):
			horizontal_path.append(Vector2i(x, y))
		if horizontal_path.size() <= remaining_water_cells \
				and _river_path_is_clear(map, horizontal_path, exclusion):
			var horizontal_start := Vector2(EDGE_MARGIN, y)
			var horizontal_finish := Vector2(map.columns - EDGE_MARGIN - 1, y)
			var horizontal_span := horizontal_finish.x - horizontal_start.x
			for attempt in 8:
				var candidate := _rasterize_curve(horizontal_start,
						horizontal_start + Vector2(horizontal_span * 0.33, 0.0),
						horizontal_start + Vector2(horizontal_span * 0.67, 0.0),
						horizontal_finish, true,
						random.randf_range(RIVER_MEANDER_MIN, RIVER_MEANDER_MAX),
						random.randf_range(RIVER_BEND_MIN, RIVER_BEND_MAX),
						random.randf_range(0.0, TAU))
				if candidate.size() <= remaining_water_cells \
						and _river_path_is_clear(map, candidate, exclusion):
					return _carve_river(map, candidate, true, random, exclusion,
							max_water_cells,
							random.randi_range(RIVER_WIDTH_MIN, RIVER_WIDTH_MAX))
			return _carve_river(map, horizontal_path, true, random, exclusion,
					max_water_cells,
					random.randi_range(RIVER_WIDTH_MIN, RIVER_WIDTH_MAX))
	return []


func _rasterize_curve(start: Vector2, control_a: Vector2,
		control_b: Vector2, finish: Vector2, horizontal: bool,
		meander_amplitude: float, meander_cycles: float,
		meander_phase: float) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var distance := start.distance_to(finish)
	var samples := maxi(32, ceili(distance * 2.0))
	var previous := Vector2i(roundi(start.x), roundi(start.y))
	result.append(previous)
	for sample_index in range(1, samples + 1):
		var t := float(sample_index) / float(samples)
		var point := _cubic_bezier(start, control_a, control_b, finish, t)
		var offset := sin(t * TAU * meander_cycles + meander_phase) \
				* meander_amplitude * sin(PI * t)
		if horizontal:
			point.y += offset
		else:
			point.x += offset
		var next := Vector2i(roundi(point.x), roundi(point.y))
		_append_orthogonal_line(result, previous, next)
		previous = next
	return result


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
		exclusion: Dictionary) -> bool:
	for index in path.size():
		var cell: Vector2i = path[index]
		if not _in_bounds(map, cell) or exclusion.has(cell):
			return false
		if map.get_tile(cell.x, cell.y) == WorldMap.Tile.WATER:
			return false
	return true


func _carve_river(map: WorldMap, path: Array[Vector2i], horizontal: bool,
		random: RandomNumberGenerator, exclusion: Dictionary,
		max_water_cells: int, width: int) -> Array[Vector2i]:
	var carved: Array[Vector2i] = []
	var water_cell_count := _count_water_cells(map)
	for cell in path:
		if not _in_bounds(map, cell):
			break
		if exclusion.has(cell):
			return []
		if map.get_tile(cell.x, cell.y) == WorldMap.Tile.WATER:
			break
		map.set_tile(cell.x, cell.y, WorldMap.Tile.WATER)
		carved.append(cell)
		water_cell_count += 1
		var remaining_path_cells := path.size() - carved.size()
		if water_cell_count + remaining_path_cells >= max_water_cells:
			continue
		if width <= 1 and random.randf() >= RIVER_WIDENING_CHANCE:
			continue
		var side := Vector2i.UP if horizontal else Vector2i.LEFT
		if random.randf() < 0.5:
			side = -side
		var bank_cell := cell + side
		if _in_bounds(map, bank_cell) and not exclusion.has(bank_cell) \
				and map.get_tile(bank_cell.x, bank_cell.y) != WorldMap.Tile.WATER:
			map.set_tile(bank_cell.x, bank_cell.y, WorldMap.Tile.WATER)
			water_cell_count += 1
	if carved.size() < 8:
		for cell in carved:
			map.set_tile(cell.x, cell.y, WorldMap.Tile.GRASS)
		return []
	return carved


func _count_water_cells(map: WorldMap) -> int:
	var count := 0
	for y in map.rows:
		for x in map.columns:
			if map.get_tile(x, y) == WorldMap.Tile.WATER:
				count += 1
	return count


func _make_banks(map: WorldMap) -> void:
	var banks: Dictionary = {}
	for y in map.rows:
		for x in map.columns:
			if map.get_tile(x, y) != WorldMap.Tile.WATER:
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
