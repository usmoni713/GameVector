extends Control

signal start_requested(world_map: WorldMap, settings: Dictionary)
signal cancel_requested

const PixelThemeScript = preload("res://scripts/pixel_art_theme.gd")
const BitmapLabelScript = preload("res://scripts/menu_button_bitmap_label.gd")
const WorldMapScript = preload("res://scripts/world_map.gd")
const AldmarkPatternScript = preload("res://scripts/aldmark_pattern.gd")
const MinimapScript = preload("res://scripts/aldmark_minimap.gd")
const StageIndicatorScript = preload("res://scripts/aldmark_stage_indicator.gd")
const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const INK := Color("#2b2a28")
const BROWN := Color("#5a4a32")
const PAPER := Color("#f4e8d0")
const STAGE_NAMES := [
	"Рисуем королевство",
	"Возводим стены",
	"Пускаем воду, прокладываем дороги",
	"Готовим землю, сажаем леса",
	"Собираем гарнизон",
	"Готовим поле боя",
	"Компиляция шейдеров",
]
const TIP_TEXTS := [
	"Проведите по своим людям, чтобы выделить их в отдельный отряд.",
	"Выберите отряд и щёлкните правой кнопкой, чтобы отдать приказ.",
	"Откройте ворота для своих и закройте их перед атакой.",
	"Поставьте осадную лестницу у стены, чтобы забраться на укрепление.",
	"Используйте паузу, чтобы спокойно отдать приказы.",
	"Политические курсы дают постоянные преимущества королевству.",
	"Подведите лучников к стенам, чтобы защитники получили высоту.",
]
const MAP_SIZES := [
	Vector2i(128, 92),
	Vector2i(144, 102),
	Vector2i(192, 132),
]
const DIFFICULTY_NAMES := ["Обучающая", "Обычная", "Тяжёлая", "Экстремальная"]
const MAP_SIZE_NAMES := ["I", "II", "III"]
const BATCH_SIZE := 12

var world_map: WorldMap
var settings: Dictionary = {}
var _minimap: Control
var _stage_rows: Array[Dictionary] = []
var _stage_states: Array[int] = []
var _nature_items: Array[Dictionary] = []
var _castle_layout: Dictionary = {}
var _tip_label: Label
var _tip_timer := 0.0
var _last_tip_index := -1
var _start_button: Button
var _training_button: Button
var _training_popup: PanelContainer
var _training_toggle: CheckButton
var _training_open := false
var _tutorial_before_popup := false
var _error_label: Label
var _loading_status_label: Label
var _loading_bar: ProgressBar
var _bitmap_glyphs: Dictionary = {}
var _is_generating := false
var _ready_to_start := false
var _seed := 1


func configure(p_settings: Dictionary) -> void:
	settings = p_settings.duplicate(true)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_load_bitmap_font()
	_build_interface()
	call_deferred("_run_generation")


func _process(delta: float) -> void:
	_tip_timer += delta
	if _tip_timer >= 6.0:
		_tip_timer = 0.0
		_set_random_tip()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE and _training_open:
		_cancel_training_popup()
	elif event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
		if _ready_to_start and not _training_open:
			_start_game()


func set_scene_loading_progress(progress: float) -> void:
	if not is_instance_valid(_loading_bar):
		return
	_loading_bar.value = clampf(progress * 100.0, 0.0, 100.0)
	_loading_status_label.text = "Открываем поле боя… %d%%" % int(_loading_bar.value)


func set_scene_loading_error(message: String) -> void:
	if not is_instance_valid(_error_label):
		return
	_error_label.text = message
	_error_label.visible = true
	_ready_to_start = true
	_start_button.disabled = false
	_training_button.disabled = false
	_start_button.text = "Повторить"
	_start_button.pressed.disconnect(_start_game)
	_start_button.pressed.connect(_retry_game_start)


func _build_interface() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.10, 0.08, 0.06, 0.22)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 42)
	margin.add_theme_constant_override("margin_top", 32)
	margin.add_theme_constant_override("margin_right", 42)
	margin.add_theme_constant_override("margin_bottom", 40)
	add_child(margin)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 46)
	margin.add_child(columns)

	var map_aspect := AspectRatioContainer.new()
	map_aspect.ratio = 1.0
	map_aspect.stretch_mode = AspectRatioContainer.STRETCH_FIT
	map_aspect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_aspect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_aspect.custom_minimum_size = Vector2(300, 300)
	columns.add_child(map_aspect)

	var map_frame := PanelContainer.new()
	map_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map_frame.add_theme_stylebox_override("panel", _paper_frame_style())
	map_aspect.add_child(map_frame)

	_minimap = MinimapScript.new()
	_minimap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_minimap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_minimap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_frame.add_child(_minimap)

	var details := VBoxContainer.new()
	details.custom_minimum_size.x = 430
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details.add_theme_constant_override("separation", 7)
	columns.add_child(details)

	_add_wordmark(details)
	var eyebrow := _make_bitmap_label("НОВАЯ ПАРТИЯ", "sm_light/", 1.1, 21.0)
	eyebrow.modulate = Color(BROWN)
	details.add_child(eyebrow)

	var map_size_index := clampi(int(settings.get("map_size", 0)), 0, MAP_SIZE_NAMES.size() - 1)
	var title := Label.new()
	title.text = "Альдмарк, размер %s" % MAP_SIZE_NAMES[map_size_index]
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", INK)
	details.add_child(title)

	var difficulty_index := clampi(
		int(settings.get("difficulty", 1)), 0, DIFFICULTY_NAMES.size() - 1
	)
	var difficulty := Label.new()
	difficulty.text = DIFFICULTY_NAMES[difficulty_index]
	difficulty.add_theme_font_size_override("font_size", 15)
	difficulty.add_theme_color_override("font_color", BROWN)
	details.add_child(difficulty)

	_loading_status_label = Label.new()
	_loading_status_label.text = "Подготавливаем карту королевства…"
	_loading_status_label.add_theme_font_size_override("font_size", 14)
	_loading_status_label.add_theme_color_override("font_color", INK)
	_loading_status_label.custom_minimum_size.y = 24
	details.add_child(_loading_status_label)

	var stages := VBoxContainer.new()
	stages.add_theme_constant_override("separation", 5)
	details.add_child(stages)
	for index in STAGE_NAMES.size():
		_add_stage_row(stages, index)
		if index == STAGE_NAMES.size() - 1:
			var shader_note := Label.new()
			shader_note.name = "ShaderCompilationNote"
			shader_note.text = "только при первом запуске — это может занять минуту"
			shader_note.add_theme_font_size_override("font_size", 11)
			shader_note.add_theme_color_override("font_color", BROWN)
			shader_note.visible = false
			stages.add_child(shader_note)

	_error_label = Label.new()
	_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_error_label.add_theme_font_size_override("font_size", 12)
	_error_label.add_theme_color_override("font_color", Color(0.65, 0.12, 0.08))
	_error_label.visible = false
	details.add_child(_error_label)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details.add_child(spacer)

	var separator := HSeparator.new()
	separator.add_theme_color_override("separator_color", Color(BROWN, 0.72))
	details.add_child(separator)
	var advice_title := Label.new()
	advice_title.text = "СОВЕТ"
	advice_title.add_theme_font_size_override("font_size", 12)
	advice_title.add_theme_color_override("font_color", BROWN)
	details.add_child(advice_title)
	_tip_label = Label.new()
	_tip_label.custom_minimum_size.y = 52
	_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_label.add_theme_font_size_override("font_size", 13)
	_tip_label.add_theme_color_override("font_color", INK)
	details.add_child(_tip_label)
	_set_random_tip()

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	details.add_child(actions)
	_start_button = _make_button("Начать игру", "parch")
	_start_button.custom_minimum_size = Vector2(190, 48)
	_start_button.disabled = true
	_start_button.pressed.connect(_start_game)
	actions.add_child(_start_button)
	_training_button = _make_button("Режим обучения", "stone")
	_training_button.custom_minimum_size = Vector2(180, 48)
	_training_button.pressed.connect(_open_training_popup)
	actions.add_child(_training_button)

	var loading_row := HBoxContainer.new()
	loading_row.add_theme_constant_override("separation", 8)
	details.add_child(loading_row)
	_loading_bar = ProgressBar.new()
	_loading_bar.custom_minimum_size.y = 11
	_loading_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_loading_bar.show_percentage = false
	loading_row.add_child(_loading_bar)
	var back_button := _make_button("Назад", "stone")
	back_button.custom_minimum_size = Vector2(90, 34)
	back_button.pressed.connect(func() -> void: cancel_requested.emit())
	loading_row.add_child(back_button)

	var version := Label.new()
	version.text = "v%s" % str(ProjectSettings.get_setting("application/config/version", "1189"))
	version.add_theme_font_size_override("font_size", 11)
	version.add_theme_color_override("font_color", Color(PAPER, 0.9))
	version.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	version.offset_left = -70
	version.offset_top = -27
	version.offset_right = -12
	version.offset_bottom = -8
	add_child(version)

	_build_training_popup()


func _add_wordmark(parent: VBoxContainer) -> void:
	var title := _make_bitmap_label("ALDMARK", "lg_light/", 1.55, 40.0)
	title.modulate = Color(INK)
	parent.add_child(title)
	var subtitle := _make_bitmap_label("CALLS FOR AID", "sm_light/", 1.0, 18.0)
	subtitle.modulate = Color(BROWN)
	parent.add_child(subtitle)


func _add_stage_row(parent: VBoxContainer, index: int) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 9)
	var indicator := StageIndicatorScript.new()
	row.add_child(indicator)
	var label := Label.new()
	label.text = STAGE_NAMES[index]
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", Color(BROWN, 0.54))
	row.add_child(label)
	parent.add_child(row)
	_stage_rows.append({"row": row, "indicator": indicator, "label": label})
	_stage_states.append(0)


func _set_stage_state(index: int, state: int) -> void:
	_stage_states[index] = state
	var row: Dictionary = _stage_rows[index]
	var indicator := row["indicator"] as Control
	var label := row["label"] as Label
	indicator.set("state", state)
	if state == 2:
		label.add_theme_color_override("font_color", INK)
	elif state == 1:
		label.add_theme_color_override("font_color", INK)
		label.add_theme_font_size_override("font_size", 16)
	else:
		label.add_theme_color_override("font_color", Color(BROWN, 0.54))
		label.add_theme_font_size_override("font_size", 15)
	indicator.queue_redraw()


func _build_training_popup() -> void:
	_training_popup = PanelContainer.new()
	_training_popup.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_training_popup.offset_left = -230
	_training_popup.offset_top = -160
	_training_popup.offset_right = 230
	_training_popup.offset_bottom = 160
	_training_popup.add_theme_stylebox_override("panel", _paper_frame_style())
	_training_popup.visible = false
	_training_popup.z_index = 5
	add_child(_training_popup)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_bottom", 16)
	_training_popup.add_child(margin)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	margin.add_child(content)
	var heading := Label.new()
	heading.text = "Режим обучения"
	heading.add_theme_font_size_override("font_size", 22)
	heading.add_theme_color_override("font_color", INK)
	content.add_child(heading)
	var description := Label.new()
	description.text = (
		"Флаг обучения сохраняется в партии. Подсказки и пошаговые задания "
		+ "внутри игры пока не подключены; ограничений врагов нет."
	)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.custom_minimum_size.y = 76
	description.add_theme_font_size_override("font_size", 14)
	description.add_theme_color_override("font_color", BROWN)
	content.add_child(description)
	_training_toggle = CheckButton.new()
	_training_toggle.text = "Включить обучение"
	_training_toggle.button_pressed = bool(settings.get("tutorial", true))
	content.add_child(_training_toggle)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 8)
	content.add_child(buttons)
	var done := _make_button("Готово", "parch")
	done.pressed.connect(_confirm_training_popup)
	buttons.add_child(done)
	var cancel := _make_button("Отмена", "stone")
	cancel.pressed.connect(_cancel_training_popup)
	buttons.add_child(cancel)


func _open_training_popup() -> void:
	_tutorial_before_popup = bool(settings.get("tutorial", true))
	_training_toggle.button_pressed = _tutorial_before_popup
	_training_open = true
	_training_popup.show()


func _confirm_training_popup() -> void:
	settings["tutorial"] = _training_toggle.button_pressed
	_training_open = false
	_training_popup.hide()


func _cancel_training_popup() -> void:
	_training_toggle.button_pressed = _tutorial_before_popup
	settings["tutorial"] = _tutorial_before_popup
	_training_open = false
	_training_popup.hide()


func _make_button(text: String, skin: String) -> Button:
	var button := Button.new()
	button.text = text
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", INK)
	button.add_theme_color_override("font_hover_color", BROWN)
	button.add_theme_color_override("font_pressed_color", Color(0.18, 0.14, 0.1))
	for state in ["normal", "hover", "pressed", "disabled"]:
		button.add_theme_stylebox_override(
			state, PixelThemeScript.panel_style(&"ui", "button/%s/%s" % [skin, state])
		)
	button.add_theme_stylebox_override(
		"focus", PixelThemeScript.panel_style(&"ui", "button/%s/hover" % skin)
	)
	return button


func _paper_frame_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = PAPER
	style.border_color = INK
	style.set_border_width_all(3)
	style.set_corner_radius_all(2)
	style.content_margin_left = 7
	style.content_margin_top = 7
	style.content_margin_right = 7
	style.content_margin_bottom = 7
	return style


func _make_bitmap_label(
	text: String, style: String, scale: float, minimum_height: float
) -> Control:
	var label = BitmapLabelScript.new()
	var width := 0.0
	for character in text:
		var key := style + str(character.unicode_at(0))
		var glyph: Variant = _bitmap_glyphs.get(key)
		if typeof(glyph) != TYPE_DICTIONARY:
			push_error("Missing Aldmark loading-screen bitmap glyph: " + key)
			continue
		width += float(glyph.get("advance", 0.0)) * scale
	label.custom_minimum_size = Vector2(width, minimum_height)
	label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	label.configure(text, _bitmap_glyphs, style, HORIZONTAL_ALIGNMENT_CENTER, 0.0, scale)
	return label


func _load_bitmap_font() -> void:
	var path := "res://assets_improved/pixel_kit_v3/atlases/font_medieval.json"
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Could not open Aldmark loading-screen bitmap font: " + path)
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Invalid Aldmark loading-screen bitmap font JSON.")
		return
	var frames: Variant = parsed.get("frames", {})
	if typeof(frames) != TYPE_DICTIONARY:
		push_error("Missing Aldmark loading-screen bitmap glyph frames.")
		return
	_bitmap_glyphs = frames


func _set_random_tip() -> void:
	if _tip_label == null:
		return
	var random := RandomNumberGenerator.new()
	random.randomize()
	var index := random.randi_range(0, TIP_TEXTS.size() - 1)
	if TIP_TEXTS.size() > 1 and index == _last_tip_index:
		index = (index + 1) % TIP_TEXTS.size()
	_last_tip_index = index
	_tip_label.text = TIP_TEXTS[index]


func _run_generation() -> void:
	if _is_generating:
		return
	_is_generating = true
	var map_size_index := clampi(int(settings.get("map_size", 0)), 0, MAP_SIZES.size() - 1)
	var dimensions: Vector2i = MAP_SIZES[map_size_index]
	_seed = int(settings.get("seed", 1))
	if _seed == 0:
		_seed = 1
	world_map = WorldMapScript.new()
	world_map.begin_generation(dimensions.x, dimensions.y, _seed)
	_minimap.set_map_contours(
		world_map, world_map.loading_outer_polygon(), world_map.loading_kingdom_polygon()
	)
	_set_stage_state(0, 2)

	if not await _generate_walls():
		_is_generating = false
		return
	if not await _generate_roads():
		_is_generating = false
		return
	if not await _generate_landscape():
		_is_generating = false
		return
	if not await _prepare_garrison():
		_is_generating = false
		return
	if not await _prepare_battlefield():
		_is_generating = false
		return
	await _finish_loading()


func _generate_walls() -> bool:
	_set_current_stage(1, "Возводим стены…")
	await get_tree().process_frame
	for stage in range(3):
		if not world_map.generate_stage(stage):
			_show_generation_error("Генерация крепости завершилась с ошибкой.")
			return false
		await get_tree().process_frame
	_castle_layout = AldmarkPatternScript.generate_castle(_pattern_options())
	if _castle_layout.is_empty():
		_show_generation_error("Не удалось построить контур замка для мини-карты.")
		return false
	_minimap.show_castle(_castle_layout)
	_set_stage_state(1, 2)
	return true


func _generate_roads() -> bool:
	_set_current_stage(2, "Пускаем воду, прокладываем дороги…")
	for stage in range(3, 5):
		if not world_map.generate_stage(stage):
			_show_generation_error("Не удалось подготовить дороги и ландшафт.")
			return false
		await get_tree().process_frame
	_nature_items = AldmarkPatternScript.generate(_pattern_options())
	_minimap.show_road(_castle_layout.get("road", []))
	_set_stage_state(2, 2)
	return true


func _generate_landscape() -> bool:
	_set_current_stage(3, "Готовим землю, сажаем леса…")
	if not world_map.generate_stage(5):
		_show_generation_error("Не удалось завершить генерацию природного декора.")
		return false
	await _reveal_nature()
	_set_stage_state(3, 2)
	return true


func _prepare_garrison() -> bool:
	_set_current_stage(4, "Собираем гарнизон…")
	# TODO: Units are spawned only after entering the game; verify the generated fortress here.
	if world_map.towers.is_empty() or world_map.buildings.is_empty():
		_show_generation_error("Крепость не содержит ожидаемых оборонительных сооружений.")
		return false
	_set_stage_state(4, 2)
	await get_tree().process_frame
	return true


func _prepare_battlefield() -> bool:
	_set_current_stage(5, "Проверяем поле боя…")
	if not world_map.generate_stage(6):
		_show_generation_error("Валидатор карты не завершил проверку.")
		return false
	_set_stage_state(5, 2)
	if not await _preload_game_scene():
		return false
	return true


func _finish_loading() -> void:
	_set_current_stage(6, "Подготавливаем материалы…")
	# TODO: Godot does not expose a per-shader compilation progress signal.
	await RenderingServer.frame_post_draw
	_set_stage_state(6, 2)
	_loading_status_label.text = "Карта готова"
	_ready_to_start = true
	_start_button.disabled = false
	_start_button.visible = true
	_is_generating = false


func _reveal_nature() -> void:
	var shown := 0
	while shown < _nature_items.size():
		shown = mini(shown + BATCH_SIZE, _nature_items.size())
		_minimap.reveal_nature(_nature_items, shown)
		await get_tree().process_frame
		for _frame in 5:
			await get_tree().process_frame


func _preload_game_scene() -> bool:
	var request_error := ResourceLoader.load_threaded_request(MAIN_SCENE_PATH)
	if request_error != OK:
		var current_status := ResourceLoader.load_threaded_get_status(MAIN_SCENE_PATH)
		if (
			current_status != ResourceLoader.THREAD_LOAD_IN_PROGRESS
			and current_status != ResourceLoader.THREAD_LOAD_LOADED
		):
			_show_generation_error(
				"Не удалось начать предварительную загрузку поля боя (%d)." % request_error
			)
			return false
	var progress: Array = []
	while true:
		var status := ResourceLoader.load_threaded_get_status(MAIN_SCENE_PATH, progress)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			var packed_scene := ResourceLoader.load_threaded_get(MAIN_SCENE_PATH)
			if not packed_scene is PackedScene:
				_show_generation_error("Загруженные ресурсы игры повреждены.")
				return false
			settings["packed_game_scene"] = packed_scene
			_loading_bar.value = 100.0
			return true
		if status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			_show_generation_error("Предварительная загрузка поля боя завершилась ошибкой.")
			return false
		if not progress.is_empty():
			_loading_bar.value = clampf(float(progress[0]) * 100.0, 0.0, 100.0)
		await get_tree().process_frame
	return false


func _pattern_options() -> Dictionary:
	return {
		"outer": world_map.loading_outer_polygon(),
		"kingdom": world_map.loading_kingdom_polygon(),
		"seed": _seed,
		"density": 1.0,
		"castle": true,
	}


func _set_current_stage(index: int, message: String) -> void:
	_set_stage_state(index, 1)
	_loading_status_label.text = message


func _show_generation_error(message: String) -> void:
	_is_generating = false
	_error_label.text = message
	_error_label.visible = true
	_loading_status_label.text = "Не удалось подготовить новую партию"
	for index in range(_stage_states.size()):
		if _stage_states[index] == 1:
			_set_stage_state(index, 0)
			break


func _start_game() -> void:
	if _ready_to_start:
		_ready_to_start = false
		_start_button.disabled = true
		_training_button.disabled = true
		_loading_status_label.text = "Открываем поле боя…"
		start_requested.emit(world_map, settings.duplicate(true))


func _retry_game_start() -> void:
	_error_label.visible = false
	_start_button.pressed.disconnect(_retry_game_start)
	_start_button.pressed.connect(_start_game)
	_start_button.text = "Начать игру"
	_start_button.disabled = false
	_start_game()
