class_name WorldMap
extends RefCounted
## Оркестратор процедурной генерации по ТЗ: 8 подсистем в scripts/worldgen/.
## Порядок: рельеф → реки → замки → города → леса → дороги → декор → валидация.
## Подсистемы подключаются динамически: если файла нет — работает запасная
## встроенная генерация, игра не ломается.
## Публичный API сохранён (от него зависит боевая логика): TILE_SIZE 32,
## большой замок игрока 17x13 в центре с воротами на юге, wall-функции, to_grid/to_world.

const TILE_SIZE := 32

## Габариты большого замка игрока: стены от cx-8 до cx+8 (17 клеток)
## и от cy-6 до cy+6 (13 клеток). Вся инфраструктура — внутри кольца.
## От этих констант зависят wall-функции, генератор замка и валидатор.
const CASTLE_HALF_W := 8
const CASTLE_HALF_H := 6

enum Tile {
	GRASS,
	DRY_GRASS,
	DIRT,
	SAND,
	WATER,
	FOREST,
	ROAD,
	COURTYARD,
	WALL,
	GATE,
	KEEP,
	BRIDGE,
	BUILDING,
	PALISADE,
	FIELD
}

var columns: int
var rows: int
var seed_value: int
var castle_position := Vector2i.ZERO
var tiles: Array = []
## Пропсы: {kind: String, cell: Vector2i, variant: int}
var props: Array[Dictionary] = []
## Клетки ворот (2 шт., горизонтально) — рендер ставит по ним створки.
var gate_cells: Array[Vector2i] = []
## Здания: {kind: String, cell: Vector2i (лево-верх), w, h, roof: String}
var buildings: Array[Dictionary] = []
## Башни: {cell: Vector2i (лево-верх), kind: "round_stone"/"square_wood"}
var towers: Array[Dictionary] = []
## Реки: массив рек, каждая — Array[Vector2i] клеток русла по течению.
var rivers: Array = []
## Все клетки воды (реки + озёра) для быстрого доступа.
var river_cells: Array[Vector2i] = []
## Возвышенности (elevation > 0.7) — хвойный лес, камни, вид валидатора.
var highland_cells: Array[Vector2i] = []
## Города: {name: String, cell: Vector2i (центр), layout: String}
var cities: Array[Dictionary] = []
## Отчёт валидатора карты.
var validation_log: Array[String] = []
## Рельеф и влага (0..1) — результат TerrainGenerator.
var elevation: Array = []
var moisture: Array = []
## Прямоугольники, занятые структурами (замки, города) — для взаимных отступов.
var reserved_rects: Array[Rect2i] = []


func generate(p_columns: int, p_rows: int, p_seed: int = 0) -> void:
	columns = p_columns
	rows = p_rows
	seed_value = p_seed if p_seed != 0 else randi()
	castle_position = Vector2i(columns / 2, rows / 2)
	props.clear()
	gate_cells.clear()
	buildings.clear()
	towers.clear()
	rivers.clear()
	river_cells.clear()
	highland_cells.clear()
	cities.clear()
	validation_log.clear()
	elevation.clear()
	moisture.clear()
	reserved_rects.clear()

	var random := RandomNumberGenerator.new()
	random.seed = seed_value

	if not _run_subsystems(random):
		_legacy_generate(random)
	# Отчёт валидатора в консоль (живой журнал генерации).
	for message in validation_log:
		print("WorldGen: ", message)


## Запуск подсистем по порядку ТЗ. false — если ключевых нет, уходим в запасную.
func _run_subsystems(random: RandomNumberGenerator) -> bool:
	var terrain_script := load("res://scripts/worldgen/terrain_generator.gd")
	var river_script := load("res://scripts/worldgen/river_generator.gd")
	var castle_script := load("res://scripts/worldgen/castle_generator.gd")
	var city_script := load("res://scripts/worldgen/city_generator.gd")
	var forest_script := load("res://scripts/worldgen/forest_generator.gd")
	var road_script := load("res://scripts/worldgen/road_generator.gd")
	var decoration_script := load("res://scripts/worldgen/decoration_generator.gd")
	var validator_script := load("res://scripts/worldgen/map_validator.gd")
	if terrain_script == null or river_script == null or castle_script == null:
		return false
	# 1. Рельеф (elevation/moisture, базовые тайлы, озёра, возвышенности).
	var terrain = terrain_script.new()
	terrain.generate(self, random)
	# 2. Реки: исток → течение по рельефу → устье, притоки, берега.
	var river_gen = river_script.new()
	river_gen.generate(self, random)
	# 3. Замки: игрок (геометрия фиксирована) + 1–3 окружающих.
	var castles = castle_script.new()
	castles.generate(self, random)
	# 4. Города: площади, кварталы, рынки, храмы (2–4 поселения).
	if city_script != null:
		var cities_gen = city_script.new()
		cities_gen.generate(self, random)
	# 5. Леса: массивы неправильной формы, рощи, поляны, береговой лес.
	if forest_script != null:
		var forest = forest_script.new()
		forest.generate(self, random)
	# 6. Дороги: главные/второстепенные/тропинки + мосты через реки.
	if road_script != null:
		var roads = road_script.new()
		roads.generate(self, random)
	# 7. Декор: камни, кусты, поля, придорожные лагеря.
	if decoration_script != null:
		var decorations = decoration_script.new()
		decorations.generate(self, random)
	else:
		_legacy_props(random)
	# 8. Валидатор: проходы, мосты, целостность замка.
	if validator_script != null:
		var validator = validator_script.new()
		validator.generate(self, random)
		# Валидатор пишет находки прямо в map.validation_log.
	return true


## ---------- Запасная генерация (если подсистемы ещё не готовы) ----------

func _legacy_generate(random: RandomNumberGenerator) -> void:
	var elevation_noise := FastNoiseLite.new()
	elevation_noise.seed = seed_value
	elevation_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	elevation_noise.frequency = 0.05
	var moisture_noise := FastNoiseLite.new()
	moisture_noise.seed = seed_value + 101
	moisture_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	moisture_noise.frequency = 0.09
	var woods_noise := FastNoiseLite.new()
	woods_noise.seed = seed_value + 202
	woods_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	woods_noise.frequency = 0.075
	tiles.resize(rows)
	for y in rows:
		var row: Array = []
		row.resize(columns)
		for x in columns:
			row[x] = _legacy_terrain_at(x, y, elevation_noise, moisture_noise, woods_noise)
		tiles[y] = row
	_legacy_castle()
	_legacy_props(random)


func _legacy_terrain_at(x: int, y: int, elevation_noise: FastNoiseLite,
		moisture_noise: FastNoiseLite, woods_noise: FastNoiseLite) -> int:
	var elev := elevation_noise.get_noise_2d(float(x), float(y))
	if elev < -0.46:
		return Tile.WATER
	if elev < -0.34:
		return Tile.SAND
	if woods_noise.get_noise_2d(float(x), float(y)) > 0.34:
		return Tile.FOREST
	var wet := moisture_noise.get_noise_2d(float(x), float(y))
	if wet > 0.42:
		return Tile.DIRT
	if wet < -0.52:
		return Tile.DRY_GRASS
	return Tile.GRASS


func _legacy_castle() -> void:
	var cx := castle_position.x
	var cy := castle_position.y
	for y in range(cy - 6, cy + 7):
		for x in range(cx - 6, cx + 7):
			if x >= 0 and y >= 0 and x < columns and y < rows:
				tiles[y][x] = Tile.GRASS
	for x in range(cx - 4, cx + 5):
		tiles[cy - 3][x] = Tile.WALL
		tiles[cy + 3][x] = Tile.WALL
	for y in range(cy - 3, cy + 4):
		tiles[y][cx - 4] = Tile.WALL
		tiles[y][cx + 4] = Tile.WALL
	for y in range(cy - 2, cy + 3):
		for x in range(cx - 3, cx + 4):
			tiles[y][x] = Tile.COURTYARD
	for y in range(cy - 2, cy):
		for x in range(cx - 1, cx + 1):
			tiles[y][x] = Tile.KEEP
	tiles[cy + 3][cx - 1] = Tile.GATE
	tiles[cy + 3][cx] = Tile.GATE
	gate_cells = [Vector2i(cx - 1, cy + 3), Vector2i(cx, cy + 3)]
	for y in range(cy + 4, rows):
		tiles[y][cx - 1] = Tile.ROAD
		tiles[y][cx] = Tile.ROAD
	for corner in [Vector2i(cx - 4, cy - 3), Vector2i(cx + 4, cy - 3),
			Vector2i(cx - 4, cy + 3), Vector2i(cx + 4, cy + 3)]:
		towers.append({"cell": corner, "kind": "round_stone"})
	buildings.append({"kind": "keep", "cell": Vector2i(cx - 1, cy - 2),
			"w": 2, "h": 2, "roof": "slate"})


func _legacy_props(random: RandomNumberGenerator) -> void:
	for y in rows:
		for x in columns:
			var tile: int = tiles[y][x]
			var cell := Vector2i(x, y)
			match tile:
				Tile.FOREST:
					var roll := random.randf()
					if roll < 0.7:
						props.append({"kind": "tree/oak", "cell": cell,
								"variant": random.randi_range(0, 2)})
					elif roll < 0.85:
						props.append({"kind": "tree/pine", "cell": cell,
								"variant": random.randi_range(0, 1)})
					elif roll < 0.9:
						props.append({"kind": "tree/small", "cell": cell,
								"variant": random.randi_range(0, 1)})
					elif roll < 0.94:
						props.append({"kind": "bush", "cell": cell,
								"variant": random.randi_range(0, 2)})
				Tile.GRASS, Tile.DRY_GRASS, Tile.DIRT:
					var grass_roll := random.randf()
					if grass_roll < 0.012:
						props.append({"kind": "rock", "cell": cell, "variant": random.randi_range(0, 2)})
					elif grass_roll < 0.03:
						props.append({"kind": "bush", "cell": cell, "variant": random.randi_range(0, 2)})
					elif grass_roll < 0.033:
						props.append({"kind": "stump", "cell": cell, "variant": 0})
					elif grass_roll < 0.036:
						props.append({"kind": "tree/small", "cell": cell, "variant": random.randi_range(0, 1)})
				Tile.SAND:
					if random.randf() < 0.05:
						props.append({"kind": "rock", "cell": cell, "variant": random.randi_range(0, 2)})


## ---------- Публичный API (зависимости боевой логики) ----------

func get_tile(x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= columns or y >= rows:
		return Tile.WATER
	return tiles[y][x]


func set_tile(x: int, y: int, tile: int) -> void:
	if x >= 0 and y >= 0 and x < columns and y < rows:
		tiles[y][x] = tile


func to_grid(world_position: Vector2) -> Vector2i:
	return Vector2i(
		floori(world_position.x / TILE_SIZE),
		floori(world_position.y / TILE_SIZE)
	)


func to_world(grid_position: Vector2i) -> Vector2:
	return Vector2(
		grid_position.x * TILE_SIZE + TILE_SIZE * 0.5,
		grid_position.y * TILE_SIZE + TILE_SIZE * 0.5
	)


func is_buildable(grid_position: Vector2i) -> bool:
	if grid_position.x < 0 or grid_position.y < 0 or grid_position.x >= columns or grid_position.y >= rows:
		return false
	var tile := get_tile(grid_position.x, grid_position.y)
	return tile == Tile.GRASS or tile == Tile.DRY_GRASS or tile == Tile.DIRT


## ---------- Периметр стен (гарнизон: подъём на башню, ходьба по стене) ----------

## Размер кольца стен в клетках.
func castle_wall_size() -> Vector2i:
	return Vector2i(CASTLE_HALF_W * 2 + 1, CASTLE_HALF_H * 2 + 1)


## Длина кольца стен в пикселях (по центр-линии кладки).
func wall_perimeter_length() -> float:
	var inset := TILE_SIZE * 0.5
	var w := float(CASTLE_HALF_W * 2 + 1) * TILE_SIZE - 2.0 * inset
	var h := float(CASTLE_HALF_H * 2 + 1) * TILE_SIZE - 2.0 * inset
	return 2.0 * (w + h)


## Точка на кольце стен; t — пиксели по периметру от верхнего левого угла
## по часовой стрелке (верх -> право -> низ -> лево).
func wall_point(t: float) -> Vector2:
	var inset := TILE_SIZE * 0.5
	var origin := Vector2((castle_position.x - CASTLE_HALF_W) * TILE_SIZE + inset,
			(castle_position.y - CASTLE_HALF_H) * TILE_SIZE + inset)
	var w := float(CASTLE_HALF_W * 2 + 1) * TILE_SIZE - 2.0 * inset
	var h := float(CASTLE_HALF_H * 2 + 1) * TILE_SIZE - 2.0 * inset
	var ring := 2.0 * (w + h)
	var tt := fposmod(t, ring)
	if tt < w:
		return origin + Vector2(tt, 0.0)
	tt -= w
	if tt < h:
		return origin + Vector2(w, tt)
	tt -= h
	if tt < w:
		return origin + Vector2(w - tt, h)
	tt -= w
	return origin + Vector2(0.0, h - tt)


## Обратное преобразование: ближайшее значение t для мировой точки.
func wall_t(world_point: Vector2) -> float:
	var inset := TILE_SIZE * 0.5
	var origin := Vector2((castle_position.x - CASTLE_HALF_W) * TILE_SIZE + inset,
			(castle_position.y - CASTLE_HALF_H) * TILE_SIZE + inset)
	var w := float(CASTLE_HALF_W * 2 + 1) * TILE_SIZE - 2.0 * inset
	var h := float(CASTLE_HALF_H * 2 + 1) * TILE_SIZE - 2.0 * inset
	var p := world_point - origin
	var candidates := [
		clampf(p.x, 0.0, w),                        # верхняя сторона
		w + clampf(p.y, 0.0, h),                    # правая
		w + h + clampf(w - p.x, 0.0, w),            # нижняя
		2.0 * w + h + clampf(h - p.y, 0.0, h),      # левая
	]
	var best_t := 0.0
	var best_d := INF
	for candidate: float in candidates:
		var d := wall_point(candidate).distance_to(world_point)
		if d < best_d:
			best_d = d
			best_t = candidate
	return best_t


## Ближайшая точка подъёма на стены (башни замка) в мировых координатах.
func nearest_tower_world(world_point: Vector2) -> Vector2:
	var best := castle_center_world()
	var best_d := INF
	for corner in _castle_wall_corners():
		var base := to_world(corner)
		var d := base.distance_to(world_point)
		if d < best_d:
			best_d = d
			best = base
	return best


## Углы кольца стен замка игрока.
func _castle_wall_corners() -> Array[Vector2i]:
	var cx := castle_position.x
	var cy := castle_position.y
	return [
		Vector2i(cx - CASTLE_HALF_W, cy - CASTLE_HALF_H),
		Vector2i(cx + CASTLE_HALF_W, cy - CASTLE_HALF_H),
		Vector2i(cx - CASTLE_HALF_W, cy + CASTLE_HALF_H),
		Vector2i(cx + CASTLE_HALF_W, cy + CASTLE_HALF_H),
	]


## Точки подъёма на стены в мировых координатах: башни внутри кольца замка.
func climb_points_world() -> Array[Vector2]:
	var points: Array[Vector2] = []
	var ring := Rect2i(
			castle_position.x - CASTLE_HALF_W, castle_position.y - CASTLE_HALF_H,
			CASTLE_HALF_W * 2 + 1, CASTLE_HALF_H * 2 + 1)
	for tower in towers:
		var cell: Vector2i = tower["cell"]
		if ring.has_point(cell):
			points.append(to_world(cell))
	return points


## Прямоугольник замка в мировых координатах (для зон урона по замку).
func castle_rect_world() -> Rect2:
	var size := castle_wall_size()
	return Rect2(
			(castle_position.x - CASTLE_HALF_W) * TILE_SIZE,
			(castle_position.y - CASTLE_HALF_H) * TILE_SIZE,
			size.x * TILE_SIZE, size.y * TILE_SIZE)


func castle_center_world() -> Vector2:
	return to_world(castle_position)


## ---------- Поиск пути (BFS по сетке, обход стен/воды) ----------

## Проходима ли клетка для наземного движения (стены — только через ворота).
func is_cell_passable(cell: Vector2i, p_gate_open: bool = true) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= columns or cell.y >= rows:
		return false
	var tile: int = tiles[cell.y][cell.x]
	if tile == Tile.WATER or tile == Tile.KEEP or tile == Tile.BUILDING \
			or tile == Tile.PALISADE or tile == Tile.WALL:
		return false
	if tile == Tile.GATE:
		return p_gate_open
	return true


## Кратчайший путь по клеткам (исключая старт, включая цель) в мировых
## координатах. Пустой массив — пути нет (цель за сплошной стеной).
func find_path(from_cell: Vector2i, to_cell: Vector2i, p_gate_open: bool = true) -> PackedVector2Array:
	var path := PackedVector2Array()
	var goal := to_cell
	if not is_cell_passable(goal, p_gate_open):
		goal = _nearest_passable_cell(goal, p_gate_open)
		if goal.x < 0:
			return path
	if goal == from_cell:
		return path
	var prev := {from_cell: from_cell}
	var queue: Array[Vector2i] = [from_cell]
	var offsets := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	var expansions := 0
	while not queue.is_empty() and expansions < 7000:
		expansions += 1
		var current: Vector2i = queue.pop_front()
		if current == goal:
			var cells: Array[Vector2i] = []
			var walker := goal
			while walker != from_cell:
				cells.append(walker)
				walker = prev[walker]
			cells.reverse()
			for cell in cells:
				path.append(to_world(cell))
			return path
		for offset: Vector2i in offsets:
			var next_cell: Vector2i = current + offset
			if prev.has(next_cell) or not is_cell_passable(next_cell, p_gate_open):
				continue
			prev[next_cell] = current
			queue.append(next_cell)
	return path


## Ближайшая проходимая клетка к заданной (спираль до радиуса 3).
func _nearest_passable_cell(cell: Vector2i, p_gate_open: bool) -> Vector2i:
	for radius in 4:
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var candidate := Vector2i(cell.x + dx, cell.y + dy)
				if is_cell_passable(candidate, p_gate_open):
					return candidate
	return Vector2i(-1, -1)
