class_name MapValidator
extends RefCounted
## Подсистема 8: валидатор. Проверяет и чинит карту после всех подсистем:
## путь от южного края до ворот игрока (BFS, при отсутствии — прорубает),
## целостность кольца стен замка, чистота двора, мосты на реках.
## Результат — map.validation_log.

const BLOCKED := [
	WorldMap.Tile.WATER, WorldMap.Tile.SHALLOW_WATER, WorldMap.Tile.DEEP_WATER,
	WorldMap.Tile.WALL, WorldMap.Tile.KEEP,
	WorldMap.Tile.BUILDING, WorldMap.Tile.PALISADE, WorldMap.Tile.FOREST,
]


func generate(map: WorldMap, _random: RandomNumberGenerator) -> void:
	_fix_castle_integrity(map)
	_ensure_south_passage(map)
	_check_bridges(map)
	_check_drownings(map)
	var summary := "Валидатор: %dx%d клеток, рек %d, городов %d, зданий %d, башен %d" % [
		map.columns, map.rows, map.rivers.size(), map.cities.size(),
		map.buildings.size(), map.towers.size()]
	map.validation_log.append(summary)


## Целостность кольца стен и обеих пар ворот.
func _fix_castle_integrity(map: WorldMap) -> void:
	var preferred_gate_x := map.gate_cells[0].x if map.gate_cells.size() == 2 else -1
	map.gate_cells = map.castle_gate_cells(preferred_gate_x)
	var repaired := 0
	for cell in map.castle_wall_cells():
		var expected := WorldMap.Tile.WALL
		if map.gate_cells.has(cell):
			expected = WorldMap.Tile.GATE
		if map.get_tile(cell.x, cell.y) != expected:
			map.set_tile(cell.x, cell.y, expected)
			repaired += 1
	for cell in map.gate_cells:
		if map.get_tile(cell.x, cell.y) != WorldMap.Tile.GATE:
			map.set_tile(cell.x, cell.y, WorldMap.Tile.GATE)
			repaired += 1
	for cell in map.inner_gate_cells:
		if map.get_tile(cell.x, cell.y) != WorldMap.Tile.GATE:
			map.set_tile(cell.x, cell.y, WorldMap.Tile.GATE)
			repaired += 1
	if repaired > 0:
		map.validation_log.append("Замок: восстановлено клеток стен/ворот — %d" % repaired)
	map.validation_log.append("Замок: %s, площадь %d/%d клеток" % [
			map.castle_shape, map.castle_area_cells, map.castle_target_area_cells])
	# Двор проверяет _check_drownings: внутри стен живут дома и дорога — их не стираем.


## Путь от южного края до ворот: BFS по проходимым тайлам; если нет — прорубаем.
func _ensure_south_passage(map: WorldMap) -> void:
	var gates := map.gate_cells
	if gates.is_empty():
		return
	var target: Vector2i = gates[0]
	var start := Vector2i(gates[0].x, map.rows - 1)
	if not _passable(map, start) and gates.size() > 1:
		start.x = gates[1].x
	if not _passable(map, start):
		start = Vector2i(-1, -1)
		for x in range(1, map.columns - 1):
			if _passable(map, Vector2i(x, map.rows - 1)):
				start = Vector2i(x, map.rows - 1)
				break
	if start == Vector2i(-1, -1):
		map.validation_log.append("Нет проходимой клетки на южном крае — прорубаю дорогу")
		start = Vector2i(gates[0].x, map.rows - 1)
		for y in range(map.rows):
			map.set_tile(start.x, y, WorldMap.Tile.ROAD)
	# BFS от старта к воротам.
	var came_from := {}
	var queue: Array[Vector2i] = [start]
	var visited := {start: true}
	var found := false
	while not queue.is_empty():
		var current: Vector2i = queue.pop_front()
		if current == target:
			found = true
			break
		for offset in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
			var n: Vector2i = current + offset
			if n.x < 0 or n.y < 0 or n.x >= map.columns or n.y >= map.rows:
				continue
			if visited.has(n) or (n != target and not _passable(map, n)):
				continue
			visited[n] = true
			came_from[n] = current
			queue.append(n)
	if not found:
		# Прорубаем прямую дорогу от ворот до южного края.
		var x := target.x
		for y in range(target.y + 1, map.rows):
			var tile: int = map.get_tile(x, y)
			if WorldMap.is_water_tile(tile):
				map.set_tile(x, y, WorldMap.Tile.BRIDGE)
			elif tile not in [WorldMap.Tile.ROAD, WorldMap.Tile.GATE]:
				map.set_tile(x, y, WorldMap.Tile.ROAD)
		map.validation_log.append("Путь от южного края отсутствовал — прорублена дорога")


## Мосты: у каждой реки должна быть переправа рядом с дорогой (или отмечаем).
func _check_bridges(map: WorldMap) -> void:
	var missing := 0
	for river in map.rivers:
		if (river as Array).size() < 2:
			continue
		var gates := map.gate_cells
		if gates.is_empty():
			push_error("MapValidator: не удалось связать мост с воротами — ворота не найдены")
			continue
		var crossing: Vector2i = river.back()
		var gate: Vector2i = gates[0]
		if crossing.y != map.rows - 1:
			GameLogger.error("Река не достигает края карты", "worldgen/validation",
					{"issue": "river_out_of_bounds"})
			push_error("MapValidator:устье реки не достигает края карты")
			continue
		var route_changed := false
		for y in range(gate.y + 1, map.rows):
			var road_cell := Vector2i(gate.x, y)
			var tile: int = map.get_tile(road_cell.x, road_cell.y)
			var expected := WorldMap.Tile.BRIDGE if WorldMap.is_water_tile(tile) \
					else WorldMap.Tile.ROAD
			if tile != expected:
				map.set_tile(road_cell.x, road_cell.y, expected)
				route_changed = true
		var horizontal_step := 1 if crossing.x > gate.x else -1
		for x in range(gate.x, crossing.x + horizontal_step, horizontal_step):
			var road_cell := Vector2i(x, crossing.y)
			var tile: int = map.get_tile(road_cell.x, road_cell.y)
			var expected := WorldMap.Tile.BRIDGE if WorldMap.is_water_tile(tile) \
					else WorldMap.Tile.ROAD
			if tile != expected:
				map.set_tile(road_cell.x, road_cell.y, expected)
				route_changed = true
		if map.get_tile(crossing.x, crossing.y) != WorldMap.Tile.BRIDGE:
			GameLogger.error("Не удалось проложить мост через реку", "worldgen/validation",
					{"issue": "bridge_missing"})
			push_error("MapValidator:не удалось проложить мост через реку")
			continue
		if route_changed:
			missing += 1
	if missing > 0:
		map.validation_log.append("Связанные переправы восстановлены: %d" % missing)


## Проверка «утопленных» дворов: клетки двора должны быть сухими.
func _check_drownings(map: WorldMap) -> void:
	var bounds := map.castle_cell_bounds()
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var cell := Vector2i(x, y)
			if map.castle_contains_cell(cell) \
					and WorldMap.is_water_tile(map.get_tile(x, y)):
				map.set_tile(x, y, WorldMap.Tile.COURTYARD)
				map.validation_log.append("Осушена вода во дворе замка: %s" % str(cell))


func _passable(map: WorldMap, cell: Vector2i) -> bool:
	var tile: int = map.get_tile(cell.x, cell.y)
	return tile not in BLOCKED
