extends Node


class FakeHud:
	extends Node

	func add_warning(_message: String) -> void:
		pass


class FakeGame:
	extends Node

	var campaign_mode := true
	var current_phase := &"build"
	var paused := false
	var paused_by_menu := false
	var wave := 0
	var victory_wave_target := 10
	var resources := {"gold": 300, "food": 400, "wood": 200, "stone": 180}
	var hud := FakeHud.new()

	func update_ui() -> void:
		pass


func _ready() -> void:
	var fake_game := FakeGame.new()
	add_child(fake_game)
	var manager := (load("res://scripts/political_course_manager.gd") as GDScript) \
			.new() as PoliticalCourseManager
	manager.game = fake_game
	manager.enabled = true
	add_child(manager)
	if not manager._load_course_data():
		get_tree().quit(1)
		return
	var course_count := 0
	for node_id in manager.focus:
		if str(node_id).begins_with("P"):
			course_count += 1
	if course_count != 40 or manager.branches.size() != 4:
		push_error("Campaign must register exactly 40 courses across four branches")
		get_tree().quit(1)
		return

	var historical = (load("res://scripts/historical_event_manager.gd") as GDScript).new()
	add_child(historical)
	manager.enabled = false
	if not historical.setup(fake_game, manager) \
			or historical.event_data.size() != 10 \
			or not manager.events.has("drought"):
		push_error("Historical events must register alongside political courses")
		get_tree().quit(1)
		return
	var comic := (load("res://scripts/comic_cutscene_manager.gd") as GDScript) \
			.new() as ComicCutsceneManager
	add_child(comic)
	comic.setup(manager)
	var chosen_option: Array[String] = [""]
	var drought_event := {
		"title": "Drought",
		"text": "The drought threatens the harvest.",
		"options": [{"id": "ration", "label": "Ration supplies"}],
	}
	if not comic.present("drought", drought_event,
			func(option_id: String) -> void: chosen_option[0] = option_id) \
			or comic._frames.size() != 4:
		push_error("Comic cutscene must load and split its image into frames")
		get_tree().quit(1)
		return
	for _frame in comic._frames.size():
		comic._show_next_frame()
	if not comic.options_box.visible:
		push_error("Comic cutscene must show consequences after the final frame")
		get_tree().quit(1)
		return
	comic._choose_option("ration")
	if chosen_option[0] != "ration":
		push_error("Comic cutscene must return the selected consequence")
		get_tree().quit(1)
		return

	manager.enabled = true
	manager.completed_focus = ["root"]
	manager.political_points = 0.0
	manager.political_day_accumulator = 0.0
	manager._process(manager.political_day_seconds * 10.0)
	if not is_equal_approx(manager.political_points, 1.0) \
			or manager.get_opk_node_state("P01") != "available":
		push_error("Ten campaign days must generate one OPK and unlock the first course")
		get_tree().quit(1)
		return
	if not manager.start_course_with_opk("P01") \
			or not is_equal_approx(manager.political_points, 0.0):
		push_error("Starting a course must spend exactly one OPK")
		get_tree().quit(1)
		return
	print("Campaign progression and OPK tests passed")
	get_tree().quit(0)
