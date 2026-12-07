extends RefCounted


class Mulberry32:
	extends RefCounted

	var state: int

	func _init(seed: int) -> void:
		state = seed & 0xffffffff

	func next_float() -> float:
		state = (state + 0x6d2b79f5) & 0xffffffff
		var value := state
		value = _imul(value ^ (value >> 15), value | 1)
		value = ((value + _imul(value ^ (value >> 7), value | 61)) & 0xffffffff) ^ value
		value = value ^ (value >> 14)
		return float(value & 0xffffffff) / 4294967296.0

	func _imul(left: int, right: int) -> int:
		return (left * right) & 0xffffffff


static func generate_castle(options: Dictionary) -> Dictionary:
	var outer: Array = options.get("outer", [])
	var kingdom: Array = options.get("kingdom", [])
	if kingdom.size() < 3 or outer.size() < 3:
		return {}
	var scale := _scale_of(outer)
	var random := Mulberry32.new(
		(int(options.get("seed", 1)) if int(options.get("seed", 1)) != 0 else 1) * 7919 + 13
	)
	var tile_length := 40.0 * scale * 1.45
	var wall_height := 12.0 * scale * 1.45
	var tower_offset := 13.0 * scale * 1.45
	var gate_length := 48.0 * scale * 1.45
	var center := Vector2.ZERO
	for point: Vector2 in kingdom:
		center += point
	center /= float(kingdom.size())

	var edges: Array[Dictionary] = []
	for index in kingdom.size():
		var start: Vector2 = kingdom[index]
		var finish: Vector2 = kingdom[(index + 1) % kingdom.size()]
		var length := start.distance_to(finish)
		if length <= 0.0:
			return {}
		var direction := (finish - start) / length
		var normal := Vector2(direction.y, -direction.x)
		if normal.dot((start + finish) * 0.5 - center) < 0.0:
			normal = -normal
		edges.append(
			{
				"a": start,
				"length": length,
				"u": direction,
				"n": normal,
				"angle": rad_to_deg(atan2(normal.x, -normal.y))
			}
		)

	var candidates: Array[int] = []
	for index in edges.size():
		if float(edges[index]["length"]) > 110.0 * scale:
			candidates.append(index)
	var gate_edge_index := 0
	if not candidates.is_empty():
		gate_edge_index = candidates[int(random.next_float() * candidates.size())]

	var walls: Array[Dictionary] = []
	var towers: Array[Dictionary] = []
	var gate: Dictionary = {}
	for index in edges.size():
		var edge: Dictionary = edges[index]
		var edge_length := float(edge["length"])
		if index == gate_edge_index:
			var gate_start := edge_length * (0.35 + 0.3 * random.next_float())
			var gate_start_adjusted := maxf(tower_offset, gate_start - gate_length * 0.5)
			var gate_end := gate_start_adjusted + gate_length
			var gate_center := _edge_point(edge, gate_start_adjusted + gate_length * 0.5)
			if gate_end > edge_length - tower_offset:
				gate_end = edge_length - tower_offset
				gate_start_adjusted = gate_end - gate_length
				gate_center = _edge_point(edge, gate_start_adjusted + gate_length * 0.5)
			gate = {
				"t": "gate",
				"x": gate_center.x,
				"y": gate_center.y,
				"a": float(edge["angle"]),
				"len": gate_length,
				"h": 16.0 * scale * 1.45,
				"n": edge["n"]
			}
			_fill_wall_segment(
				edge, tower_offset, gate_start_adjusted, tile_length, wall_height, random, walls
			)
			_fill_wall_segment(
				edge, gate_end, edge_length - tower_offset, tile_length, wall_height, random, walls
			)
		else:
			_fill_wall_segment(
				edge,
				tower_offset,
				edge_length - tower_offset,
				tile_length,
				wall_height,
				random,
				walls
			)

	for index in kingdom.size():
		var point: Vector2 = kingdom[index]
		var tower_kind := "tower_round" if random.next_float() < 0.6 else "tower_square"
		var tower_size := 28.0 * scale * 1.45 * (0.95 + 0.25 * random.next_float())
		towers.append(
			{
				"t": tower_kind,
				"x": point.x,
				"y": point.y,
				"s": tower_size,
				"a": float(edges[index]["angle"])
			}
		)

	var road: Array[Vector2] = []
	if not gate.is_empty():
		var outward: Vector2 = gate["n"]
		var perpendicular := Vector2(-outward.y, outward.x)
		road.append(Vector2(gate["x"], gate["y"]) + outward * 8.0 * scale * 1.45)
		var distance := 8.0 * scale * 1.45
		var step := 38.0 * scale
		for _index in range(1, 80):
			distance += step
			var offset := (random.next_float() - 0.5) * 34.0 * scale
			var point := Vector2(gate["x"], gate["y"]) + outward * distance + perpendicular * offset
			if not _inside(point, outer) or _edge_distance(point, outer) < 10.0 * scale:
				break
			road.append(point)
		var last: Vector2 = road[road.size() - 1]
		var end := last
		for _index in 400:
			if not _inside(end + outward * 4.0, outer) or _edge_distance(end, outer) <= 3.0:
				break
			end += outward * 4.0
		road.append(end)
	return {"walls": walls, "towers": towers, "gate": gate, "road": road}


static func generate(options: Dictionary) -> Array[Dictionary]:
	var outer: Array = options.get("outer", [])
	var kingdom: Array = options.get("kingdom", [])
	var density := float(options.get("density", 1.0))
	if outer.size() < 3 or density <= 0.0:
		return []
	var seed := int(options.get("seed", 1))
	var random := Mulberry32.new(seed if seed != 0 else 1)
	var bounds := _bounds(outer)
	var scale := _scale_of(outer)
	var has_castle := bool(options.get("castle", true))
	var castle := generate_castle(options) if has_castle else {}
	var road_points: Array = castle.get("road", [])
	var items: Array[Dictionary] = []
	var placed: Array[Vector2] = []

	for _forest_index in roundi(7.0 * density):
		var center := _random_point(bounds, random)
		var tries := 0
		while (
			not _can_place(center, 30.0, outer, kingdom, road_points, has_castle, scale)
			and tries < 300
		):
			center = _random_point(bounds, random)
			tries += 1
		var radius := _random_range(35.0, 80.0, scale, random)
		var target_count := roundi(_random_range(14.0, 34.0, 1.0, random) * density)
		var pine_bias := random.next_float() < 0.4
		var added := 0
		tries = 0
		while added < target_count and tries < target_count * 12:
			tries += 1
			var point := center + Vector2(_gaussian(random), _gaussian(random)) * radius
			if (
				not _can_place(point, 16.0, outer, kingdom, road_points, has_castle, scale)
				or not _is_free(point, 13.0, scale, placed)
			):
				continue
			placed.append(point)
			added += 1
			var pine := random.next_float() < (0.7 if pine_bias else 0.25)
			items.append(
				{
					"t": "pine" if pine else "tree",
					"x": point.x,
					"y": point.y,
					"s":
					(
						_random_range(15.0, 21.0, scale, random)
						if pine
						else _random_range(14.0, 22.0, scale, random)
					)
				}
			)

	var added_singles := 0
	var tries_singles := 0
	var target_singles := roundi(16.0 * density)
	while added_singles < target_singles and tries_singles < 500:
		tries_singles += 1
		var point := _random_point(bounds, random)
		if (
			not _can_place(point, 16.0, outer, kingdom, road_points, has_castle, scale)
			or not _is_free(point, 40.0, scale, placed)
		):
			continue
		placed.append(point)
		added_singles += 1
		items.append(
			{
				"t": "bush" if random.next_float() < 0.3 else "tree",
				"x": point.x,
				"y": point.y,
				"s": _random_range(10.0, 15.0, scale, random)
			}
		)

	var hills: Array[Vector2] = []
	var added_hills := 0
	var tries_hills := 0
	var target_hills := roundi(24.0 * density)
	while added_hills < target_hills and tries_hills < 900:
		tries_hills += 1
		var point := _random_point(bounds, random)
		if (
			not _can_place(point, 26.0, outer, kingdom, road_points, has_castle, scale)
			or not _is_free(point, 22.0, scale, placed)
		):
			continue
		if not _all_points_at_distance(hills, point, 70.0 * scale):
			continue
		hills.append(point)
		placed.append(point)
		added_hills += 1
		items.append(
			{"t": "hill", "x": point.x, "y": point.y, "w": _random_range(30.0, 46.0, scale, random)}
		)

	var tufts: Array[Vector2] = []
	var added_tufts := 0
	var tries_tufts := 0
	var target_tufts := roundi(110.0 * density)
	while added_tufts < target_tufts and tries_tufts < 2500:
		tries_tufts += 1
		var point := _random_point(bounds, random)
		if (
			not _can_place(point, 14.0, outer, kingdom, road_points, has_castle, scale)
			or not _is_free(point, 12.0, scale, placed)
		):
			continue
		if not _all_points_at_distance(tufts, point, 26.0 * scale):
			continue
		tufts.append(point)
		added_tufts += 1
		items.append(
			{"t": "tuft", "x": point.x, "y": point.y, "w": _random_range(10.0, 15.0, scale, random)}
		)
	items.sort_custom(_sort_by_y)
	return items


static func _fill_wall_segment(
	edge: Dictionary,
	start: float,
	finish: float,
	tile_length: float,
	wall_height: float,
	random: Mulberry32,
	walls: Array[Dictionary]
) -> void:
	var length := finish - start
	if length < tile_length * 0.4:
		return
	var count := maxi(1, roundi(length / tile_length))
	var width := length / count
	for index in count:
		var point := _edge_point(edge, start + width * (index + 0.5))
		var roll := random.next_float()
		walls.append(
			{
				"t": "wall_3" if roll < 0.14 else "wall_2" if roll < 0.38 else "wall_1",
				"x": point.x,
				"y": point.y,
				"a": float(edge["angle"]),
				"len": width + 0.8,
				"h": wall_height
			}
		)


static func _edge_point(edge: Dictionary, distance: float) -> Vector2:
	return Vector2(edge["a"]) + Vector2(edge["u"]) * distance


static func _can_place(
	point: Vector2,
	margin: float,
	outer: Array,
	kingdom: Array,
	road: Array,
	has_castle: bool,
	scale: float
) -> bool:
	var scaled_margin := margin * scale
	var kingdom_margin := (margin + (16.0 if has_castle else 0.0)) * scale
	return (
		_inside(point, outer)
		and _edge_distance(point, outer) > scaled_margin
		and (
			kingdom.is_empty()
			or (not _inside(point, kingdom) and _edge_distance(point, kingdom) > kingdom_margin)
		)
		and (road.size() < 2 or _segment_distance(point, road) > (margin + 8.0) * scale)
	)


static func _is_free(
	point: Vector2, minimum_distance: float, scale: float, placed: Array[Vector2]
) -> bool:
	for existing: Vector2 in placed:
		if point.distance_to(existing) < minimum_distance * scale:
			return false
	return true


static func _all_points_at_distance(
	points: Array[Vector2], point: Vector2, minimum_distance: float
) -> bool:
	for existing: Vector2 in points:
		if point.distance_to(existing) < minimum_distance:
			return false
	return true


static func _inside(point: Vector2, polygon: Array) -> bool:
	var contained := false
	var previous := polygon.size() - 1
	for index in polygon.size():
		var a: Vector2 = polygon[index]
		var b: Vector2 = polygon[previous]
		if (
			(a.y > point.y) != (b.y > point.y)
			and point.x < (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x
		):
			contained = not contained
		previous = index
	return contained


static func _edge_distance(point: Vector2, polygon: Array) -> float:
	var minimum := 1.0e9
	for index in polygon.size():
		var start: Vector2 = polygon[index]
		var finish: Vector2 = polygon[(index + 1) % polygon.size()]
		var edge := finish - start
		var length_squared := edge.length_squared()
		if length_squared <= 0.0:
			continue
		var t := clampf((point - start).dot(edge) / length_squared, 0.0, 1.0)
		minimum = minf(minimum, point.distance_to(start + edge * t))
	return minimum


static func _segment_distance(point: Vector2, points: Array) -> float:
	var minimum := 1.0e9
	for index in range(points.size() - 1):
		var start: Vector2 = points[index]
		var edge: Vector2 = points[index + 1] - start
		var length_squared := edge.length_squared()
		var t := clampf((point - start).dot(edge) / maxf(length_squared, 1.0), 0.0, 1.0)
		minimum = minf(minimum, point.distance_to(start + edge * t))
	return minimum


static func _random_point(bounds: Rect2, random: Mulberry32) -> Vector2:
	return Vector2(
		bounds.position.x + random.next_float() * bounds.size.x,
		bounds.position.y + random.next_float() * bounds.size.y
	)


static func _random_range(start: float, finish: float, scale: float, random: Mulberry32) -> float:
	return (start + random.next_float() * (finish - start)) * scale


static func _gaussian(random: Mulberry32) -> float:
	return (random.next_float() + random.next_float() + random.next_float() - 1.5) * 1.4


static func _bounds(points: Array) -> Rect2:
	var minimum := Vector2(points[0])
	var maximum := minimum
	for point: Vector2 in points:
		minimum = minimum.min(point)
		maximum = maximum.max(point)
	return Rect2(minimum, maximum - minimum)


static func _scale_of(outer: Array) -> float:
	var bounds := _bounds(outer)
	return sqrt(maxf(0.0, bounds.size.x * bounds.size.y / (810.0 * 860.0)))


static func _sort_by_y(left: Dictionary, right: Dictionary) -> bool:
	return float(left["y"]) < float(right["y"])
