class_name PixelArtTheme
extends RefCounted

const ROOT := "res://assets_improved/pixel_kit_v3/atlases"
const PACK_ROOT := "res://assets_improved/pixel_kit_v3"
const BASE_THEME = preload(
		"res://assets_improved/pixel_kit_v3/pixel_art_theme.tres")
const BUTTON_TEXT_COLOR := Color(1.0, 1.0, 1.0, 1.0)
const BUTTON_OUTLINE_COLOR := Color(0.78, 0.55, 0.2, 1.0)
const BUTTON_DISABLED_TEXT_COLOR := Color(0.78, 0.76, 0.72, 1.0)
const BUTTON_MIN_FONT_SIZE := 18
const BUTTON_OUTLINE_SIZE := 2
static var _atlas_cache: Dictionary = {}
static var _frame_cache: Dictionary = {}


static func create_theme() -> Theme:
	var theme := BASE_THEME.duplicate(true) as Theme
	for control_type in ["Button", "OptionButton", "CheckButton"]:
		var type_name := StringName(control_type)
		theme.set_color("font_color", type_name, BUTTON_TEXT_COLOR)
		theme.set_color("font_hover_color", type_name, BUTTON_TEXT_COLOR)
		theme.set_color("font_pressed_color", type_name, BUTTON_TEXT_COLOR)
		theme.set_color("font_disabled_color", type_name, BUTTON_DISABLED_TEXT_COLOR)
		theme.set_color("font_outline_color", type_name, BUTTON_OUTLINE_COLOR)
		theme.set_constant("outline_size", type_name, BUTTON_OUTLINE_SIZE)
		var font_size := maxi(BUTTON_MIN_FONT_SIZE,
				theme.get_font_size("font_size", type_name))
		theme.set_font_size("font_size", type_name, font_size)
	return theme


static func panel_style(atlas_name: StringName, frame_name: String) -> StyleBoxTexture:
	return _frame_style(atlas_name, frame_name)


static func apply_button_skin(button: Control, skin: String) -> void:
	if skin not in ["green", "wood", "red"]:
		push_error("Unknown pixel-art button skin: " + skin)
		return
	for state in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state,
				panel_style(&"ui", "button/%s/%s" % [skin, state]))
	button.add_theme_stylebox_override("focus",
			panel_style(&"ui", "button/%s/hover" % skin))
	apply_button_text_style(button)


static func apply_button_text_style(button: Control) -> void:
	var current_font_size := button.get_theme_font_size("font_size")
	button.add_theme_color_override("font_color", BUTTON_TEXT_COLOR)
	button.add_theme_color_override("font_hover_color", BUTTON_TEXT_COLOR)
	button.add_theme_color_override("font_pressed_color", BUTTON_TEXT_COLOR)
	button.add_theme_color_override("font_disabled_color", BUTTON_DISABLED_TEXT_COLOR)
	button.add_theme_color_override("font_outline_color", BUTTON_OUTLINE_COLOR)
	button.add_theme_constant_override("outline_size", BUTTON_OUTLINE_SIZE)
	button.add_theme_font_size_override(
			"font_size", maxi(BUTTON_MIN_FONT_SIZE, current_font_size))


static func frame_texture(atlas_name: StringName, frame_name: String) -> AtlasTexture:
	var cache_key := "%s/%s" % [atlas_name, frame_name]
	if _frame_cache.has(cache_key):
		return _frame_cache[cache_key]
	var frame := _get_frame_data(atlas_name, frame_name)
	if frame.is_empty():
		push_error("Missing pixel-art atlas frame: " + cache_key)
		return null
	var atlas_path := _atlas_path(atlas_name)
	var atlas := load(atlas_path) as Texture2D
	if atlas == null:
		push_error("Could not load pixel-art atlas: " + atlas_path)
		return null
	var rect: Dictionary = frame.get("frame", {})
	var texture := AtlasTexture.new()
	texture.atlas = atlas
	texture.region = Rect2(float(rect.get("x", 0)), float(rect.get("y", 0)),
			float(rect.get("w", 0)), float(rect.get("h", 0)))
	_frame_cache[cache_key] = texture
	return texture


static func _frame_style(atlas_name: StringName, frame_name: String) -> StyleBoxTexture:
	var frame := _get_frame_data(atlas_name, frame_name)
	var style := StyleBoxTexture.new()
	style.texture = frame_texture(atlas_name, frame_name)
	var slice: Array = frame.get("slice", [0, 0, 0, 0])
	if slice.size() == 4:
		style.texture_margin_left = float(slice[0])
		style.texture_margin_top = float(slice[1])
		style.texture_margin_right = float(slice[2])
		style.texture_margin_bottom = float(slice[3])
		style.content_margin_left = maxf(4.0, float(slice[0]) * 0.75)
		style.content_margin_top = maxf(3.0, float(slice[1]) * 0.75)
		style.content_margin_right = maxf(4.0, float(slice[2]) * 0.75)
		style.content_margin_bottom = maxf(3.0, float(slice[3]) * 0.75)
	if frame.get("center", "") == "tile":
		style.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
		style.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	return style


static func _get_frame_data(atlas_name: StringName, frame_name: String) -> Dictionary:
	var cache_key := str(atlas_name)
	if not _atlas_cache.has(cache_key):
		var json_path := _atlas_path(atlas_name).get_basename() + ".json"
		var file := FileAccess.open(json_path, FileAccess.READ)
		if file == null:
			push_error("Could not open pixel-art atlas metadata: " + json_path)
			return {}
		var parsed: Variant = JSON.parse_string(file.get_as_text())
		file.close()
		if typeof(parsed) != TYPE_DICTIONARY:
			push_error("Invalid pixel-art atlas metadata: " + json_path)
			return {}
		_atlas_cache[cache_key] = parsed.get("frames", {})
	var frames: Dictionary = _atlas_cache[cache_key]
	var frame: Variant = frames.get(frame_name, {})
	return frame if typeof(frame) == TYPE_DICTIONARY else {}


static func _atlas_path(atlas_name: StringName) -> String:
	match atlas_name:
		&"ui", &"icons", &"menu_parts", &"menu_parts_hd", &"siege":
			return "%s/%s.png" % [ROOT, atlas_name]
		&"game_buttons":
			return PACK_ROOT + "/game_buttons/game_buttons.png"
		&"pause_trade":
			return PACK_ROOT + "/pause_trade/pause_trade.png"
	push_error("Unknown pixel-art atlas: " + str(atlas_name))
	return ""
