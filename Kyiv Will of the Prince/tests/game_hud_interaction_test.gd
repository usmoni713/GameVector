extends Node


func _ready() -> void:
	var game_scene := load("res://scenes/main.tscn") as PackedScene
	var game := game_scene.instantiate()
	add_child(game)
	await get_tree().process_frame

	var hud: GameHUD = game.hud
	var resource_row := hud.get_node(
			"HUDRoot/MainMargin/MainLayout/ResourcePanel/ResourceRow") as VBoxContainer
	if resource_row == null or hud.unit_bar.get_parent() != hud.squad_panel:
		_fail("Resources must stack vertically and the squad buttons must be boxed")
		return
	var command_bottom := hud.command_panel.get_global_rect().end.y
	var squad_top := hud.squad_panel.get_global_rect().position.y
	if squad_top < command_bottom:
		_fail("The boxed squad buttons must appear below the command buttons")
		return
	var wave_size := hud.wave_status_panel.size
	if not is_equal_approx(hud.phase_panel.size.x, wave_size.x) \
			or not is_equal_approx(hud.phase_panel.size.y, wave_size.y) \
			or hud.phase_panel.position.y < hud.wave_status_panel.position.y + wave_size.y:
		_fail("The castle status panel must match and sit below the wave counter")
		return
	var speed_row_bottom := hud.speed_panel.get_node(
			"SpeedLayout/SpeedRow").get_global_rect().end.y
	if hud.castle_health_label.get_parent() != hud.speed_panel.get_node("SpeedLayout") \
			or hud.game_time_label.get_parent() != hud.speed_panel.get_node("SpeedLayout") \
			or hud.castle_health_label.get_global_rect().position.y < speed_row_bottom:
		_fail("Castle health and elapsed time must appear below the speed buttons")
		return
	if hud.command_bar.get_node("HoldCommand/Button").custom_minimum_size.x < 60.0:
		_fail("The command buttons must be visibly larger")
		return

	game.elapsed_time = 3661.0
	game.update_ui()
	if hud.game_time_label.text != "ВРЕМЯ ИГРЫ: 01:01:01" \
			or hud.castle_health_label.text != "ЗАМОК: 1000 / 1000":
		_fail("The status panel must show elapsed time and castle health")
		return

	hud.update_wave_display(3, 14, true)
	if hud.wave_number_label.text != "ВОЛНА 3" \
			or hud.wave_timer_label.text != "ДО НАЧАЛА: 14 СЕК":
		_fail("The next wave and countdown must appear in the top-center panel")
		return
	hud.update_wave_display(3, 0, false)
	if hud.wave_timer_label.visible:
		_fail("The wave countdown must hide once the wave starts")
		return
	hud.show_wave_start_notification(3)
	if not hud.wave_start_alert.visible \
			or hud.wave_start_alert_label.text != "НАЧАЛАСЬ ВОЛНА 3!":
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
	hud._toggle_game_pause()
	if get_tree().paused == was_paused or not hud.pause_button.button_pressed:
		_fail("The speed controls must be able to pause the game")
		return
	hud._toggle_game_pause()
	if get_tree().paused != was_paused or hud.pause_button.button_pressed != was_paused:
		_fail("The speed pause button must resume and reflect the game state")
		return

	var message_text := "Проверка центра сообщений"
	hud.add_warning(message_text)
	var message_id := int(hud.message_history.back()["id"])
	hud._archive_message(message_id)
	if not hud.message_inbox_button.visible:
		_fail("Archived messages must leave an inbox icon")
		return
	var was_tree_paused: bool = get_tree().paused
	var was_game_paused: bool = game.paused
	hud.open_message_center(message_id)
	if not get_tree().paused or not bool(game.paused) \
			or hud.message_detail_body.text != message_text:
		_fail("Opening a message must show its full text and pause the game")
		return
	hud._close_message_center()
	if get_tree().paused != was_tree_paused or bool(game.paused) != was_game_paused:
		_fail("Closing the message center must restore the previous pause state")
		return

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
