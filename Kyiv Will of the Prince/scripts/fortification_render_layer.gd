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
var stone_tower_texture: Texture2D
var wood_gate_texture: Texture2D
var stone_gate_texture: Texture2D
var round_wood_tower_texture: Texture2D
var square_stone_tower_texture: Texture2D
var wood_gate_textures: Dictionary = {}
var stone_gate_textures: Dictionary = {}
var part := Part.WALLS
var selected_gatehouse_index := -1


func configure(p_map: WorldMap, p_texture: Texture2D, p_frames: Dictionary,
		p_wood_tower: Texture2D, p_stone_tower: Texture2D,
		p_wood_gate: Texture2D, p_stone_gate: Texture2D,
		p_part: int, p_z_index: int) -> void:
	world_map = p_map
	structures_texture = p_texture
	frames = p_frames
	wood_tower_texture = p_wood_tower
	stone_tower_texture = p_stone_tower
	wood_gate_texture = p_wood_gate
	stone_gate_texture = p_stone_gate
	part = p_part
	z_index = p_z_index
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if part == Part.TOWERS:
		if wood_tower_texture != null and round_wood_tower_texture == null:
			round_wood_tower_texture = _make_round_wood_texture(wood_tower_texture)
		if stone_tower_texture != null and square_stone_tower_texture == null:
			square_stone_tower_texture = _make_square_stone_texture(stone_tower_texture)
	elif part == Part.GATES:
		if wood_gate_textures.is_empty():
			wood_gate_textures = _make_gate_states(wood_gate_texture)
		if stone_gate_textures.is_empty():
			stone_gate_textures = _make_gate_states(stone_gate_texture)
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
	var level := int(tower.get("material_tier", tower.get("level",
			world_map.fortification_level)))
	var size := FortificationSystem.ROUND_TOWER_DIAMETER
	if square:
		size = FortificationSystem.SQUARE_TOWER_SIZE
	if gate_support:
		size = FortificationSystem.GATE_SUPPORT_DIAMETER
	var tower_cell: Vector2i = tower.get("cell", Vector2i.ZERO)
	var center: Vector2 = tower.get("world_position", world_map.to_world(tower_cell))
	var destination := Rect2(center - Vector2.ONE * size * 0.5, Vector2.ONE * size)
	if level < FortificationSystem.MaterialTier.STONE:
		var wood_texture := wood_tower_texture if square else round_wood_tower_texture
		if wood_texture == null:
			push_error("FortificationRenderLayer: не загружен деревянный спрайт башни")
			return
		draw_texture_rect(wood_texture, destination, false)
		return
	var stone_texture := square_stone_tower_texture if square else stone_tower_texture
	if stone_texture == null:
		push_error("FortificationRenderLayer: не загружен каменный спрайт башни")
		return
	draw_texture_rect(stone_texture, destination, false)


func _draw_gate(gatehouse: Dictionary, center: Vector2) -> void:
	var level := int(gatehouse.get("material_tier", gatehouse.get("level",
			FortificationSystem.MaterialTier.WOOD)))
	var state := "open" if bool(gatehouse.get("open", true)) else "closed"
	var width := float(gatehouse.get("width", FortificationSystem.GATE_WIDTH))
	var height := FortificationSystem.WALL_THICKNESS
	var tangent: Vector2 = gatehouse["tangent"]
	var gate_textures := wood_gate_textures if \
			level < FortificationSystem.MaterialTier.STONE else stone_gate_textures
	if not gate_textures.has(state):
		push_error("FortificationRenderLayer: отсутствуют ворота состояния %s" % state)
		return
	draw_set_transform(center, tangent.angle(), Vector2.ONE)
	draw_texture_rect(gate_textures[state],
			Rect2(-width * 0.5, -height * 0.5, width, height), false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _make_gate_states(source_texture: Texture2D) -> Dictionary:
	if source_texture == null:
		push_error("FortificationRenderLayer: не загружен спрайт ворот")
		return {}
	var closed_texture := source_texture
	var image := source_texture.get_image()
	if image == null:
		push_error("FortificationRenderLayer: невозможно прочитать спрайт ворот")
		return {}
	image = image.duplicate()
	var opening_left := roundi(float(image.get_width()) * 14.0 / 64.0)
	var opening_right := roundi(float(image.get_width()) * 50.0 / 64.0)
	var opening_top := roundi(float(image.get_height()) * 6.0 / 32.0)
	var opening_bottom := roundi(float(image.get_height()) * 27.0 / 32.0)
	for y in range(opening_top, opening_bottom):
		for x in range(opening_left, opening_right):
			image.set_pixel(x, y, Color.TRANSPARENT)
	return {
		"closed": closed_texture,
		"open": ImageTexture.create_from_image(image),
	}


func _make_square_stone_texture(source_texture: Texture2D) -> Texture2D:
	# Каменный квадратный ассет отсутствует: преобразуем круглую кладку в квадратный силуэт.
	var source := source_texture.get_image()
	if source == null:
		push_error("FortificationRenderLayer: невозможно прочитать каменную башню")
		return null
	var image := Image.create_empty(source.get_width(), source.get_height(),
			false, source.get_format())
	var center := Vector2(source.get_size()) * 0.5
	var half_size := Vector2(source.get_size()) * 0.5
	for y in source.get_height():
		for x in source.get_width():
			var normalized := Vector2(
					(x + 0.5 - center.x) / half_size.x,
					(y + 0.5 - center.y) / half_size.y)
			var radius := normalized.length()
			if radius <= 0.0001:
				image.set_pixel(x, y, source.get_pixelv(Vector2i(center)))
				continue
			var square_radius := maxf(absf(normalized.x), absf(normalized.y))
			var sample := center + normalized / radius * square_radius \
					* minf(half_size.x, half_size.y) * 0.98
			image.set_pixel(x, y, source.get_pixelv(Vector2i(
					clampi(roundi(sample.x), 0, source.get_width() - 1),
					clampi(roundi(sample.y), 0, source.get_height() - 1))))
	return ImageTexture.create_from_image(image)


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
