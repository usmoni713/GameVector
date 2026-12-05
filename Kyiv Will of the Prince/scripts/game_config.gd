class_name GameConfig
extends RefCounted

const UNIT_BALANCE_PATH := "res://data/unit_balance.json"
const AI_GENERALS_PATH := "res://data/ai_generals.json"
const POLITICAL_COURSE_PATH := "res://data/political_course.json"
const VLADIMIR_COURSES_PATH := "res://data/political_courses_vladimir.json"
const DIPLOMATIC_DIALOGUES_PATH := "res://data/diplomatic_dialogues.json"
const HISTORICAL_EVENTS_PATH := "res://data/historical_events.json"
const RUNTIME_CONFIG_PATH := "res://data/game_runtime.json"

static var _cache: Dictionary = {}


static func load_dictionary(path: String) -> Dictionary:
	if _cache.has(path):
		return _cache[path]
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_warning("GameConfig: configuration not found: " + path)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("GameConfig: invalid JSON configuration: " + path)
		return {}
	_cache[path] = parsed
	return parsed


static func unit_balance() -> Dictionary:
	return load_dictionary(UNIT_BALANCE_PATH)


static func ai_generals() -> Dictionary:
	return load_dictionary(AI_GENERALS_PATH)


static func political_course() -> Dictionary:
	return load_dictionary(POLITICAL_COURSE_PATH)


static func vladimir_courses() -> Dictionary:
	return load_dictionary(VLADIMIR_COURSES_PATH)


static func diplomatic_dialogues() -> Dictionary:
	return load_dictionary(DIPLOMATIC_DIALOGUES_PATH)


static func historical_events() -> Dictionary:
	return load_dictionary(HISTORICAL_EVENTS_PATH)


static func runtime_config() -> Dictionary:
	return load_dictionary(RUNTIME_CONFIG_PATH)


static func runtime_float(path: String, fallback: float) -> float:
	return float(runtime_value(path, fallback))


static func runtime_int(path: String, fallback: int) -> int:
	return int(runtime_value(path, fallback))


static func runtime_value(path: String, fallback: Variant) -> Variant:
	var node: Variant = runtime_config()
	for part in path.split("/"):
		if typeof(node) != TYPE_DICTIONARY or not node.has(part):
			return fallback
		node = node[part]
	return node
