class_name InitialDeploymentMenu
extends CanvasLayer

const PixelThemeScript = preload("res://scripts/pixel_art_theme.gd")

var game: Node2D
var unit_commands: UnitCommandController
var previous_tree_paused := false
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
			PixelThemeScript.panel_style(&"ui", "panel/minimap_frame"))
	backdrop = get_node("Screen/Backdrop") as ColorRect
	backdrop.gui_input.connect(_on_backdrop_gui_input)
	swordsman_button = get_node("Screen/Panel/Margin/Layout/SwordsmanButton") as Button
	archer_button = get_node("Screen/Panel/Margin/Layout/ArcherButton") as Button
	PixelThemeScript.apply_button_skin(swordsman_button, "green")
	PixelThemeScript.apply_button_skin(archer_button, "wood")
	swordsman_button.toggle_mode = true
	archer_button.toggle_mode = true
	selected_label = get_node("Screen/Panel/Margin/Layout/SelectedLabel") as Label
	deployed_label = get_node("Screen/Panel/Margin/Layout/DeployedLabel") as Label
	status_label = get_node("Screen/Panel/Margin/Layout/StatusLabel") as Label
	start_button = get_node("Screen/Panel/Margin/Layout/StartButton") as Button
	PixelThemeScript.apply_button_skin(start_button, "green")
	swordsman_button.pressed.connect(_select_reserve.bind(&"swordsman"))
	archer_button.pressed.connect(_select_reserve.bind(&"archer"))
	start_button.pressed.connect(finish_deployment)
	unit_commands.reserve_changed.connect(_refresh_ui)
	get_viewport().size_changed.connect(_fit_panel)
	_fit_panel()
	_refresh_ui()


func begin_deployment() -> void:
	previous_tree_paused = get_tree().paused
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
	var half_height := minf(224.0, maxf(160.0, viewport_size.y * 0.42))
	panel.offset_top = -half_height
	panel.offset_bottom = half_height
	panel.offset_left = -360.0
	panel.offset_right = -16.0
