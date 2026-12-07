extends Control

const PAPER := Color("#f4e8d0")
const INK := Color("#2b2a28")
const TAN := Color("#e4cb9a")
const BROWN := Color("#5a4a32")
const GRASS := Color("#b9a37a")
const SPRITES := {
	"tree": preload("res://assets_improved/aldmark_pack/textures/tree.png"),
	"pine": preload("res://assets_improved/aldmark_pack/textures/pine.png"),
	"bush": preload("res://assets_improved/aldmark_pack/textures/bush.png"),
	"hill": preload("res://assets_improved/aldmark_pack/textures/hill.png"),
	"tuft": preload("res://assets_improved/aldmark_pack/textures/tuft.png"),
	"wall_1": preload("res://assets_improved/aldmark_pack/textures/wall_1.png"),
	"wall_2": preload("res://assets_improved/aldmark_pack/textures/wall_2.png"),
	"wall_3": preload("res://assets_improved/aldmark_pack/textures/wall_3.png"),
	"tower_round": preload("res://assets_improved/aldmark_pack/textures/tower_round.png"),
	"tower_square": preload("res://assets_improved/aldmark_pack/textures/tower_square.png"),
	"gate": preload("res://assets_improved/aldmark_pack/textures/gate.png"),
	"crown": preload("res://assets_improved/aldmark_pack/textures/crown.png"),
}

var _outer: Array[Vector2] = []
var _kingdom: Array[Vector2] = []
var _nature: Array[Dictionary] = []
var _castle: Dictionary = {}
var _road: Array = []
var _shown_nature_count := 0
var _elapsed := 0.0
var _appearance_started_at: Array[float] = []
var _map_ready := false
var _castle_visible := false
var _road_visible := false
var _rivers_visible := false
var _world_map: WorldMap


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	custom_minimum_size = Vector2(280.0, 280.0)


func set_map_contours(world_map: WorldMap, outer: Array[Vector2], kingdom: Array[Vector2]) -> void:
	_world_map = world_map
	_outer = outer
	_kingdom = kingdom
	_map_ready = true
	queue_redraw()


func show_castle(castle: Dictionary) -> void:
	_castle = castle
	_castle_visible = true
	queue_redraw()


func show_road(road: Array) -> void:
	_road = road
	_road_visible = true
	_rivers_visible = true
	queue_redraw()


func reveal_nature(items: Array[Dictionary], count: int) -> void:
	_nature = items
	_shown_nature_count = clampi(count, 0, items.size())
	while _appearance_started_at.size() < _shown_nature_count:
		_appearance_started_at.append(_elapsed)
	queue_redraw()


func _process(delta: float) -> void:
	if _shown_nature_count > 0:
		_elapsed += delta
		queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PAPER)
	if not _map_ready or _outer.size() < 3:
		return
	var transformed_outer := _transform_polygon(_outer)
	draw_colored_polygon(transformed_outer, PAPER)
	_draw_outline(transformed_outer, INK, 5.0)
	if _kingdom.size() >= 3:
		var transformed_kingdom := _transform_polygon(_kingdom)
		draw_colored_polygon(transformed_kingdom, TAN)
		_draw_outline(transformed_kingdom, INK, 3.0)
	_draw_actual_rivers()
	if _road_visible:
		_draw_road()
	_draw_nature()
	if _castle_visible:
		_draw_castle()


func _draw_actual_rivers() -> void:
	if not _rivers_visible or _world_map == null:
		return
	for river: Array in _world_map.rivers:
		var points := PackedVector2Array()
		for cell: Vector2i in river:
			points.append(_map_to_canvas(_world_map.to_world(cell)))
		if points.size() > 1:
			draw_polyline(points, GRASS, maxf(2.0, _map_scale() * 18.0), true)


func _draw_road() -> void:
	if _road.size() < 2:
		return
	var points := PackedVector2Array()
	for point: Vector2 in _road:
		points.append(_map_to_canvas(point))
	draw_polyline(points, BROWN, maxf(1.5, _map_scale() * 18.0), true)


func _draw_nature() -> void:
	var count := mini(_shown_nature_count, _nature.size())
	for index in count:
		var item := _nature[index]
		var started := _appearance_started_at[index]
		var progress := clampf((_elapsed - started) / 0.18, 0.0, 1.0)
		if progress <= 0.0:
			continue
		_draw_sprite_item(item, progress, lerpf(0.82, 1.0, progress))


func _draw_castle() -> void:
	for wall: Dictionary in _castle.get("walls", []):
		var size_world := Vector2(float(wall["len"]), float(wall["h"]))
		_draw_sprite(
			str(wall["t"]),
			Vector2(float(wall["x"]), float(wall["y"])),
			size_world,
			deg_to_rad(float(wall["a"]))
		)
	var gate: Dictionary = _castle.get("gate", {})
	if not gate.is_empty():
		_draw_sprite(
			"gate",
			Vector2(float(gate["x"]), float(gate["y"])),
			Vector2(float(gate["len"]), float(gate["h"])),
			deg_to_rad(float(gate["a"]))
		)
	for tower: Dictionary in _castle.get("towers", []):
		var tower_size := float(tower["s"])
		var rotation := deg_to_rad(float(tower["a"])) if str(tower["t"]) == "tower_square" else 0.0
		_draw_sprite(
			str(tower["t"]),
			Vector2(float(tower["x"]), float(tower["y"])),
			Vector2(tower_size, tower_size),
			rotation
		)
	if not _kingdom.is_empty():
		var center := Vector2.ZERO
		for point in _kingdom:
			center += point
		center /= float(_kingdom.size())
		var crown_size := 36.0 * _castle_scale()
		_draw_sprite("crown", center, Vector2(crown_size, crown_size * 0.875), 0.0)


func _draw_sprite_item(item: Dictionary, alpha: float, scale: float) -> void:
	var kind := str(item["t"])
	var point := Vector2(float(item["x"]), float(item["y"]))
	var width := float(item.get("s", item.get("w", 16.0))) * scale
	var height := width
	if kind == "hill":
		height = width * 0.56
	elif kind == "tuft":
		height = width * 0.625
	var rotation := deg_to_rad(float(item.get("a", 0.0)))
	_draw_sprite(kind, point, Vector2(width, height), rotation, alpha)


func _draw_sprite(
	kind: String, point: Vector2, dimensions: Vector2, rotation: float, alpha: float = 1.0
) -> void:
	var texture: Texture2D = SPRITES.get(kind)
	if texture == null:
		push_error("Missing Aldmark minimap sprite: " + kind)
		return
	var center := _map_to_canvas(point)
	var map_scale := _map_scale()
	var destination_size := dimensions * map_scale
	if destination_size.x < 0.2 or destination_size.y < 0.2:
		return
	draw_set_transform(
		center,
		rotation,
		Vector2(destination_size.x / texture.get_width(), destination_size.y / texture.get_height())
	)
	draw_texture(texture, -texture.get_size() * 0.5, Color(1.0, 1.0, 1.0, alpha))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_outline(points: PackedVector2Array, color: Color, width: float) -> void:
	if points.is_empty():
		return
	var closed := points.duplicate()
	closed.append(points[0])
	draw_polyline(closed, color, maxf(1.0, width * _map_scale()), true)


func _transform_polygon(polygon: Array[Vector2]) -> PackedVector2Array:
	var transformed := PackedVector2Array()
	for point in polygon:
		transformed.append(_map_to_canvas(point))
	return transformed


func _map_to_canvas(point: Vector2) -> Vector2:
	var bounds := _map_bounds()
	var scale := _map_scale()
	var origin := (size - bounds.size * scale) * 0.5 - bounds.position * scale
	return origin + point * scale


func _map_scale() -> float:
	var bounds := _map_bounds()
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return 1.0
	return minf((size.x - 28.0) / bounds.size.x, (size.y - 28.0) / bounds.size.y)


func _map_bounds() -> Rect2:
	if _outer.is_empty():
		return Rect2(Vector2.ZERO, Vector2.ONE)
	var minimum := _outer[0]
	var maximum := _outer[0]
	for point in _outer:
		minimum = minimum.min(point)
		maximum = maximum.max(point)
	return Rect2(minimum, maximum - minimum)


func _castle_scale() -> float:
	if _outer.size() < 3:
		return 1.0
	var width := _map_bounds().size.x
	return sqrt(maxf(width * _map_bounds().size.y, 0.0) / (810.0 * 860.0))
