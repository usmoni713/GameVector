extends Control

signal cancelled
signal profile_started(slot: int, profile_name: String)
signal profile_continue_requested(slot: int, profile_name: String)
signal settings_requested
signal feedback_requested
signal exit_requested

const PixelThemeScript = preload("res://scripts/pixel_art_theme.gd")
const SaveManagerScript = preload("res://scripts/save_manager.gd")
const PROFILE_BACKGROUND_TEXTURE = preload(
		"res://Textures/UI/MainMenu/Profile_Selection/bg_menu.png")
const PROFILE_CONFIG_PATH := "user://profiles.cfg"
const PROFILE_DESCRIPTION := "Новый профиль: ни славы, ни преимуществ, открыт размер I."
const PROFILE_CARD_RATIO := 300.0 / 330.0
const MENU_INK := Color("#292a31")
const MENU_RUST := Color("#a44f43")
const CARD_COLOR := Color("#303039")
const ACTIVE_CARD_COLOR := Color("#242630")
const CARD_TEXT := Color("#f2e4c8")
const CARD_MUTED_TEXT := Color("#c8ad83")
const NAME_PATTERN := "^[\\p{L}\\p{N}][\\p{L}\\p{N} _'-]{0,23}$"

var _profiles: Array[String] = ["", "", ""]
var _validation_messages: Array[String] = ["", "", ""]
var _editing_profiles: Array[bool] = [false, false, false]
var _editing_existing: Array[bool] = [false, false, false]
var _original_profile_names: Array[String] = ["", "", ""]
var _name_regex := RegEx.new()
var _selected_profile := 0
var _profile_cards: Array[Dictionary] = []
var _cards_row: HBoxContainer
var _cards_scroll: ScrollContainer
var _name_edits: Array[LineEdit] = []
var _validation_labels: Array[Label] = []
var _start_buttons: Array[Button] = []


class PixelCardSurface extends Control:
	var fill_color := Color("#303039")

	func _draw() -> void:
		if size.x < 16.0 or size.y < 16.0:
			return
		draw_rect(Rect2(Vector2(0.0, 7.0), size), Color(0.0, 0.0, 0.0, 0.28))
		draw_rect(Rect2(Vector2.ZERO, size), fill_color)
		draw_rect(Rect2(Vector2(1.0, 1.0), size - Vector2(2.0, 2.0)),
				Color("#71614b"), false, 1.0)
		draw_rect(Rect2(10.0, 9.0, size.x - 20.0, 2.0), Color("#b58a54"))
		draw_rect(Rect2(10.0, size.y - 11.0, size.x - 20.0, 1.0),
				Color("#514a43"))
		draw_rect(Rect2(8.0, 8.0, 4.0, 4.0), Color("#d0a260"))
		draw_rect(Rect2(size.x - 12.0, 8.0, 4.0, 4.0), Color("#d0a260"))
		draw_rect(Rect2(8.0, size.y - 12.0, 4.0, 4.0), Color("#d0a260"))
		draw_rect(Rect2(size.x - 12.0, size.y - 12.0, 4.0, 4.0),
				Color("#d0a260"))


class ProfileActionGlyph extends Control:
	var glyph_kind := &"edit"
	var glyph_color := Color("#f5e8d0")

	func _draw() -> void:
		if glyph_kind == &"edit":
			draw_line(Vector2(8.0, 19.0), Vector2(18.0, 9.0), glyph_color, 3.0)
			draw_line(Vector2(15.0, 8.0), Vector2(19.0, 12.0), glyph_color, 2.0)
			draw_rect(Rect2(7.0, 18.0, 4.0, 3.0), glyph_color)
			return
		draw_rect(Rect2(8.0, 9.0, 10.0, 12.0), glyph_color, false, 2.0)
		draw_line(Vector2(6.0, 7.0), Vector2(20.0, 7.0), glyph_color, 2.0)
		draw_line(Vector2(10.0, 5.0), Vector2(16.0, 5.0), glyph_color, 2.0)
		draw_line(Vector2(11.0, 12.0), Vector2(11.0, 18.0), glyph_color, 1.0)
		draw_line(Vector2(15.0, 12.0), Vector2(15.0, 18.0), glyph_color, 1.0)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = PixelThemeScript.create_theme()
	var regex_error := _name_regex.compile(NAME_PATTERN)
	if regex_error != OK:
		push_error("Could not compile profile-name validation pattern.")
	_load_profiles()
	_sync_profile_names_from_saves()
	_build_interface()
	_refresh_cards()
	get_viewport().size_changed.connect(_layout_profile_cards)
	_layout_profile_cards()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode != KEY_ESCAPE:
		return
	if _editing_profiles[_selected_profile]:
		_cancel_profile_editor(_selected_profile)
	else:
		cancelled.emit()


func get_active_profile_data() -> Dictionary:
	var name := _profiles[_selected_profile].strip_edges()
	if _editing_profiles[_selected_profile] and is_instance_valid(
			_name_edits[_selected_profile]):
		name = _name_edits[_selected_profile].text.strip_edges()
	return {"slot": _selected_profile + 1, "name": name, "is_valid": _is_valid_profile_name(name)}


func show_profile_error(message: String) -> void:
	if not _editing_profiles[_selected_profile]:
		_open_profile_editor(_selected_profile, not _profiles[_selected_profile].is_empty())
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
	_refresh_cards()
	return true


func _build_interface() -> void:
	var backdrop := TextureRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.texture = PROFILE_BACKGROUND_TEXTURE
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)

	var safe_area := MarginContainer.new()
	safe_area.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	safe_area.add_theme_constant_override("margin_left", 48)
	safe_area.add_theme_constant_override("margin_top", 24)
	safe_area.add_theme_constant_override("margin_right", 48)
	safe_area.add_theme_constant_override("margin_bottom", 30)
	safe_area.z_index = 5
	add_child(safe_area)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	safe_area.add_child(layout)

	var header := HBoxContainer.new()
	header.custom_minimum_size.y = 70
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_theme_constant_override("separation", 20)
	layout.add_child(header)

	var logo_box := VBoxContainer.new()
	logo_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	logo_box.alignment = BoxContainer.ALIGNMENT_CENTER
	logo_box.add_theme_constant_override("separation", 0)
	header.add_child(logo_box)
	_add_wordmark(logo_box)

	var toolbar := HBoxContainer.new()
	toolbar.alignment = BoxContainer.ALIGNMENT_END
	toolbar.add_theme_constant_override("separation", 7)
	header.add_child(toolbar)
	_build_footer_buttons(toolbar)

	var section_header := HBoxContainer.new()
	section_header.add_theme_constant_override("separation", 12)
	layout.add_child(section_header)
	var section_title := _make_label("ВЫБЕРИТЕ ПРОФИЛЬ", 20, MENU_INK)
	section_title.add_theme_font_override(
			"font", PixelThemeScript.bitmap_font("lg_gold"))
	section_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	section_header.add_child(section_title)
	var section_hint := _make_label("3 СЛОТА  /  ОТДЕЛЬНЫЕ ПОХОДЫ", 12, MENU_RUST)
	section_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	section_header.add_child(section_hint)

	_cards_scroll = ScrollContainer.new()
	_cards_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_cards_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_cards_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_cards_scroll.clip_contents = true
	layout.add_child(_cards_scroll)

	var cards_center := CenterContainer.new()
	cards_center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_cards_scroll.add_child(cards_center)

	_cards_row = HBoxContainer.new()
	_cards_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_cards_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_cards_row.add_theme_constant_override("separation", 16)
	cards_center.add_child(_cards_row)
	for index in range(3):
		_cards_row.add_child(_build_profile_card(index))

	var version := Label.new()
	version.text = "v1189"
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	version.add_theme_font_size_override("font_size", 14)
	version.add_theme_color_override("font_color", MENU_INK)
	version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	version.offset_left = -72
	version.offset_top = -27
	version.offset_right = -12
	version.offset_bottom = -8
	version.z_index = 6
	add_child(version)


func _add_wordmark(parent: VBoxContainer) -> void:
	var wordmark := _make_label("KUEV", 34, MENU_INK)
	wordmark.add_theme_font_override("font", PixelThemeScript.bitmap_font("lg_gold"))
	wordmark.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	parent.add_child(wordmark)

	var subtitle := _make_label("CALL OF THE KING  /  KINGDOM STRATEGY", 12, MENU_RUST)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	parent.add_child(subtitle)


func _build_profile_card(index: int) -> AspectRatioContainer:
	var aspect := AspectRatioContainer.new()
	aspect.ratio = PROFILE_CARD_RATIO
	aspect.stretch_mode = AspectRatioContainer.STRETCH_FIT
	aspect.custom_minimum_size = Vector2(300, 330)
	aspect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	aspect.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var card := Control.new()
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	aspect.add_child(card)

	var surface := PixelCardSurface.new()
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(surface)

	var card_margin := MarginContainer.new()
	card_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card_margin.add_theme_constant_override("margin_left", 18)
	card_margin.add_theme_constant_override("margin_top", 16)
	card_margin.add_theme_constant_override("margin_right", 18)
	card_margin.add_theme_constant_override("margin_bottom", 16)
	card.add_child(card_margin)

	var card_layout := VBoxContainer.new()
	card_layout.add_theme_constant_override("separation", 7)
	card_margin.add_child(card_layout)

	var empty_card := _build_empty_profile_view(index)
	var saved_card := _build_saved_profile_view(index)
	var editor_card := _build_profile_editor(index)
	card_layout.add_child(empty_card["view"])
	card_layout.add_child(saved_card["view"])
	card_layout.add_child(editor_card["view"])
	_profile_cards.append({
		"surface": surface,
		"empty": empty_card,
		"saved": saved_card,
		"editor": editor_card
	})
	return aspect


func _build_empty_profile_view(index: int) -> Dictionary:
	var view := VBoxContainer.new()
	view.add_theme_constant_override("separation", 9)

	var title := _make_label("Профиль %d" % (index + 1), 20, CARD_TEXT)
	title.add_theme_font_override("font", PixelThemeScript.bitmap_font("lg_gold"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	view.add_child(title)

	var status := _make_label("пусто", 16, CARD_MUTED_TEXT)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	view.add_child(status)

	var description := _make_label(PROFILE_DESCRIPTION, 16, CARD_TEXT)
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	view.add_child(description)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.add_child(spacer)

	var new_profile_button := _make_button("НОВЫЙ ПРОФИЛЬ", "cream")
	new_profile_button.custom_minimum_size.y = 42.0
	new_profile_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_profile_button.pressed.connect(_open_profile_editor.bind(index, false))
	view.add_child(new_profile_button)
	return {"view": view, "status": status}


func _build_saved_profile_view(index: int) -> Dictionary:
	var view := VBoxContainer.new()
	view.add_theme_constant_override("separation", 6)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 4)
	view.add_child(header)
	var name_label := _make_label("", 18, CARD_TEXT)
	name_label.add_theme_font_override("font", PixelThemeScript.bitmap_font("lg_gold"))
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	header.add_child(name_label)
	var edit_button := _make_icon_button("edit", "Изменить имя профиля")
	edit_button.pressed.connect(_open_profile_editor.bind(index, true))
	header.add_child(edit_button)
	var delete_button := _make_icon_button("delete", "Удалить профиль")
	delete_button.pressed.connect(_ask_delete_profile.bind(index))
	header.add_child(delete_button)

	var status := _make_label("", 14, CARD_MUTED_TEXT)
	view.add_child(status)

	var glory := _make_label("СЛАВА: 0", 16, CARD_TEXT)
	view.add_child(glory)

	var advantage_row := HBoxContainer.new()
	advantage_row.add_theme_constant_override("separation", 6)
	view.add_child(advantage_row)
	var advantage_bar := ProgressBar.new()
	advantage_bar.min_value = 0
	advantage_bar.max_value = 15
	advantage_bar.show_percentage = false
	advantage_bar.custom_minimum_size = Vector2(76, 10)
	advantage_bar.add_theme_stylebox_override("background", _flat_style(
			Color("#1a120a"), Color("#1a120a"), 0))
	advantage_bar.add_theme_stylebox_override("fill", _flat_style(
			Color("#e0b050"), Color("#e0b050"), 0))
	advantage_row.add_child(advantage_bar)
	var advantage_label := _make_label("0 / 15 преимуществ", 13, CARD_MUTED_TEXT)
	advantage_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	advantage_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	advantage_row.add_child(advantage_label)

	var sizes_row := HBoxContainer.new()
	sizes_row.add_theme_constant_override("separation", 5)
	view.add_child(sizes_row)
	var sizes_label := _make_label("РАЗМЕРЫ", 14, CARD_TEXT)
	sizes_row.add_child(sizes_label)
	var size_chips: Array[PanelContainer] = []
	for size_name in ["I", "II", "III", "IV", "V"]:
		var chip := PanelContainer.new()
		chip.custom_minimum_size = Vector2(26, 25)
		var chip_label := _make_label(size_name, 14, CARD_MUTED_TEXT)
		chip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chip_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		chip.add_child(chip_label)
		sizes_row.add_child(chip)
		size_chips.append(chip)

	var siege_status := _make_label("", 14, CARD_MUTED_TEXT)
	siege_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	siege_status.custom_minimum_size.y = 26
	view.add_child(siege_status)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.add_child(spacer)

	var actions := VBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	view.add_child(actions)
	var play_button := _make_button("ИГРАТЬ", "cream")
	play_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play_button.pressed.connect(_play_profile.bind(index))
	actions.add_child(play_button)
	var continue_button := _make_button("ПРОДОЛЖИТЬ", "cream")
	continue_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	continue_button.pressed.connect(_continue_profile.bind(index))
	actions.add_child(continue_button)

	return {
		"view": view,
		"name": name_label,
		"status": status,
		"glory": glory,
		"advantage_bar": advantage_bar,
		"advantage_label": advantage_label,
		"size_chips": size_chips,
		"siege_status": siege_status,
		"continue_button": continue_button
	}


func _build_profile_editor(index: int) -> Dictionary:
	var view := VBoxContainer.new()
	view.add_theme_constant_override("separation", 7)
	var title := _make_label("НОВЫЙ ПРОФИЛЬ", 18, CARD_TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	view.add_child(title)

	var name_caption := _make_label("ИМЯ ПРОФИЛЯ", 14, CARD_MUTED_TEXT)
	name_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	view.add_child(name_caption)

	var name_edit := LineEdit.new()
	name_edit.custom_minimum_size.y = 40
	name_edit.max_length = 24
	name_edit.placeholder_text = "Введите имя"
	name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_edit.add_theme_stylebox_override("normal", _flat_style(
			Color("#f5e8d0"), Color("#1a120a"), 2))
	name_edit.add_theme_stylebox_override("focus", _flat_style(
			Color("#fff2dc"), Color("#e0b050"), 2))
	name_edit.add_theme_color_override("font_color", MENU_INK)
	name_edit.add_theme_color_override("font_placeholder_color", Color("#7d6a53"))
	name_edit.add_theme_font_size_override("font_size", 18)
	name_edit.text_changed.connect(_on_profile_name_changed.bind(index))
	view.add_child(name_edit)
	_name_edits.append(name_edit)

	var validation_label := _make_label("", 13, Color("#ffb0a5"))
	validation_label.custom_minimum_size.y = 30
	validation_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	validation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	view.add_child(validation_label)
	_validation_labels.append(validation_label)

	var description := _make_label(PROFILE_DESCRIPTION, 14, CARD_MUTED_TEXT)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	view.add_child(description)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	view.add_child(spacer)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 6)
	view.add_child(actions)
	var cancel_button := _make_button("ОТМЕНА", "dark")
	cancel_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_button.pressed.connect(_cancel_profile_editor.bind(index))
	actions.add_child(cancel_button)
	var start_button := _make_button("НАЧАТЬ", "cream")
	start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start_button.pressed.connect(_start_selected_profile.bind(index))
	actions.add_child(start_button)
	_start_buttons.append(start_button)
	return {"view": view, "title": title, "start_button": start_button}


func _build_footer_buttons(parent: HBoxContainer) -> void:
	var ratings := _make_button("РЕЙТИНГИ", "dark", "icon/lock")
	ratings.custom_minimum_size = Vector2(102, 36)
	ratings.disabled = true
	parent.add_child(ratings)

	var feedback := _make_button("ОТЗЫВ", "dark", "icon/scroll")
	feedback.custom_minimum_size = Vector2(86, 36)
	feedback.pressed.connect(func() -> void: feedback_requested.emit())
	parent.add_child(feedback)

	var settings := _make_button("НАСТРОЙКИ", "dark", "icon/settings")
	settings.custom_minimum_size = Vector2(108, 36)
	settings.pressed.connect(func() -> void: settings_requested.emit())
	parent.add_child(settings)

	var exit := _make_button("ВЫЙТИ ИЗ ИГРЫ", "dark", "icon/exit")
	exit.custom_minimum_size = Vector2(136, 36)
	exit.pressed.connect(func() -> void: exit_requested.emit())
	parent.add_child(exit)


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.22))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	return label


func _make_button(text: String, skin: String, icon_frame: String = "") -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 38)
	button.add_theme_constant_override("h_separation", 6)
	button.add_theme_font_size_override("font_size", 16)
	for state in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(state, _profile_button_style(skin, state))
	button.add_theme_stylebox_override(
		"focus", _profile_button_style(skin, "hover")
	)
	PixelThemeScript.apply_button_text_style(button)
	var text_color := CARD_TEXT if skin == "dark" else MENU_INK
	button.add_theme_color_override("font_color", text_color)
	button.add_theme_color_override("font_hover_color", text_color.lightened(0.15))
	button.add_theme_color_override("font_pressed_color", text_color.darkened(0.12))
	button.add_theme_color_override("font_disabled_color", Color("#a58e6c"))
	if not icon_frame.is_empty():
		button.icon = PixelThemeScript.frame_texture(&"icons", icon_frame)
		button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.expand_icon = true
	return button


func _make_icon_button(icon_kind: StringName, tooltip: String) -> Button:
	var button := _make_button("", "dark")
	button.custom_minimum_size = Vector2(27, 27)
	button.size_flags_horizontal = Control.SIZE_SHRINK_END
	button.tooltip_text = tooltip
	var glyph := ProfileActionGlyph.new()
	glyph.glyph_kind = icon_kind
	glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(glyph)
	PixelThemeScript.apply_square_button_skin(button)
	return button


func _profile_button_style(skin: String, state: String) -> StyleBoxTexture:
	var style := PixelThemeScript.button_style(skin, state)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	return style


func _flat_style(background: Color, border: Color, border_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(border_width)
	return style


func _layout_profile_cards() -> void:
	if not is_instance_valid(_cards_row):
		return
	var viewport_size := get_viewport_rect().size
	if viewport_size.x <= 0.0:
		return
	var card_width := clampf((viewport_size.x - 116.0) / 3.0, 220.0, 300.0)
	var card_height := card_width / PROFILE_CARD_RATIO
	_cards_row.custom_minimum_size = Vector2(card_width * 3.0 + 32.0, card_height)
	for child in _cards_row.get_children():
		var card := child as Control
		if card == null:
			continue
		card.custom_minimum_size = Vector2(card_width, card_height)


func _select_profile(index: int) -> void:
	if index < 0 or index >= _profiles.size():
		push_error("Invalid profile slot selected: %d" % index)
		return
	_open_profile_editor(index, false)


func _open_profile_editor(index: int, editing_existing: bool) -> void:
	if index < 0 or index >= _profiles.size():
		push_error("Invalid profile slot edited: %d" % index)
		return
	_selected_profile = index
	_editing_profiles[index] = true
	_editing_existing[index] = editing_existing
	_original_profile_names[index] = _profiles[index]
	_validation_messages[index] = ""
	var editor: Dictionary = _profile_cards[index]["editor"]
	(editor["title"] as Label).text = (
		"ИЗМЕНИТЬ ПРОФИЛЬ" if editing_existing else "НОВЫЙ ПРОФИЛЬ"
	)
	(editor["start_button"] as Button).text = (
		"СОХРАНИТЬ" if editing_existing else "НАЧАТЬ"
	)
	_name_edits[index].text = _profiles[index]
	_refresh_cards()
	_name_edits[index].call_deferred("grab_focus")


func _cancel_profile_editor(index: int) -> void:
	if index < 0 or index >= _profiles.size():
		push_error("Invalid profile slot edit cancelled: %d" % index)
		return
	_profiles[index] = _original_profile_names[index]
	_name_edits[index].text = _profiles[index]
	_validation_messages[index] = ""
	_editing_profiles[index] = false
	_editing_existing[index] = false
	_refresh_cards()


func _start_selected_profile(index: int) -> void:
	if index != _selected_profile or not _editing_profiles[index]:
		push_error("Attempted to start an inactive profile editor.")
		return
	var profile_name := _name_edits[index].text.strip_edges()
	if not _is_valid_profile_name(profile_name):
		_validation_messages[index] = ("Введите 2–24 символа: буквы, цифры, пробел, дефис или апостроф.")
		_refresh_validation(index)
		return
	_validation_messages[index] = ""
	if not save_active_profile():
		return
	if _editing_existing[index]:
		var save_manager := SaveManagerScript.new()
		if save_manager.has_save(index + 1):
			var save_data: Dictionary = save_manager.load_game(index + 1)
			save_data["profile_name"] = profile_name
			if not save_manager.save_game(index + 1, save_data):
				_validation_messages[index] = "Не удалось обновить сохранение."
				_refresh_validation(index)
				return
		_editing_profiles[index] = false
		_editing_existing[index] = false
		_refresh_cards()
		return
	_editing_profiles[index] = false
	_editing_existing[index] = false
	_refresh_cards()
	profile_started.emit(index + 1, profile_name)


func _play_profile(index: int) -> void:
	if index < 0 or index >= _profiles.size():
		push_error("Invalid profile slot started: %d" % index)
		return
	_selected_profile = index
	if _profiles[index].strip_edges().is_empty():
		_open_profile_editor(index, false)
		return
	if not _is_valid_profile_name(_profiles[index]):
		show_profile_error("Введите корректное имя профиля.")
		return
	if not save_active_profile():
		return
	profile_started.emit(index + 1, _profiles[index].strip_edges())


func _continue_profile(index: int) -> void:
	if index < 0 or index >= _profiles.size():
		push_error("Invalid profile slot continued: %d" % index)
		return
	_selected_profile = index
	var save_manager := SaveManagerScript.new()
	if not save_manager.has_save(index + 1):
		return
	profile_continue_requested.emit(index + 1, _profiles[index].strip_edges())


func _ask_delete_profile(index: int) -> void:
	if index < 0 or index >= _profiles.size():
		push_error("Invalid profile slot deletion requested: %d" % index)
		return
	var dialog := ConfirmationDialog.new()
	dialog.title = "Удалить профиль?"
	dialog.dialog_text = (
		"Профиль «%s» и сохранение этого слота будут удалены." % _profiles[index]
	)
	add_child(dialog)
	dialog.get_ok_button().text = "Удалить"
	dialog.get_cancel_button().text = "Отмена"
	dialog.confirmed.connect(_delete_profile.bind(index, dialog))
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()


func _delete_profile(index: int, dialog: ConfirmationDialog) -> void:
	var save_manager := SaveManagerScript.new()
	if save_manager.has_save(index + 1) and not save_manager.delete_game(index + 1):
		push_error("Could not delete save for profile slot %d." % (index + 1))
		dialog.queue_free()
		return
	_selected_profile = index
	var previous_name := _profiles[index]
	_profiles[index] = ""
	_editing_profiles[index] = false
	_editing_existing[index] = false
	if not _save_profiles():
		_profiles[index] = previous_name
		_refresh_cards()
		push_error("Could not persist profile deletion for slot %d." % (index + 1))
		dialog.queue_free()
		return
	_name_edits[index].text = ""
	_refresh_cards()
	dialog.queue_free()


func _on_profile_name_changed(value: String, index: int) -> void:
	_profiles[index] = value
	if value.strip_edges().is_empty() or _is_valid_profile_name(value):
		_validation_messages[index] = ""
	else:
		_validation_messages[index] = ("Имя: 2–24 символа; буквы, цифры, пробел, дефис или апостроф.")
	_refresh_validation(index)


func _refresh_cards() -> void:
	var save_manager := SaveManagerScript.new()
	for index in range(_profiles.size()):
		var card: Dictionary = _profile_cards[index]
		var empty_card: Dictionary = card["empty"]
		var saved_card: Dictionary = card["saved"]
		var editor_card: Dictionary = card["editor"]
		var summary := save_manager.slot_summary(index + 1)
		var has_save := bool(summary.get("exists", false))
		var profile_name := _profiles[index].strip_edges()
		if profile_name.is_empty() and has_save:
			profile_name = str(summary.get("profile_name", "")).strip_edges()
			if profile_name.is_empty():
				profile_name = "Профиль %d" % (index + 1)
			_profiles[index] = profile_name
		var has_profile := not profile_name.is_empty()
		var editing := _editing_profiles[index]
		(empty_card["view"] as Control).visible = not has_profile and not editing
		(saved_card["view"] as Control).visible = has_profile and not editing
		(editor_card["view"] as Control).visible = editing

		var surface := card["surface"] as PixelCardSurface
		surface.fill_color = ACTIVE_CARD_COLOR if index == _selected_profile else CARD_COLOR
		surface.queue_redraw()

		if has_profile:
			(saved_card["name"] as Label).text = profile_name
			(saved_card["status"] as Label).text = (
				"ЕСТЬ СОХРАНЕНИЕ" if has_save else "НОВАЯ ПАРТИЯ"
			)
			(saved_card["glory"] as Label).text = "СЛАВА: %d" % int(summary.get("score", 0))
			var benefit_count := _count_profile_benefits(summary.get("upgrades", {}))
			(saved_card["advantage_bar"] as ProgressBar).value = benefit_count
			(saved_card["advantage_label"] as Label).text = (
				"%d / 15 преимуществ" % benefit_count
			)
			var size_index := clampi(int(summary.get("map_size", 0)), 0, 4)
			var size_chips: Array = saved_card["size_chips"]
			for chip_index in size_chips.size():
				var chip := size_chips[chip_index] as PanelContainer
				var selected_size := chip_index == size_index
				chip.add_theme_stylebox_override("panel", _flat_style(
						Color("#000000") if selected_size else Color("#3a2c1c"),
						CARD_TEXT if selected_size else Color("#5a4630"),
						1))
				var chip_label := chip.get_child(0) as Label
				chip_label.add_theme_color_override(
						"font_color", CARD_TEXT if selected_size else CARD_MUTED_TEXT)
			(saved_card["siege_status"] as Label).text = _profile_siege_status(summary, has_save)
			(saved_card["continue_button"] as Button).disabled = not has_save
		_refresh_validation(index)


func _refresh_validation(index: int) -> void:
	_validation_labels[index].text = _validation_messages[index]
	_start_buttons[index].disabled = (
		not _editing_profiles[index]
		or not _is_valid_profile_name(_name_edits[index].text)
	)


func _count_profile_benefits(upgrades: Variant) -> int:
	if typeof(upgrades) != TYPE_DICTIONARY:
		return 0
	var count := 0
	for level in upgrades.values():
		count += maxi(0, int(level))
	return mini(15, count)


func _profile_siege_status(save_data: Dictionary, has_save: bool) -> String:
	if not has_save:
		return "Осада ещё не началась"
	if str(save_data.get("phase", "")) != "siege":
		return "Осада ещё не началась"
	var target := int(save_data.get("victory_wave_target", 10))
	var target_text := "без ограничения" if target >= 999 else str(target)
	return "Идёт осада · раунд %d из %s" % [int(save_data.get("wave", 0)), target_text]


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
	for index in range(_profiles.size()):
		config.set_value("profiles", str(index + 1), _profiles[index])
	var error := config.save(PROFILE_CONFIG_PATH)
	if error != OK:
		push_error("Could not save profile data (%d)." % error)
		return false
	return true


func _sync_profile_names_from_saves() -> void:
	var save_manager := SaveManagerScript.new()
	for index in range(_profiles.size()):
		if not _profiles[index].strip_edges().is_empty():
			continue
		var save_data := save_manager.load_game(index + 1)
		var saved_name := str(save_data.get("profile_name", "")).strip_edges()
		if not saved_name.is_empty():
			_profiles[index] = saved_name
