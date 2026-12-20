extends Control
## Картографическая схема экрана загрузки.
## С реальной картой совпадают только вершины стен и позиция ворот.
## Стены, башни, ворота, корона и природа берутся только из Textures/UI/HUD/Minimap.

const PAPER := Color("#f4e8d0")
const INK := Color("#2b2a28")
const FRAME := Color("#b49a70")
const ROAD_LIGHT := Color("#e4d0ae")
const ROAD := Color("#a8845a")
const ROAD_INK := Color("#6a4e32")
const MAP_ROTATION := 2.059488
const LONG_SPAN := 280.0
const WALL_ASPECT := 154.0 / 512.0
const GATE_ASPECT := 171.0 / 512.0
const HILL_ASPECT := 284.0 / 512.0
const CROWN_ASPECT := 448.0 / 512.0
const TUFT_ASPECT := 320.0 / 512.0
const SPRITES := {
	"tree": preload("res://Textures/UI/HUD/Minimap/tree.png"),
	"pine": preload("res://Textures/UI/HUD/Minimap/pine.png"),
	"bush": preload("res://Textures/UI/HUD/Minimap/bush.png"),
	"hill": preload("res://Textures/UI/HUD/Minimap/hill.png"),
	"tuft": preload("res://Textures/UI/HUD/Minimap/tuft.png"),
	"wall_1": preload("res://Textures/UI/HUD/Minimap/wall_1.png"),
	"wall_2": preload("res://Textures/UI/HUD/Minimap/wall_2.png"),
	"wall_3": preload("res://Textures/UI/HUD/Minimap/wall_3.png"),
	"tower_round": preload("res://Textures/UI/HUD/Minimap/tower_round.png"),
	"tower_square": preload("res://Textures/UI/HUD/Minimap/tower_square.png"),
	"gate": preload("res://Textures/UI/HUD/Minimap/gate.png"),
	"crown": preload("res://Textures/UI/HUD/Minimap/crown.png"),
}
const WALL_SPRITES := ["wall_1", "wall_2", "wall_3"]
const CLUSTERS: Array = [
	["hill", "pine", "tuft"],
	["tree", "bush", "tuft"],
	["pine", "bush", "tuft"],
	["hill", "tree", "bush"],
	["bush", "tuft", "tuft"],
	["pine", "tree", "bush"],
]

var _world_map: WorldMap
var _map_ready := false
var _map_visible := false
var _layout_key := ""
var _logged_identity := ""
var _frame := Rect2()
var _origin := Vector2.ZERO
var _focus := Vector2.ZERO
var _scale := 1.0
var _approach := Vector2.DOWN
var _tower_size := 24.0
var _gate_width := 40.0
var _gate_canvas := Vector2.ZERO
var _gate_edge := -1
var _has_gate := false
var _canvas_vertices := PackedVector2Array()
var _road_points := PackedVector2Array()
var _sprites: Array[Dictionary] = []
var _scenery_points: Array[Dictionary] = []
var _scenery_count := 0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	custom_minimum_size = Vector2(280.0, 320.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_map_contours(
	world_map: WorldMap, _outer: Array[Vector2], _kingdom: Array[Vector2]
) -> void:
	_world_map = world_map
	_map_ready = true
	_layout_key = ""
	queue_redraw()


func show_world_map(world_map: WorldMap) -> void:
	_world_map = world_map
	_map_visible = true
	_layout_key = ""
	queue_redraw()


func _draw() -> void:
	if not _map_ready or size.x < 32.0 or size.y < 32.0:
		return
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_draw_parchment()
	if not _map_visible or _world_map == null:
		return
	_ensure_layout()
	for sprite in _sprites:
		if int(sprite.get("rank", 0)) >= 4:
			break
		_blit(str(sprite["kind"]), sprite["at"], float(sprite["width"]), float(sprite["rotation"]))
	_draw_road()
	for sprite in _sprites:
		if int(sprite.get("rank", 0)) < 4:
			continue
		_blit(str(sprite["kind"]), sprite["at"], float(sprite["width"]), float(sprite["rotation"]))


func _draw_parchment() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	var outer := Rect2(Vector2(10.0, 10.0), size - Vector2(20.0, 20.0))
	if outer.size.x < 8.0 or outer.size.y < 8.0:
		return
	draw_rect(outer, INK, false, 2.0)
	draw_rect(outer.grow(-5.0), FRAME, false, 1.1)


func _ensure_layout() -> void:
	var gate_count := _world_map.gate_cells.size()
	var vertex_count := _world_map.castle_wall_vertices().size()
	var key := "%d|%d|%d|%d|%d|%d" % [
		int(size.x), int(size.y), _world_map.generation_revision,
		vertex_count, gate_count, _world_map.seed_value,
	]
	if key == _layout_key:
		return
	_layout_key = key
	_build_layout()
	var identity := "%d|%d|%d" % [_world_map.seed_value, _canvas_vertices.size(), gate_count]
	if identity == _logged_identity:
		return
	_logged_identity = identity
	GameLogger.info("Схема загрузки собрана", "ui/loading", {
		"seed": _world_map.seed_value,
		"vertices": _canvas_vertices.size(),
		"scenery": _scenery_count,
	})


func _build_layout() -> void:
	_sprites.clear()
	_scenery_points.clear()
	_canvas_vertices = PackedVector2Array()
	_road_points = PackedVector2Array()
	_scenery_count = 0
	_has_gate = false
	_gate_edge = -1
	var vertices := _world_map.castle_wall_vertices()
	if vertices.size() < 3:
		return
	var center := _world_map.castle_center_world()
	_focus = center
	var gate_world := _gate_world()
	_has_gate = _world_map.gate_cells.size() >= 2 or not _world_map.fortification_gatehouses.is_empty()
	_frame = Rect2(Vector2(18.0, 18.0), size - Vector2(36.0, 36.0))
	if _frame.size.x < 24.0 or _frame.size.y < 24.0:
		return
	var local: Array[Vector2] = []
	var minimum := Vector2(INF, INF)
	var maximum := Vector2(-INF, -INF)
	for vertex in vertices:
		var point := (_world_map.to_world(vertex) - center).rotated(MAP_ROTATION)
		local.append(point)
		minimum = minimum.min(point)
		maximum = maximum.max(point)
	var local_size := (maximum - minimum).max(Vector2.ONE)
	var fit := minf(_frame.size.x, _frame.size.y)
	_scale = fit * 0.52 / maxf(local_size.x, local_size.y)
	_origin = _frame.get_center()
	var gate_local := Vector2.ZERO
	if _has_gate:
		gate_local = (gate_world - center).rotated(MAP_ROTATION)
		_approach = gate_local.normalized()
		if _approach.length_squared() < 0.001:
			_approach = Vector2.DOWN
		_origin -= _approach * fit * 0.13
	else:
		_approach = Vector2.DOWN
	_fit_castle(local, gate_local, fit)
	for point in local:
		_canvas_vertices.append(_origin + point * _scale)
	var span := maxf(local_size.x, local_size.y) * _scale
	_tower_size = clampf(span * 0.125, 18.0, 42.0)
	_gate_width = _tower_size * 2.35
	if _has_gate:
		_gate_canvas = _origin + gate_local * _scale
		_gate_edge = _nearest_edge(vertices, gate_world)
		_build_road()
	_build_fortress(vertices)
	_build_scenery()
	_sprites.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("rank", 0)) < int(b.get("rank", 0))
	)


func _fit_castle(local: Array[Vector2], gate_local: Vector2, fit: float) -> void:
	for _attempt in 6:
		var pad := _frame.grow(-20.0)
		if pad.size.x < 8.0 or pad.size.y < 8.0:
			return
		var fits := true
		for point in local:
			if not pad.has_point(_origin + point * _scale):
				fits = false
				break
		var travel := 0.0
		if _has_gate:
			travel = _ray_distance(_origin + gate_local * _scale, _approach, _frame.grow(-8.0))
		if fits and (not _has_gate or travel >= fit * 0.2):
			return
		if not fits:
			_scale *= 0.88
		if _has_gate and travel < fit * 0.2:
			_origin -= _approach * 16.0


func _build_fortress(vertices: Array[Vector2i]) -> void:
	_add_sprite("crown", _origin, _tower_size * 1.45, 4, 0.0)
	var count := vertices.size()
	for index in count:
		var canvas_a: Vector2 = _canvas_vertices[index]
		var canvas_b: Vector2 = _canvas_vertices[(index + 1) % count]
		var edge := canvas_b - canvas_a
		var canvas_length := edge.length()
		if canvas_length <= 1.0:
			continue
		var direction := edge / canvas_length
		var world_length := _world_map.to_world(vertices[index]).distance_to(
			_world_map.to_world(vertices[(index + 1) % count])
		)
		var marks: Array[Dictionary] = [
			{"t": 0.0, "gap": _tower_size * 0.42},
			{"t": 1.0, "gap": _tower_size * 0.42},
		]
		var gate_t := 0.5
		if index == _gate_edge and _has_gate:
			gate_t = clampf((_gate_canvas - canvas_a).dot(edge) / edge.length_squared(), 0.08, 0.92)
			marks.append({"t": gate_t, "gap": _gate_width * 0.47})
		var long_span := world_length >= LONG_SPAN and canvas_length > _tower_size * 3.15
		if long_span and index == _gate_edge and _has_gate:
			var separation := absf(0.5 - gate_t) * canvas_length
			long_span = separation > _tower_size + _gate_width * 0.5
		if long_span:
			marks.append({"t": 0.5, "gap": _tower_size * 0.44})
			_add_sprite("tower_square", canvas_a.lerp(canvas_b, 0.5), _tower_size * 0.94,
					6, direction.angle())
		marks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a["t"]) < float(b["t"])
		)
		var sprite_base := posmod(index + _world_map.seed_value, WALL_SPRITES.size())
		for mark_index in range(marks.size() - 1):
			var left: Dictionary = marks[mark_index]
			var right: Dictionary = marks[mark_index + 1]
			var from := float(left["t"]) * canvas_length + float(left["gap"])
			var to := float(right["t"]) * canvas_length - float(right["gap"])
			if to - from < 8.0:
				continue
			_add_wall_run(canvas_a + direction * from, canvas_a + direction * to, sprite_base + mark_index)
		_add_sprite("tower_round", canvas_a, _tower_size, 7, 0.0)
	if _has_gate and _gate_edge >= 0 and _gate_edge < count:
		var tangent: Vector2 = _canvas_vertices[(_gate_edge + 1) % count] - _canvas_vertices[_gate_edge]
		_add_sprite("gate", _gate_canvas, _gate_width, 8, tangent.angle())


func _add_wall_run(start: Vector2, finish: Vector2, sprite_base: int) -> void:
	var span := finish - start
	var span_length := span.length()
	if span_length < 6.0:
		return
	var piece := clampf(_tower_size * 1.45, 18.0, 40.0)
	var count := maxi(1, roundi(span_length / piece))
	var step := span / float(count)
	var angle := span.angle()
	for index in count:
		var mid := start + step * (float(index) + 0.5)
		_add_sprite(WALL_SPRITES[posmod(sprite_base + index, WALL_SPRITES.size())],
				mid, step.length() + 0.8, 5, angle)


func _build_road() -> void:
	var gate_height := _gate_width * GATE_ASPECT
	var mouth := _gate_canvas + _approach * (gate_height * 0.62)
	var end := _ray_point(mouth, _approach, _frame.grow(-7.0))
	var distance := mouth.distance_to(end)
	if distance < 12.0:
		_road_points.append(_gate_canvas)
		_road_points.append(end)
		return
	var random := RandomNumberGenerator.new()
	random.seed = _world_map.seed_value ^ 0x51A7E11
	var side := Vector2(-_approach.y, _approach.x)
	var bend := 1.0 if random.randf() > 0.5 else -1.0
	var amplitude := clampf(distance * 0.22, 16.0, 56.0)
	var control_a := mouth + _approach * distance * 0.2 + side * amplitude * bend * 0.22
	var control_b := mouth + _approach * distance * 0.66 \
			+ side * amplitude * -bend * random.randf_range(0.75, 1.05)
	var limits := _frame.grow(-10.0)
	control_a = _clamp_point(control_a, limits)
	control_b = _clamp_point(control_b, limits)
	_road_points.append(_gate_canvas)
	var steps := 32
	for step in range(steps + 1):
		var t := float(step) / float(steps)
		_road_points.append(_clamp_point(_cubic(mouth, control_a, control_b, end, t), _frame.grow(-6.0)))


func _draw_road() -> void:
	if _road_points.size() < 2:
		return
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var band := clampf(_tower_size * 0.3, 5.0, 10.0)
	draw_polyline(_road_points, ROAD_LIGHT, band + 3.0, true)
	draw_polyline(_road_points, ROAD, band, true)
	_draw_dashed(_road_points, ROAD_INK, maxf(1.4, band * 0.28), 7.0, 5.0)


func _build_scenery() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = _world_map.seed_value ^ 0xC0FFEE
	_scatter_around_castle(random)
	_scatter_along_road(random)
	for attempt in 12:
		var point := Vector2(
			random.randf_range(_frame.position.x + 18.0, _frame.end.x - 18.0),
			random.randf_range(_frame.position.y + 18.0, _frame.end.y - 18.0)
		)
		if _can_place(point, _tower_size * 0.9, 1.05):
			_add_cluster(point, random, attempt)


func _scatter_around_castle(random: RandomNumberGenerator) -> void:
	var count := _canvas_vertices.size()
	for index in count:
		var canvas_a: Vector2 = _canvas_vertices[index]
		var canvas_b: Vector2 = _canvas_vertices[(index + 1) % count]
		var outward := _outward_normal(canvas_a, canvas_b)
		var stations: Array[float] = [0.5]
		if index == _gate_edge:
			stations = [0.18, 0.82]
		for station in stations:
			var base := canvas_a.lerp(canvas_b, station)
			for multiplier in [1.5, 2.0, 2.5]:
				var anchor: Vector2 = base + outward * _tower_size * multiplier
				if _can_place(anchor, _tower_size * 0.75, 0.9):
					_add_cluster(anchor, random, index + int(station * 10.0))
					break


func _scatter_along_road(random: RandomNumberGenerator) -> void:
	if _road_points.size() < 2:
		return
	var travelled := 0.0
	var next_mark := _tower_size * 2.5
	var side_sign := 1.0 if random.randf() > 0.5 else -1.0
	var pattern := 1
	for index in range(1, _road_points.size()):
		var start: Vector2 = _road_points[index - 1]
		var finish: Vector2 = _road_points[index]
		var span := finish - start
		var length := span.length()
		if length <= 0.001:
			continue
		var direction := span / length
		var normal := Vector2(-direction.y, direction.x)
		while travelled + length >= next_mark:
			var at := start + direction * (next_mark - travelled)
			if at.distance_to(_gate_canvas) > _tower_size * 1.8:
				var offset := normal * side_sign * _tower_size * random.randf_range(1.2, 1.75)
				_add_cluster(at + offset, random, pattern)
				pattern += 1
			side_sign = -side_sign
			next_mark += random.randf_range(_tower_size * 2.1, _tower_size * 3.2)
		travelled += length


func _add_cluster(anchor: Vector2, random: RandomNumberGenerator, pattern_index: int) -> void:
	var pattern: Array = CLUSTERS[posmod(pattern_index, CLUSTERS.size())]
	for item_index in pattern.size():
		var kind := str(pattern[item_index])
		var width := _icon_width(kind) * random.randf_range(0.9, 1.12)
		var at := anchor
		if item_index == 0:
			if not _can_place(anchor, width * 0.5, 0.82):
				return
		else:
			var found := false
			var base_angle := random.randf() * TAU
			for attempt in 6:
				var angle := base_angle + float(attempt) * TAU / 6.0
				var radius := _tower_size * random.randf_range(0.32, 0.58)
				var candidate := anchor + Vector2.from_angle(angle) * radius
				if _can_place(candidate, width * 0.45, 0.34):
					at = candidate
					found = true
					break
			if not found:
				continue
		var rotation := 0.0
		if kind == "hill":
			rotation = random.randf_range(-0.16, 0.16)
		_add_sprite(kind, at, width, _icon_rank(kind), rotation)


func _can_place(point: Vector2, radius: float, spacing: float) -> bool:
	if not _frame.grow(-8.0).has_point(point):
		return false
	if _near_castle(point, _tower_size * 0.64 + radius * 0.2):
		return false
	if _has_gate and point.distance_to(_gate_canvas) < _gate_width * 0.58 + radius:
		return false
	if _road_points.size() >= 2 \
			and _distance_to_polyline(point, _road_points) < 7.5 + radius * 0.62:
		return false
	for existing in _scenery_points:
		var other_radius := float(existing["radius"])
		if point.distance_to(existing["point"]) < maxf(radius, other_radius) * spacing * 2.0:
			return false
	return true


func _near_castle(point: Vector2, clearance: float) -> bool:
	if _canvas_vertices.size() < 3:
		return false
	if Geometry2D.is_point_in_polygon(point, _canvas_vertices):
		return true
	var count := _canvas_vertices.size()
	for index in count:
		if _distance_to_segment(point, _canvas_vertices[index],
				_canvas_vertices[(index + 1) % count]) < clearance:
			return true
	return false


func _outward_normal(start: Vector2, finish: Vector2) -> Vector2:
	var edge := finish - start
	if edge.length_squared() < 0.001:
		return _approach
	var normal := Vector2(-edge.y, edge.x).normalized()
	if normal.dot((start + finish) * 0.5 - _origin) < 0.0:
		normal = -normal
	return normal


func _gate_world() -> Vector2:
	if _world_map.gate_cells.size() >= 2:
		return (
			_world_map.to_world(_world_map.gate_cells[0])
			+ _world_map.to_world(_world_map.gate_cells[1])
		) * 0.5
	if not _world_map.fortification_gatehouses.is_empty():
		return _world_map.fortification_gatehouses[0].get("outer_center", _world_map.castle_center_world())
	return _world_map.castle_center_world()


func _nearest_edge(vertices: Array[Vector2i], point: Vector2) -> int:
	var best := 0
	var best_distance := INF
	for index in vertices.size():
		var start := _world_map.to_world(vertices[index])
		var finish := _world_map.to_world(vertices[(index + 1) % vertices.size()])
		var distance := _distance_to_segment(point, start, finish)
		if distance < best_distance:
			best_distance = distance
			best = index
	return best


func _add_sprite(kind: String, at: Vector2, width: float, rank: int, rotation: float) -> void:
	if width < 1.0:
		return
	_sprites.append({
		"kind": kind,
		"at": at,
		"width": width,
		"rotation": rotation,
		"rank": rank,
	})
	if rank < 4:
		_scenery_points.append({"point": at, "radius": width * 0.5})
		_scenery_count += 1


func _icon_width(kind: String) -> float:
	match kind:
		"hill":
			return _tower_size * 1.7
		"tree":
			return _tower_size * 0.95
		"pine":
			return _tower_size * 1.05
		"bush":
			return _tower_size * 0.54
		"tuft":
			return _tower_size * 0.4
		_:
			return _tower_size


func _icon_rank(kind: String) -> int:
	match kind:
		"hill":
			return 0
		"tree", "pine":
			return 1
		"bush":
			return 2
		_:
			return 3


func _blit(kind: String, at: Vector2, width: float, rotation: float) -> void:
	var texture := SPRITES.get(kind) as Texture2D
	if texture == null:
		GameLogger.error("Нет текстуры схемы загрузки", "ui/loading", {"kind": kind})
		push_error("Missing loading-map sprite: " + kind)
		return
	var height := width * _aspect(kind)
	if width < 0.5 or height < 0.5:
		return
	draw_set_transform(at, rotation, Vector2(width / texture.get_width(), height / texture.get_height()))
	draw_texture(texture, -texture.get_size() * 0.5)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _aspect(kind: String) -> float:
	match kind:
		"wall_1", "wall_2", "wall_3":
			return WALL_ASPECT
		"gate":
			return GATE_ASPECT
		"hill":
			return HILL_ASPECT
		"crown":
			return CROWN_ASPECT
		"tuft":
			return TUFT_ASPECT
		_:
			return 1.0


func _draw_dashed(
	points: PackedVector2Array, color: Color, width: float, dash: float, gap: float
) -> void:
	var draw_dash := true
	var remain := dash
	for index in range(1, points.size()):
		var start: Vector2 = points[index - 1]
		var finish: Vector2 = points[index]
		var span := finish - start
		var length := span.length()
		if length <= 0.001:
			continue
		var direction := span / length
		var travelled := 0.0
		while travelled < length - 0.001:
			var step := minf(remain, length - travelled)
			if draw_dash:
				var segment_start := start + direction * travelled
				draw_line(segment_start, segment_start + direction * step, color, width, true)
			travelled += step
			remain -= step
			if remain <= 0.001:
				draw_dash = not draw_dash
				remain = dash if draw_dash else gap


func _cubic(p0: Vector2, control_a: Vector2, control_b: Vector2, p3: Vector2, t: float) -> Vector2:
	var inverse := 1.0 - t
	return (
		p0 * inverse * inverse * inverse
		+ control_a * 3.0 * inverse * inverse * t
		+ control_b * 3.0 * inverse * t * t
		+ p3 * t * t * t
	)


func _ray_point(origin: Vector2, direction: Vector2, bounds: Rect2) -> Vector2:
	var distance := _ray_distance(origin, direction, bounds)
	if distance <= 0.0:
		return _clamp_point(origin, bounds)
	return origin + direction.normalized() * distance


func _ray_distance(origin: Vector2, direction: Vector2, bounds: Rect2) -> float:
	var dir := direction.normalized()
	var best := INF
	if absf(dir.x) > 0.0001:
		for edge_x in [bounds.position.x, bounds.end.x]:
			var along: float = (edge_x - origin.x) / dir.x
			if along <= 0.5:
				continue
			var y: float = origin.y + dir.y * along
			if y >= bounds.position.y - 0.01 and y <= bounds.end.y + 0.01:
				best = minf(best, along)
	if absf(dir.y) > 0.0001:
		for edge_y in [bounds.position.y, bounds.end.y]:
			var along: float = (edge_y - origin.y) / dir.y
			if along <= 0.5:
				continue
			var x: float = origin.x + dir.x * along
			if x >= bounds.position.x - 0.01 and x <= bounds.end.x + 0.01:
				best = minf(best, along)
	if is_inf(best):
		return 0.0
	return maxf(best - 2.0, 8.0)


func _clamp_point(point: Vector2, bounds: Rect2) -> Vector2:
	return Vector2(
		clampf(point.x, bounds.position.x, bounds.end.x),
		clampf(point.y, bounds.position.y, bounds.end.y)
	)


func _distance_to_polyline(point: Vector2, points: PackedVector2Array) -> float:
	var best := INF
	for index in range(1, points.size()):
		best = minf(best, _distance_to_segment(point, points[index - 1], points[index]))
	return best


func _distance_to_segment(point: Vector2, start: Vector2, finish: Vector2) -> float:
	var edge := finish - start
	var length_squared := edge.length_squared()
	if length_squared <= 0.001:
		return point.distance_to(start)
	var ratio := clampf((point - start).dot(edge) / length_squared, 0.0, 1.0)
	return point.distance_to(start + edge * ratio)
