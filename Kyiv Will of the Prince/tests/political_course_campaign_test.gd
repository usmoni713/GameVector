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
	var resources := {"gold": 300, "food": 400, "wood": 200, "stone": 180}
	var elapsed_time := 0.0
	var siege_start_count := 0
	var gate_open := true
	var historical_event_manager = null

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
	if vladimir_nodes != 41:
		push_error("Exactly 41 Vladimir political courses must be registered")
		get_tree().quit(1)
		return
	for node_number in range(1, 42):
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
			or not manager.focus.has("P41"):
		push_error("All ten historical events and the linked course must register")
		get_tree().quit(1)
		return
	if not manager.has_available_event_option("zmiev_ramparts"):
		push_error("A resource-affordable historical option must be available")
		get_tree().quit(1)
		return
	manager.political_points = 1.0
	manager._apply_effects([{"type":"unlock_focus","id":"P41"}])
	if manager.get_opk_node_state("P41") != "available" \
			or not manager.get_save_data()["event_unlocked_focus"].has("P41"):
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
	if not manager.events.has("steppe_raid"):
		push_error("The steppe raid historical event must be registered")
		get_tree().quit(1)
		return
	manager.active_course_id = ""
	manager._apply_effects(_effects_for(
			manager, "steppe_raid", "open_gates_refugees"))
	if not fake_game.gate_open:
		push_error("Opening the gates must leave the gate open")
		get_tree().quit(1)
		return
	manager.on_wave_cleared(2)
	if not manager.event_queue.has("steppe_raid") \
			or not bool(manager.flags.get("steppe_raid_triggered", false)) \
			or bool(manager.flags.get("steppe_refugees_reward_pending", true)) \
			or not is_equal_approx(manager.get_modifiers()["global_resource_mult"], 1.15):
		push_error("The raid must trigger before the next wave and reward refugees after victory")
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
	manager._apply_effects(_effects_for(
			manager, "steppe_raid", "seal_gates_manning"))
	if fake_game.gate_open or int(manager.flags.get("local_loyalty", 100)) != 95 \
			or not is_equal_approx(manager.delayed_invasion_seconds, 30.0) \
			or not is_equal_approx(manager.get_modifiers()["wall_archer_range_mult"], 1.15):
		push_error("Steppe raid choice must lower loyalty, garrison walls and schedule an invasion")
		get_tree().quit(1)
		return
	manager.drought_check_timer = 1000.0
	manager.trade_check_timer = 1000.0
	manager.plague_check_timer = 1000.0
	manager.poludye_check_timer = 1000.0
	get_tree().paused = true
	manager._process(30.0)
	get_tree().paused = false
	if fake_game.siege_start_count != 0 \
			or not is_equal_approx(manager.delayed_invasion_seconds, 30.0):
		push_error("Steppe invasion delay must pause while the event window is open")
		get_tree().quit(1)
		return
	manager._process(29.0)
	if fake_game.siege_start_count != 0:
		push_error("Steppe invasion must not launch before the 30-second delay")
		get_tree().quit(1)
		return
	manager._process(1.0)
	var pending_invasion := manager.take_pending_invasion()
	var invasion_units: Dictionary = pending_invasion.get("units", {})
	if fake_game.siege_start_count != 1 \
			or int(invasion_units.get("pecheneg_raider", 0)) != 14 \
			or int(invasion_units.get("pecheneg_horse_archer", 0)) != 8:
		push_error("Steppe invasion must launch once with its configured unit composition")
		get_tree().quit(1)
		return

	print("Political course event chain, modifiers, and steppe invasion passed")
	get_tree().quit(0)


func _effects_for(manager: PoliticalCourseManager,
		event_id: String, option_id: String) -> Array:
	var event_data: Dictionary = manager.events[event_id]
	for option: Dictionary in event_data.get("options", []):
		if str(option.get("id", "")) == option_id:
			return option.get("effects", [])
	return []
