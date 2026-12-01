extends Node


func _ready() -> void:
	var manager := (load("res://scripts/political_course_manager.gd") as GDScript) \
			.new() as PoliticalCourseManager
	add_child(manager)
	if not manager._load_course_data():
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

	print("Political course event chain and morale modifiers passed")
	get_tree().quit(0)


func _effects_for(manager: PoliticalCourseManager,
		event_id: String, option_id: String) -> Array:
	var event_data: Dictionary = manager.events[event_id]
	for option: Dictionary in event_data.get("options", []):
		if str(option.get("id", "")) == option_id:
			return option.get("effects", [])
	return []
