extends Node


class FakePoliticalHud:
	extends Node

	func add_warning(_text: String) -> void:
		pass


class FakePoliticalGame:
	extends Node
	var paused := false
	var paused_by_menu := false
	var current_phase := &"build"
	var wave := 1
	var victory_wave_target := 10
	var hud: FakePoliticalHud = FakePoliticalHud.new()
	var world_map = null
	var resources := {"gold": 300, "food": 400, "wood": 200}
	var elapsed_time := 0.0

	func update_ui() -> void:
		pass


func _ready() -> void:
	var manager := (load("res://scripts/political_course_manager.gd") as GDScript) \
			.new() as PoliticalCourseManager
	add_child(manager)
	if not manager._load_course_data():
		get_tree().quit(1)
		return
	if not manager.events.has("drought"):
		push_error("Drought historical event must be registered")
		get_tree().quit(1)
		return
	manager._apply_effects([
		{"type":"temporary_modifier","id":"ration_movement_speed","value":0.85,"days":5},
		{"type":"temporary_modifier","id":"ration_damage","value":0.85,"days":5},
		{"type":"modifier","id":"revolt_risk_mult","value":1.10},
	])
	var drought_modifiers := manager.get_modifiers()
	if not is_equal_approx(drought_modifiers["ration_movement_speed"], 0.85) \
			or not is_equal_approx(drought_modifiers["ration_damage"], 0.85) \
			or not is_equal_approx(drought_modifiers["revolt_risk_mult"], 1.10) \
			or not is_equal_approx(manager.temporary_modifier_days, 5.0):
		push_error("Ration choice must apply movement, damage and revolt penalties for five days")
		get_tree().quit(1)
		return
	var vladimir_nodes := 0
	for node_id in manager.focus:
		if str(node_id).begins_with("P"):
			vladimir_nodes += 1
	if vladimir_nodes != 40:
		push_error("Exactly 40 Vladimir political courses must be registered")
		get_tree().quit(1)
		return
	for node_number in range(1, 41):
		if not manager.focus.has("P%02d" % node_number):
			push_error("Missing Vladimir political course P%02d" % node_number)
			get_tree().quit(1)
			return
	manager.enabled = true
	manager.events_held = true
	manager.flags["faith"] = "christian"
	manager.completed_focus = ["VO1"]

	manager._queue_events_for_year(991)
	if manager.event_queue != ["ev_return_priests"]:
		push_error("Christian campaign must first queue the return of priests")
		get_tree().quit(1)
		return
	manager.event_queue.clear()
	manager.resolved_events.append("ev_return_priests")
	manager.flags["greek_clergy"] = true
	manager._queue_events_for_year(991)
	if manager.event_queue != ["ev_baptism"]:
		push_error("Welcomed priests must unlock the Dnieper baptism event")
		get_tree().quit(1)
		return

	manager._apply_effects(_effects_for(manager, "ev_baptism", "baptize"))
	if not bool(manager.flags.get("mass_baptism", false)) \
			or not is_equal_approx(manager.get_modifiers()["morale_mult"], 1.05):
		push_error("Mass baptism must persist its flag and morale modifier")
		get_tree().quit(1)
		return
	manager.event_queue.clear()
	manager.resolved_events.append("ev_baptism")
	manager._queue_events_for_year(992)
	if manager.event_queue != ["ev_perun_dnieper"]:
		push_error("Mass baptism must unlock the Perun idol event")
		get_tree().quit(1)
		return

	manager._apply_effects(_effects_for(manager, "ev_perun_dnieper", "destroy"))
	if not bool(manager.flags.get("perun_idol_destroyed", false)) \
			or not is_equal_approx(manager.get_modifiers()["morale_mult"], 1.0815):
		push_error("Destroying the idol must apply and stack the campaign morale bonus")
		get_tree().quit(1)
		return
	if not manager.get_save_data()["flags"].has("perun_idol_destroyed"):
		push_error("Campaign event outcomes must persist in save data")
		get_tree().quit(1)
		return

	var other_faith := (load("res://scripts/political_course_manager.gd") as GDScript) \
			.new() as PoliticalCourseManager
	add_child(other_faith)
	if not other_faith._load_course_data():
		get_tree().quit(1)
		return
	other_faith.enabled = true
	other_faith.events_held = true
	other_faith.flags["faith"] = "pagan"
	other_faith.completed_focus = ["VO1"]
	other_faith._queue_events_for_year(991)
	if not other_faith.event_queue.is_empty():
		push_error("Christian historical events must not trigger for another faith")
		get_tree().quit(1)
		return

	var fake_game := FakePoliticalGame.new()
	add_child(fake_game)
	manager.game = fake_game
	manager.enabled = true
	if not manager.events.has("spring_flood"):
		push_error("Spring flood historical event must be registered")
		get_tree().quit(1)
		return
	manager._apply_effects([
		{"type":"add_wood","value":-80},
		{"type":"add_gold","value":-40},
		{"type":"bridge_repair","days":2},
	])
	if not is_equal_approx(manager.bridge_repair_days, 2.0):
		push_error("Bridge repair choice must set a two-day repair period")
		get_tree().quit(1)
		return
	manager._apply_effects([
		{"type":"bridge_repair","days":6},
		{"type":"temporary_modifier","id":"caravan_income_mult","value":0.60,"days":6},
	])
	if not is_equal_approx(manager.bridge_repair_days, 6.0) \
			or not is_equal_approx(manager.get_modifiers()["caravan_income_mult"], 0.60):
		push_error("Flood waiting choice must block the bridge for six days and reduce caravan income")
		get_tree().quit(1)
		return
	manager._apply_effects([
		{"type":"add_gold","value":80},
		{"type":"temporary_modifier","id":"trade_attack_mult","value":1.10,"days":7},
		{"type":"temporary_modifier","id":"trade_armor_mult","value":1.10,"days":7},
	])
	if not is_equal_approx(manager.get_modifiers()["trade_attack_mult"], 1.10) \
			or not is_equal_approx(manager.get_modifiers()["trade_armor_mult"], 1.10) \
			or not is_equal_approx(manager.temporary_modifier_days, 7.0):
		push_error("Trade choice must apply seven-day attack and armor bonuses")
		get_tree().quit(1)
		return
	if not manager.events.has("plague"):
		push_error("Plague historical event must be registered")
		get_tree().quit(1)
		return
	manager._apply_effects([
		{"type":"add_gold","value":-100},
		{"type":"plague_duration","days":3},
	])
	if not is_equal_approx(manager.plague_duration_days, 3.0):
		push_error("Quarantine choice must stop the plague after three days")
		get_tree().quit(1)
		return
	manager._apply_effects([
		{"type":"temporary_population_loss","percent":0.25,"days":6},
		{"type":"temporary_modifier","id":"worker_population_mult","value":0.75,"days":6},
		{"type":"temporary_modifier","id":"construction_speed_mult","value":0.75,"days":6},
	])
	if not is_equal_approx(manager.get_modifiers()["worker_population_mult"], 0.75) \
			or not is_equal_approx(manager.get_modifiers()["construction_speed_mult"], 0.75) \
			or not is_equal_approx(manager.population_loss_days, 6.0):
		push_error("Prayer and herbs choice must reduce workers and construction for six days")
		get_tree().quit(1)
		return
	if not manager.events.has("poludye_recruits"):
		push_error("Poludye recruits historical event must be registered")
		get_tree().quit(1)
		return
	manager.trigger_successful_excursion()
	if not manager.poludye_triggered \
			or not manager.event_queue.has("poludye_recruits"):
		push_error("A successful excursion must trigger the poludye recruits event")
		get_tree().quit(1)
		return
	manager.completed_focus = ["root"]
	manager.political_points = 0.0
	manager.political_points_per_day = 0.1
	manager.political_day_seconds = 45.0
	manager.political_day_accumulator = 0.0
	manager._process(450.0)
	if not is_equal_approx(manager.political_points, 1.0):
		push_error("Ten game days must accumulate exactly 1.0 political course point")
		get_tree().quit(1)
		return
	if not manager.start_course_with_opk("V1"):
		push_error("A political course must start for exactly 1.0 political course point")
		get_tree().quit(1)
		return
	if not is_equal_approx(manager.political_points, 0.0) \
			or manager.active_course_id != "V1":
		push_error("Starting a course must deduct one OPK and activate the selected focus")
		get_tree().quit(1)
		return

	print("Political course event chain and morale modifiers passed")
	get_tree().quit(0)


func _effects_for(manager: PoliticalCourseManager,
		event_id: String, option_id: String) -> Array:
	var event_data: Dictionary = manager.events[event_id]
	for option: Dictionary in event_data.get("options", []):
		if str(option.get("id", "")) == option_id:
			return option.get("effects", [])
	return []
