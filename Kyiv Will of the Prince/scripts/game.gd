extends Node2D
## Основной контроллер. Строительство зданий УДАЛЕНО: экономия держится на еде —
## обозы идут к замку во время осады, рейдеры врага их перехватывают.
## Кнопок на старте нет: мышь (выделение/приказы) + горячие клавиши.
## DEV-режим: F1 справка, F3 отладка, F4 волна, F5 зачистка, F6 ресурсы,
## F9 скорость времени, F10 обоз, F12 рестарт.
## U — галерея меню (все сразу), I — меню по одному, P — код позиций.

signal resources_changed(resources: Dictionary, supply_stocks: Dictionary)
signal phase_changed(phase: StringName)
signal gate_toggled(is_open: bool)
signal starving_changed(is_starving: bool)
signal status_message_changed(message: String)

const WorldMapScript = preload("res://scripts/world_map.gd")
const SaveManagerScript = preload("res://scripts/save_manager.gd")
const HistoricalEventManagerScript = preload("res://scripts/historical_event_manager.gd")
const DiplomaticManagerScript = preload("res://scripts/diplomatic_manager.gd")
const ComicCutsceneManagerScript = preload("res://scripts/comic_cutscene_manager.gd")
const FortificationSystem = preload("res://scripts/worldgen/fortification_system.gd")
const EconomyManagerScript = preload("res://scripts/systems/economy_manager.gd")
const SupplyConvoyManagerScript = preload("res://scripts/systems/supply_convoy_manager.gd")
const PoliticalCourseWindowScene = preload("res://scenes/ui/political_course_window.tscn")
const DiplomaticWindowScene = preload("res://scenes/ui/diplomatic_window.tscn")
const BattleUnitScene = preload("res://scenes/units/battle_unit.tscn")
const TownResidentScene = preload("res://scenes/units/town_resident.tscn")
const ArrowProjectileScene = preload("res://scenes/units/arrow_projectile.tscn")
const DevMenuGalleryScript = preload("res://scripts/dev_menu_gallery.gd")
const WaveReportScript = preload("res://scripts/wave_report.gd")
const WaveIntelMarkersScript = preload("res://scripts/wave_intel_markers.gd")
const STARTING_FOOD := 1200.0
const MAP_SIZES := [
	Vector2i(128, 92),
	Vector2i(144, 102),
	Vector2i(192, 132),
]
const UNIT_SPATIAL_CELL_SIZE := 128.0
const UNIT_SPATIAL_REFRESH_INTERVAL := 0.12
const MAX_UNIT_PATH_REQUESTS_PER_FRAME := 8
const UI_REFRESH_INTERVAL := 0.2
const MIN_WALL_GARRISON_SPACING := 24.0
## Лимит пула переиспользуемых BattleUnit на пару «faction|kind»: погибшие
## юниты скрываются и переиспользуются spawn_unit вместо queue_free.
const BATTLE_UNIT_POOL_LIMIT_PER_KIND := 24

var world_map: WorldMap
var prepared_procedural_houses: Node2D
var save_manager: SaveManager
var director: AIDirector
var convoy_manager: SupplyConvoyManager
var economy_manager: EconomyManager = EconomyManagerScript.new()
var active_defenders: Array[BattleUnit] = []
var active_enemies: Array[BattleUnit] = []
## Счётчики текущей волны для окна итога: убитые, потери, ресурсы и укрепления на старте.
var _wave_stats: Dictionary = {}
var _night_tint: CanvasModulate
var council: ReinforcementCouncil
var supply_routes_menu: SupplyRoutesMenu
var deployment_menu: InitialDeploymentMenu
var course_manager: PoliticalCourseManager
var historical_event_manager: HistoricalEventManager
var diplomatic_manager: DiplomaticManager
var comic_cutscene_manager: ComicCutsceneManager
var political_course_window: CanvasLayer
var diplomatic_window: CanvasLayer
var rng := RandomNumberGenerator.new()

var resources: Dictionary:
	get:
		return economy_manager.resources
	set(value):
		economy_manager.resources = value
var supply_stocks: Dictionary:
	get:
		return economy_manager.supply_stocks
	set(value):
		economy_manager.supply_stocks = value
var upgrade_levels: Dictionary:
	get:
		return economy_manager.upgrade_levels
	set(value):
		economy_manager.upgrade_levels = value
var UPGRADE_CATALOG: Array[Dictionary]:
	get:
		return EconomyManagerScript.UPGRADE_CATALOG

var wave := 0
var build_time := 45.0
var current_phase := &"build"
var active_save_slot := 1
var paused := false
var paused_by_menu := false
var score := 0
var victory_wave_target := 10
var elapsed_time := 0.0
var difficulty_level := 1
var game_map_size := 1
var configured_save_slot := 1
var profile_name := ""
var tutorial_enabled := true
var fast_resources_enabled := false
var campaign_mode := false
var status_message := ""
var map_ambience: Array[String] = []
var starving: bool:
	get:
		return economy_manager.starving
	set(value):
		economy_manager.set_starving(value)
var course_aura_timer := 0.0
var unit_spatial_timer := 0.0
var ui_refresh_timer := 0.0
var unit_spatial_hash: Dictionary = {}
var _battle_unit_pool: Dictionary = {}  # «faction|kind» → Array[BattleUnit] (вне группы battle_units)
var unit_path_requests: Array[int] = []
var unit_path_request_head := 0
var queued_unit_path_units: Dictionary = {}
var ranged_projectile_pool: Array[ArrowProjectile] = []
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
## Ворота замка: открыты по умолчанию; закрытые блокируют проход юнитов.
var gate_open := true
## Точка отсчёта этапов запуска: логи помогают найти зависание при загрузке.
var _boot_ms := 0


func _boot_log(message: String) -> void:
	GameLogger.info(message, "game/boot", {"ms": Time.get_ticks_msec() - _boot_ms})
	print("[ЗАГРУЗКА +%5d мс] %s" % [Time.get_ticks_msec() - _boot_ms, message])


func _ready() -> void:
	_boot_ms = Time.get_ticks_msec()
	economy_manager.starving_changed.connect(_on_economy_starving_changed)
	_boot_log("старт _ready")
	rng.randomize()
	save_manager = SaveManagerScript.new()
	apply_pending_setup()
	var selected_size: Vector2i = MAP_SIZES[game_map_size]
	if world_map == null:
		world_map = WorldMapScript.new()
		var menu_script := load("res://scripts/menu.gd")
		var map_seed := int(menu_script.pending_config.get("seed", 0))
		_boot_log(
			"генерация мира %dx%d (seed %d)..." % [selected_size.x, selected_size.y, map_seed]
		)
		world_map.generate(selected_size.x, selected_size.y, map_seed)
		_boot_log("мир сгенерирован")
	else:
		_boot_log("используется подготовленная карта, seed %d" % world_map.seed_value)
	map_ambience = _get_map_ambience()
	camera = get_node("Camera2D") as Camera2D
	camera.position = world_map.to_world(world_map.castle_position)
	camera.zoom = Vector2(0.55, 0.55)
	map_renderer = get_node("MapRenderer") as MapRenderer
	if is_instance_valid(prepared_procedural_houses):
		var old_parent := prepared_procedural_houses.get_parent()
		if old_parent != null:
			old_parent.remove_child(prepared_procedural_houses)
		prepared_procedural_houses.name = "ProceduralHouses"
		prepared_procedural_houses.visible = true
		map_renderer.add_child(prepared_procedural_houses)
		map_renderer.procedural_houses = prepared_procedural_houses
	_boot_log("настройка рендерера карты...")
	map_renderer.setup(world_map)
	_boot_log("рендерер готов")
	unit_commands = get_node("UnitCommandController") as UnitCommandController
	unit_commands.setup(self)
	_boot_log("создание интерфейса...")
	create_ui()
	_boot_log("интерфейс готов")
	director = get_node("AIDirector") as AIDirector
	director.setup(self)
	director.warning.connect(hud.add_warning)
	director.modifier_changed.connect(_on_wave_modifier_changed)
	convoy_manager = SupplyConvoyManagerScript.new() as SupplyConvoyManager
	convoy_manager.name = "SupplyConvoyManager"
	add_child(convoy_manager)
	convoy_manager.setup(self, director, director.config)
	convoy_manager.warning.connect(hud.add_warning)
	course_manager = get_node("PoliticalCourseManager") as PoliticalCourseManager
	course_manager.setup(self)
	historical_event_manager = HistoricalEventManagerScript.new() as HistoricalEventManager
	historical_event_manager.name = "HistoricalEventManager"
	add_child(historical_event_manager)
	if not historical_event_manager.setup(self, course_manager):
		GameLogger.error("Не удалось инициализировать события кампании", "game",
				{"scene": "game"})
		push_error("Game: historical campaign events could not be initialized")
	diplomatic_manager = DiplomaticManagerScript.new() as DiplomaticManager
	diplomatic_manager.setup(self, course_manager)
	comic_cutscene_manager = ComicCutsceneManagerScript.new() as ComicCutsceneManager
	comic_cutscene_manager.name = "ComicCutsceneManager"
	add_child(comic_cutscene_manager)
	comic_cutscene_manager.setup(course_manager)
	course_manager.comic_cutscene_manager = comic_cutscene_manager
	political_course_window = PoliticalCourseWindowScene.instantiate() as CanvasLayer
	add_child(political_course_window)
	political_course_window.setup(course_manager)
	diplomatic_window = DiplomaticWindowScene.instantiate() as CanvasLayer
	add_child(diplomatic_window)
	diplomatic_window.setup(diplomatic_manager, course_manager)
	council = get_node("UI/ReinforcementCouncil") as ReinforcementCouncil
	council.setup(self)
	supply_routes_menu = get_node("UI/SupplyRoutesMenu") as SupplyRoutesMenu
	supply_routes_menu.setup(self)
	deployment_menu = get_node("UI/DeploymentMenu") as InitialDeploymentMenu
	deployment_menu.setup(self, unit_commands)
	unit_commands.reset_deployment_reserve()
	_boot_log("расселение жителей города...")
	_spawn_town_residents()
	_boot_log("жители расселены")
	apply_supply_buffs()
	if campaign_mode and course_manager.enabled:
		course_manager.begin_campaign()
		course_manager.events_held = true
		historical_event_manager.begin_campaign()
	current_phase = &"build"
	queue_redraw()
	add_to_group("game_world")
	Sfx.music_for("build", "", false, 1, map_ambience)
	_setup_menu_gallery()
	deployment_menu.begin_deployment()
	var intel_markers := WaveIntelMarkersScript.new()
	intel_markers.name = "WaveIntelMarkers"
	add_child(intel_markers)
	intel_markers.setup(self)
	director.plan_next_wave(wave + 1)
	_boot_log("игровой мир полностью готов")


## DEV-галерея меню (U/I/P): показывает все меню поверх 2D-сцены для просмотра
## и правки. Совет — полноэкранный, поэтому только в режиме «по одному» (I).
func _setup_menu_gallery() -> void:
	menu_gallery = DevMenuGalleryScript.new()
	add_child(menu_gallery)
	menu_gallery.setup(
		[
			{
				"name": "Пауза (Esc)",
				"node": hud.pause_panel,
				"draggable": true,
				"code": "pause_panel"
			},
			{
				"name": "Справка (F1)",
				"node": hud.help_panel,
				"draggable": true,
				"code": "help_panel"
			},
			{
				"name": "Сохранение (F2)",
				"node": hud.save_bar,
				"draggable": true,
				"code": "save_bar"
			},
			{
				"name": "DEV-панель (F3)",
				"node": hud.debug_panel,
				"draggable": true,
				"code": "debug_panel"
			},
			{
				"name": "Лента событий",
				"node": hud.warning_feed,
				"draggable": true,
				"code": "warning_feed"
			},
			{
				"name": "Команды войск",
				"node": hud.command_bar,
				"draggable": false,
				"code": "command_bar"
			},
			{"name": "Щиты отрядов", "node": hud.unit_bar, "draggable": false, "code": ""},
			{
				"name": "Военный совет (C)",
				"node": council,
				"draggable": false,
				"code": "",
				"solo_only": true,
				"show": func(): council.open("⚑ Военный совет — просмотр"),
				"hide": func(): council.close()
			},
			{
				"name": "Карта поставок (M)",
				"node": supply_routes_menu,
				"draggable": false,
				"code": "",
				"solo_only": true,
				"show": func(): supply_routes_menu.open(),
				"hide": func(): supply_routes_menu.close()
			},
		],
		true
	)


func apply_pending_setup() -> void:
	var menu_script := load("res://scripts/menu.gd")
	var config: Dictionary = menu_script.pending_config
	if config.is_empty():
		return
	var prepared_map: Variant = config.get("world_map")
	if prepared_map is WorldMap:
		world_map = prepared_map
	var prepared_houses: Variant = config.get("procedural_houses_node")
	if prepared_houses is Node2D:
		prepared_procedural_houses = prepared_houses
	difficulty_level = int(config["difficulty"])
	game_map_size = int(config["map_size"])
	configured_save_slot = int(config["save_slot"])
	active_save_slot = configured_save_slot
	profile_name = str(config.get("profile_name", ""))
	victory_wave_target = int(config["wave_count"]) if int(config["wave_count"]) > 0 else 999
	tutorial_enabled = bool(config["tutorial"])
	fast_resources_enabled = bool(config["fast_resources"])
	campaign_mode = bool(config.get("campaign_mode", false))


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


func set_status_message(message: String) -> void:
	status_message = message
	status_message_changed.emit(message)


func set_current_phase(phase: StringName) -> void:
	current_phase = phase
	phase_changed.emit(phase)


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


func deploy_siege_ladder(cell: Vector2i, approach_cell: Vector2i = Vector2i.ZERO) -> void:
	if map_renderer == null:
		return
	var ladder_exists := map_renderer.siege_ladders.has(cell)
	map_renderer.add_siege_ladder(cell, approach_cell)
	if not ladder_exists and map_renderer.siege_ladders.has(cell):
		Sfx.siege_engine("ladder", "attach", world_map.to_world(cell))


func enemy_ladder_climb_multiplier() -> float:
	return 1.0 + 0.15 * float(upgrade_levels.get("walls", 0))


func get_wagons() -> Array[SupplyWagon]:
	return convoy_manager.get_wagons() if convoy_manager != null else []


func get_units_near(position: Vector2, radius: float, faction: StringName = &"") -> Array:
	var nearby: Array = []
	get_units_near_into(position, radius, nearby, faction)
	return nearby


## Заполняет переданный results без выделения нового массива. Вызывается из
## горячих циклов BattleUnit (сепарация, поиск целей, навигация) — используется
## при наличии (unit.gd проверяет has_method и падает обратно на get_units_near).
func get_units_near_into(position: Vector2, radius: float, results: Array,
		faction: StringName = &"") -> void:
	results.clear()
	if unit_spatial_hash.is_empty():
		_refresh_unit_spatial_hash()
	var min_cell := Vector2i(
		floori((position.x - radius) / UNIT_SPATIAL_CELL_SIZE),
		floori((position.y - radius) / UNIT_SPATIAL_CELL_SIZE)
	)
	var max_cell := Vector2i(
		floori((position.x + radius) / UNIT_SPATIAL_CELL_SIZE),
		floori((position.y + radius) / UNIT_SPATIAL_CELL_SIZE)
	)
	var radius_squared := radius * radius
	for cell_y in range(min_cell.y, max_cell.y + 1):
		for cell_x in range(min_cell.x, max_cell.x + 1):
			var cell_units: Array = unit_spatial_hash.get(Vector2i(cell_x, cell_y), [])
			for unit in cell_units:
				if not is_instance_valid(unit) or unit.v2_dying >= 0.0:
					continue
				if faction != &"" and unit.faction != faction:
					continue
				if position.distance_squared_to(unit.global_position) <= radius_squared:
					results.append(unit)


func _refresh_unit_spatial_hash() -> void:
	unit_spatial_hash.clear()
	for unit: BattleUnit in active_defenders:
		_add_unit_to_spatial_hash(unit)
	for unit: BattleUnit in active_enemies:
		_add_unit_to_spatial_hash(unit)


func _add_unit_to_spatial_hash(unit: BattleUnit) -> void:
	if not is_instance_valid(unit) or unit.v2_dying >= 0.0:
		return
	var cell := Vector2i(
		floori(unit.global_position.x / UNIT_SPATIAL_CELL_SIZE),
		floori(unit.global_position.y / UNIT_SPATIAL_CELL_SIZE)
	)
	var cell_units: Array = unit_spatial_hash.get(cell, [])
	cell_units.append(unit)
	unit_spatial_hash[cell] = cell_units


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
	if course_manager != null and course_manager.is_event_open():
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT:
			unit_commands.handle_input(event)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera.zoom = Vector2(
				clampf(camera.zoom.x * 1.1, 0.25, 2.2), clampf(camera.zoom.y * 1.1, 0.25, 2.2)
			)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera.zoom = Vector2(
				clampf(camera.zoom.x / 1.1, 0.25, 2.2), clampf(camera.zoom.y / 1.1, 0.25, 2.2)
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
		else:
			var direction := Vector2.ZERO
			if event.is_action_pressed("camera_move_up"):
				direction.y -= 1
			elif event.is_action_pressed("camera_move_down"):
				direction.y += 1
			elif event.is_action_pressed("camera_move_left"):
				direction.x -= 1
			elif event.is_action_pressed("camera_move_right"):
				direction.x += 1
			if direction != Vector2.ZERO:
				camera.position += direction * 55.0 \
						* SettingsManager.get_camera_speed_multiplier()


## ---------- DEV-режим (проверка нововведений без ожидания) ----------


func toggle_debug() -> void:
	debug_visible = not debug_visible
	hud.set_debug_visible(debug_visible)


func dev_next_wave() -> void:
	if current_phase == &"build":
		start_siege()
	else:
		set_status_message("DEV: осада уже идёт")


func dev_clear_enemies() -> void:
	while not active_enemies.is_empty():
		recycle_battle_unit(active_enemies.back())
	set_status_message("DEV: враги зачищены")


func dev_resources() -> void:
	resources["food"] = float(resources["food"]) + 1000.0
	resources["gold"] = int(resources["gold"]) + 500
	set_status_message("DEV: +1000 еды, +500 золота")


func dev_timescale() -> void:
	var scale := 3.0 if Engine.time_scale < 2.0 else 1.0
	Engine.time_scale = scale
	if hud != null:
		hud.update_speed_buttons()
	set_status_message("DEV: скорость времени ×%d" % int(scale))


func dev_spawn_wagon() -> void:
	if convoy_manager != null:
		convoy_manager.spawn_wagon()
		set_status_message("DEV: обоз отправлен")


func toggle_fullscreen() -> void:
	if (
		DisplayServer.window_get_mode()
		in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)


func start_siege() -> void:
	if current_phase == &"siege":
		set_status_message("Осада уже идёт")
		return
	if bool(SettingsManager.get_setting("autosave", false)) and active_save_slot > 0:
		if not save_slot(active_save_slot) and hud != null:
			hud.add_warning("Автосохранение перед волной не удалось.")
	set_current_phase(&"siege")
	wave += 1
	build_time = 0.0
	if course_manager != null:
		course_manager.on_wave_started(wave)
	var steppe_wave := (
		campaign_mode
		and course_manager != null
		and course_manager.current_year >= 995
		and course_manager.current_year <= 1008
	)
	Sfx.music_for("siege", "", steppe_wave, wave, map_ambience)
	Sfx.wave_start("pecheneg" if steppe_wave else "rus", wave >= victory_wave_target)
	set_status_message("Волна %d началась!" % wave)
	if director != null:
		director.launch_wave(wave)
	if convoy_manager != null:
		convoy_manager.start_wave()
	_begin_wave_stats()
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
		"farmer",
		"peasant_man",
		"peasant_woman",
		"child",
		"merchant",
		"blacksmith",
		"builder",
		"priest",
	]
	var resident_count := clampi(homes.size() + 2, 8, 12)
	for index in resident_count:
		var resident = TownResidentScene.instantiate()
		var kind: String = resident_kinds[resident_random.randi_range(0, resident_kinds.size() - 1)]
		var palette: String = ["a", "b", "c", "d"][resident_random.randi_range(0, 3)]
		resident.call("setup", world_map, walk_cells, homes, kind, palette, resident_random)
		resident.position = world_map.to_world(
			walk_cells[resident_random.randi_range(0, walk_cells.size() - 1)]
		)
		add_child(resident)


func spawn_unit(kind: StringName, faction: StringName, position: Vector2) -> BattleUnit:
	var unit := _pop_pooled_unit(faction, kind)
	if unit == null:
		unit = BattleUnitScene.instantiate() as BattleUnit
		unit.configure(faction, kind)
		unit.game_ref = self
		add_child(unit)
	else:
		# Повторное использование из пула: _ready уже отработал при первом
		# спавне, configure сбрасывает боевое состояние и восстанавливает спрайт.
		unit.game_ref = self
		unit.configure(faction, kind)
	if (
		faction == &"enemy"
		and course_manager != null
		and course_manager.enabled
		and kind in [&"enemy_cav", &"enemy_champion", &"enemy_general"]
	):
		unit.course_speed_mult = course_manager.get_modifier("enemy_cavalry_speed_mult")
	unit.position = world_map.nearest_passable_world(position, gate_open)
	if faction == &"defender":
		unit.order_mode = &"hold"
		unit.morale_mult = 0.85 if starving else 1.0
	if not unit.died.is_connected(_on_battle_unit_died):
		unit.died.connect(_on_battle_unit_died)
	unit.add_to_group("battle_units")
	_register_active_unit(unit)
	unit_spatial_timer = 0.0
	return unit


## Возврат погибшего юнита в пул вместо queue_free: prepare_for_pool()
## отключает узел от группы, сигналов и заявок на подъём по стене, скрывает
## его; следующий spawn_unit той же пары faction|kind переиспользует узел.
func recycle_battle_unit(unit: BattleUnit) -> void:
	if unit == null:
		return
	if not is_instance_valid(unit) or unit.in_object_pool:
		_unregister_active_unit(unit)
		return
	_unregister_active_unit(unit)
	if get_tree() == null:
		unit.queue_free()
		return
	var pool_key := "%s|%s" % [unit.faction, unit.unit_kind]
	var pool: Array = _battle_unit_pool.get(pool_key, [])
	if pool.size() >= BATTLE_UNIT_POOL_LIMIT_PER_KIND:
		unit.queue_free()
		return
	unit.prepare_for_pool()
	pool.append(unit)
	_battle_unit_pool[pool_key] = pool


func _clear_battle_unit_state() -> void:
	while not active_defenders.is_empty():
		recycle_battle_unit(active_defenders.back())
	while not active_enemies.is_empty():
		recycle_battle_unit(active_enemies.back())
	# Release units still playing death animations; they have left the live registry.
	for child in get_children():
		if child is BattleUnit and not child.in_object_pool:
			child.queue_free()
	for pool_key in _battle_unit_pool:
		var pool: Array = _battle_unit_pool[pool_key]
		for unit in pool:
			if is_instance_valid(unit):
				unit.queue_free()
	_battle_unit_pool.clear()
	active_defenders.clear()
	active_enemies.clear()
	unit_spatial_hash.clear()
	queued_unit_path_units.clear()
	unit_path_requests.clear()
	unit_path_request_head = 0
	while not ranged_projectile_pool.is_empty():
		var projectile: ArrowProjectile = ranged_projectile_pool.pop_back()
		if is_instance_valid(projectile):
			projectile.queue_free()
	for child in get_children():
		if child is ArrowProjectile:
			child.queue_free()


func _reset_temporary_game_state() -> void:
	_clear_battle_unit_state()
	if convoy_manager != null:
		convoy_manager.reset()
	_set_starving(false)
	unit_spatial_timer = 0.0
	ui_refresh_timer = 0.0
	course_aura_timer = 0.0
	_wave_stats.clear()
	var report := get_node_or_null("WaveReport")
	if report != null:
		report.queue_free()
	if _night_tint != null and is_instance_valid(_night_tint):
		_night_tint.queue_free()
	_night_tint = null


func _pop_pooled_unit(faction: StringName, kind: StringName) -> BattleUnit:
	var pool_key := "%s|%s" % [faction, kind]
	var pool: Array = _battle_unit_pool.get(pool_key, [])
	var unit: BattleUnit = null
	while not pool.is_empty() and unit == null:
		var candidate: BattleUnit = pool.pop_back()
		if is_instance_valid(candidate):
			unit = candidate
	if pool.is_empty():
		_battle_unit_pool.erase(pool_key)
	return unit


func get_defender_unit_counts() -> Dictionary:
	var counts: Dictionary = {}
	for unit: BattleUnit in active_defenders:
		if not is_instance_valid(unit) or unit.v2_dying >= 0.0:
			continue
		counts[unit.unit_kind] = int(counts.get(unit.unit_kind, 0)) + 1
	return counts


func get_active_defenders() -> Array[BattleUnit]:
	return active_defenders


func get_active_enemies() -> Array[BattleUnit]:
	return active_enemies


func _register_active_unit(unit: BattleUnit) -> void:
	if not is_instance_valid(unit):
		return
	if unit.faction == &"defender":
		if not active_defenders.has(unit):
			active_defenders.append(unit)
	elif unit.faction == &"enemy":
		if not active_enemies.has(unit):
			active_enemies.append(unit)


func _unregister_active_unit(unit: BattleUnit) -> void:
	active_defenders.erase(unit)
	active_enemies.erase(unit)


func spawn_campaign_invasion(unit_counts: Dictionary, faction: String) -> int:
	if director == null:
		GameLogger.error("Невозможно заспавнить Invasion: нет AIDirector", "game/invasion",
				{"faction": faction})
		push_error("Game: cannot spawn a campaign invasion without the AI director")
		return 0
	return director.spawn_scripted_invasion(unit_counts, faction)


func queue_unit_path_request(unit: BattleUnit) -> void:
	if not is_instance_valid(unit) or not unit.path_request_pending:
		return
	var unit_id := unit.get_instance_id()
	if queued_unit_path_units.has(unit_id):
		return
	queued_unit_path_units[unit_id] = unit
	unit_path_requests.append(unit_id)


func _process_unit_path_requests() -> void:
	var handled := 0
	while (
		unit_path_request_head < unit_path_requests.size()
		and handled < MAX_UNIT_PATH_REQUESTS_PER_FRAME
	):
		var unit_id := unit_path_requests[unit_path_request_head]
		unit_path_request_head += 1
		handled += 1
		var unit := queued_unit_path_units.get(unit_id) as BattleUnit
		queued_unit_path_units.erase(unit_id)
		if not is_instance_valid(unit):
			continue
		if not unit.path_request_pending:
			continue
		unit.resolve_path_request()
	if unit_path_request_head >= unit_path_requests.size():
		unit_path_requests.clear()
		unit_path_request_head = 0
		queued_unit_path_units.clear()
	elif unit_path_request_head >= 64:
		var pending: Array[int] = []
		for index in range(unit_path_request_head, unit_path_requests.size()):
			pending.append(unit_path_requests[index])
		unit_path_requests = pending
		unit_path_request_head = 0


func acquire_ranged_projectile() -> ArrowProjectile:
	while not ranged_projectile_pool.is_empty():
		var projectile: ArrowProjectile = ranged_projectile_pool.pop_back()
		if is_instance_valid(projectile):
			return projectile
	var projectile := ArrowProjectileScene.instantiate() as ArrowProjectile
	add_child(projectile)
	return projectile


func recycle_ranged_projectile(projectile: ArrowProjectile) -> void:
	if not is_instance_valid(projectile) or not projectile.deactivate():
		return
	ranged_projectile_pool.append(projectile)


## ---------- Ворота и стены ----------


func toggle_gate() -> void:
	gate_open = not gate_open
	if world_map != null:
		world_map.set_gate_open(gate_open)
	if map_renderer != null:
		map_renderer.set_gate_closed(not gate_open)
	gate_toggled.emit(gate_open)
	var text := "Ворота закрыты — враг не пройдёт" if not gate_open else "Ворота открыты"
	set_status_message(text)
	hud.add_warning("🚪 " + text)


func open_political_courses() -> void:
	if political_course_window != null and course_manager != null and course_manager.enabled:
		political_course_window.open()


func open_diplomacy() -> void:
	if diplomatic_window != null and campaign_mode:
		diplomatic_window.open()


## ---------- Военный совет: прокачка, наём, припасы ----------


func toggle_council() -> void:
	if council == null:
		return
	if current_phase != &"build":
		set_status_message("Военный совет доступен только между волнами (C)")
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
	var failure_reason := economy_manager.upgrade_failure_reason(id)
	if not failure_reason.is_empty():
		set_status_message(failure_reason)
		if hud != null:
			hud.add_warning("◈ " + status_message)
		return false
	if not economy_manager.apply_upgrade(id):
		return false
	apply_supply_buffs()
	update_ui()
	return true


func upgrade_requirements_met(id: String) -> bool:
	return economy_manager.upgrade_requirements_met(id)


func apply_course_upgrade(id: String, levels: int) -> void:
	var applied_levels := economy_manager.apply_course_upgrade(id, levels)
	if applied_levels > 0:
		apply_supply_buffs()
		update_ui()


## Точка входа подкреплений: южный конец дороги у ворот (зп карты).
func reinforcement_entry_point() -> Vector2:
	return Vector2(
		world_map.castle_position.x * WorldMap.TILE_SIZE, world_map.rows * WorldMap.TILE_SIZE - 22.0
	)


func on_reinforcement_arrived(payload: Dictionary, castle_name: String) -> void:
	var parts: Array = []
	var entry := reinforcement_entry_point()
	for unit_order in payload["units"]:
		var kind := StringName(str(unit_order["kind"]))
		var count := int(unit_order["count"])
		for i in count:
			spawn_unit(
				kind,
				&"defender",
				entry + Vector2(rng.randf_range(-46.0, 46.0), rng.randf_range(-130.0, -18.0))
			)
		var kind_text := str(unit_order["kind"])
		if council != null:
			kind_text = council.kind_label(kind_text)
		parts.append("%s ×%d" % [kind_text, count])
	for supply in payload["supplies"]:
		var supply_type := str(supply["type"])
		var amount := int(supply["amount"])
		if supply_type == "food":
			if course_manager != null and course_manager.enabled:
				amount = int(round(float(amount) * course_manager.get_modifier("wagon_food_mult")))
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
	economy_manager.apply_supply_buffs(active_defenders, active_enemies, course_modifiers)


## Точки на стенах, равномерно раскиданные по периметру (для гарнизона).
func wall_garrison_points(count: int) -> Array[Vector2]:
	var points: Array[Vector2] = []
	if count <= 0:
		return points
	var ring := world_map.wall_perimeter_length()
	if ring <= 0.0:
		return points
	var available_slots := maxi(1, floori(ring / MIN_WALL_GARRISON_SPACING))
	var slot_count := mini(count, available_slots)
	for i in slot_count:
		# +0.5 — не сажаем первого юнита ровно на угловую башню.
		var t := ring * (float(i) + 0.5) / float(slot_count)
		points.append(world_map.wall_point(t))
	return points


func garrison_archers_on_walls() -> int:
	var archers: Array[BattleUnit] = []
	for unit: BattleUnit in active_defenders:
		if is_instance_valid(unit) and unit.unit_kind == &"archer":
			archers.append(unit)
	if archers.is_empty():
		return 0
	var points := wall_garrison_points(archers.size())
	for index in points.size():
		var unit := archers[index]
		unit.issue_wall_order(points[index])
	for index in range(points.size(), archers.size()):
		archers[index].issue_hold_order()
	if points.size() < archers.size():
		set_status_message("На стены направлены %d из %d лучников; остальные остаются в резерве" \
				% [points.size(), archers.size()])
		if hud != null:
			hud.add_warning("🏰 " + status_message)
	else:
		set_status_message("Лучники занимают позиции на стенах")
		if hud != null:
			hud.add_warning("🏰 Лучники заняли позиции на стенах")
	return points.size()


func _count_kind(kind: StringName) -> int:
	var count := 0
	for unit: BattleUnit in active_defenders:
		if is_instance_valid(unit) and unit.unit_kind == kind:
			count += 1
	return count


func _process(delta: float) -> void:
	_process_unit_path_requests()
	elapsed_time += delta
	unit_spatial_timer -= delta
	if unit_spatial_timer <= 0.0:
		_refresh_unit_spatial_hash()
		unit_spatial_timer = UNIT_SPATIAL_REFRESH_INTERVAL
	course_aura_timer += delta
	if course_aura_timer >= 0.25:
		course_aura_timer = 0.0
		_update_course_auras()
	if current_phase == &"build":
		build_time -= delta
		if build_time <= 0.0:
			start_siege()
	elif current_phase == &"siege":
		_tick_starvation(delta)
		check_siege_defeat()
		check_siege_end()
	ui_refresh_timer -= delta
	if ui_refresh_timer <= 0.0:
		ui_refresh_timer = UI_REFRESH_INTERVAL
		update_ui()


func _update_course_auras() -> void:
	for unit: BattleUnit in active_defenders:
		if not is_instance_valid(unit):
			continue
		unit.aura_damage_mult = 1.0
	for hero: BattleUnit in active_defenders:
		if not is_instance_valid(hero) or hero.unit_kind != &"bogatyr":
			continue
		for ally: BattleUnit in active_defenders:
			if is_instance_valid(ally) and ally != hero \
					and ally.global_position.distance_squared_to(hero.global_position) <= 14400.0:
				ally.aura_damage_mult = 1.1


func _tick_starvation(delta: float) -> void:
	# Еда расходуется гарнизоном во время осады; обозы её привозят.
	var drain_rate := 0.12
	if director != null:
		drain_rate = float(director.config_value("starvation/food_per_second_per_pop", 0.12))
	var food_multiplier := 1.0
	if fast_resources_enabled:
		food_multiplier *= 0.5
	if course_manager != null and course_manager.enabled:
		food_multiplier *= course_manager.get_modifier("hunger_mult")
	if economy_manager.tick_starvation(delta, drain_rate, food_multiplier):
		set_status_message("ГОЛОД! Гарнизон ослаблен")
		hud.add_warning("💀 Продовольствие кончилось — гарнизон дерётся на 15% слабее!")


func _set_starving(value: bool) -> void:
	economy_manager.set_starving(value)


func _on_economy_starving_changed(value: bool) -> void:
	starving_changed.emit(value)
	var morale := 0.85 if value else 1.0
	for unit: BattleUnit in active_defenders:
		if is_instance_valid(unit):
			unit.morale_mult = morale


## Текущий множитель морали гарнизона (голод → −15%). Источник правды для
## HUD: game_hud._update_top_bar_gauges() вызывает этот метод каждый тик
## обновления интерфейса.
func _current_morale_multiplier() -> float:
	return 0.85 if starving else 1.0


func _count_faction(faction: StringName) -> int:
	var count := 0
	var units: Array[BattleUnit] = active_defenders if faction == &"defender" else active_enemies
	for unit: BattleUnit in units:
		if is_instance_valid(unit):
			count += 1
	return count


func check_siege_defeat() -> void:
	if current_phase != &"siege":
		return
	if not active_enemies.is_empty() and not active_defenders.is_empty():
		return
	if active_defenders.is_empty():
		defeat()


func check_siege_end() -> void:
	if director != null and director.has_pending_wave_spawns():
		return
	if _count_faction(&"enemy") > 0:
		return
	if director != null:
		director.wave_cleared()
	if convoy_manager != null:
		convoy_manager.wave_cleared()
	var wave_reward: Dictionary = director.take_wave_reward() if director != null else {}
	if supply_routes_menu != null:
		supply_routes_menu.on_wave_cleared()
	score += 100
	if course_manager != null:
		course_manager.on_wave_cleared(wave)
	if wave >= victory_wave_target:
		set_current_phase(&"victory")
		Sfx.wave_end("victory_campaign")
		Sfx.music_for("epilogue", "", false, wave, map_ambience)
		set_status_message("Победа: замок выдержал все %d волн" % victory_wave_target)
		update_ui()
		if course_manager != null:
			course_manager.release_queued_events()
		return
	set_current_phase(&"build")
	Sfx.wave_end("repelled")
	Sfx.music_for("build", "", false, 1, map_ambience)
	var course_modifiers: Dictionary = {}
	if course_manager != null and course_manager.enabled:
		course_modifiers = course_manager.get_modifiers()
	build_time = 45.0 + float(course_modifiers.get("build_time_add", 0.0))
	resources["gold"] = (
		int(resources["gold"])
		+ int(
			round(
				(
					45.0 * float(course_modifiers.get("wave_gold_mult", 1.0))
					+ float(course_modifiers.get("wave_gold_add", 0.0))
				)
			)
		)
	)
	resources["food"] = (
		float(resources["food"])
		+ 60.0
		+ 30.0 * float(upgrade_levels.get("granary", 0))
		+ float(course_modifiers.get("wave_food_add", 0.0))
	)
	resources["gold"] = int(resources["gold"]) + int(wave_reward.get("gold", 0))
	resources["food"] = float(resources["food"]) + float(wave_reward.get("food", 0))
	var between_wave_healing := float(course_modifiers.get("between_wave_healing", 0.0))
	if between_wave_healing > 0.0:
		for unit: BattleUnit in active_defenders:
			if is_instance_valid(unit):
				unit.hp = minf(unit.max_hp, unit.hp + unit.max_hp * between_wave_healing)
	var militia_count := int(course_modifiers.get("militia_after_wave", 0.0))
	for index in militia_count:
		spawn_unit(
			&"shield",
			&"defender",
			castle_center() + Vector2(rng.randf_range(-48.0, 48.0), rng.randf_range(-32.0, 32.0))
		)
	_set_starving(false)
	set_status_message("Волна отражена. Началось время подготовки.")
	update_ui()
	if bool(SettingsManager.get_setting("autosave", false)) and active_save_slot > 0:
		if not save_slot(active_save_slot) and hud != null:
			hud.add_warning("Автосохранение после волны не удалось.")
	if director != null:
		director.plan_next_wave(wave + 1)
	_show_wave_report(wave_reward)


## ---------- Итог волны, разведка и модификаторы ----------


func _begin_wave_stats() -> void:
	_wave_stats = {
		"enemy_killed": 0,
		"defender_lost": 0,
		"gold": int(resources["gold"]),
		"food": float(resources["food"]),
		"walls": world_map.wall_segments.size(),
		"towers": world_map.towers.size(),
		"time": elapsed_time,
		"score": score,
		"modifier": director.active_modifier if director != null else "",
	}


func _on_battle_unit_died(unit: BattleUnit) -> void:
	_unregister_active_unit(unit)
	if current_phase != &"siege" or unit == null:
		return
	if unit.faction == &"enemy":
		_wave_stats["enemy_killed"] = int(_wave_stats.get("enemy_killed", 0)) + 1
	elif unit.faction == &"defender":
		_wave_stats["defender_lost"] = int(_wave_stats.get("defender_lost", 0)) + 1


func _on_wave_modifier_changed(modifier_id: String) -> void:
	if modifier_id == "night":
		if _night_tint == null or not is_instance_valid(_night_tint):
			_night_tint = CanvasModulate.new()
			_night_tint.name = "NightTint"
			_night_tint.color = Color.WHITE
			add_child(_night_tint)
		create_tween().tween_property(_night_tint, "color", Color(0.5, 0.56, 0.82), 2.5)
	elif _night_tint != null and is_instance_valid(_night_tint):
		var tint := _night_tint
		_night_tint = null
		var tween := create_tween()
		tween.tween_property(tint, "color", Color.WHITE, 1.5)
		tween.tween_callback(tint.queue_free)


func _show_wave_report(reward: Dictionary) -> void:
	if not bool(SettingsManager.get_setting("wave_report", true)):
		_finish_wave_cleanup()
		return
	var report := WaveReportScript.new()
	report.name = "WaveReport"
	add_child(report)
	report.closed.connect(_finish_wave_cleanup)
	report.show_data(_build_wave_report(reward))


## После итога волны открываем военный совет и выпускаем отложенные события.
func _finish_wave_cleanup() -> void:
	if current_phase != &"build":
		return
	if council != null:
		council.open_for_wave()
	if course_manager != null:
		course_manager.release_queued_events()


func _build_wave_report(reward: Dictionary) -> Dictionary:
	var modifier_id := str(_wave_stats.get("modifier", ""))
	return {
		"wave": wave,
		"enemy_killed": int(_wave_stats.get("enemy_killed", 0)),
		"defender_lost": int(_wave_stats.get("defender_lost", 0)),
		"defenders_now": _count_faction(&"defender"),
		"walls_lost": maxi(0, int(_wave_stats.get("walls", 0)) - world_map.wall_segments.size()),
		"towers_lost": maxi(0, int(_wave_stats.get("towers", 0)) - world_map.towers.size()),
		"gold_delta": int(resources["gold"]) - int(_wave_stats.get("gold", 0)),
		"food_delta": int(round(float(resources["food"]) - float(_wave_stats.get("food", 0.0)))),
		"duration": elapsed_time - float(_wave_stats.get("time", elapsed_time)),
		"score_delta": score - int(_wave_stats.get("score", score)),
		"modifier_label": director.modifier_label(modifier_id) if director != null else "",
		"reward_text": _reward_text(reward),
		"next_text": _next_wave_text(),
	}


func _reward_text(reward: Dictionary) -> String:
	var parts: Array[String] = []
	if int(reward.get("gold", 0)) > 0:
		parts.append("%d золота" % int(reward["gold"]))
	if int(reward.get("food", 0)) > 0:
		parts.append("%d еды" % int(reward["food"]))
	return ", ".join(parts) if not parts.is_empty() else "—"


func _next_wave_text() -> String:
	if director == null or director.planned_wave.is_empty():
		return ""
	var info: Dictionary = director.planned_wave
	var side_names: Array[String] = []
	for side in info.get("sides", []):
		side_names.append(AIDirector.SIDE_NAMES[int(side)])
	var text := "Разведка: волна %d ударит на %s" % [int(info.get("wave", 0)), " и ".join(side_names)]
	var modifier_id := str(info.get("modifier", ""))
	if modifier_id != "":
		text += ". %s: %s" % [director.modifier_label(modifier_id), director.modifier_description(modifier_id)]
	return text


func defeat() -> void:
	if current_phase == &"defeat":
		return
	set_current_phase(&"defeat")
	Sfx.wave_end("defeat")
	Sfx.music_for("epilogue", "", false, wave, map_ambience)
	if council != null and council.visible:
		council.close()
	if director != null:
		director.wave_cleared()
	if convoy_manager != null:
		convoy_manager.wave_cleared()
	set_status_message("Гарнизон разбит")
	update_ui()


func update_ui() -> void:
	resources_changed.emit(resources, supply_stocks)
	phase_changed.emit(current_phase)
	starving_changed.emit(starving)
	if not is_instance_valid(hud):
		return
	if debug_visible:
		hud.update_debug(_build_debug_info())
	hud.update_unit_counts()
	hud.update_course_display()
	hud.update_game_status(elapsed_time)
	hud.update_wave_display(
		wave + 1 if current_phase == &"build" else maxi(1, wave),
		ceili(build_time),
		current_phase == &"build"
	)
	if hud.council_button != null:
		hud.council_button.visible = current_phase == &"build"


func _build_debug_info() -> String:
	var state_names := ["СБОР", "ВЫДВИЖЕНИЕ", "ШТУРМ", "ОТХОД", "СЛОМ"]
	var lines := [
		"FPS: %d" % Engine.get_frames_per_second(),
		"Фаза: %s | Волна: %d | Очки: %d" % [current_phase, wave, score],
		"Еда: %d | Голод: %s" % [int(resources["food"]), "да" if starving else "нет"],
		"Юниты: защитники %d | враги %d" % [_count_faction(&"defender"), _count_faction(&"enemy")],
	]
	if director != null:
		lines.append(
			(
				"Перенос очков: %d | Тактики партии: %s"
				% [director.carryover_points, ", ".join(director.used_tactics)]
			)
		)
		lines.append("Обозов в пути: %d" % get_wagons().size())
		for general in director.generals:
			if is_instance_valid(general):
				var state_text: String = state_names[clampi(int(general.state), 0, 4)]
				lines.append(
					(
						"  ⚔ %s [%s]: %s | %d/%d"
						% [
							general.display_name,
							state_text,
							general.tactic_id,
							general.army_strength(),
							general.initial_strength
						]
					)
				)
	return "\n".join(lines)


func toggle_save_menu() -> void:
	save_bar.visible = not save_bar.visible


func toggle_pause() -> void:
	paused = not paused
	pause_panel.visible = paused
	save_bar.visible = false
	get_tree().paused = paused
	set_status_message("Игра на паузе" if paused else "Игра продолжена")
	if hud != null:
		hud.update_pause_button()


func restart_current_game() -> void:
	_reset_temporary_game_state()
	get_tree().paused = false
	paused = false
	pause_panel.visible = false
	Engine.time_scale = 1.0
	if hud != null:
		hud.update_speed_buttons()
		hud.update_pause_button()
	var selected_size: Vector2i = MAP_SIZES[game_map_size]
	world_map.generate(selected_size.x, selected_size.y, 0)
	map_renderer.setup(world_map)
	if supply_routes_menu != null:
		supply_routes_menu.reset_routes()
	gate_open = true
	map_renderer.set_gate_closed(false)
	gate_toggled.emit(gate_open)
	resources = {
		"gold": 120, "food": STARTING_FOOD, "population": 30,
		"wood": 120, "stone": 80
	}
	supply_stocks = {"arrows": 0, "armor": 0, "weapons": 0}
	upgrade_levels = {
		"walls": 0, "garrison": 0, "marksmen": 0, "smithy": 0, "spirit": 0, "granary": 0
	}
	wave = 0
	score = 0
	build_time = 45.0
	_set_starving(false)
	set_current_phase(&"build")
	if director != null:
		director.wave_cleared()
		director.carryover_points = 0
		director.used_tactics.clear()
		director.used_names.clear()
	unit_commands.reset_deployment_reserve()
	if council != null:
		council.reset_run()
	apply_supply_buffs()
	if course_manager != null and campaign_mode:
		course_manager.begin_campaign()
		course_manager.events_held = campaign_mode and course_manager.enabled
		if historical_event_manager != null:
			historical_event_manager.begin_campaign()
	deployment_menu.begin_deployment()
	queue_redraw()
	update_ui()


func save_slot(slot: int) -> bool:
	active_save_slot = slot
	var units_data: Array = []
	for unit: BattleUnit in active_defenders:
		_append_unit_save_data(units_data, unit)
	for unit: BattleUnit in active_enemies:
		_append_unit_save_data(units_data, unit)
	var data := {
		"seed": world_map.seed_value,
		"map_size": game_map_size,
		"difficulty": difficulty_level,
		"profile_name": profile_name,
		"campaign_mode": campaign_mode,
		"tutorial": tutorial_enabled,
		"victory_wave_target": victory_wave_target,
		"wave": wave,
		"score": score,
		"elapsed_time": elapsed_time,
		"phase": str(current_phase),
		"build_time": build_time,
		"siege_ladders": _siege_ladder_save_data(),
		"resources": resources,
		"supplies": supply_stocks.duplicate(true),
		"upgrades": upgrade_levels.duplicate(true),
		"fortifications": FortificationSystem.save_state(world_map),
		"council": council.get_save_data() if council != null else {},
		"course": course_manager.get_save_data() if course_manager != null else {},
		"historical_events":
		historical_event_manager.get_save_data() if historical_event_manager != null else {},
		"diplomacy": diplomatic_manager.get_save_data() if diplomatic_manager != null else {},
		"supply_routes": supply_routes_menu.get_save_data() if supply_routes_menu != null else {},
		"units": units_data
	}
	var saved := save_manager.save_game(slot, data)
	if saved:
		set_status_message("Игра сохранена в слот %d" % slot)
	else:
		set_status_message("Не удалось сохранить игру в слот %d" % slot)
	return saved


func _append_unit_save_data(units_data: Array, unit: BattleUnit) -> void:
	if not is_instance_valid(unit) or unit.v2_dying >= 0.0:
		return
	units_data.append({
		"faction": str(unit.faction),
		"kind": str(unit.unit_kind),
		"x": unit.global_position.x,
		"y": unit.global_position.y,
		"hp": unit.hp
	})


func load_slot(slot: int) -> void:
	var data := save_manager.load_game(slot)
	if data.is_empty():
		set_status_message("Слот %d пуст" % slot)
		return
	active_save_slot = slot
	_reset_temporary_game_state()
	game_map_size = int(data.get("map_size", 1))
	profile_name = str(data.get("profile_name", profile_name))
	tutorial_enabled = bool(data.get("tutorial", tutorial_enabled))
	var selected_size: Vector2i = MAP_SIZES[game_map_size]
	var saved_seed := int(data.get("seed", 1))
	if saved_seed == 0:
		saved_seed = 1
	world_map.generate(selected_size.x, selected_size.y, saved_seed)
	FortificationSystem.restore_state(world_map, data.get("fortifications", {}))
	map_renderer.setup(world_map)
	for ladder_data in data.get("siege_ladders", []):
		if ladder_data is Dictionary:
			deploy_siege_ladder(
				Vector2i(int(ladder_data.get("x", -1)), int(ladder_data.get("y", -1)))
			)
	if supply_routes_menu != null:
		supply_routes_menu.rebuild_routes(data.get("supply_routes", {}))
	gate_open = true
	map_renderer.set_gate_closed(false)
	gate_toggled.emit(gate_open)
	resources = data["resources"].duplicate(true)
	resources["wood"] = int(resources.get("wood", 0))
	resources["stone"] = int(resources.get("stone", 0))
	if data.has("supplies"):
		supply_stocks = data["supplies"].duplicate(true)
	if data.has("upgrades"):
		upgrade_levels = data["upgrades"].duplicate(true)
	if data.has("council") and council != null:
		council.load_save_data(data["council"])
	wave = int(data["wave"])
	score = int(data.get("score", 0))
	elapsed_time = float(data.get("elapsed_time", 0.0))
	set_current_phase(StringName(data["phase"]))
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
	for unit_data in data["units"]:
		var unit := BattleUnitScene.instantiate() as BattleUnit
		unit.configure(StringName(unit_data["faction"]), StringName(unit_data["kind"]))
		unit.game_ref = self
		if not unit.died.is_connected(_on_battle_unit_died):
			unit.died.connect(_on_battle_unit_died)
		unit.position = Vector2(float(unit_data["x"]), float(unit_data["y"]))
		unit.hp = float(unit_data["hp"])
		if unit.faction == &"defender":
			unit.order_mode = &"hold"
		unit.add_to_group("battle_units")
		add_child(unit)
		_register_active_unit(unit)
	apply_supply_buffs()
	if current_phase == &"siege" and director != null:
		director.current_wave = wave
		director.adopt_existing_enemies()
		if convoy_manager != null:
			convoy_manager.start_wave()
	if current_phase == &"build" and director != null:
		director.plan_next_wave(wave + 1)
	set_status_message("Игра загружена из слота %d" % slot)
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
