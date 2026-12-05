class_name PoliticalCourseManager
extends Node
## Campaign rules, political focus progression, historical events and save state.

signal event_resolved(event_id: String, option_id: String)

const PixelThemeScript = preload("res://scripts/pixel_art_theme.gd")
const CampaignAtlasScript = preload("res://scripts/campaign_atlas.gd")
const EventOptionScene = preload("res://scenes/ui/political_event_option.tscn")
const GameConfigScript = preload("res://scripts/game_config.gd")
const MULTIPLICATIVE_MODIFIERS := [
	"melee_damage_mult", "ranged_damage_mult", "damage_mult", "attack_speed_mult",
	"wave_gold_mult", "hunger_mult", "morale_mult",
	"enemy_cavalry_speed_mult", "wagon_food_mult", "wagon_interval_mult",
	"hire_cost_mult", "cavalry_cost_mult", "march_time_mult",
	"crossbow_cost_mult", "western_general_weight", "enemy_budget_mult",
	"stability_mult", "garrison_cost_mult", "siege_defense_mult",
	"warehouse_capacity_mult", "tax_income_mult", "civil_construction_speed_mult",
	"fortification_upgrade_cost_mult", "trade_income_mult", "byzantine_relations_mult",
	"loyalty_mult", "population_growth_mult", "militia_recruit_mult",
	"upgrade_speed_mult", "research_speed_mult", "revolt_risk_mult",
	"nomad_defense_mult", "army_upkeep_mult", "wall_hp_mult", "tower_hp_mult",
	"tower_vision_mult", "scout_vision_mult", "militia_hp_mult",
	"spearman_hp_mult", "spearman_damage_mult", "swordsman_damage_mult",
	"heavy_cavalry_damage_mult", "siege_damage_mult", "supply_cart_speed_mult",
	"wall_archer_damage_mult", "wall_archer_range_mult", "caravan_income_mult",
	"bulgar_conflict_mult", "khazar_control_mult", "pecheneg_damage_mult",
	"bridge_move_speed_mult", "road_move_speed_mult", "global_resource_mult",
	"ration_movement_speed", "ration_damage", "revolt_risk_mult",
	"trade_attack_mult", "trade_armor_mult",
	"worker_population_mult", "construction_speed_mult"
]
const FAITH_FOCUS := {
	"pagan": ["VP1", "VP2"],
	"christian": ["VO1", "VO2", "VO3"],
	"islam": ["VI1"],
	"judaism": ["VJ1"],
	"latin": ["VL1"]
}

const POLITICAL_DAY_SECONDS_FALLBACK := 45.0
const POLITICAL_POINTS_PER_DAY_FALLBACK := 0.1
const POLITICAL_COURSE_COST_FALLBACK := 1.0

var game
var enabled := false
var course_data: Dictionary = {}
var branches: Array = []
var focus: Dictionary = {}
var events: Dictionary = {}
var will := 0
var political_points := 0.0
var political_points_per_day := 0.1
var political_course_cost := 1.0
var political_day_seconds := 45.0
var political_day_accumulator := 0.0
var axes := {"d": 50, "z": 50, "c": 20}
var active_course_id := ""
var waves_remaining := 0
var completed_focus: Array = []
var excluded_focus: Array = []
var event_unlocked_focus: Array[String] = []
var flags: Dictionary = {}
var bonus_modifiers: Dictionary = {}
var temporary_modifiers: Dictionary = {}
var temporary_modifier_expiries: Dictionary = {}
var temporary_modifier_days: float = 0.0
var drought_check_timer: float = 30.0
var drought_triggered: bool = false
var bridge_repair_days: float = 0.0
var flood_triggered: bool = false
var trade_check_timer: float = 45.0
var trade_guests_triggered: bool = false
var plague_check_timer: float = 40.0
var plague_triggered: bool = false
var prolonged_siege_days: float = 0.0
var temporary_population_restore: int = 0
var population_loss_days: float = 0.0
var plague_duration_days: float = 0.0
var poludye_check_timer: float = 675.0
var poludye_triggered: bool = false
var delayed_invasion_seconds: float = 0.0
var pending_invasion: Dictionary = {}
var event_queue: Array = []
var resolved_events: Array = []
var chronicle: Array = []
var current_year := 980
var events_held := false

var event_layer: CanvasLayer
var event_icon: TextureRect
var event_illustration: TextureRect
var event_title: Label
var event_year: Label
var event_text: Label
var event_options: VBoxContainer
var active_event_id := ""
var previous_pause_state := false
var previous_game_pause_state := false


func _process(delta: float) -> void:
	if not enabled or game == null:
		return
	if get_tree().paused or bool(game.get("paused")) or bool(game.get("paused_by_menu")):
		return
	if not pending_invasion.is_empty():
		delayed_invasion_seconds = maxf(0.0, delayed_invasion_seconds - delta)
		if delayed_invasion_seconds <= 0.0 and game.current_phase == &"build":
			game.start_siege()
	drought_check_timer -= delta
	if drought_check_timer <= 0.0:
		drought_check_timer = 30.0
		if not drought_triggered and game.resources.has("food"):
			var low_food := float(game.resources["food"]) < 300.0
			var game_day := int(game.elapsed_time / political_day_seconds)
			var is_summer := game_day % 4 == 2
			if (is_summer and low_food) or randf() < 0.01:
				drought_triggered = true
				queue_event("drought")
		if not flood_triggered:
			var game_day := int(game.elapsed_time / political_day_seconds)
			var is_spring := game_day % 4 == 1
			var has_deep_river_bridge := false
			if game.world_map != null:
				for y in game.world_map.rows:
					for x in game.world_map.columns:
						if game.world_map.get_tile(x, y) == WorldMap.Tile.BRIDGE \
								and game.world_map.river_depths.size() > 0:
							has_deep_river_bridge = true
							break
					if has_deep_river_bridge:
						break
			if (is_spring or has_deep_river_bridge) and randf() < 0.01:
				flood_triggered = true
				queue_event("spring_flood")
	trade_check_timer -= delta
	if trade_check_timer <= 0.0:
		trade_check_timer = 45.0
		if not trade_guests_triggered:
			var peaceful: bool = game.current_phase != &"siege"
			var course_completed := completed_focus.has("P31")
			if (peaceful or course_completed) and randf() < 0.08:
				trade_guests_triggered = true
				queue_event("trade_guests")
	plague_check_timer -= delta
	if plague_check_timer <= 0.0:
		plague_check_timer = 40.0
		if game.current_phase == &"siege":
			prolonged_siege_days += float(delta) / political_day_seconds
		else:
			prolonged_siege_days = 0.0
		var high_density := false
		if game.world_map != null:
			high_density = game.world_map.buildings.size() >= 80
		if game.resources.has("population"):
			high_density = high_density or int(game.resources["population"]) >= 45
		if not plague_triggered and (
				high_density or prolonged_siege_days >= 3.0) and randf() < 0.02:
			plague_triggered = true
			queue_event("plague")
	poludye_check_timer -= delta
	if poludye_check_timer <= 0.0:
		poludye_check_timer = randf_range(675.0, 900.0)
		if not poludye_triggered and game.current_phase != &"siege" \
				and randf() < 0.55:
			poludye_triggered = true
			queue_event("poludye_recruits")
	political_day_accumulator += delta
	if political_day_accumulator < political_day_seconds:
		return
	var elapsed_days := floori(political_day_accumulator / political_day_seconds)
	political_day_accumulator -= float(elapsed_days) * political_day_seconds
	if temporary_modifier_days > 0.0:
		temporary_modifier_days = maxf(0.0,
				temporary_modifier_days - float(elapsed_days))
	for modifier_id in temporary_modifier_expiries.keys():
		var remaining_days := float(temporary_modifier_expiries[modifier_id]) \
				- float(elapsed_days)
		if remaining_days <= 0.0:
			temporary_modifier_expiries.erase(modifier_id)
			temporary_modifiers.erase(modifier_id)
		else:
			temporary_modifier_expiries[modifier_id] = remaining_days
	if temporary_modifier_days <= 0.0 \
			and temporary_modifier_expiries.is_empty():
		temporary_modifiers.clear()
	if population_loss_days > 0.0:
		population_loss_days = maxf(0.0,
				population_loss_days - float(elapsed_days))
		if population_loss_days <= 0.0 and temporary_population_restore > 0:
			if game.resources.has("population"):
				game.resources["population"] = int(game.resources["population"]) \
						+ temporary_population_restore
			temporary_population_restore = 0
	if plague_duration_days > 0.0:
		plague_duration_days = maxf(0.0,
				plague_duration_days - float(elapsed_days))
	if bridge_repair_days > 0.0:
		bridge_repair_days = maxf(0.0,
				bridge_repair_days - float(elapsed_days))
		if bridge_repair_days <= 0.0 and game.world_map != null:
			game.world_map.set_temporary_bridges_closed(false)
	var opk_per_day := political_points_per_day
	if enabled:
		opk_per_day += float(get_modifier("opk_per_day_add"))
	political_points = minf(99.9,
			political_points + opk_per_day * float(elapsed_days))
	if game.has_method("update_ui"):
		game.update_ui()


func setup(game_node) -> void:
	game = game_node
	process_mode = Node.PROCESS_MODE_ALWAYS
	enabled = bool(game.campaign_mode)
	political_points_per_day = GameConfigScript.runtime_float(
			"political/points_per_day", POLITICAL_POINTS_PER_DAY_FALLBACK)
	political_course_cost = GameConfigScript.runtime_float(
			"political/course_cost", POLITICAL_COURSE_COST_FALLBACK)
	political_day_seconds = GameConfigScript.runtime_float(
			"political/day_seconds", POLITICAL_DAY_SECONDS_FALLBACK)
	if not _load_course_data():
		enabled = false
		game.campaign_mode = false
		return
	_build_event_popup()


func _load_course_data() -> bool:
	if not FileAccess.file_exists(GameConfigScript.POLITICAL_COURSE_PATH):
		push_error("Political course data is missing: %s" % GameConfigScript.POLITICAL_COURSE_PATH)
		return false
	course_data = GameConfigScript.political_course()
	if course_data.is_empty():
		push_error("Political course data must contain a JSON object")
		return false
	branches = course_data.get("branches", [])
	focus = course_data.get("focus", {})
	events = course_data.get("events", {})
	var vladimir_courses := GameConfigScript.vladimir_courses()
	if not vladimir_courses.is_empty():
		for branch in vladimir_courses.get("branches", []):
			if not branches.has(branch):
				branches.append(branch)
		for node_id in vladimir_courses.get("focus", {}):
			focus[str(node_id)] = vladimir_courses["focus"][node_id]
		for event_id in vladimir_courses.get("events", {}):
			events[str(event_id)] = vladimir_courses["events"][event_id]
	if focus.is_empty() or events.is_empty():
		push_error("Political course data is missing focus nodes or events")
		return false
	return true


func begin_campaign() -> void:
	if not enabled:
		return
	active_event_id = ""
	events_held = false
	if event_layer != null:
		event_layer.visible = false
	will = 3
	political_points = 0.0
	political_day_accumulator = 0.0
	axes = {"d": 50, "z": 50, "c": 20}
	active_course_id = ""
	waves_remaining = 0
	completed_focus = ["root"]
	excluded_focus.clear()
	event_unlocked_focus.clear()
	flags.clear()
	bonus_modifiers.clear()
	temporary_modifiers.clear()
	temporary_modifier_expiries.clear()
	temporary_modifier_days = 0.0
	drought_check_timer = 30.0
	drought_triggered = false
	bridge_repair_days = 0.0
	flood_triggered = false
	trade_check_timer = 45.0
	trade_guests_triggered = false
	plague_check_timer = 40.0
	plague_triggered = false
	prolonged_siege_days = 0.0
	temporary_population_restore = 0
	population_loss_days = 0.0
	plague_duration_days = 0.0
	poludye_check_timer = 675.0
	poludye_triggered = false
	delayed_invasion_seconds = 0.0
	pending_invasion.clear()
	event_queue.clear()
	resolved_events.clear()
	chronicle.clear()
	current_year = 980
	_apply_effects(focus["root"].get("effects", []))
	_add_chronicle("980 — Владимир принимает киевский стол.")
	queue_event("ransom")
	game.apply_supply_buffs()
	game.update_ui()


func get_save_data() -> Dictionary:
	return {
		"enabled": enabled,
		"will": will,
		"political_points": political_points,
		"political_day_accumulator": political_day_accumulator,
		"axes": axes.duplicate(true),
		"active_course_id": active_course_id,
		"waves_remaining": waves_remaining,
		"completed_focus": completed_focus.duplicate(true),
		"excluded_focus": excluded_focus.duplicate(true),
		"event_unlocked_focus": event_unlocked_focus.duplicate(true),
		"flags": flags.duplicate(true),
		"bonus_modifiers": bonus_modifiers.duplicate(true),
		"temporary_modifiers": temporary_modifiers.duplicate(true),
		"temporary_modifier_expiries": temporary_modifier_expiries.duplicate(true),
		"temporary_modifier_days": temporary_modifier_days,
		"drought_triggered": drought_triggered,
		"bridge_repair_days": bridge_repair_days,
		"flood_triggered": flood_triggered,
		"trade_guests_triggered": trade_guests_triggered,
		"plague_triggered": plague_triggered,
		"prolonged_siege_days": prolonged_siege_days,
		"temporary_population_restore": temporary_population_restore,
		"population_loss_days": population_loss_days,
		"plague_duration_days": plague_duration_days,
		"poludye_triggered": poludye_triggered,
		"delayed_invasion_seconds": delayed_invasion_seconds,
		"pending_invasion": pending_invasion.duplicate(true),
		"event_queue": event_queue.duplicate(true),
		"resolved_events": resolved_events.duplicate(true),
		"chronicle": chronicle.duplicate(true),
		"current_year": current_year
	}


func load_save_data(data: Dictionary) -> void:
	enabled = bool(data.get("enabled", game.campaign_mode))
	if not enabled:
		return
	will = int(data.get("will", 3))
	political_points = float(data.get("political_points", 0.0))
	political_day_accumulator = float(data.get("political_day_accumulator", 0.0))
	axes = data.get("axes", {"d": 50, "z": 50, "c": 20}).duplicate(true)
	active_course_id = str(data.get("active_course_id", ""))
	waves_remaining = int(data.get("waves_remaining", 0))
	completed_focus = data.get("completed_focus", ["root"]).duplicate(true)
	excluded_focus = data.get("excluded_focus", []).duplicate(true)
	event_unlocked_focus.clear()
	for focus_id in data.get("event_unlocked_focus", []):
		event_unlocked_focus.append(str(focus_id))
	flags = data.get("flags", {}).duplicate(true)
	bonus_modifiers = data.get("bonus_modifiers", {}).duplicate(true)
	temporary_modifiers = data.get("temporary_modifiers", {}).duplicate(true)
	temporary_modifier_days = float(data.get("temporary_modifier_days", 0.0))
	temporary_modifier_expiries = data.get(
			"temporary_modifier_expiries", {}).duplicate(true)
	if temporary_modifier_expiries.is_empty() and temporary_modifier_days > 0.0:
		for modifier_id in temporary_modifiers:
			temporary_modifier_expiries[modifier_id] = temporary_modifier_days
	drought_triggered = bool(data.get("drought_triggered", false))
	bridge_repair_days = float(data.get("bridge_repair_days", 0.0))
	flood_triggered = bool(data.get("flood_triggered", false))
	trade_guests_triggered = bool(data.get("trade_guests_triggered", false))
	plague_triggered = bool(data.get("plague_triggered", false))
	prolonged_siege_days = float(data.get("prolonged_siege_days", 0.0))
	temporary_population_restore = int(data.get("temporary_population_restore", 0))
	population_loss_days = float(data.get("population_loss_days", 0.0))
	plague_duration_days = float(data.get("plague_duration_days", 0.0))
	poludye_triggered = bool(data.get("poludye_triggered", false))
	delayed_invasion_seconds = float(data.get("delayed_invasion_seconds", 0.0))
	pending_invasion = data.get("pending_invasion", {}).duplicate(true)
	if bridge_repair_days > 0.0 and game.world_map != null:
		game.world_map.set_temporary_bridges_closed(true)
	var historical_manager = game.get("historical_event_manager")
	event_queue = []
	resolved_events = []
	for raw_event_id in data.get("event_queue", []):
		var event_id := str(raw_event_id)
		if historical_manager != null:
			event_id = historical_manager.canonical_event_id(event_id)
		if not event_queue.has(event_id):
			event_queue.append(event_id)
	for raw_event_id in data.get("resolved_events", []):
		var event_id := str(raw_event_id)
		if historical_manager != null:
			event_id = historical_manager.canonical_event_id(event_id)
		if not resolved_events.has(event_id):
			resolved_events.append(event_id)
	chronicle = data.get("chronicle", []).duplicate(true)
	current_year = int(data.get("current_year", year_for_wave(game.wave + 1)))
	events_held = false
	game.campaign_mode = true
	game.apply_supply_buffs()
	game.update_ui()
	call_deferred("_show_next_event")


func get_course_nodes() -> Dictionary:
	return focus


func get_branches() -> Array:
	return branches


func get_branch_nodes(branch_id: String) -> Array:
	var result: Array = []
	for node_id in focus:
		var node_data: Dictionary = focus[node_id]
		if str(node_data.get("branch", "")) == branch_id:
			var entry := node_data.duplicate(true)
			entry["id"] = str(node_id)
			result.append(entry)
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("year", 0)) < int(b.get("year", 0)))
	return result


func has_completed(node_id: String) -> bool:
	return completed_focus.has(node_id)


func is_unit_unlocked(unit_id: String) -> bool:
	if unit_id in ["shield", "archer", "pikeman", "light_sword", "crossbow",
			"light_cavalry", "heavy_cavalry"]:
		return true
	return enabled and bool(flags.get("unit_" + unit_id, false))


func get_available_year() -> int:
	if game != null and game.current_phase == &"build":
		return year_for_wave(game.wave + 1)
	return current_year


func get_node_state(node_id: String) -> String:
	if completed_focus.has(node_id):
		return "completed"
	if excluded_focus.has(node_id):
		return "excluded"
	if active_course_id == node_id:
		return "active"
	var event_unlocked := event_unlocked_focus.has(node_id)
	if bool(flags.get("final_year", false)):
		return "locked"
	if not focus.has(node_id):
		return "locked"
	if not event_unlocked \
			and int(focus[node_id].get("year", 0)) > get_available_year():
		return "locked"
	if not event_unlocked and not _requirements_met(node_id):
		return "locked"
	if not active_course_id.is_empty() or will < int(focus[node_id].get("cost", 0)):
		return "locked"
	if game.current_phase != &"build":
		return "locked"
	return "available"


func get_opk_node_state(node_id: String) -> String:
	if completed_focus.has(node_id):
		return "completed"
	if excluded_focus.has(node_id):
		return "excluded"
	if active_course_id == node_id:
		return "active"
	if not focus.has(node_id):
		return "locked"
	var event_unlocked := event_unlocked_focus.has(node_id)
	if not event_unlocked \
			and int(focus[node_id].get("year", 0)) > get_available_year():
		return "locked"
	if not active_course_id.is_empty():
		return "locked"
	if game.current_phase != &"build":
		return "locked"
	if not event_unlocked and not _requirements_met(node_id):
		return "locked"
	if political_points + 0.0001 < political_course_cost:
		return "locked"
	return "available"


func get_lock_reason(node_id: String) -> String:
	if excluded_focus.has(node_id):
		return "Закрыт выбранным политическим курсом"
	if active_course_id == node_id:
		return "Идёт: осталось волн — %d" % waves_remaining
	if bool(flags.get("final_year", false)):
		return "В Берестове новые политические курсы уже не начинаются"
	if not focus.has(node_id):
		return "Неизвестный политический курс"
	var required_year := int(focus[node_id].get("year", 0))
	if required_year > get_available_year():
		return "Станет доступен в %d году" % required_year
	if not active_course_id.is_empty():
		return "Сначала завершите текущий курс"
	if game.current_phase != &"build":
		return "Курс можно начать только во время подготовки"
	if will < int(focus[node_id].get("cost", 0)):
		return "Нужно Воли: %d" % int(focus[node_id].get("cost", 0))
	for prerequisite in focus[node_id].get("requires", []):
		if not completed_focus.has(prerequisite):
			return "Требуется: %s" % str(focus[prerequisite].get("name", prerequisite))
	var any_requirements: Array = focus[node_id].get("requires_any", [])
	if not any_requirements.is_empty():
		var has_one := false
		for prerequisite in any_requirements:
			if completed_focus.has(prerequisite):
				has_one = true
				break
		if not has_one:
			var prerequisite_names := PackedStringArray()
			for prerequisite in any_requirements:
				var prerequisite_data: Dictionary = focus.get(str(prerequisite), {})
				prerequisite_names.append(str(prerequisite_data.get("name", prerequisite)))
			return "Требуется один из: %s" % ", ".join(prerequisite_names)
	var flag_requirement := str(focus[node_id].get("requires_flag", ""))
	if not flag_requirement.is_empty() and not bool(flags.get(flag_requirement, false)):
		return "Сначала выберите соответствующую веру"
	for excluded_id in focus[node_id].get("excludes", []):
		if completed_focus.has(excluded_id) or active_course_id == excluded_id:
			var excluded_name := str(focus.get(excluded_id, {}).get("name", excluded_id))
			return "Несовместимо с курсом «%s»" % excluded_name
	return ""


func _requirements_met(node_id: String) -> bool:
	if not focus.has(node_id):
		return false
	var node_data: Dictionary = focus[node_id]
	var minimum_completed_branches := int(
			node_data.get("minimum_completed_branches", 0))
	if minimum_completed_branches > 0:
		var completed_branches: Dictionary = {}
		for completed_id in completed_focus:
			var completed_data: Dictionary = focus.get(str(completed_id), {})
			var completed_branch := str(completed_data.get("branch", ""))
			if not completed_branch.is_empty():
				completed_branches[completed_branch] = true
		if completed_branches.size() < minimum_completed_branches:
			return false
	for prerequisite in node_data.get("requires", []):
		if not completed_focus.has(prerequisite):
			return false
	var any_requirements: Array = node_data.get("requires_any", [])
	if not any_requirements.is_empty():
		var has_one := false
		for prerequisite in any_requirements:
			if completed_focus.has(prerequisite):
				has_one = true
				break
		if not has_one:
			return false
	for excluded_id in node_data.get("excludes", []):
		if completed_focus.has(excluded_id) or active_course_id == excluded_id:
			return false
	for prerequisite in node_data.get("requires_flag", "").split(","):
		var flag_id: String = str(prerequisite).strip_edges()
		if not flag_id.is_empty() and not bool(flags.get(flag_id, false)):
			return false
	return true


func start_course(node_id: String) -> bool:
	if not enabled or not focus.has(node_id) or get_node_state(node_id) != "available":
		return false
	var node_data: Dictionary = focus[node_id]
	var cost := int(node_data.get("cost", 0))
	if will < cost:
		return false
	will -= cost
	active_course_id = node_id
	waves_remaining = maxi(1, int(node_data.get("waves", 1)))
	_add_chronicle("%d — начат курс «%s»." % [
		get_available_year(), str(node_data.get("name", node_id))])
	game.hud.add_warning("Начат политический курс: %s" % str(node_data.get("name", node_id)))
	game.update_ui()
	return true


func start_course_with_opk(node_id: String) -> bool:
	if not enabled or not focus.has(node_id):
		return false
	if get_opk_node_state(node_id) != "available":
		return false
	if political_points + 0.0001 < political_course_cost:
		return false
	political_points = maxf(0.0, political_points - political_course_cost)
	active_course_id = node_id
	waves_remaining = maxi(1, int(focus[node_id].get("waves", 1)))
	_add_chronicle("%d — начат курс «%s» за ОПК." % [
		get_available_year(), str(focus[node_id].get("name", node_id))])
	game.hud.add_warning("Начат политический курс: %s (−1 ОПК)" %
			str(focus[node_id].get("name", node_id)))
	game.update_ui()
	return true


func get_opk_text() -> String:
	return "%.1f ОПК" % political_points


func has_affordable_course() -> bool:
	if not enabled or not active_course_id.is_empty() or game.current_phase != &"build":
		return false
	for node_id in focus:
		if get_node_state(str(node_id)) == "available":
			return true
	return false


func on_wave_started(wave_number: int) -> void:
	if not enabled:
		return
	current_year = year_for_wave(wave_number)
	if current_year >= 1015:
		flags["final_year"] = true
	game.update_ui()


func on_wave_cleared(wave_number: int) -> void:
	if not enabled:
		return
	events_held = true
	current_year = year_for_wave(wave_number)
	if current_year < 1015:
		add_will(2 + int(get_modifier("will_per_wave")))
	if active_course_id != "":
		waves_remaining -= 1
		if waves_remaining <= 0:
			_complete_course(active_course_id)
	if wave_number < game.victory_wave_target:
		var next_year := year_for_wave(wave_number + 1)
		if next_year >= 1015:
			current_year = next_year
			flags["final_year"] = true
		_queue_events_for_year(next_year)
		if wave_number >= 2 and not bool(flags.get("steppe_raid_triggered", false)):
			flags["steppe_raid_triggered"] = true
			queue_event("steppe_raid")
	if bool(flags.get("steppe_refugees_reward_pending", false)):
		flags["steppe_refugees_reward_pending"] = false
		_apply_effects([{"type":"modifier","id":"global_resource_mult","value":1.15}])
	game.apply_supply_buffs()
	game.update_ui()


func release_queued_events() -> void:
	events_held = false
	call_deferred("_show_next_event")


func year_for_wave(wave_number: int) -> int:
	var target := int(game.victory_wave_target)
	var count := 10 if target >= 999 else target
	var key := str(count)
	var year_list: Array = course_data.get("wave_years", {}).get(key, [])
	if year_list.is_empty():
		year_list = course_data.get("wave_years", {}).get("10", [])
	if wave_number <= year_list.size():
		return int(year_list[maxi(0, wave_number - 1)])
	return 1015 + wave_number - year_list.size()


func _queue_events_for_year(year: int) -> void:
	if year == 986 and completed_focus.has("V2"):
		queue_event("envoys")
	if year == 988 and (completed_focus.has("A3") or active_course_id == "A3"):
		queue_event("korsun")
	if year >= 989 and str(flags.get("faith", "")) == "christian" \
			and completed_focus.has("VO1"):
		if not resolved_events.has("ev_return_priests"):
			queue_event("ev_return_priests")
		elif bool(flags.get("greek_clergy", false)) \
				and not resolved_events.has("ev_baptism"):
			queue_event("ev_baptism")
		elif bool(flags.get("mass_baptism", false)) \
				and not resolved_events.has("ev_perun_dnieper"):
			queue_event("ev_perun_dnieper")
	if year == 997:
		queue_event("jelly")
	if year >= 1015:
		queue_event("yaroslav")
		queue_event("berestovo")


func _complete_course(node_id: String) -> void:
	var node_data: Dictionary = focus[node_id]
	completed_focus.append(node_id)
	active_course_id = ""
	waves_remaining = 0
	for axis_id in node_data.get("axes", {}):
		axes[axis_id] = clampi(int(axes.get(axis_id, 0)) \
				+ int(node_data["axes"][axis_id]), 0, 100)
	_apply_effects(node_data.get("effects", []))
	_add_chronicle("%d — завершён курс «%s»." % [
		current_year, str(node_data.get("name", node_id))])
	game.hud.add_warning("Завершён политический курс: %s" % str(node_data.get("name", node_id)))
	var event_id := str(node_data.get("event", ""))
	if not event_id.is_empty():
		queue_event(event_id)
	game.apply_supply_buffs()


func get_modifiers() -> Dictionary:
	var result := {
		"melee_damage_mult": 1.0,
		"ranged_damage_mult": 1.0,
		"damage_mult": 1.0,
		"attack_speed_mult": 1.0,
		"wave_gold_mult": 1.0,
		"morale_mult": 1.0,
		"wave_gold_add": 0.0,
		"wave_food_add": 0.0,
		"hunger_mult": 1.0,
		"block_add": 0.0,
		"between_wave_healing": 0.0,
		"will_per_wave": 0,
		"enemy_cavalry_speed_mult": 1.0,
		"wagon_food_mult": 1.0,
		"wagon_interval_mult": 1.0,
		"hire_cost_mult": 1.0,
		"cavalry_cost_mult": 1.0,
		"march_time_mult": 1.0,
		"crossbow_cost_mult": 1.0,
		"western_general_weight": 1.0,
		"enemy_budget_mult": 1.0,
		"build_time_add": 0.0,
		"militia_after_wave": 0.0,
		"enemy_general_count_add": 0.0,
		"stability_mult": 1.0,
		"garrison_cost_mult": 1.0,
		"siege_defense_mult": 1.0,
		"warehouse_capacity_mult": 1.0,
		"tax_income_mult": 1.0,
		"civil_construction_speed_mult": 1.0,
		"fortification_upgrade_cost_mult": 1.0,
		"trade_income_mult": 1.0,
		"opk_per_day_add": 0.0,
		"byzantine_relations_mult": 1.0,
		"loyalty_mult": 1.0,
		"population_growth_mult": 1.0,
		"militia_recruit_mult": 1.0,
		"upgrade_speed_mult": 1.0,
		"research_speed_mult": 1.0,
		"revolt_risk_mult": 1.0,
		"nomad_defense_mult": 1.0,
		"army_upkeep_mult": 1.0,
		"wall_hp_mult": 1.0,
		"tower_hp_mult": 1.0,
		"tower_vision_mult": 1.0,
		"scout_vision_mult": 1.0,
		"militia_hp_mult": 1.0,
		"spearman_hp_mult": 1.0,
		"spearman_damage_mult": 1.0,
		"swordsman_damage_mult": 1.0,
		"heavy_cavalry_damage_mult": 1.0,
		"siege_damage_mult": 1.0,
		"supply_cart_speed_mult": 1.0,
		"wall_archer_damage_mult": 1.0,
		"wall_archer_range_mult": 1.0,
		"caravan_income_mult": 1.0,
		"bulgar_conflict_mult": 1.0,
		"khazar_control_mult": 1.0,
		"pecheneg_damage_mult": 1.0,
		"bridge_move_speed_mult": 1.0,
		"road_move_speed_mult": 1.0,
		"global_resource_mult": 1.0,
		"ration_movement_speed": 1.0,
		"ration_damage": 1.0,
		"trade_attack_mult": 1.0,
		"trade_armor_mult": 1.0,
		"worker_population_mult": 1.0,
		"construction_speed_mult": 1.0
	}
	var removed_courses: Array = flags.get("removed_modifier_courses", [])
	for node_id in completed_focus:
		if removed_courses.has(node_id):
			continue
		var node_data: Dictionary = focus.get(node_id, {})
		for modifier_id in node_data.get("modifiers", {}):
			_add_modifier(result, str(modifier_id),
					float(node_data["modifiers"][modifier_id]))
	for modifier_id in bonus_modifiers:
		_add_modifier(result, str(modifier_id), float(bonus_modifiers[modifier_id]))
	for modifier_id in temporary_modifiers:
		_add_modifier(result, str(modifier_id), float(temporary_modifiers[modifier_id]))
	return result


func get_modifier(modifier_id: String) -> float:
	return float(get_modifiers().get(modifier_id, 0.0))


func get_chronicle() -> Array:
	return chronicle.duplicate(true)


func queue_event(event_id: String) -> void:
	var historical_manager = game.get("historical_event_manager") \
			if game != null else null
	if historical_manager != null \
			and historical_manager.manages_event(event_id):
		event_id = historical_manager.canonical_event_id(event_id)
		if historical_manager.defer_external_event(event_id):
			return
	if not enabled or not events.has(event_id):
		if enabled:
			push_error("Unknown political event: %s" % event_id)
		return
	if resolved_events.has(event_id) or event_queue.has(event_id) \
			or active_event_id == event_id:
		return
	if historical_manager != null \
			and historical_manager.is_event_resolved(event_id, resolved_events):
		return
	event_queue.append(event_id)
	if not events_held:
		call_deferred("_show_next_event")


func has_available_event_option(event_id: String) -> bool:
	if not events.has(event_id):
		return false
	var event_data: Dictionary = events[event_id]
	for option: Dictionary in event_data.get("options", []):
		if _event_option_has_courses(option) \
				and _event_option_has_resources(option):
			return true
	return false


func _build_event_popup() -> void:
	event_layer = game.get_node("UI/PoliticalEventPopup") as CanvasLayer
	event_layer.layer = 50
	event_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	event_layer.visible = false
	var panel := event_layer.get_node("EventRoot/Center/Panel") as PanelContainer
	panel.theme = PixelThemeScript.create_theme()
	event_icon = event_layer.get_node(
			"EventRoot/Center/Panel/Margin/Layout/Heading/EventIcon") as TextureRect
	event_illustration = event_layer.get_node(
			"EventRoot/Center/Panel/Margin/Layout/EventIllustration") as TextureRect
	event_title = event_layer.get_node(
			"EventRoot/Center/Panel/Margin/Layout/Heading/EventTitle") as Label
	event_year = event_layer.get_node(
			"EventRoot/Center/Panel/Margin/Layout/EventYear") as Label
	event_text = event_layer.get_node(
			"EventRoot/Center/Panel/Margin/Layout/EventText") as Label
	event_options = event_layer.get_node(
			"EventRoot/Center/Panel/Margin/Layout/EventOptions") as VBoxContainer


func _show_next_event() -> void:
	if not enabled or event_layer == null or event_layer.visible or events_held \
			or event_queue.is_empty():
		return
	if game.council != null and game.council.visible:
		return
	active_event_id = str(event_queue.pop_front())
	if not events.has(active_event_id):
		push_error("Political event is not defined: %s" % active_event_id)
		active_event_id = ""
		call_deferred("_show_next_event")
		return
	var event_data: Dictionary = events[active_event_id]
	event_title.text = str(event_data.get("title", "Историческое событие"))
	event_year.text = "Летопись · %d год" % int(event_data.get("year", current_year))
	event_text.text = str(event_data.get("text", ""))
	var event_image := str(event_data.get("image", ""))
	if not event_image.is_empty():
		var prefer_x3 := get_viewport().get_visible_rect().size.x >= 1600
		event_illustration.texture = CampaignAtlasScript.event_texture(
				event_image, prefer_x3)
		event_illustration.visible = event_illustration.texture != null
		event_icon.visible = false
	else:
		event_illustration.texture = null
		event_illustration.visible = false
		event_icon.visible = true
		event_icon.texture = PixelThemeScript.frame_texture(&"icons",
				str(event_data.get("icon", "icon/flag")))
	for child in event_options.get_children():
		child.queue_free()
	var available_option_count := 0
	for option: Dictionary in event_data.get("options", []):
		if not _event_option_has_courses(option):
			continue
		available_option_count += 1
		var option_row := VBoxContainer.new()
		option_row.add_theme_constant_override("separation", 2)
		var button := EventOptionScene.instantiate() as Button
		button.text = str(option.get("label", "Продолжить"))
		button.pressed.connect(_resolve_event_choice.bind(
				active_event_id, str(option.get("id", ""))))
		button.disabled = not _event_option_has_resources(option)
		option_row.add_child(button)
		var preview_text := str(option.get("preview", ""))
		if not preview_text.is_empty():
			var preview := Label.new()
			preview.text = preview_text
			preview.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			preview.add_theme_font_size_override("font_size", 14)
			preview.add_theme_color_override("font_color",
					Color(0.86, 0.81, 0.67, 1.0))
			option_row.add_child(preview)
		event_options.add_child(option_row)
	if available_option_count == 0:
		push_error("Political event has no available options: %s" % active_event_id)
		active_event_id = ""
		call_deferred("_show_next_event")
		return
	previous_pause_state = get_tree().paused
	previous_game_pause_state = bool(game.get("paused"))
	game.set("paused", true)
	get_tree().paused = true
	event_layer.visible = true
	Sfx.event_opened(active_event_id)


func _resolve_event_choice(event_id: String, option_id: String) -> void:
	if event_id != active_event_id or not events.has(event_id):
		return
	var event_data: Dictionary = events[event_id]
	var selected_option: Dictionary = {}
	for option: Dictionary in event_data.get("options", []):
		if str(option.get("id", "")) == option_id:
			selected_option = option
			break
	if selected_option.is_empty():
		push_error("Unknown option '%s' for political event '%s'" % [option_id, event_id])
		return
	if not _event_option_has_courses(selected_option) \
			or not _event_option_has_resources(selected_option):
		push_warning("Political event option is no longer available: %s/%s" %
				[event_id, option_id])
		return
	Sfx.course_engine("event_choice")
	var outcome := "effect"
	var sound_outcome := ""
	if selected_option.has("chance"):
		var chance := float(selected_option["chance"])
		for focus_id in selected_option.get("chance_if_completed", {}):
			if completed_focus.has(focus_id):
				chance += float(selected_option["chance_if_completed"][focus_id])
		if game.rng.randf() <= clampf(chance, 0.0, 1.0):
			_apply_effects(selected_option.get("success_effects", []))
			outcome = "удача"
			sound_outcome = "success"
		else:
			_apply_effects(selected_option.get("failure_effects", []))
			outcome = "неудача"
			sound_outcome = "failure"
	else:
		_apply_effects(selected_option.get("effects", []))
	Sfx.event_resolved(event_id, option_id, sound_outcome)
	if event_id == "berestovo":
		flags["final_year"] = true
	resolved_events.append(event_id)
	event_resolved.emit(event_id, option_id)
	_add_chronicle("%d — %s: %s (%s)." % [
		int(event_data.get("year", current_year)),
		str(event_data.get("title", event_id)),
		str(selected_option.get("label", option_id)), outcome])
	game.hud.add_warning("%s: %s" % [
		str(event_data.get("title", event_id)), str(selected_option.get("label", option_id))])
	active_event_id = ""
	event_layer.visible = false
	game.set("paused", previous_game_pause_state)
	get_tree().paused = previous_pause_state
	game.apply_supply_buffs()
	game.update_ui()
	if game.get("diplomatic_window") != null:
		var dialogue_id := event_id
		if event_id == "ransom":
			dialogue_id = "ransom_varangians"
		if event_id == "berestovo":
			dialogue_id = "yaroslav_berestovo"
		if dialogue_id in ["belgorod_kissel", "yaroslav_dispute",
				"four_faiths", "korsun", "ransom_varangians",
				"yaroslav_berestovo"]:
			game.diplomatic_window.open_dialogue(dialogue_id)
	call_deferred("_show_next_event")


func _event_option_has_courses(option: Dictionary) -> bool:
	var required: Variant = option.get("requires_course", "")
	if typeof(required) == TYPE_ARRAY:
		for course_id in required:
			if not completed_focus.has(str(course_id)):
				return false
		return true
	var course_id := str(required)
	return course_id.is_empty() or completed_focus.has(course_id)


func _event_option_has_resources(option: Dictionary) -> bool:
	var required: Dictionary = option.get("requires_resources", {})
	for resource_id in required:
		if int(game.resources.get(resource_id, 0)) < int(required[resource_id]):
			return false
	return true


func is_event_open() -> bool:
	return event_layer != null and event_layer.visible


func _apply_effects(effect_list: Array) -> void:
	for effect: Dictionary in effect_list:
		var effect_type := str(effect.get("type", ""))
		match effect_type:
			"add_gold":
				game.resources["gold"] = maxi(0, int(game.resources["gold"]) \
						+ int(effect.get("value", 0)))
			"add_wood":
				game.resources["wood"] = maxi(0, int(game.resources["wood"]) \
						+ int(effect.get("value", 0)))
			"add_stone":
				game.resources["stone"] = maxi(0, int(game.resources.get("stone", 0)) \
						+ int(effect.get("value", 0)))
			"add_food":
				game.resources["food"] = maxf(0.0, float(game.resources["food"]) \
						+ float(effect.get("value", 0)))
			"add_population":
				game.resources["population"] = maxi(0, int(game.resources["population"]) \
						+ int(effect.get("value", 0)))
			"add_will":
				add_will(int(effect.get("value", 0)))
			"add_political_points":
				political_points = clampf(political_points
						+ float(effect.get("value", 0.0)), 0.0, 99.9)
			"unlock_focus":
				var focus_id := str(effect.get("id", ""))
				if not focus.has(focus_id):
					push_error("Cannot unlock unknown political focus: %s" % focus_id)
					continue
				if not event_unlocked_focus.has(focus_id):
					event_unlocked_focus.append(focus_id)
			"axes":
				for axis_id in ["d", "z", "c"]:
					axes[axis_id] = clampi(int(axes.get(axis_id, 0)) \
							+ int(effect.get(axis_id, 0)), 0, 100)
			"choose_faith":
				_choose_faith(str(effect.get("value", "")))
			"unlock_unit":
				flags["unit_" + str(effect.get("id", ""))] = true
			"set_flag":
				flags[str(effect.get("id", ""))] = effect.get("value", true)
			"upgrade_free":
				game.apply_course_upgrade(str(effect.get("id", "")),
						int(effect.get("levels", 1)))
			"remove_modifier_courses":
				flags["removed_modifier_courses"] = effect.get("ids", []).duplicate(true)
			"spawn_squad":
				_spawn_squad(str(effect.get("unit", "")), int(effect.get("count", 0)))
			"add_loyalty":
				flags["sons_loyalty"] = int(flags.get("sons_loyalty", 50)) \
						+ int(effect.get("value", 0))
			"loyalty":
				flags["local_loyalty"] = clampi(
						int(flags.get("local_loyalty", 100))
						+ int(effect.get("value", 0)), 0, 100)
			"garrison_archers_on_walls":
				_garrison_archers_on_walls()
			"set_gate":
				var gate_should_be_open := bool(effect.get("open", true))
				if bool(game.get("gate_open")) != gate_should_be_open:
					game.toggle_gate()
			"delayed_invasion":
				if not pending_invasion.is_empty():
					push_error("A political event invasion is already pending")
					continue
				var invasion_delay := float(effect.get("delay", 0.0))
				var invasion_faction := str(effect.get("faction", ""))
				var invasion_units: Dictionary = effect.get("units", {})
				if invasion_delay <= 0.0 or invasion_faction != "pecheneg" \
						or game.current_phase != &"build" \
						or invasion_units.is_empty():
					push_error("Invalid delayed invasion configuration or game phase")
					continue
				pending_invasion = {
					"faction": invasion_faction,
					"units": invasion_units.duplicate(true),
				}
				delayed_invasion_seconds = invasion_delay
			"modifier":
				var modifier_id := str(effect.get("id", ""))
				if not modifier_id.is_empty():
					var modifier_value := float(effect.get("value", 0.0))
					if MULTIPLICATIVE_MODIFIERS.has(modifier_id):
						bonus_modifiers[modifier_id] = float(
								bonus_modifiers.get(modifier_id, 1.0)) * modifier_value
					else:
						bonus_modifiers[modifier_id] = float(
								bonus_modifiers.get(modifier_id, 0.0)) + modifier_value
			"temporary_modifier":
				var temporary_id := str(effect.get("id", ""))
				if not temporary_id.is_empty():
					temporary_modifiers[temporary_id] = float(effect.get("value", 1.0))
					var days := maxf(0.0, float(effect.get("days", 5)))
					temporary_modifier_days = maxf(temporary_modifier_days, days)
					temporary_modifier_expiries[temporary_id] = maxf(
							float(temporary_modifier_expiries.get(temporary_id, 0.0)),
							days)
			"temporary_population_loss":
				var percent := clampf(float(effect.get("percent", 0.25)), 0.0, 0.9)
				var current_population := int(game.resources.get("population", 0))
				var lost_population := maxi(1, int(round(float(current_population) * percent)))
				game.resources["population"] = maxi(0, current_population - lost_population)
				temporary_population_restore = lost_population
				population_loss_days = float(effect.get("days", 6))
				temporary_modifier_days = maxf(
						temporary_modifier_days, population_loss_days)
			"plague_duration":
				plague_duration_days = float(effect.get("days", 3))
			"bridge_repair":
				bridge_repair_days = float(effect.get("days", 2))
				if game.world_map != null:
					game.world_map.set_temporary_bridges_closed(true)
			_:
				push_error("Unknown political-course effect: %s" % effect_type)


func _choose_faith(faith_id: String) -> void:
	if not FAITH_FOCUS.has(faith_id):
		push_error("Unknown faith choice: %s" % faith_id)
		return
	flags["faith"] = faith_id
	for candidate in FAITH_FOCUS:
		var flag_id: String = "faith_" + str(candidate)
		flags[flag_id] = candidate == faith_id
		if candidate != faith_id:
			for node_id in FAITH_FOCUS[candidate]:
				if not completed_focus.has(node_id) and not excluded_focus.has(node_id):
					excluded_focus.append(node_id)


func _spawn_squad(unit_id: String, count: int) -> void:
	if count <= 0:
		return
	var center: Vector2 = game.castle_center()
	for index in count:
		var offset := Vector2(game.rng.randf_range(-48.0, 48.0),
				game.rng.randf_range(-32.0, 32.0))
		game.spawn_unit(StringName(unit_id), &"defender", center + offset)


func _garrison_archers_on_walls() -> void:
	var archers: Array[BattleUnit] = []
	for unit in game.get_tree().get_nodes_in_group("battle_units"):
		if unit is BattleUnit and is_instance_valid(unit) \
				and unit.faction == &"defender" \
				and unit.unit_kind in [&"archer", &"crossbow"]:
			archers.append(unit)
	var points: Array[Vector2] = game.wall_garrison_points(archers.size())
	for index in archers.size():
		archers[index].issue_wall_order(points[index])


func has_pending_invasion() -> bool:
	return not pending_invasion.is_empty()


func take_pending_invasion() -> Dictionary:
	if delayed_invasion_seconds > 0.0 or pending_invasion.is_empty():
		return {}
	var invasion := pending_invasion
	pending_invasion = {}
	delayed_invasion_seconds = 0.0
	return invasion


func _add_modifier(target: Dictionary, modifier_id: String, value: float) -> void:
	if not target.has(modifier_id):
		target[modifier_id] = 1.0 if MULTIPLICATIVE_MODIFIERS.has(modifier_id) else 0.0
	if MULTIPLICATIVE_MODIFIERS.has(modifier_id):
		target[modifier_id] = float(target[modifier_id]) * value
	else:
		target[modifier_id] = float(target[modifier_id]) + value


func add_will(amount: int) -> void:
	if current_year >= 1015:
		return
	will = maxi(0, will + amount)


func trigger_successful_excursion() -> void:
	if not enabled or poludye_triggered:
		return
	poludye_triggered = true
	queue_event("poludye_recruits")


func _add_chronicle(entry: String) -> void:
	chronicle.append(entry)
	while chronicle.size() > 40:
		chronicle.pop_front()
