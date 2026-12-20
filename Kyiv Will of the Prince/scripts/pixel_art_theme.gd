class_name PixelArtTheme
extends RefCounted

const BUTTON_ROOT := "res://Textures/UI/Buttons/Aldmark"
const ICON_ROOT := "res://Textures/UI/HUD/Icons/Aldmark"
const PANEL_ROOT := "res://Textures/UI/HUD/Panels/Aldmark"
const BUTTON_TEXTURES := {
	"cream": {
		"normal": preload(BUTTON_ROOT + "/btn_cream_normal.png"),
		"hover": preload(BUTTON_ROOT + "/btn_cream_hover.png"),
		"pressed": preload(BUTTON_ROOT + "/btn_cream_pressed.png"),
		"disabled": preload(BUTTON_ROOT + "/btn_cream_disabled.png"),
	},
	"dark": {
		"normal": preload(BUTTON_ROOT + "/btn_dark_normal.png"),
		"hover": preload(BUTTON_ROOT + "/btn_dark_hover.png"),
		"pressed": preload(BUTTON_ROOT + "/btn_dark_pressed.png"),
		"disabled": preload(BUTTON_ROOT + "/btn_dark_disabled.png"),
	},
	"gold": {
		"normal": preload(BUTTON_ROOT + "/btn_gold_normal.png"),
		"hover": preload(BUTTON_ROOT + "/btn_gold_hover.png"),
		"pressed": preload(BUTTON_ROOT + "/btn_gold_pressed.png"),
		"disabled": preload(BUTTON_ROOT + "/btn_gold_disabled.png"),
	},
	"locked": {
		"normal": preload(BUTTON_ROOT + "/btn_locked_normal.png"),
		"hover": preload(BUTTON_ROOT + "/btn_locked_hover.png"),
		"pressed": preload(BUTTON_ROOT + "/btn_locked_pressed.png"),
		"disabled": preload(BUTTON_ROOT + "/btn_locked_disabled.png"),
	},
}
const BUTTON_SKIN_ALIASES := {
	"blue": "dark",
	"brown": "cream",
	"green": "gold",
	"red": "dark",
	"wood": "dark",
	"parch": "cream",
	"stone": "dark",
}
const SQUARE_BUTTON_TEXTURE := preload(PANEL_ROOT + "/btn_square.png")
const HEX_BUTTON_TEXTURES := {
	"normal": preload(ICON_ROOT + "/hex_idle.png"),
	"hover": preload(ICON_ROOT + "/hex_active.png"),
	"pressed": preload(ICON_ROOT + "/hex_selected.png"),
	"disabled": preload(ICON_ROOT + "/hex_locked.png"),
}
const FONT_ROOT := "res://Textures/UI/Fonts/"
const FONT_PATHS := {
	"sm_light": FONT_ROOT + "RampartSC-Regular.ttf",
	"sm_ink": FONT_ROOT + "RampartSC-Regular.ttf",
	"lg_gold": FONT_ROOT + "RampartSC-Regular.ttf",
}
const BASE_THEME = preload(
		"res://assets_improved/pixel_kit_v3/pixel_art_theme.tres")
const BUTTON_TEXT_COLOR := Color("#f2e4c8")
const BUTTON_HOVER_TEXT_COLOR := Color("#fff2dc")
const BUTTON_PRESSED_TEXT_COLOR := Color("#dfc99e")
const BUTTON_OUTLINE_COLOR := Color("#2b2118")
const BUTTON_DISABLED_TEXT_COLOR := Color("#a99a83")
const BUTTON_MIN_FONT_SIZE := 12
const BUTTON_MAX_FONT_SIZE := 20
const BUTTON_OUTLINE_SIZE := 2
static var _atlas_cache: Dictionary = {}
static var _frame_cache: Dictionary = {}
static var _font_cache: Dictionary = {}


static func create_theme() -> Theme:
	var theme := BASE_THEME.duplicate(true) as Theme
	var default_font := _font("sm_light")
	if default_font != null:
		theme.default_font = default_font
	theme.default_font_size = 16
	for control_type in ["Button", "MenuButton", "OptionButton", "CheckButton"]:
		var type_name := StringName(control_type)
		var button_font := _font("lg_gold")
		if button_font != null:
			theme.set_font("font", type_name, button_font)
		theme.set_color("font_color", type_name, BUTTON_TEXT_COLOR)
		theme.set_color("font_hover_color", type_name, BUTTON_HOVER_TEXT_COLOR)
		theme.set_color("font_pressed_color", type_name, BUTTON_PRESSED_TEXT_COLOR)
		theme.set_color("font_disabled_color", type_name, BUTTON_DISABLED_TEXT_COLOR)
		theme.set_color("font_outline_color", type_name, BUTTON_OUTLINE_COLOR)
		theme.set_constant("outline_size", type_name, BUTTON_OUTLINE_SIZE)
		var font_size := clampi(theme.get_font_size("font_size", type_name),
				BUTTON_MIN_FONT_SIZE, BUTTON_MAX_FONT_SIZE)
		theme.set_font_size("font_size", type_name, font_size)
	for control_type in ["Button", "MenuButton", "OptionButton", "CheckButton"]:
		var type_name := StringName(control_type)
		for state in ["normal", "hover", "pressed", "disabled"]:
			theme.set_stylebox(state, type_name, button_style("dark", state))
		theme.set_stylebox("focus", type_name, button_style("dark", "hover"))
	return theme


static func panel_style(atlas_name: StringName, frame_name: String) -> StyleBoxTexture:
	return _frame_style(atlas_name, frame_name)


static func apply_button_skin(button: Control, skin: String) -> void:
	if not BUTTON_TEXTURES.has(skin) and not BUTTON_SKIN_ALIASES.has(skin):
		push_error("Unknown pixel-art button skin: " + skin)
		return
	for state in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, button_style(skin, state))
	button.add_theme_stylebox_override("focus",
			button_style(skin, "hover"))
	apply_button_text_style(button)


static func apply_square_button_skin(button: Button) -> void:
	for state in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, _square_button_style(state))
	button.add_theme_stylebox_override("focus", _square_button_style("hover"))
	apply_button_text_style(button)


static func apply_texture_button_skin(button: TextureButton, icon_texture: Texture2D) -> void:
	if icon_texture == null:
		push_error("Cannot style a TextureButton without its icon texture.")
		return
	button.texture_normal = HEX_BUTTON_TEXTURES["normal"]
	button.texture_hover = HEX_BUTTON_TEXTURES["hover"]
	button.texture_pressed = HEX_BUTTON_TEXTURES["pressed"]
	button.texture_disabled = HEX_BUTTON_TEXTURES["disabled"]
	button.ignore_texture_size = true
	button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED

	var icon := button.get_node_or_null("StylePackIcon") as TextureRect
	if icon == null:
		icon = TextureRect.new()
		icon.name = "StylePackIcon"
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(icon)
	icon.texture = icon_texture


static func button_style(skin: String, state: String) -> StyleBoxTexture:
	var texture_name: String = str(BUTTON_SKIN_ALIASES.get(skin, skin))
	if not BUTTON_TEXTURES.has(texture_name):
		push_error("Unknown pixel-art button skin: " + skin)
		return null
	var textures: Dictionary = BUTTON_TEXTURES[texture_name]
	if not textures.has(state):
		push_error("Unknown button state: " + state)
		return null
	var button_texture := textures[state] as Texture2D
	if button_texture == null:
		push_error("Could not load pixel-art button texture: " + texture_name + "/" + state)
		return null
	var style := StyleBoxTexture.new()
	style.texture = button_texture
	style.texture_margin_left = 32.0
	style.texture_margin_top = 16.0
	style.texture_margin_right = 32.0
	style.texture_margin_bottom = 16.0
	style.content_margin_left = 20.0
	style.content_margin_top = 8.0
	style.content_margin_right = 20.0
	style.content_margin_bottom = 8.0
	return style


static func _square_button_style(state: String) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = SQUARE_BUTTON_TEXTURE
	style.texture_margin_left = 10.0
	style.texture_margin_top = 10.0
	style.texture_margin_right = 10.0
	style.texture_margin_bottom = 10.0
	style.content_margin_left = 4.0
	style.content_margin_top = 4.0
	style.content_margin_right = 4.0
	style.content_margin_bottom = 4.0
	match state:
		"hover":
			style.modulate_color = Color(1.18, 1.18, 1.18, 1.0)
		"pressed":
			style.modulate_color = Color(0.78, 0.78, 0.78, 1.0)
		"disabled":
			style.modulate_color = Color(0.55, 0.55, 0.55, 0.85)
	return style


static func apply_button_text_style(button: Control) -> void:
	var button_font := _font("lg_gold")
	if button_font != null:
		button.add_theme_font_override("font", button_font)
	var current_font_size := button.get_theme_font_size("font_size")
	button.add_theme_color_override("font_color", BUTTON_TEXT_COLOR)
	button.add_theme_color_override("font_hover_color", BUTTON_HOVER_TEXT_COLOR)
	button.add_theme_color_override("font_pressed_color", BUTTON_PRESSED_TEXT_COLOR)
	button.add_theme_color_override("font_disabled_color", BUTTON_DISABLED_TEXT_COLOR)
	button.add_theme_color_override("font_outline_color", BUTTON_OUTLINE_COLOR)
	button.add_theme_constant_override("outline_size", BUTTON_OUTLINE_SIZE)
	button.add_theme_font_size_override("font_size",
			clampi(current_font_size, BUTTON_MIN_FONT_SIZE, BUTTON_MAX_FONT_SIZE))


static func _font(style: String) -> FontFile:
	if _font_cache.has(style):
		return _font_cache[style] as FontFile
	if not FONT_PATHS.has(style):
		push_error("Unknown medieval font style: " + style)
		return null
	var path: String = FONT_PATHS[style]
	var font := FontFile.new()
	var error := font.load_dynamic_font(path)
	if error != OK:
		push_error("Could not load Rampart SC font: " + path)
		return null
	_font_cache[style] = font
	return font


static func bitmap_font(style: String) -> FontFile:
	return _font(style)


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
		&"ui":
			return "res://Textures/UI/HUD/Atlases/HUD_and_Windows__Atlases__pixel_kit_v3__atlases__ui.png"
		&"icons":
			return "res://Textures/UI/HUD/Atlases/HUD_and_Windows__Atlases__pixel_kit_v3__atlases__icons.png"
		&"menu_parts":
			return "res://Textures/UI/MainMenu/Atlases/Main_Menu__Atlases__pixel_kit_v3__atlases__menu_parts.png"
		&"menu_parts_hd":
			return "res://Textures/UI/MainMenu/Atlases/Main_Menu__Atlases__pixel_kit_v3__atlases__menu_parts_hd.png"
		&"siege":
			return "res://Textures/Buildings/Siege/Atlases/Siege__Atlases__pixel_kit_v3__Atlases__siege.png"
		&"game_buttons":
			return "res://Textures/UI/Buttons/Buttons__atlases__pixel_kit_v3__game_buttons__game_buttons.png"
		&"pause_trade":
			return "res://Textures/UI/HUD/Atlases/HUD_and_Windows__Atlases__pixel_kit_v3__pause_trade__pause_trade.png"
	push_error("Unknown pixel-art atlas: " + str(atlas_name))
	return ""
