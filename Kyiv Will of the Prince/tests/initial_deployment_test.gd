extends Node

const MainScene = preload("res://scenes/main.tscn")
const MAX_EXPECTED_WAVE_SPAWNS_PER_FRAME := 16


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var game := MainScene.instantiate()
	game.process_mode = Node.PROCESS_MODE_PAUSABLE
	game.campaign_mode = true
	add_child(game)
	call_deferred("_verify_initial_deployment", game)


func _verify_initial_deployment(game: Node) -> void:
	var initialized := false
	for _frame in 180:
		if bool(game.get("initialization_complete")):
			initialized = true
			break
		await get_tree().process_frame
	if not initialized:
		push_error("Game loading did not finish within the test timeout")
		get_tree().quit(1)
		return
	if not get_tree().paused or not game.deployment_menu.visible \
			or not str(game.phase_label.text).begins_with("Расстановка войск"):
		push_error("Game must pause and open the deployment menu before the first wave")
		get_tree().quit(1)
		return
	var hud: GameHUD = game.hud
	if game.camera.process_mode != Node.PROCESS_MODE_ALWAYS:
		push_error("Camera movement must remain active during paused deployment")
		get_tree().quit(1)
		return
	var camera_position_before_drag: Vector2 = game.camera.position
	var drag_start := InputEventMouseButton.new()
	drag_start.button_index = MOUSE_BUTTON_MIDDLE
	drag_start.pressed = true
	drag_start.position = Vector2(500.0, 350.0)
	game.deployment_menu._input(drag_start)
	var drag_motion := InputEventMouseMotion.new()
	drag_motion.position = Vector2(540.0, 370.0)
	drag_motion.relative = Vector2(40.0, 20.0)
	game.deployment_menu._input(drag_motion)
	var drag_end := InputEventMouseButton.new()
	drag_end.button_index = MOUSE_BUTTON_MIDDLE
	drag_end.pressed = false
	drag_end.position = drag_motion.position
	game.deployment_menu._input(drag_end)
	if game.camera.position.distance_to(camera_position_before_drag) < 1.0:
		push_error("Dragging the map must move the camera during deployment")
		get_tree().quit(1)
		return
	if hud.command_panel.visible or hud.squad_panel.visible \
			or hud.right_action_panel.visible or hud.save_bar.visible \
			or hud.top_bar.visible \
			or hud.speed_panel.visible or not game.deployment_menu.swordsman_button.visible \
			or not game.deployment_menu.archer_button.visible \
			or not game.deployment_menu.start_button.visible:
		push_error("During deployment only unit placement controls should be visible")
		get_tree().quit(1)
		return
	var deployment_panel := game.deployment_menu.get_node("Screen/Panel") as PanelContainer
	var deployment_rect := deployment_panel.get_global_rect()
	if not (deployment_panel.get_theme_stylebox("panel") is StyleBoxTexture) \
			or deployment_rect.size.x < 260.0 or deployment_rect.size.x > 300.0 \
			or get_viewport().get_visible_rect().end.x - deployment_rect.end.x > 20.0 \
			or not (game.deployment_menu.swordsman_button.get_theme_stylebox("normal")
					is StyleBoxTexture) \
			or not (hud.resource_panel.get_theme_stylebox("panel") is StyleBoxTexture):
		push_error("Gameplay panels and deployment buttons must use the shared pixel-art theme")
		get_tree().quit(1)
		return
	if game.course_manager.is_event_open():
		push_error("Campaign events must wait until deployment is complete")
		get_tree().quit(1)
		return
	var initial_build_time: float = game.build_time
	await get_tree().create_timer(0.1, true).timeout
	if not get_tree().paused or game.build_time != initial_build_time:
		push_error("Game time must remain frozen while troops are being arranged")
		get_tree().quit(1)
		return
	if game._count_faction(&"defender") != 0:
		push_error("Starting defenders must wait in reserve until placed")
		get_tree().quit(1)
		return
	if game.unit_commands.reserve_units.size() != 2 \
			or not game.unit_commands.reserve_units.has(&"swordsman") \
			or not game.unit_commands.reserve_units.has(&"archer") \
			or game.unit_commands.get_reserve_count(&"swordsman") != 25 \
			or game.unit_commands.get_reserve_count(&"archer") != 25:
		push_error("Starting reserve must contain 25 swordsmen and 25 archers")
		get_tree().quit(1)
		return
	if float(game.resources["food"]) < 1080.0:
		push_error("Starting food must cover at least five minutes of baseline consumption")
		get_tree().quit(1)
		return

	var fog_texture := game.map_renderer.fog_overlay.texture as ImageTexture
	if fog_texture == null:
		push_error("The map must have a fog-of-war overlay")
		get_tree().quit(1)
		return
	var fog_image := fog_texture.get_image()
	var castle_cell: Vector2i = game.world_map.castle_position
	if fog_image.get_pixel(castle_cell.x, castle_cell.y).a > 0.01 \
			or fog_image.get_pixel(0, 0).a < 0.9:
		push_error("Fog must cover the outside of the castle but not its interior")
		get_tree().quit(1)
		return
	var has_fog_transition := false
	for y in game.world_map.rows:
		for x in game.world_map.columns:
			if game.world_map.castle_contains_cell(Vector2i(x, y)):
				continue
			var fog_alpha := fog_image.get_pixel(x, y).a
			if fog_alpha > 0.02 and fog_alpha < 0.9:
				has_fog_transition = true
				break
		if has_fog_transition:
			break
	if not has_fog_transition:
		push_error("Fog must fade gradually for several tiles beyond castle walls")
		get_tree().quit(1)
		return

	var placement_cells := _walkable_castle_cells(game.world_map)
	if placement_cells.size() < 100:
		push_error("Castle does not have enough walkable tiles for troop placement")
		get_tree().quit(1)
		return
	game.unit_commands.select_reserve_unit(&"swordsman")
	game.unit_commands.place_selected_unit(game.world_map.castle_center_world())
	if not game.deployment_menu.start_button.disabled:
		push_error("Preparation must remain blocked while archers remain in reserve")
		get_tree().quit(1)
		return
	if game._count_kind(&"light_sword") != 25 \
			or game.unit_commands.get_reserve_count(&"swordsman") != 0 \
			or not _has_square_formation(game, &"light_sword"):
		push_error("One placement click must deploy all swordsmen in a square")
		get_tree().quit(1)
		return
	game.unit_commands.select_reserve_unit(&"archer")
	game.unit_commands.place_selected_unit(game.world_map.castle_center_world())
	if game._count_kind(&"light_sword") != 25 \
			or game._count_kind(&"archer") != 25 \
			or not _has_square_formation(game, &"archer") \
			or game._count_kind(&"shield") != 0:
		push_error("One placement click must deploy all archers in a square")
		get_tree().quit(1)
		return
	if game.deployment_menu.start_button.disabled:
		push_error("All starting troops placed should enable preparation")
		get_tree().quit(1)
		return
	game.deployment_menu.finish_deployment()
	if get_tree().paused or game.deployment_menu.visible \
			or game.camera.process_mode != game.deployment_menu.previous_camera_process_mode \
			or game.map_renderer.fog_overlay.visible \
			or not hud.command_panel.visible or not hud.squad_panel.visible \
			or not hud.right_action_panel.visible or not hud.speed_panel.visible:
		push_error("Finishing deployment must resume the game and reveal the map")
		get_tree().quit(1)
		return
	await get_tree().process_frame
	if not get_tree().paused or not game.course_manager.is_event_open():
		push_error("Queued campaign events should open after deployment")
		get_tree().quit(1)
		return
	var event_id: String = game.course_manager.active_event_id
	var event_data: Dictionary = game.course_manager.events[event_id]
	var event_options: Array = event_data.get("options", [])
	if event_options.is_empty():
		push_error("The opening campaign event must provide a choice")
		get_tree().quit(1)
		return
	game.course_manager.events_held = true
	game.course_manager._resolve_event_choice(event_id, str(event_options[0].get("id", "")))
	if get_tree().paused or game.course_manager.is_event_open():
		push_error("Resolving the opening campaign event must resume the game")
		get_tree().quit(1)
		return
	game.wave = 7
	game.start_siege()
	if not game.director.has_pending_wave_spawns() \
			or game._count_faction(&"enemy") >= 50:
		push_error("Enemy wave creation must be spread across frames")
		get_tree().quit(1)
		return
	var spawn_wait_frames := 0
	var previous_enemy_count: int = game._count_faction(&"enemy")
	while game.director.has_pending_wave_spawns() and spawn_wait_frames < 60:
		await get_tree().process_frame
		spawn_wait_frames += 1
		var current_enemy_count: int = game._count_faction(&"enemy")
		if current_enemy_count - previous_enemy_count > MAX_EXPECTED_WAVE_SPAWNS_PER_FRAME:
			push_error("Enemy wave spawning must stay within the per-frame batch limit")
			get_tree().quit(1)
			return
		previous_enemy_count = current_enemy_count
	if game.director.has_pending_wave_spawns():
		push_error("Enemy wave spawning did not finish in time")
		get_tree().quit(1)
		return
	if game._count_faction(&"enemy") != 50 or game.director.generals.size() != 2:
		push_error("Enemy waves must field exactly 50 units across their commanders")
		get_tree().quit(1)
		return
	var total_general_army := 0
	for general in game.director.generals:
		var general_army_count := _count_general_troops(game, general)
		if general_army_count != 24:
			push_error("Enemy troops must be distributed across the commanders: %s has %d soldiers, expected 24" % [
					general.display_name, general_army_count])
			get_tree().quit(1)
			return
		total_general_army += general_army_count
	if total_general_army != 48:
		push_error("Enemy armies must exclude the two commanders from the 50-unit limit")
		get_tree().quit(1)
		return
	await get_tree().process_frame
	if get_tree().paused or game.course_manager.is_event_open():
		push_error("Resolving the campaign event should leave gameplay unpaused")
		get_tree().quit(1)
		return
	game.map_renderer.setup(game.world_map.columns, game.world_map.rows)
	if not game.map_renderer.fog_overlay.visible:
		push_error("Restarting map rendering must restore fog until deployment ends")
		get_tree().quit(1)
		return
	print("Deployment, 50-enemy waves, campaign timing, and map reveal tests passed")
	get_tree().quit(0)


func _walkable_castle_cells(map: WorldMap) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var bounds := map.castle_cell_bounds()
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var cell := Vector2i(x, y)
			if map.castle_contains_cell(cell) \
					and map.get_tile(x, y) in [WorldMap.Tile.COURTYARD, WorldMap.Tile.ROAD]:
				cells.append(cell)
	return cells


func _has_square_formation(game: Node, kind: StringName) -> bool:
	var positions: Array[Vector2] = []
	for unit in game.get_tree().get_nodes_in_group("battle_units"):
		if unit is BattleUnit and unit.faction == &"defender" and unit.unit_kind == kind:
			positions.append(unit.global_position)
	if positions.size() != 25:
		return false
	var bounds := Rect2(positions[0], Vector2.ZERO)
	for position in positions:
		bounds = bounds.expand(position)
	return bounds.size.x >= 80.0 and bounds.size.x <= 110.0 \
			and bounds.size.y >= 80.0 and bounds.size.y <= 110.0


func _count_general_troops(game: Node, general: Node) -> int:
	var count := 0
	for unit in game.get_tree().get_nodes_in_group("battle_units"):
		if unit is BattleUnit and unit.army_general == general and not unit.is_general_banner:
			count += 1
	return count
