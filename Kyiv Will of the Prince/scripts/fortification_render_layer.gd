class_name FortificationRenderLayer
extends Node2D
## Отдельный CanvasItem для корректного Z-порядка стен, ворот и башен.

enum Part { WALLS, GATES, TOWERS, SELECTION }

const FortificationSystem = preload("res://scripts/worldgen/fortification_system.gd")
const WALL_TILE_LENGTH := FortificationSystem.WALL_THICKNESS

var world_map: WorldMap
var structures_texture: Texture2D
var frames: Dictionary = {}
var wood_round_tower_texture: Texture2D
var stone_square_tower_texture: Texture2D
var wood_gatehouse_texture: Texture2D
var stone_gatehouse_texture: Texture2D
var part := Part.WALLS
var selected_gatehouse_index := -1


func configure(p_map: WorldMap, p_texture: Texture2D, p_frames: Dictionary,
		p_wood_round_tower: Texture2D, p_stone_square_tower: Texture2D,
		p_wood_gatehouse: Texture2D, p_stone_gatehouse: Texture2D,
		p_part: int, p_z_index: int) -> void:
	world_map = p_map
	structures_texture = p_texture
	frames = p_frames
	wood_round_tower_texture = p_wood_round_tower
	stone_square_tower_texture = p_stone_square_tower
	wood_gatehouse_texture = p_wood_gatehouse
	stone_gatehouse_texture = p_stone_gatehouse
	part = p_part
	z_index = p_z_index
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	queue_redraw()


func _draw() -> void:
	if world_map == null or structures_texture == null:
		return
	match part:
		Part.WALLS:
			for segment: Dictionary in world_map.wall_segments:
				_draw_wall_segment(segment)
		Part.GATES:
			for gatehouse: Dictionary in world_map.fortification_gatehouses:
				_draw_gatehouse(gatehouse)
		Part.TOWERS:
			for tower: Dictionary in world_map.towers:
				_draw_tower(tower)
		Part.SELECTION:
			_draw_gate_selection()


func _draw_gate_selection() -> void:
	if selected_gatehouse_index < 0 \
			or selected_gatehouse_index >= world_map.fortification_gatehouses.size():
		return
	var gatehouse: Dictionary = world_map.fortification_gatehouses[
			selected_gatehouse_index]
	var width := float(gatehouse.get("width", FortificationSystem.GATE_WIDTH)) \
			+ FortificationSystem.WALL_THICKNESS * 2.0
	var tangent: Vector2 = gatehouse.get("tangent", Vector2.RIGHT)
	var frame_color := Color(1.0, 0.79, 0.29, 1.0)
	if not gatehouse.has("outer_center") or not gatehouse.has("inner_center"):
		return
	var outer: Vector2 = gatehouse["outer_center"]
	var inner: Vector2 = gatehouse["inner_center"]
	var height := outer.distance_to(inner)
	var center: Vector2 = outer.lerp(inner, 0.5)
	draw_set_transform(center, tangent.angle(), Vector2.ONE)
	draw_rect(Rect2(-width * 0.5 - 4.0, -height * 0.5 - 4.0,
			width + 8.0, height + 8.0), frame_color, false, 3.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_wall_segment(segment: Dictionary) -> void:
	var start: Vector2 = segment["start"]
	var finish: Vector2 = segment["finish"]
	var edge := finish - start
	var length := edge.length()
	if length <= 0.0:
		return
	var direction := edge / length
	var level := int(segment.get("material_tier", segment.get("level", 1)))
	var key := "wall_exp_stone/10" if level >= FortificationSystem.MaterialTier.STONE \
			else "wall_exp_wood/10"
	if not frames.has(key):
		push_error("FortificationRenderLayer: отсутствует спрайт %s" % key)
		return
	var source: Rect2 = frames[key]
	var offset := 0.0
	while offset < length:
		var draw_length := minf(WALL_TILE_LENGTH, length - offset)
		var source_width := source.size.x * draw_length / WALL_TILE_LENGTH
		draw_set_transform(start + direction * offset, direction.angle(), Vector2.ONE)
		draw_texture_rect_region(structures_texture,
				Rect2(0.0, -FortificationSystem.WALL_THICKNESS * 0.5,
						draw_length, FortificationSystem.WALL_THICKNESS),
				Rect2(source.position, Vector2(source_width, source.size.y)),
				Color.WHITE, false, false)
		offset += draw_length
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_tower(tower: Dictionary) -> void:
	if bool(tower.get("gate_support", false)):
		return
	var square := str(tower.get("kind", "")).begins_with("square")
	var level := int(tower.get("material_tier", tower.get("level",
			world_map.fortification_level)))
	var size := FortificationSystem.SQUARE_TOWER_SIZE
	var tower_cell: Vector2i = tower.get("cell", Vector2i.ZERO)
	var center: Vector2 = tower.get("world_position", world_map.to_world(tower_cell))
	var rotation := 0.0
	var edge_index := int(tower.get("edge_index", -1))
	var vertices := world_map.castle_wall_vertices()
	if square and edge_index >= 0 and edge_index < vertices.size():
		var start := world_map.to_world(vertices[edge_index])
		var finish := world_map.to_world(vertices[(edge_index + 1) % vertices.size()])
		rotation = (finish - start).angle()
	draw_set_transform(center, rotation, Vector2.ONE)
	var destination := Rect2(-size * 0.5, -size * 0.5, size, size)
	if level < FortificationSystem.MaterialTier.STONE:
		if square:
			_draw_atlas_tower("tower_exp/square", destination)
		elif wood_round_tower_texture == null:
			push_error("FortificationRenderLayer: не загружен деревянный спрайт башни")
		else:
			draw_texture_rect(wood_round_tower_texture, destination, false)
	elif square:
		if stone_square_tower_texture == null:
			push_error("FortificationRenderLayer: не загружен каменный квадратный спрайт")
		else:
			draw_texture_rect(stone_square_tower_texture, destination, false)
	else:
		_draw_atlas_tower("tower_exp/round", destination)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_atlas_tower(key: String, destination: Rect2) -> void:
	if not frames.has(key):
		push_error("FortificationRenderLayer: отсутствует спрайт башни %s" % key)
		return
	var source: Rect2 = frames[key]
	draw_texture_rect_region(structures_texture, destination, source)


func _draw_gatehouse(gatehouse: Dictionary) -> void:
	var level := int(gatehouse.get("material_tier", gatehouse.get("level",
			FortificationSystem.MaterialTier.WOOD)))
	var state := "open" if bool(gatehouse.get("open", true)) else "closed"
	var gatehouse_texture := wood_gatehouse_texture if \
			level < FortificationSystem.MaterialTier.STONE else stone_gatehouse_texture
	if gatehouse_texture == null:
		push_error("FortificationRenderLayer: не загружен спрайт барбакана")
		return
	var tangent: Vector2 = gatehouse["tangent"]
	var segment_width := float(gatehouse.get("width", FortificationSystem.GATE_WIDTH))
	var sprite_width := segment_width + FortificationSystem.WALL_THICKNESS * 2.0
	var texture_size := gatehouse_texture.get_size()
	if texture_size.x <= 0.0 or texture_size.y <= 0.0:
		push_error("FortificationRenderLayer: некорректный размер спрайта барбакана")
		return
	var sprite_size := Vector2(sprite_width,
			sprite_width * texture_size.y / texture_size.x)
	var frame_key := "gate_std/wood_%s" % state if \
			level < FortificationSystem.MaterialTier.STONE \
			else "gate_std/reinforced_%s" % state
	if not frames.has(frame_key):
		push_error("FortificationRenderLayer: отсутствует кадр створок %s" % frame_key)
		return
	var gate_frame: Rect2 = frames[frame_key]
	var gate_size := Vector2(sprite_size.x / 3.0,
			sprite_size.x / 3.0 * gate_frame.size.y / gate_frame.size.x)
	if not gatehouse.has("outer_center") or not gatehouse.has("inner_center"):
		return
	var center: Vector2 = gatehouse["outer_center"].lerp(
			gatehouse["inner_center"], 0.5)
	draw_set_transform(center, tangent.angle(), Vector2.ONE)
	draw_texture_rect(gatehouse_texture,
			Rect2(-sprite_size * 0.5, sprite_size), false)
	draw_texture_rect_region(structures_texture,
			Rect2(-gate_size * 0.5, gate_size), gate_frame)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
