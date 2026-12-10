extends Node


func _ready() -> void:
	var game_scene := load("res://scenes/main.tscn") as PackedScene
	var game := game_scene.instantiate()
	add_child(game)
	await get_tree().process_frame

	var hud: GameHUD = game.hud
	if hud.command_panel.visible or hud.squad_panel.visible \
			or hud.right_action_panel.visible or hud.speed_panel.visible:
		_fail("Only troop-placement controls should be visible during initial deployment")
		return
	hud.set_initial_deployment_mode(false)
	var gate_command := hud.command_bar.get_node("GateCommand") as Control
	if not hud.command_panel.visible or not gate_command.visible \
			or hud.command_bar.get_node("HoldCommand").visible:
		_fail("No squad selected must show the gate control without troop commands")
		return
	hud.set_selected_squad_active(true)
	if not hud.command_panel.visible \
			or not hud.command_bar.get_node("HoldCommand").visible:
		_fail("Selecting a squad must show its contextual commands")
		return
	hud.set_selected_squad_active(false)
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
	var wave_style := hud.wave_status_panel.get_theme_stylebox("panel") as StyleBoxFlat
	for panel in [
		hud.phase_panel, hud.command_panel, hud.squad_panel, hud.speed_panel,
		hud.right_action_panel, resource_panel, hud.saved_messages_panel
	]:
		var panel_style := panel.get_theme_stylebox("panel") as StyleBoxFlat
		if wave_style == null or panel_style == null \
				or panel_style.bg_color != wave_style.bg_color \
				or panel_style.border_color != wave_style.border_color \
				or panel_style.border_width_left != 2:
			_fail("HUD panels must share a dark background with a gold outline")
			return
	var pause_icon := hud.pause_button.icon as ImageTexture
	if hud.pause_button.text != "" or hud.pause_button.icon == null \
			or hud.pause_button.icon.get_width() != 12 \
			or hud.pause_button.icon.get_height() != 18 \
			or pause_icon == null \
			or pause_icon.get_image().get_pixel(3, 5) != Color.BLACK \
			or pause_icon.get_image().get_pixel(7, 5) != Color.BLACK \
			or pause_icon.get_image().get_pixel(5, 5).a != 0.0:
		_fail("The pause control must use the compact pause-bars icon")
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
	var toast_style := toast.get_theme_stylebox("normal") as StyleBoxFlat
	if toast.custom_minimum_size.y > 36.0 \
			or toast_label.text.length() > 43 \
			or warning_bottom > game_time_top \
			or toast_style == null or toast_style.bg_color.a >= 1.0 \
			or toast_style.bg_color.b <= toast_style.bg_color.r:
		_fail("Notifications must be compact, blue, translucent, and above game time")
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

	var gate_button := gate_command.get_node("Button") as TextureButton
	var gate_open_before := bool(game.gate_open)
	gate_button.pressed.emit()
	var expected_gate_label := "Закрыть" if bool(game.gate_open) else "Открыть"
	if bool(game.gate_open) == gate_open_before \
			or gate_command.get_node("Label").text != expected_gate_label:
		_fail("The gate control must toggle the gate and reflect its new state")
		return
	gate_button.pressed.emit()
	if bool(game.gate_open) != gate_open_before:
		_fail("The gate control must be able to restore the previous gate state")
		return

	var archer: BattleUnit = game.spawn_unit(&"archer", &"defender",
			game.castle_center())
	var second_archer: BattleUnit = game.spawn_unit(&"archer", &"defender",
			game.castle_center())
	if archer == null or second_archer == null \
			or game.garrison_archers_on_walls() < 2 \
			or archer.order_mode != &"garrison" \
			or second_archer.order_mode != &"garrison":
		_fail("The scripted wall-garrison effect must move defender archers onto the walls")
		return
	var scripted_invasion_count: int = game.spawn_campaign_invasion({
		"pecheneg_raider": 1,
		"pecheneg_horse_archer": 1,
	}, "pecheneg")
	var found_raider := false
	var found_archer := false
	for node in get_tree().get_nodes_in_group("battle_units"):
		if not node is BattleUnit or node.faction != &"enemy" \
				or node.ai_assault_point == Vector2.ZERO:
			continue
		found_raider = found_raider or node.unit_kind == &"enemy_infantry"
		found_archer = found_archer or node.unit_kind == &"enemy_archer"
	if scripted_invasion_count != 2 or not found_raider or not found_archer:
		_fail("A scripted Pecheneg invasion must spawn its configured enemy unit types")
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
