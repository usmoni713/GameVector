extends SceneTree

const GameConfigScript = preload("res://scripts/game_config.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var runtime := GameConfigScript.runtime_config()
	if runtime.is_empty():
		push_error("Game runtime configuration must load as a dictionary")
		quit(1)
		return
	if GameConfigScript.runtime_int("pools/unit_capacity", 0) != 256 \
			or GameConfigScript.runtime_int("pools/projectile_capacity", 0) != 128 \
			or GameConfigScript.runtime_int("timers/path_requests_per_frame", 0) != 4:
		push_error("Runtime pool and path-budget defaults changed unexpectedly")
		quit(1)
		return
	if GameConfigScript.runtime_float("camera/pan_speed", 0.0) != 600.0 \
			or GameConfigScript.runtime_float("aura/radius", 0.0) != 120.0 \
			or GameConfigScript.runtime_float("economy/starting_food", 0.0) != 1200.0:
		push_error("Runtime camera, aura, or economy defaults changed unexpectedly")
		quit(1)
		return
	if GameConfigScript.runtime_float("units/target_rescan_interval", 0.0) != 0.5 \
			or GameConfigScript.runtime_float("units/separation_radius", 0.0) != 30.0 \
			or GameConfigScript.runtime_float("units/shallow_water_speed_mult", 0.0) != 0.75:
		push_error("Runtime unit movement defaults changed unexpectedly")
		quit(1)
		return
	if GameConfigScript.runtime_float("political/points_per_day", 0.0) != 0.1 \
			or GameConfigScript.runtime_float("political/course_cost", 0.0) != 1.0 \
			or GameConfigScript.runtime_float("political/day_seconds", 0.0) != 45.0:
		push_error("Political OPK defaults changed unexpectedly")
		quit(1)
		return
	if GameConfigScript.runtime_float("missing/setting", 12.5) != 12.5:
		push_error("Runtime configuration fallback must return the supplied value")
		quit(1)
		return
	print("Game runtime configuration test passed")
	quit(0)
