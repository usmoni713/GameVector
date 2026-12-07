extends Node


class FakePoliticalHud:
	extends Node

	func add_warning(_text: String) -> void:
		pass


class FakePoliticalGame:
	extends Node
	var paused := false
	var paused_by_menu := false
	var campaign_mode := true
	var current_phase := &"build"
	var wave := 1
	var victory_wave_target := 10
	var hud: FakePoliticalHud = FakePoliticalHud.new()
	var world_map = null
	var resources := {"gold": 300, "food": 400, "wood": 200, "stone": 180}
	var elapsed_time := 0.0
	var siege_start_count := 0
	var gate_open := true
	var historical_event_manager = null
	var garrison_archer_call_count := 0
	var invasion_calls: Array[Dictionary] = []

	func update_ui() -> void:
		pass

	func apply_supply_buffs() -> void:
		pass

	func start_siege() -> void:
		siege_start_count += 1

	func toggle_gate() -> void:
		gate_open = not gate_open

	func wall_garrison_points(_count: int) -> Array[Vector2]:
		return []

	func garrison_archers_on_walls() -> int:
		garrison_archer_call_count += 1
		return 2

	func spawn_campaign_invasion(units: Dictionary, faction: String) -> int:
		invasion_calls.append({"units": units.duplicate(true), "faction": faction})
		return 22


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
			or not is_equal_approx(
					manager.temporary_modifiers["ration_movement_speed"]["days"], 5.0):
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
	manager.completed_focus = ["V2"]
	manager._queue_events_for_year(986)
	if manager.event_queue != ["envoys"]:
		push_error("Completing V2 must queue the 986 envoys event")
		get_tree().quit(1)
		return
	manager.event_queue.clear()
	manager.completed_focus = ["A3"]
	manager._queue_events_for_year(988)
	if manager.event_queue != ["korsun"]:
		push_error("Completing A3 must queue the 988 Korsun event")
		get_tree().quit(1)
		return
	manager.event_queue.clear()
	manager._queue_events_for_year(997)
	if manager.event_queue != ["jelly"]:
		push_error("The 997 campaign year must queue the Belgorod defense event")
		get_tree().quit(1)
		return
	manager.event_queue.clear()
	manager._queue_events_for_year(1015)
	if manager.event_queue != ["yaroslav", "berestovo"]:
		push_error("The campaign ending must queue Yaroslav and Berestovo")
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
	var historical_manager = load("res://scripts/historical_event_manager.gd").new()
	add_child(historical_manager)
	manager.enabled = false
	if not historical_manager.setup(fake_game, manager):
		push_error("Historical event manager must load its configuration")
		get_tree().quit(1)
		return
	manager.enabled = true
	if historical_manager.event_data.size() != 10 \
			or not manager.events.has("ransom_varangians") \
			or not manager.events.has("pereyaslav_duel") \
			or not manager.focus.has("P40"):
		push_error("All ten historical events and the linked course must register")
		get_tree().quit(1)
		return
	if not manager.has_available_event_option("zmiev_ramparts"):
		push_error("A resource-affordable historical option must be available")
		get_tree().quit(1)
		return
	manager.political_points = 1.0
	manager._apply_effects([{"type":"unlock_focus","id":"P40"}])
	if manager.get_opk_node_state("P40") != "available" \
			or not manager.get_save_data()["flags"]["event_unlocked_focus"].has("P40"):
		push_error("Historical decisions must unlock and save their linked political course")
		get_tree().quit(1)
		return
	fake_game.resources = {"gold": 0, "food": 0, "wood": 0, "stone": 0}
	if manager.has_available_event_option("zmiev_ramparts"):
		push_error("Historical choices must not open when every option is unaffordable")
		get_tree().quit(1)
		return
	fake_game.resources = {"gold": 300, "food": 400, "wood": 200, "stone": 180}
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
			or not is_equal_approx(
					manager.temporary_modifiers["trade_attack_mult"]["days"], 7.0):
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
	manager._apply_effects([
		{"type":"garrison_archers_on_walls"},
		{"type":"delayed_invasion","delay":30.0,"faction":"pecheneg",
				"units":{"pecheneg_raider":14,"pecheneg_horse_archer":8}},
	])
	var invasion_save := manager.get_save_data()
	if fake_game.garrison_archer_call_count != 1 \
			or manager.pending_invasions.size() != 1 \
			or not invasion_save.has("pending_invasions"):
		push_error("Historical raid choices must garrison archers and save a pending invasion")
		get_tree().quit(1)
		return
	manager._process(29.0)
	if not fake_game.invasion_calls.is_empty():
		push_error("A scripted invasion must wait for its configured delay")
		get_tree().quit(1)
		return
	manager._process(1.0)
	if fake_game.invasion_calls.size() != 1 \
			or str(fake_game.invasion_calls[0]["faction"]) != "pecheneg" \
			or fake_game.invasion_calls[0]["units"] \
					!= {"pecheneg_raider":14,"pecheneg_horse_archer":8} \
			or not manager.pending_invasions.is_empty():
		push_error("A delayed raid must spawn its configured force when the timer expires")
		get_tree().quit(1)
		return
	if not manager.events.has("poludye_recruits"):
		push_error("Poludye recruits historical event must be registered")
		get_tree().quit(1)
		return
	if not manager.events.has("steppe_raid"):
		push_error("The steppe raid historical event must be registered")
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
	if not manager.start_course_with_opk("P01"):
		push_error("A political course must start for exactly 1.0 political course point")
		get_tree().quit(1)
		return
	if not is_equal_approx(manager.political_points, 0.0) \
			or manager.active_course_id != "P01":
		push_error("Starting a course must deduct one OPK and activate the selected focus")
		get_tree().quit(1)
		return
	print("40-course campaign, historical events, and OPK progression passed")
	get_tree().quit(0)


func _effects_for(manager: PoliticalCourseManager,
		event_id: String, option_id: String) -> Array:
	var event_data: Dictionary = manager.events[event_id]
	for option: Dictionary in event_data.get("options", []):
		if str(option.get("id", "")) == option_id:
			return option.get("effects", [])
	return []
