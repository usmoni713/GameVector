class_name CastleGenerator
extends RefCounted
## Подсистема 3: замки. На карте ровно ОДИН большой замок — замок игрока:
## кольцо стен 17x13 (WorldMap.CASTLE_HALF_W/H), двор, донжон, ворота на юге,
## дорога на юг. Вся инфраструктура за стенами: дома горожан, казарма, амбар,
## рынок (телега/ящики/бочки), колодец, деревья, знамёна, факелы.
## Восемь башен (4 угловые + 4 срединные) — точки подъёма на стены.
## Заполняет map.towers / map.buildings / map.gate_cells / map.reserved_rects.

const KIND_ROUND := "round_stone"
const KIND_SQUARE := "square_wood"


func generate(map: WorldMap, random: RandomNumberGenerator) -> void:
	_build_player_castle(map, random)


## ---------- Большой замок игрока (геометрия фиксирована боевой логикой) ----------

func _build_player_castle(map: WorldMap, random: RandomNumberGenerator) -> void:
	var cx := map.castle_position.x
	var cy := map.castle_position.y
	var hw := WorldMap.CASTLE_HALF_W
	var hh := WorldMap.CASTLE_HALF_H
	# Площадка вокруг замка: чистая трава (замок стоит на равнине).
	for y in range(cy - hh - 1, cy + hh + 2):
		for x in range(cx - hw - 1, cx + hw + 2):
			if x >= 0 and y >= 0 and x < map.columns and y < map.rows:
				map.set_tile(x, y, WorldMap.Tile.GRASS)
	# Кольцо стен 17x13.
	for x in range(cx - hw, cx + hw + 1):
		map.set_tile(x, cy - hh, WorldMap.Tile.WALL)
		map.set_tile(x, cy + hh, WorldMap.Tile.WALL)
	for y in range(cy - hh, cy + hh + 1):
		map.set_tile(cx - hw, y, WorldMap.Tile.WALL)
		map.set_tile(cx + hw, y, WorldMap.Tile.WALL)
	# Двор из булыжника (внутри стен).
	for y in range(cy - hh + 1, cy + hh):
		for x in range(cx - hw + 1, cx + hw):
			map.set_tile(x, y, WorldMap.Tile.COURTYARD)
	# Донжон: 3x3 клетки KEEP у северной стены.
	for y in range(cy - hh + 1, cy - hh + 4):
		for x in range(cx - 1, cx + 2):
			map.set_tile(x, y, WorldMap.Tile.KEEP)
	map.buildings.append({"kind": "keep", "cell": Vector2i(cx - 1, cy - hh + 1),
			"w": 3, "h": 3, "roof": "slate"})
	# Дорога-хребет: от ворот на юге к донжону.
	for y in range(cy - hh + 4, cy + hh):
		map.set_tile(cx - 1, y, WorldMap.Tile.ROAD)
		map.set_tile(cx, y, WorldMap.Tile.ROAD)
	# Ворота на юге (2 клетки, створки рисует рендер).
	map.set_tile(cx - 1, cy + hh, WorldMap.Tile.GATE)
	map.set_tile(cx, cy + hh, WorldMap.Tile.GATE)
	map.gate_cells = [Vector2i(cx - 1, cy + hh), Vector2i(cx, cy + hh)]
	# Дорога для обозов: от ворот до южного края карты, ширина 2.
	for y in range(cy + hh + 1, map.rows):
		map.set_tile(cx - 1, y, WorldMap.Tile.ROAD)
		map.set_tile(cx, y, WorldMap.Tile.ROAD)
	# ---------- Инфраструктура внутри стен ----------
	# Дома горожан: 4 дома 2x2 по углам двора.
	_add_house(map, random, Vector2i(cx - 6, cy - 4))
	_add_house(map, random, Vector2i(cx + 4, cy - 4))
	_add_house(map, random, Vector2i(cx - 6, cy + 2))
	_add_house(map, random, Vector2i(cx + 4, cy + 2))
	# Казарма гарнизона (запад) и амбар с припасами (восток).
	_add_building(map, Vector2i(cx - 6, cy - 1), "barracks", "red")
	_add_building(map, Vector2i(cx + 4, cy - 1), "granary", "thatch")
	# Рынок у южных ворот: телега торговца, ящики, бочки, вывеска.
	map.props.append({"kind": "cart", "cell": Vector2i(cx + 3, cy + 4), "variant": 0})
	map.props.append({"kind": "crate", "cell": Vector2i(cx + 2, cy + 4), "variant": 0})
	map.props.append({"kind": "crate", "cell": Vector2i(cx + 2, cy + 3), "variant": 0})
	map.props.append({"kind": "barrel", "cell": Vector2i(cx + 3, cy + 3), "variant": 0})
	map.props.append({"kind": "barrel", "cell": Vector2i(cx + 3, cy + 2), "variant": 0})
	map.props.append({"kind": "sign", "cell": Vector2i(cx + 2, cy + 2), "variant": 0})
	# Колодец в западной части двора, стог у амбара.
	map.props.append({"kind": "well", "cell": Vector2i(cx - 3, cy - 1), "variant": 0})
	map.props.append({"kind": "haystack", "cell": Vector2i(cx + 6, cy + 1), "variant": 0})
	# Деревья во внутренних углах двора + куст у колодца.
	for tree_cell in [Vector2i(cx - 7, cy - 5), Vector2i(cx + 7, cy - 5),
			Vector2i(cx - 7, cy + 5), Vector2i(cx + 7, cy + 5)]:
		map.props.append({"kind": "tree/oak", "cell": tree_cell,
				"variant": random.randi_range(0, 2)})
	map.props.append({"kind": "bush", "cell": Vector2i(cx - 4, cy - 2),
			"variant": random.randi_range(0, 2)})
	# Знамёна у ворот, донжона и на казарме.
	map.props.append({"kind": "banner/blue", "cell": Vector2i(cx - 3, cy + hh - 1), "variant": 0})
	map.props.append({"kind": "banner/blue", "cell": Vector2i(cx + 2, cy + hh - 1), "variant": 0})
	map.props.append({"kind": "banner/blue", "cell": Vector2i(cx - 3, cy - hh + 4), "variant": 2})
	map.props.append({"kind": "banner/blue", "cell": Vector2i(cx + 3, cy - hh + 4), "variant": 2})
	# Факелы вдоль дороги-хребта.
	for torch_cell in [Vector2i(cx - 2, cy + hh - 1), Vector2i(cx + 1, cy + hh - 1),
			Vector2i(cx - 2, cy + 1), Vector2i(cx + 1, cy + 1),
			Vector2i(cx - 2, cy - hh + 4), Vector2i(cx + 1, cy - hh + 4)]:
		map.props.append({"kind": "torch", "cell": torch_cell, "variant": 0})
	# ---------- Башни и точки подъёма ----------
	# Угловые круглые башни (2x2 спрайт, выступает за угол).
	for corner in [Vector2i(cx - hw, cy - hh), Vector2i(cx + hw, cy - hh),
			Vector2i(cx - hw, cy + hh), Vector2i(cx + hw, cy + hh)]:
		map.towers.append({"cell": corner, "kind": KIND_ROUND})
	# Срединные квадратные башни: север, восток, запад, юг (юг — восточнее ворот).
	for mid in [Vector2i(cx, cy - hh), Vector2i(cx + hw, cy),
			Vector2i(cx - hw, cy), Vector2i(cx + 3, cy + hh)]:
		map.towers.append({"cell": mid, "kind": KIND_SQUARE})
	# Знамя над донжоном (рендер рисует крышу-сланец и дверь).
	map.reserved_rects.append(Rect2i(cx - hw - 1, cy - hh - 1, hw * 2 + 3, hh * 2 + 3))


## Дом горожана: 2x2 клетки BUILDING + запись для крыши.
func _add_house(map: WorldMap, random: RandomNumberGenerator, cell: Vector2i) -> void:
	_add_building(map, cell, "house_a" if random.randf() < 0.5 else "house_b",
			"thatch" if random.randf() < 0.6 else "red")


func _add_building(map: WorldMap, cell: Vector2i, kind: String, roof: String) -> void:
	for dy in 2:
		for dx in 2:
			map.set_tile(cell.x + dx, cell.y + dy, WorldMap.Tile.BUILDING)
	map.buildings.append({"kind": kind, "cell": cell, "w": 2, "h": 2, "roof": roof})
