class_name RoadGenerator
extends RefCounted
## Подсистема 6: дороги. Главная (от ворот игрока к южному краю — уже есть
## от замка, проверяем), второстепенные к краям карты (L/Z-маршруты),
## тропинки. Мосты Tile.BRIDGE там, где дорога встречает воду.
## Соединяет города с главной дорогой.

const BLOCKING := [
	WorldMap.Tile.WALL, WorldMap.Tile.GATE, WorldMap.Tile.KEEP,
	WorldMap.Tile.COURTYARD, WorldMap.Tile.BUILDING, WorldMap.Tile.PALISADE,
]
const BRIDGE_MAX_SPAN_TILES := 12
const BRIDGES_PER_DEEP_RIVER := 1


func generate(map: WorldMap, random: RandomNumberGenerator) -> void:
	# 1. Главная дорога уже проложена замком (от ворот на юг) — дополняем,
	# если её разорвали реки: мосты ставятся ниже автоматически.
	# 2. Второстепенные дороги: от главной дороги к боковым/верхнему краям.
	var secondary := random.randi_range(1, 2)
	for i in secondary:
		_road_to_edge(map, random)
	# 3. Связь городов с главной дорогой.
	for city in map.cities:
		var cell: Vector2i = city["cell"]
		_connect_to_main_road(map, random, cell)
	# 4. Тропинки.
	var paths := random.randi_range(3, 6)
	for p in paths:
		_wander_path(map, random)
	# 5. Мосты: дорога встречает воду — кладём BRIDGE поперёк.
	_lay_bridges(map)
	_ensure_deep_river_bridges(map)


## Второстепенная дорога: от случайной точки главной дороги к краю карты.
func _road_to_edge(map: WorldMap, random: RandomNumberGenerator) -> void:
	var start := _random_main_road_cell(map, random)
	if start == Vector2i(-1, -1):
		return
	var target_side := random.randi_range(0, 2)
	var target := Vector2i.ZERO
	if target_side == 0:
		target = Vector2i(random.randi_range(4, map.columns - 5), 1)
	elif target_side == 1:
		target = Vector2i(1, random.randi_range(4, map.rows - 5))
	else:
		target = Vector2i(map.columns - 2, random.randi_range(4, map.rows - 5))
	var path := _l_route(map, random, start, target)
	_stamp(map, path)


## L/Z-маршрут: часть пути по горизонтали, часть по вертикали.
func _l_route(map: WorldMap, random: RandomNumberGenerator, from: Vector2i,
		to: Vector2i) -> Array:
	var waypoints: Array[Vector2i] = []
	var mid := Vector2i.ZERO
	if random.randf() < 0.5:
		mid = Vector2i(to.x, from.y)
	else:
		mid = Vector2i(from.x, to.y)
	waypoints.append(from)
	waypoints.append(mid)
	waypoints.append(to)
	return waypoints


func _stamp(map: WorldMap, waypoints: Array) -> void:
	# Рисуем дорогу по отрезкам между точками маршрута.
	for i in range(waypoints.size() - 1):
		var a: Vector2i = waypoints[i]
		var b: Vector2i = waypoints[i + 1]
		var delta := b - a
		var steps := maxi(absi(delta.x), absi(delta.y))
		for s in range(steps + 1):
			var t := float(s) / maxf(1.0, float(steps))
			var cell := a + Vector2i(roundi(delta.x * t), roundi(delta.y * t))
			var tile: int = map.get_tile(cell.x, cell.y)
			if tile in BLOCKING:
				continue
			if WorldMap.is_water_tile(tile):
				map.set_tile(cell.x, cell.y,
						WorldMap.Tile.ROAD if tile == WorldMap.Tile.SHALLOW_WATER \
								else WorldMap.Tile.BRIDGE)
			elif tile != WorldMap.Tile.ROAD and tile != WorldMap.Tile.BRIDGE:
				map.set_tile(cell.x, cell.y, WorldMap.Tile.ROAD)


## Соединение города с главной дорогой: от края площадки к дороге.
func _connect_to_main_road(map: WorldMap, random: RandomNumberGenerator,
		city_center: Vector2i) -> void:
	var target := _random_main_road_cell(map, random)
	if target == Vector2i(-1, -1):
		return
	# Начинаем с края городской площадки.
	var start := city_center + Vector2i(0, 7)
	if start.y >= map.rows - 2:
		start = city_center - Vector2i(0, 7)
	var path := _l_route(map, random, start, target)
	_stamp(map, path)


## Тропинка: короткое случайное блуждание (10–25 клеток).
func _wander_path(map: WorldMap, random: RandomNumberGenerator) -> void:
	var start := Vector2i(random.randi_range(3, map.columns - 4),
			random.randi_range(3, map.rows - 4))
	var current := start
	var length := random.randi_range(10, 25)
	for i in length:
		var tile: int = map.get_tile(current.x, current.y)
		if tile not in BLOCKING and not WorldMap.is_water_tile(tile) \
				and tile != WorldMap.Tile.BRIDGE and tile != WorldMap.Tile.ROAD:
			map.set_tile(current.x, current.y, WorldMap.Tile.ROAD)
		var next: Vector2i = current + [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1),
				Vector2i(-1, 0)][random.randi_range(0, 3)]
		if next.x < 1 or next.y < 1 or next.x >= map.columns - 1 or next.y >= map.rows - 1:
			break
		current = next


## Мосты: во всех дорогах-клетках рядом с водой — прокладываем BRIDGE через
## водную преграду перпендикулярно берегу.
func _lay_bridges(map: WorldMap) -> void:
	for y in map.rows:
		for x in map.columns:
			if map.tiles[y][x] != WorldMap.Tile.ROAD:
				continue
			# Дорога упирается в воду: прокладываем мост по направлению дороги.
			for pair in [[Vector2i(0, -1), Vector2i(0, 1)], [Vector2i(1, 0), Vector2i(-1, 0)]]:
				var dir_a: Vector2i = pair[0]
				var dir_b: Vector2i = pair[1]
				var land_a := map.get_tile(x + dir_a.x, y + dir_a.y)
				var land_b := map.get_tile(x + dir_b.x, y + dir_b.y)
				var water_a := map.get_tile(x + dir_a.x * 2, y + dir_a.y * 2)
				if WorldMap.is_water_tile(land_a) \
						and land_a != WorldMap.Tile.SHALLOW_WATER:
					_bridge_span(map, Vector2i(x, y), dir_a)
				elif WorldMap.is_water_tile(land_b) \
						and land_b != WorldMap.Tile.SHALLOW_WATER:
					_bridge_span(map, Vector2i(x, y), dir_b)
				elif not WorldMap.is_water_tile(land_a) \
						and WorldMap.is_water_tile(water_a) \
						and water_a != WorldMap.Tile.SHALLOW_WATER:
					_bridge_span(map, Vector2i(x, y), dir_a)
				elif not WorldMap.is_water_tile(land_b) \
						and WorldMap.is_water_tile(map.get_tile(
								x + dir_b.x * 2, y + dir_b.y * 2)) \
						and map.get_tile(x + dir_b.x * 2, y + dir_b.y * 2) \
								!= WorldMap.Tile.SHALLOW_WATER:
					_bridge_span(map, Vector2i(x, y), dir_b)


## Мост от точки дороги в направлении dir через всю водную преграду.
func _bridge_span(map: WorldMap, from: Vector2i, dir: Vector2i) -> void:
	var current := from + dir
	var guard := 0
	while guard < 12:
		guard += 1
		var tile: int = map.get_tile(current.x, current.y)
		if tile != WorldMap.Tile.BRIDGE \
				and (not WorldMap.is_water_tile(tile) \
						or tile == WorldMap.Tile.SHALLOW_WATER):
			break
		if tile != WorldMap.Tile.BRIDGE:
			map.set_tile(current.x, current.y, WorldMap.Tile.BRIDGE)
		current += dir
	if guard > 0 and current.x >= 0 and current.y >= 0 \
			and current.x < map.columns and current.y < map.rows:
		var bank_tile := map.get_tile(current.x, current.y)
		if bank_tile in [WorldMap.Tile.GRASS, WorldMap.Tile.DRY_GRASS,
				WorldMap.Tile.DIRT, WorldMap.Tile.SAND]:
			map.set_tile(current.x, current.y, WorldMap.Tile.BRIDGE)


func _ensure_deep_river_bridges(map: WorldMap) -> void:
	for river_index in map.rivers.size():
		if river_index < map.river_depths.size() \
				and map.river_depths[river_index] != RiverGenerator.Depth.DEEP:
			continue
		var river: Array = map.rivers[river_index]
		if river.size() < 3:
			continue
		var bridge_indices := _complete_river_bridge_indices(map, river)
		while bridge_indices.size() < BRIDGES_PER_DEEP_RIVER:
			var crossing_index := _closest_river_point_to_gate_road(map, river) \
					if bridge_indices.is_empty() \
					else _farthest_river_point_from_bridges(
							map, river, bridge_indices)
			var crossing: Vector2i = river[crossing_index]
			var before: Vector2i = river[maxi(0, crossing_index - 1)]
			var after: Vector2i = river[mini(river.size() - 1, crossing_index + 1)]
			var tangent := after - before
			var across := Vector2i.UP if absi(tangent.x) >= absi(tangent.y) \
					else Vector2i.LEFT
			_bridge_across_river(map, crossing, across)
			if not _river_bridge_crossing_is_complete(map, river, crossing_index):
				break
			bridge_indices.append(crossing_index)
			_connect_bridge_to_gate_road(map, crossing)
			_lay_bridges(map)
			if bridge_indices.size() < BRIDGES_PER_DEEP_RIVER:
				bridge_indices = _complete_river_bridge_indices(map, river)


func river_has_complete_bridge(map: WorldMap, river: Array) -> bool:
	for index in river.size():
		if _river_bridge_crossing_is_complete(map, river, index):
			return true
	return false


func river_has_required_bridges(map: WorldMap, river: Array) -> bool:
	return _complete_river_bridge_indices(map, river).size() \
			>= BRIDGES_PER_DEEP_RIVER


func _complete_river_bridge_indices(map: WorldMap, river: Array) -> Array[int]:
	var result: Array[int] = []
	for index in river.size():
		if not _river_bridge_crossing_is_complete(map, river, index):
			continue
		if not result.is_empty() and index - result.back() <= 3:
			continue
		result.append(index)
	return result


func _river_bridge_crossing_is_complete(map: WorldMap, river: Array,
		index: int) -> bool:
	var center: Vector2i = river[index]
	if map.get_tile(center.x, center.y) != WorldMap.Tile.BRIDGE:
		return false
	var before: Vector2i = river[maxi(0, index - 1)]
	var after: Vector2i = river[mini(river.size() - 1, index + 1)]
	var tangent := after - before
	var across := Vector2i.UP if absi(tangent.x) >= absi(tangent.y) \
			else Vector2i.LEFT
	return _bridge_side_is_complete(map, center, across) \
			and _bridge_side_is_complete(map, center, -across)


func _bridge_side_is_complete(map: WorldMap, center: Vector2i,
		direction: Vector2i) -> bool:
	var current := center + direction
	var bridge_cells := 0
	for _step in BRIDGE_MAX_SPAN_TILES:
		if current.x < 0 or current.y < 0 \
				or current.x >= map.columns or current.y >= map.rows:
			return true
		var tile := map.get_tile(current.x, current.y)
		if tile == WorldMap.Tile.BRIDGE:
			bridge_cells += 1
		elif WorldMap.is_water_tile(tile):
			return false
		elif tile in [WorldMap.Tile.ROAD, WorldMap.Tile.GATE]:
			return true
		else:
			return bridge_cells > 0
		current += direction
	return false


func _farthest_river_point_from_bridges(map: WorldMap, river: Array,
		bridge_indices: Array[int]) -> int:
	var best_index := -1
	var best_distance := -1
	for index in range(2, river.size() - 2):
		var cell: Vector2i = river[index]
		var tile := map.get_tile(cell.x, cell.y)
		if not WorldMap.is_water_tile(tile) \
				or tile == WorldMap.Tile.SHALLOW_WATER:
			continue
		var nearest_bridge_distance := river.size()
		for bridge_index in bridge_indices:
			nearest_bridge_distance = mini(nearest_bridge_distance,
					absi(index - bridge_index))
		if nearest_bridge_distance > best_distance:
			best_distance = nearest_bridge_distance
			best_index = index
	return maxi(0, best_index)


func _closest_river_point_to_gate_road(map: WorldMap, river: Array) -> int:
	var best_index := floori(float(river.size()) * 0.5)
	var best_distance := INF
	for index in river.size():
		var cell: Vector2i = river[index]
		for gate_cell: Vector2i in map.gate_cells:
			if cell.y < gate_cell.y:
				continue
			var distance := absi(cell.x - gate_cell.x)
			if distance < best_distance:
				best_distance = distance
				best_index = index
	return best_index


func _connect_bridge_to_gate_road(map: WorldMap, crossing: Vector2i) -> void:
	var target := Vector2i(-1, -1)
	var best_distance := INF
	for gate_cell: Vector2i in map.gate_cells:
		for y in range(gate_cell.y + 1, map.rows):
			var candidate := Vector2i(gate_cell.x, y)
			if map.get_tile(candidate.x, candidate.y) not in [
					WorldMap.Tile.ROAD, WorldMap.Tile.BRIDGE]:
				continue
			var distance := candidate.distance_squared_to(crossing)
			if distance < best_distance:
				best_distance = distance
				target = candidate
	if target == Vector2i(-1, -1):
		return
	var midpoint := Vector2i(target.x, crossing.y)
	_stamp(map, [crossing, midpoint, target])


func _bridge_across_river(map: WorldMap, center: Vector2i,
		across: Vector2i) -> void:
	if WorldMap.is_water_tile(map.get_tile(center.x, center.y)):
		map.set_tile(center.x, center.y, WorldMap.Tile.BRIDGE)
	for direction: int in [-1, 1]:
		var current: Vector2i = center + across * direction
		var span := 0
		while span < BRIDGE_MAX_SPAN_TILES \
				and current.x >= 0 and current.y >= 0 \
				and current.x < map.columns and current.y < map.rows \
				and (map.get_tile(current.x, current.y) == WorldMap.Tile.BRIDGE \
						or (WorldMap.is_water_tile(
								map.get_tile(current.x, current.y)) \
								and map.get_tile(current.x, current.y) \
										!= WorldMap.Tile.SHALLOW_WATER)):
			if map.get_tile(current.x, current.y) != WorldMap.Tile.BRIDGE:
				map.set_tile(current.x, current.y, WorldMap.Tile.BRIDGE)
			current += across * direction
			span += 1
		if span > 0 and current.x >= 0 and current.y >= 0 \
				and current.x < map.columns and current.y < map.rows:
			var bank_tile := map.get_tile(current.x, current.y)
			if bank_tile in [WorldMap.Tile.GRASS, WorldMap.Tile.DRY_GRASS,
					WorldMap.Tile.DIRT, WorldMap.Tile.SAND]:
				map.set_tile(current.x, current.y, WorldMap.Tile.BRIDGE)


## Случайная клетка главной дороги (вертикаль x = cx-1 или cx под замком).
func _random_main_road_cell(map: WorldMap, random: RandomNumberGenerator) -> Vector2i:
	if map.gate_cells.size() != 2:
		return Vector2i(-1, -1)
	var candidates: Array[Vector2i] = []
	for y in range(map.gate_cells[0].y + 1, map.rows):
		for gate_cell in map.gate_cells:
			if map.get_tile(gate_cell.x, y) == WorldMap.Tile.ROAD:
				candidates.append(Vector2i(gate_cell.x, y))
	if candidates.is_empty():
		return Vector2i(-1, -1)
	return candidates[random.randi_range(0, candidates.size() - 1)]
