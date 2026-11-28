extends SceneTree

const EXPECTED_ACTION_KEYS: Dictionary = {
	&"game_cancel": KEY_ESCAPE,
	&"game_help": KEY_F1,
	&"game_save": KEY_F2,
	&"game_debug": KEY_F3,
	&"game_next_wave": KEY_F4,
	&"game_clear_enemies": KEY_F5,
	&"game_add_resources": KEY_F6,
	&"game_damage_castle": KEY_F7,
	&"game_repair_castle": KEY_F8,
	&"game_timescale": KEY_F9,
	&"game_spawn_wagon": KEY_F10,
	&"game_fullscreen": KEY_F11,
	&"game_restart": KEY_F12,
	&"game_council": KEY_C,
	&"game_supply_routes": KEY_M,
	&"game_toggle_gate": KEY_G,
	&"camera_move_up": KEY_W,
	&"camera_move_down": KEY_S,
	&"camera_move_left": KEY_A,
	&"camera_move_right": KEY_D,
	&"dev_gallery_all": KEY_U,
	&"dev_gallery_single": KEY_I,
	&"dev_print_positions": KEY_P,
}


func _initialize() -> void:
	for action in EXPECTED_ACTION_KEYS:
		if not InputMap.has_action(action):
			push_error("Missing input action: %s" % action)
			quit(1)
			return
		var events := InputMap.action_get_events(action)
		if events.size() != 1 or not events[0] is InputEventKey:
			push_error("Input action must have exactly one key event: %s" % action)
			quit(1)
			return
		var key_event := events[0] as InputEventKey
		var expected_key: int = EXPECTED_ACTION_KEYS[action]
		if int(key_event.keycode) != expected_key \
				or int(key_event.physical_keycode) != expected_key:
			push_error("Input action is bound to the wrong key: %s" % action)
			quit(1)
			return
	print("Input action tests passed")
	quit(0)
