class_name WorldMap
extends RefCounted
## Оркестратор процедурной генерации: замок игрока среди природного ландшафта.
## Порядок: рельеф → реки → замок → леса → дороги → декор → валидация.
## Подсистемы подключаются динамически: если файла нет — работает запасная
## встроенная генерация, игра не ломается.
## Публичный API сохранён (от него зависит боевая логика): TILE_SIZE 32,
## процедурный замок игрока с воротами на юге, wall-функции, to_grid/to_world.

signal fortifications_changed

const TILE_SIZE := 32
const NAV_CELL_SIZE := 8
const NAV_CELLS_PER_TILE := 4
const NAVIGATION_PATH_CLEARANCE_RADIUS := 12.0
const NAVIGATION_DEFAULT_WALL_THICKNESS := TILE_SIZE * 0.75
const NAVIGATION_DEFAULT_TOWER_RADIUS := TILE_SIZE * 1.6

## Ограничения размеров замка в клетках; фактическая форма и площадь меняются.
const CASTLE_MIN_AREA_CELLS := 2300
const CASTLE_MAX_AREA_CELLS := 2800
## Запретная для воды и деревьев зона вокруг замка — 8 клеток от стен.
const CASTLE_WALL_CLEARANCE_CELLS := 8
## Максимальные полуразмеры контура (сохраняют совместимость со старым API).
const CASTLE_HALF_W := 40
const CASTLE_HALF_H := 28
const CASTLE_SHAPES := ["pentagon", "square", "rectangle", "hexagon", "octagon"]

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
	FIELD,
	SHALLOW_WATER,
	DEEP_WATER,
}

enum NavigationStatus {
	FREE,
	WALL,
	WATER,
	GATE,
	STRUCTURE,
	OUTSIDE,
	DEEP_WATER,
}

var columns: int
var rows: int
var seed_value: int
var castle_position := Vector2i.ZERO
var castle_shape := "pentagon"
var castle_area_cells := 0
var castle_target_area_cells := 0
var _castle_vertices: Array[Vector2i] = []
var _castle_contains_cache: Dictionary = {}
var _castle_wall_buffer: Dictionary = {}
var tiles: Array = []
var _path_grids: Dictionary = {}
var _navigation_status := PackedByteArray()
var _navigation_weight := PackedFloat32Array()
var navigation_revision := 0
var temporarily_blocked_bridge_cells: Dictionary = {}
var _wall_climb_cells: Array[Vector2i] = []
var _wall_climb_cells_cached := false
var _tower_climb_cells: Array[Vector2i] = []
var _tower_climb_cells_cached := false
## Пропсы: {kind: String, cell: Vector2i, variant: int}
var props: Array[Dictionary] = []
## Свободная центральная площадь внутри замка.
var castle_plaza_cells: Dictionary = {}
## Каменная часть площади вокруг фонтана; остальная площадь — утоптанная земля.
var castle_plaza_paved_cells: Dictionary = {}
## Клетки кольцевой и внутренних городских дорог.
var castle_road_cells: Dictionary = {}
var castle_ring_road_cells: Dictionary = {}
## Районы замка: {id, kind, bounds: Rect2i}.
var castle_districts: Array[Dictionary] = []
## Клетки главных ворот — сохранены для старых игровых систем и навигации.
var gate_cells: Array[Vector2i] = []
## Клетки внутренних ворот основного gatehouse.
var inner_gate_cells: Array[Vector2i] = []
var gates_open := true
## Здания используют sprite_key атласа; жилые дополнительно хранят roof и sprite_shape.
var buildings: Array[Dictionary] = []
## Башни: cell для клеточной навигации, world_position для точного рендера.
var towers: Array[Dictionary] = []
## Геометрические отрезки стен в мировых координатах.
var wall_segments: Array[Dictionary] = []
var wall_geometry_cells: Dictionary = {}
## Gatehouse-проёмы; содержат мировые позиции, клетки навигации, уровень и HP.
var fortification_gatehouses: Array[Dictionary] = []
var fortification_level := 1
## Реки: массив рек, каждая — Array[Vector2i] клеток русла по течению.
var rivers: Array = []
## Компоненты озёр, каждая — Array[Vector2i].
var lakes: Array = []
## Все клетки воды (реки + озёра) для быстрого доступа.
var river_cells: Array[Vector2i] = []
## Глубина каждого русла соответствует индексу в rivers.
var river_depths: Array[int] = []
## Возвышенности (elevation > 0.7) — хвойный лес, камни, вид валидатора.
var highland_cells: Array[Vector2i] = []
## Город замка: {name, cell, layout, shape, area}.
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
	_invalidate_navigation()
	temporarily_blocked_bridge_cells.clear()
	castle_position = Vector2i(columns / 2, rows / 2)
	_castle_vertices.clear()
	_castle_contains_cache.clear()
	_wall_climb_cells.clear()
	_wall_climb_cells_cached = false
	_tower_climb_cells.clear()
	_tower_climb_cells_cached = false
	props.clear()
	castle_plaza_cells.clear()
	castle_plaza_paved_cells.clear()
	castle_road_cells.clear()
	castle_ring_road_cells.clear()
	castle_districts.clear()
	gate_cells.clear()
	inner_gate_cells.clear()
	gates_open = true
	buildings.clear()
	towers.clear()
	wall_segments.clear()
	wall_geometry_cells.clear()
	fortification_gatehouses.clear()
	fortification_level = 1
	rivers.clear()
	river_depths.clear()
	lakes.clear()
	river_cells.clear()
	highland_cells.clear()
	cities.clear()
	validation_log.clear()
	elevation.clear()
	moisture.clear()
	reserved_rects.clear()
	_castle_wall_buffer.clear()

	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	_configure_castle_shape(random)

	if not _run_subsystems(random):
		_legacy_generate(random)
	# Отчёт валидатора в консоль (живой журнал генерации).
	for message in validation_log:
		print("WorldGen: ", message)


func prepare_navigation() -> void:
	_ensure_navigation_status()
	wall_climb_cells()
	tower_climb_cells()
	for nav_mode in range(4):
		prepare_navigation_mode(nav_mode)


func prepare_navigation_mode(nav_mode: int) -> void:
	if nav_mode < 0 or nav_mode >= 4:
		push_error("WorldMap: invalid navigation mode %d" % nav_mode)
		return
	_ensure_navigation_status()
	wall_climb_cells()
	tower_climb_cells()
	var gate_open := nav_mode >= 2
	var allow_water := nav_mode % 2 == 1
	_path_grid(gate_open, allow_water)


## Запуск подсистем по порядку ТЗ. false — если ключевых нет, уходим в запасную.
func _run_subsystems(random: RandomNumberGenerator) -> bool:
	var terrain_script := load("res://scripts/worldgen/terrain_generator.gd")
	var river_script := load("res://scripts/worldgen/river_generator.gd")
	var castle_script := load("res://scripts/worldgen/castle_generator.gd")
	var forest_script := load("res://scripts/worldgen/forest_generator.gd")
	var road_script := load("res://scripts/worldgen/road_generator.gd")
	var decoration_script := load("res://scripts/worldgen/decoration_generator.gd")
	var validator_script := load("res://scripts/worldgen/map_validator.gd")
	if terrain_script == null or river_script == null or castle_script == null:
		return false
	# 1. Рельеф (elevation/moisture, базовые тайлы, озёра, возвышенности).
	var terrain = terrain_script.new()
	terrain.generate(self, random)
	_clear_water_near_castle()
	# 2. Реки: исток → течение по рельефу → устье, притоки, берега.
	var river_gen = river_script.new()
	river_gen.generate(self, random)
	# 3. Единственный замок игрока; внешние лагеря и поселения не создаются.
	var castles = castle_script.new()
	castles.generate(self, random)
	# 4. Леса: массивы неправильной формы, рощи, поляны, береговой лес.
	if forest_script != null:
		var forest = forest_script.new()
		forest.generate(self, random)
	# 5. Дороги: главная дорога и природные тропы с мостами через реки.
	if road_script != null:
		var roads = road_script.new()
		roads.generate(self, random)
	# 6. Декор: только элементы природного ландшафта.
	if decoration_script != null:
		var decorations = decoration_script.new()
		decorations.generate(self, random)
	else:
		_legacy_props(random)
	# 7. Валидатор: проходы, мосты, целостность замка.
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
	_clear_water_near_castle()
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


func castle_wall_buffer_cells() -> Dictionary:
	if not _castle_wall_buffer.is_empty():
		return _castle_wall_buffer
	for y in range(rows):
		for x in range(columns):
			var cell := Vector2i(x, y)
			if castle_contains_cell(cell):
				_castle_wall_buffer[cell] = true
	var radius_squared := CASTLE_WALL_CLEARANCE_CELLS * CASTLE_WALL_CLEARANCE_CELLS
	for wall_cell in castle_wall_cells():
		for dy in range(-CASTLE_WALL_CLEARANCE_CELLS,
				CASTLE_WALL_CLEARANCE_CELLS + 1):
			for dx in range(-CASTLE_WALL_CLEARANCE_CELLS,
					CASTLE_WALL_CLEARANCE_CELLS + 1):
				if dx * dx + dy * dy <= radius_squared:
					_castle_wall_buffer[wall_cell + Vector2i(dx, dy)] = true
	return _castle_wall_buffer


func _clear_water_near_castle() -> void:
	var cleared := 0
	for cell: Vector2i in castle_wall_buffer_cells():
		if cell.x < 0 or cell.y < 0 or cell.x >= columns or cell.y >= rows:
			continue
		if is_water_tile(get_tile(cell.x, cell.y)):
			set_tile(cell.x, cell.y, Tile.GRASS)
			cleared += 1
	if cleared > 0:
		validation_log.append("Замок: удалено клеток воды в защитной зоне — %d" % cleared)


func _legacy_castle() -> void:
	var bounds := castle_cell_bounds()
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var cell := Vector2i(x, y)
			if castle_contains_cell(cell):
				set_tile(x, y, Tile.COURTYARD)
	for cell in castle_wall_cells():
		set_tile(cell.x, cell.y, Tile.WALL)
	gate_cells = castle_gate_cells()
	for cell in gate_cells:
		set_tile(cell.x, cell.y, Tile.GATE)
	var chapel_cell := Vector2i(castle_position.x - 5, castle_position.y - 4)
	for offset in [
			Vector2i(0, 1), Vector2i(0, 2),
			Vector2i(1, 0), Vector2i(1, 1), Vector2i(1, 2), Vector2i(1, 3),
			Vector2i(2, 0), Vector2i(2, 1), Vector2i(2, 2), Vector2i(2, 3),
			Vector2i(3, 1), Vector2i(3, 2)]:
		set_tile(chapel_cell.x + offset.x, chapel_cell.y + offset.y, Tile.BUILDING)
	buildings.append({"kind": "chapel", "cell": chapel_cell,
			"w": 4, "h": 4, "district": "castle",
			"sprite_key": "civic/chapel/slate",
			"door_cell": chapel_cell + Vector2i(1, 4)})
	var warehouse_cell := Vector2i(castle_position.x + 5, castle_position.y - 2)
	for y in range(3):
		for x in range(5):
			set_tile(warehouse_cell.x + x, warehouse_cell.y + y, Tile.BUILDING)
	buildings.append({"kind": "warehouse", "cell": warehouse_cell,
			"w": 5, "h": 3, "district": "castle",
			"sprite_key": "warehouse/food/full",
			"door_cell": warehouse_cell + Vector2i(2, 3)})
	for y in range(gate_cells[0].y + 1, rows):
		for gate_cell in gate_cells:
			set_tile(gate_cell.x, y, Tile.ROAD)
	for corner in castle_wall_vertices():
		towers.append({
			"cell": corner,
			"kind": "round_stone",
			"size": "large",
			"level": 2,
			"material_tier": 2,
		})


func _legacy_props(random: RandomNumberGenerator) -> void:
	var tree_exclusion := castle_wall_buffer_cells()
	for y in rows:
		for x in columns:
			var tile: int = tiles[y][x]
			var cell := Vector2i(x, y)
			if tree_exclusion.has(cell):
				if tile == Tile.FOREST:
					set_tile(x, y, Tile.GRASS)
				continue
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
						continue
					elif grass_roll < 0.03:
						props.append({"kind": "bush", "cell": cell, "variant": random.randi_range(0, 2)})
					elif grass_roll < 0.033:
						props.append({"kind": "stump", "cell": cell, "variant": 0})
					elif grass_roll < 0.036:
						props.append({"kind": "tree/small", "cell": cell, "variant": random.randi_range(0, 1)})


func _configure_castle_shape(random: RandomNumberGenerator) -> void:
	castle_shape = CASTLE_SHAPES[random.randi_range(0, CASTLE_SHAPES.size() - 1)]
	var variant := random.randi_range(0, 1) if castle_shape == "pentagon" else 0
	var aspect := 1.0
	var area_ratio := 1.0
	match castle_shape:
		"rectangle":
			aspect = random.randf_range(1.15, 1.55)
		"pentagon":
			aspect = random.randf_range(1.25, 1.5)
			area_ratio = 0.77
		"hexagon":
			aspect = random.randf_range(1.15, 1.45)
			area_ratio = 0.84
		"octagon":
			aspect = random.randf_range(1.15, 1.45)
			area_ratio = 0.95
	var max_half_w := mini(CASTLE_HALF_W, (columns - 3) / 2)
	var max_half_h := mini(CASTLE_HALF_H, (rows - 3) / 2)
	var max_area: int
	if castle_shape == "square":
		var max_half_side := mini(max_half_w, max_half_h)
		max_area = _polygon_area_cells(_castle_polygon_for_dimensions(
				max_half_side, max_half_side, variant))
	else:
		max_area = _polygon_area_cells(_castle_polygon_for_dimensions(
				max_half_w, max_half_h, variant))
	var target_min := mini(CASTLE_MIN_AREA_CELLS + 100, max_area)
	var target_max := mini(CASTLE_MAX_AREA_CELLS - 100, max_area)
	castle_target_area_cells = random.randi_range(target_min, target_max)
	var target_bounds_area := float(castle_target_area_cells) / area_ratio
	var half_w := clampi(roundi(sqrt(target_bounds_area * aspect) * 0.5),
			12, max_half_w)
	var half_h := clampi(roundi(sqrt(target_bounds_area / aspect) * 0.5),
			12, max_half_h)
	var vertices := _castle_polygon_for_dimensions(half_w, half_h, variant)
	var area := _polygon_area_cells(vertices)
	var attempts := 0
	while area < castle_target_area_cells and attempts < 100:
		if castle_shape == "square" \
				and half_w < max_half_w and half_h < max_half_h:
			half_w += 1
			half_h += 1
		elif float(half_w) / float(half_h) < aspect and half_w < max_half_w:
			half_w += 1
		elif half_h < max_half_h:
			half_h += 1
		elif half_w < max_half_w:
			half_w += 1
		else:
			break
		vertices = _castle_polygon_for_dimensions(half_w, half_h, variant)
		area = _polygon_area_cells(vertices)
		attempts += 1
	if castle_shape == "square":
		var half_side := mini(maxi(half_w, half_h), mini(max_half_w, max_half_h))
		while half_side < mini(max_half_w, max_half_h) \
				and _polygon_area_cells(_castle_polygon_for_dimensions(
						half_side, half_side, variant)) < castle_target_area_cells:
			half_side += 1
		half_w = half_side
		half_h = half_side
		vertices = _castle_polygon_for_dimensions(half_w, half_h, variant)
		area = _polygon_area_cells(vertices)
	while area > CASTLE_MAX_AREA_CELLS and attempts < 200:
		if castle_shape == "square" and half_w > 12 and half_h > 12:
			half_w -= 1
			half_h -= 1
		elif float(half_w) / float(half_h) > aspect and half_w > 12:
			half_w -= 1
		elif half_h > 12:
			half_h -= 1
		elif half_w > 12:
			half_w -= 1
		else:
			break
		vertices = _castle_polygon_for_dimensions(half_w, half_h, variant)
		area = _polygon_area_cells(vertices)
		attempts += 1

	_castle_vertices = vertices
	_castle_contains_cache.clear()
	castle_area_cells = area
	if castle_area_cells < CASTLE_MIN_AREA_CELLS \
			or castle_area_cells > CASTLE_MAX_AREA_CELLS:
		push_error("Castle shape %s has invalid area %d (allowed %d-%d)" % [
				castle_shape, castle_area_cells,
				CASTLE_MIN_AREA_CELLS, CASTLE_MAX_AREA_CELLS])


func _castle_polygon_for_dimensions(half_w: int, half_h: int,
		variant: int) -> Array[Vector2i]:
	var offsets: Array[Vector2i] = []
	match castle_shape:
		"square", "rectangle":
			offsets = [
				Vector2i(-half_w, -half_h), Vector2i(half_w, -half_h),
				Vector2i(half_w, half_h), Vector2i(-half_w, half_h),
			]
		"pentagon":
			if variant == 0:
				var shoulder_y := -maxi(2, roundi(float(half_h) * 0.3))
				var lower_x := roundi(float(half_w) * 0.86)
				offsets = [
					Vector2i(0, -half_h), Vector2i(half_w, shoulder_y),
					Vector2i(lower_x, half_h), Vector2i(-lower_x, half_h),
					Vector2i(-half_w, shoulder_y),
				]
			else:
				var shoulder_x := roundi(float(half_w) * 0.72)
				var lower_x := roundi(float(half_w) * 0.8)
				var shoulder_y := -maxi(2, roundi(float(half_h) * 0.45))
				offsets = [
					Vector2i(-shoulder_x, shoulder_y), Vector2i(0, -half_h),
					Vector2i(shoulder_x, shoulder_y), Vector2i(lower_x, half_h),
					Vector2i(-lower_x, half_h),
				]
		"hexagon":
			var cut_x := maxi(2, roundi(float(half_w) * 0.32))
			offsets = [
				Vector2i(-half_w + cut_x, -half_h),
				Vector2i(half_w - cut_x, -half_h), Vector2i(half_w, 0),
				Vector2i(half_w - cut_x, half_h),
				Vector2i(-half_w + cut_x, half_h), Vector2i(-half_w, 0),
			]
		"octagon":
			var cut := maxi(2, roundi(float(mini(half_w, half_h)) * 0.35))
			offsets = [
				Vector2i(-half_w + cut, -half_h),
				Vector2i(half_w - cut, -half_h),
				Vector2i(half_w, -half_h + cut),
				Vector2i(half_w, half_h - cut),
				Vector2i(half_w - cut, half_h),
				Vector2i(-half_w + cut, half_h),
				Vector2i(-half_w, half_h - cut),
				Vector2i(-half_w, -half_h + cut),
			]
	var vertices: Array[Vector2i] = []
	for offset in offsets:
		vertices.append(castle_position + offset)
	return vertices


func _polygon_area_cells(vertices: Array[Vector2i]) -> int:
	var twice_area := 0.0
	for index in vertices.size():
		var current: Vector2i = vertices[index]
		var next: Vector2i = vertices[(index + 1) % vertices.size()]
		twice_area += float(current.x * next.y - next.x * current.y)
	return roundi(absf(twice_area) * 0.5)


## ---------- Публичный API (зависимости боевой логики) ----------

func get_tile(x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= columns or y >= rows:
		return Tile.WATER
	return tiles[y][x]


static func is_water_tile(tile: int) -> bool:
	return tile in [Tile.WATER, Tile.SHALLOW_WATER, Tile.DEEP_WATER]


func set_tile(x: int, y: int, tile: int) -> void:
	if x >= 0 and y >= 0 and x < columns and y < rows:
		if tiles[y][x] != tile:
			tiles[y][x] = tile
			_invalidate_navigation()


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


func navigation_grid(world_position: Vector2) -> Vector2i:
	return Vector2i(
		floori(world_position.x / NAV_CELL_SIZE),
		floori(world_position.y / NAV_CELL_SIZE)
	)


func navigation_world(grid_position: Vector2i) -> Vector2:
	return Vector2(
		grid_position.x * NAV_CELL_SIZE + NAV_CELL_SIZE * 0.5,
		grid_position.y * NAV_CELL_SIZE + NAV_CELL_SIZE * 0.5
	)


func navigation_size() -> Vector2i:
	return Vector2i(columns * NAV_CELLS_PER_TILE, rows * NAV_CELLS_PER_TILE)


func navigation_status_at(cell: Vector2i) -> int:
	var size := navigation_size()
	if cell.x < 0 or cell.y < 0 or cell.x >= size.x or cell.y >= size.y:
		return NavigationStatus.OUTSIDE
	_ensure_navigation_status()
	return int(_navigation_status[cell.y * size.x + cell.x])


func is_navigation_cell_passable(cell: Vector2i, p_gate_open: bool = true,
		allow_walls: bool = false, allow_water: bool = false) -> bool:
	return _navigation_status_is_passable(navigation_status_at(cell),
			p_gate_open, allow_walls, allow_water)


func is_navigation_position_passable(world_position: Vector2,
		collision_radius: float = 0.0, p_gate_open: bool = true,
		allow_walls: bool = false, allow_water: bool = false) -> bool:
	if collision_radius < 0.0:
		return false
	_ensure_navigation_status()
	var radius_offset := Vector2.ONE * collision_radius
	var first := navigation_grid(world_position - radius_offset)
	var last := navigation_grid(world_position + radius_offset)
	var size := navigation_size()
	var radius_squared := collision_radius * collision_radius
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, y)
			var status := NavigationStatus.OUTSIDE
			if x >= 0 and y >= 0 and x < size.x and y < size.y:
				status = int(_navigation_status[y * size.x + x])
			if _navigation_status_is_passable(
					status, p_gate_open, allow_walls, allow_water):
				continue
			if collision_radius == 0.0:
				return false
			var cell_min := Vector2(cell) * NAV_CELL_SIZE
			var closest := world_position.clamp(
					cell_min, cell_min + Vector2.ONE * NAV_CELL_SIZE)
			if world_position.distance_squared_to(closest) < radius_squared:
				return false
	return true


func navigation_segment_passable(start: Vector2, finish: Vector2,
		collision_radius: float = 0.0, p_gate_open: bool = true,
		allow_walls: bool = false, allow_water: bool = false) -> bool:
	var distance := start.distance_to(finish)
	var steps := maxi(1, ceili(distance / (NAV_CELL_SIZE * 0.5)))
	for step in range(steps + 1):
		var point := start.lerp(finish, float(step) / float(steps))
		if not is_navigation_position_passable(point, collision_radius,
				p_gate_open, allow_walls, allow_water):
			return false
	return true


func nearest_navigation_position(world_position: Vector2,
		collision_radius: float = 0.0, p_gate_open: bool = true,
		allow_water: bool = false) -> Vector2:
	if is_navigation_position_passable(world_position, collision_radius,
			p_gate_open, false, allow_water):
		return world_position
	var origin := navigation_grid(world_position)
	var size := navigation_size()
	for radius in range(1, 25):
		var best := Vector2(-1.0, -1.0)
		var best_distance := INF
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var candidate_cell := origin + Vector2i(dx, dy)
				if candidate_cell.x < 0 or candidate_cell.y < 0 \
						or candidate_cell.x >= size.x or candidate_cell.y >= size.y:
					continue
				var candidate := navigation_world(candidate_cell)
				if not is_navigation_position_passable(candidate,
						collision_radius, p_gate_open, false, allow_water):
					continue
				var distance := candidate.distance_squared_to(world_position)
				if distance < best_distance:
					best = candidate
					best_distance = distance
		if best.x >= 0.0:
			return best
	return Vector2(-1.0, -1.0)


func set_gate_open(open: bool) -> void:
	if gates_open == open:
		return
	gates_open = open
	_invalidate_navigation()


func set_temporary_bridges_closed(closed: bool) -> void:
	temporarily_blocked_bridge_cells.clear()
	if closed:
		for y in rows:
			for x in columns:
				if get_tile(x, y) == Tile.BRIDGE:
					temporarily_blocked_bridge_cells[Vector2i(x, y)] = true
	_invalidate_navigation()


## Вызывать после изменения массивов wall_segments, towers или buildings.
func refresh_navigation_obstacles() -> void:
	_invalidate_navigation()


func _navigation_status_is_passable(status: int, p_gate_open: bool,
		allow_walls: bool, allow_water: bool) -> bool:
	match status:
		NavigationStatus.FREE:
			return true
		NavigationStatus.WATER:
			return allow_water
		NavigationStatus.DEEP_WATER:
			return false
		NavigationStatus.GATE:
			return p_gate_open or allow_walls
		NavigationStatus.WALL:
			return allow_walls
	return false


func _invalidate_navigation() -> void:
	_navigation_status.clear()
	_navigation_weight.clear()
	_path_grids.clear()
	_wall_climb_cells.clear()
	_wall_climb_cells_cached = false
	_tower_climb_cells.clear()
	_tower_climb_cells_cached = false
	navigation_revision += 1


func _ensure_navigation_status() -> void:
	if not _navigation_status.is_empty():
		return
	var size := navigation_size()
	_navigation_status.resize(size.x * size.y)
	_navigation_weight.resize(size.x * size.y)
	_navigation_weight.fill(1.0)
	for tile_y in rows:
		for tile_x in columns:
			var status := NavigationStatus.FREE
			var weight := 1.0
			match get_tile(tile_x, tile_y):
				Tile.WALL:
					status = NavigationStatus.WALL
				Tile.WATER:
					status = NavigationStatus.WATER
					weight = 2.5
				Tile.DEEP_WATER:
					status = NavigationStatus.DEEP_WATER
				Tile.SHALLOW_WATER:
					weight = 1.5
				Tile.GATE:
					status = NavigationStatus.GATE
				Tile.KEEP, Tile.BUILDING, Tile.PALISADE:
					status = NavigationStatus.STRUCTURE
				Tile.FOREST:
					weight = 1.35
				Tile.SAND:
					weight = 1.15
				Tile.FIELD:
					weight = 1.08
			var nav_x := tile_x * NAV_CELLS_PER_TILE
			var nav_y := tile_y * NAV_CELLS_PER_TILE
			for sub_y in NAV_CELLS_PER_TILE:
				var row_offset := (nav_y + sub_y) * size.x + nav_x
				for sub_x in NAV_CELLS_PER_TILE:
					var index := row_offset + sub_x
					_navigation_status[index] = status
					_navigation_weight[index] = weight
	for building: Dictionary in buildings:
		if not bool(building.get("residence", false)):
			continue
		var visual_bounds: Variant = building.get("visual_bounds", Rect2())
		if typeof(visual_bounds) == TYPE_RECT2:
			_mark_navigation_rect(visual_bounds, NavigationStatus.STRUCTURE, size)
	_rasterize_fortification_geometry(size)
	for bridge_cell: Vector2i in temporarily_blocked_bridge_cells:
		var nav_x := bridge_cell.x * NAV_CELLS_PER_TILE
		var nav_y := bridge_cell.y * NAV_CELLS_PER_TILE
		for sub_y in NAV_CELLS_PER_TILE:
			var row_offset := (nav_y + sub_y) * size.x + nav_x
			for sub_x in NAV_CELLS_PER_TILE:
				_navigation_status[row_offset + sub_x] = NavigationStatus.DEEP_WATER


func _rasterize_fortification_geometry(size: Vector2i) -> void:
	for segment: Dictionary in wall_segments:
		var start: Vector2 = segment.get("start", Vector2.ZERO)
		var finish: Vector2 = segment.get("finish", start)
		var thickness := float(segment.get(
				"thickness", NAVIGATION_DEFAULT_WALL_THICKNESS))
		_mark_navigation_segment(start, finish, thickness * 0.5, size)

	for gatehouse: Dictionary in fortification_gatehouses:
		var width := float(gatehouse.get("width", TILE_SIZE * 1.5))
		var thickness := float(gatehouse.get(
				"thickness", NAVIGATION_DEFAULT_WALL_THICKNESS))
		var tangent: Vector2 = gatehouse.get("tangent", Vector2.RIGHT)
		for center_key in ["outer_center", "inner_center"]:
			if gatehouse.has(center_key):
				_mark_navigation_oriented_rect(gatehouse[center_key],
						tangent, width, thickness, NavigationStatus.GATE, size)

	for tower: Dictionary in towers:
		var center: Vector2 = tower.get("world_position",
				to_world(tower.get("cell", Vector2i.ZERO)))
		var kind := str(tower.get("kind", ""))
		if kind.begins_with("square"):
			var tower_size := float(tower.get("collision_size",
					NAVIGATION_DEFAULT_TOWER_RADIUS * 2.0))
			_mark_navigation_rect(Rect2(center - Vector2.ONE * tower_size * 0.5,
					Vector2.ONE * tower_size), NavigationStatus.WALL, size)
		else:
			var radius := float(tower.get("collision_radius",
					NAVIGATION_DEFAULT_TOWER_RADIUS))
			_mark_navigation_circle(center, radius, NavigationStatus.WALL, size)


func _mark_navigation_cell(cell: Vector2i, status: int, size: Vector2i) -> void:
	if cell.x < 0 or cell.y < 0 or cell.x >= size.x or cell.y >= size.y:
		return
	_navigation_status[cell.y * size.x + cell.x] = status


func _mark_navigation_rect(rect: Rect2, status: int, size: Vector2i) -> void:
	var first := navigation_grid(rect.position)
	var last := navigation_grid(rect.end)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell_rect := Rect2(Vector2(x, y) * NAV_CELL_SIZE,
					Vector2.ONE * NAV_CELL_SIZE)
			if cell_rect.intersects(rect) or rect.has_point(cell_rect.get_center()):
				_mark_navigation_cell(Vector2i(x, y), status, size)


func _mark_navigation_circle(center: Vector2, radius: float,
		status: int, size: Vector2i) -> void:
	var extent := Vector2.ONE * radius
	var first := navigation_grid(center - extent)
	var last := navigation_grid(center + extent)
	var radius_squared := radius * radius
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell_min := Vector2(x, y) * NAV_CELL_SIZE
			var closest := center.clamp(
					cell_min, cell_min + Vector2.ONE * NAV_CELL_SIZE)
			if center.distance_squared_to(closest) <= radius_squared:
				_mark_navigation_cell(Vector2i(x, y), status, size)


func _mark_navigation_segment(start: Vector2, finish: Vector2,
		half_thickness: float, size: Vector2i) -> void:
	var margin := half_thickness + NAV_CELL_SIZE * 0.707107
	var first := navigation_grid(Vector2(
			minf(start.x, finish.x) - margin,
			minf(start.y, finish.y) - margin))
	var last := navigation_grid(Vector2(
			maxf(start.x, finish.x) + margin,
			maxf(start.y, finish.y) + margin))
	var edge := finish - start
	var length_squared := edge.length_squared()
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, y)
			var center := navigation_world(cell)
			var ratio := 0.0
			if length_squared > 0.0:
				ratio = clampf((center - start).dot(edge) / length_squared, 0.0, 1.0)
			var closest := start + edge * ratio
			if center.distance_squared_to(closest) <= margin * margin:
				_mark_navigation_cell(cell, NavigationStatus.WALL, size)


func _mark_navigation_oriented_rect(center: Vector2, tangent: Vector2,
		width: float, height: float, status: int, size: Vector2i) -> void:
	var direction := tangent.normalized()
	if direction == Vector2.ZERO:
		direction = Vector2.RIGHT
	var normal := direction.rotated(PI * 0.5)
	var margin := NAV_CELL_SIZE * 0.707107
	var extent_x := absf(direction.x) * width * 0.5 \
			+ absf(normal.x) * height * 0.5 + margin
	var extent_y := absf(direction.y) * width * 0.5 \
			+ absf(normal.y) * height * 0.5 + margin
	var first := navigation_grid(center - Vector2(extent_x, extent_y))
	var last := navigation_grid(center + Vector2(extent_x, extent_y))
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell_center := navigation_world(Vector2i(x, y))
			var offset := cell_center - center
			if absf(offset.dot(direction)) <= width * 0.5 + margin \
					and absf(offset.dot(normal)) <= height * 0.5 + margin:
				_mark_navigation_cell(Vector2i(x, y), status, size)


func is_buildable(grid_position: Vector2i) -> bool:
	if grid_position.x < 0 or grid_position.y < 0 or grid_position.x >= columns or grid_position.y >= rows:
		return false
	var tile := get_tile(grid_position.x, grid_position.y)
	return tile == Tile.GRASS or tile == Tile.DRY_GRASS or tile == Tile.DIRT


## ---------- Периметр стен (гарнизон: подъём на башню, ходьба по стене) ----------

## Размер ограничивающего прямоугольника замка в клетках.
func castle_wall_size() -> Vector2i:
	return castle_cell_bounds().size


func castle_cell_bounds() -> Rect2i:
	if _castle_vertices.is_empty():
		return Rect2i(castle_position.x - CASTLE_HALF_W,
				castle_position.y - CASTLE_HALF_H,
				CASTLE_HALF_W * 2 + 1, CASTLE_HALF_H * 2 + 1)
	var min_x := _castle_vertices[0].x
	var max_x := _castle_vertices[0].x
	var min_y := _castle_vertices[0].y
	var max_y := _castle_vertices[0].y
	for vertex in _castle_vertices:
		min_x = mini(min_x, vertex.x)
		max_x = maxi(max_x, vertex.x)
		min_y = mini(min_y, vertex.y)
		max_y = maxi(max_y, vertex.y)
	return Rect2i(Vector2i(min_x, min_y),
			Vector2i(max_x - min_x + 1, max_y - min_y + 1))


func castle_wall_vertices() -> Array[Vector2i]:
	return _castle_vertices.duplicate()


## Возвращает исходный пролёт периметра под курсором или -1, если далеко от стены.
func wall_segment_index_at(world_point: Vector2,
		max_distance: float = TILE_SIZE * 0.75) -> int:
	var best_edge := -1
	var best_distance_squared := max_distance * max_distance
	for segment: Dictionary in wall_segments:
		if str(segment.get("kind", "perimeter")) != "perimeter":
			continue
		var start: Vector2 = segment["start"]
		var finish: Vector2 = segment["finish"]
		var edge := finish - start
		var ratio := clampf((world_point - start).dot(edge) / edge.length_squared(),
				0.0, 1.0)
		var distance_squared := world_point.distance_squared_to(start + edge * ratio)
		if distance_squared <= best_distance_squared:
			best_distance_squared = distance_squared
			best_edge = int(segment["edge_index"])
	return best_edge


func castle_contains_cell(cell: Vector2i) -> bool:
	if _castle_vertices.is_empty():
		return false
	if _castle_contains_cache.has(cell):
		return bool(_castle_contains_cache[cell])
	var polygon := PackedVector2Array()
	for vertex in _castle_vertices:
		polygon.append(Vector2(vertex) + Vector2(0.5, 0.5))
	var contains := Geometry2D.is_point_in_polygon(
			Vector2(cell) + Vector2(0.5, 0.5), polygon)
	_castle_contains_cache[cell] = contains
	return contains


func castle_wall_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var included: Dictionary = {}
	var vertices := castle_wall_vertices()
	var signed_area := 0.0
	for index in vertices.size():
		var start: Vector2i = vertices[index]
		var finish: Vector2i = vertices[(index + 1) % vertices.size()]
		signed_area += float(start.x) * float(finish.y) \
				- float(finish.x) * float(start.y)
	var interior_side := 1.0 if signed_area >= 0.0 else -1.0
	for index in vertices.size():
		var start: Vector2i = vertices[index]
		var finish: Vector2i = vertices[(index + 1) % vertices.size()]
		var delta := finish - start
		var steps := maxi(absi(delta.x), absi(delta.y))
		var previous := start
		for step in range(steps + 1):
			var cell := start + Vector2i(
				roundi(float(delta.x) * float(step) / float(steps)),
				roundi(float(delta.y) * float(step) / float(steps)))
			if step > 0 and absi(cell.x - previous.x) == 1 \
					and absi(cell.y - previous.y) == 1:
				var inner_a := Vector2i(cell.x, previous.y)
				var inner_b := Vector2i(previous.x, cell.y)
				var inner_a_inside := castle_contains_cell(inner_a)
				var inner_b_inside := castle_contains_cell(inner_b)
				var inner_a_side := float(delta.x * (inner_a.y - previous.y) \
						- delta.y * (inner_a.x - previous.x)) * interior_side
				var inner_b_side := float(delta.x * (inner_b.y - previous.y) \
						- delta.y * (inner_b.x - previous.x)) * interior_side
				var extra := inner_a
				if inner_b_inside and not inner_a_inside:
					extra = inner_b
				elif inner_a_inside == inner_b_inside and inner_b_side > inner_a_side:
					extra = inner_b
				if not included.has(extra):
					included[extra] = true
					cells.append(extra)
			if not included.has(cell):
				included[cell] = true
				cells.append(cell)
			previous = cell
	var corner_repairs: Array[Vector2i] = []
	for cell in cells:
		var neighbors := 0
		for offset in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			if included.has(cell + offset):
				neighbors += 1
		if neighbors >= 2:
			continue
		var best_connections := 0
		var candidates: Array[Vector2i] = []
		for offset in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var candidate: Vector2i = cell + offset
			if included.has(candidate):
				continue
			var connections := 0
			for neighbor_offset in [
					Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
				if candidate + neighbor_offset != cell \
						and included.has(candidate + neighbor_offset):
					connections += 1
			if connections > best_connections:
				best_connections = connections
				candidates = [candidate]
			elif connections > 0 and connections == best_connections:
				candidates.append(candidate)
		corner_repairs.append_array(candidates)
	for cell in corner_repairs:
		if not included.has(cell):
			included[cell] = true
			cells.append(cell)
	return cells


func castle_gate_cells(preferred_left_x: int = -1) -> Array[Vector2i]:
	var wall_cells := castle_wall_cells()
	if wall_cells.is_empty():
		return []
	var bottom_y := wall_cells[0].y
	for cell in wall_cells:
		bottom_y = maxi(bottom_y, cell.y)
	var best_left := Vector2i(-1, -1)
	var target_x := castle_position.x if preferred_left_x < 0 else preferred_left_x
	var best_distance := INF
	for cell in wall_cells:
		if cell.y != bottom_y or not wall_cells.has(cell + Vector2i.RIGHT):
			continue
		var distance := absf(float(cell.x) - float(target_x))
		if distance < best_distance:
			best_distance = distance
			best_left = cell
	if best_left.x < 0:
		return []
	return [best_left, best_left + Vector2i.RIGHT]


## Длина замкнутого контура стен в пикселях.
func wall_perimeter_length() -> float:
	var vertices := castle_wall_vertices()
	var perimeter := 0.0
	for index in vertices.size():
		perimeter += to_world(vertices[index]).distance_to(
				to_world(vertices[(index + 1) % vertices.size()]))
	return perimeter


## Точка на стене; t — пиксели по периметру от первой вершины.
func wall_point(t: float) -> Vector2:
	var vertices := castle_wall_vertices()
	var remaining := fposmod(t, wall_perimeter_length())
	for index in vertices.size():
		var start := to_world(vertices[index])
		var finish := to_world(vertices[(index + 1) % vertices.size()])
		var segment_length := start.distance_to(finish)
		if remaining <= segment_length:
			return start.lerp(finish, remaining / segment_length)
		remaining -= segment_length
	return to_world(vertices[0])


## Ближайшее значение t на периметре к мировой точке.
func wall_t(world_point: Vector2) -> float:
	var vertices := castle_wall_vertices()
	var travelled := 0.0
	var best_t := 0.0
	var best_distance := INF
	for index in vertices.size():
		var start := to_world(vertices[index])
		var edge := to_world(vertices[(index + 1) % vertices.size()]) - start
		var length_squared := edge.length_squared()
		var fraction := clampf((world_point - start).dot(edge) / length_squared, 0.0, 1.0)
		var distance := world_point.distance_to(start + edge * fraction)
		if distance < best_distance:
			best_distance = distance
			best_t = travelled + sqrt(length_squared) * fraction
		travelled += sqrt(length_squared)
	return best_t


func is_fortification_world_point(world_point: Vector2) -> bool:
	var cell := to_grid(world_point)
	if get_tile(cell.x, cell.y) in [Tile.WALL, Tile.GATE]:
		return true
	for tower: Dictionary in towers:
		var center: Vector2 = tower.get("world_position",
				to_world(tower.get("cell", Vector2i.ZERO)))
		var radius := float(tower.get("collision_radius",
				NAVIGATION_DEFAULT_TOWER_RADIUS))
		if str(tower.get("kind", "")).begins_with("square"):
			radius = float(tower.get("collision_size",
					NAVIGATION_DEFAULT_TOWER_RADIUS * 2.0)) * 0.5
		if world_point.distance_squared_to(center) <= (radius + NAV_CELL_SIZE) ** 2:
			return true
	for segment: Dictionary in wall_segments:
		var start: Vector2 = segment.get("start", Vector2.ZERO)
		var finish: Vector2 = segment.get("finish", start)
		var edge := finish - start
		var ratio := 0.0
		if edge.length_squared() > 0.0:
			ratio = clampf((world_point - start).dot(edge) \
					/ edge.length_squared(), 0.0, 1.0)
		var nearest := start + edge * ratio
		var thickness := float(segment.get(
				"thickness", NAVIGATION_DEFAULT_WALL_THICKNESS))
		if world_point.distance_squared_to(nearest) \
				<= (thickness * 0.5 + NAV_CELL_SIZE) ** 2:
			return true
	return false


func tower_entry_point(tower_cell: Vector2i, from_inside: bool,
		unit_radius: float = 0.0) -> Vector2:
	for tower: Dictionary in towers:
		if tower.get("cell", Vector2i(-1, -1)) != tower_cell:
			continue
		var center: Vector2 = tower.get("world_position", to_world(tower_cell))
		var inward: Vector2 = tower.get("entry_direction",
				(Vector2(castle_position) - Vector2(tower_cell)).normalized())
		if inward.length_squared() < 0.001:
			inward = Vector2.UP
		inward = inward.normalized()
		if not from_inside:
			inward = -inward
		var radius := float(tower.get("collision_radius",
				NAVIGATION_DEFAULT_TOWER_RADIUS))
		if str(tower.get("kind", "")).begins_with("square"):
			radius = float(tower.get("collision_size",
					NAVIGATION_DEFAULT_TOWER_RADIUS * 2.0)) * 0.5
		return center + inward * (radius + unit_radius + NAV_CELL_SIZE)
	return Vector2.ZERO


func is_tower_inner_side(tower_cell: Vector2i, world_position: Vector2) -> bool:
	for tower: Dictionary in towers:
		if tower.get("cell", Vector2i(-1, -1)) != tower_cell:
			continue
		var center: Vector2 = tower.get("world_position", to_world(tower_cell))
		var inward: Vector2 = tower.get("entry_direction",
				(Vector2(castle_position) - Vector2(tower_cell)).normalized())
		if inward.length_squared() > 0.001:
			return (world_position - center).dot(inward.normalized()) >= 0.0
	return castle_contains_cell(to_grid(world_position))


func destroy_wall_segment(segment: Dictionary) -> void:
	if not wall_segments.has(segment):
		return
	wall_segments.erase(segment)
	var start: Vector2 = segment.get("start", Vector2.ZERO)
	var finish: Vector2 = segment.get("finish", start)
	var samples := maxi(1, ceili(start.distance_to(finish) / (TILE_SIZE * 0.5)))
	for sample_index in range(samples + 1):
		var point := start.lerp(finish,
				float(sample_index) / float(samples))
		var cell := to_grid(point)
		if get_tile(cell.x, cell.y) != Tile.WALL:
			continue
		var occupied_by_tower := false
		for tower: Dictionary in towers:
			if tower.get("cell", Vector2i(-1, -1)) == cell:
				occupied_by_tower = true
				break
		if occupied_by_tower:
			continue
		var covered_by_wall := false
		for remaining_segment: Dictionary in wall_segments:
			if _wall_segment_covers_point(point, remaining_segment):
				covered_by_wall = true
				break
		if covered_by_wall:
			continue
		tiles[cell.y][cell.x] = Tile.COURTYARD \
				if castle_contains_cell(cell) else Tile.GRASS
		wall_geometry_cells.erase(cell)
	refresh_navigation_obstacles()
	fortifications_changed.emit()


func _wall_segment_covers_point(point: Vector2, segment: Dictionary) -> bool:
	var start: Vector2 = segment.get("start", Vector2.ZERO)
	var finish: Vector2 = segment.get("finish", start)
	var edge := finish - start
	var fraction := 0.0
	if edge.length_squared() > 0.0:
		fraction = clampf((point - start).dot(edge) / edge.length_squared(),
				0.0, 1.0)
	var nearest := start + edge * fraction
	var half_thickness := float(segment.get(
			"thickness", NAVIGATION_DEFAULT_WALL_THICKNESS)) * 0.5
	return point.distance_squared_to(nearest) <= half_thickness * half_thickness


func destroy_tower(tower: Dictionary) -> void:
	if not towers.has(tower):
		return
	var cell: Vector2i = tower.get("cell", Vector2i(-1, -1))
	towers.erase(tower)
	if get_tile(cell.x, cell.y) == Tile.WALL:
		set_tile(cell.x, cell.y,
				Tile.COURTYARD if castle_contains_cell(cell) else Tile.GRASS)
	refresh_navigation_obstacles()
	fortifications_changed.emit()


## Ближайшая точка подъёма на стены (башни замка) в мировых координатах.
func nearest_tower_world(world_point: Vector2) -> Vector2:
	var best := castle_center_world()
	var best_d := INF
	for corner in castle_wall_vertices():
		var base := to_world(corner)
		var d := base.distance_to(world_point)
		if d < best_d:
			best_d = d
			best = base
	return best


## Клетки внешней стены, доступные для установки осадных лестниц.
## Башни и ворота не являются точками подъёма.
func wall_climb_cells() -> Array[Vector2i]:
	if _wall_climb_cells_cached:
		return _wall_climb_cells
	var tower_cells: Dictionary = {}
	for tower in towers:
		tower_cells[tower.get("cell", Vector2i(-1, -1))] = true
	for cell in castle_wall_cells():
		if get_tile(cell.x, cell.y) == Tile.WALL and not tower_cells.has(cell):
			_wall_climb_cells.append(cell)
	_wall_climb_cells_cached = true
	return _wall_climb_cells


func is_wall_climb_cell(cell: Vector2i) -> bool:
	return wall_climb_cells().has(cell)


## Внешние башни, с которых можно выйти на внешний контур стены.
func tower_climb_cells() -> Array[Vector2i]:
	if _tower_climb_cells_cached:
		return _tower_climb_cells
	var outer_wall_cells: Dictionary = {}
	for cell in castle_wall_cells():
		outer_wall_cells[cell] = true
	for tower in towers:
		var cell: Vector2i = tower.get("cell", Vector2i(-1, -1))
		if outer_wall_cells.has(cell) and get_tile(cell.x, cell.y) == Tile.WALL:
			_tower_climb_cells.append(cell)
	_tower_climb_cells_cached = true
	return _tower_climb_cells


func is_tower_climb_cell(cell: Vector2i) -> bool:
	return tower_climb_cells().has(cell)


## Башни доступны сами по себе; прочие клетки стены требуют осадной лестницы.
func climb_points_world() -> Array[Vector2]:
	var points: Array[Vector2] = []
	for cell in tower_climb_cells():
		points.append(to_world(cell))
	for cell in wall_climb_cells():
		points.append(to_world(cell))
	return points


## Прямоугольник замка в мировых координатах (для зон урона по замку).
func castle_rect_world() -> Rect2:
	var bounds := castle_cell_bounds()
	return Rect2(
			bounds.position.x * TILE_SIZE,
			bounds.position.y * TILE_SIZE,
			bounds.size.x * TILE_SIZE, bounds.size.y * TILE_SIZE)


func castle_center_world() -> Vector2:
	return to_world(castle_position)


## ---------- Поиск пути (BFS по сетке, обход стен/воды) ----------

## Проходима ли клетка для наземного движения (стены — только через ворота).
func is_cell_passable(cell: Vector2i, p_gate_open: bool = true) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= columns or cell.y >= rows:
		return false
	var tile: int = tiles[cell.y][cell.x]
	if tile in [Tile.WATER, Tile.DEEP_WATER, Tile.KEEP, Tile.BUILDING] \
			or tile == Tile.PALISADE or tile == Tile.WALL:
		return false
	if tile == Tile.GATE:
		return p_gate_open
	return true


func nearest_passable_world(point: Vector2, p_gate_open: bool = true) -> Vector2:
	var cell := to_grid(point)
	if is_cell_passable(cell, p_gate_open):
		return point
	var nearest := _nearest_passable_cell(cell, p_gate_open)
	if nearest.x >= 0:
		return to_world(nearest)
	var best := Vector2i(-1, -1)
	var best_distance := INF
	for y in rows:
		for x in columns:
			var candidate := Vector2i(x, y)
			if not is_cell_passable(candidate, p_gate_open):
				continue
			var distance := float(candidate.distance_squared_to(cell))
			if distance < best_distance:
				best = candidate
				best_distance = distance
	return to_world(best) if best.x >= 0 else point


func _path_grid(p_gate_open: bool, allow_water: bool = false) -> AStarGrid2D:
	_ensure_navigation_status()
	var cache_key := Vector2i(int(p_gate_open), int(allow_water))
	if _path_grids.has(cache_key):
		return _path_grids[cache_key]
	var size := navigation_size()
	var clearance_mask := _navigation_clearance_mask(
			p_gate_open, allow_water, NAVIGATION_PATH_CLEARANCE_RADIUS)
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, size.x, size.y)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	for y in range(size.y):
		for x in range(size.x):
			var cell := Vector2i(x, y)
			var index := y * size.x + x
			if clearance_mask[index] != 0:
				grid.set_point_solid(cell, true)
			else:
				var weight := _navigation_weight[index]
				if not is_equal_approx(weight, 1.0):
					grid.set_point_weight_scale(cell, weight)
	_path_grids[cache_key] = grid
	return grid


func _navigation_clearance_mask(p_gate_open: bool, allow_water: bool,
		collision_radius: float) -> PackedByteArray:
	var size := navigation_size()
	var mask := PackedByteArray()
	mask.resize(size.x * size.y)
	mask.fill(0)
	var radius_cells := ceili(collision_radius / NAV_CELL_SIZE + 0.5)
	var radius_squared := collision_radius * collision_radius
	for y in size.y:
		for x in size.x:
			var source_index := y * size.x + x
			if _navigation_status_is_passable(
					int(_navigation_status[source_index]),
					p_gate_open, false, allow_water):
				continue
			for dy in range(-radius_cells, radius_cells + 1):
				var nearest_y := maxf(0.0,
						absf(float(dy)) * NAV_CELL_SIZE - NAV_CELL_SIZE * 0.5)
				for dx in range(-radius_cells, radius_cells + 1):
					var nearest_x := maxf(0.0,
							absf(float(dx)) * NAV_CELL_SIZE - NAV_CELL_SIZE * 0.5)
					if nearest_x * nearest_x + nearest_y * nearest_y \
							>= radius_squared:
						continue
					var candidate_x := x + dx
					var candidate_y := y + dy
					if candidate_x < 0 or candidate_y < 0 \
							or candidate_x >= size.x or candidate_y >= size.y:
						continue
					mask[candidate_y * size.x + candidate_x] = 1

	for y in size.y:
		for x in size.x:
			var center := navigation_world(Vector2i(x, y))
			if center.x < collision_radius or center.y < collision_radius \
					or center.x > columns * TILE_SIZE - collision_radius \
					or center.y > rows * TILE_SIZE - collision_radius:
				mask[y * size.x + x] = 1
	return mask


## Оптимальный A* путь по сетке 8×8 с зазором под юнит.
func find_path(from_cell: Vector2i, to_cell: Vector2i, p_gate_open: bool = true,
		allow_water: bool = false) -> PackedVector2Array:
	return find_path_world(to_world(from_cell), to_world(to_cell), p_gate_open,
			allow_water)


## A* по навигационным клеткам 8×8; воду можно разрешить с повышенной ценой.
func find_path_world(from_world: Vector2, to_world: Vector2,
		p_gate_open: bool = true, allow_water: bool = false) -> PackedVector2Array:
	var path := PackedVector2Array()
	var start := navigation_grid(from_world)
	if not is_navigation_position_passable(from_world,
			NAVIGATION_PATH_CLEARANCE_RADIUS,
			p_gate_open, false, allow_water):
		start = _nearest_passable_navigation_cell(start, p_gate_open, allow_water)
		if start.x < 0:
			return path
	var goal := navigation_grid(to_world)
	if not is_navigation_position_passable(to_world,
			NAVIGATION_PATH_CLEARANCE_RADIUS,
			p_gate_open, false, allow_water):
		goal = _nearest_passable_navigation_cell(goal, p_gate_open, allow_water)
		if goal.x < 0:
			return path
	if goal == start:
		return path
	var cells := _path_grid(p_gate_open, allow_water).get_id_path(start, goal)
	for index in range(1, cells.size()):
		path.append(navigation_world(cells[index]))
	return path


func _nearest_passable_navigation_cell(cell: Vector2i,
		p_gate_open: bool, allow_water: bool = false) -> Vector2i:
	var size := navigation_size()
	for radius in range(9):
		var best := Vector2i(-1, -1)
		var best_distance := INF
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var candidate := cell + Vector2i(dx, dy)
				if candidate.x < 0 or candidate.y < 0 \
						or candidate.x >= size.x or candidate.y >= size.y \
						or not is_navigation_position_passable(
								navigation_world(candidate),
								NAVIGATION_PATH_CLEARANCE_RADIUS,
								p_gate_open, false, allow_water):
					continue
				var distance := float(dx * dx + dy * dy)
				if distance < best_distance:
					best = candidate
					best_distance = distance
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)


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
