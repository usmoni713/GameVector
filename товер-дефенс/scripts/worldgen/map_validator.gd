class_name MapValidator
extends RefCounted
## Подсистема 8: валидатор. Проверяет и чинит карту после всех подсистем:
## путь от южного края до ворот игрока (BFS, при отсутствии — прорубает),
## целостность кольца стен замка, чистота двора, мосты на реках.
## Результат — map.validation_log.

const BLOCKED := [
	WorldMap.Tile.WATER, WorldMap.Tile.WALL, WorldMap.Tile.KEEP,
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


## Целостность замка игрока: кольцо стен 17x13 и ровно 2 клетки ворот на юге.
func _fix_castle_integrity(map: WorldMap) -> void:
	var cx := map.castle_position.x
	var cy := map.castle_position.y
	var hw := WorldMap.CASTLE_HALF_W
	var hh := WorldMap.CASTLE_HALF_H
	var repaired := 0
	for x in range(cx - hw, cx + hw + 1):
		if map.get_tile(x, cy - hh) != WorldMap.Tile.WALL:
			map.set_tile(x, cy - hh, WorldMap.Tile.WALL)
			repaired += 1
		if map.get_tile(x, cy + hh) != WorldMap.Tile.GATE:
			map.set_tile(x, cy + hh, WorldMap.Tile.WALL)
			repaired += 1
	for y in range(cy - hh, cy + hh + 1):
		if map.get_tile(cx - hw, y) != WorldMap.Tile.WALL:
			map.set_tile(cx - hw, y, WorldMap.Tile.WALL)
			repaired += 1
		if map.get_tile(cx + hw, y) != WorldMap.Tile.WALL:
			map.set_tile(cx + hw, y, WorldMap.Tile.WALL)
			repaired += 1
	# Ворота: ровно две клетки (cx-1, cy+hh) и (cx, cy+hh).
	for x in range(cx - hw, cx + hw + 1):
		if map.get_tile(x, cy + hh) == WorldMap.Tile.GATE and \
				x != cx - 1 and x != cx:
			map.set_tile(x, cy + hh, WorldMap.Tile.WALL)
			repaired += 1
	map.set_tile(cx - 1, cy + hh, WorldMap.Tile.GATE)
	map.set_tile(cx, cy + hh, WorldMap.Tile.GATE)
	map.gate_cells = [Vector2i(cx - 1, cy + hh), Vector2i(cx, cy + hh)]
	if repaired > 0:
		map.validation_log.append("Замок: восстановлено клеток стен/ворот — %d" % repaired)
	# Двор проверяет _check_drownings: внутри стен живут дома и дорога — их не стираем.


## Путь от южного края до ворот: BFS по проходимым тайлам; если нет — прорубаем.
func _ensure_south_passage(map: WorldMap) -> void:
	var gates := map.gate_cells
	if gates.is_empty():
		return
	var target: Vector2i = gates[0]
	var start := Vector2i(-1, -1)
	# Старт: любая проходимая клетка южного края.
	for x in range(1, map.columns - 1):
		if _passable(map, Vector2i(x, map.rows - 1)):
			start = Vector2i(x, map.rows - 1)
			break
	if start == Vector2i(-1, -1):
		map.validation_log.append("Нет проходимой клетки на южном крае — прорубаю дорогу")
		start = Vector2i(map.castle_position.x - 1, map.rows - 1)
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
			if visited.has(n) or not _passable(map, n):
				continue
			visited[n] = true
			came_from[n] = current
			queue.append(n)
	if not found:
		# Прорубаем прямую дорогу от ворот до южного края.
		var x := target.x
		for y in range(target.y + 1, map.rows):
			var tile: int = map.get_tile(x, y)
			if tile == WorldMap.Tile.WATER:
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
		var has_crossing := false
		for cell: Vector2i in river:
			for offset in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
				var n: Vector2i = cell + offset
				if map.get_tile(n.x, n.y) == WorldMap.Tile.BRIDGE:
					has_crossing = true
					break
			if has_crossing:
				break
		if not has_crossing:
			# Строим мост в самой узкой части (первая клетка русла после истока).
			var mid_index := int((river as Array).size() / 2.0)
			var crossing: Vector2i = river[mid_index]
			map.set_tile(crossing.x, crossing.y, WorldMap.Tile.BRIDGE)
			missing += 1
	if missing > 0:
		map.validation_log.append("Рек без переправ: %d — поставлены мосты" % missing)


## Проверка «утопленных» дворов: клетки двора должны быть сухими.
func _check_drownings(map: WorldMap) -> void:
	var cx := map.castle_position.x
	var cy := map.castle_position.y
	var hw := WorldMap.CASTLE_HALF_W
	var hh := WorldMap.CASTLE_HALF_H
	for y in range(cy - hh, cy + hh + 1):
		for x in range(cx - hw, cx + hw + 1):
			if map.get_tile(x, y) == WorldMap.Tile.WATER:
				map.set_tile(x, y, WorldMap.Tile.COURTYARD)
				map.validation_log.append("Осушена вода во дворе замка: %s" % str(Vector2i(x, y)))


func _passable(map: WorldMap, cell: Vector2i) -> bool:
	var tile: int = map.get_tile(cell.x, cell.y)
	return tile not in BLOCKED
