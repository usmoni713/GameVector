@tool
extends Control

const PixelThemeScript = preload("res://scripts/pixel_art_theme.gd")
const MAIN_MENU_BUTTON_PATH := "MainPanel/Margin/Layout/ButtonGroup/GroupMargin/ButtonsLayout/"
const MAIN_SCENE_PATH := "res://scenes/main.tscn"
const PROFILE_CARD_PATH := "ProfilePanel/Margin/Layout/CardsBox/SlotCard%d"
const PROFILE_STORE_PATH := "user://profiles.json"

var slot_panel: PanelContainer
var setup_panel: PanelContainer
var main_panel: PanelContainer
var modal_shade: ColorRect
var difficulty_button: OptionButton
var size_button: OptionButton
var slot_button: OptionButton
var tutorial_check: CheckButton
var fast_resources_check: CheckButton
var campaign_check: CheckButton
var waves_check: OptionButton
var day_clock_label: Label
var loading_overlay: Control
var loading_progress: ProgressBar
var loading_status_label: Label
var loading_error_label: Label
var loading_back_button: Button
var loading_start_button: Button
var profile_panel: PanelContainer
## Имена профилей по слотам: {"1": "Князь", ...} — читаются из user://profiles.json.
var profile_names: Dictionary = {}
## Щит, на котором открыта форма создания профиля (1..3), 0 — ни на каком.
var selected_profile_slot := 0
## SetupPanel открыт из экрана профилей: «Назад» вернёт к щитам, а не в главное меню.
var setup_return_to_profile := false
var castle_layer: Node2D
var sky_elapsed := 130.0
var sky_redraw_timer := 0.0
var pending_slot_load := 0
var scene_loading := false
var scene_load_finishing := false
## Сцена догрузилась до 100%: ждём клик по «Начать игру», автопереход запрещён.
var scene_load_ready := false
var _load_start_ms := 0
var _load_last_change_ms := 0
var _load_last_value := -1.0
## Если загрузка не сдвигается дольше этого времени — сообщаем об ошибке,
## а не оставляем игрока с «намертво» зависшим прогресс-баром.
const LOAD_STALL_TIMEOUT_MS := 60000
const DAY_CYCLE_SECONDS := 180.0
const MENU_SCENE_SIZE := Vector2(384.0, 216.0)
static var pending_config: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	theme = PixelThemeScript.create_theme()
	_apply_menu_theme()
	clip_contents = true
	castle_layer = get_node("CastleLayer")
	main_panel = get_node("MainPanel")
	modal_shade = get_node("ModalShade")
	day_clock_label = get_node("MainPanel/Margin/Layout/DayClockLabel")
	loading_overlay = get_node("LoadingOverlay")
	loading_progress = get_node("LoadingOverlay/Center/LoadingPanel/Margin/Layout/ProgressBar")
	loading_status_label = get_node("LoadingOverlay/Center/LoadingPanel/Margin/Layout/StatusLabel")
	loading_error_label = get_node("LoadingOverlay/Center/LoadingPanel/Margin/Layout/ErrorLabel")
	loading_back_button = get_node("LoadingOverlay/Center/LoadingPanel/Margin/Layout/BackButton")
	loading_start_button = get_node("LoadingOverlay/Center/LoadingPanel/Margin/Layout/StartGameButton")
	slot_panel = get_node("SlotsPanel")
	setup_panel = get_node("SetupPanel")
	profile_panel = get_node("ProfilePanel")
	difficulty_button = get_node("SetupPanel/Margin/Layout/OptionsScroll/Options/DifficultyRow/Difficulty") as OptionButton
	size_button = get_node("SetupPanel/Margin/Layout/OptionsScroll/Options/MapSizeRow/MapSize") as OptionButton
	slot_button = get_node("SetupPanel/Margin/Layout/OptionsScroll/Options/SaveSlotRow/SaveSlot") as OptionButton
	waves_check = get_node("SetupPanel/Margin/Layout/OptionsScroll/Options/WavesRow/Waves") as OptionButton
	tutorial_check = get_node("SetupPanel/Margin/Layout/OptionsScroll/Options/Tutorial") as CheckButton
	fast_resources_check = get_node("SetupPanel/Margin/Layout/OptionsScroll/Options/FastResources") as CheckButton
	campaign_check = get_node("SetupPanel/Margin/Layout/OptionsScroll/Options/Campaign") as CheckButton
	_populate_setup_options()
	if Engine.is_editor_hint():
		_fit_castle_layer()
		_update_castle_tint()
		_update_day_clock()
		_layout_dialogs()
		return

	Sfx.music_for("menu")
	profile_names = _load_profile_names()
	# Состояние по умолчанию всех трёх щитов: пустой профиль, форма создания скрыта.
	for slot in range(1, 4):
		var card := get_node(PROFILE_CARD_PATH % slot)
		card.get_node("EmptyStateContainer/NewProfileButton").pressed \
				.connect(_open_profile_create.bind(slot))
		card.get_node("CreateStateContainer/CreateActions/CancelButton").pressed \
				.connect(_cancel_profile_create.bind(slot))
		card.get_node("CreateStateContainer/CreateActions/StartButton").pressed \
				.connect(_start_profile.bind(slot))
		var name_edit := card.get_node("CreateStateContainer/NameEdit") as LineEdit
		name_edit.text_changed.connect(_hide_profile_name_error.bind(slot))
		name_edit.text_submitted.connect(_confirm_profile_name_submitted.bind(slot))
		_reset_profile_card(slot)
	get_node("ProfilePanel/Margin/Layout/ProfileActions/BackButton").pressed \
			.connect(_close_dialogs)
	get_node("ProfilePanel/Margin/Layout/ProfileActions/SetupButton").pressed \
			.connect(_open_setup_from_profile)
	for slot in range(1, 4):
		var slot_row := get_node("SlotsPanel/Margin/Layout/Scroll/SlotRows/Slot%d" % slot)
		slot_row.get_node("LoadButton").pressed.connect(load_slot.bind(slot))
		slot_row.get_node("DeleteButton").pressed.connect(delete_slot.bind(slot))
	get_node("SlotsPanel/Margin/Layout/BackButton").pressed.connect(_close_dialogs)
	get_node("SetupPanel/Margin/Layout/Actions/StartButton").pressed.connect(confirm_new_game)
	get_node("SetupPanel/Margin/Layout/Actions/BackButton").pressed.connect(_back_from_setup)
	loading_back_button.pressed.connect(_cancel_scene_loading)
	loading_start_button.pressed.connect(_confirm_start_game)
	get_node(MAIN_MENU_BUTTON_PATH + "NewGameButton").pressed.connect(start_new_game)
	get_node(MAIN_MENU_BUTTON_PATH + "LoadGameButton").pressed.connect(show_slots)
	get_node(MAIN_MENU_BUTTON_PATH + "ExitButton").pressed.connect(quit_game)
	get_viewport().size_changed.connect(_layout_dialogs)
	get_viewport().size_changed.connect(_fit_castle_layer)
	_layout_dialogs()
	_fit_castle_layer()
	_update_day_clock()


func _populate_setup_options() -> void:
	for value in ["Обучающая", "Стандартная", "Тяжёлая", "Экстремальная"]:
		difficulty_button.add_item(value)
	for value in ["Малая", "Средняя", "Большая"]:
		size_button.add_item(value)
	for value in ["Слот 1", "Слот 2", "Слот 3"]:
		slot_button.add_item(value)
	for value in ["5", "7", "10", "Без лимита"]:
		waves_check.add_item(value)
	# Осмысленные значения по умолчанию, пока игрок не открыл настройки:
	# «Стандартная», «Средняя», «10 волн» (как дефолт victory_wave_target).
	difficulty_button.select(1)
	size_button.select(1)
	slot_button.select(0)
	waves_check.select(2)


func _process(delta: float) -> void:
	sky_elapsed = fposmod(sky_elapsed + delta, DAY_CYCLE_SECONDS)
	sky_redraw_timer -= delta
	_update_castle_tint()
	if sky_redraw_timer <= 0.0:
		sky_redraw_timer = 0.04
		queue_redraw()
		_update_day_clock()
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

	_draw_tiled_menu_frame("sky_tile", 0.0, MENU_SCENE_SIZE.y,
			sky_tint, scale_x, scale_y, viewport_size.x)
	_draw_menu_frame("stars", Vector2.ZERO, Color(1.0, 1.0, 1.0, star_alpha),
			scale_x, scale_y)
	_draw_menu_twinkles(phase, scale_x, scale_y, star_alpha)
	_draw_moon(phase, scale_x, scale_y, star_alpha)
	_draw_menu_cloud("cloud/0", Vector2(100.0, 40.0), 2.1,
			sky_elapsed, scale_x, scale_y, landscape_tint)
	_draw_menu_cloud("cloud/1", Vector2(20.0, 100.0), 1.2,
			sky_elapsed, scale_x, scale_y, landscape_tint)
	_draw_menu_cloud("cloud/2", Vector2(180.0, 58.0), 1.7,
			sky_elapsed, scale_x, scale_y, landscape_tint)
	_draw_tiled_menu_frame("hills/far", 118.0, 90.0,
			landscape_tint, scale_x, scale_y, viewport_size.x)
	_draw_tiled_menu_frame("hills/mid", 136.0, 80.0,
			landscape_tint, scale_x, scale_y, viewport_size.x)
	_draw_menu_frame("pine/1", Vector2(150.0, 131.5), landscape_tint,
			scale_x, scale_y, 1.25)
	_draw_menu_frame("pine/0", Vector2(170.0, 141.5), landscape_tint,
			scale_x, scale_y, 1.25)
	_draw_menu_frame("pine/3", Vector2(190.0, 134.5), landscape_tint,
			scale_x, scale_y, 1.25)
	_draw_menu_frame("pine/1", Vector2(330.0, 137.5), landscape_tint,
			scale_x, scale_y, 1.25)
	_draw_menu_frame("pine/2", Vector2(350.0, 143.5), landscape_tint,
			scale_x, scale_y, 1.25)
	_draw_menu_frame("pine/0", Vector2(365.0, 145.5), landscape_tint,
			scale_x, scale_y, 1.25)
	_draw_tiled_menu_frame("hills/near", 154.0, 60.0,
			landscape_tint, scale_x, scale_y, viewport_size.x)
	_draw_tiled_menu_frame("ground", 176.0, 40.0,
			landscape_tint, scale_x, scale_y, viewport_size.x)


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


func _update_castle_tint() -> void:
	if castle_layer != null:
		castle_layer.modulate = _landscape_tint(sky_elapsed / DAY_CYCLE_SECONDS)


func _draw_tiled_menu_frame(frame_name: String, scene_y: float, scene_height: float,
		modulate: Color, scale_x: float, scale_y: float, viewport_width: float) -> void:
	var texture := PixelThemeScript.frame_texture(&"menu_parts", frame_name)
	if texture == null:
		return
	var tile_width := texture.get_width() * scale_x
	if tile_width <= 0.0:
		return
	var tile_count := ceili(viewport_width / tile_width)
	for tile_index in tile_count:
		var rect := Rect2(float(tile_index) * tile_width, scene_y * scale_y,
				tile_width, scene_height * scale_y)
		draw_texture_rect(texture, rect, false, modulate)


func _draw_menu_frame(frame_name: String, scene_position: Vector2,
		modulate: Color, scale_x: float, scale_y: float,
		size_multiplier: float = 1.0,
		atlas_name: StringName = &"menu_parts") -> void:
	var texture := PixelThemeScript.frame_texture(atlas_name, frame_name)
	if texture == null:
		return
	var frame_size := texture.get_size() * size_multiplier
	var rect := Rect2(scene_position.x * scale_x, scene_position.y * scale_y,
			frame_size.x * scale_x, frame_size.y * scale_y)
	draw_texture_rect(texture, rect, false, modulate)


func _draw_menu_cloud(frame_name: String, origin: Vector2, drift: float,
		elapsed: float, scale_x: float, scale_y: float, modulate: Color) -> void:
	var texture := PixelThemeScript.frame_texture(&"menu_parts", frame_name)
	if texture == null:
		return
	var scene_x := fposmod(origin.x + elapsed * drift, MENU_SCENE_SIZE.x)
	scene_x -= texture.get_width()
	for copy_index in 2:
		_draw_menu_frame(frame_name,
				Vector2(scene_x + float(copy_index) * MENU_SCENE_SIZE.x, origin.y),
				modulate, scale_x, scale_y)


func _draw_menu_twinkles(phase: float, scale_x: float, scale_y: float,
		star_alpha: float) -> void:
	var positions: Array[Vector2] = [
		Vector2(54.0, 29.0), Vector2(106.0, 72.0), Vector2(208.0, 32.0),
		Vector2(275.0, 66.0), Vector2(345.0, 42.0)
	]
	for index in positions.size():
		var frame := int(sky_elapsed * 3.0 + float(index)) % 4
		var twinkle_alpha := star_alpha * (0.45 + 0.55 * absf(sin(
				(phase * 4.0 + float(index) * 0.37) * PI)))
		_draw_menu_frame("twinkle/%d" % frame, positions[index],
				Color(1.0, 0.94, 0.72, twinkle_alpha),
				scale_x, scale_y, 1.7)


func _draw_moon(phase: float, scale_x: float, scale_y: float,
		star_alpha: float) -> void:
	if phase < 0.5 or star_alpha <= 0.01:
		return
	var night_progress := (phase - 0.5) * 2.0
	var moon_position := Vector2(26.0 + night_progress * 318.0,
			46.0 - sin(night_progress * PI) * 31.0)
	var moon_alpha := clampf(star_alpha * 1.7, 0.0, 1.0)
	_draw_menu_frame("moon", moon_position, Color(1.0, 1.0, 0.91, moon_alpha),
			scale_x, scale_y, 0.42)


func _update_day_clock() -> void:
	if day_clock_label == null:
		return
	var phase := sky_elapsed / DAY_CYCLE_SECONDS
	var total_minutes := posmod(int(phase * 24.0 * 60.0) + 360, 1440)
	var hour := total_minutes / 60
	var minute := total_minutes % 60
	var phase_name := "РАССВЕТ"
	if phase >= 0.12 and phase < 0.4:
		phase_name = "ДЕНЬ"
	elif phase >= 0.4 and phase < 0.6:
		phase_name = "ЗАКАТ"
	elif phase >= 0.6 and phase < 0.9:
		phase_name = "НОЧЬ"
	day_clock_label.text = "%02d:%02d · %s" % [hour, minute, phase_name]


func _apply_menu_theme() -> void:
	for control_type in ["Button", "OptionButton"]:
		for state in ["normal", "hover", "pressed", "disabled"]:
			theme.set_stylebox(state, control_type,
					PixelThemeScript.panel_style(&"game_buttons",
							"blank/rect/brown/%s" % state))
		theme.set_stylebox("focus", control_type,
				PixelThemeScript.panel_style(&"game_buttons",
						"blank/rect/brown/hover"))
		theme.set_color("font_color", control_type, Color(1.0, 0.95, 0.84))
		theme.set_color("font_hover_color", control_type, Color(1.0, 0.91, 0.69))
		theme.set_color("font_pressed_color", control_type, Color(1.0, 0.86, 0.57))
		theme.set_color("font_disabled_color", control_type, Color(0.48, 0.47, 0.43))
	theme.set_color("font_color", "Button", Color(0.91, 0.87, 0.78))
	theme.set_color("font_hover_color", "Button", Color(1.0, 0.91, 0.69))
	theme.set_color("font_pressed_color", "Button", Color(1.0, 0.86, 0.57))
	theme.set_color("font_color", "Label", Color(1.0, 0.95, 0.84))
	theme.set_color("font_color", "CheckButton", Color(1.0, 0.95, 0.84))
	theme.set_color("font_hover_color", "CheckButton", Color(1.0, 0.98, 0.9))
	theme.set_color("font_pressed_color", "CheckButton", Color(1.0, 0.84, 0.53))


func _layout_dialogs() -> void:
	var viewport_size := get_viewport_rect().size
	var available_width := maxf(1.0, viewport_size.x - 32.0)
	var available_height := maxf(1.0, viewport_size.y - 32.0)
	var main_size := Vector2(minf(470.0, maxf(1.0, viewport_size.x - 48.0)),
			minf(560.0, maxf(1.0, viewport_size.y - 32.0)))
	main_panel.custom_minimum_size = main_size
	main_panel.size = main_size
	main_panel.position = Vector2(maxf(24.0, viewport_size.x * 0.06),
			(viewport_size.y - main_size.y) * 0.5)
	var slot_size := Vector2(
			minf(460.0, available_width), minf(300.0, available_height))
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
	var profile_size := Vector2(
			minf(680.0, available_width), minf(500.0, available_height))
	profile_panel.custom_minimum_size = profile_size
	profile_panel.size = profile_size
	profile_panel.position = Vector2(
			maxf(16.0, (viewport_size.x - profile_size.x) * 0.5),
			maxf(16.0, (viewport_size.y - profile_size.y) * 0.5))


func add_menu_button(parent: Container, text: String, callback: Callable,
		primary: bool = false) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(0, 56 if primary else 50)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 18 if primary else 16)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if primary:
		button.add_theme_color_override("font_color", Color(1.0, 0.84, 0.53))
		button.add_theme_color_override("font_hover_color", Color(1.0, 0.93, 0.7))
		button.add_theme_color_override("font_pressed_color", Color(1.0, 0.78, 0.42))
	button.pressed.connect(callback)
	parent.add_child(button)


func start_new_game() -> void:
	Sfx.play("ui_open_panel")
	# «Новая игра» открывает экран выбора профиля (три щита).
	_show_dialog(profile_panel)


func _show_dialog(dialog: PanelContainer) -> void:
	main_panel.visible = false
	modal_shade.visible = dialog != setup_panel
	slot_panel.visible = dialog == slot_panel
	setup_panel.visible = dialog == setup_panel
	profile_panel.visible = dialog == profile_panel


func _close_dialogs() -> void:
	Sfx.play("ui_close_panel")
	modal_shade.visible = false
	slot_panel.visible = false
	setup_panel.visible = false
	profile_panel.visible = false
	setup_return_to_profile = false
	selected_profile_slot = 0
	main_panel.visible = true


func _open_setup_from_profile() -> void:
	Sfx.play("ui_open_panel")
	setup_return_to_profile = true
	if selected_profile_slot > 0:
		slot_button.select(selected_profile_slot - 1)
	_show_dialog(setup_panel)


func _back_from_setup() -> void:
	if setup_return_to_profile:
		setup_return_to_profile = false
		Sfx.play("ui_close_panel")
		_show_dialog(profile_panel)
	else:
		_close_dialogs()


## Состояние по умолчанию щита: «Пустой профиль» вместо формы создания.
func _reset_profile_card(slot: int) -> void:
	var card := get_node(PROFILE_CARD_PATH % slot)
	var empty_container := card.get_node("EmptyStateContainer") as VBoxContainer
	var create_container := card.get_node("CreateStateContainer") as VBoxContainer
	var name_edit := create_container.get_node("NameEdit") as LineEdit
	# Сначала прячем форму — старый текст должен полностью исчезнуть,
	# чтобы не было наложения состояний.
	create_container.visible = false
	empty_container.visible = true
	name_edit.text = ""
	create_container.get_node("NameErrorLabel").set("text", "")
	var profile_name := str(profile_names.get(str(slot), ""))
	var empty_title := empty_container.get_node("EmptyTitle") as Label
	var empty_desc := empty_container.get_node("EmptyDesc") as Label
	if profile_name.is_empty():
		empty_title.text = "Пустой профиль"
		empty_desc.text = "Слот %d свободен.\nСоздайте профиль, чтобы начать поход." % slot
	else:
		empty_title.text = profile_name
		empty_desc.text = "Профиль князя в слоте %d.\n«Новый профиль» переименует его." % slot


## «Новый профиль» на конкретном щите: остальные щиты — в состояние по умолчанию.
func _open_profile_create(slot: int) -> void:
	Sfx.play("ui_open_panel")
	for other in range(1, 4):
		if other != slot:
			_reset_profile_card(other)
	selected_profile_slot = slot
	var card := get_node(PROFILE_CARD_PATH % slot)
	card.get_node("EmptyStateContainer").visible = false
	var create_container := card.get_node("CreateStateContainer") as VBoxContainer
	create_container.visible = true
	(create_container.get_node("NameEdit") as LineEdit).grab_focus()


## «Отмена»: очистить поле ввода и вернуть щит в состояние по умолчанию.
func _cancel_profile_create(slot: int) -> void:
	Sfx.play("ui_close_panel")
	if selected_profile_slot == slot:
		selected_profile_slot = 0
	_reset_profile_card(slot)


func _hide_profile_name_error(_new_text: String, slot: int) -> void:
	if selected_profile_slot == slot:
		(get_node(PROFILE_CARD_PATH % slot
				+ "/CreateStateContainer/NameErrorLabel") as Label).set("text", "")


func _confirm_profile_name_submitted(_text: String, slot: int) -> void:
	_start_profile(slot)


## «Начать» на щите: имя обязательно, затем экран загрузки.
func _start_profile(slot: int) -> void:
	var create_container := get_node(PROFILE_CARD_PATH % slot
			+ "/CreateStateContainer") as VBoxContainer
	var name_edit := create_container.get_node("NameEdit") as LineEdit
	var profile_name := name_edit.text.strip_edges()
	if profile_name.is_empty():
		(create_container.get_node("NameErrorLabel") as Label).set(
				"text", "Имя не может быть пустым.")
		return
	# Сохрани имя профиля за слотом.
	_save_profile_name(slot, profile_name)
	pending_config = {
		"difficulty": maxi(0, difficulty_button.selected),
		"map_size": maxi(0, size_button.selected),
		"save_slot": slot,
		"wave_count": [5, 7, 10, 0][maxi(0, waves_check.selected)],
		"tutorial": tutorial_check.button_pressed,
		"fast_resources": fast_resources_check.button_pressed,
		"campaign_mode": campaign_check.button_pressed,
		"profile_name": profile_name
	}
	pending_slot_load = 0
	# Скрой меню выбора профилей и покажи экран загрузки.
	profile_panel.visible = false
	modal_shade.visible = false
	selected_profile_slot = 0
	_begin_scene_loading()


func _save_profile_name(slot: int, profile_name: String) -> void:
	profile_names[str(slot)] = profile_name
	var file := FileAccess.open(PROFILE_STORE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Не удалось сохранить профили: " + PROFILE_STORE_PATH)
		return
	file.store_string(JSON.stringify(profile_names, "  "))
	file.close()


func _load_profile_names() -> Dictionary:
	if not FileAccess.file_exists(PROFILE_STORE_PATH):
		return {}
	var file := FileAccess.open(PROFILE_STORE_PATH, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var names: Dictionary = {}
	for key: Variant in parsed.keys():
		if typeof(parsed[key]) == TYPE_STRING:
			names[str(key)] = str(parsed[key])
	return names


func confirm_new_game() -> void:
	var setup_slot := maxi(0, slot_button.selected) + 1
	pending_config = {
		"difficulty": maxi(0, difficulty_button.selected),
		"map_size": maxi(0, size_button.selected),
		"save_slot": setup_slot,
		"wave_count": [5, 7, 10, 0][maxi(0, waves_check.selected)],
		"tutorial": tutorial_check.button_pressed,
		"fast_resources": fast_resources_check.button_pressed,
		"campaign_mode": campaign_check.button_pressed,
		"profile_name": str(profile_names.get(str(setup_slot), ""))
	}
	pending_slot_load = 0
	_begin_scene_loading()


func _begin_scene_loading() -> void:
	scene_loading = true
	scene_load_finishing = false
	scene_load_ready = false
	_load_start_ms = Time.get_ticks_msec()
	_load_last_change_ms = _load_start_ms
	_load_last_value = -1.0
	loading_progress.value = 0.0
	loading_status_label.text = "Загружаем ресурсы и готовим поле боя..."
	loading_status_label.visible = true
	loading_error_label.visible = false
	loading_back_button.visible = false
	loading_start_button.visible = false
	loading_start_button.disabled = false
	loading_overlay.visible = true
	print("[ЗАГРУЗКА %5d мс] запрос сцены игры..." % _load_start_ms)
	var error := ResourceLoader.load_threaded_request(MAIN_SCENE_PATH)
	if error != OK:
		_show_scene_loading_error(
				"Не удалось начать загрузку игры (код %d)." % error)


func _poll_scene_loading() -> void:
	var progress: Array = []
	var status := ResourceLoader.load_threaded_get_status(MAIN_SCENE_PATH, progress)
	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		if not progress.is_empty():
			var value := clampf(float(progress[0]) * 100.0, 0.0, 100.0)
			if absf(value - _load_last_value) >= 0.5:
				_load_last_value = value
				_load_last_change_ms = Time.get_ticks_msec()
				print("[ЗАГРУЗКА +%5d мс] %d%%" % [
						Time.get_ticks_msec() - _load_start_ms, int(value)])
			loading_progress.value = value
		if Time.get_ticks_msec() - _load_last_change_ms > LOAD_STALL_TIMEOUT_MS:
			_show_scene_loading_error(
					"Загрузка остановилась: процесс не двигается больше минуты. "
					+ "Нажмите «Назад» и попробуйте снова.")
			push_error("Загрузка main.tscn зависла (нет прогресса > 60 с)")
		return
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		if scene_load_ready:
			return
		# Критическое условие: на 100% сцена НЕ открывается автоматически —
		# игрок сам подтверждает старт кнопкой «Начать игру».
		scene_load_ready = true
		loading_progress.value = 100.0
		loading_status_label.text = "Земли готовы. Нажмите «Начать игру»."
		loading_status_label.visible = true
		loading_start_button.visible = true
		print("[ЗАГРУЗКА +%5d мс] сцена загружена, ждём подтверждения старта" % [
				Time.get_ticks_msec() - _load_start_ms])
		return
	_show_scene_loading_error(
			"Не удалось загрузить игру (статус %d)." % status)


func _confirm_start_game() -> void:
	# Переход в игру происходит только по клику игрока на 100% загрузке.
	if not scene_load_ready or scene_load_finishing:
		return
	loading_start_button.disabled = true
	_finish_scene_loading()


func _finish_scene_loading() -> void:
	if not scene_load_ready or not is_inside_tree():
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
	print("[ЗАГРУЗКА +%5d мс] запуск игровой сцены..." % [
			Time.get_ticks_msec() - _load_start_ms])
	var error := get_tree().change_scene_to_packed(game_scene)
	print("[ЗАГРУЗКА +%5d мс] игровая сцена запущена" % [
			Time.get_ticks_msec() - _load_start_ms])
	if error != OK:
		_show_scene_loading_error("Не удалось открыть игру (код %d)." % error)


func _show_scene_loading_error(message: String) -> void:
	scene_loading = false
	scene_load_finishing = false
	scene_load_ready = false
	loading_start_button.visible = false
	loading_start_button.disabled = false
	loading_status_label.visible = false
	loading_error_label.text = message
	loading_error_label.visible = true
	loading_back_button.visible = true
	push_error(message)


func _cancel_scene_loading() -> void:
	scene_loading = false
	scene_load_finishing = false
	scene_load_ready = false
	pending_slot_load = 0
	loading_start_button.visible = false
	loading_start_button.disabled = false
	loading_overlay.visible = false
	_close_dialogs()


func show_slots() -> void:
	Sfx.play("ui_open_panel")
	_show_dialog(slot_panel)


func load_slot(slot: int) -> void:
	var save_manager: SaveManager = load("res://scripts/save_manager.gd").new()
	if save_manager.load_game(slot).is_empty():
		return
	pending_config.clear()
	pending_slot_load = slot
	_begin_scene_loading()


func delete_slot(slot: int) -> void:
	var save_manager: SaveManager = load("res://scripts/save_manager.gd").new()
	save_manager.delete_game(slot)


func quit_game() -> void:
	get_tree().quit()
