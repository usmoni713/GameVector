extends Node


func _ready() -> void:
	var game_scene := load("res://scenes/main.tscn") as PackedScene
	var game := game_scene.instantiate()
	add_child(game)
	await get_tree().process_frame

	var hud: GameHUD = game.hud
	hud._set_game_speed(2.0)
	if not is_equal_approx(Engine.time_scale, 2.0) \
			or not hud.speed_buttons[1].button_pressed:
		_fail("The speed controls must update the game time scale")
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
