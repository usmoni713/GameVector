extends Node


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	if main_scene == null:
		push_error("gate_context_regression_test: could not load main scene")
		get_tree().quit(1)
		return
	var game := main_scene.instantiate()
	get_tree().root.add_child(game)
	await get_tree().process_frame
	var hud := game.get_node_or_null("UI/GameHUD")
	if hud == null or not hud.has_method("update_gate_context"):
		push_error("gate_context_regression_test: gate context API is missing")
		get_tree().quit(1)
		return
	var initial_state := bool(game.get("gate_open"))
	for index in 20:
		game.call("toggle_gate")
		var expected_open := not initial_state if index % 2 == 0 else initial_state
		if bool(game.get("gate_open")) != expected_open:
			push_error("gate_context_regression_test: gate state drifted at toggle %d" % index)
			get_tree().quit(1)
			return
	print("gate_context_regression_test: passed (20 toggles)")
	get_tree().quit(0)
