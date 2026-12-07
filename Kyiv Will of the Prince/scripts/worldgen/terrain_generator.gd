class_name TerrainGenerator
extends RefCounted
## Подсистема 1: рельеф. Высота (фрактальный симплекс, 3 октавы) и влага
## определяют базовые тайлы: вода/песок/трава/сухая трава/земля/редкий лес.
## Заполняет map.elevation / map.moisture (0..1), map.highland_cells
## (возвышенности), ставит песчаные берега вокруг воды.

const WATER_LEVEL := 0.24     # ниже — вода
const BEACH_LEVEL := 0.31     # ниже — песчаный берег
const HIGHLAND_LEVEL := 0.82  # выше — возвышенность (хвойный лес, камни)
const DRY_LEVEL := 0.3        # влага ниже — сухая трава
const WET_LEVEL := 0.66       # влага выше — грязь/земля
const FOREST_LEVEL := 0.66    # плотность лесного шума выше — редкий лес
const EDGE_BUFFER := 2        # буфер от краёв карты: там не ставим воду
const MIN_LAKE_SIZE := 12     # водоём меньше этого — лужа, заливаем травой


func generate(map: WorldMap, _random: RandomNumberGenerator) -> void:
	var elevation_noise := FastNoiseLite.new()
	elevation_noise.seed = map.seed_value
	elevation_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	elevation_noise.frequency = 0.045
	elevation_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	elevation_noise.fractal_octaves = 3
	elevation_noise.fractal_gain = 0.5

	var moisture_noise := FastNoiseLite.new()
	moisture_noise.seed = map.seed_value + 101
	moisture_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	moisture_noise.frequency = 0.08

	var woods_noise := FastNoiseLite.new()
	woods_noise.seed = map.seed_value + 202
	woods_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	woods_noise.frequency = 0.07

	map.tiles.resize(map.rows)  # ряды тайлов (индексирование tiles[y] = ряд)
	map.elevation.resize(map.rows)
	map.moisture.resize(map.rows)
	var water_cells: Array[Vector2i] = []
	var castle_water_exclusion: Dictionary = map.castle_wall_buffer_cells()
	for y in map.rows:
		var elev_row: Array = []
		elev_row.resize(map.columns)
		var wet_row: Array = []
		wet_row.resize(map.columns)
		var tile_row: Array = []
		tile_row.resize(map.columns)
		for x in map.columns:
			var e := 0.5 + 0.5 * elevation_noise.get_noise_2d(float(x), float(y))
			var m := 0.5 + 0.5 * moisture_noise.get_noise_2d(float(x), float(y))
			var cell := Vector2i(x, y)
			elev_row[x] = e
			wet_row[x] = m
			tile_row[x] = _tile_for(e, m, woods_noise.get_noise_2d(float(x), float(y)),
					castle_water_exclusion.has(cell))
			if e > HIGHLAND_LEVEL:
				map.highland_cells.append(cell)
			if tile_row[x] == WorldMap.Tile.WATER:
				water_cells.append(cell)
		map.elevation[y] = elev_row
		map.moisture[y] = wet_row
		map.tiles[y] = tile_row
	# Берега: суша рядом с водой становится песком (лёгкая пляжная кайма).
	for cell in water_cells:
		for offset in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
			var n: Vector2i = cell + offset
			if n.x < 0 or n.y < 0 or n.x >= map.columns or n.y >= map.rows:
				continue
			var tile: int = map.tiles[n.y][n.x]
			if tile != WorldMap.Tile.WATER and _elevation_at(map, n) < BEACH_LEVEL + 0.06:
				if tile == WorldMap.Tile.GRASS or tile == WorldMap.Tile.DRY_GRASS \
						or tile == WorldMap.Tile.DIRT or tile == WorldMap.Tile.FOREST:
					map.tiles[n.y][n.x] = WorldMap.Tile.SAND
	# Края карты — суша, не вода: убираем водяные блоки у краёв.
	_clear_edges_from_water(map)
	# Мелкие лужи удаляем, остаются только средние озёра.
	_remove_small_lakes(map)
	_collect_lakes(map)
	# Пересчитываем песчаные берега вокруг оставшейся воды.
	_rebuild_beaches(map)


func _elevation_at(map: WorldMap, cell: Vector2i) -> float:
	if map.elevation.size() == 0 or cell.y >= map.elevation.size():
		return 0.5
	var row: Array = map.elevation[cell.y]
	if cell.x >= row.size():
		return 0.5
	return float(row[cell.x])


func _tile_for(e: float, m: float, woods: float, water_blocked: bool = false) -> int:
	if e < WATER_LEVEL:
		return WorldMap.Tile.GRASS if water_blocked else WorldMap.Tile.WATER
	if e < BEACH_LEVEL:
		return WorldMap.Tile.SAND
	if woods > FOREST_LEVEL:
		return WorldMap.Tile.FOREST
	if m < DRY_LEVEL:
		return WorldMap.Tile.DRY_GRASS
	if m > WET_LEVEL:
		return WorldMap.Tile.DIRT
	return WorldMap.Tile.GRASS


## ---------- Новое: контроль краёв карты и размера озёр ----------

func _in_bounds(map: WorldMap, cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < map.columns and cell.y < map.rows

## Заменяет воду у краёв карты (в буфере EDGE_BUFFER) на траву, чтобы по краям
## не было сплошных водных блоков.
func _clear_edges_from_water(map: WorldMap) -> void:
	for y in map.rows:
		for x in map.columns:
			if map.get_tile(x, y) != WorldMap.Tile.WATER:
				continue
			var dist_to_edge := mini(mini(x, y), mini(map.columns - 1 - x, map.rows - 1 - y))
			if dist_to_edge < EDGE_BUFFER:
				map.set_tile(x, y, WorldMap.Tile.GRASS)

## Flood-fill одной компоненты воды. Возвращает список клеток компоненты.
func _flood_fill_water(map: WorldMap, start: Vector2i, visited: Dictionary) -> Array[Vector2i]:
	var component: Array[Vector2i] = []
	var queue: Array[Vector2i] = [start]
	visited[start] = true
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		component.append(cell)
		for offset in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
			var n: Vector2i = cell + offset
			if not _in_bounds(map, n):
				continue
			if visited.has(n):
				continue
			if map.get_tile(n.x, n.y) == WorldMap.Tile.WATER:
				visited[n] = true
				queue.append(n)
	return component

## Удаляет мелкие водоёмы (меньше MIN_LAKE_SIZE клеток), заполняя их травой.
## Крупные озёра остаются — так формируются средние озёра без рандомных луж.
func _remove_small_lakes(map: WorldMap) -> void:
	var visited: Dictionary = {}
	for y in map.rows:
		for x in map.columns:
			var cell := Vector2i(x, y)
			if map.get_tile(x, y) != WorldMap.Tile.WATER or visited.has(cell):
				continue
			var component := _flood_fill_water(map, cell, visited)
			if component.size() < MIN_LAKE_SIZE:
				for c in component:
					map.set_tile(c.x, c.y, WorldMap.Tile.GRASS)

## Перестраивает песчаные берега вокруг всей оставшейся воды (озёра + реки).
func _collect_lakes(map: WorldMap) -> void:
	var visited: Dictionary = {}
	var components: Array[Array] = []
	for y in map.rows:
		for x in map.columns:
			var cell := Vector2i(x, y)
			if map.get_tile(x, y) != WorldMap.Tile.WATER or visited.has(cell):
				continue
			var component := _flood_fill_water(map, cell, visited)
			if component.size() >= MIN_LAKE_SIZE:
				components.append(component)
	components.sort_custom(func(a: Array, b: Array) -> bool:
		return a.size() > b.size())

	map.lakes.clear()
	var water_limit := int(float(map.columns * map.rows) * 0.15)
	var accepted_cells := 0
	for component in components:
		if map.lakes.size() >= 3 \
				or accepted_cells + component.size() > water_limit:
			for cell: Vector2i in component:
				map.set_tile(cell.x, cell.y, WorldMap.Tile.GRASS)
			continue
		map.lakes.append(component)
		accepted_cells += component.size()

	if map.lakes.is_empty():
		var exclusion: Dictionary = map.castle_wall_buffer_cells()
		for y in range(2, map.rows - 5):
			var found := false
			for x in range(2, map.columns - 5):
				var lake_cells: Array[Vector2i] = []
				for dy in 3:
					for dx in 4:
						var cell := Vector2i(x + dx, y + dy)
						if exclusion.has(cell) \
								or map.get_tile(cell.x, cell.y) != WorldMap.Tile.GRASS:
							lake_cells.clear()
							break
						lake_cells.append(cell)
					if lake_cells.is_empty():
						break
				if lake_cells.size() != 12:
					continue
				for cell in lake_cells:
					map.set_tile(cell.x, cell.y, WorldMap.Tile.WATER)
				map.lakes.append(lake_cells)
				found = true
				break
			if found:
				break


func _rebuild_beaches(map: WorldMap) -> void:
	var water_cells: Array[Vector2i] = []
	for y in map.rows:
		for x in map.columns:
			if map.get_tile(x, y) == WorldMap.Tile.WATER:
				water_cells.append(Vector2i(x, y))
	for cell in water_cells:
		for offset in [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]:
			var n: Vector2i = cell + offset
			if n.x < 0 or n.y < 0 or n.x >= map.columns or n.y >= map.rows:
				continue
			var tile: int = map.tiles[n.y][n.x]
			if tile != WorldMap.Tile.WATER and _elevation_at(map, n) < BEACH_LEVEL + 0.06:
				if tile == WorldMap.Tile.GRASS or tile == WorldMap.Tile.DRY_GRASS \
						or tile == WorldMap.Tile.DIRT or tile == WorldMap.Tile.FOREST:
					map.tiles[n.y][n.x] = WorldMap.Tile.SAND
