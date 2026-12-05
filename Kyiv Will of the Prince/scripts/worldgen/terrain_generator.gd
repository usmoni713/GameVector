class_name TerrainGenerator
extends RefCounted
## Подсистема 1: рельеф. Высота (фрактальный симплекс, 3 октавы) и влага
## определяют базовые тайлы: песок/трава/сухая трава/земля/редкий лес.
## Заполняет map.elevation / map.moisture (0..1), map.highland_cells
## (возвышенности); водоёмы и берега создаёт RiverGenerator.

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
			tile_row[x] = _tile_for(
					e, m, woods_noise.get_noise_2d(float(x), float(y)))
			if e > HIGHLAND_LEVEL:
				map.highland_cells.append(cell)
		map.elevation[y] = elev_row
		map.moisture[y] = wet_row
		map.tiles[y] = tile_row

func _elevation_at(map: WorldMap, cell: Vector2i) -> float:
	if map.elevation.size() == 0 or cell.y >= map.elevation.size():
		return 0.5
	var row: Array = map.elevation[cell.y]
	if cell.x >= row.size():
		return 0.5
	return float(row[cell.x])


func _tile_for(e: float, m: float, woods: float) -> int:
	# Воду создаёт RiverGenerator отдельными озёрами и руслами.
	# Значения высоты ниже прежнего уровня воды становятся влажной травой.
	if e < BEACH_LEVEL:
		return WorldMap.Tile.SAND
	if woods > FOREST_LEVEL:
		return WorldMap.Tile.FOREST
	if m < DRY_LEVEL:
		return WorldMap.Tile.DRY_GRASS
	if m > WET_LEVEL:
		return WorldMap.Tile.DIRT
	return WorldMap.Tile.GRASS
