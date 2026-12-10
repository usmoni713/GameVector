class_name InitialDeploymentMenu
extends CanvasLayer

const PixelThemeScript = preload("res://scripts/pixel_art_theme.gd")
const CAMERA_PAN_SPEED := 600.0
const CAMERA_ZOOM_STEP := 1.1

var game: Node2D
var unit_commands: UnitCommandController
var previous_tree_paused := false
var previous_camera_process_mode := Node.PROCESS_MODE_INHERIT
var camera_drag_button := MOUSE_BUTTON_NONE
var backdrop: ColorRect
var swordsman_button: Button
var archer_button: Button
var selected_label: Label
var deployed_label: Label
var status_label: Label
var start_button: Button


func setup(game_node: Node2D, controller: UnitCommandController) -> void:
	game = game_node
	unit_commands = controller
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 40
	visible = false
	var screen := get_node("Screen") as Control
	screen.theme = PixelThemeScript.create_theme()
	var panel := get_node("Screen/Panel") as PanelContainer
	panel.add_theme_stylebox_override("panel",
			PixelThemeScript.panel_style(&"ui", "panel/dark"))
	var title := get_node("Screen/Panel/Margin/Layout/Title") as Label
	title.add_theme_font_override("font", PixelThemeScript.bitmap_font("lg_gold"))
	title.add_theme_color_override("font_color", Color("#e0b050"))
	backdrop = get_node("Screen/Backdrop") as ColorRect
	backdrop.gui_input.connect(_on_backdrop_gui_input)
	swordsman_button = get_node("Screen/Panel/Margin/Layout/SwordsmanButton") as Button
	archer_button = get_node("Screen/Panel/Margin/Layout/ArcherButton") as Button
	PixelThemeScript.apply_button_skin(swordsman_button, "green")
	PixelThemeScript.apply_button_skin(archer_button, "wood")
	swordsman_button.add_theme_font_size_override("font_size", 16)
	archer_button.add_theme_font_size_override("font_size", 16)
	swordsman_button.toggle_mode = true
	archer_button.toggle_mode = true
	selected_label = get_node("Screen/Panel/Margin/Layout/SelectedLabel") as Label
	deployed_label = get_node("Screen/Panel/Margin/Layout/DeployedLabel") as Label
	status_label = get_node("Screen/Panel/Margin/Layout/StatusLabel") as Label
	start_button = get_node("Screen/Panel/Margin/Layout/StartButton") as Button
	PixelThemeScript.apply_button_skin(start_button, "green")
	start_button.add_theme_font_size_override("font_size", 16)
	swordsman_button.pressed.connect(_select_reserve.bind(&"swordsman"))
	archer_button.pressed.connect(_select_reserve.bind(&"archer"))
	start_button.pressed.connect(finish_deployment)
	unit_commands.reserve_changed.connect(_refresh_ui)
	get_viewport().size_changed.connect(_fit_panel)
	_fit_panel()
	_refresh_ui()


func begin_deployment() -> void:
	previous_tree_paused = get_tree().paused
	previous_camera_process_mode = game.camera.process_mode
	game.camera.process_mode = Node.PROCESS_MODE_ALWAYS
	camera_drag_button = MOUSE_BUTTON_NONE
	unit_commands.selected_reserve_kind = &""
	visible = true
	game.hud.set_initial_deployment_mode(true)
	get_tree().paused = true
	status_label.text = "Выберите отряд и щёлкните один раз по свободному месту: весь отряд встанет квадратом."
	_refresh_ui()
	game.update_ui()


func finish_deployment() -> void:
	if unit_commands.get_reserve_count(&"swordsman") \
			+ unit_commands.get_reserve_count(&"archer") > 0:
		status_label.text = "Разместите всех бойцов перед началом игры."
		return
	unit_commands.selected_reserve_kind = &""
	visible = false
	camera_drag_button = MOUSE_BUTTON_NONE
	game.camera.process_mode = previous_camera_process_mode
	game.hud.set_initial_deployment_mode(false)
	game.map_renderer.reveal_entire_map()
	get_tree().paused = previous_tree_paused
	game.status_label.text = "Расстановка завершена. Началась подготовка к первой волне."
	game.update_ui()
	if game.course_manager != null:
		game.course_manager.release_queued_events()


func _select_reserve(kind: StringName) -> void:
	if unit_commands.get_reserve_count(kind) <= 0:
		return
	unit_commands.select_reserve_unit(kind)
	_refresh_ui()


func _on_backdrop_gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed \
			or event.button_index != MOUSE_BUTTON_LEFT:
		return
	backdrop.accept_event()
	if unit_commands.selected_reserve_kind.is_empty():
		status_label.text = "Сначала выберите тип отряда в панели."
		return
	var kind := unit_commands.selected_reserve_kind
	var remaining_before := unit_commands.get_reserve_count(kind)
	unit_commands.place_selected_unit(game.get_global_mouse_position())
	var remaining_after := unit_commands.get_reserve_count(kind)
	if remaining_after == 0 and remaining_before > 0 \
			and unit_commands.get_reserve_count(&"swordsman") \
					+ unit_commands.get_reserve_count(&"archer") == 0:
		status_label.text = "Все бойцы размещены. Нажмите «НАЧАТЬ ПОДГОТОВКУ»."
	elif remaining_after == 0 and remaining_before > 0:
		status_label.text = "%s размещены квадратом. Выберите следующий отряд." \
				% unit_commands.unit_name(kind)
	else:
		status_label.text = game.status_label.text
	_refresh_ui()


func _input(event: InputEvent) -> void:
	if not visible or game == null:
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT \
				or event.button_index == MOUSE_BUTTON_MIDDLE:
			if event.pressed:
				if _is_over_deployment_panel(event.position):
					return
				camera_drag_button = event.button_index
			elif camera_drag_button == event.button_index:
				camera_drag_button = MOUSE_BUTTON_NONE
			else:
				return
			get_viewport().set_input_as_handled()
		elif event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP \
				or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			if _is_over_deployment_panel(event.position):
				return
			var zoom_factor := CAMERA_ZOOM_STEP \
					if event.button_index == MOUSE_BUTTON_WHEEL_UP \
					else 1.0 / CAMERA_ZOOM_STEP
			var zoom := clampf(game.camera.zoom.x * zoom_factor, 0.25, 2.2)
			game.camera.zoom = Vector2(zoom, zoom)
			game.camera.force_update_scroll()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and camera_drag_button != MOUSE_BUTTON_NONE:
		game.camera.position -= event.relative / maxf(game.camera.zoom.x, 0.001)
		game.camera.force_update_scroll()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not visible or game == null:
		return
	var direction := Vector2.ZERO
	if Input.is_action_pressed("camera_move_up"):
		direction.y -= 1.0
	if Input.is_action_pressed("camera_move_down"):
		direction.y += 1.0
	if Input.is_action_pressed("camera_move_left"):
		direction.x -= 1.0
	if Input.is_action_pressed("camera_move_right"):
		direction.x += 1.0
	if direction == Vector2.ZERO:
		return
	game.camera.position += direction.normalized() * CAMERA_PAN_SPEED * delta \
			* SettingsManager.get_camera_speed_multiplier() \
			/ maxf(game.camera.zoom.x, 0.001)
	game.camera.force_update_scroll()


func _is_over_deployment_panel(screen_position: Vector2) -> bool:
	var panel := get_node_or_null("Screen/Panel") as Control
	return panel != null and panel.get_global_rect().has_point(screen_position)


func _refresh_ui(_kind: StringName = &"", _remaining: int = 0) -> void:
	if swordsman_button == null:
		return
	var swordsman_count := unit_commands.get_reserve_count(&"swordsman")
	var archer_count := unit_commands.get_reserve_count(&"archer")
	swordsman_button.text = "Мечники со щитами · %d" % swordsman_count
	archer_button.text = "Лучники · %d" % archer_count
	swordsman_button.disabled = swordsman_count <= 0
	archer_button.disabled = archer_count <= 0
	var selected := unit_commands.selected_reserve_kind
	swordsman_button.button_pressed = selected == &"swordsman"
	archer_button.button_pressed = selected == &"archer"
	if selected.is_empty():
		selected_label.text = "Выберите отряд для размещения"
	else:
		selected_label.text = "Выбрано: %s ×%d — щёлкните по месту для строя квадратом" % [
			unit_commands.unit_name(selected), unit_commands.get_reserve_count(selected)
		]
	deployed_label.text = "В замке: мечники %d · лучники %d\nВ резерве: мечники %d · лучники %d" % [
		game._count_kind(&"light_sword"), game._count_kind(&"archer"),
		swordsman_count, archer_count]
	var reserve_count := swordsman_count + archer_count
	start_button.disabled = reserve_count > 0
	start_button.text = "РАССТАВИТЬ ОТРЯДЫ · %d" % reserve_count \
			if reserve_count > 0 else "НАЧАТЬ ПОДГОТОВКУ"


func _fit_panel() -> void:
	var panel := get_node_or_null("Screen/Panel") as PanelContainer
	if panel == null:
		return
	var viewport_size := get_viewport().get_visible_rect().size
	var panel_width := minf(350.0, maxf(0.0, viewport_size.x - 32.0))
	var panel_height := minf(560.0, maxf(0.0, viewport_size.y * 0.72))
	var panel_top := minf(92.0, maxf(24.0, viewport_size.y * 0.12))
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.custom_minimum_size = Vector2(panel_width, 0.0)
	panel.offset_left = 16.0
	panel.offset_top = panel_top
	panel.offset_right = 16.0 + panel_width
	panel.offset_bottom = panel_top + panel_height
