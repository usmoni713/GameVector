class_name DiplomaticManager
extends RefCounted

const GameConfigScript = preload("res://scripts/game_config.gd")

var game
var course_manager
var dialogues: Dictionary = {}
var relations: Dictionary = {}
var resolved_dialogues: Array = []


func setup(p_game, p_course_manager) -> void:
	game = p_game
	course_manager = p_course_manager
	var data := GameConfigScript.diplomatic_dialogues()
	dialogues = data.get("dialogues", {})
	for dialogue_id in dialogues:
		var dialogue: Dictionary = dialogues[dialogue_id]
		var portrait_key := str(dialogue.get("character_key", ""))
		if not portrait_key_exists(portrait_key):
			push_error("DiplomaticManager: unknown portrait key %s in dialogue %s" %
					[portrait_key, str(dialogue_id)])
	relations = {
		"novgorod": 0, "druzhina": 0, "varangian": 0,
		"byzantium": 0, "pagan": 0, "bulgar": 0,
		"khazar": 0, "latin": 0, "pecheneg": 0,
		"belgorod": 0, "all": 0
	}


func get_save_data() -> Dictionary:
	return {
		"relations": relations.duplicate(true),
		"resolved_dialogues": resolved_dialogues.duplicate(true),
	}


func load_save_data(data: Dictionary) -> void:
	var saved_relations: Dictionary = data.get("relations", {})
	for target in relations:
		relations[target] = int(saved_relations.get(target, relations[target]))
	resolved_dialogues = data.get("resolved_dialogues", []).duplicate(true)


func has_dialogue(dialogue_id: String) -> bool:
	return dialogues.has(dialogue_id)


func get_dialogue(dialogue_id: String) -> Dictionary:
	return dialogues.get(dialogue_id, {})


func get_dialogue_ids() -> Array[String]:
	var ids: Array[String] = []
	for dialogue_id in dialogues:
		ids.append(str(dialogue_id))
	return ids


func portrait_key_exists(key: String) -> bool:
	var file := FileAccess.open(
			"res://assets_improved/pixel_kit/campaign/portraits.json",
			FileAccess.READ)
	if file == null:
		push_error("DiplomaticManager: portraits.json not found")
		return false
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	return parsed.get("frames", {}).has(key)


func resolve_option(dialogue_id: String, step_index: int,
		option_index: int) -> void:
	var dialogue: Dictionary = dialogues.get(dialogue_id, {})
	var steps: Array = dialogue.get("steps", [])
	if step_index < 0 or step_index >= steps.size():
		return
	var options: Array = steps[step_index].get("options", [])
	if option_index < 0 or option_index >= options.size():
		return
	var option: Dictionary = options[option_index]
	for effect in option.get("effects", []):
		_apply_effect(effect)
	if not resolved_dialogues.has(dialogue_id):
		resolved_dialogues.append(dialogue_id)


func _apply_effect(effect: Dictionary) -> void:
	var effect_type := str(effect.get("type", ""))
	match effect_type:
		"add_relation":
			var target := str(effect.get("target", ""))
			if target.is_empty():
				return
			if target == "all":
				for relation_target in relations:
					if relation_target != "all":
						relations[relation_target] = clampi(
								int(relations[relation_target]) + int(effect.get("value", 0)),
								-100, 100)
			else:
				if not relations.has(target):
					relations[target] = 0
				relations[target] = clampi(
						int(relations[target]) + int(effect.get("value", 0)),
						-100, 100)
		"set_alliance":
			var alliance_target := str(effect.get("target", ""))
			if not alliance_target.is_empty():
				if not relations.has(alliance_target):
					relations[alliance_target] = 0
				relations[alliance_target] = clampi(
						int(relations[alliance_target]) + 50, -100, 100)
				if course_manager != null:
					course_manager.flags["alliance_" + alliance_target] = true
		"add_gold":
			if game != null:
				game.resources["gold"] = maxi(0,
						int(game.resources.get("gold", 0)) + int(effect.get("value", 0)))
		"add_food":
			if game != null:
				game.resources["food"] = maxf(0.0,
						float(game.resources.get("food", 0.0)) + float(effect.get("value", 0)))
		"add_opk":
			if course_manager != null:
				course_manager.political_points = minf(99.9,
						course_manager.political_points + float(effect.get("value", 0.0)))
		"set_flag":
			if course_manager != null:
				course_manager.flags[str(effect.get("id", ""))] = bool(effect.get("value", false))
		"queue_invasion":
			if course_manager != null:
				course_manager.flags["special_invasion_" +
						str(effect.get("target", "unknown"))] = bool(effect.get("value", false))
	if game != null and game.has_method("update_ui"):
		game.update_ui()
