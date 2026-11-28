extends SceneTree

const REQUIRED_ACTIONS: Array[StringName] = [
	&"game_cancel",
	&"game_help",
	&"game_save",
	&"game_debug",
	&"game_next_wave",
	&"game_clear_enemies",
	&"game_add_resources",
	&"game_damage_castle",
	&"game_repair_castle",
	&"game_timescale",
	&"game_spawn_wagon",
	&"game_fullscreen",
	&"game_restart",
	&"game_council",
	&"game_supply_routes",
	&"game_toggle_gate",
	&"camera_move_up",
	&"camera_move_down",
	&"camera_move_left",
	&"camera_move_right",
	&"dev_gallery_all",
	&"dev_gallery_single",
	&"dev_print_positions",
]


func _initialize() -> void:
	for action in REQUIRED_ACTIONS:
		if not InputMap.has_action(action):
			push_error("Missing input action: %s" % action)
			quit(1)
			return
		if InputMap.action_get_events(action).is_empty():
			push_error("Input action has no events: %s" % action)
			quit(1)
			return
	print("Input action tests passed")
	quit(0)
