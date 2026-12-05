class_name FortificationRenderer
extends Node2D
## Создаёт отдельные слои стен, ворот и башен с предсказуемым Z-порядком.

const FortificationRenderLayerScript = preload(
		"res://scripts/fortification_render_layer.gd")
const WOOD_TOWER_TEXTURE: Texture2D = preload(
		"res://assets_improved/pixel_native/structures/tower_wood.png")

const FORTIFICATION_Z_INDEX := -8
const WALLS_Z_INDEX := 0
const GATES_Z_INDEX := 1
const TOWERS_Z_INDEX := 2
const LAYER_PARTS := [0, 1, 2]
const LAYER_NAMES := ["Walls", "Gates", "Towers"]
const LAYER_Z_INDICES := [WALLS_Z_INDEX, GATES_Z_INDEX, TOWERS_Z_INDEX]

var world_map: WorldMap
var structures_texture: Texture2D
var frames: Dictionary = {}
var render_layers: Array[Node2D] = []


func configure(p_map: WorldMap, p_texture: Texture2D,
		p_frames: Dictionary) -> void:
	world_map = p_map
	structures_texture = p_texture
	frames = p_frames
	z_index = FORTIFICATION_Z_INDEX
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_ensure_render_layers()
	for index in render_layers.size():
		render_layers[index].call("configure", world_map, structures_texture,
				frames, WOOD_TOWER_TEXTURE, LAYER_PARTS[index],
				LAYER_Z_INDICES[index])


func refresh() -> void:
	for layer in render_layers:
		layer.queue_redraw()


func _ensure_render_layers() -> void:
	if not render_layers.is_empty():
		return
	for index in LAYER_NAMES.size():
		var layer := Node2D.new()
		layer.name = LAYER_NAMES[index]
		layer.set_script(FortificationRenderLayerScript)
		add_child(layer)
		render_layers.append(layer)
