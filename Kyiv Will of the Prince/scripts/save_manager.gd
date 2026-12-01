class_name SaveManager
extends RefCounted

const SAVE_DIRECTORY := "user://defense_saves"


func save_game(slot: int, data: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(SAVE_DIRECTORY)
	var path := "%s/slot_%d.json" % [SAVE_DIRECTORY, slot]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Cannot open save slot: " + path)
		return false
	file.store_string(JSON.stringify(data))
	file.close()
	return true


func has_save(slot: int) -> bool:
	return FileAccess.file_exists("%s/slot_%d.json" % [SAVE_DIRECTORY, slot])


func load_game(slot: int) -> Dictionary:
	var path := "%s/slot_%d.json" % [SAVE_DIRECTORY, slot]
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	return parsed


func delete_game(slot: int) -> bool:
	var path := "%s/slot_%d.json" % [SAVE_DIRECTORY, slot]
	if not FileAccess.file_exists(path):
		return false
	return DirAccess.remove_absolute(path) == OK


func slot_summary(slot: int) -> Dictionary:
	var data := load_game(slot)
	if data.is_empty():
		return {"exists": false}
	data["exists"] = true
	return data
