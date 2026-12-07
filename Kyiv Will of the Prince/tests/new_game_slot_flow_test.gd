extends Node

const MenuScene := preload("res://scenes/menu.tscn")
const GameScene := preload("res://scenes/main.tscn")
const MenuScript := preload("res://scripts/menu.gd")
const SaveManagerScript := preload("res://scripts/save_manager.gd")


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var save_manager = SaveManagerScript.new()
	var test_slot := 1000000000 + int(Time.get_ticks_usec() % 100000)
	while save_manager.has_save(test_slot):
		test_slot += 1

	var menu := MenuScene.instantiate() as Control
	add_child(menu)
	await get_tree().process_frame
	var cards := menu.get_node("SlotsPanel/Margin/Layout/SlotCardsBox/SlotCards")
	if cards.get_child_count() != 3:
		_finish_test(save_manager, test_slot, menu, null, 1,
				"New-game slot picker must show three shields")
		return
	var slot_card := cards.get_node("SlotCard1/Slot1") as Button
	var delete_button := cards.get_node("SlotCard1/DeleteSlot1") as Button
	var back_button := menu.get_node(
			"SlotsPanel/Margin/Layout/BackButton") as Button
	if not (menu.get_node("SlotsPanel/Margin/Layout/SlotCardsBox")
			.get_theme_stylebox("panel") is StyleBoxTexture) \
			or not (slot_card.get_theme_stylebox("normal") is StyleBoxTexture) \
			or not (delete_button.get_theme_stylebox("normal") is StyleBoxTexture) \
			or not (back_button.get_theme_stylebox("normal") is StyleBoxTexture) \
			or back_button.get_node_or_null("BitmapText") == null:
		_finish_test(save_manager, test_slot, menu, null, 1,
				"Slot cards and the back button must use the pixel-art menu theme")
		return
	var button_paths := [
		"MainPanel/Margin/Layout/ButtonGroup/GroupMargin/ButtonsLayout/NewGameButton",
		"MainPanel/Margin/Layout/ButtonGroup/GroupMargin/ButtonsLayout/LoadGameButton",
		"MainPanel/Margin/Layout/ButtonGroup/GroupMargin/ButtonsLayout/ExitButton",
		"SlotsPanel/Margin/Layout/BackButton",
	]
	for button_path in button_paths:
		var button := menu.get_node(button_path) as Button
		var bitmap_label := button.get_node_or_null("BitmapText")
		if button.get_theme_font_size("font_size") < 20:
			_finish_test(save_manager, test_slot, menu, null, 1,
					"Menu buttons must use the increased font size")
			return
		if bitmap_label != null:
			if bitmap_label.get("font_style") != "sm_light/" \
					or float(bitmap_label.get("glyph_scale")) < 1.15 \
					or not button.text.is_empty() \
					or str(button.get_meta("bitmap_text_source", "")) == "" \
					or str(bitmap_label.get("label_text")) \
							!= str(button.get_meta("bitmap_text_source", "")):
				_finish_test(save_manager, test_slot, menu, null, 1,
						"Bitmap button labels must be the only rendered button text")
				return
		else:
			for color_name in ["font_color", "font_hover_color", "font_pressed_color",
					"font_disabled_color"]:
				if button.get_theme_color(color_name) != Color.WHITE:
					_finish_test(save_manager, test_slot, menu, null, 1,
							"Menu button %s has non-white %s" % [
								button_path, color_name])
					return
	var slot_plus_labels: Array = menu.get("slot_card_plus_labels")
	for plus_label in slot_plus_labels:
		if plus_label.get_theme_color("font_color") != Color.WHITE:
			_finish_test(save_manager, test_slot, menu, null, 1,
					"Slot card labels must be white")
			return
	for control_path in [
		"SetupPanel/Margin/Layout/OptionsScroll/Options/Tutorial",
		"SetupPanel/Margin/Layout/OptionsScroll/Options/FastResources",
		"SetupPanel/Margin/Layout/OptionsScroll/Options/Campaign",
	]:
		var control := menu.get_node(control_path) as Control
		var bitmap_label := control.get_node_or_null("BitmapText") as Control
		if bitmap_label == null \
				or str(bitmap_label.get("label_text")) \
						!= str(control.get_meta("bitmap_text_source", "")):
			_finish_test(save_manager, test_slot, menu, null, 1,
					"Setup option buttons must render their saved bitmap labels")
			return

	menu.call("start_new_game")
	if not menu.get_node("SlotsPanel/Margin/Layout/SlotCardsBox").visible:
		_finish_test(save_manager, test_slot, menu, null, 1,
				"New-game button must open the shield slot picker")
		return

	var free_card: Button
	for slot in range(1, 4):
		var card_container := cards.get_node("SlotCard%d" % slot) as VBoxContainer
		var card := card_container.get_node("Slot%d" % slot) as Button
		var card_delete_button := card_container.get_node("DeleteSlot%d" % slot) as Button
		var occupied: bool = save_manager.has_save(slot)
		if card.disabled != occupied or card_delete_button.disabled == occupied:
			_finish_test(save_manager, test_slot, menu, null, 1,
					"Occupied shields must have an active delete button")
			return
		if not occupied:
			free_card = card
			break
	var selected_new_slot := test_slot
	if free_card != null:
		selected_new_slot = int(str(free_card.name).trim_prefix("Slot"))
		free_card.pressed.emit()
		if not menu.get_node("SetupPanel").visible \
				or int(menu.get("selected_new_game_slot")) != selected_new_slot:
			_finish_test(save_manager, test_slot, menu, null, 1,
					"Selecting a free shield must open setup for that slot")
			return
	else:
		menu.call("_on_new_game_slot_pressed", selected_new_slot)
		if not menu.get_node("SetupPanel").visible \
				or int(menu.get("selected_new_game_slot")) != selected_new_slot:
			_finish_test(save_manager, test_slot, menu, null, 1,
					"A temporary free shield must open setup when all slots are occupied")
			return
	await get_tree().process_frame
	var difficulty := menu.get_node(
			"SetupPanel/Margin/Layout/OptionsScroll/Options/DifficultyRow/Difficulty") \
			as OptionButton
	var difficulty_bitmap := difficulty.get_node("BitmapText")
	if not difficulty.text.is_empty() \
			or difficulty_bitmap.get("font_style") != "sm_light/" \
			or float(difficulty_bitmap.get("glyph_scale")) < 1.15:
		_finish_test(save_manager, test_slot, menu, null, 1,
				"Option button bitmap label must be the only rendered selection text")
		return
	difficulty.item_selected.emit(3)
	if not difficulty.text.is_empty() \
			or difficulty_bitmap.get("label_text") != difficulty.get_item_text(3):
		_finish_test(save_manager, test_slot, menu, null, 1,
				"Option selection must update without restoring native text")
		return
	if not save_manager.save_game(test_slot, {"seed": 1234}):
		_finish_test(save_manager, test_slot, menu, null, 1,
				"Could not create a temporary save for the resume test")
		return
	menu.call("show_slots")
	menu.call("load_slot", test_slot)
	if int(menu.get("pending_slot_load")) != test_slot:
		_finish_test(save_manager, test_slot, menu, null, 1,
				"Selecting a saved slot must resume its saved game")
		return
	if not menu.get_node("LoadingOverlay").visible \
			or menu.get_node("MainPanel").visible \
			or not menu.get_node(
					"LoadingOverlay/Center/LoadingPanel/Margin/Layout/ProgressBar").visible:
		_finish_test(save_manager, test_slot, menu, null, 1,
				"Loading must show the bottom progress panel without menu buttons")
		return
	menu.call("_cancel_scene_loading")
	if menu.get("scene_loading") \
			or menu.get_node("LoadingOverlay").visible \
			or not menu.get_node("MainPanel").visible:
		_finish_test(save_manager, test_slot, menu, null, 1,
				"Canceling loading must return to the main menu")
		return
	menu.call("request_delete_slot", test_slot)
	var delete_confirmation := menu.get_node("DeleteSlotConfirmation") as ConfirmationDialog
	if not delete_confirmation.visible:
		_finish_test(save_manager, test_slot, menu, null, 1,
				"Deleting a save must ask for confirmation")
		return
	menu.call("_confirm_delete_slot")
	if save_manager.has_save(test_slot):
		_finish_test(save_manager, test_slot, menu, null, 1,
				"Confirming deletion must free the selected slot")
		return
	menu.call("start_new_game")
	menu.call("_on_new_game_slot_pressed", test_slot)
	if not menu.get_node("SetupPanel").visible \
			or int(menu.get("selected_new_game_slot")) != test_slot:
		_finish_test(save_manager, test_slot, menu, null, 1,
				"A deleted slot must be reusable for a new game")
		return
	var scene_load_status := ResourceLoader.load_threaded_get_status(
			"res://scenes/main.tscn")
	for attempt in range(120):
		if scene_load_status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			break
		await get_tree().process_frame
		scene_load_status = ResourceLoader.load_threaded_get_status(
				"res://scenes/main.tscn")
	if scene_load_status == ResourceLoader.THREAD_LOAD_LOADED:
		ResourceLoader.load_threaded_get("res://scenes/main.tscn")
	menu.queue_free()
	await get_tree().process_frame

	MenuScript.pending_config = {
		"difficulty": 0,
		"map_size": 0,
		"save_slot": test_slot,
		"wave_count": 5,
		"tutorial": true,
		"fast_resources": false,
		"campaign_mode": false
	}
	var game := GameScene.instantiate()
	get_tree().root.add_child(game)
	var initialized := false
	for _frame in 180:
		if bool(game.get("initialization_complete")):
			initialized = true
			break
		await get_tree().process_frame
	if not initialized:
		_finish_test(save_manager, test_slot, null, game, 1,
				"Game loading did not finish within the test timeout")
		return
	for attempt in range(20):
		if save_manager.has_save(test_slot):
			break
		await get_tree().process_frame
	if not save_manager.has_save(test_slot):
		_finish_test(save_manager, test_slot, null, game, 1,
				"Starting a new game must create its initial save")
		return
	var saved_data: Dictionary = save_manager.load_game(test_slot)
	if int(saved_data.get("map_size", -1)) != 0:
		_finish_test(save_manager, test_slot, null, game, 1,
				"Initial save must retain the selected game setup")
		return
	if not MenuScript.pending_config.is_empty():
		_finish_test(save_manager, test_slot, null, game, 1,
				"New-game setup must be consumed after starting")
		return
	if not save_manager.delete_game(test_slot):
		_finish_test(save_manager, test_slot, null, game, 1,
				"Test save cleanup failed")
		return
	if save_manager.has_save(test_slot):
		_finish_test(save_manager, test_slot, null, game, 1,
				"Deleted test save must no longer occupy its slot")
		return

	_finish_test(save_manager, test_slot, null, game, 0,
			"New-game slot flow and initial save test passed")


func _finish_test(save_manager: Object, slot: int, menu: Node, game: Node,
		exit_code: int, message: String) -> void:
	if save_manager.has_save(slot):
		save_manager.delete_game(slot)
	if is_instance_valid(menu):
		menu.queue_free()
	if is_instance_valid(game):
		game.queue_free()
	if exit_code == 0:
		print(message)
	else:
		push_error(message)
	get_tree().quit(exit_code)
