class_name ForestGenerator
extends RefCounted
## Подсистема 5: леса. Массивы неправильной формы (случайное блуждание
## с утолщением), а не шумовые кляксы: 4–8 крупных массивов + 3–5 рощи,
## плюс полоса леса по краям карты. Рваные края, редкие поляны внутри,
## береговой лес вдоль воды с пропусками. Ставит только Tile.FOREST
## на свободных тайлах.

const PROTECTED := [
	WorldMap.Tile.WATER, WorldMap.Tile.SHALLOW_WATER, WorldMap.Tile.DEEP_WATER,
	WorldMap.Tile.WALL, WorldMap.Tile.GATE,
	WorldMap.Tile.COURTYARD, WorldMap.Tile.KEEP, WorldMap.Tile.ROAD,
	WorldMap.Tile.BUILDING, WorldMap.Tile.PALISADE, WorldMap.Tile.FIELD,
	WorldMap.Tile.SAND,
]


func generate(map: WorldMap, random: RandomNumberGenerator) -> void:
	var castle_wall_buffer := map.castle_wall_buffer_cells()
	for cell: Vector2i in castle_wall_buffer:
		if _in_bounds(map, cell) and map.get_tile(cell.x, cell.y) == WorldMap.Tile.FOREST:
			map.set_tile(cell.x, cell.y, WorldMap.Tile.GRASS)
	# Крупные массивы — больше и крупнее, чтобы леса были густыми.
	var arrays := random.randi_range(4, 8)
	for i in arrays:
		_grow_massif(map, random, random.randi_range(40, 140))
	# Рощи.
	var groves := random.randi_range(3, 5)
	for g in groves:
		_grow_massif(map, random, random.randi_range(10, 20))
	# Лесная полоса по краям карты — вместо водных блоков по периметру.
	_edge_forests(map, random)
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
		# Соседи в очереди, но с рваным краем: часть пропускаем.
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


## Лесная полоса по краям карты (внутри буфера 3 клеток от периметра),
## чтобы по краям были густые леса, а не вода или пустота.
func _edge_forests(map: WorldMap, random: RandomNumberGenerator) -> void:
	var buffer := 3
	for y in map.rows:
		for x in map.columns:
			var dist_to_edge := mini(mini(x, y), mini(map.columns - 1 - x, map.rows - 1 - y))
			if dist_to_edge > buffer:
				continue
			if random.randf() < 0.55:
				_can_plant_and_set(map, Vector2i(x, y))


## Береговой лес: вдоль клеток воды, с пропусками (каждая 2-я-3-я).
func _shore_forest(map: WorldMap, random: RandomNumberGenerator) -> void:
	var candidates: Array[Vector2i] = []
	for y in map.rows:
		for x in map.columns:
			if map.tiles[y][x] != WorldMap.Tile.GRASS and map.tiles[y][x] != WorldMap.Tile.DRY_GRASS:
				continue
			var near_water := false
			for offset in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
				if WorldMap.is_water_tile(
						map.get_tile(x + offset.x, y + offset.y)):
					near_water = true
					break
			if near_water:
				candidates.append(Vector2i(x, y))
	for cell in candidates:
		if random.randf() < 0.5 and _can_plant(map, cell):
			map.set_tile(cell.x, cell.y, WorldMap.Tile.FOREST)


## Посадить лес, если можно (обёртка, которая не ломается на защищённых тайлах).
func _can_plant_and_set(map: WorldMap, cell: Vector2i) -> void:
	if _can_plant(map, cell):
		map.set_tile(cell.x, cell.y, WorldMap.Tile.FOREST)

## Лес не растёт внутри буфера вокруг стен замка.
func _can_plant(map: WorldMap, cell: Vector2i) -> bool:
	if not _in_bounds(map, cell):
		return false
	var tile: int = map.get_tile(cell.x, cell.y)
	if tile in PROTECTED:
		return false
	if map.castle_wall_buffer_cells().has(cell):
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
