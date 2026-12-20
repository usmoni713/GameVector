extends Node


func _ready() -> void:
	call_deferred("_run_test")


func _run_test() -> void:
	var manifest := _read_json("res://audio/sound_manifest.json")
	var course := _read_json("res://data/political_course.json")
	if manifest.is_empty() or course.is_empty():
		get_tree().quit(1)
		return

	var sounds: Dictionary = manifest.get("sounds", {})
	var course_events: Dictionary = course.get("events", {})
	var course_bindings: Dictionary = manifest.get("course_bindings", {})
	var event_bindings: Dictionary = course_bindings.get("events", {})
	var outcome_bindings: Dictionary = course_bindings.get("event_outcomes", {})
	for event_id in course_events:
		var event_binding: Variant = event_bindings.get(str(event_id), {})
		if not event_binding is Dictionary:
			_fail("Missing open sound binding for course event %s" % str(event_id))
			return
		var open_sounds: Variant = event_binding.get("open", [])
		if not open_sounds is Array or open_sounds.is_empty():
			_fail("Course event has no opening sound: %s" % str(event_id))
			return
		if not _validate_sounds(open_sounds, sounds, str(event_id)):
			return

		var choices: Dictionary = outcome_bindings.get(str(event_id), {})
		for option_id in choices:
			var choice_binding: Variant = choices[option_id]
			if choice_binding is Array:
				if not _validate_sounds(choice_binding, sounds,
						"%s/%s" % [str(event_id), str(option_id)]):
					return
			elif choice_binding is Dictionary:
				for outcome_id in choice_binding:
					if not _validate_sounds(choice_binding[outcome_id], sounds,
							"%s/%s/%s" % [
								str(event_id), str(option_id), str(outcome_id)]):
						return
			else:
				_fail("Invalid outcome sound binding for %s/%s" % [
					str(event_id), str(option_id)])
				return

	var sfx := get_tree().root.get_node_or_null("Sfx")
	if sfx == null:
		_fail("Sfx autoload is unavailable")
		return
	sfx.call("event_opened", "ransom")
	var last_sound_times: Dictionary = sfx.get("_last_ms")
	if not last_sound_times.has("event_open"):
		_fail("Opening a course event did not play its configured sound")
		return
	sfx.call("event_resolved", "ev_baptism", "baptize")
	last_sound_times = sfx.get("_last_ms")
	if not last_sound_times.has("baptism_water"):
		_fail("Mass baptism outcome did not play its configured sound")
		return
	sfx.call("event_resolved", "ev_perun_dnieper", "destroy")
	last_sound_times = sfx.get("_last_ms")
	if not last_sound_times.has("idol_fall"):
		_fail("Perun idol outcome did not play its configured sound")
		return
	sfx.call("event_resolved", "jelly", "trick", "failure")
	last_sound_times = sfx.get("_last_ms")
	if not last_sound_times.has("kissel_fail") or last_sound_times.has("kissel_success"):
		_fail("A chance event did not play only the sound for its actual outcome")
		return
	sfx.call("music_for", "build", "", false, 1,
			["amb_forest", "amb_river", "amb_market"])
	var ambience: Dictionary = sfx.get("_amb")
	for ambience_name in ["amb_day", "amb_forest", "amb_river", "amb_market"]:
		if not ambience.has(ambience_name):
			_fail("Map ambience was not started: %s" % ambience_name)
			return

	var unit := (load("res://scripts/unit.gd") as GDScript).new() as BattleUnit
	var sprite := Sprite2D.new()
	unit.add_child(sprite)
	unit.unit_sprite = sprite
	unit.global_position = Vector2(18.0, 0.0)
	unit._tick_visuals(0.016)
	last_sound_times = sfx.get("_last_ms")
	if not last_sound_times.has("footstep_grass"):
		_fail("Moving a unit did not play its configured surface footstep")
		unit.free()
		return
	unit.free()

	print("Political course audio bindings and runtime hooks passed")
	get_tree().quit(0)


func _read_json(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_fail("Cannot read %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary:
		_fail("Invalid JSON object in %s" % path)
		return {}
	return parsed


func _validate_sounds(sound_list: Variant, sounds: Dictionary, context: String) -> bool:
	if not sound_list is Array:
		_fail("Sound list is not an array for %s" % context)
		return false
	for sound in sound_list:
		if not sounds.has(str(sound)):
			_fail("Unknown sound '%s' in %s" % [str(sound), context])
			return false
	return true


func _fail(message: String) -> void:
	push_error(message)
	get_tree().quit(1)
