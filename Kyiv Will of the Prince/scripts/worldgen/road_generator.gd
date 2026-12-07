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
	_lay_bridges(map, random)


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
				map.set_tile(cell.x, cell.y, WorldMap.Tile.BRIDGE)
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
func _lay_bridges(map: WorldMap, random: RandomNumberGenerator) -> void:
	for river: Array in map.rivers:
		for cell: Vector2i in river:
			if map.get_tile(cell.x, cell.y) == WorldMap.Tile.ROAD:
				map.set_tile(cell.x, cell.y, WorldMap.Tile.BRIDGE)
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
				if not WorldMap.is_water_tile(land_a) \
						and WorldMap.is_water_tile(water_a):
					_bridge_span(map, Vector2i(x, y), dir_a)
				elif not WorldMap.is_water_tile(land_b) \
						and WorldMap.is_water_tile(map.get_tile(
								x + dir_b.x * 2, y + dir_b.y * 2)):
					_bridge_span(map, Vector2i(x, y), dir_b)


## Мост от точки дороги в направлении dir через всю водную преграду.
func _bridge_span(map: WorldMap, from: Vector2i, dir: Vector2i) -> void:
	var current := from + dir
	var guard := 0
	while guard < 12:
		guard += 1
		var tile: int = map.get_tile(current.x, current.y)
		if not WorldMap.is_water_tile(tile):
			break
		map.set_tile(current.x, current.y, WorldMap.Tile.BRIDGE)
		current += dir


func river_has_required_bridges(map: WorldMap, river: Array) -> bool:
	for cell: Vector2i in river:
		if map.get_tile(cell.x, cell.y) == WorldMap.Tile.BRIDGE:
			return true
	return false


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
