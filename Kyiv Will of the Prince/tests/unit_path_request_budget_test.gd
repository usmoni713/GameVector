extends SceneTree

const PATH_REQUEST_LIMIT := 4
const TEST_REQUEST_COUNT := 12


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	await process_frame
	var game_script: GDScript = load("res://scripts/game.gd")
	var game = game_script.new()
	var unit_script: GDScript = load("res://scripts/unit.gd")
	var units: Array = []
	for _index in TEST_REQUEST_COUNT:
		var unit: Variant = unit_script.new()
		unit.path_request_pending = true
		units.append(unit)
		game.queue_unit_path_request(unit)
		game.queue_unit_path_request(unit)

	if game.unit_path_requests.size() != TEST_REQUEST_COUNT:
		push_error("Path requests must be deduplicated per unit")
		_cleanup(game, units)
		quit(1)
		return

	var standalone_queue := UnitPathRequestQueue.new()
	if not standalone_queue.queue(units[0]) or standalone_queue.queue(units[0]):
		push_error("Standalone path queue must deduplicate units")
		_cleanup(game, units)
		quit(1)
		return
	standalone_queue.forget(units[0])
	if standalone_queue.pending_units.has(units[0].get_instance_id()):
		push_error("Forgetting a pooled unit must remove its pending path")
		_cleanup(game, units)
		quit(1)
		return

	game._process_unit_path_requests()
	var resolved := 0
	for unit in units:
		if not bool(unit.get("path_request_pending")):
			resolved += 1
	if resolved != PATH_REQUEST_LIMIT:
		push_error("Only the configured number of path requests may resolve per frame")
		_cleanup(game, units)
		quit(1)
		return

	game._process_unit_path_requests()
	resolved = 0
	for unit in units:
		if not bool(unit.get("path_request_pending")):
			resolved += 1
	if resolved != PATH_REQUEST_LIMIT * 2:
		push_error("Path requests must respect the per-frame budget")
		_cleanup(game, units)
		quit(1)
		return
	game._process_unit_path_requests()
	for unit in units:
		if bool(unit.get("path_request_pending")):
			push_error("Queued path requests must eventually be processed")
			_cleanup(game, units)
			quit(1)
			return
	var compressed: PackedVector2Array = units[0]._compress_path(
			PackedVector2Array([
				Vector2(16.0, 16.0),
				Vector2(24.0, 16.0),
				Vector2(32.0, 16.0),
				Vector2(32.0, 24.0),
				Vector2(32.0, 32.0),
			]), Vector2(8.0, 16.0))
	if compressed.size() != 3 \
			or compressed[1] != Vector2(32.0, 16.0) \
			or compressed[2] != Vector2(32.0, 32.0):
		push_error("Path compression must retain only turning points and the destination")
		_cleanup(game, units)
		quit(1)
		return
	print("Unit path request budget tests passed")
	_cleanup(game, units)
	quit(0)


func _cleanup(game: Node, units: Array) -> void:
	for unit in units:
		if is_instance_valid(unit):
			unit.free()
	game.free()
