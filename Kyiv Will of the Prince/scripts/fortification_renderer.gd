class_name FortificationRenderer
extends Node2D
## Рисует укрепления по мировым координатам: стены можно поворачивать без тайловой «лесенки».

const WALL_TILE_LENGTH := 32.0
const WALL_DRAW_WIDTH := 48.0
const WALL_DRAW_HEIGHT := 48.0

var world_map: WorldMap
var structures_texture: Texture2D
var frames: Dictionary = {}


func configure(p_map: WorldMap, p_texture: Texture2D, p_frames: Dictionary) -> void:
	world_map = p_map
	structures_texture = p_texture
	frames = p_frames
	queue_redraw()


func _draw() -> void:
	if world_map == null or structures_texture == null:
		return
	for segment: Dictionary in world_map.wall_segments:
		_draw_wall_segment(segment)
	for tower: Dictionary in world_map.towers:
		_draw_tower(tower)
	for gatehouse: Dictionary in world_map.fortification_gatehouses:
		_draw_gate(gatehouse, gatehouse["outer_center"])
		_draw_gate(gatehouse, gatehouse["inner_center"])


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
		push_error("FortificationRenderer: отсутствует спрайт %s" % key)
		return
	var source: Rect2 = frames[key]
	var offset := 0.0
	while offset < length:
		draw_set_transform(start + direction * (offset + WALL_TILE_LENGTH * 0.5),
				direction.angle(), Vector2.ONE)
		draw_texture_rect_region(structures_texture,
				Rect2(-WALL_DRAW_WIDTH * 0.5, -WALL_DRAW_HEIGHT * 0.5,
						WALL_DRAW_WIDTH, WALL_DRAW_HEIGHT),
				source, Color.WHITE, false, false)
		offset += WALL_TILE_LENGTH
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_tower(tower: Dictionary) -> void:
	var square := str(tower.get("kind", "")).begins_with("square")
	var level := int(tower.get("level", world_map.fortification_level))
	var key := "tower_exp/square" if square and level >= 2 else (
			"tower_exp/round" if level >= 2 else (
				"tower_std/square" if square else "tower_std/round"))
	if not frames.has(key):
		push_error("FortificationRenderer: отсутствует спрайт %s" % key)
		return
	var source: Rect2 = frames[key]
	var render_size := Vector2(120.0, 120.0) if level >= 2 \
			else Vector2(64.0, 64.0)
	var tower_cell: Vector2i = tower.get("cell", Vector2i.ZERO)
	var center: Vector2 = tower.get("world_position", world_map.to_world(tower_cell))
	var destination := Rect2(center - render_size * 0.5, render_size)
	draw_texture_rect_region(structures_texture, destination, source,
			Color.WHITE, false, false)


func _draw_gate(gatehouse: Dictionary, center: Vector2) -> void:
	var level := int(gatehouse.get("level", 1))
	var prefix := "gate_exp" if level >= 2 else "gate_std"
	var material := "reinforced" if level >= 2 else "wood"
	var state := "open" if bool(gatehouse.get("open", true)) else "closed"
	var key := "%s/%s_%s" % [prefix, material, state]
	if not frames.has(key):
		push_error("FortificationRenderer: отсутствует спрайт %s" % key)
		return
	var source: Rect2 = frames[key]
	var tangent: Vector2 = gatehouse["tangent"]
	var width := float(gatehouse.get("width", WALL_TILE_LENGTH * 2.0))
	var height := 48.0 if level >= 2 else 32.0
	draw_set_transform(center, tangent.angle(), Vector2.ONE)
	draw_texture_rect_region(structures_texture,
			Rect2(-width * 0.5, -height * 0.5, width, height),
			source, Color.WHITE, false, false)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
