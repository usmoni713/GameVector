class_name ForestGenerator
extends RefCounted
## Подсистема 5: леса. Массивы неправильной формы (случайное блуждание
## с утолщением), а не шумовые кляксы: 3–6 крупных массивов + 2–4 рощи.
## Рваные края, редкие поляны внутри, береговой лес вдоль воды с пропусками.
## Ставит только Tile.FOREST на свободных тайлах.

const PROTECTED := [
	WorldMap.Tile.WATER, WorldMap.Tile.WALL, WorldMap.Tile.GATE,
	WorldMap.Tile.COURTYARD, WorldMap.Tile.KEEP, WorldMap.Tile.ROAD,
	WorldMap.Tile.BUILDING, WorldMap.Tile.PALISADE, WorldMap.Tile.FIELD,
	WorldMap.Tile.SAND,
]


func generate(map: WorldMap, random: RandomNumberGenerator) -> void:
	# Крупные массивы.
	var arrays := random.randi_range(3, 6)
	for i in arrays:
		_grow_massif(map, random, random.randi_range(25, 90))
	# Рощи.
	var groves := random.randi_range(2, 4)
	for g in groves:
		_grow_massif(map, random, random.randi_range(6, 14))
	# Береговой лес: цепочки деревьев вдоль воды с пропусками.
	_shore_forest(map, random)


## Выращивание одного массива случайным блужданием с ветвлением.
func _grow_massif(map: WorldMap, random: RandomNumberGenerator, target: int) -> void:
	var seed_cell := _pick_seed_cell(map, random)
	if seed_cell == Vector2i(-1, -1):
		return
	var frontier: Array[Vector2i] = [seed_cell]
	var placed := 0
	var guard := 0
	while placed < target and not frontier.is_empty() and guard < target * 8:
		guard += 1
		var index := random.randi_range(0, frontier.size() - 1)
		var cell: Vector2i = frontier[index]
		frontier.remove_at(index)
		if _can_plant(map, cell):
			map.set_tile(cell.x, cell.y, WorldMap.Tile.FOREST)
			placed += 1
		# Соседи в очередь, но с рваным краем: часть пропускаем.
		for offset in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
			if random.randf() < 0.22:
				continue
			var n: Vector2i = cell + offset
			if not _in_bounds(map, n):
				continue
			frontier.append(n)
		# Утолщение: иногда заполняем диагональ, чтобы массив был плотнее.
		if random.randf() < 0.3:
			var diag := cell + Vector2i(random.randi_range(-1, 1), random.randi_range(-1, 1))
			if _can_plant(map, diag):
				map.set_tile(diag.x, diag.y, WorldMap.Tile.FOREST)
				placed += 1
	# Поляны: 1–3 клетки внутри массива без леса.
	var clearings := random.randi_range(1, 3)
	for c in clearings:
		var any := _random_forest_cell(map, random)
		if any != Vector2i(-1, -1):
			map.set_tile(any.x, any.y, WorldMap.Tile.GRASS)


## Береговой лес: вдоль клеток воды, с пропусками (каждая 2-я-3-я).
func _shore_forest(map: WorldMap, random: RandomNumberGenerator) -> void:
	var candidates: Array[Vector2i] = []
	for y in map.rows:
		for x in map.columns:
			if map.tiles[y][x] != WorldMap.Tile.GRASS and map.tiles[y][x] != WorldMap.Tile.DRY_GRASS:
				continue
			var near_water := false
			for offset in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
				if map.get_tile(x + offset.x, y + offset.y) == WorldMap.Tile.WATER:
					near_water = true
					break
			if near_water:
				candidates.append(Vector2i(x, y))
	for cell in candidates:
		if random.randf() < 0.4 and _can_plant(map, cell):
			map.set_tile(cell.x, cell.y, WorldMap.Tile.FOREST)


## Лес не растёт вплотную к замку игрока (минус 3 клетки от стен).
func _can_plant(map: WorldMap, cell: Vector2i) -> bool:
	if not _in_bounds(map, cell):
		return false
	var tile: int = map.get_tile(cell.x, cell.y)
	if tile in PROTECTED:
		return false
	if cell.distance_to(map.castle_position) < 8.0:
		return false
	for reserved in map.reserved_rects:
		if reserved.has_point(cell):
			return false
	return true


func _pick_seed_cell(map: WorldMap, random: RandomNumberGenerator) -> Vector2i:
	for attempt in 50:
		var cell := Vector2i(random.randi_range(2, map.columns - 3),
				random.randi_range(2, map.rows - 3))
		if _can_plant(map, cell):
			return cell
	return Vector2i(-1, -1)


func _random_forest_cell(map: WorldMap, random: RandomNumberGenerator) -> Vector2i:
	for attempt in 20:
		var cell := Vector2i(random.randi_range(2, map.columns - 3),
				random.randi_range(2, map.rows - 3))
		if map.get_tile(cell.x, cell.y) == WorldMap.Tile.FOREST:
			return cell
	return Vector2i(-1, -1)


func _in_bounds(map: WorldMap, cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < map.columns and cell.y < map.rows
