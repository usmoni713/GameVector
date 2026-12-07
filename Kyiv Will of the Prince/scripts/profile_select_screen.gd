extends Control

signal cancelled
signal profile_started(slot: int, profile_name: String)
signal settings_requested
signal feedback_requested
signal exit_requested

const PixelThemeScript = preload("res://scripts/pixel_art_theme.gd")
const BitmapLabelScript = preload("res://scripts/menu_button_bitmap_label.gd")
const PROFILE_CONFIG_PATH := "user://profiles.cfg"
const PROFILE_DESCRIPTION := "в начале: ни славы, ни преимуществ, открыт размер I"
const SHIELD_ASPECT_RATIO := 30.0 / 36.0
const NAME_PATTERN := "^[\\p{L}\\p{N}][\\p{L}\\p{N} _'-]{0,23}$"

var _profiles: Array[String] = ["", "", ""]
var _validation_messages: Array[String] = ["", "", ""]
var _font_glyphs: Dictionary = {}
var _name_regex := RegEx.new()
var _selected_profile := 0
var _card_backgrounds: Array[TextureRect] = []
var _active_views: Array[Control] = []
var _inactive_views: Array[Control] = []
var _name_edits: Array[LineEdit] = []
var _validation_labels: Array[Label] = []
var _start_buttons: Array[Button] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_STOP
	var regex_error := _name_regex.compile(NAME_PATTERN)
	if regex_error != OK:
		push_error("Could not compile profile-name validation pattern.")
	_load_profiles()
	_load_font_glyphs()
	_build_interface()
	_refresh_cards()


func get_active_profile_data() -> Dictionary:
	var name := _profiles[_selected_profile].strip_edges()
	if is_instance_valid(_name_edits[_selected_profile]):
		name = _name_edits[_selected_profile].text.strip_edges()
	return {"slot": _selected_profile + 1, "name": name, "is_valid": _is_valid_profile_name(name)}


func show_profile_error(message: String) -> void:
	_validation_messages[_selected_profile] = message
	_refresh_validation(_selected_profile)


func clear_profile_error() -> void:
	_validation_messages[_selected_profile] = ""
	_refresh_validation(_selected_profile)


func save_active_profile() -> bool:
	var profile_data := get_active_profile_data()
	if not bool(profile_data["is_valid"]):
		return false
	_profiles[_selected_profile] = str(profile_data["name"])
	if not _save_profiles():
		_validation_messages[_selected_profile] = "Не удалось сохранить профиль."
		_refresh_validation(_selected_profile)
		return false
	return true


func _build_interface() -> void:
	var safe_area := MarginContainer.new()
	safe_area.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	safe_area.add_theme_constant_override("margin_left", 24)
	safe_area.add_theme_constant_override("margin_top", 20)
	safe_area.add_theme_constant_override("margin_right", 24)
	safe_area.add_theme_constant_override("margin_bottom", 40)
	add_child(safe_area)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	safe_area.add_child(layout)

	var logo_box := VBoxContainer.new()
	logo_box.custom_minimum_size.y = 84
	logo_box.add_theme_constant_override("separation", 0)
	logo_box.alignment = BoxContainer.ALIGNMENT_CENTER
	layout.add_child(logo_box)
	_add_wordmark(logo_box)

	var section_title := _make_bitmap_label("ВЫБЕРИТЕ ПРОФИЛЬ", "sm_light/", 1.35, 22.0)
	section_title.modulate = Color(0.22, 0.17, 0.12)
	layout.add_child(section_title)

	var cards_scroll := ScrollContainer.new()
	cards_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cards_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	cards_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(cards_scroll)

	var cards_center := CenterContainer.new()
	cards_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cards_scroll.add_child(cards_center)

	var cards_row := HBoxContainer.new()
	cards_row.custom_minimum_size.x = 920
	cards_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	cards_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cards_row.add_theme_constant_override("separation", 14)
	cards_center.add_child(cards_row)
	for index in range(3):
		cards_row.add_child(_build_profile_card(index))

	var footer := HBoxContainer.new()
	footer.custom_minimum_size.y = 42
	footer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_theme_constant_override("separation", 10)
	layout.add_child(footer)
	_build_footer_buttons(footer)

	var version := Label.new()
	version.text = "v1189"
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	version.add_theme_font_size_override("font_size", 11)
	version.add_theme_color_override("font_color", Color(0.9, 0.84, 0.7))
	version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	version.offset_left = -72
	version.offset_top = -27
	version.offset_right = -12
	version.offset_bottom = -8
	add_child(version)


func _add_wordmark(parent: VBoxContainer) -> void:
	var wordmark := HBoxContainer.new()
	wordmark.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wordmark.alignment = BoxContainer.ALIGNMENT_CENTER
	wordmark.add_theme_constant_override("separation", 0)
	parent.add_child(wordmark)

	var first_letter := _make_bitmap_label("A", "lg_light/", 2.2, 48.0)
	first_letter.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	first_letter.modulate = Color(0.68, 0.17, 0.12)
	wordmark.add_child(first_letter)
	var remaining_letters := _make_bitmap_label("ldmark", "lg_light/", 2.2, 48.0)
	remaining_letters.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	remaining_letters.modulate = Color(0.16, 0.12, 0.09)
	wordmark.add_child(remaining_letters)

	var subtitle := _make_bitmap_label("CALLS FOR AID", "sm_light/", 1.05, 20.0)
	subtitle.modulate = Color(0.26, 0.20, 0.15)
	parent.add_child(subtitle)


func _build_profile_card(index: int) -> AspectRatioContainer:
	var aspect := AspectRatioContainer.new()
	aspect.ratio = SHIELD_ASPECT_RATIO
	aspect.stretch_mode = AspectRatioContainer.STRETCH_FIT
	aspect.custom_minimum_size = Vector2(200, 240)
	aspect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	aspect.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var card := Control.new()
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	aspect.add_child(card)

	var background := TextureRect.new()
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	background.texture = PixelThemeScript.frame_texture(
		&"game_buttons", "blank/shield/brown/normal"
	)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(background)
	_card_backgrounds.append(background)

	var safe_area := MarginContainer.new()
	safe_area.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.add_child(safe_area)
	card.resized.connect(_update_card_safe_area.bind(card, safe_area))

	var card_layout := VBoxContainer.new()
	card_layout.add_theme_constant_override("separation", 5)
	safe_area.add_child(card_layout)

	var active_view := _build_active_profile_view(index)
	var inactive_view := _build_inactive_profile_view(index)
	card_layout.add_child(active_view)
	card_layout.add_child(inactive_view)
	_active_views.append(active_view)
	_inactive_views.append(inactive_view)
	return aspect


func _build_active_profile_view(index: int) -> Control:
	var view := VBoxContainer.new()
	view.add_theme_constant_override("separation", 5)

	var title := _make_bitmap_label("Новый профиль", "sm_light/", 1.15, 22.0)
	title.modulate = Color(0.19, 0.13, 0.09)
	view.add_child(title)

	var name_caption := Label.new()
	name_caption.text = "имя"
	name_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_caption.add_theme_font_size_override("font_size", 12)
	name_caption.add_theme_color_override("font_color", Color(0.32, 0.24, 0.17))
	view.add_child(name_caption)

	var name_edit := LineEdit.new()
	name_edit.custom_minimum_size.y = 34
	name_edit.max_length = 24
	name_edit.placeholder_text = "Введите имя"
	name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_edit.add_theme_stylebox_override(
		"normal", PixelThemeScript.panel_style(&"ui", "button/parch/normal")
	)
	name_edit.add_theme_stylebox_override(
		"focus", PixelThemeScript.panel_style(&"ui", "button/parch/hover")
	)
	name_edit.add_theme_color_override("font_color", Color(0.18, 0.13, 0.09))
	name_edit.add_theme_color_override("font_placeholder_color", Color(0.43, 0.35, 0.27))
	name_edit.text = _profiles[index]
	name_edit.text_changed.connect(_on_profile_name_changed.bind(index))
	view.add_child(name_edit)
	_name_edits.append(name_edit)

	var validation_label := Label.new()
	validation_label.custom_minimum_size.y = 26
	validation_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	validation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	validation_label.add_theme_font_size_override("font_size", 10)
	validation_label.add_theme_color_override("font_color", Color(0.62, 0.16, 0.12))
	view.add_child(validation_label)
	_validation_labels.append(validation_label)

	var description := Label.new()
	description.text = PROFILE_DESCRIPTION
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_font_size_override("font_size", 11)
	description.add_theme_color_override("font_color", Color(0.32, 0.25, 0.18))
	view.add_child(description)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.add_child(spacer)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 5)
	view.add_child(actions)

	var cancel_button := _make_button("Отмена", "stone")
	cancel_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_button.pressed.connect(func() -> void: cancelled.emit())
	actions.add_child(cancel_button)

	var start_button := _make_button("Начать", "parch")
	start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start_button.pressed.connect(_start_selected_profile.bind(index))
	actions.add_child(start_button)
	_start_buttons.append(start_button)
	return view


func _build_inactive_profile_view(index: int) -> Control:
	var view := VBoxContainer.new()
	view.add_theme_constant_override("separation", 8)

	var title := _make_bitmap_label("Профиль %d" % (index + 1), "sm_light/", 1.15, 22.0)
	title.modulate = Color(0.19, 0.13, 0.09)
	view.add_child(title)

	var status := Label.new()
	status.name = "ProfileStatus"
	status.text = "пусто"
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_font_size_override("font_size", 12)
	status.add_theme_color_override("font_color", Color(0.38, 0.29, 0.20))
	view.add_child(status)

	var description := Label.new()
	description.text = PROFILE_DESCRIPTION
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_font_size_override("font_size", 11)
	description.add_theme_color_override("font_color", Color(0.35, 0.27, 0.19))
	view.add_child(description)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.add_child(spacer)

	var new_profile_button := _make_button("Новый профиль", "parch")
	new_profile_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_profile_button.pressed.connect(_select_profile.bind(index))
	view.add_child(new_profile_button)
	return view


func _build_footer_buttons(parent: HBoxContainer) -> void:
	var ratings := _make_button("Рейтинги", "stone", "icon/lock")
	ratings.custom_minimum_size.x = 124
	ratings.disabled = true
	parent.add_child(ratings)

	var feedback := _make_button("Отзыв", "stone", "icon/scroll")
	feedback.custom_minimum_size.x = 108
	feedback.pressed.connect(func() -> void: feedback_requested.emit())
	parent.add_child(feedback)

	var settings := _make_button("Настройки", "stone", "icon/settings")
	settings.custom_minimum_size.x = 138
	settings.pressed.connect(func() -> void: settings_requested.emit())
	parent.add_child(settings)

	var exit := _make_button("Выйти из игры", "stone", "icon/exit")
	exit.custom_minimum_size.x = 156
	exit.pressed.connect(func() -> void: exit_requested.emit())
	parent.add_child(exit)


func _make_button(text: String, skin: String, icon_frame: String = "") -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 36)
	button.add_theme_constant_override("h_separation", 5)
	button.add_theme_font_size_override("font_size", 13)
	button.add_theme_color_override("font_color", Color(0.20, 0.15, 0.11))
	button.add_theme_color_override("font_hover_color", Color(0.11, 0.08, 0.06))
	button.add_theme_color_override("font_pressed_color", Color(0.08, 0.06, 0.04))
	button.add_theme_color_override("font_disabled_color", Color(0.52, 0.48, 0.41))
	for state in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(
			state, PixelThemeScript.panel_style(&"ui", "button/%s/%s" % [skin, state])
		)
	button.add_theme_stylebox_override(
		"focus", PixelThemeScript.panel_style(&"ui", "button/%s/hover" % skin)
	)
	if not icon_frame.is_empty():
		button.icon = PixelThemeScript.frame_texture(&"icons", icon_frame)
		button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.expand_icon = true
	return button


func _make_bitmap_label(
	text: String, style: String, scale: float, minimum_height: float
) -> Control:
	var label = BitmapLabelScript.new()
	var width := _bitmap_text_width(text, style, scale)
	label.custom_minimum_size = Vector2(width, minimum_height)
	label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	label.configure(text, _font_glyphs, style, HORIZONTAL_ALIGNMENT_CENTER, 0.0, scale)
	return label


func _bitmap_text_width(text: String, style: String, scale: float) -> float:
	var width := 0.0
	for character in text:
		var glyph_key := style + str(character.unicode_at(0))
		var glyph: Variant = _font_glyphs.get(glyph_key)
		if typeof(glyph) != TYPE_DICTIONARY:
			push_error("Missing profile-screen font glyph: " + glyph_key)
			return 0.0
		width += float(glyph.get("advance", 0.0)) * scale
	return width


func _update_card_safe_area(card: Control, safe_area: MarginContainer) -> void:
	var card_size := card.size
	safe_area.add_theme_constant_override("margin_left", roundi(card_size.x * 0.17))
	safe_area.add_theme_constant_override("margin_right", roundi(card_size.x * 0.17))
	safe_area.add_theme_constant_override("margin_top", roundi(card_size.y * 0.13))
	safe_area.add_theme_constant_override("margin_bottom", roundi(card_size.y * 0.20))


func _select_profile(index: int) -> void:
	if index < 0 or index >= _profiles.size():
		push_error("Invalid profile slot selected: %d" % index)
		return
	_selected_profile = index
	_validation_messages[index] = ""
	_refresh_cards()
	_name_edits[index].call_deferred("grab_focus")


func _start_selected_profile(index: int) -> void:
	if index != _selected_profile:
		push_error("Attempted to start an inactive profile slot.")
		return
	var profile_name := _name_edits[index].text.strip_edges()
	if not _is_valid_profile_name(profile_name):
		_validation_messages[index] = ("Введите 2–24 символа: буквы, цифры, пробел, дефис или апостроф.")
		_refresh_validation(index)
		return
	_validation_messages[index] = ""
	if not save_active_profile():
		return
	profile_started.emit(index + 1, profile_name)


func _on_profile_name_changed(value: String, index: int) -> void:
	_profiles[index] = value
	if value.strip_edges().is_empty() or _is_valid_profile_name(value):
		_validation_messages[index] = ""
	else:
		_validation_messages[index] = ("Имя: 2–24 символа; буквы, цифры, пробел, дефис или апостроф.")
	_refresh_validation(index)


func _refresh_cards() -> void:
	for index in range(_profiles.size()):
		var active := index == _selected_profile
		_active_views[index].visible = active
		_inactive_views[index].visible = not active
		if active:
			_card_backgrounds[index].modulate = Color(1.0, 0.98, 0.9, 1.0)
		else:
			_card_backgrounds[index].modulate = Color(0.66, 0.61, 0.53, 0.95)
		if not active:
			var status := _inactive_views[index].get_node("ProfileStatus") as Label
			status.text = _profiles[index] if not _profiles[index].is_empty() else "пусто"
		_refresh_validation(index)


func _refresh_validation(index: int) -> void:
	var active := index == _selected_profile
	_validation_labels[index].text = _validation_messages[index]
	_start_buttons[index].disabled = (
		not active or not _is_valid_profile_name(_name_edits[index].text)
	)


func _is_valid_profile_name(value: String) -> bool:
	var normalized := value.strip_edges()
	if normalized.length() < 2 or normalized.length() > 24:
		return false
	return _name_regex.search(normalized) != null


func _load_profiles() -> void:
	var config := ConfigFile.new()
	var error := config.load(PROFILE_CONFIG_PATH)
	if error == ERR_FILE_NOT_FOUND:
		return
	if error != OK:
		push_error("Could not load profile data (%d)." % error)
		return
	for index in range(_profiles.size()):
		_profiles[index] = str(config.get_value("profiles", str(index + 1), ""))


func _save_profiles() -> bool:
	var config := ConfigFile.new()
	var load_error := config.load(PROFILE_CONFIG_PATH)
	if load_error != OK and load_error != ERR_FILE_NOT_FOUND:
		push_error("Could not read profile data before saving (%d)." % load_error)
		return false
	config.set_value("profiles", str(_selected_profile + 1), _profiles[_selected_profile])
	var error := config.save(PROFILE_CONFIG_PATH)
	if error != OK:
		push_error("Could not save profile data (%d)." % error)
		return false
	return true


func _load_font_glyphs() -> void:
	var path := "res://assets_improved/pixel_kit_v3/atlases/font_medieval.json"
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Could not open profile-screen bitmap font data: " + path)
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Invalid profile-screen bitmap font JSON: " + path)
		return
	var frames: Variant = parsed.get("frames", {})
	if typeof(frames) != TYPE_DICTIONARY:
		push_error("Missing bitmap font frames in: " + path)
		return
	_font_glyphs = frames
