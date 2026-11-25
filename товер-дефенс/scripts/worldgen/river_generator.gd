class_name RiverGenerator
extends RefCounted
## Подсистема 2: реки. Исток на краю карты, течение вниз по рельефу
## (жадный спуск со случайным выбором при равенстве), устье в воду или край.
## 0–2 притока. Реки обходят замок игрока (зона отчуждения), берега песчаные.
## Заполняет map.rivers / map.river_cells, ставит Tile.WATER.

const CASTLE_CLEARANCE := 8   # реки не подходят ближе к замку игрока
const MAX_STEPS := 500        # предохранитель от бесконечного русла


func generate(map: WorldMap, random: RandomNumberGenerator) -> void:
	var river_count := random.randi_range(2, 3)
	for i in river_count:
		var source := _pick_source(map, random)
		if source == Vector2i(-1, -1):
			continue
		var path := _carve(map, random, source)
		if path.size() > 0:
			map.rivers.append(path)
	# Притоки: от клетки сбоку от существующей реки вниз до слияния с водой.
	var tributaries := random.randi_range(0, 2)
	for t in tributaries:
		if map.rivers.is_empty():
			break
		var base_river: Array = map.rivers[random.randi_range(0, map.rivers.size() - 1)]
		if base_river.size() < 6:
			continue
		var start: Vector2i = base_river[maxi(2, base_river.size() / 3)]
		var side := Vector2i(random.randi_range(-2, 2), random.randi_range(-2, 2))
		var begin := start + side
		if not _in_bounds(map, begin) or _is_water(map, begin):
			continue
		if _near_player_castle(map, begin):
			continue
		var path := _carve(map, random, begin)
		if path.size() > 0:
			map.rivers.append(path)
	_make_banks(map)
	# Индекс всех клеток воды — им пользуются дороги (мосты) и валидатор.
	for y in map.rows:
		for x in map.columns:
			if map.get_tile(x, y) == WorldMap.Tile.WATER:
				map.river_cells.append(Vector2i(x, y))


## Исток: клетка на верхнем/боковом краю с достаточной высотой.
func _pick_source(map: WorldMap, random: RandomNumberGenerator) -> Vector2i:
	for attempt in 40:
		var edge := random.randi_range(0, 2)
		var candidate := Vector2i.ZERO
		if edge == 0:
			candidate = Vector2i(random.randi_range(2, map.columns - 3), 1)
		elif edge == 1:
			candidate = Vector2i(1, random.randi_range(2, map.rows - 3))
		else:
			candidate = Vector2i(map.columns - 2, random.randi_range(2, map.rows - 3))
		if _is_water(map, candidate):
			continue
		if _near_player_castle(map, candidate):
			continue
		if _elevation_at(map, candidate) > 0.42:
			return candidate
	return Vector2i(-1, -1)


## Прокладка русла: спуск по рельефу до воды или края карты.
func _carve(map: WorldMap, random: RandomNumberGenerator, start: Vector2i) -> Array:
	var path: Array[Vector2i] = []
	var current := start
	for step in MAX_STEPS:
		if _is_water(map, current):
			break  # слились с существующей водой — устье
		map.set_tile(current.x, current.y, WorldMap.Tile.WATER)
		path.append(current)
		# Ширина: иногда река расширяется до 2 клеток.
		if random.randf() < 0.22:
			var extra := current + Vector2i(
					1 if random.randf() < 0.5 else -1, random.randi_range(0, 1))
			if _in_bounds(map, extra) and not _is_water(map, extra) \
					and not _near_player_castle(map, extra) \
					and map.get_tile(extra.x, extra.y) not in [
						WorldMap.Tile.WALL, WorldMap.Tile.GATE,
						WorldMap.Tile.COURTYARD, WorldMap.Tile.KEEP]:
				map.set_tile(extra.x, extra.y, WorldMap.Tile.WATER)
				path.append(extra)
		var next := _descend(map, random, current)
		if next == Vector2i(-1, -1):
			break
		current = next
	return path


## Выбор следующей клетки: минимальная высота среди соседей (8 направлений,
## вес в пользу ортогональных), с лёгкой случайностью. Край = устье.
## Зона отчуждения замка исключена — реки обходят замок заранее.
func _descend(map: WorldMap, random: RandomNumberGenerator, current: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_h := INF
	var neighbors := [
		Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0),
		Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1),
	]
	for offset in neighbors:
		var n: Vector2i = current + offset
		if not _in_bounds(map, n) or _is_water(map, n):
			continue
		if n.x == 0 or n.y == 0 or n.x == map.columns - 1 or n.y == map.rows - 1:
			return n  # достигли края — устье
		if _near_player_castle(map, n):
			continue
		var weight := _elevation_at(map, n) + random.randf() * 0.08
		if offset.x != 0 and offset.y != 0:
			weight += 0.05  # диагонали менее предпочтительны
		if weight < best_h:
			best_h = weight
			best = n
	return best


## Берега: суша вплотную к руслу становится песком.
func _make_banks(map: WorldMap) -> void:
	var shore: Array[Vector2i] = []
	for river in map.rivers:
		for cell: Vector2i in river:
			for offset in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0),
					Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1)]:
				var n: Vector2i = cell + offset
				if not _in_bounds(map, n):
					continue
				var tile: int = map.get_tile(n.x, n.y)
				if tile == WorldMap.Tile.GRASS or tile == WorldMap.Tile.DRY_GRASS \
						or tile == WorldMap.Tile.DIRT:
					shore.append(n)
	for cell in shore:
		map.set_tile(cell.x, cell.y, WorldMap.Tile.SAND)


func _in_bounds(map: WorldMap, cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < map.columns and cell.y < map.rows


func _is_water(map: WorldMap, cell: Vector2i) -> bool:
	return map.get_tile(cell.x, cell.y) == WorldMap.Tile.WATER


func _elevation_at(map: WorldMap, cell: Vector2i) -> float:
	if map.elevation.size() == 0 or cell.y >= map.elevation.size():
		return 0.5
	var row: Array = map.elevation[cell.y]
	if cell.x >= row.size():
		return 0.5
	return float(row[cell.x])


func _near_player_castle(map: WorldMap, cell: Vector2i) -> bool:
	return cell.distance_to(map.castle_position) < CASTLE_CLEARANCE
