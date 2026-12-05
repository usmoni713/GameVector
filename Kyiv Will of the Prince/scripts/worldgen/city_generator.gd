class_name CityGenerator
extends RefCounted
## Подсистема 4: города и поселения (2–4 шт. по ТЗ). Типы: village, hamlet,
## town. Town обнесён палисадом с воротами; внутри — улицы, площадь,
## рынок, храм, дома. Вокруг деревень — поля. Заполняет map.cities,
## map.buildings, map.props (колодец, сараи), map.reserved_rects.

const NAMES := ["Березовка", "Тихая Гавань", "Сосновск", "Каменный Брод",
		"Луговое", "Ясенево", "Заречье", "Холмогорье", "Радогощ", "Старый Дол"]
const CASTLE_BUILDING_CLEARANCE := 23.0


func generate(map: WorldMap, random: RandomNumberGenerator) -> void:
	var used_names: Array[String] = []
	var desired := random.randi_range(2, 4)
	var placed := 0
	for attempt in 80:
		if placed >= desired:
			break
		var half := 6  # радиус площадки (максимальный)
		var cx := random.randi_range(half + 2, map.columns - half - 3)
		var cy := random.randi_range(half + 2, map.rows - half - 3)
		var center := Vector2i(cx, cy)
		# Отступы: от замка игрока и внешних замков, между городами.
		if center.distance_to(map.castle_position) < CASTLE_BUILDING_CLEARANCE + half:
			continue
		var too_close := false
		for existing in map.reserved_rects:
			if Rect2i(cx - half, cy - half, half * 2, half * 2).grow(3).intersects(existing):
				too_close = true
				break
		if too_close:
			continue
		var kind := _pick_kind(placed, random)
		if _site_clear(map, center, half, kind):
			_build_settlement(map, random, center, kind, used_names)
			placed += 1


## Состав поселений: минимум одна деревня, дальше — по случайности.
func _pick_kind(index: int, random: RandomNumberGenerator) -> String:
	if index == 0:
		return "village"
	if index == 1:
		return "hamlet" if random.randf() < 0.5 else "village"
	return ["village", "hamlet", "town"][random.randi_range(0, 2)]


## Площадка должна быть свободна от воды и чужих структур.
func _site_clear(map: WorldMap, center: Vector2i, half: int, kind: String) -> bool:
	var size := half
	if kind == "town":
		size = half + 1
	var castle_clearance := map.castle_wall_buffer_cells()
	for y in range(center.y - size, center.y + size + 1):
		for x in range(center.x - size, center.x + size + 1):
			if x < 1 or y < 1 or x >= map.columns - 1 or y >= map.rows - 1:
				return false
			if castle_clearance.has(Vector2i(x, y)):
				return false
			var tile: int = map.get_tile(x, y)
			if WorldMap.is_water_tile(tile) or tile in [
					WorldMap.Tile.WALL, WorldMap.Tile.GATE,
					WorldMap.Tile.KEEP, WorldMap.Tile.COURTYARD, WorldMap.Tile.BUILDING,
					WorldMap.Tile.ROAD]:
				return false
	return true


func _build_settlement(map: WorldMap, random: RandomNumberGenerator, center: Vector2i,
		kind: String, used_names: Array[String]) -> void:
	var half := 6
	if kind == "town":
		half = 7
	elif kind == "hamlet":
		half = 5
	var cx := center.x
	var cy := center.y
	# 1. Расчистка площадки в траву.
	for y in range(cy - half, cy + half + 1):
		for x in range(cx - half, cx + half + 1):
			if x >= 0 and y >= 0 and x < map.columns and y < map.rows:
				map.set_tile(x, y, WorldMap.Tile.GRASS)
	# 2. Ограда палисада только у town.
	if kind == "town":
		for x in range(cx - half + 1, cx + half):
			map.set_tile(x, cy - half + 1, WorldMap.Tile.PALISADE)
			map.set_tile(x, cy + half - 1, WorldMap.Tile.PALISADE)
		for y in range(cy - half + 1, cy + half):
			map.set_tile(cx - half + 1, y, WorldMap.Tile.PALISADE)
			map.set_tile(cx + half - 1, y, WorldMap.Tile.PALISADE)
		# Ворота (2 клетки) на случайной стороне.
		var side := random.randi_range(0, 3)
		if side == 0:
			map.set_tile(cx - 1, cy - half + 1, WorldMap.Tile.GATE)
			map.set_tile(cx, cy - half + 1, WorldMap.Tile.GATE)
		elif side == 1:
			map.set_tile(cx - 1, cy + half - 1, WorldMap.Tile.GATE)
			map.set_tile(cx, cy + half - 1, WorldMap.Tile.GATE)
		elif side == 2:
			map.set_tile(cx - half + 1, cy - 1, WorldMap.Tile.GATE)
			map.set_tile(cx - half + 1, cy, WorldMap.Tile.GATE)
		else:
			map.set_tile(cx + half - 1, cy - 1, WorldMap.Tile.GATE)
			map.set_tile(cx + half - 1, cy, WorldMap.Tile.GATE)
	# 3. Улицы: крест от центра + кольцо у town.
	for x in range(cx - half + 2, cx + half - 1):
		map.set_tile(x, cy, WorldMap.Tile.ROAD)
	for y in range(cy - half + 2, cy + half - 1):
		map.set_tile(cx, y, WorldMap.Tile.ROAD)
	if kind == "town":
		for x in range(cx - half + 3, cx + half - 2):
			map.set_tile(x, cy - half + 3, WorldMap.Tile.ROAD)
			map.set_tile(x, cy + half - 3, WorldMap.Tile.ROAD)
		for y in range(cy - half + 3, cy + half - 2):
			map.set_tile(cx - half + 3, y, WorldMap.Tile.ROAD)
			map.set_tile(cx + half - 3, y, WorldMap.Tile.ROAD)
	# 4. Площадь 3x3 в центре (булыжник — как двор).
	for y in range(cy - 1, cy + 2):
		for x in range(cx - 1, cx + 2):
			map.set_tile(x, y, WorldMap.Tile.COURTYARD)
	# 5. Здания вдоль улиц (не перекрывая друг друга).
	_place_buildings(map, random, kind, center, half)
	# 6. Колодец на площади, бочки/ящики у рынка.
	map.props.append({"kind": "well", "cell": center, "variant": 0})
	if kind == "town":
		map.props.append({"kind": "barrel", "cell": Vector2i(cx + 2, cy + 2), "variant": 0})
		map.props.append({"kind": "crate", "cell": Vector2i(cx + 3, cy - 2), "variant": 0})
	# 7. Поля вокруг деревень (не у town).
	if kind != "town":
		_scatter_fields(map, random, center, half)
	# 8. Регистрация города.
	var name := _unique_name(used_names, random)
	map.cities.append({"name": name, "cell": center, "layout": kind})
	map.reserved_rects.append(Rect2i(cx - half, cy - half, half * 2 + 1, half * 2 + 1))


func _place_buildings(map: WorldMap, random: RandomNumberGenerator, kind: String,
		center: Vector2i, half: int) -> void:
	var cx := center.x
	var cy := center.y
	var roofs := {"house_a": "thatch", "house_b": "red", "market": "blue",
			"temple": "slate", "barn": "thatch"}
	var plan: Array[Dictionary] = []
	match kind:
		"town":
			plan = [
				{"kind": "market", "w": 3, "h": 2, "at": Vector2i(cx + 2, cy - 1)},
				{"kind": "temple", "w": 2, "h": 3, "at": Vector2i(cx - 4, cy - 1)},
				{"kind": "house_a", "w": 2, "h": 2, "at": Vector2i(cx - 4, cy - half + 3)},
				{"kind": "house_b", "w": 2, "h": 2, "at": Vector2i(cx + 3, cy + half - 4)},
				{"kind": "house_a", "w": 2, "h": 2, "at": Vector2i(cx + 2, cy - half + 3)},
				{"kind": "barn", "w": 3, "h": 2, "at": Vector2i(cx - 5, cy + half - 4)},
			]
		"village":
			plan = [
				{"kind": "house_a", "w": 2, "h": 2, "at": Vector2i(cx - 4, cy - 3)},
				{"kind": "house_b", "w": 2, "h": 2, "at": Vector2i(cx + 2, cy - 3)},
				{"kind": "barn", "w": 3, "h": 2, "at": Vector2i(cx - 4, cy + 2)},
				{"kind": "house_a", "w": 2, "h": 2, "at": Vector2i(cx + 3, cy + 2)},
			]
		_:
			plan = [
				{"kind": "house_a", "w": 2, "h": 2, "at": Vector2i(cx - 3, cy - 3)},
				{"kind": "house_b", "w": 2, "h": 2, "at": Vector2i(cx + 1, cy + 1)},
			]
	for entry in plan:
		var at: Vector2i = entry["at"]
		var w: int = entry["w"]
		var h: int = entry["h"]
		var occupied := false
		for placed_b in map.buildings:
			var b_cell: Vector2i = placed_b["cell"]
			var b_rect := Rect2i(b_cell, Vector2i(placed_b["w"], placed_b["h"])).grow(1)
			if b_rect.intersects(Rect2i(at, Vector2i(w, h))):
				occupied = true
				break
		if occupied:
			continue
		for dy in h:
			for dx in w:
				map.set_tile(at.x + dx, at.y + dy, WorldMap.Tile.BUILDING)
		map.buildings.append({"kind": entry["kind"], "cell": at, "w": w, "h": h,
				"roof": roofs[entry["kind"]]})


func _scatter_fields(map: WorldMap, random: RandomNumberGenerator, center: Vector2i,
		half: int) -> void:
	var fields := random.randi_range(3, 5)
	for f in fields:
		var w := random.randi_range(3, 4)
		var h := random.randi_range(3, 5)
		var top_left := center + Vector2i(
				random.randi_range(-half - 6, half + 3),
				random.randi_range(-half - 5, half + 3))
		var ok := true
		for y in range(top_left.y, top_left.y + h):
			for x in range(top_left.x, top_left.x + w):
				if not _plain_tile(map, Vector2i(x, y)):
					ok = false
					break
		if not ok:
			continue
		for y in range(top_left.y, top_left.y + h):
			for x in range(top_left.x, top_left.x + w):
				map.set_tile(x, y, WorldMap.Tile.FIELD)
		# Стог сена у края поля.
		if random.randf() < 0.7:
			var edge := Vector2i(top_left.x + random.randi_range(-1, w),
					top_left.y + random.randi_range(-1, h))
			if _plain_tile(map, edge):
				map.props.append({"kind": "haystack", "cell": edge, "variant": 0})


func _plain_tile(map: WorldMap, cell: Vector2i) -> bool:
	if cell.x < 1 or cell.y < 1 or cell.x >= map.columns - 1 or cell.y >= map.rows - 1:
		return false
	var tile: int = map.get_tile(cell.x, cell.y)
	return tile == WorldMap.Tile.GRASS or tile == WorldMap.Tile.DRY_GRASS \
			or tile == WorldMap.Tile.DIRT or tile == WorldMap.Tile.SAND


func _unique_name(used_names: Array[String], random: RandomNumberGenerator) -> String:
	for attempt in 20:
		var candidate: String = NAMES[random.randi_range(0, NAMES.size() - 1)]
		if not used_names.has(candidate):
			used_names.append(candidate)
			return candidate
	return "Селение"
