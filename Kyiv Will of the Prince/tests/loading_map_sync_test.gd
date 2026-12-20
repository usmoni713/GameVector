extends Node

const LoadingScreenScript = preload("res://scripts/aldmark_loading_screen.gd")
const TEST_SEED := 62719

var _started_map: WorldMap
var _started_settings: Dictionary = {}


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var loading_screen := LoadingScreenScript.new()
	loading_screen.configure({
		"difficulty": 1,
		"map_size": 0,
		"save_slot": 1,
		"wave_count": 5,
		"tutorial": false,
		"fast_resources": false,
		"campaign_mode": false,
		"profile_name": "Test",
		"seed": TEST_SEED,
	})
	loading_screen.start_requested.connect(_on_start_requested)
	add_child(loading_screen)

	var start_time := Time.get_ticks_msec()
	while not is_instance_valid(loading_screen.get("_procedural_houses")) \
			and Time.get_ticks_msec() - start_time < 60000:
		await get_tree().process_frame
	if not is_instance_valid(loading_screen.get("_procedural_houses")):
		_fail("Loading screen did not generate procedural houses")
		return

	loading_screen.set("_ready_to_start", true)
	loading_screen.call("_start_game")
	var world_map := loading_screen.get("world_map") as WorldMap
	var prepared_houses := _started_settings.get("procedural_houses_node") as Node2D
	if _started_map != world_map or world_map == null \
			or world_map.seed_value != TEST_SEED \
			or int(_started_settings.get("seed", 0)) != world_map.seed_value:
		_fail("Loading screen did not pass its generated map and effective seed to the game")
		return
	if not is_instance_valid(prepared_houses) \
			or not bool(prepared_houses.call("is_generated_for", world_map)):
		_fail("Prepared procedural houses were not generated for the handed-off map")
		return
	var house_count := 0
	for building: Dictionary in world_map.buildings:
		if bool(building.get("procedural_house", false)):
			house_count += 1
	if house_count == 0:
		_fail("The loading preview map contains no generated residential houses")
		return

	print("Loading map synchronization test passed")
	get_tree().quit(0)


func _on_start_requested(world_map: WorldMap, game_settings: Dictionary) -> void:
	_started_map = world_map
	_started_settings = game_settings


func _fail(message: String) -> void:
	push_error(message)
	get_tree().quit(1)
