extends Node


func _ready() -> void:
	var dialogue_data := GameConfig.load_dictionary(
			"res://data/diplomatic_dialogues.json")
	var portraits_file := FileAccess.open(
			"res://assets_improved/pixel_kit/campaign/portraits.json",
			FileAccess.READ)
	if portraits_file == null:
		push_error("Diplomatic test could not open portraits.json")
		get_tree().quit(1)
		return
	var portraits: Variant = JSON.parse_string(portraits_file.get_as_text())
	portraits_file.close()
	if typeof(portraits) != TYPE_DICTIONARY:
		push_error("Diplomatic test found invalid portraits.json")
		get_tree().quit(1)
		return
	var portrait_frames: Dictionary = portraits.get("frames", {})
	var dialogues: Dictionary = dialogue_data.get("dialogues", {})
	for dialogue_id in dialogues:
		var dialogue: Dictionary = dialogues[dialogue_id]
		var portrait_key := str(dialogue.get("character_key", ""))
		if not portrait_frames.has(portrait_key):
			push_error("Unknown diplomatic portrait key: %s" % portrait_key)
			get_tree().quit(1)
			return
		var event_image := str(dialogue.get("event_image", ""))
		var event_path := "res://assets_improved/pixel_kit/campaign/events/%s.png" % event_image
		if not FileAccess.file_exists(event_path):
			push_error("Missing diplomatic event image: %s" % event_path)
			get_tree().quit(1)
			return
	print("Diplomatic portrait and event asset validation passed")
	get_tree().quit(0)
