extends Node2D
## Основной контроллер. Строительство зданий УДАЛЕНО: экономия держится на еде —
## обозы идут к замку во время осады, рейдеры врага их перехватывают.
## Кнопок на старте нет: мышь (выделение/приказы) + горячие клавиши.
## DEV-режим: F1 справка, F3 отладка, F4 волна, F5 зачистка, F6 ресурсы,
## F9 скорость времени, F10 обоз, F12 рестарт.
## U — галерея меню (все сразу), I — меню по одному, P — код позиций.

signal initialization_finished

const WorldMapScript = preload("res://scripts/world_map.gd")
const SaveManagerScript = preload("res://scripts/save_manager.gd")
const FortificationSystem = preload("res://scripts/worldgen/fortification_system.gd")
const PixelThemeScript = preload("res://scripts/pixel_art_theme.gd")
const UnitSpatialIndexScript = preload("res://scripts/unit_spatial_index.gd")
const UnitPathRequestQueueScript = preload("res://scripts/unit_path_request_queue.gd")
const ObjectPoolScript = preload("res://scripts/object_pool.gd")
const GameConfigScript = preload("res://scripts/game_config.gd")
const DiplomaticManagerScript = preload("res://scripts/diplomatic_manager.gd")
const CampaignAtlasScript = preload("res://scripts/campaign_atlas.gd")
const CampaignUIControllerScript = preload("res://scripts/campaign_ui_controller.gd")
const HistoricalEventManagerScript = preload("res://scripts/historical_event_manager.gd")
const BattleUnitScene = preload("res://scenes/units/battle_unit.tscn")
const TownResidentScene = preload("res://scenes/units/town_resident.tscn")
const ArrowProjectileScene = preload("res://scenes/units/arrow_projectile.tscn")
const DevMenuGalleryScript = preload("res://scripts/dev_menu_gallery.gd")
const STARTING_FOOD := 1200.0
const MAP_SIZES := [
	Vector2i(128, 92),
	Vector2i(144, 102),
	Vector2i(192, 132),
]
const UNIT_SPATIAL_REFRESH_INTERVAL := 0.12
const MAX_UNIT_PATH_REQUESTS_PER_FRAME := 4
const UI_REFRESH_INTERVAL := 0.2
const CAMERA_PAN_SPEED := 600.0
const COURSE_AURA_UPDATE_INTERVAL := 0.25
const UNIT_POOL_CAPACITY := 256
const PROJECTILE_POOL_CAPACITY := 128
const POOL_PREWARM_BATCH_SIZE := 8
const UNIT_POOL_WARMUP_KINDS: Array[StringName] = [
	&"shield", &"light_sword", &"pikeman", &"archer", &"crossbow",
	&"light_cavalry", &"heavy_cavalry", &"enemy_general",
	&"enemy_catapult", &"enemy_trebuchet",
]

var starting_food := GameConfigScript.runtime_float("economy/starting_food", STARTING_FOOD)
var unit_spatial_refresh_interval := GameConfigScript.runtime_float(
		"timers/unit_spatial_refresh", UNIT_SPATIAL_REFRESH_INTERVAL)
var max_unit_path_requests_per_frame := GameConfigScript.runtime_int(
		"timers/path_requests_per_frame", MAX_UNIT_PATH_REQUESTS_PER_FRAME)
var ui_refresh_interval := GameConfigScript.runtime_float(
		"timers/ui_refresh", UI_REFRESH_INTERVAL)
var camera_pan_speed := GameConfigScript.runtime_float(
		"camera/pan_speed", CAMERA_PAN_SPEED)
var course_aura_update_interval := GameConfigScript.runtime_float(
		"timers/course_aura_update", COURSE_AURA_UPDATE_INTERVAL)
var course_aura_radius := GameConfigScript.runtime_float("aura/radius", 120.0)
var unit_pool_capacity := GameConfigScript.runtime_int(
		"pools/unit_capacity", UNIT_POOL_CAPACITY)
var projectile_pool_capacity := GameConfigScript.runtime_int(
		"pools/projectile_capacity", PROJECTILE_POOL_CAPACITY)
var pool_prewarm_batch_size := GameConfigScript.runtime_int(
		"pools/prewarm_batch_size", POOL_PREWARM_BATCH_SIZE)

var world_map: WorldMap
var save_manager: SaveManager
var director: AIDirector
var council: ReinforcementCouncil
var supply_routes_menu: SupplyRoutesMenu
var deployment_menu: InitialDeploymentMenu
var course_manager: PoliticalCourseManager
var historical_event_manager: HistoricalEventManager
var course_window
var diplomatic_manager
var diplomatic_window
var campaign_ui
## Припасы из совета: стрелы/броня/оружие — стековые бонусы гарнизону.
var supply_stocks := {"arrows": 0, "armor": 0, "weapons": 0}
## Прокачка из Военного совета: уровни улучшений на всю партию.
var upgrade_levels := {"walls": 0, "garrison": 0, "marksmen": 0, "smithy": 0, "spirit": 0, "granary": 0}
## Каталог улучшений: id, метка, описание, макс. уровень, цена за уровень.
const UPGRADE_CATALOG := [
	{"id": "walls", "branch": "defense", "label": "Защита от лестниц",
		"desc": "Вражеским отрядам нужно на 15% больше времени для подъёма за уровень",
		"levels": 3, "cost": [60, 100, 160]},
	{"id": "garrison", "branch": "defense", "label": "Щиты гарнизона",
		"desc": "Защитники +3% блока за уровень",
		"requires": {"walls": 1},
		"levels": 3, "cost": [50, 90, 140]},
	{"id": "smithy", "branch": "army", "label": "Кузница",
		"desc": "Всё войско +5% урона за уровень",
		"levels": 2, "cost": [80, 140]},
	{"id": "marksmen", "branch": "army", "label": "Стрельба",
		"desc": "Лучники и арбалетчики +10% урона за уровень",
		"requires": {"smithy": 1},
		"levels": 3, "cost": [55, 95, 150]},
	{"id": "spirit", "branch": "army", "label": "Боевой дух",
		"desc": "Скорость атаки +8% за уровень",
		"requires": {"marksmen": 1},
		"levels": 2, "cost": [70, 120]},
	{"id": "granary", "branch": "economy", "label": "Амбар",
		"desc": "+30 еды после каждой волны за уровень",
		"levels": 2, "cost": [40, 70]},
]
var rng := RandomNumberGenerator.new()

var resources := {
	"gold": 120,
	"food": starting_food,
	"population": 30,
	"wood": 300,
	"stone": 180,
}

var wave := 0
var build_time := 45.0
var current_phase := &"build"
var active_save_slot := 1
var save_new_game_on_start := false
var paused := false
var paused_by_menu := false
var score := 0
var victory_wave_target := 10
var elapsed_time := 0.0
var difficulty_level := 1
var game_map_size := 1
var configured_save_slot := 1
var tutorial_enabled := true
var fast_resources_enabled := false
var campaign_mode := false
var map_ambience: Array[String] = []
var starving := false
var course_aura_timer := 0.0
var unit_spatial_timer := 0.0
var ui_refresh_timer := 0.0
var unit_spatial_index := UnitSpatialIndexScript.new()
var unit_path_request_queue := UnitPathRequestQueueScript.new()
var unit_spatial_hash: Dictionary:
	get:
		return unit_spatial_index.cells
	set(value):
		unit_spatial_index.cells = value
var unit_path_requests: Array[int]:
	get:
		return unit_path_request_queue.pending_ids
	set(value):
		unit_path_request_queue.pending_ids = value
var unit_path_request_head:
	get:
		return unit_path_request_queue.head
	set(value):
		unit_path_request_queue.head = value
var queued_unit_path_units: Dictionary:
	get:
		return unit_path_request_queue.pending_units
	set(value):
		unit_path_request_queue.pending_units = value
var battle_unit_pool_store := ObjectPoolScript.new()
var ranged_projectile_pool_store := ObjectPoolScript.new()
var battle_unit_pool: Array[BattleUnit]:
	get:
		return battle_unit_pool_store.items
	set(value):
		battle_unit_pool_store.items = value
var ranged_projectile_pool: Array[ArrowProjectile]:
	get:
		return ranged_projectile_pool_store.items
	set(value):
		ranged_projectile_pool_store.items = value
var battle_unit_pool_ready:
	get:
		return battle_unit_pool_store.ready
	set(value):
		battle_unit_pool_store.ready = value
var initialization_complete := false
var camera: Camera2D
var ui: CanvasLayer
var status_label: Label
var resource_label: Label
var phase_label: Label
var save_bar: GridContainer
var pause_panel: PanelContainer
var map_renderer: MapRenderer
var unit_commands: UnitCommandController
var hud: GameHUD
var menu_gallery: DevMenuGallery
var debug_visible := false
var loading_layer: CanvasLayer
var loading_label: Label
var loading_bar: ProgressBar
## Ворота замка: открыты по умолчанию; закрытые блокируют проход юнитов.
var gate_open := true


func _ensure_object_pools() -> void:
	if battle_unit_pool_store.capacity != unit_pool_capacity:
		battle_unit_pool_store.configure(unit_pool_capacity)
	if ranged_projectile_pool_store.capacity != projectile_pool_capacity:
		ranged_projectile_pool_store.configure(projectile_pool_capacity)


func _ready() -> void:
	set_process(false)
	_ensure_object_pools()
	_create_loading_overlay()
	await _yield_loading_frame()
	rng.randomize()
	world_map = WorldMapScript.new()
	save_manager = SaveManagerScript.new()
	apply_pending_setup()
	var selected_size: Vector2i = MAP_SIZES[game_map_size]
	_set_loading_progress(5.0, "Генерация ландшафта и крепости…")
	await _yield_loading_frame()
	world_map.generate(selected_size.x, selected_size.y, 0)
	_set_loading_progress(26.0, "Подготовка навигационной сетки…")
	await _yield_loading_frame()
	for nav_mode in range(4):
		world_map.prepare_navigation_mode(nav_mode)
		_set_loading_progress(30.0 + float(nav_mode + 1) * 6.0,
				"Расчёт маршрутов (%d/4)…" % (nav_mode + 1))
		await _yield_loading_frame()
	map_ambience = _get_map_ambience()
	camera = get_node("Camera2D") as Camera2D
	camera.position = world_map.to_world(world_map.castle_position)
	camera.zoom = Vector2(0.55, 0.55)
	map_renderer = get_node("MapRenderer") as MapRenderer
	_set_loading_progress(56.0, "Подготовка изображения карты…")
	await _yield_loading_frame()
	map_renderer.setup(world_map.columns, world_map.rows)
	unit_commands = get_node("UnitCommandController") as UnitCommandController
	unit_commands.setup(self)
	create_ui()
	director = get_node("AIDirector") as AIDirector
	director.setup(self)
	director.warning.connect(hud.add_warning)
	course_manager = get_node("PoliticalCourseManager") as PoliticalCourseManager
	course_manager.setup(self)
	historical_event_manager = HistoricalEventManagerScript.new()
	historical_event_manager.name = "HistoricalEventManager"
	add_child(historical_event_manager)
	historical_event_manager.setup(self, course_manager)
	course_window = get_node("UI/PoliticalCourseWindow")
	course_window.setup(course_manager)
	diplomatic_manager = DiplomaticManagerScript.new()
	diplomatic_manager.setup(self, course_manager)
	diplomatic_window = get_node("UI/DiplomaticWindow")
	diplomatic_window.setup(diplomatic_manager, course_manager)
	campaign_ui = CampaignUIControllerScript.new()
	campaign_ui.setup(self, course_window, diplomatic_window)
	council = get_node("UI/ReinforcementCouncil") as ReinforcementCouncil
	council.setup(self)
	supply_routes_menu = get_node("UI/SupplyRoutesMenu") as SupplyRoutesMenu
	supply_routes_menu.setup(self)
	deployment_menu = get_node("UI/DeploymentMenu") as InitialDeploymentMenu
	deployment_menu.setup(self, unit_commands)
	unit_commands.reset_deployment_reserve()
	_spawn_town_residents()
	apply_supply_buffs()
	if campaign_mode and course_manager.enabled:
		historical_event_manager.begin_campaign()
		course_manager.begin_campaign()
		course_manager.events_held = true
	current_phase = &"build"
	queue_redraw()
	add_to_group("game_world")
	Sfx.music_for("build", "", false, 1, map_ambience)
	_setup_menu_gallery()
	deployment_menu.begin_deployment()
	await _prewarm_runtime_pools()
	_set_loading_progress(100.0, "Готово")
	await _yield_loading_frame()
	if is_instance_valid(loading_layer):
		loading_layer.queue_free()
	loading_layer = null
	loading_label = null
	loading_bar = null
	set_process(true)
	if save_new_game_on_start:
		call_deferred("_save_initial_game")
	initialization_complete = true
	initialization_finished.emit()


func _create_loading_overlay() -> void:
	loading_layer = CanvasLayer.new()
	loading_layer.layer = 100
	add_child(loading_layer)

	var background := ColorRect.new()
	background.color = Color(0.035, 0.045, 0.055, 0.96)
	background.mouse_filter = Control.MOUSE_FILTER_STOP
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	loading_layer.add_child(background)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	loading_layer.add_child(center)

	var panel := PanelContainer.new()
	panel.name = "LoadingPanel"
	panel.custom_minimum_size = Vector2(560.0, 188.0)
	panel.theme = PixelThemeScript.create_theme()
	panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	panel.add_theme_stylebox_override("panel",
			PixelThemeScript.panel_style(&"ui", "panel/minimap_frame"))
	center.add_child(panel)

	var content := VBoxContainer.new()
	content.name = "Layout"
	content.add_theme_constant_override("separation", 10)
	panel.add_child(content)
	var title := Label.new()
	title.name = "Title"
	title.text = "ПОДГОТОВКА К ОСАДЕ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(0.98, 0.84, 0.5))
	title.add_theme_color_override("font_outline_color", Color(0.18, 0.12, 0.08))
	title.add_theme_constant_override("outline_size", 2)
	content.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "Собираем дружину и укрепляем стены"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 16)
	subtitle.add_theme_color_override("font_color", Color(0.78, 0.75, 0.66))
	content.add_child(subtitle)
	loading_label = Label.new()
	loading_label.name = "Status"
	loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading_label.add_theme_font_size_override("font_size", 18)
	loading_label.add_theme_color_override("font_color", Color(0.94, 0.9, 0.8))
	content.add_child(loading_label)
	loading_bar = ProgressBar.new()
	loading_bar.name = "Progress"
	loading_bar.min_value = 0.0
	loading_bar.max_value = 100.0
	loading_bar.show_percentage = true
	loading_bar.custom_minimum_size = Vector2(480.0, 34.0)
	loading_bar.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	loading_bar.add_theme_stylebox_override("background",
			PixelThemeScript.panel_style(&"ui", "bar/frame"))
	var fill_style := StyleBoxTexture.new()
	fill_style.texture = PixelThemeScript.frame_texture(&"ui", "bar/fill_gold")
	loading_bar.add_theme_stylebox_override("fill", fill_style)
	loading_bar.add_theme_color_override("font_color", Color.WHITE)
	loading_bar.add_theme_font_size_override("font_size", 16)
	content.add_child(loading_bar)
	_set_loading_progress(0.0, "Подготовка загрузки…")


func _set_loading_progress(progress: float, message: String) -> void:
	if not is_instance_valid(loading_layer):
		return
	loading_label.text = message
	loading_bar.value = clampf(progress, 0.0, 100.0)


func _yield_loading_frame() -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw


func _prewarm_runtime_pools() -> void:
	ArrowProjectile.preload_resources()
	CampaignAtlasScript.preload_all()
	for index in unit_pool_capacity:
		var unit := BattleUnitScene.instantiate() as BattleUnit
		unit.game_ref = self
		var kind: StringName = UNIT_POOL_WARMUP_KINDS[
				index % UNIT_POOL_WARMUP_KINDS.size()]
		var faction: StringName = &"defender" if index % 2 == 0 else &"enemy"
		unit.configure(faction, kind)
		unit.prepare_for_pool()
		add_child(unit)
		battle_unit_pool.append(unit)
		if (index + 1) % pool_prewarm_batch_size == 0:
			var progress := 60.0 + 26.0 * float(index + 1) \
					/ float(unit_pool_capacity)
			_set_loading_progress(progress, "Подготовка бойцов (%d/%d)…" % [
					index + 1, unit_pool_capacity])
			await _yield_loading_frame()

	for index in projectile_pool_capacity:
		var projectile := ArrowProjectileScene.instantiate() as ArrowProjectile
		projectile.hide()
		projectile.set_process(false)
		add_child(projectile)
		ranged_projectile_pool.append(projectile)
		if (index + 1) % pool_prewarm_batch_size == 0:
			var progress := 86.0 + 10.0 * float(index + 1) \
					/ float(projectile_pool_capacity)
			_set_loading_progress(progress, "Прогрев снарядов (%d/%d)…" % [
					index + 1, projectile_pool_capacity])
			await _yield_loading_frame()

	if Sfx.has_method("preload_runtime_resources"):
		Sfx.resource_preload_progress.connect(_on_audio_resource_preload_progress)
		await Sfx.preload_runtime_resources()
		Sfx.resource_preload_progress.disconnect(_on_audio_resource_preload_progress)
	battle_unit_pool_ready = battle_unit_pool.size() == unit_pool_capacity
	_set_loading_progress(99.0, "Проверка игровых ресурсов…")
	await _yield_loading_frame()


func _on_audio_resource_preload_progress(progress: float) -> void:
	var percent := 97.0 + clampf(progress, 0.0, 1.0) * 2.0
	_set_loading_progress(percent, "Предзагрузка звуков…")


## DEV-галерея меню (U/I/P): показывает все меню поверх 2D-сцены для просмотра
## и правки. Совет — полноэкранный, поэтому только в режиме «по одному» (I).
func _setup_menu_gallery() -> void:
	menu_gallery = DevMenuGalleryScript.new()
	add_child(menu_gallery)
	menu_gallery.setup([
		{"name": "Пауза (Esc)", "node": hud.pause_panel, "draggable": true, "code": "pause_panel"},
		{"name": "Справка (F1)", "node": hud.help_panel, "draggable": true, "code": "help_panel"},
		{"name": "Сохранение (F2)", "node": hud.save_bar, "draggable": true, "code": "save_bar"},
		{"name": "DEV-панель (F3)", "node": hud.debug_panel, "draggable": true, "code": "debug_panel"},
		{"name": "Лента событий", "node": hud.warning_feed, "draggable": true, "code": "warning_feed"},
		{"name": "Команды войск", "node": hud.command_bar, "draggable": false, "code": "command_bar"},
		{"name": "Щиты отрядов", "node": hud.unit_bar, "draggable": false, "code": ""},
		{"name": "Военный совет (C)", "node": council, "draggable": false, "code": "",
			"solo_only": true,
			"show": func(): council.open("⚑ Военный совет — просмотр"),
			"hide": func(): council.close()},
		{"name": "Карта поставок (M)", "node": supply_routes_menu, "draggable": false, "code": "",
			"solo_only": true,
			"show": func(): supply_routes_menu.open(),
			"hide": func(): supply_routes_menu.close()},
	], true)


func apply_pending_setup() -> void:
	var menu_script := load("res://scripts/menu.gd")
	var config: Dictionary = menu_script.pending_config
	if config.is_empty():
		return
	difficulty_level = int(config["difficulty"])
	game_map_size = int(config["map_size"])
	configured_save_slot = int(config["save_slot"])
	active_save_slot = configured_save_slot
	victory_wave_target = int(config["wave_count"]) if int(config["wave_count"]) > 0 else 999
	tutorial_enabled = bool(config["tutorial"])
	fast_resources_enabled = bool(config["fast_resources"])
	campaign_mode = bool(config.get("campaign_mode", false))
	save_new_game_on_start = true
	menu_script.pending_config.clear()


func create_ui() -> void:
	hud = get_node("UI/GameHUD") as GameHUD
	hud.setup(self, unit_commands)
	ui = hud
	status_label = hud.status_label
	resource_label = hud.resource_label
	phase_label = hud.phase_label
	save_bar = hud.save_bar
	pause_panel = hud.pause_panel
	update_ui()


func castle_center() -> Vector2:
	return world_map.to_world(world_map.castle_position)


func _get_map_ambience() -> Array[String]:
	var result: Array[String] = []
	if not world_map.river_cells.is_empty():
		result.append("amb_river")
	var forest_cells := 0
	for y in range(world_map.rows):
		for x in range(world_map.columns):
			if world_map.get_tile(x, y) == WorldMap.Tile.FOREST:
				forest_cells += 1
				if forest_cells >= 16:
					result.append("amb_forest")
					break
		if forest_cells >= 16:
			break
	for building: Dictionary in world_map.buildings:
		if str(building.get("kind", "")) == "market":
			result.append("amb_market")
			break
	return result


func deploy_siege_ladder(cell: Vector2i,
		approach_cell: Vector2i = Vector2i.ZERO) -> void:
	if map_renderer == null:
		return
	var ladder_exists := map_renderer.siege_ladders.has(cell)
	map_renderer.add_siege_ladder(cell, approach_cell)
	if not ladder_exists and map_renderer.siege_ladders.has(cell):
		Sfx.siege_engine("ladder", "attach", world_map.to_world(cell))


func enemy_ladder_climb_multiplier() -> float:
	return 1.0 + 0.15 * float(upgrade_levels.get("walls", 0))


func get_wagons() -> Array:
	return director.get_wagons() if director != null else []


func get_units_near(position: Vector2, radius: float,
		faction: StringName = &"") -> Array:
	var nearby: Array = []
	get_units_near_into(position, radius, nearby, faction)
	return nearby


func get_units_near_into(position: Vector2, radius: float, results: Array,
		faction: StringName = &"") -> void:
	if unit_spatial_index.is_empty():
		_refresh_unit_spatial_hash()
	unit_spatial_index.query_into(position, radius, results, faction)


func _refresh_unit_spatial_hash() -> void:
	unit_spatial_index.rebuild(get_tree().get_nodes_in_group("battle_units"))


func on_wagon_arrived(food: float) -> void:
	if course_manager != null and course_manager.enabled:
		food *= course_manager.get_modifier("wagon_food_mult")
	resources["food"] = float(resources["food"]) + food
	hud.add_warning("🛒 Обоз дошёл до замка: +%d еды" % int(food))


func on_general_slain() -> void:
	score += 150
	if course_manager != null and course_manager.enabled:
		course_manager.add_will(1)


func _unhandled_input(event: InputEvent) -> void:
	if not initialization_complete:
		return
	if course_manager != null and course_manager.is_event_open():
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT:
			unit_commands.handle_input(event)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera.zoom = Vector2(
				clampf(camera.zoom.x * 1.1, 0.25, 2.2),
				clampf(camera.zoom.y * 1.1, 0.25, 2.2)
			)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera.zoom = Vector2(
				clampf(camera.zoom.x / 1.1, 0.25, 2.2),
				clampf(camera.zoom.y / 1.1, 0.25, 2.2)
			)
	elif event is InputEventMouseButton and not event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			unit_commands.handle_input(event)
	elif event is InputEventMouseMotion:
		unit_commands.handle_input(event)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.is_action_pressed("game_cancel"):
			if supply_routes_menu != null and supply_routes_menu.visible:
				supply_routes_menu.close()
			elif council != null and council.visible:
				council.close()
			else:
				toggle_pause()
		elif event.is_action_pressed("game_help"):
			hud.toggle_help()
		elif event.is_action_pressed("game_save"):
			save_slot(active_save_slot)
		elif event.is_action_pressed("game_debug"):
			toggle_debug()
		elif event.is_action_pressed("game_next_wave"):
			dev_next_wave()
		elif event.is_action_pressed("game_clear_enemies"):
			dev_clear_enemies()
		elif event.is_action_pressed("game_add_resources"):
			dev_resources()
		elif event.is_action_pressed("game_timescale"):
			dev_timescale()
		elif event.is_action_pressed("game_spawn_wagon"):
			dev_spawn_wagon()
		elif event.is_action_pressed("game_fullscreen"):
			toggle_fullscreen()
		elif event.is_action_pressed("game_restart"):
			restart_current_game()
		elif event.is_action_pressed("game_council"):
			toggle_council()
		elif event.is_action_pressed("game_supply_routes"):
			toggle_supply_routes()
		elif event.is_action_pressed("game_toggle_gate"):
			toggle_gate()


## ---------- DEV-режим (проверка нововведений без ожидания) ----------

func toggle_debug() -> void:
	debug_visible = not debug_visible
	hud.set_debug_visible(debug_visible)


func dev_next_wave() -> void:
	if current_phase == &"build":
		start_siege()
	else:
		status_label.text = "DEV: осада уже идёт"


func dev_clear_enemies() -> void:
	for unit in get_tree().get_nodes_in_group("battle_units"):
		if unit is BattleUnit and unit.faction == &"enemy" and is_instance_valid(unit):
			recycle_battle_unit(unit)
	status_label.text = "DEV: враги зачищены"


func dev_resources() -> void:
	resources["food"] = float(resources["food"]) + 1000.0
	resources["gold"] = int(resources["gold"]) + 500
	status_label.text = "DEV: +1000 еды, +500 золота"


func dev_timescale() -> void:
	var scale := 3.0 if Engine.time_scale < 2.0 else 1.0
	Engine.time_scale = scale
	if hud != null:
		hud.update_speed_buttons()
	status_label.text = "DEV: скорость времени ×%d" % int(scale)


func dev_spawn_wagon() -> void:
	if director != null:
		director._spawn_wagon()
		status_label.text = "DEV: обоз отправлен"


func toggle_fullscreen() -> void:
	if DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN,
			DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func start_siege() -> void:
	if current_phase == &"siege":
		status_label.text = "Осада уже идёт"
		return
	if course_manager != null and course_manager.has_pending_invasion() \
			and course_manager.delayed_invasion_seconds > 0.0:
		return
	current_phase = &"siege"
	wave += 1
	build_time = 0.0
	if course_manager != null:
		course_manager.on_wave_started(wave)
	var steppe_wave := campaign_mode and course_manager != null \
			and ((course_manager.current_year >= 995 \
			and course_manager.current_year <= 1008) \
			or course_manager.has_pending_invasion())
	Sfx.music_for("siege", "", steppe_wave, wave, map_ambience)
	Sfx.wave_start("pecheneg" if steppe_wave else "rus",
			wave >= victory_wave_target)
	status_label.text = "Волна %d началась!" % wave
	if director != null:
		var event_invasion: Dictionary = course_manager.take_pending_invasion() \
				if course_manager != null else {}
		if event_invasion.is_empty():
			director.launch_wave(wave)
		else:
			director.launch_event_invasion(event_invasion.get("units", {}))
	apply_supply_buffs()
	map_renderer.add_siege_equipment(wave, world_map.columns, world_map.rows)
	update_ui()
	if hud != null:
		hud.show_wave_start_notification(wave)


func _spawn_town_residents() -> void:
	var walk_cells: Array[Vector2i] = []
	var bounds := world_map.castle_cell_bounds()
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var cell := Vector2i(x, y)
			if not world_map.castle_contains_cell(cell):
				continue
			var tile: int = world_map.get_tile(x, y)
			if tile in [WorldMap.Tile.COURTYARD, WorldMap.Tile.ROAD]:
				walk_cells.append(cell)
	var homes: Array[Dictionary] = []
	for building in world_map.buildings:
		if bool(building.get("residence", false)):
			var door_cell: Vector2i = building["door_cell"]
			if world_map.is_cell_passable(door_cell, gate_open):
				homes.append(building)
	if walk_cells.is_empty() or homes.is_empty():
		push_warning("Castle town has no walkable cells or resident houses")
		return
	var resident_random := RandomNumberGenerator.new()
	resident_random.seed = world_map.seed_value + 991
	var resident_kinds := [
		"farmer", "peasant_man", "peasant_woman", "child",
		"merchant", "blacksmith", "builder", "priest",
	]
	var resident_count := clampi(homes.size() + 2, 8, 12)
	for index in resident_count:
		var resident = TownResidentScene.instantiate()
		var kind: String = resident_kinds[
				resident_random.randi_range(0, resident_kinds.size() - 1)]
		var palette: String = ["a", "b", "c", "d"][
				resident_random.randi_range(0, 3)]
		resident.call("setup", world_map, walk_cells, homes, kind, palette,
				resident_random)
		resident.position = world_map.to_world(
				walk_cells[resident_random.randi_range(0, walk_cells.size() - 1)])
		add_child(resident)


func spawn_unit(kind: StringName, faction: StringName, position: Vector2) -> BattleUnit:
	_ensure_object_pools()
	var unit: BattleUnit = battle_unit_pool_store.acquire() as BattleUnit
	if unit == null and not battle_unit_pool_ready:
		unit = BattleUnitScene.instantiate() as BattleUnit
	elif unit == null:
		push_error("Battle unit pool exhausted; increase unit_pool_capacity")
		return null
	unit.configure(faction, kind)
	unit.game_ref = self
	if faction == &"defender" and course_manager != null \
			and course_manager.enabled and kind in [&"archer", &"crossbow", &"horse_archer"]:
		unit.wall_archer_range_mult = course_manager.get_modifier(
				"wall_archer_range_mult")
	if faction == &"enemy" and course_manager != null and course_manager.enabled \
			and kind in [&"enemy_cav", &"enemy_champion", &"enemy_general"]:
		unit.course_speed_mult = course_manager.get_modifier("enemy_cavalry_speed_mult")
	unit.position = world_map.nearest_passable_world(position, gate_open)
	if faction == &"defender":
		unit.order_mode = &"hold"
		unit.morale_mult = _current_morale_multiplier()
	unit.add_to_group("battle_units")
	if not unit.is_inside_tree():
		add_child(unit)
	unit_spatial_timer = 0.0
	unit_spatial_hash.clear()
	return unit


func recycle_battle_unit(unit: BattleUnit) -> void:
	_ensure_object_pools()
	if not is_instance_valid(unit) or unit.in_object_pool:
		return
	if not battle_unit_pool_ready:
		unit.queue_free()
		return
	unit_path_request_queue.forget(unit)
	if unit_commands != null:
		unit_commands.forget_unit(unit)
	unit.prepare_for_pool()
	if not battle_unit_pool_store.recycle(unit):
		unit.queue_free()
		return
	unit_spatial_timer = 0.0
	unit_spatial_hash.clear()


func queue_unit_path_request(unit: BattleUnit) -> void:
	unit_path_request_queue.queue(unit)


func _process_unit_path_requests() -> void:
	unit_path_request_queue.process(max_unit_path_requests_per_frame)


func acquire_ranged_projectile() -> ArrowProjectile:
	_ensure_object_pools()
	var pooled_projectile: Variant = ranged_projectile_pool_store.acquire()
	if is_instance_valid(pooled_projectile):
		return pooled_projectile as ArrowProjectile
	if not battle_unit_pool_ready:
		var new_projectile := ArrowProjectileScene.instantiate() as ArrowProjectile
		add_child(new_projectile)
		return new_projectile
	push_error("Ranged projectile pool exhausted; increase projectile_pool_capacity")
	return null


func recycle_ranged_projectile(projectile: ArrowProjectile) -> void:
	_ensure_object_pools()
	if not is_instance_valid(projectile) or not projectile.deactivate():
		return
	if not ranged_projectile_pool_store.recycle(projectile):
		projectile.queue_free()


## ---------- Ворота и стены ----------

func toggle_gate() -> void:
	gate_open = not gate_open
	if map_renderer != null:
		map_renderer.set_gate_closed(not gate_open)
	elif world_map != null:
		world_map.set_gate_open(gate_open)
	var text := "Ворота закрыты — враг не пройдёт" if not gate_open else "Ворота открыты"
	status_label.text = text
	hud.add_warning("🚪 " + text)


func upgrade_castle_to_stone() -> bool:
	if not FortificationSystem.upgrade_to_stone(world_map, resources):
		status_label.text = "Не хватает ресурсов или замок уже каменный"
		return false
	map_renderer.refresh_fortifications()
	if hud != null:
		hud.update_resource_display()
	status_label.text = "Стены, башни и ворота улучшены до камня"
	return true


func build_castle_gatehouse(edge_index: int) -> bool:
	if current_phase != &"build":
		status_label.text = "Ворота можно строить только между волнами"
		return false
	if not FortificationSystem.build_gatehouse(world_map, edge_index, resources):
		status_label.text = "Нельзя построить gatehouse на этом участке или не хватает ресурсов"
		return false
	FortificationSystem.set_gates_open(world_map, gate_open)
	map_renderer.refresh_fortifications()
	if hud != null:
		hud.update_resource_display()
	status_label.text = "На участке %d построены углублённые ворота" % (edge_index + 1)
	return true


func build_castle_gatehouse_at(world_position: Vector2) -> bool:
	var edge_index := world_map.wall_segment_index_at(world_position)
	if edge_index < 0:
		status_label.text = "Выберите точку на стене"
		return false
	return build_castle_gatehouse(edge_index)


## ---------- Военный совет: прокачка, наём, припасы ----------

func toggle_council() -> void:
	if council == null:
		return
	if current_phase != &"build":
		status_label.text = "Военный совет доступен только между волнами (C)"
		return
	if council.visible:
		council.close()
	else:
		if supply_routes_menu != null and supply_routes_menu.visible:
			supply_routes_menu.close()
		council.open("⚑ Военный совет — волна %d отражена" % wave)


func toggle_supply_routes() -> void:
	if supply_routes_menu != null:
		supply_routes_menu.toggle()


## Покупка улучшения: true — куплено (золото списано, эффект применён).
func apply_upgrade(id: String) -> bool:
	var spec: Dictionary = {}
	for entry in UPGRADE_CATALOG:
		if str(entry["id"]) == id:
			spec = entry
			break
	if spec.is_empty():
		return false
	var level := int(upgrade_levels.get(id, 0))
	if level >= int(spec["levels"]):
		return false
	if not upgrade_requirements_met(id):
		return false
	var price := int(spec["cost"][level])
	if int(resources["gold"]) < price:
		return false
	resources["gold"] = int(resources["gold"]) - price
	upgrade_levels[id] = level + 1
	_apply_upgrade_effects(id, level + 1)
	return true


func upgrade_requirements_met(id: String) -> bool:
	var current_level := int(upgrade_levels.get(id, 0))
	if current_level > 0:
		return true
	for spec in UPGRADE_CATALOG:
		if str(spec["id"]) != id:
			continue
		var requirements: Dictionary = spec.get("requires", {})
		for prerequisite_id in requirements:
			if int(upgrade_levels.get(str(prerequisite_id), 0)) \
					< int(requirements[prerequisite_id]):
				return false
		return true
	return false


func _apply_upgrade_effects(id: String, level: int) -> void:
	match id:
		"granary":
			resources["food"] = float(resources["food"]) + 30.0 * float(level)
	# Боевые улучшения бойцам применяет apply_supply_buffs.
	apply_supply_buffs()


func apply_course_upgrade(id: String, levels: int) -> void:
	var spec: Dictionary = {}
	for entry: Dictionary in UPGRADE_CATALOG:
		if str(entry["id"]) == id:
			spec = entry
			break
	if spec.is_empty():
		push_error("Unknown political-course upgrade: %s" % id)
		return
	for _index in maxi(0, levels):
		var current_level := int(upgrade_levels.get(id, 0))
		if current_level >= int(spec["levels"]):
			return
		upgrade_levels[id] = current_level + 1
		_apply_upgrade_effects(id, current_level + 1)


## Точка входа подкреплений: южный конец дороги у ворот (зп карты).
func reinforcement_entry_point() -> Vector2:
	return Vector2(world_map.castle_position.x * WorldMap.TILE_SIZE,
			world_map.rows * WorldMap.TILE_SIZE - 22.0)


func on_reinforcement_arrived(payload: Dictionary, castle_name: String) -> void:
	var parts: Array = []
	var entry := reinforcement_entry_point()
	for unit_order in payload["units"]:
		var kind := StringName(str(unit_order["kind"]))
		var count := int(unit_order["count"])
		for i in count:
			spawn_unit(kind, &"defender", entry + Vector2(
					rng.randf_range(-46.0, 46.0), rng.randf_range(-130.0, -18.0)))
		var kind_text := str(unit_order["kind"])
		if council != null:
			kind_text = council.kind_label(kind_text)
		parts.append("%s ×%d" % [kind_text, count])
	for supply in payload["supplies"]:
		var supply_type := str(supply["type"])
		var amount := int(supply["amount"])
		if supply_type == "food":
			if course_manager != null and course_manager.enabled:
				amount = int(round(float(amount)
						* course_manager.get_modifier("wagon_food_mult")))
			resources["food"] = float(resources["food"]) + float(amount)
			parts.append("еда +%d" % amount)
		else:
			supply_stocks[supply_type] = int(supply_stocks.get(supply_type, 0)) + amount
			parts.append("%s +%d" % [supply_type, amount])
	apply_supply_buffs()
	hud.add_warning("🚩 Подкрепление из %s: %s" % [castle_name, ", ".join(parts)])
	update_ui()


## Пересчёт бонусов припасов и прокачки всем защитникам.
func apply_supply_buffs() -> void:
	var course_modifiers: Dictionary = {}
	if course_manager != null and course_manager.enabled:
		course_modifiers = course_manager.get_modifiers()
	var enemy_cavalry_speed := float(course_modifiers.get(
			"enemy_cavalry_speed_mult", 1.0))
	var smithy_l := float(upgrade_levels.get("smithy", 0))
	var marksmen_l := float(upgrade_levels.get("marksmen", 0))
	var garrison_l := float(upgrade_levels.get("garrison", 0))
	var spirit_l := float(upgrade_levels.get("spirit", 0))
	var wall_archer_range := float(course_modifiers.get("wall_archer_range_mult", 1.0))
	for unit in get_tree().get_nodes_in_group("battle_units"):
		if not unit is BattleUnit or not is_instance_valid(unit):
			continue
		unit.wall_archer_range_mult = wall_archer_range \
				if unit.faction == &"defender" and unit.unit_kind in [
					&"archer", &"crossbow", &"horse_archer"] else 1.0
		unit.course_speed_mult = enemy_cavalry_speed \
				if unit.faction == &"enemy" and unit.unit_kind in [
					&"enemy_cav", &"enemy_champion", &"enemy_general"] else 1.0
		if unit.faction == &"defender":
			var mult := 1.0 + 0.05 * minf(float(supply_stocks["weapons"]), 10.0) \
					+ 0.05 * smithy_l
			if unit.unit_kind in [&"archer", &"crossbow", &"horse_archer"]:
				mult += 0.08 * minf(float(supply_stocks["arrows"]), 8.0) + 0.10 * marksmen_l
				mult *= float(course_modifiers.get("ranged_damage_mult", 1.0))
			else:
				mult *= float(course_modifiers.get("melee_damage_mult", 1.0))
			mult *= float(course_modifiers.get("damage_mult", 1.0))
			unit.damage_mult = minf(mult, 2.2)
			unit.extra_block = minf(
					0.03 * float(supply_stocks["armor"]) + 0.03 * garrison_l
					+ float(course_modifiers.get("block_add", 0.0)), 0.45)
			unit.cooldown_mult = maxf(0.6, 1.0 - 0.08 * spirit_l) \
					/ maxf(0.5, float(course_modifiers.get("attack_speed_mult", 1.0)))
			unit.aura_damage_mult = 1.0
			unit.morale_mult = _current_morale_multiplier()


## Точки на стенах, равномерно раскиданные по периметру (для гарнизона).
func wall_garrison_points(count: int) -> Array[Vector2]:
	var points: Array[Vector2] = []
	if count <= 0:
		return points
	var ring := world_map.wall_perimeter_length()
	for i in count:
		# +0.5 — не сажаем первого юнита ровно на угловую башню.
		var t := ring * (float(i) + 0.5) / float(count)
		points.append(world_map.wall_point(t))
	return points


func _count_kind(kind: StringName) -> int:
	var count := 0
	for unit in get_tree().get_nodes_in_group("battle_units"):
		if is_instance_valid(unit) and unit is BattleUnit \
				and unit.faction == &"defender" and unit.unit_kind == kind:
			count += 1
	return count


func get_defender_unit_counts() -> Dictionary:
	var counts: Dictionary = {}
	for unit in get_tree().get_nodes_in_group("battle_units"):
		if not is_instance_valid(unit) or not unit is BattleUnit \
				or unit.faction != &"defender" or unit.v2_dying >= 0.0:
			continue
		var kind: StringName = unit.unit_kind
		counts[kind] = int(counts.get(kind, 0)) + 1
	return counts


func _process(delta: float) -> void:
	_update_camera_pan(delta)
	_process_unit_path_requests()
	if paused_by_menu:
		return
	elapsed_time += delta
	unit_spatial_timer -= delta
	if unit_spatial_timer <= 0.0:
		_refresh_unit_spatial_hash()
		unit_spatial_timer = unit_spatial_refresh_interval
	course_aura_timer += delta
	if course_aura_timer >= course_aura_update_interval:
		course_aura_timer = 0.0
		_update_course_auras()
	if current_phase == &"build":
		build_time -= delta
		if build_time <= 0.0:
			start_siege()
	elif current_phase == &"siege":
		_tick_starvation(delta)
		_check_siege_status()
	ui_refresh_timer -= delta
	if ui_refresh_timer <= 0.0:
		ui_refresh_timer = ui_refresh_interval
		update_ui()


func _update_camera_pan(delta: float) -> void:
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
	camera.position += direction.normalized() * camera_pan_speed * delta \
			/ maxf(camera.zoom.x, 0.001)
	camera.force_update_scroll()


func _update_course_auras() -> void:
	var heroes: Array = []
	for unit in get_tree().get_nodes_in_group("battle_units"):
		if not unit is BattleUnit or not is_instance_valid(unit) \
				or unit.faction != &"defender":
			continue
		unit.aura_damage_mult = 1.0
		if unit.unit_kind == &"bogatyr":
			heroes.append(unit)
	var nearby: Array = []
	for hero: BattleUnit in heroes:
		get_units_near_into(hero.global_position, course_aura_radius,
				nearby, &"defender")
		for ally: BattleUnit in nearby:
			if ally != hero and ally.global_position.distance_squared_to(
					hero.global_position) <= course_aura_radius * course_aura_radius:
				ally.aura_damage_mult = 1.1


func _tick_starvation(delta: float) -> void:
	# Еда расходуется гарнизоном во время осады; обозы её привозят.
	var drain_rate := 0.12
	if director != null:
		drain_rate = float(director._cfg("starvation/food_per_second_per_pop", 0.12))
	var drain := drain_rate * float(resources["population"])
	if fast_resources_enabled:
		drain *= 0.5
	if course_manager != null and course_manager.enabled:
		drain *= course_manager.get_modifier("hunger_mult")
	resources["food"] = maxf(0.0, float(resources["food"]) - drain * delta)
	var was_starving := starving
	_set_starving(float(resources["food"]) <= 0.0)
	if starving and not was_starving:
		status_label.text = "ГОЛОД! Гарнизон ослаблен"
		hud.add_warning("💀 Продовольствие кончилось — гарнизон дерётся на 15% слабее!")


func _set_starving(value: bool) -> void:
	if starving == value:
		return
	starving = value
	for unit in get_tree().get_nodes_in_group("battle_units"):
		if unit is BattleUnit and unit.faction == &"defender":
			unit.morale_mult = _current_morale_multiplier()


func _current_morale_multiplier() -> float:
	var morale := 0.85 if starving else 1.0
	if course_manager != null and course_manager.enabled:
		morale *= course_manager.get_modifier("morale_mult")
	return morale


func _count_faction(faction: StringName) -> int:
	var count := 0
	for unit in get_tree().get_nodes_in_group("battle_units"):
		if unit is BattleUnit and unit.faction == faction and is_instance_valid(unit):
			count += 1
	return count


func _check_siege_status() -> void:
	if current_phase != &"siege":
		return
	var has_enemies := false
	var has_defenders := false
	for unit in get_tree().get_nodes_in_group("battle_units"):
		if not is_instance_valid(unit) or not unit is BattleUnit:
			continue
		if unit.faction == &"enemy":
			has_enemies = true
		elif unit.faction == &"defender":
			has_defenders = true
		if has_enemies and has_defenders:
			break
	if has_enemies and not has_defenders:
		defeat()
		return
	if director != null and director.has_pending_wave_spawns():
		return
	if has_enemies:
		return
	if director != null:
		director.wave_cleared()
	if supply_routes_menu != null:
		supply_routes_menu.on_wave_cleared()
	score += 100
	if course_manager != null:
		course_manager.on_wave_cleared(wave)
	if wave >= victory_wave_target:
		current_phase = &"victory"
		Sfx.wave_end("victory_campaign")
		Sfx.music_for("epilogue", "", false, wave, map_ambience)
		status_label.text = "Победа: замок выдержал все %d волн" % victory_wave_target
		update_ui()
		if course_manager != null:
			course_manager.release_queued_events()
		return
	current_phase = &"build"
	Sfx.wave_end("repelled")
	Sfx.music_for("build", "", false, 1, map_ambience)
	var course_modifiers: Dictionary = {}
	if course_manager != null and course_manager.enabled:
		course_modifiers = course_manager.get_modifiers()
	build_time = 45.0 + float(course_modifiers.get("build_time_add", 0.0))
	var economic_resource_mult := float(course_modifiers.get("global_resource_mult", 1.0)) \
			* float(course_modifiers.get("tax_income_mult", 1.0)) \
			* float(course_modifiers.get("trade_income_mult", 1.0))
	resources["gold"] = int(resources["gold"]) + int(round(
			45.0 * float(course_modifiers.get("wave_gold_mult", 1.0))
			* economic_resource_mult
			+ float(course_modifiers.get("wave_gold_add", 0.0))
			* economic_resource_mult))
	resources["food"] = float(resources["food"]) + 60.0 \
			+ 30.0 * float(upgrade_levels.get("granary", 0)) \
			+ float(course_modifiers.get("wave_food_add", 0.0)) \
					* float(course_modifiers.get("global_resource_mult", 1.0))
	var between_wave_healing := float(course_modifiers.get("between_wave_healing", 0.0))
	if between_wave_healing > 0.0:
		for unit in get_tree().get_nodes_in_group("battle_units"):
			if unit is BattleUnit and unit.faction == &"defender" \
					and is_instance_valid(unit):
				unit.hp = minf(unit.max_hp, unit.hp + unit.max_hp * between_wave_healing)
	var militia_count := int(course_modifiers.get("militia_after_wave", 0.0))
	for index in militia_count:
		spawn_unit(&"shield", &"defender", castle_center()
				+ Vector2(rng.randf_range(-48.0, 48.0), rng.randf_range(-32.0, 32.0)))
	_set_starving(false)
	status_label.text = "Волна отражена. Началось время подготовки."
	update_ui()
	if council != null:
		council.open_for_wave()
	if course_manager != null:
		course_manager.release_queued_events()


func defeat() -> void:
	if current_phase == &"defeat":
		return
	current_phase = &"defeat"
	Sfx.wave_end("defeat")
	Sfx.music_for("epilogue", "", false, wave, map_ambience)
	if council != null and council.visible:
		council.close()
	if director != null:
		director.wave_cleared()
	status_label.text = "Гарнизон разбит"
	update_ui()


func update_ui() -> void:
	if resource_label == null:
		return
	var supplies_text := ""
	if int(supply_stocks["arrows"]) > 0 or int(supply_stocks["armor"]) > 0 \
			or int(supply_stocks["weapons"]) > 0:
		supplies_text = "  |  🏹%d 🛡%d ⚔%d" % [
			int(supply_stocks["arrows"]),
			int(supply_stocks["armor"]),
			int(supply_stocks["weapons"])]
	resource_label.text = "Золото: %d  Еда: %d  Население: %d%s" % [
		int(resources["gold"]), int(resources["food"]),
		resources["population"], supplies_text
	]
	var phase_text := ""
	if deployment_menu != null and deployment_menu.visible:
		phase_text = "Расстановка войск · игра на паузе"
	elif current_phase == &"build":
		phase_text = "Подготовка к следующей волне"
	elif current_phase == &"siege":
		phase_text = "ОСАДА"
	elif current_phase == &"defeat":
		phase_text = "Замок взят"
	elif current_phase == &"victory":
		phase_text = "Победа | Очки: %d" % score
	if course_manager != null and course_manager.enabled:
		phase_text += " | %d год" % course_manager.get_available_year()
	if starving:
		phase_text += " | ⚠ ГОЛОД"
	phase_label.text = phase_text
	if debug_visible:
		hud.update_debug(_build_debug_info())
	if hud != null:
		hud.update_resource_display()
		hud.update_unit_counts()
		hud.update_course_display()
		hud.update_game_status(elapsed_time)
		hud.update_status_indicators()
		hud.update_speed_buttons()
		hud.update_wave_display(
				wave + 1 if current_phase == &"build" else maxi(1, wave),
				ceili(build_time), current_phase == &"build")
		if hud.council_button != null:
			hud.council_button.visible = current_phase == &"build"


func _build_debug_info() -> String:
	var state_names := ["СБОР", "ВЫДВИЖЕНИЕ", "ШТУРМ", "ОТХОД", "СЛОМ"]
	var lines := [
		"FPS: %d" % Engine.get_frames_per_second(),
		"Фаза: %s | Волна: %d | Очки: %d" % [current_phase, wave, score],
		"Еда: %d | Голод: %s" % [
			int(resources["food"]), "да" if starving else "нет"],
		"Юниты: защитники %d | враги %d" % [_count_faction(&"defender"), _count_faction(&"enemy")],
	]
	if director != null:
		lines.append("Перенос очков: %d | Тактики партии: %s" % [
			director.carryover_points, ", ".join(director.used_tactics)])
		lines.append("Обозов в пути: %d" % director.wagons.size())
		for general in director.generals:
			if is_instance_valid(general):
				var state_text: String = state_names[clampi(int(general.state), 0, 4)]
				lines.append("  ⚔ %s [%s]: %s | %d/%d" % [
					general.display_name, state_text, general.tactic_id,
					general.army_strength(), general.initial_strength])
	return "\n".join(lines)


func toggle_save_menu() -> void:
	save_bar.visible = not save_bar.visible


func toggle_pause() -> void:
	paused = not paused
	pause_panel.visible = paused
	save_bar.visible = false
	get_tree().paused = paused
	status_label.text = "Игра на паузе" if paused else "Игра продолжена"
	if hud != null:
		hud.update_pause_button()


func restart_current_game() -> void:
	get_tree().paused = false
	paused = false
	pause_panel.visible = false
	Engine.time_scale = 1.0
	if hud != null:
		hud.update_speed_buttons()
		hud.update_pause_button()
	var selected_size: Vector2i = MAP_SIZES[game_map_size]
	world_map.generate(selected_size.x, selected_size.y, 0)
	world_map.prepare_navigation()
	map_renderer.setup(world_map.columns, world_map.rows)
	if supply_routes_menu != null:
		supply_routes_menu.reset_routes()
	gate_open = true
	map_renderer.set_gate_closed(false)
	resources = {
		"gold": 120,
		"food": starting_food,
		"population": 30,
		"wood": 300,
		"stone": 180,
	}
	supply_stocks = {"arrows": 0, "armor": 0, "weapons": 0}
	upgrade_levels = {"walls": 0, "garrison": 0, "marksmen": 0, "smithy": 0, "spirit": 0, "granary": 0}
	wave = 0
	score = 0
	build_time = 45.0
	_set_starving(false)
	current_phase = &"build"
	if director != null:
		director.wave_cleared()
		director.carryover_points = 0
		director.used_tactics.clear()
		director.used_names.clear()
	for unit in get_tree().get_nodes_in_group("battle_units"):
		if is_instance_valid(unit):
			recycle_battle_unit(unit)
	unit_commands.reset_deployment_reserve()
	if council != null:
		council.reset_run()
	apply_supply_buffs()
	if course_manager != null and campaign_mode:
		if historical_event_manager != null:
			historical_event_manager.begin_campaign()
		course_manager.begin_campaign()
		course_manager.events_held = campaign_mode and course_manager.enabled
	deployment_menu.begin_deployment()
	queue_redraw()
	update_ui()


func _save_initial_game() -> void:
	save_new_game_on_start = false
	save_slot(active_save_slot)


func save_slot(slot: int) -> void:
	active_save_slot = slot
	var units_data: Array = []
	for unit in get_tree().get_nodes_in_group("battle_units"):
		if unit is BattleUnit:
			units_data.append({
				"faction": str(unit.faction),
				"kind": str(unit.unit_kind),
				"x": unit.global_position.x,
				"y": unit.global_position.y,
				"hp": unit.hp
			})
	var data := {
		"seed": world_map.seed_value,
		"map_size": game_map_size,
		"difficulty": difficulty_level,
		"campaign_mode": campaign_mode,
		"victory_wave_target": victory_wave_target,
		"wave": wave,
		"score": score,
		"elapsed_time": elapsed_time,
		"phase": str(current_phase),
		"build_time": build_time,
		"siege_ladders": _siege_ladder_save_data(),
		"resources": resources,
		"fortifications": FortificationSystem.save_state(world_map),
		"gates_open": gate_open,
		"supplies": supply_stocks.duplicate(true),
		"upgrades": upgrade_levels.duplicate(true),
		"council": council.get_save_data() if council != null else {},
		"course": course_manager.get_save_data() if course_manager != null else {},
		"historical_events": historical_event_manager.get_save_data() \
				if historical_event_manager != null else {},
		"diplomacy": diplomatic_manager.get_save_data() \
				if diplomatic_manager != null else {},
		"supply_routes": supply_routes_menu.get_save_data()
				if supply_routes_menu != null else {},
		"units": units_data
	}
	if save_manager.save_game(slot, data):
		status_label.text = "Игра сохранена в слот %d" % slot


func load_slot(slot: int) -> void:
	var data := save_manager.load_game(slot)
	if data.is_empty():
		status_label.text = "Слот %d пуст" % slot
		return
	active_save_slot = slot
	game_map_size = int(data.get("map_size", 1))
	var selected_size: Vector2i = MAP_SIZES[game_map_size]
	world_map.generate(selected_size.x, selected_size.y, int(data["seed"]))
	var fortifications: Variant = data.get("fortifications", {})
	if fortifications is Dictionary:
		FortificationSystem.restore_state(world_map, fortifications)
	world_map.prepare_navigation()
	map_renderer.setup(world_map.columns, world_map.rows)
	for ladder_data in data.get("siege_ladders", []):
		if ladder_data is Dictionary:
			deploy_siege_ladder(Vector2i(
					int(ladder_data.get("x", -1)),
					int(ladder_data.get("y", -1))))
	if supply_routes_menu != null:
		supply_routes_menu.rebuild_routes(data.get("supply_routes", {}))
	gate_open = bool(data.get("gates_open", true))
	map_renderer.set_gate_closed(not gate_open)
	resources = data["resources"].duplicate(true)
	resources["wood"] = int(resources.get("wood", 300))
	resources["stone"] = int(resources.get("stone", 180))
	if data.has("supplies"):
		supply_stocks = data["supplies"].duplicate(true)
	if data.has("upgrades"):
		upgrade_levels = data["upgrades"].duplicate(true)
	if data.has("council") and council != null:
		council.load_save_data(data["council"])
	wave = int(data["wave"])
	score = int(data.get("score", 0))
	elapsed_time = float(data.get("elapsed_time", 0.0))
	current_phase = StringName(data["phase"])
	build_time = float(data["build_time"])
	difficulty_level = int(data.get("difficulty", 1))
	victory_wave_target = int(data.get("victory_wave_target", 10))
	campaign_mode = bool(data.get("campaign_mode", false))
	if course_manager != null:
		course_manager.load_save_data(data.get("course", {}))
	if historical_event_manager != null:
		historical_event_manager.load_save_data(data.get("historical_events", {}))
	if diplomatic_manager != null:
		diplomatic_manager.load_save_data(data.get("diplomacy", {}))
	if council != null:
		council.refresh_campaign_tab()
	for unit in get_tree().get_nodes_in_group("battle_units"):
		if is_instance_valid(unit):
			recycle_battle_unit(unit)
	for unit_data in data["units"]:
		var unit := spawn_unit(
				StringName(unit_data["kind"]),
				StringName(unit_data["faction"]),
				Vector2(float(unit_data["x"]), float(unit_data["y"])))
		if unit == null:
			push_error("Cannot restore saved unit because the pool is exhausted")
			continue
		unit.position = Vector2(float(unit_data["x"]), float(unit_data["y"]))
		unit.hp = float(unit_data["hp"])
	apply_supply_buffs()
	if current_phase == &"siege" and director != null:
		director.current_wave = wave
		director.adopt_existing_enemies()
	status_label.text = "Игра загружена из слота %d" % slot
	queue_redraw()
	update_ui()


func _siege_ladder_save_data() -> Array[Dictionary]:
	var saved_ladders: Array[Dictionary] = []
	if map_renderer == null:
		return saved_ladders
	for key in map_renderer.siege_ladders:
		var cell: Vector2i = key
		saved_ladders.append({"x": cell.x, "y": cell.y})
	return saved_ladders
