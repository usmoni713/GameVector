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
			elev_row[x] = e
			wet_row[x] = m
			tile_row[x] = _tile_for(e, m, woods_noise.get_noise_2d(float(x), float(y)))
			if e > HIGHLAND_LEVEL:
				map.highland_cells.append(Vector2i(x, y))
			if e < WATER_LEVEL:
				water_cells.append(Vector2i(x, y))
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


func _elevation_at(map: WorldMap, cell: Vector2i) -> float:
	if map.elevation.size() == 0 or cell.y >= map.elevation.size():
		return 0.5
	var row: Array = map.elevation[cell.y]
	if cell.x >= row.size():
		return 0.5
	return float(row[cell.x])


func _tile_for(e: float, m: float, woods: float) -> int:
	if e < WATER_LEVEL:
		return WorldMap.Tile.WATER
	if e < BEACH_LEVEL:
		return WorldMap.Tile.SAND
	if woods > FOREST_LEVEL:
		return WorldMap.Tile.FOREST
	if m < DRY_LEVEL:
		return WorldMap.Tile.DRY_GRASS
	if m > WET_LEVEL:
		return WorldMap.Tile.DIRT
	return WorldMap.Tile.GRASS
