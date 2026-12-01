class_name DecorationGenerator
extends RefCounted
## Подсистема 7: декор. Пропсы из атласа props: деревья (дуб/сосна/малое
## по рельефу), кусты, камни, пни, стога, знаки и факелы у троп.
## Только существующие в атласе kind:
## tree/oak, tree/pine, tree/small, bush, rock, stump, haystack, cart,
## crate, barrel, sign, torch, well, banner/blue, banner/red.


func generate(map: WorldMap, random: RandomNumberGenerator) -> void:
	var castle_wall_buffer := map.castle_wall_buffer_cells()
	for y in map.rows:
		for x in map.columns:
			var cell := Vector2i(x, y)
			var tile: int = map.tiles[y][x]
			if map.castle_plaza_cells.has(cell):
				continue
			if castle_wall_buffer.has(cell):
				if tile == WorldMap.Tile.ROAD:
					_decorate_road(map, random, cell)
				continue
			match tile:
				WorldMap.Tile.FOREST:
					_decorate_forest(map, random, cell)
				WorldMap.Tile.GRASS, WorldMap.Tile.DRY_GRASS, WorldMap.Tile.DIRT:
					_decorate_plain(map, random, cell, true)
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


func _decorate_plain(map: WorldMap, random: RandomNumberGenerator, cell: Vector2i,
		allow_small_tree: bool) -> void:
	var roll := random.randf()
	if roll < 0.012:
		map.props.append({"kind": "rock", "cell": cell, "variant": random.randi_range(0, 2)})
	elif roll < 0.028:
		map.props.append({"kind": "bush", "cell": cell, "variant": random.randi_range(0, 2)})
	elif roll < 0.031:
		map.props.append({"kind": "stump", "cell": cell, "variant": 0})
	elif roll < 0.033 and allow_small_tree:
		map.props.append({"kind": "tree/small", "cell": cell, "variant": random.randi_range(0, 1)})


## У дорог: знаки, факелы. Редко, чтобы не замусорить.
func _decorate_road(map: WorldMap, random: RandomNumberGenerator, cell: Vector2i) -> void:
	var roll := random.randf()
	if roll < 0.008:
		map.props.append({"kind": "sign", "cell": cell, "variant": 0})
	elif roll < 0.012:
		map.props.append({"kind": "torch", "cell": cell, "variant": random.randi_range(0, 3)})


func _is_highland(map: WorldMap, cell: Vector2i) -> bool:
	if map.elevation.size() == 0 or cell.y >= map.elevation.size():
		return false
	var row: Array = map.elevation[cell.y]
	if cell.x >= row.size():
		return false
	return float(row[cell.x]) > 0.75 or cell in map.highland_cells
