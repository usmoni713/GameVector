extends Node

const FortificationSystem = preload("res://scripts/worldgen/fortification_system.gd")
const MapRendererScene = preload("res://scenes/world/map_renderer.tscn")
const TEST_SEED := 62026


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var map := WorldMap.new()
	map.generate(144, 102, TEST_SEED)
	var gate_supports := 0
	for tower: Dictionary in map.towers:
		if bool(tower.get("gate_support", false)):
			gate_supports += 1
	if map.fortification_gatehouses.size() != 1 or gate_supports != 2:
		_fail("The main barbican must be one composite gatehouse with two flanking towers")
		return
	var renderer := MapRendererScene.instantiate() as MapRenderer
	get_tree().root.add_child(renderer)
	renderer.setup(map)

	var fortifications := renderer.fortification_renderer
	if fortifications == null or fortifications.render_layers.size() != 4:
		_fail("MapRenderer did not configure the four fortification layers")
		return
	var walls := fortifications.render_layers[0] as FortificationRenderLayer
	var gates := fortifications.render_layers[1] as FortificationRenderLayer
	var towers := fortifications.render_layers[2] as FortificationRenderLayer
	if walls == null or gates == null or towers == null:
		_fail("Fortification layers were not created with the expected scripts")
		return
	if walls.z_index != 0 or gates.z_index != 1 or towers.z_index != 2:
		_fail("Wall, gate, and tower draw order is incorrect")
		return
	if walls.world_map != map or walls.structures_texture == null \
			or not walls.frames.has("wall_exp_wood/10") \
			or not walls.frames.has("wall_exp_stone/10"):
		_fail("Straight wall materials were not loaded into the renderer")
		return
	if towers.wood_round_tower_texture == null \
			or towers.stone_square_tower_texture == null \
			or gates.wood_gatehouse_texture == null \
			or gates.stone_gatehouse_texture == null:
		_fail("A standalone tower or gatehouse texture is missing")
		return
	if renderer.map_sprite.texture == null:
		_fail("MapRenderer did not produce its static map texture")
		return

	var resources := {"wood": 1000, "stone": 1000, "gold": 1000}
	if not FortificationSystem.upgrade_to_stone(map, resources):
		_fail("Renderer-backed fortifications could not upgrade to stone")
		return
	for structure: Dictionary in map.wall_segments + map.towers \
			+ map.fortification_gatehouses:
		if int(structure.get("material_tier", -1)) \
				!= FortificationSystem.MaterialTier.STONE:
			_fail("A fortification did not switch to the stone tier")
			return
	FortificationSystem.set_gates_open(map, false)
	for gatehouse: Dictionary in map.fortification_gatehouses:
		if bool(gatehouse.get("open", true)):
			_fail("Gate state changes did not reach the rendered gatehouses")
			return

	print("Fortification renderer tests passed")
	get_tree().quit(0)


func _fail(message: String) -> void:
	push_error(message)
	get_tree().quit(1)
