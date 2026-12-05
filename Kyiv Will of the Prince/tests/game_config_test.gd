extends SceneTree


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var config: GDScript = load("res://scripts/game_config.gd")
	var runtime := config.runtime_config()
	if runtime.is_empty():
		push_error("Game runtime configuration must load as a dictionary")
		quit(1)
		return
	if config.runtime_int("pools/unit_capacity", 0) != 256 \
			or config.runtime_int("pools/projectile_capacity", 0) != 128 \
			or config.runtime_int("timers/path_requests_per_frame", 0) != 4:
		push_error("Runtime pool and path-budget defaults changed unexpectedly")
		quit(1)
		return
	if config.runtime_float("missing/setting", 12.5) != 12.5:
		push_error("Runtime configuration fallback must return the supplied value")
		quit(1)
		return
	print("Game runtime configuration test passed")
	quit(0)
