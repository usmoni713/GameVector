@tool
extends Control

const PixelThemeScript = preload("res://scripts/pixel_art_theme.gd")
const MenuButtonBitmapLabelScript = preload("res://scripts/menu_button_bitmap_label.gd")
const SaveManagerScript = preload("res://scripts/save_manager.gd")
const MAIN_MENU_BUTTON_PATH := "MainPanel/Margin/Layout/ButtonGroup/GroupMargin/ButtonsLayout/"
const MAIN_SCENE_PATH := "res://scenes/main.tscn"

var slot_panel: PanelContainer
var slot_panel_title: Label
var new_game_slots_panel: PanelContainer
var load_slots_scroll: ScrollContainer
var save_manager: SaveManager
var slot_card_buttons: Array[Button] = []
var slot_card_delete_buttons: Array[Button] = []
var slot_card_shields: Array[TextureRect] = []
var slot_card_plus_labels: Array[Label] = []
var slot_card_status_labels: Array[Label] = []
var delete_confirmation: ConfirmationDialog
var pending_delete_slot := 0
var setup_panel: PanelContainer
var main_panel: PanelContainer
var modal_shade: ColorRect
var difficulty_button: OptionButton
var size_button: OptionButton
var tutorial_check: CheckButton
var fast_resources_check: CheckButton
var campaign_check: CheckButton
var waves_check: OptionButton
var loading_overlay: Control
var loading_progress: ProgressBar
var loading_status_label: Label
var loading_error_label: Label
var loading_back_button: Button
var loading_percent_label: Control
var castle_layer: Node2D
var menu_title_glyphs: Dictionary = {}
var sky_elapsed := 130.0
var sky_redraw_timer := 0.0
var pending_slot_load := 0
var selected_new_game_slot := 1
var scene_loading := false
var scene_load_finishing := false
const DAY_CYCLE_SECONDS := 180.0
const MENU_SCENE_SIZE := Vector2(384.0, 216.0)
const MENU_LAYER_SIZE := Vector2(640.0, 360.0)
const MENU_LAYER_SCALE := MENU_SCENE_SIZE.x / MENU_LAYER_SIZE.x
const MENU_CASTLE_ZOOM := 1.2
const MENU_LAYER_ROOT := "res://assets_improved/pixel_kit_v3/menu_layers"
const MENU_TITLE_TEXT := "Kiev call of the King"
const MENU_TITLE_FONT_PATH := "res://assets_improved/pixel_kit_v3/atlases/font_medieval.png"
const MENU_TITLE_FONT_DATA_PATH := "res://assets_improved/pixel_kit_v3/atlases/font_medieval.json"
const MENU_TITLE_FONT_STYLE := "lg_gold/"
const MENU_TITLE_BASELINE_Y := 45.0
const MENU_SKY := preload("res://assets_improved/pixel_kit_v3/menu_layers/01_sky.png")
const MENU_STARS := preload("res://assets_improved/pixel_kit_v3/menu_layers/02_stars.png")
const MENU_TWINKLE := preload("res://assets_improved/pixel_kit_v3/menu_layers/03_twinkle.png")
const MENU_MOON := preload("res://assets_improved/pixel_kit_v3/menu_layers/04_moon.png")
const MENU_TITLE_FONT := preload("res://assets_improved/pixel_kit_v3/atlases/font_medieval.png")
const MENU_CLOUD_3 := preload("res://assets_improved/pixel_kit_v3/menu_layers/06_cloud_3.png")
const MENU_CLOUD_4 := preload("res://assets_improved/pixel_kit_v3/menu_layers/07_cloud_4.png")
const MENU_CLOUD_5 := preload("res://assets_improved/pixel_kit_v3/menu_layers/08_cloud_5.png")
const MENU_MOUNTAINS_FAR := preload("res://assets_improved/pixel_kit_v3/menu_layers/09_mountains_far.png")
const MENU_HORIZON_GLOW := preload("res://assets_improved/pixel_kit_v3/menu_layers/10_horizon_glow_ADD.png")
const MENU_HILLS_FAR := preload("res://assets_improved/pixel_kit_v3/menu_layers/11_hills_far.png")
const MENU_FOG_FAR := preload("res://assets_improved/pixel_kit_v3/menu_layers/12_fog_far.png")
const MENU_BIRDS := preload("res://assets_improved/pixel_kit_v3/menu_layers/13_birds.png")
const MENU_HILLS_MID := preload("res://assets_improved/pixel_kit_v3/menu_layers/14_hills_mid.png")
const MENU_FOG_MID := preload("res://assets_improved/pixel_kit_v3/menu_layers/15_fog_mid.png")
const MENU_MOON_REGION := Rect2(240.0, 18.0, 105.0, 105.0)
const MENU_FOREGROUND_LAYER_FILES := [
		"17_castle_glow_ADD.png", "18_castle_flags.png", "19_hills_near.png",
		"20_fog_near.png", "21_pine_0.png", "22_pine_1.png", "23_pine_2.png",
			"24_pine_3.png", "25_pine_4.png", "26_pine_5.png", "30_ground.png",
		"31_fireflies.png", "32_fg_ground.png", "33_fg_branch_left.png",
		"34_fg_branch_right.png", "35_ui_shade_left.png", "36_ui_shade_right.png",
		"37_vignette.png", "38_grain.png"
]
static var pending_config: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_load_menu_title_font()
	theme = PixelThemeScript.create_theme()
	_apply_menu_theme()
	clip_contents = true
	castle_layer = get_node("CastleLayer")
	_create_menu_foreground_layers()
	main_panel = get_node("MainPanel")
	modal_shade = get_node("ModalShade")
	loading_overlay = get_node("LoadingOverlay")
	loading_progress = get_node("LoadingOverlay/Center/LoadingPanel/Margin/Layout/ProgressBar")
	loading_status_label = get_node("LoadingOverlay/Center/LoadingPanel/Margin/Layout/StatusLabel")
	loading_error_label = get_node("LoadingOverlay/Center/LoadingPanel/Margin/Layout/ErrorLabel")
	loading_back_button = get_node("LoadingOverlay/Center/LoadingPanel/Margin/Layout/BackButton")
	slot_panel = get_node("SlotsPanel")
	slot_panel_title = get_node("SlotsPanel/Margin/Layout/Title") as Label
	new_game_slots_panel = get_node("SlotsPanel/Margin/Layout/SlotCardsBox") as PanelContainer
	load_slots_scroll = get_node("SlotsPanel/Margin/Layout/Scroll") as ScrollContainer
	save_manager = SaveManagerScript.new()
	setup_panel = get_node("SetupPanel")
	difficulty_button = get_node("SetupPanel/Margin/Layout/OptionsScroll/Options/DifficultyRow/Difficulty") as OptionButton
	size_button = get_node("SetupPanel/Margin/Layout/OptionsScroll/Options/MapSizeRow/MapSize") as OptionButton
	waves_check = get_node("SetupPanel/Margin/Layout/OptionsScroll/Options/WavesRow/Waves") as OptionButton
	tutorial_check = get_node("SetupPanel/Margin/Layout/OptionsScroll/Options/Tutorial") as CheckButton
	fast_resources_check = get_node("SetupPanel/Margin/Layout/OptionsScroll/Options/FastResources") as CheckButton
	campaign_check = get_node("SetupPanel/Margin/Layout/OptionsScroll/Options/Campaign") as CheckButton
	_populate_setup_options()
	_apply_setup_bitmap_text()
	_create_slot_cards()
	if Engine.is_editor_hint():
		_fit_castle_layer()
		_update_castle_tint()
		_layout_dialogs()
		return

	delete_confirmation = ConfirmationDialog.new()
	delete_confirmation.name = "DeleteSlotConfirmation"
	delete_confirmation.title = "Удаление сохранения"
	delete_confirmation.ok_button_text = "Удалить"
	delete_confirmation.cancel_button_text = "Отмена"
	delete_confirmation.theme = theme
	PixelThemeScript.apply_button_skin(delete_confirmation.get_ok_button(), "red")
	PixelThemeScript.apply_button_skin(delete_confirmation.get_cancel_button(), "wood")
	delete_confirmation.confirmed.connect(_confirm_delete_slot)
	add_child(delete_confirmation)
	Sfx.music_for("menu")
	for slot in range(1, 4):
		var slot_row := get_node("SlotsPanel/Margin/Layout/Scroll/SlotRows/Slot%d" % slot)
		slot_row.get_node("LoadButton").pressed.connect(load_slot.bind(slot))
		slot_row.get_node("DeleteButton").pressed.connect(request_delete_slot.bind(slot))
	get_node("SlotsPanel/Margin/Layout/BackButton").pressed.connect(_close_dialogs)
	get_node("SetupPanel/Margin/Layout/ActionsBox/Actions/StartButton").pressed.connect(
			confirm_new_game)
	get_node("SetupPanel/Margin/Layout/ActionsBox/Actions/BackButton").pressed.connect(
			_back_to_slot_picker)
	loading_back_button.pressed.connect(_cancel_scene_loading)
	get_node(MAIN_MENU_BUTTON_PATH + "NewGameButton").pressed.connect(start_new_game)
	get_node(MAIN_MENU_BUTTON_PATH + "LoadGameButton").pressed.connect(show_slots)
	get_node(MAIN_MENU_BUTTON_PATH + "ExitButton").pressed.connect(quit_game)
	get_viewport().size_changed.connect(_layout_dialogs)
	get_viewport().size_changed.connect(_fit_castle_layer)
	_layout_dialogs()
	_fit_castle_layer()


func _populate_setup_options() -> void:
	for value in ["Обучающая", "Стандартная", "Тяжёлая", "Экстремальная"]:
		difficulty_button.add_item(value)
	for value in ["Малая", "Средняя", "Большая"]:
		size_button.add_item(value)
	for value in ["5", "7", "10", "Без лимита"]:
		waves_check.add_item(value)


func _apply_setup_bitmap_text() -> void:
	var layout_path := "SetupPanel/Margin/Layout/"
	var static_labels := {
		"Title": "lg_gold/",
		"Subtitle": "sm_gold/",
		"Intro": "sm_light/",
		"OptionsScroll/Options/DifficultyRow/Label": "sm_light/",
		"OptionsScroll/Options/MapSizeRow/Label": "sm_light/",
		"OptionsScroll/Options/WavesRow/Label": "sm_light/"
	}
	for node_path in static_labels:
		var label := get_node(layout_path + node_path) as Label
		_add_bitmap_text_overlay(label, label.text, str(static_labels[node_path]),
				HORIZONTAL_ALIGNMENT_LEFT)
	var check_buttons := [tutorial_check, fast_resources_check, campaign_check]
	for check_button in check_buttons:
		_add_bitmap_text_overlay(check_button, _bitmap_text_source(check_button),
				"sm_light/", HORIZONTAL_ALIGNMENT_LEFT, 12.0, 1.15)
	for option_button in [difficulty_button, size_button, waves_check]:
		var selected: int = option_button.selected
		var text: String = option_button.get_item_text(selected) \
				if selected >= 0 else ""
		var bitmap_label := _add_bitmap_text_overlay(option_button, text, "sm_light/",
				HORIZONTAL_ALIGNMENT_LEFT, 8.0, 1.15)
		option_button.item_selected.connect(
				_sync_option_bitmap_text.bind(option_button, bitmap_label))
	var loading_layout := "LoadingOverlay/Center/LoadingPanel/Margin/Layout/"
	var loading_title := get_node(loading_layout + "TitleLabel") as Label
	var loading_status := get_node(loading_layout + "StatusLabel") as Label
	var loading_error := get_node(loading_layout + "ErrorLabel") as Label
	_add_bitmap_text_overlay(loading_title, loading_title.text, "lg_gold/",
			HORIZONTAL_ALIGNMENT_CENTER)
	_add_bitmap_text_overlay(loading_status, loading_status.text, "sm_light/",
			HORIZONTAL_ALIGNMENT_CENTER)
	_add_bitmap_text_overlay(loading_error, loading_error.text, "sm_gold/",
			HORIZONTAL_ALIGNMENT_CENTER)
	loading_percent_label = _add_bitmap_text_overlay(loading_progress, "0%", "sm_gold/",
			HORIZONTAL_ALIGNMENT_CENTER)


func _add_bitmap_text_overlay(control: Control, text: String, style: String,
		alignment: int, padding: float = 0.0, glyph_scale: float = 1.0) -> Control:
	if control is Button:
		control.set_meta("bitmap_text_source", text)
		(control as Button).text = ""
	for color_name in ["font_color", "font_hover_color", "font_pressed_color",
			"font_disabled_color", "font_outline_color"]:
		control.add_theme_color_override(color_name, Color.TRANSPARENT)
	var bitmap_label := MenuButtonBitmapLabelScript.new()
	bitmap_label.name = "BitmapText"
	bitmap_label.configure(text, menu_title_glyphs, style, alignment, padding,
			glyph_scale)
	control.add_child(bitmap_label)
	return bitmap_label


func _bitmap_text_source(control: Control) -> String:
	var metadata_text := str(control.get_meta("bitmap_text_source", ""))
	if not metadata_text.is_empty():
		return metadata_text
	if control is Button:
		return (control as Button).text
	if control is Label:
		return (control as Label).text
	return ""


func _set_bitmap_text_overlay(control: Control, text: String, style: String,
		alignment: int, padding: float = 0.0) -> void:
	var bitmap_label := control.get_node_or_null("BitmapText") as Control
	if bitmap_label == null:
		_add_bitmap_text_overlay(control, text, style, alignment, padding)
		return
	bitmap_label.call("configure", text, menu_title_glyphs, style, alignment, padding)


func _sync_option_bitmap_text(index: int, option_button: OptionButton,
		bitmap_label: Control) -> void:
	if index < 0 or index >= option_button.item_count:
		return
	var selected_text := option_button.get_item_text(index)
	option_button.text = ""
	bitmap_label.call("configure", selected_text, menu_title_glyphs,
			"sm_light/", HORIZONTAL_ALIGNMENT_LEFT, 8.0, 1.15)


func _process(delta: float) -> void:
	sky_elapsed = fposmod(sky_elapsed + delta, DAY_CYCLE_SECONDS)
	sky_redraw_timer -= delta
	_update_castle_tint()
	if sky_redraw_timer <= 0.0:
		sky_redraw_timer = 0.04
		queue_redraw()
	if scene_loading:
		_poll_scene_loading()


func _draw() -> void:
	_draw_menu_backdrop()


func _draw_menu_backdrop() -> void:
	var viewport_size := get_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	var scale_x := viewport_size.x / MENU_SCENE_SIZE.x
	var scale_y := viewport_size.y / MENU_SCENE_SIZE.y
	var phase := sky_elapsed / DAY_CYCLE_SECONDS
	var sky_tints: Array[Color] = [
		Color(1.0, 0.7, 0.64),
		Color(0.68, 0.84, 1.0),
		Color(1.0, 0.55, 0.36),
		Color(0.25, 0.32, 0.62),
		Color(1.0, 0.7, 0.64)
	]
	var tint_position := phase * 4.0
	var tint_segment := mini(3, floori(tint_position))
	var sky_tint := sky_tints[tint_segment].lerp(
			sky_tints[tint_segment + 1], tint_position - float(tint_segment))
	var landscape_tint := _landscape_tint(phase)
	var night_strength := clampf(-sin(phase * TAU) * 1.5, 0.0, 1.0)
	var star_alpha := night_strength * 0.72
	var daylight := maxf(0.0, sin(phase * TAU))
	var twilight := clampf(1.0 - absf(sin(phase * TAU)) * 3.0, 0.0, 1.0)
	var sky_modulate := sky_tint.lerp(Color.WHITE, 0.65)

	_draw_full_menu_layer(MENU_SKY, viewport_size, sky_modulate)
	_draw_full_menu_layer(MENU_STARS, viewport_size,
			Color(1.0, 1.0, 1.0, star_alpha))
	var twinkle_alpha := star_alpha * (0.45 + 0.55 * absf(sin(sky_elapsed * 2.4)))
	_draw_full_menu_layer(MENU_TWINKLE, viewport_size,
			Color(1.0, 0.94, 0.72, twinkle_alpha))
	_draw_moon(phase, scale_x, scale_y, star_alpha)
	_draw_scrolling_menu_layer(MENU_CLOUD_3, viewport_size, sky_elapsed, 2.1,
			Color(1.0, 1.0, 1.0, 0.9), scale_x)
	_draw_scrolling_menu_layer(MENU_CLOUD_4, viewport_size, sky_elapsed, 1.2,
			Color(1.0, 1.0, 1.0, 0.82), scale_x)
	_draw_scrolling_menu_layer(MENU_CLOUD_5, viewport_size, sky_elapsed, 1.7,
			Color(1.0, 1.0, 1.0, 0.86), scale_x)
	_draw_full_menu_layer(MENU_MOUNTAINS_FAR, viewport_size, landscape_tint)
	_draw_full_menu_layer(MENU_HORIZON_GLOW, viewport_size,
			Color(1.0, 0.75, 0.58, twilight * 0.56))
	_draw_full_menu_layer(MENU_HILLS_FAR, viewport_size, landscape_tint)
	_draw_full_menu_layer(MENU_FOG_FAR, viewport_size,
			Color(1.0, 1.0, 1.0, 0.7))
	_draw_scrolling_menu_layer(MENU_BIRDS, viewport_size, sky_elapsed, 4.0,
			Color(landscape_tint.r, landscape_tint.g, landscape_tint.b,
					0.2 + daylight * 0.8), scale_x)
	_draw_full_menu_layer(MENU_HILLS_MID, viewport_size, landscape_tint)
	_draw_full_menu_layer(MENU_FOG_MID, viewport_size,
			Color(1.0, 1.0, 1.0, 0.68))
	_draw_menu_title(viewport_size)


func _load_menu_title_font() -> void:
	var file := FileAccess.open(MENU_TITLE_FONT_DATA_PATH, FileAccess.READ)
	if file == null:
		push_error("Could not open menu title font metadata: " + MENU_TITLE_FONT_DATA_PATH)
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Invalid menu title font metadata: " + MENU_TITLE_FONT_DATA_PATH)
		return
	var frames: Variant = parsed.get("frames", {})
	if typeof(frames) != TYPE_DICTIONARY:
		push_error("Menu title font metadata has no glyph frames: " + MENU_TITLE_FONT_DATA_PATH)
		return
	menu_title_glyphs = frames


func _draw_menu_title(viewport_size: Vector2) -> void:
	if menu_title_glyphs.is_empty():
		return
	var glyphs: Array[Dictionary] = []
	var text_width := 0.0
	for character in MENU_TITLE_TEXT:
		var glyph_key := MENU_TITLE_FONT_STYLE + str(character.unicode_at(0))
		var glyph_data: Variant = menu_title_glyphs.get(glyph_key)
		if typeof(glyph_data) != TYPE_DICTIONARY:
			push_error("Missing menu title font glyph: " + glyph_key)
			return
		var glyph: Dictionary = glyph_data
		glyphs.append(glyph)
		text_width += float(glyph.get("advance", 0.0))
	var scale_x := viewport_size.x / MENU_SCENE_SIZE.x
	var scale_y := viewport_size.y / MENU_SCENE_SIZE.y
	var cursor := (MENU_SCENE_SIZE.x - text_width) * 0.5
	for glyph in glyphs:
		var frame: Dictionary = glyph.get("frame", {})
		var source := Rect2(float(frame.get("x", 0)), float(frame.get("y", 0)),
				float(frame.get("w", 0)), float(frame.get("h", 0)))
		if source.size.x > 1.0 and source.size.y > 1.0:
			var top := MENU_TITLE_BASELINE_Y - float(glyph.get("ascent", 0.0)) - 1.0
			var destination := Rect2((cursor - 1.0) * scale_x, top * scale_y,
					source.size.x * scale_x, source.size.y * scale_y)
			draw_texture_rect_region(MENU_TITLE_FONT, destination, source)
		cursor += float(glyph.get("advance", 0.0))


func _landscape_tint(phase: float) -> Color:
	var daylight := maxf(0.0, sin(phase * TAU))
	var twilight := clampf(1.0 - absf(sin(phase * TAU)) * 3.0, 0.0, 1.0)
	return Color(0.46, 0.53, 0.73).lerp(
			Color(1.0, 0.98, 0.88), daylight).lerp(
			Color(1.0, 0.58, 0.43), twilight * 0.72)


func _fit_castle_layer() -> void:
	if castle_layer == null:
		return
	var viewport_size := get_viewport_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	castle_layer.scale = viewport_size / MENU_SCENE_SIZE
	var castle_offset := MENU_SCENE_SIZE * (1.0 - MENU_CASTLE_ZOOM) * 0.5 \
			+ Vector2(40.0, 0.0)
	var castle_artwork := castle_layer.get_node_or_null("CastleArtwork") as Node2D
	if castle_artwork != null:
		castle_artwork.position = castle_offset
		castle_artwork.scale = Vector2.ONE * MENU_CASTLE_ZOOM
	for layer_name in ["17_castle_glow_ADD", "18_castle_flags"]:
		var castle_layer_sprite := castle_layer.get_node_or_null(layer_name) as Sprite2D
		if castle_layer_sprite != null:
			castle_layer_sprite.position = castle_offset
			castle_layer_sprite.scale = Vector2.ONE * MENU_LAYER_SCALE * MENU_CASTLE_ZOOM


func _update_castle_tint() -> void:
	if castle_layer != null:
		castle_layer.modulate = _landscape_tint(sky_elapsed / DAY_CYCLE_SECONDS)
		var castle_glow := castle_layer.get_node_or_null(
				"17_castle_glow_ADD") as Sprite2D
		if castle_glow != null:
			castle_glow.modulate.a = 0.72 + 0.18 * sin(sky_elapsed * 2.2)


func _create_menu_foreground_layers() -> void:
	if castle_layer.get_node_or_null("17_castle_glow_ADD") != null:
		return
	for file_name in MENU_FOREGROUND_LAYER_FILES:
		var texture_path: String = MENU_LAYER_ROOT + "/" + str(file_name)
		var texture := load(texture_path) as Texture2D
		if texture == null:
			push_error("Could not load menu background layer: " + texture_path)
			continue
		var sprite := Sprite2D.new()
		sprite.name = file_name.get_basename()
		sprite.centered = false
		sprite.scale = Vector2.ONE * MENU_LAYER_SCALE
		sprite.texture = texture
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		if file_name.ends_with("_ADD.png"):
			var material := CanvasItemMaterial.new()
			material.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
			sprite.material = material
		castle_layer.add_child(sprite)


func _draw_full_menu_layer(texture: Texture2D, viewport_size: Vector2,
		modulate: Color) -> void:
	draw_texture_rect(texture, Rect2(Vector2.ZERO, viewport_size), false, modulate)


func _draw_scrolling_menu_layer(texture: Texture2D, viewport_size: Vector2,
		elapsed: float, speed: float, modulate: Color, scale_x: float) -> void:
	var offset := fposmod(elapsed * speed, MENU_SCENE_SIZE.x)
	for copy_index in 2:
		var left := (float(copy_index) * MENU_SCENE_SIZE.x - offset) * scale_x
		draw_texture_rect(texture,
				Rect2(left, 0.0, viewport_size.x, viewport_size.y), false, modulate)


func _draw_moon(phase: float, scale_x: float, scale_y: float,
		star_alpha: float) -> void:
	if phase < 0.5 or star_alpha <= 0.01:
		return
	var night_progress := (phase - 0.5) * 2.0
	var moon_position := Vector2(26.0 + night_progress * 318.0,
			46.0 - sin(night_progress * PI) * 31.0)
	var moon_alpha := clampf(star_alpha * 1.7, 0.0, 1.0)
	var moon_size := MENU_MOON_REGION.size * MENU_LAYER_SCALE * 0.42
	var moon_rect := Rect2(
			moon_position.x * scale_x, moon_position.y * scale_y,
			moon_size.x * scale_x, moon_size.y * scale_y)
	draw_texture_rect_region(MENU_MOON, moon_rect, MENU_MOON_REGION,
			Color(1.0, 1.0, 0.91, moon_alpha))


func _apply_menu_theme() -> void:
	for control_type in ["Button", "OptionButton"]:
		for state in ["normal", "hover", "pressed", "disabled"]:
			theme.set_stylebox(state, control_type,
					PixelThemeScript.panel_style(&"game_buttons",
							"blank/rect/brown/%s" % state))
		theme.set_stylebox("focus", control_type,
				PixelThemeScript.panel_style(&"game_buttons",
						"blank/rect/brown/hover"))
		theme.set_color("font_color", control_type, Color.WHITE)
		theme.set_color("font_hover_color", control_type, Color.WHITE)
		theme.set_color("font_pressed_color", control_type, Color.WHITE)
		theme.set_color("font_disabled_color", control_type, Color.WHITE)
	theme.set_color("font_color", "Button", Color.WHITE)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_pressed_color", "Button", Color.WHITE)
	theme.set_color("font_color", "Label", Color(1.0, 0.95, 0.84))
	theme.set_color("font_color", "CheckButton", Color.WHITE)
	theme.set_color("font_hover_color", "CheckButton", Color.WHITE)
	theme.set_color("font_pressed_color", "CheckButton", Color.WHITE)
	theme.set_color("font_disabled_color", "CheckButton", Color.WHITE)
	var slot_cards_panel := get_node(
		"SlotsPanel/Margin/Layout/SlotCardsBox") as PanelContainer
	slot_cards_panel.add_theme_stylebox_override("panel",
		PixelThemeScript.panel_style(&"ui", "panel/minimap_frame"))
	var main_menu_button_skins := {
		"NewGameButton": "green",
		"LoadGameButton": "wood",
		"ExitButton": "red"
	}
	for button_name in main_menu_button_skins:
		var button := get_node(MAIN_MENU_BUTTON_PATH + button_name) as Button
		_apply_colored_button_skin(button, str(main_menu_button_skins[button_name]))
		_apply_bitmap_button_font(button)
	var setup_button_skins := {"StartButton": "green", "BackButton": "wood"}
	for button_name in setup_button_skins:
		var button := get_node(
				"SetupPanel/Margin/Layout/ActionsBox/Actions/" + button_name) as Button
		_apply_colored_button_skin(button, str(setup_button_skins[button_name]))
		_apply_bitmap_button_font(button)
	var loading_back_button := get_node(
			"LoadingOverlay/Center/LoadingPanel/Margin/Layout/BackButton") as Button
	_apply_colored_button_skin(loading_back_button, "wood")
	_apply_bitmap_button_font(loading_back_button)
	var slots_back_button := get_node(
			"SlotsPanel/Margin/Layout/BackButton") as Button
	_apply_colored_button_skin(slots_back_button, "wood")
	_apply_bitmap_button_font(slots_back_button)
	var setup_control_skins := {
		"DifficultyRow/Difficulty": "green",
		"MapSizeRow/MapSize": "wood",
		"WavesRow/Waves": "red",
		"Tutorial": "green",
		"FastResources": "wood",
		"Campaign": "red"
	}
	for control_path in setup_control_skins:
		var control := get_node(
				"SetupPanel/Margin/Layout/OptionsScroll/Options/" + control_path) as Control
		var skin: String = setup_control_skins[control_path]
		_apply_colored_button_skin(control, skin)
		if control is CheckButton:
			control.add_theme_stylebox_override("hover_pressed",
					PixelThemeScript.panel_style(&"ui", "button/%s/pressed" % skin))
	for slot in range(1, 4):
		var slot_row := get_node("SlotsPanel/Margin/Layout/Scroll/SlotRows/Slot%d" % slot)
		_apply_colored_button_skin(slot_row.get_node("LoadButton") as Button, "wood")
		_apply_colored_button_skin(slot_row.get_node("DeleteButton") as Button, "red")


func _apply_colored_button_skin(button: Control, skin: String) -> void:
	PixelThemeScript.apply_button_skin(button, skin)


func _apply_bitmap_button_font(button: Button) -> void:
	_add_bitmap_text_overlay(button, _bitmap_text_source(button), "sm_light/",
			HORIZONTAL_ALIGNMENT_CENTER, 0.0, 1.15)


func _create_slot_cards() -> void:
	var cards := get_node("SlotsPanel/Margin/Layout/SlotCardsBox/SlotCards") as HBoxContainer
	var card_skins := ["green", "wood", "red"]
	for slot in range(1, 4):
		var card_container := VBoxContainer.new()
		card_container.name = "SlotCard%d" % slot
		card_container.custom_minimum_size = Vector2(112.0, 180.0)
		card_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card_container.add_theme_constant_override("separation", 4)

		var card := Button.new()
		card.name = "Slot%d" % slot
		card.custom_minimum_size = Vector2(112.0, 144.0)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		card.focus_mode = Control.FOCUS_ALL
		_apply_colored_button_skin(card, card_skins[slot - 1])

		var content := VBoxContainer.new()
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.alignment = BoxContainer.ALIGNMENT_CENTER
		content.add_theme_constant_override("separation", 2)
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var shield := TextureRect.new()
		shield.custom_minimum_size = Vector2(74.0, 88.0)
		shield.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		shield.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		shield.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		shield.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var plus_label := Label.new()
		plus_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		plus_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		plus_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		plus_label.add_theme_font_size_override("font_size", 30)
		plus_label.add_theme_color_override("font_color", Color.WHITE)
		plus_label.add_theme_color_override("font_outline_color", Color(0.06, 0.04, 0.02))
		plus_label.add_theme_constant_override("outline_size", 3)
		plus_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		shield.add_child(plus_label)

		var status := Label.new()
		status.custom_minimum_size = Vector2(0.0, 20.0)
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		status.add_theme_font_size_override("font_size", 14)
		status.mouse_filter = Control.MOUSE_FILTER_IGNORE

		content.add_child(shield)
		content.add_child(status)
		card.add_child(content)
		card_container.add_child(card)

		var delete_button := Button.new()
		delete_button.name = "DeleteSlot%d" % slot
		delete_button.text = "Удалить"
		delete_button.custom_minimum_size = Vector2(0.0, 32.0)
		delete_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		delete_button.focus_mode = Control.FOCUS_ALL
		_apply_colored_button_skin(delete_button, "red")
		if not Engine.is_editor_hint():
			delete_button.pressed.connect(request_delete_slot.bind(slot))
		card_container.add_child(delete_button)
		cards.add_child(card_container)
		slot_card_buttons.append(card)
		slot_card_delete_buttons.append(delete_button)
		slot_card_shields.append(shield)
		slot_card_plus_labels.append(plus_label)
		slot_card_status_labels.append(status)
		if not Engine.is_editor_hint():
			card.pressed.connect(_on_new_game_slot_pressed.bind(slot))


func _refresh_slot_cards() -> void:
	for index in range(slot_card_buttons.size()):
		var slot := index + 1
		var occupied := save_manager.has_save(slot)
		slot_card_buttons[index].disabled = occupied
		slot_card_delete_buttons[index].disabled = not occupied
		slot_card_buttons[index].tooltip_text = (
				"Удалить сохранение из слота %d" % slot
				if occupied else "Создать новую игру в слоте %d" % slot)
		var shield_color := "black" if occupied else "brown"
		var shield_state := "disabled" if occupied else "normal"
		slot_card_shields[index].texture = PixelThemeScript.frame_texture(
				&"game_buttons",
				"blank/shield/%s/%s" % [shield_color, shield_state])
		slot_card_plus_labels[index].text = "ЗАНЯТ" if occupied else "+"
		slot_card_plus_labels[index].add_theme_font_size_override(
				"font_size", 11 if occupied else 30)
		slot_card_plus_labels[index].add_theme_color_override("font_color", Color.WHITE)
		slot_card_status_labels[index].text = "Слот %d" % slot


func _refresh_load_slots() -> void:
	for slot in range(1, 4):
		var slot_row := get_node("SlotsPanel/Margin/Layout/Scroll/SlotRows/Slot%d" % slot)
		var occupied := save_manager.has_save(slot)
		var load_button := slot_row.get_node("LoadButton") as Button
		load_button.text = "Загрузить слот %d" % slot if occupied else "Пустой слот %d" % slot
		load_button.disabled = not occupied
		var delete_button := slot_row.get_node("DeleteButton") as Button
		delete_button.disabled = not occupied


func _on_new_game_slot_pressed(slot: int) -> void:
	if save_manager.has_save(slot):
		_refresh_slot_cards()
		return
	selected_new_game_slot = slot
	Sfx.play("ui_open_panel")
	_show_dialog(setup_panel)


func _back_to_slot_picker() -> void:
	Sfx.play("ui_close_panel")
	slot_panel_title.text = "Выберите слот игры"
	new_game_slots_panel.visible = true
	load_slots_scroll.visible = false
	_refresh_slot_cards()
	_show_dialog(slot_panel)


func _layout_dialogs() -> void:
	var viewport_size := get_viewport_rect().size
	var available_width := maxf(1.0, viewport_size.x - 32.0)
	var available_height := maxf(1.0, viewport_size.y - 32.0)
	var main_size := Vector2(minf(470.0, maxf(1.0, viewport_size.x - 48.0)),
			minf(560.0, maxf(1.0, viewport_size.y - 32.0)))
	main_panel.custom_minimum_size = main_size
	main_panel.size = main_size
	var buttons_center_y := minf(viewport_size.y * 0.73, viewport_size.y - 90.0)
	main_panel.position = Vector2(
			maxf(0.0, (viewport_size.x - main_size.x) * 0.5),
			maxf(0.0, buttons_center_y - 146.0))
	var slot_size := Vector2(
			minf(460.0, available_width), minf(360.0, available_height))
	slot_panel.custom_minimum_size = slot_size
	slot_panel.size = slot_size
	slot_panel.position = Vector2(
			maxf(16.0, (viewport_size.x - slot_panel.size.x) * 0.5),
			maxf(16.0, (viewport_size.y - slot_panel.size.y) * 0.5))
	var side_margin := clampf(viewport_size.x * 0.025, 16.0, 32.0)
	var setup_width := minf(480.0, maxf(300.0, viewport_size.x * 0.38))
	var setup_height := minf(640.0, maxf(1.0, viewport_size.y - side_margin * 2.0))
	setup_width = minf(setup_width, maxf(1.0, viewport_size.x - side_margin * 2.0))
	var setup_size := Vector2(setup_width, setup_height)
	setup_panel.custom_minimum_size = setup_size
	setup_panel.size = setup_size
	setup_panel.position = Vector2(
			side_margin, maxf(12.0, (viewport_size.y - setup_panel.size.y) * 0.5))
	var loading_panel := get_node(
			"LoadingOverlay/Center/LoadingPanel") as PanelContainer
	loading_panel.custom_minimum_size = Vector2(minf(620.0, available_width), 154.0)
	loading_panel.size = loading_panel.custom_minimum_size


func add_menu_button(parent: Container, text: String, callback: Callable,
		primary: bool = false) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 56 if primary else 50)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 20 if primary else 18)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if primary:
		button.add_theme_color_override("font_color", Color.WHITE)
		button.add_theme_color_override("font_hover_color", Color.WHITE)
		button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.pressed.connect(callback)
	parent.add_child(button)


func start_new_game() -> void:
	Sfx.play("ui_open_panel")
	slot_panel_title.text = "Выберите слот игры"
	new_game_slots_panel.visible = true
	load_slots_scroll.visible = false
	_refresh_slot_cards()
	_show_dialog(slot_panel)


func _show_dialog(dialog: PanelContainer) -> void:
	main_panel.visible = false
	modal_shade.visible = dialog != setup_panel
	slot_panel.visible = dialog == slot_panel
	setup_panel.visible = dialog == setup_panel


func _close_dialogs() -> void:
	Sfx.play("ui_close_panel")
	modal_shade.visible = false
	slot_panel.visible = false
	setup_panel.visible = false
	main_panel.visible = true


func confirm_new_game() -> void:
	if save_manager.has_save(selected_new_game_slot):
		push_warning("Cannot start a new game in occupied slot %d." % selected_new_game_slot)
		start_new_game()
		return
	pending_config = {
		"difficulty": difficulty_button.selected,
		"map_size": size_button.selected,
		"save_slot": selected_new_game_slot,
		"wave_count": [5, 7, 10, 0][waves_check.selected],
		"tutorial": tutorial_check.button_pressed,
		"fast_resources": fast_resources_check.button_pressed,
		"campaign_mode": campaign_check.button_pressed
	}
	pending_slot_load = 0
	_begin_scene_loading()


func _begin_scene_loading() -> void:
	scene_loading = true
	scene_load_finishing = false
	main_panel.visible = false
	slot_panel.visible = false
	setup_panel.visible = false
	modal_shade.visible = false
	get_node("LoadingOverlay/Shade").visible = false
	loading_progress.value = 0.0
	loading_progress.visible = true
	_update_loading_percent_text()
	loading_status_label.text = "Загружаем ресурсы и готовим поле боя..."
	_set_bitmap_text_overlay(loading_status_label, loading_status_label.text,
			"sm_light/", HORIZONTAL_ALIGNMENT_CENTER)
	loading_status_label.visible = true
	loading_error_label.visible = false
	loading_back_button.visible = false
	loading_overlay.visible = true
	var error := ResourceLoader.load_threaded_request(MAIN_SCENE_PATH)
	if error != OK:
		_show_scene_loading_error(
				"Не удалось начать загрузку игры (код %d)." % error)


func _poll_scene_loading() -> void:
	var progress: Array = []
	var status := ResourceLoader.load_threaded_get_status(MAIN_SCENE_PATH, progress)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		if not progress.is_empty():
			loading_progress.value = clampf(float(progress[0]) * 100.0, 0.0, 100.0)
			_update_loading_percent_text()
	elif status == ResourceLoader.THREAD_LOAD_LOADED:
		loading_progress.value = 100.0
		_update_loading_percent_text()
		if not scene_load_finishing:
			scene_load_finishing = true
			call_deferred("_finish_scene_loading")
	else:
		_show_scene_loading_error(
				"Не удалось загрузить игру (статус %d)." % status)


func _finish_scene_loading() -> void:
	await get_tree().process_frame
	if not scene_loading or not is_inside_tree():
		return
	var game_scene := ResourceLoader.load_threaded_get(MAIN_SCENE_PATH) as PackedScene
	if game_scene == null:
		_show_scene_loading_error("Файл игры загружен, но не является сценой.")
		return
	scene_loading = false
	if pending_slot_load > 0:
		var game := game_scene.instantiate()
		if game == null:
			_show_scene_loading_error("Не удалось создать игру из загруженной сцены.")
			return
		game.call_deferred("load_slot", pending_slot_load)
		pending_slot_load = 0
		get_tree().root.add_child(game)
		get_tree().current_scene.queue_free()
		get_tree().current_scene = game
		return
	var error := get_tree().change_scene_to_packed(game_scene)
	if error != OK:
		_show_scene_loading_error("Не удалось открыть игру (код %d)." % error)


func _show_scene_loading_error(message: String) -> void:
	scene_loading = false
	scene_load_finishing = false
	pending_slot_load = 0
	pending_config.clear()
	loading_status_label.visible = false
	loading_error_label.text = message
	_set_bitmap_text_overlay(loading_error_label, message, "sm_gold/",
			HORIZONTAL_ALIGNMENT_CENTER)
	loading_error_label.visible = true
	loading_progress.visible = false
	loading_back_button.visible = true
	push_error(message)


func _update_loading_percent_text() -> void:
	if loading_percent_label == null:
		return
	loading_percent_label.call("configure", "%d%%" % roundi(loading_progress.value),
			menu_title_glyphs, "sm_gold/", HORIZONTAL_ALIGNMENT_CENTER)


func _cancel_scene_loading() -> void:
	scene_loading = false
	scene_load_finishing = false
	pending_slot_load = 0
	pending_config.clear()
	loading_overlay.visible = false
	_close_dialogs()


func show_slots() -> void:
	Sfx.play("ui_open_panel")
	slot_panel_title.text = "Слоты сохранения"
	new_game_slots_panel.visible = false
	load_slots_scroll.visible = true
	_refresh_load_slots()
	_show_dialog(slot_panel)


func load_slot(slot: int) -> void:
	if save_manager.load_game(slot).is_empty():
		return
	pending_config.clear()
	pending_slot_load = slot
	_begin_scene_loading()


func delete_slot(slot: int) -> void:
	if not save_manager.delete_game(slot):
		push_warning("Could not delete save slot %d." % slot)
	_refresh_slot_cards()
	_refresh_load_slots()


func request_delete_slot(slot: int) -> void:
	if not save_manager.has_save(slot):
		return
	pending_delete_slot = slot
	delete_confirmation.dialog_text = \
			"Удалить сохранение из слота %d? Это действие нельзя отменить." % slot
	delete_confirmation.popup_centered()


func _confirm_delete_slot() -> void:
	var slot := pending_delete_slot
	pending_delete_slot = 0
	delete_confirmation.hide()
	if slot > 0:
		delete_slot(slot)


func quit_game() -> void:
	get_tree().quit()
