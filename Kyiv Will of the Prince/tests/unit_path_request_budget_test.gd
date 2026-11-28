extends SceneTree

const PATH_REQUEST_LIMIT := 8
const TEST_REQUEST_COUNT := 12


func _initialize() -> void:
	var game_script: GDScript = load("res://scripts/game.gd")
	var game = game_script.new()
	var units: Array[BattleUnit] = []
	for _index in TEST_REQUEST_COUNT:
		var unit := BattleUnit.new()
		unit.path_request_pending = true
		units.append(unit)
		game.queue_unit_path_request(unit)
		game.queue_unit_path_request(unit)

	if game.unit_path_requests.size() != TEST_REQUEST_COUNT:
		push_error("Path requests must be deduplicated per unit")
		game.free()
		quit(1)
		return

	game._process_unit_path_requests()
	var resolved := 0
	for unit in units:
		if not unit.path_request_pending:
			resolved += 1
	if resolved != PATH_REQUEST_LIMIT:
		push_error("Only the configured number of path requests may resolve per frame")
		game.free()
		quit(1)
		return

	game._process_unit_path_requests()
	for unit in units:
		if unit.path_request_pending:
			push_error("Queued path requests must eventually be processed")
			game.free()
			quit(1)
			return
	print("Unit path request budget tests passed")
	game.free()
	quit(0)
