extends Node


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var original_camera_speed := int(SettingsManager.get_setting("camera_speed"))
	var menu_scene := load("res://scenes/menu.tscn") as PackedScene
	if menu_scene == null:
		push_error("settings_smoke_test: could not load menu scene")
		get_tree().quit(1)
		return
	var menu := menu_scene.instantiate()
	get_tree().root.add_child(menu)
	await get_tree().process_frame
	menu.call("_open_settings_screen")
	await get_tree().process_frame
	var screen := menu.get_node_or_null("SettingsScreen")
	if screen == null:
		push_error("settings_smoke_test: settings screen was not opened")
		get_tree().quit(1)
		return
	var controls: Dictionary = screen.get("_controls")
	var camera_control: OptionButton = controls["camera_speed"]["control"]
	camera_control.select(2)
	camera_control.item_selected.emit(2)
	if int(SettingsManager.get_setting("camera_speed")) != 2:
		push_error("settings_smoke_test: camera speed did not apply")
		get_tree().quit(1)
		return
	SettingsManager.set_setting("battle_scale", 3)
	if not is_equal_approx(SettingsManager.get_battle_scale_multiplier(), 2.0):
		push_error("settings_smoke_test: battle scale did not apply")
		get_tree().quit(1)
		return
	if not SettingsManager.should_show_health_bar(false, 50.0, 100.0):
		push_error("settings_smoke_test: default health bar mode is incorrect")
		get_tree().quit(1)
		return
	SettingsManager.set_setting("camera_speed", original_camera_speed)
	SettingsManager.set_setting("battle_scale", 1)
	screen.call("_close")
	await get_tree().process_frame
	if is_instance_valid(menu.settings_screen):
		push_error("settings_smoke_test: settings screen did not close cleanly")
		get_tree().quit(1)
		return
	menu.queue_free()
	print("settings_smoke_test: passed")
	get_tree().quit(0)
