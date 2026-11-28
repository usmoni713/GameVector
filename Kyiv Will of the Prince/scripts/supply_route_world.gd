class_name SupplyRouteWorldGenerator
extends RefCounted

const WORLD_COLUMNS := 64
const WORLD_ROWS := 44
const HOME_POSITION := Vector2(0.5, 0.5)
const NAME_STARTS := [
	"Норт", "Грей", "Стар", "Вест", "Рив", "Сан", "Оук", "Блек",
	"Дра", "Камен", "Мор", "Лан"
]
const NAME_ENDINGS := [
	"вейл", "град", "хейвен", "вотч", "мир", "гейт", "филд", "форд",
	"бург", "хольм", "берег", "стан"
]
const CITY_TYPES := ["military", "trade", "farming", "production"]


static func generate(seed_value: int, city_count: int) -> Dictionary:
	var random := RandomNumberGenerator.new()
	random.seed = seed_value

	var land_noise := _make_noise(seed_value, 0.065, 3)
	var climate_noise := _make_noise(seed_value + 101, 0.08, 2)
	var forest_noise := _make_noise(seed_value + 202, 0.11, 2)
	var height_noise := _make_noise(seed_value + 303, 0.075, 3)
	var land_center := HOME_POSITION + Vector2(
			random.randf_range(-0.035, 0.035),
			random.randf_range(-0.035, 0.035))
	var land_radius := Vector2(
			random.randf_range(0.39, 0.45),
			random.randf_range(0.35, 0.42))

	var terrain: Array = []
	for y in range(WORLD_ROWS):
		var row: Array[String] = []
		row.resize(WORLD_COLUMNS)
		for x in range(WORLD_COLUMNS):
			var point := Vector2(
					(float(x) + 0.5) / float(WORLD_COLUMNS),
					(float(y) + 0.5) / float(WORLD_ROWS))
			var relative := (point - land_center) / land_radius
			var land_score := 1.0 - relative.length() \
					+ land_noise.get_noise_2d(float(x), float(y)) * 0.18
			var is_home_land := point.distance_to(HOME_POSITION) <= 0.34
			if not is_home_land and land_score <= 0.0:
				row[x] = "sea"
				continue
			row[x] = _biome_for(
					point, climate_noise.get_noise_2d(float(x), float(y)),
					forest_noise.get_noise_2d(float(x), float(y)),
					height_noise.get_noise_2d(float(x), float(y)))
		terrain.append(row)

	var routes: Array[Dictionary] = []
	var used_names: Dictionary = {}
	var city_types: Array[String] = []
	for city_index in range(city_count):
		city_types.append(CITY_TYPES[city_index % CITY_TYPES.size()])
	var type_random := RandomNumberGenerator.new()
	type_random.seed = seed_value + 104729
	for index in range(city_types.size() - 1, 0, -1):
		var swap_index := type_random.randi_range(0, index)
		var city_type := city_types[index]
		city_types[index] = city_types[swap_index]
		city_types[swap_index] = city_type

	for city_index in range(city_count):
		var angle := -PI * 0.5 + TAU * float(city_index) / float(city_count) \
				+ random.randf_range(-0.16, 0.16)
		var distance := random.randf_range(0.235, 0.315)
		var position := Vector2(
				HOME_POSITION.x + cos(angle) * distance,
				HOME_POSITION.y + sin(angle) * distance)
		position.x = clampf(position.x, 0.08, 0.92)
		position.y = clampf(position.y, 0.08, 0.92)
		if not _is_land(terrain, position):
			position = _nearest_land(terrain, position, HOME_POSITION)

		var city_name := _make_city_name(random, used_names)
		var path := _make_route_path(HOME_POSITION, position, random)
		routes.append({
			"id": "city_%02d" % city_index,
			"name": city_name,
			"city_type": city_types[city_index],
			"position": position,
			"path": path,
			"days": maxi(3, roundi(distance * 28.0) + random.randi_range(5, 9)),
			"food": random.randi_range(60, 140)
		})

	return {
		"seed": seed_value,
		"terrain": terrain,
		"routes": routes
	}


static func _make_noise(seed_value: int, frequency: float,
		octaves: int) -> FastNoiseLite:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = octaves
	noise.fractal_gain = 0.5
	return noise


static func _biome_for(point: Vector2, climate: float,
		forest: float, height: float) -> String:
	if point.y < 0.25 + climate * 0.08 and height > -0.25:
		return "snow"
	if height > 0.38:
		return "mountain" if height > 0.62 else "hills"
	if point.y > 0.70 and climate < 0.12:
		return "desert"
	if forest > 0.08:
		return "forest"
	if height > 0.14:
		return "hills"
	return "grass"


static func _is_land(terrain: Array, position: Vector2) -> bool:
	var x := clampi(floori(position.x * WORLD_COLUMNS), 0, WORLD_COLUMNS - 1)
	var y := clampi(floori(position.y * WORLD_ROWS), 0, WORLD_ROWS - 1)
	return str(terrain[y][x]) != "sea"


static func _nearest_land(terrain: Array, origin: Vector2,
		center: Vector2) -> Vector2:
	for step in range(1, 24):
		var candidate := origin.lerp(center, float(step) / 24.0)
		if _is_land(terrain, candidate):
			return candidate
	return center


static func _make_city_name(random: RandomNumberGenerator,
		used_names: Dictionary) -> String:
	for attempt in range(32):
		var name: String = NAME_STARTS[random.randi_range(0, NAME_STARTS.size() - 1)] \
				+ NAME_ENDINGS[random.randi_range(0, NAME_ENDINGS.size() - 1)]
		if not used_names.has(name):
			used_names[name] = true
			return name
	var fallback := "Предел %d" % used_names.size()
	used_names[fallback] = true
	return fallback


static func _make_route_path(start: Vector2, finish: Vector2,
		random: RandomNumberGenerator) -> Array[Vector2]:
	if random.randf() < 0.5:
		var bend_x := lerpf(start.x, finish.x, random.randf_range(0.36, 0.64))
		return [start, Vector2(bend_x, start.y),
				Vector2(bend_x, finish.y), finish]
	var bend_y := lerpf(start.y, finish.y, random.randf_range(0.36, 0.64))
	return [start, Vector2(start.x, bend_y),
			Vector2(finish.x, bend_y), finish]
