class_name FortificationRenderLayer
extends Node2D
## Отдельный CanvasItem для корректного Z-порядка стен, ворот и башен.

enum Part { WALLS, GATES, TOWERS, SELECTION }

const FortificationSystem = preload("res://scripts/worldgen/fortification_system.gd")
const WALL_TILE_LENGTH := WorldMap.TILE_SIZE

var world_map: WorldMap
var structures_texture: Texture2D
var frames: Dictionary = {}
var wood_tower_texture: Texture2D
var round_wood_tower_texture: Texture2D
var wood_gate_textures: Dictionary = {}
var part := Part.WALLS
var selected_gatehouse_index := -1


func configure(p_map: WorldMap, p_texture: Texture2D, p_frames: Dictionary,
		p_wood_tower: Texture2D, p_part: int, p_z_index: int) -> void:
	world_map = p_map
	structures_texture = p_texture
	frames = p_frames
	wood_tower_texture = p_wood_tower
	part = p_part
	z_index = p_z_index
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if wood_tower_texture != null and round_wood_tower_texture == null:
		round_wood_tower_texture = _make_round_wood_texture(wood_tower_texture)
	if part == Part.GATES and wood_gate_textures.is_empty():
		_make_wood_gate_textures()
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
				_draw_gate(gatehouse, gatehouse["outer_center"])
				_draw_gate(gatehouse, gatehouse["inner_center"])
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
	var width := float(gatehouse.get("width", FortificationSystem.GATE_WIDTH))
	var height := float(gatehouse.get("thickness", FortificationSystem.WALL_THICKNESS))
	var tangent: Vector2 = gatehouse.get("tangent", Vector2.RIGHT)
	var frame_color := Color(1.0, 0.79, 0.29, 1.0)
	for center_key in ["outer_center", "inner_center"]:
		if not gatehouse.has(center_key):
			continue
		draw_set_transform(gatehouse[center_key], tangent.angle(), Vector2.ONE)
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
	var key := "wall_exp_stone/10" if int(segment.get("level", 1)) >= 2 \
			else "wall_exp_wood/10"
	if not frames.has(key):
		push_error("FortificationRenderLayer: отсутствует спрайт %s" % key)
		return
	var source: Rect2 = frames[key]
	var offset := 0.0
	while offset < length:
		var draw_length := minf(WALL_TILE_LENGTH, length - offset)
		draw_set_transform(start + direction * offset, direction.angle(), Vector2.ONE)
		draw_texture_rect_region(structures_texture,
				Rect2(0.0, -FortificationSystem.WALL_THICKNESS * 0.5,
						draw_length, FortificationSystem.WALL_THICKNESS),
				source, Color.WHITE, false, false)
		offset += WALL_TILE_LENGTH
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_tower(tower: Dictionary) -> void:
	var square := str(tower.get("kind", "")).begins_with("square")
	var gate_support := str(tower.get("kind", "")).begins_with("gate_support")
	var level := int(tower.get("level", world_map.fortification_level))
	var size := FortificationSystem.ROUND_TOWER_DIAMETER
	if square:
		size = FortificationSystem.SQUARE_TOWER_SIZE
	if gate_support:
		size = FortificationSystem.GATE_SUPPORT_DIAMETER
	var tower_cell: Vector2i = tower.get("cell", Vector2i.ZERO)
	var center: Vector2 = tower.get("world_position", world_map.to_world(tower_cell))
	var destination := Rect2(center - Vector2.ONE * size * 0.5, Vector2.ONE * size)
	if level < FortificationSystem.STONE_LEVEL:
		var wood_texture := wood_tower_texture if square else round_wood_tower_texture
		if wood_texture == null:
			push_error("FortificationRenderLayer: не загружен деревянный спрайт башни")
			return
		draw_texture_rect(wood_texture, destination, false)
		return
	var key := "tower_exp/square" if square else "tower_exp/round"
	if not frames.has(key):
		push_error("FortificationRenderLayer: отсутствует спрайт %s" % key)
		return
	draw_texture_rect_region(structures_texture, destination, frames[key],
			Color.WHITE, false, false)


func _draw_gate(gatehouse: Dictionary, center: Vector2) -> void:
	var level := int(gatehouse.get("level", 1))
	var state := "open" if bool(gatehouse.get("open", true)) else "closed"
	var width := float(gatehouse.get("width", FortificationSystem.GATE_WIDTH))
	var height := FortificationSystem.WALL_THICKNESS
	var tangent: Vector2 = gatehouse["tangent"]
	if level < FortificationSystem.STONE_LEVEL:
		if not wood_gate_textures.has(state):
			push_error("FortificationRenderLayer: нет деревянных ворот (%s)" % state)
			return
	else:
		var key := "gate_exp/reinforced_%s" % state
		if not frames.has(key):
			push_error("FortificationRenderLayer: отсутствует спрайт %s" % key)
			return
	draw_set_transform(center, tangent.angle(), Vector2.ONE)
	if level < FortificationSystem.STONE_LEVEL:
		draw_texture_rect(wood_gate_textures[state],
				Rect2(-width * 0.5, -height * 0.5, width, height), false)
	else:
		draw_texture_rect_region(structures_texture,
				Rect2(-width * 0.5, -height * 0.5, width, height),
				frames["gate_exp/reinforced_%s" % state],
				Color.WHITE, false, false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _make_wood_gate_textures() -> void:
	if structures_texture == null:
		return
	var atlas_image := structures_texture.get_image()
	if atlas_image == null:
		push_error("FortificationRenderLayer: невозможно прочитать текстуру ворот")
		return
	for state in ["open", "closed"]:
		var key := "gate_std/wood_%s" % state
		if not frames.has(key):
			push_error("FortificationRenderLayer: отсутствует исходный спрайт %s" % key)
			continue
		var source: Rect2 = frames[key]
		var region := atlas_image.get_region(Rect2i(Vector2i(source.position),
				Vector2i(source.size)))
		_recolor_gray_stone(region)
		wood_gate_textures[state] = ImageTexture.create_from_image(region)


func _recolor_gray_stone(image: Image) -> void:
	for y in image.get_height():
		for x in image.get_width():
			var color := image.get_pixel(x, y)
			if color.a <= 0.0:
				continue
			var minimum := minf(color.r, minf(color.g, color.b))
			var maximum := maxf(color.r, maxf(color.g, color.b))
			if maximum - minimum > 0.18:
				continue
			var brightness := (color.r + color.g + color.b) / 3.0
			var shade := clampf(brightness, 0.0, 1.0)
			image.set_pixel(x, y, Color(
					0.10 + shade * 0.42,
					0.045 + shade * 0.27,
					0.02 + shade * 0.15,
					color.a))


func _make_round_wood_texture(source_texture: Texture2D) -> Texture2D:
	var image := source_texture.get_image()
	if image == null:
		push_error("FortificationRenderLayer: невозможно прочитать текстуру башни")
		return null
	var center := Vector2(image.get_size()) * 0.5
	var radius := minf(image.get_width(), image.get_height()) * 0.49
	var radius_squared := radius * radius
	for y in image.get_height():
		for x in image.get_width():
			if Vector2(x + 0.5, y + 0.5).distance_squared_to(center) > radius_squared:
				var color := image.get_pixel(x, y)
				color.a = 0.0
				image.set_pixel(x, y, color)
	return ImageTexture.create_from_image(image)
