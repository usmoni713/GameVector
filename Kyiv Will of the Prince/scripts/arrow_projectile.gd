class_name ArrowProjectile
extends Node2D

const ARROW_SPEED := 500.0
const BOLT_SPEED := 680.0
const STONE_SPEED := 220.0
const BOULDER_SPEED := 155.0
const TARGET_OFFSET := Vector2(0.0, -6.0)
const SIEGE_ATLAS_PATH := "res://Textures/Buildings/Siege/Atlases/Siege__Atlases__pixel_kit_v3__Atlases__siege.png"
const SIEGE_ATLAS_JSON_PATH := "res://Textures/Buildings/Siege/Atlases/Siege__Atlases__pixel_kit_v3__Atlases__siege.json"

var target: Node2D
var damage_amount := 0.0
var source_position := Vector2.ZERO
var pierce_ratio := 0.0
var projectile_kind := "projectile/arrow"
var damage_kind: StringName = &"ranged"
var flight_progress := 0.0
var draw_flight_progress := 0.0
var flight_duration := 0.1
var flight_elapsed := 0.0
var active := false
static var _siege_atlas: Texture2D
static var _siege_frames: Dictionary = {}
static var _siege_resources_loaded := false


static func preload_resources() -> void:
	if _siege_resources_loaded:
		return
	_siege_resources_loaded = true
	_siege_atlas = load(SIEGE_ATLAS_PATH) as Texture2D
	if _siege_atlas == null:
		push_error("Cannot load siege projectile atlas")
		return
	var file := FileAccess.open(SIEGE_ATLAS_JSON_PATH, FileAccess.READ)
	if file == null:
		push_error("Cannot open siege projectile atlas metadata")
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary:
		push_error("Invalid siege projectile atlas metadata")
		return
	var atlas_frames: Dictionary = parsed.get("frames", {})
	for projectile_key in ["projectile/stone", "projectile/boulder"]:
		var entry: Variant = atlas_frames.get(projectile_key, {})
		if not entry is Dictionary:
			continue
		var frame: Variant = entry.get("frame", {})
		if not frame is Dictionary:
			continue
		_siege_frames[projectile_key] = Rect2(
				float(frame.get("x", 0)), float(frame.get("y", 0)),
				float(frame.get("w", 0)), float(frame.get("h", 0)))


func launch(p_target: Node2D, p_damage: float, p_pierce_ratio: float,
		p_source_position: Vector2, p_projectile_kind: String,
		p_damage_kind: StringName = &"ranged") -> void:
	target = p_target
	damage_amount = p_damage
	pierce_ratio = p_pierce_ratio
	source_position = p_source_position
	projectile_kind = p_projectile_kind
	damage_kind = p_damage_kind
	flight_progress = 0.0
	draw_flight_progress = 0.0
	flight_elapsed = 0.0
	active = true
	show()
	set_process(true)
	queue_redraw()
	var speed := _projectile_speed(projectile_kind)
	flight_duration = maxf(global_position.distance_to(
			target.global_position + TARGET_OFFSET) / speed, 0.05)
	add_to_group("ranged_projectiles")
	z_index = 2


func _process(delta: float) -> void:
	if not active:
		return
	if not is_instance_valid(target) or target.is_queued_for_deletion() \
			or not target.is_in_group("battle_units"):
		_recycle()
		return
	var destination := target.global_position + TARGET_OFFSET
	var offset := destination - global_position
	var distance := offset.length()
	var speed := _projectile_speed(projectile_kind)
	if distance <= speed * delta:
		global_position = destination
		_impact()
		_recycle()
		return
	var direction := offset / distance
	global_position += direction * speed * delta
	rotation = direction.angle()
	flight_elapsed += delta
	flight_progress = clampf(flight_elapsed / flight_duration, 0.0, 1.0)
	if absf(flight_progress - draw_flight_progress) >= 0.04:
		draw_flight_progress = flight_progress
		queue_redraw()


func deactivate() -> bool:
	if not active:
		return false
	active = false
	target = null
	damage_amount = 0.0
	source_position = Vector2.ZERO
	pierce_ratio = 0.0
	projectile_kind = "projectile/arrow"
	damage_kind = &"ranged"
	flight_progress = 0.0
	draw_flight_progress = 0.0
	flight_elapsed = 0.0
	rotation = 0.0
	hide()
	set_process(false)
	remove_from_group("ranged_projectiles")
	return true


func _recycle() -> void:
	var projectile_parent := get_parent()
	if projectile_parent != null \
			and projectile_parent.has_method("recycle_ranged_projectile"):
		projectile_parent.call("recycle_ranged_projectile", self)
	else:
		queue_free()


func _impact() -> void:
	if not is_instance_valid(target) or not target.is_in_group("battle_units"):
		return
	var impact_stage := "hit"
	if projectile_kind == "projectile/arrow":
		impact_stage = "hit_shield" if bool(target.get("shields_raised")) \
				else "hit_flesh"
	var audio_bank := get_node_or_null("/root/Sfx")
	if audio_bank != null:
		audio_bank.call("projectile", projectile_kind, impact_stage, global_position)
	target.call("take_damage", damage_amount, source_position, damage_kind, pierce_ratio)


func _draw() -> void:
	var effects_enabled := bool(SettingsManager.get_setting("combat_effects", true))
	if projectile_kind == "projectile/stone" \
			or projectile_kind == "projectile/boulder":
		var frame := _siege_projectile_frame(projectile_kind)
		if frame.size.x > 0.0 and frame.size.y > 0.0 and _siege_atlas != null:
			var draw_size := frame.size * 2.0
			var arc := 0.0
			if effects_enabled:
				arc = -sin(draw_flight_progress * PI) * (
						18.0 if projectile_kind == "projectile/boulder" else 10.0)
			draw_texture_rect_region(_siege_atlas, Rect2(
					Vector2(-draw_size.x * 0.5, arc - draw_size.y * 0.5),
					draw_size), frame)
		return
	var arc_offset := -sin(draw_flight_progress * PI) * 5.0
	if not effects_enabled:
		arc_offset = 0.0
	var shaft_color := Color(0.82, 0.62, 0.31)
	var tip_color := Color(0.22, 0.2, 0.17)
	draw_line(Vector2(-10.0, arc_offset), Vector2(6.0, arc_offset),
			shaft_color, 2.4, true)
	draw_colored_polygon(PackedVector2Array([
		Vector2(6.0, arc_offset - 2.5),
		Vector2(12.0, arc_offset),
		Vector2(6.0, arc_offset + 2.5)
	]), tip_color)
	if not effects_enabled:
		return
	draw_line(Vector2(-9.0, arc_offset), Vector2(-13.0, arc_offset - 3.0),
			Color(0.78, 0.78, 0.72), 1.6, true)
	draw_line(Vector2(-9.0, arc_offset), Vector2(-13.0, arc_offset + 3.0),
			Color(0.78, 0.78, 0.72), 1.6, true)


func _projectile_speed(kind: String) -> float:
	match kind:
		"projectile/bolt":
			return BOLT_SPEED
		"projectile/stone":
			return STONE_SPEED
		"projectile/boulder":
			return BOULDER_SPEED
		_:
			return ARROW_SPEED


static func _siege_projectile_frame(key: String) -> Rect2:
	preload_resources()
	if not _siege_frames.has(key):
		push_error("Missing siege projectile frame: %s" % key)
		return Rect2()
	return _siege_frames[key]
