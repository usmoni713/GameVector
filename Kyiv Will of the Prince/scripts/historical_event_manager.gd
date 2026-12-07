class_name HistoricalEventManager
extends Node
## Дневная проверка контекстных исторических событий кампании.

const GameConfigScript = preload("res://scripts/game_config.gd")
const CampaignAtlasScript = preload("res://scripts/campaign_atlas.gd")

var game
var course_manager
var enabled := false
var event_data: Dictionary = {}
var alias_to_event: Dictionary = {}
var day_seconds := 45.0
var day_accumulator := 0.0
var day_count := 0
var last_event_day := -100000
var event_cooldowns: Dictionary = {}
var decisions: Dictionary = {}
var requested_events: Dictionary = {}
var pending_event_id := ""
var global_cooldown_days := 2


func setup(p_game, p_course_manager) -> bool:
	game = p_game
	course_manager = p_course_manager
	process_mode = Node.PROCESS_MODE_ALWAYS
	event_data = GameConfigScript.historical_events().get("events", {})
	if event_data.size() < 10:
		push_error("HistoricalEventManager: historical_events.json must define at least 10 events")
		return false
	global_cooldown_days = int(GameConfigScript.historical_events().get(
			"global_cooldown_days", 2))
	day_seconds = maxf(1.0, float(course_manager.political_day_seconds))
	_register_events()
	if not course_manager.event_resolved.is_connected(_on_event_resolved):
		course_manager.event_resolved.connect(_on_event_resolved)
	enabled = bool(course_manager.enabled)
	if enabled:
		_prewarm_event_images()
	return true


func begin_campaign() -> void:
	enabled = game != null and course_manager != null \
			and bool(game.campaign_mode) and bool(course_manager.enabled)
	day_accumulator = 0.0
	day_count = 0
	last_event_day = -100000
	event_cooldowns.clear()
	decisions.clear()
	requested_events.clear()
	pending_event_id = ""


func _process(delta: float) -> void:
	if not enabled or game == null or course_manager == null \
			or not bool(game.campaign_mode) or get_tree().paused \
			or bool(game.paused) or bool(game.paused_by_menu):
		return
	day_accumulator += delta
	# Защита от зависания: не более 24 игровых дней за один кадр.
	var day_steps := 0
	while day_accumulator >= day_seconds and day_steps < 24:
		day_accumulator -= day_seconds
		day_count += 1
		day_steps += 1
		_check_daily_events()


func _register_events() -> void:
	alias_to_event.clear()
	for raw_event_id in event_data:
		var event_id := str(raw_event_id)
		var definition: Dictionary = event_data[event_id]
		var ui_definition := definition.duplicate(true)
		for manager_key in [
			"aliases", "daily", "chance_per_day", "cooldown_days", "conditions"
		]:
			ui_definition.erase(manager_key)
		course_manager.events[event_id] = ui_definition
		for alias_value in definition.get("aliases", []):
			var alias := str(alias_value)
			alias_to_event[alias] = event_id
			course_manager.events[alias] = ui_definition


func _prewarm_event_images() -> void:
	for definition: Dictionary in event_data.values():
		var image_name := str(definition.get("image", ""))
		if image_name.is_empty():
			continue
		CampaignAtlasScript.event_texture(image_name)
		CampaignAtlasScript.event_texture(image_name, true)


func canonical_event_id(event_id: String) -> String:
	return str(alias_to_event.get(event_id, event_id))


func manages_event(event_id: String) -> bool:
	return event_data.has(canonical_event_id(event_id))


func is_event_resolved(event_id: String, resolved_events: Array) -> bool:
	var canonical_id := canonical_event_id(event_id)
	if resolved_events.has(canonical_id) or decisions.has(canonical_id):
		return true
	var definition: Dictionary = event_data.get(canonical_id, {})
	for alias_value in definition.get("aliases", []):
		if resolved_events.has(str(alias_value)):
			return true
	return false


func defer_external_event(event_id: String) -> bool:
	var canonical_id := canonical_event_id(event_id)
	if not event_data.has(canonical_id):
		return false
	if not _conditions_met(event_data[canonical_id]) \
			or not course_manager.has_available_event_option(canonical_id) \
			or day_count < int(event_cooldowns.get(canonical_id, 0)):
		requested_events[canonical_id] = true
		return true
	return false


func _check_daily_events() -> void:
	if pending_event_id != "" or not _is_event_queue_idle():
		return
	if day_count - last_event_day < global_cooldown_days:
		return
	var candidates: Array[String] = []
	for raw_event_id in event_data:
		var event_id := str(raw_event_id)
		var definition: Dictionary = event_data[event_id]
		if not bool(definition.get("daily", false)) \
				and not requested_events.has(event_id):
			continue
		if is_event_resolved(event_id, course_manager.resolved_events) \
				or _is_event_queued(event_id):
			continue
		if day_count < int(event_cooldowns.get(event_id, 0)) \
				or not _conditions_met(definition) \
				or not course_manager.has_available_event_option(event_id):
			continue
		var chance := clampf(float(definition.get("chance_per_day", 1.0)), 0.0, 1.0)
		if game.rng.randf() <= chance:
			candidates.append(event_id)
	if candidates.is_empty():
		return
	var selected_id := candidates[game.rng.randi_range(0, candidates.size() - 1)]
	requested_events.erase(selected_id)
	pending_event_id = selected_id
	course_manager.queue_event(selected_id)


func _conditions_met(definition: Dictionary) -> bool:
	var conditions: Dictionary = definition.get("conditions", {})
	var year := int(course_manager.current_year)
	if year < int(conditions.get("min_year", 0)) \
			or year > int(conditions.get("max_year", 9999)):
		return false
	if game.wave < int(conditions.get("min_wave", 0)):
		return false
	var phase := str(game.current_phase)
	if conditions.has("phase") and phase != str(conditions["phase"]):
		return false
	if conditions.has("not_phase") and phase == str(conditions["not_phase"]):
		return false
	if conditions.has("food_below") \
			and float(game.resources.get("food", 0.0)) \
					>= float(conditions["food_below"]):
		return false
	if conditions.has("food_above") \
			and float(game.resources.get("food", 0.0)) \
					<= float(conditions["food_above"]):
		return false
	if conditions.has("min_population") \
			and int(game.resources.get("population", 0)) \
					< int(conditions["min_population"]):
		return false
	var required_course := str(conditions.get("requires_course", ""))
	if not required_course.is_empty() \
			and not course_manager.completed_focus.has(required_course):
		return false
	var any_courses: Array = conditions.get("requires_any_course", [])
	if not any_courses.is_empty():
		var found_course := false
		for course_id in any_courses:
			if course_manager.completed_focus.has(str(course_id)):
				found_course = true
				break
		if not found_course:
			return false
	var required_flag := str(conditions.get("requires_flag", ""))
	if not required_flag.is_empty() \
			and not bool(course_manager.flags.get(required_flag, false)):
		return false
	var forbidden_flag := str(conditions.get("forbidden_flag", ""))
	if not forbidden_flag.is_empty() \
			and bool(course_manager.flags.get(forbidden_flag, false)):
		return false
	if conditions.has("fortification_level") \
			and int(game.world_map.fortification_level) \
					!= int(conditions["fortification_level"]):
		return false
	return true


func _is_event_queue_idle() -> bool:
	return not course_manager.events_held \
			and str(course_manager.active_event_id).is_empty() \
			and course_manager.event_queue.is_empty() \
			and not course_manager.is_event_open() \
			and (game.council == null or not game.council.visible)


func _is_event_queued(event_id: String) -> bool:
	if course_manager.active_event_id == event_id \
			or course_manager.event_queue.has(event_id):
		return true
	var definition: Dictionary = event_data.get(event_id, {})
	for alias_value in definition.get("aliases", []):
		if course_manager.active_event_id == str(alias_value) \
				or course_manager.event_queue.has(str(alias_value)):
			return true
	return false


func _on_event_resolved(event_id: String, option_id: String) -> void:
	var canonical_id := canonical_event_id(event_id)
	if not event_data.has(canonical_id):
		return
	decisions[canonical_id] = option_id
	event_cooldowns[canonical_id] = day_count + int(
			event_data[canonical_id].get("cooldown_days", 60))
	last_event_day = day_count
	requested_events.erase(canonical_id)
	if pending_event_id == canonical_id:
		pending_event_id = ""


func get_save_data() -> Dictionary:
	return {
		"day_accumulator": day_accumulator,
		"day_count": day_count,
		"last_event_day": last_event_day,
		"event_cooldowns": event_cooldowns.duplicate(true),
		"decisions": decisions.duplicate(true),
		"requested_events": requested_events.duplicate(true),
		"pending_event_id": pending_event_id,
	}


func load_save_data(data: Dictionary) -> void:
	enabled = game != null and course_manager != null \
			and bool(game.campaign_mode) and bool(course_manager.enabled)
	if not enabled:
		return
	day_accumulator = maxf(0.0, float(data.get("day_accumulator", 0.0)))
	day_count = maxi(0, int(data.get("day_count", 0)))
	last_event_day = int(data.get("last_event_day", -100000))
	event_cooldowns = data.get("event_cooldowns", {}).duplicate(true)
	decisions = data.get("decisions", {}).duplicate(true)
	requested_events = data.get("requested_events", {}).duplicate(true)
	pending_event_id = canonical_event_id(str(data.get("pending_event_id", "")))
