class_name DecorationGenerator
extends RefCounted
## Подсистема 7: декор. Пропсы из атласа props: деревья (дуб/сосна/малое
## по рельефу), кусты, камни, пни, стога, лагеря у дорог (костёр, палатка,
## ящики), знаки и факелы у троп. Только существующие в атласе kind:
## tree/oak, tree/pine, tree/small, bush, rock, stump, haystack, cart,
## crate, barrel, campfire, tent, sign, torch, well, banner/blue, banner/red.


func generate(map: WorldMap, random: RandomNumberGenerator) -> void:
	for y in map.rows:
		for x in map.columns:
			var cell := Vector2i(x, y)
			var tile: int = map.tiles[y][x]
			match tile:
				WorldMap.Tile.FOREST:
					_decorate_forest(map, random, cell)
				WorldMap.Tile.GRASS, WorldMap.Tile.DRY_GRASS, WorldMap.Tile.DIRT:
					_decorate_plain(map, random, cell)
				WorldMap.Tile.SAND:
					if random.randf() < 0.05:
						map.props.append({"kind": "rock", "cell": cell,
								"variant": random.randi_range(0, 2)})
				WorldMap.Tile.ROAD:
					_decorate_road(map, random, cell)
				WorldMap.Tile.FIELD:
					if random.randf() < 0.06:
						map.props.append({"kind": "haystack", "cell": cell, "variant": 0})
				WorldMap.Tile.BRIDGE:
					if random.randf() < 0.12:
						map.props.append({"kind": "barrel", "cell": cell, "variant": 0})
	# Придорожные лагеря: 2–3 костра с палаткой и ящиками.
	_road_camps(map, random)


func _decorate_forest(map: WorldMap, random: RandomNumberGenerator, cell: Vector2i) -> void:
	var roll := random.randf()
	var pine := _is_highland(map, cell)
	if roll < 0.78:
		if pine:
			map.props.append({"kind": "tree/pine", "cell": cell,
					"variant": random.randi_range(0, 1)})
		else:
			var small := random.randf() < 0.15
			map.props.append({"kind": "tree/oak" if not small else "tree/small",
					"cell": cell,
					"variant": random.randi_range(0, 1 if small else 2)})
	elif roll < 0.85:
		map.props.append({"kind": "bush", "cell": cell,
				"variant": random.randi_range(0, 2)})
	elif roll < 0.88:
		map.props.append({"kind": "stump", "cell": cell, "variant": 0})


func _decorate_plain(map: WorldMap, random: RandomNumberGenerator, cell: Vector2i) -> void:
	var roll := random.randf()
	if roll < 0.012:
		map.props.append({"kind": "rock", "cell": cell, "variant": random.randi_range(0, 2)})
	elif roll < 0.028:
		map.props.append({"kind": "bush", "cell": cell, "variant": random.randi_range(0, 2)})
	elif roll < 0.031:
		map.props.append({"kind": "stump", "cell": cell, "variant": 0})
	elif roll < 0.033:
		map.props.append({"kind": "tree/small", "cell": cell, "variant": random.randi_range(0, 1)})


## У дорог: знаки, факелы. Редко, чтобы не замусорить.
func _decorate_road(map: WorldMap, random: RandomNumberGenerator, cell: Vector2i) -> void:
	var roll := random.randf()
	if roll < 0.008:
		map.props.append({"kind": "sign", "cell": cell, "variant": 0})
	elif roll < 0.012:
		map.props.append({"kind": "torch", "cell": cell, "variant": random.randi_range(0, 3)})


## Лагерь: костёр + палатка + ящик/бочка рядом на траве.
func _road_camps(map: WorldMap, random: RandomNumberGenerator) -> void:
	var camps := random.randi_range(2, 3)
	for c in camps:
		var anchor := _random_road_cell(map, random)
		if anchor == Vector2i(-1, -1):
			continue
		var fire := anchor + Vector2i(random.randi_range(-1, 1), random.randi_range(1, 2))
		var tent := anchor + Vector2i(random.randi_range(1, 2), random.randi_range(0, 1))
		var crate := anchor + Vector2i(random.randi_range(-2, -1), random.randi_range(0, 1))
		if _plain_tile(map, fire):
			map.props.append({"kind": "campfire", "cell": fire,
					"variant": random.randi_range(0, 3)})
		if _plain_tile(map, tent):
			map.props.append({"kind": "tent", "cell": tent, "variant": 0})
		if _plain_tile(map, crate):
			map.props.append({"kind": "crate" if random.randf() < 0.5 else "barrel",
					"cell": crate, "variant": 0})


## Случайная клетка дороги (якорь для лагеря).
func _random_road_cell(map: WorldMap, random: RandomNumberGenerator) -> Vector2i:
	for attempt in 40:
		var cell := Vector2i(random.randi_range(2, map.columns - 3),
				random.randi_range(2, map.rows - 3))
		if map.get_tile(cell.x, cell.y) == WorldMap.Tile.ROAD:
			return cell
	return Vector2i(-1, -1)


func _plain_tile(map: WorldMap, cell: Vector2i) -> bool:
	if cell.x < 1 or cell.y < 1 or cell.x >= map.columns - 1 or cell.y >= map.rows - 1:
		return false
	var tile: int = map.get_tile(cell.x, cell.y)
	return tile == WorldMap.Tile.GRASS or tile == WorldMap.Tile.DRY_GRASS \
			or tile == WorldMap.Tile.DIRT or tile == WorldMap.Tile.SAND


func _is_highland(map: WorldMap, cell: Vector2i) -> bool:
	if map.elevation.size() == 0 or cell.y >= map.elevation.size():
		return false
	var row: Array = map.elevation[cell.y]
	if cell.x >= row.size():
		return false
	return float(row[cell.x]) > 0.75 or cell in map.highland_cells
