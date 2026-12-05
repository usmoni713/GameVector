extends Node


func _ready() -> void:
	var game_scene := load("res://scenes/main.tscn") as PackedScene
	var game := game_scene.instantiate()
	add_child(game)
	var loading_layer := game.get("loading_layer") as CanvasLayer
	var loading_panel: PanelContainer
	var loading_bar: ProgressBar
	if loading_layer != null:
		loading_panel = loading_layer.get_node_or_null(
				"Center/LoadingPanel") as PanelContainer
		loading_bar = loading_layer.get_node_or_null(
				"Center/LoadingPanel/Layout/Progress") as ProgressBar
	if loading_panel == null or loading_bar == null \
			or not (loading_panel.get_theme_stylebox("panel") is StyleBoxTexture) \
			or not (loading_bar.get_theme_stylebox("background") is StyleBoxTexture) \
			or not (loading_bar.get_theme_stylebox("fill") is StyleBoxTexture):
		_fail("The game loading screen must use the shared pixel-art frame and progress bar")
		return
	var initialized := false
	for _frame in 180:
		if bool(game.get("initialization_complete")):
			initialized = true
			break
		await get_tree().process_frame
	if not initialized:
		_fail("Game loading did not finish within the test timeout")
		return

	var camera_position_before_pan: Vector2 = game.camera.position
	Input.action_press("camera_move_right")
	game._update_camera_pan(0.1)
	game._update_camera_pan(0.1)
	Input.action_release("camera_move_right")
	if game.camera.position.x - camera_position_before_pan.x < 100.0:
		game.camera.position = camera_position_before_pan
		_fail("Holding a camera movement key must move continuously")
		return
	game.camera.position = camera_position_before_pan

	var hud: GameHUD = game.hud
	if hud.command_panel.visible or hud.squad_panel.visible \
			or hud.right_action_panel.visible or hud.speed_panel.visible:
		_fail("Only troop-placement controls should be visible during initial deployment")
		return
	hud.set_initial_deployment_mode(false)
	var resource_row := hud.get_node(
			"HUDRoot/MainMargin/MainLayout/ResourcePanel/ResourceRow") as VBoxContainer
	if resource_row == null or hud.unit_bar.get_parent() != hud.squad_panel:
		_fail("Resources must stack vertically and the squad buttons must be boxed")
		return
	if hud.status_label.visible or hud.message_inbox_button.get_parent() != hud.right_action_dock:
		_fail("The resource caption must be hidden and the message inbox must be on the right")
		return
	var action_dock_rect := hud.right_action_panel.get_global_rect()
	var speed_panel_rect := hud.speed_panel.get_global_rect()
	if speed_panel_rect.end.y >= action_dock_rect.position.y \
			or action_dock_rect.end.y < get_viewport().get_visible_rect().end.y - 20.0 \
			or hud.right_action_panel.get_global_rect().end.x \
					!= hud.speed_panel.get_global_rect().end.x:
		_fail("The right-side action buttons must align to the bottom below speed controls")
		return
	var resource_panel := hud.get_node(
			"HUDRoot/MainMargin/MainLayout/ResourcePanel") as PanelContainer
	var wave_style := hud.wave_status_panel.get_theme_stylebox("panel") as StyleBoxTexture
	for panel in [
		hud.phase_panel, hud.command_panel, hud.squad_panel, hud.speed_panel,
		hud.right_action_panel, resource_panel, hud.saved_messages_panel
	]:
		var panel_style := panel.get_theme_stylebox("panel") as StyleBoxTexture
		if wave_style == null or panel_style == null \
				or panel_style.texture != wave_style.texture:
			_fail("HUD panels must share the menu's pixel-art frame")
			return
	var pause_icon := hud.pause_button.icon as AtlasTexture
	if hud.pause_button.text != "" or hud.pause_button.icon == null \
			or pause_icon == null or pause_icon.region.size != Vector2(16.0, 16.0):
		_fail("The pause control must use the pixel-art pause icon")
		return
	if not (hud.message_inbox_button.icon is AtlasTexture):
		_fail("The message inbox must use its pixel-art scroll icon")
		return
	if hud.units_button.get_theme_color("font_color") != Color.WHITE \
			or hud.units_button.get_theme_color("font_hover_color") != Color.WHITE \
			or hud.units_button.get_theme_color("font_pressed_color") != Color.WHITE \
			or hud.units_button.get_theme_color("font_disabled_color") != Color.WHITE \
			or hud.units_button.get_theme_color("font_outline_color") \
					!= Color(0.78, 0.55, 0.2, 1.0) \
			or hud.units_button.get_theme_constant("outline_size") < 2 \
			or hud.units_button.get_theme_font_size("font_size") < 20:
		_fail("HUD button labels must be larger white text with a gold outline")
		return
	var command_bottom := hud.command_panel.get_global_rect().end.y
	var squad_top := hud.squad_panel.get_global_rect().position.y
	if squad_top < command_bottom:
		_fail("The boxed squad buttons must appear below the command buttons")
		return
	var wave_rect := hud.wave_status_panel.get_global_rect()
	var phase_rect := hud.phase_panel.get_global_rect()
	var resource_rect := resource_panel.get_global_rect()
	if not is_equal_approx(wave_rect.position.x, phase_rect.position.x) \
			or not is_equal_approx(wave_rect.position.x, resource_rect.position.x) \
			or not is_equal_approx(wave_rect.size.x, phase_rect.size.x) \
			or not is_equal_approx(wave_rect.size.x, resource_rect.size.x) \
			or wave_rect.size.x > 280.0 \
			or wave_rect.position.y < resource_rect.end.y \
			or phase_rect.position.y < wave_rect.end.y:
		_fail("Wave and phase panels must match the resource box width below it")
		return
	var speed_panel_minimum := hud.speed_panel.get_combined_minimum_size()
	if hud.game_time_label.get_parent() != hud.speed_panel.get_node("SpeedLayout") \
			or not is_equal_approx(hud.speed_panel.size.y, speed_panel_minimum.y) \
			or hud.speed_panel.size.y >= 172.0 \
			or hud.saved_messages_panel.get_parent() != hud.get_node("HUDRoot") \
			or hud.saved_messages_panel.visible \
			or hud.speed_panel.find_child("SavedMessagesList", true, false) != null \
			or hud.speed_panel.find_child("CastleHealthLabel", true, false) != null \
			or hud.speed_panel.find_child("CastleHealthBar", true, false) != null \
			or hud.speed_panel.get_global_rect().end.y > get_viewport().get_visible_rect().end.y:
		_fail("Elapsed time must fit below speed controls, with no castle health or inline messages")
		return
	if hud.command_bar.get_node("HoldCommand/Button").custom_minimum_size.x < 60.0:
		_fail("The command buttons must be visibly larger")
		return

	game.spawn_unit(&"shield", &"defender", game.castle_center())
	game.spawn_unit(&"shield", &"defender", game.castle_center())
	game.spawn_unit(&"archer", &"defender", game.castle_center())
	hud.update_unit_counts()
	if hud.unit_buttons[&"shield"].text != "2" \
			or hud.unit_buttons[&"archer"].text != "1":
		_fail("The squad HUD must display aggregated defender counts")
		return

	game.elapsed_time = 3661.0
	game.update_ui()
	if hud.game_time_label.text != "ВРЕМЯ ИГРЫ: 01:01:01":
		_fail("The status panel must show elapsed game time")
		return

	hud.update_wave_display(3, 14, true)
	if hud.wave_number_label.text != "ВОЛНА 3" \
			or hud.wave_timer_label.text != "ДО ВОЛНЫ: 14с":
		_fail("The wave and countdown must fit in the resource-width panel")
		return
	hud.update_wave_display(3, 0, false)
	if hud.wave_timer_label.visible:
		_fail("The wave countdown must hide once the wave starts")
		return
	hud.show_wave_start_notification(3)
	var alert_style := hud.wave_start_alert.get_theme_stylebox("panel") as StyleBoxFlat
	if not hud.wave_start_alert.visible \
			or hud.wave_start_alert_label.text != "НАЧАЛАСЬ ВОЛНА 3!" \
			or hud.wave_alert_timer.time_left < 4.9 \
			or not hud.wave_alert_tween.is_running() \
			or alert_style == null or alert_style.bg_color.r <= alert_style.bg_color.g * 2.0:
		_fail("Starting a wave must show its blinking red alert")
		return
	hud._hide_wave_start_notification()
	var expected_wave := int(game.wave) + 1
	game.start_siege()
	if int(game.wave) != expected_wave or not hud.wave_start_alert.visible \
			or hud.wave_start_alert_label.text != "НАЧАЛАСЬ ВОЛНА %d!" % expected_wave:
		_fail("Starting a siege wave must display its matching alert")
		return

	hud._set_game_speed(2.0)
	if not is_equal_approx(Engine.time_scale, 2.0) \
			or not hud.speed_buttons[1].button_pressed:
		_fail("The speed controls must update the game time scale")
		return
	var was_paused := get_tree().paused
	hud.pause_button.pressed.emit()
	if get_tree().paused == was_paused \
			or hud.pause_button.button_pressed != get_tree().paused:
		_fail("The speed controls must be able to pause the game")
		return
	hud.pause_button.pressed.emit()
	if get_tree().paused != was_paused or hud.pause_button.button_pressed != was_paused:
		_fail("The speed pause button must resume and reflect the game state")
		return

	var message_text := "Проверка центра сообщений"
	hud.add_warning(message_text)
	var message_id := int(hud.message_history.back()["id"])
	var toast: Button = hud._warning_labels.back()
	var toast_label := toast.get_child(0) as Label
	var warning_bottom := hud.warning_panel.get_global_rect().end.y
	var game_time_top := hud.game_time_label.get_global_rect().position.y
	var toast_style := toast.get_theme_stylebox("normal") as StyleBoxTexture
	if toast.custom_minimum_size.y > 36.0 \
			or toast_label.text.length() > 43 \
			or warning_bottom > game_time_top \
			or toast_style == null or toast_style.texture == null:
		_fail("Notifications must use compact menu-styled buttons above game time")
		return
	if not hud.message_inbox_button.visible:
		_fail("The right-side inbox button must remain available")
		return
	var was_tree_paused: bool = get_tree().paused
	var was_game_paused: bool = game.paused
	toast.pressed.emit()
	var clicked_message: Dictionary = hud.message_history.back()
	if get_tree().paused != was_tree_paused or bool(game.paused) != was_game_paused \
			or hud.expanded_notification_body.text != message_text \
			or not hud.expanded_notification_panel.visible \
			or hud._warning_labels.has(toast) \
			or not bool(clicked_message.get("archived", false)) \
			or not bool(clicked_message.get("read", false)):
		_fail("Clicking a notification must show its full text briefly without pausing")
		return
	if not is_equal_approx(hud.expanded_notification_timer.wait_time, 5.0) \
			or hud.expanded_notification_timer.is_stopped():
		_fail("Expanded notifications must stay visible for five seconds")
		return
	hud.expanded_notification_timer.start(0.01)
	await get_tree().create_timer(0.03, true, false, true).timeout
	if hud.expanded_notification_panel.visible:
		_fail("Expanded notifications must close automatically")
		return
	if _saved_message_count(hud) != 1:
		_fail("A clicked notification must remain in the saved-message inbox")
		return

	hud.message_inbox_button.pressed.emit()
	if not hud.saved_messages_panel.visible \
			or hud.message_center_panel.visible \
			or get_tree().paused != was_tree_paused:
		_fail("The inbox button must open a separate message tab without pausing")
		return
	var saved_close_button := hud.saved_messages_panel.find_child(
			"SavedMessagesCloseButton", true, false) as Button
	if saved_close_button == null:
		_fail("The saved-message tab must have a close button")
		return
	saved_close_button.pressed.emit()
	if hud.saved_messages_panel.visible:
		_fail("The saved-message tab must close from its close button")
		return
	hud.message_inbox_button.pressed.emit()
	hud.message_inbox_button.pressed.emit()
	if hud.saved_messages_panel.visible:
		_fail("The inbox button must also toggle the saved-message tab closed")
		return
	hud.message_inbox_button.pressed.emit()
	var saved_message_button: Button
	for child in hud.saved_messages_list.get_children():
		if child is Button and not child.is_queued_for_deletion():
			saved_message_button = child
			break
	if saved_message_button == null:
		_fail("The saved-message tab must list archived messages")
		return
	saved_message_button.pressed.emit()
	if not hud.message_center_panel.visible or not get_tree().paused \
			or hud.message_detail_body.text != message_text:
		_fail("Selecting a saved message must open its full detail")
		return
	hud._close_message_center()
	hud.add_warning("Новое сообщение")
	var second_toast: Button = hud._warning_labels.back()
	second_toast.pressed.emit()
	if hud._warning_labels.has(second_toast) \
			or not hud.expanded_notification_panel.visible \
			or _saved_message_count(hud) != 2:
		_fail("Expanded notifications must leave the feed and remain in the inbox")
		return
	hud._hide_expanded_notification()

	hud.open_unit_roster()
	if not hud.unit_roster_panel.visible or not get_tree().paused \
			or not hud.unit_roster_total.text.begins_with("Всего на карте:"):
		_fail("The unit roster must show current map counts and pause the game")
		return
	hud._close_unit_roster()
	hud._set_game_speed(1.0)
	if get_tree().paused != was_tree_paused \
			or bool(game.paused) != was_game_paused \
			or not is_equal_approx(Engine.time_scale, 1.0):
		_fail("Closing the unit roster must resume play and restore normal speed")
		return

	game.free()
	print("Game HUD interaction tests passed")
	get_tree().quit(0)


func _fail(message: String) -> void:
	push_error(message)
	Engine.time_scale = 1.0
	get_tree().paused = false
	get_tree().quit(1)


func _saved_message_count(hud: GameHUD) -> int:
	var count := 0
	for child in hud.saved_messages_list.get_children():
		if child is Button and not child.is_queued_for_deletion():
			count += 1
	return count
