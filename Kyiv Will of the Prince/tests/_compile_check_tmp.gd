extends SceneTree

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	var scripts: Array[String] = []
	_collect("res://scripts", scripts)
	var failed: Array[String] = []
	for path in scripts:
		var script: Script = load(path)
		if script == null:
			failed.append(path)
			print("FAILED TO LOAD: ", path)
	print("TOTAL: %d | FAILED: %d" % [scripts.size(), failed.size()])
	quit(0 if failed.is_empty() else 1)

func _collect(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var item := dir.get_next()
	while item != "":
		var full := dir_path + "/" + item
		if dir.current_is_dir():
			if not item.begins_with("."):
				_collect(full, out)
		elif item.ends_with(".gd"):
			out.append(full)
		item = dir.get_next()
	dir.list_dir_end()
