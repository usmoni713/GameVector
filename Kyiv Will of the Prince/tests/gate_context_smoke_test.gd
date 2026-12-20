extends Node


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	if main_scene == null:
		push_error("gate_context_smoke_test: could not load main scene")
		get_tree().quit(1)
		return
	var game := main_scene.instantiate()
	get_tree().root.add_child(game)
	await get_tree().process_frame
	var hud := game.get_node_or_null("UI/GameHUD")
	if hud == null or not hud.has_method("update_gate_context"):
		push_error("gate_context_smoke_test: GameHUD is missing update_gate_context")
		get_tree().quit(1)
		return
	game.unit_commands.select_gatehouse(0)
	hud.call("_refresh_gate_panel")
	var gate_upgrade_button := hud.get("gate_upgrade_button") as Button
	if gate_upgrade_button == null or gate_upgrade_button.disabled:
		push_error("gate_context_smoke_test: affordable stone upgrade is unavailable")
		get_tree().quit(1)
		return
	var gatehouse: Dictionary = game.world_map.fortification_gatehouses[0]
	var wooden_gate_hp := float(gatehouse["max_hp"])
	gate_upgrade_button.emit_signal("pressed")
	hud.call("_refresh_gate_panel")
	if game.world_map.fortification_level != 2 \
			or int(gatehouse["material_tier"]) != 2 \
			or float(gatehouse["max_hp"]) <= wooden_gate_hp \
			or float(gatehouse["hp"]) != 1450.0 \
			or float(gatehouse["armor"]) != 18.0 \
			or int(game.resources["wood"]) != 0 \
			or int(game.resources["stone"]) != 0 \
			or int(game.resources["gold"]) != 60 \
			or not gate_upgrade_button.disabled:
		push_error("gate_context_smoke_test: gate upgrade did not reach stone tier")
		get_tree().quit(1)
		return
	var original_gate_state := bool(game.get("gate_open"))
	for index in 20:
		game.call("toggle_gate")
		var expected_open := not original_gate_state if index % 2 == 0 \
				else original_gate_state
		if bool(game.get("gate_open")) != expected_open:
			push_error("gate_context_smoke_test: gate state drifted at toggle %d" % index)
			get_tree().quit(1)
			return
	print("gate_context_smoke_test: passed (20 toggles)")
	get_tree().quit(0)
