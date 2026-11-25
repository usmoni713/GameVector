extends Node2D
## Основной контроллер. Строительство зданий УДАЛЕНО: экономия держится на еде —
## обозы идут к замку во время осады, рейдеры врага их перехватывают.
## Кнопок на старте нет: мышь (выделение/приказы) + горячие клавиши.
## DEV-режим: F1 справка, F3 отладка, F4 волна, F5 зачистка, F6 ресурсы,
## F7/F8 урон/ремонт замка, F9 скорость времени, F10 обоз, F12 рестарт.
## U — галерея меню (все сразу), I — меню по одному, P — код позиций.

const WorldMapScript = preload("res://scripts/world_map.gd")
const SaveManagerScript = preload("res://scripts/save_manager.gd")
const BattleUnitScript = preload("res://scripts/unit.gd")
const MapRendererScript = preload("res://scripts/map_renderer.gd")
const UnitCommandControllerScript = preload("res://scripts/unit_command_controller.gd")
const GameHUDScript = preload("res://scripts/game_hud.gd")
const DevMenuGalleryScript = preload("res://scripts/dev_menu_gallery.gd")
const AIDirectorScript = preload("res://scripts/ai/ai_director.gd")
const ReinforcementCouncilScript = preload("res://scripts/reinforcement_council.gd")

var world_map: WorldMap
var save_manager: SaveManager
var director: AIDirector
var council: ReinforcementCouncil
## Припасы из совета: стрелы/броня/оружие — стековые бонусы гарнизону.
var supply_stocks := {"arrows": 0, "armor": 0, "weapons": 0}
## Прокачка из Военного совета: уровни улучшений на всю партию.
var upgrade_levels := {"walls": 0, "garrison": 0, "marksmen": 0, "smithy": 0, "spirit": 0, "granary": 0}
const BASE_CASTLE_HP := 1000.0
## Каталог улучшений: id, метка, описание, макс. уровень, цена за уровень.
const UPGRADE_CATALOG := [
	{"id": "walls", "label": "Кладка стен", "desc": "Прочность замка +20% за уровень",
		"levels": 3, "cost": [60, 100, 160]},
	{"id": "garrison", "label": "Щиты гарнизона", "desc": "Защитники +3% блока за уровень",
		"levels": 3, "cost": [50, 90, 140]},
	{"id": "marksmen", "label": "Стрельба", "desc": "Лучники и арбалетчики +10% урона за уровень",
		"levels": 3, "cost": [55, 95, 150]},
	{"id": "smithy", "label": "Кузница", "desc": "Всё войско +5% урона за уровень",
		"levels": 2, "cost": [80, 140]},
	{"id": "spirit", "label": "Боевой дух", "desc": "Скорость атаки +8% за уровень",
		"levels": 2, "cost": [70, 120]},
	{"id": "granary", "label": "Амбар", "desc": "+30 еды после каждой волны за уровень",
		"levels": 2, "cost": [40, 70]},
]
var rng := RandomNumberGenerator.new()

var resources := {"gold": 120, "food": 220, "population": 30}

var castle_hp := 1000.0
var castle_max_hp := 1000.0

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
var tutorial_enabled := true
var fast_resources_enabled := false
var starving := false
var camera: Camera2D
var ui: CanvasLayer
var status_label: Label
var resource_label: Label
var phase_label: Label
var save_bar: HBoxContainer
var pause_panel: PanelContainer
var map_renderer: MapRenderer
var unit_commands: UnitCommandController
var hud: GameHUD
var menu_gallery: DevMenuGallery
var debug_visible := false
## Ворота замка: открыты по умолчанию; закрытые блокируют проход юнитов.
var gate_open := true


func _ready() -> void:
	rng.randomize()
	world_map = WorldMapScript.new()
	save_manager = SaveManagerScript.new()
	apply_pending_setup()
	var map_sizes := [Vector2i(72, 52), Vector2i(96, 68), Vector2i(128, 88)]
	var selected_size: Vector2i = map_sizes[game_map_size]
	world_map.generate(selected_size.x, selected_size.y, 0)
	camera = Camera2D.new()
	camera.position = world_map.to_world(world_map.castle_position)
	camera.zoom = Vector2(0.55, 0.55)
	add_child(camera)
	map_renderer = MapRendererScript.new()
	add_child(map_renderer)
	map_renderer.setup(world_map.columns, world_map.rows)
	unit_commands = UnitCommandControllerScript.new()
	add_child(unit_commands)
	unit_commands.setup(self)
	create_ui()
	director = AIDirectorScript.new()
	add_child(director)
	director.setup(self)
	director.warning.connect(hud.add_warning)
	council = ReinforcementCouncilScript.new()
	add_child(council)
	council.setup(self)
	spawn_initial_defenders()
	apply_supply_buffs()
	current_phase = &"build"
	queue_redraw()
	add_to_group("game_world")
	_setup_menu_gallery()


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


func create_ui() -> void:
	hud = GameHUDScript.new()
	add_child(hud)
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


func get_wagons() -> Array:
	return director.get_wagons() if director != null else []


func on_wagon_arrived(food: float) -> void:
	resources["food"] = float(resources["food"]) + food
	hud.add_warning("🛒 Обоз дошёл до замка: +%d еды" % int(food))


func on_general_slain() -> void:
	score += 150


func apply_sap_damage(amount: float) -> void:
	castle_hp -= amount
	hud.add_warning("⚠ Подкоп! Кладка обрушилась (−%d крепости)" % int(amount))
	_check_castle_fall()


func apply_catapult_hit(amount: float) -> void:
	castle_hp -= amount
	_check_castle_fall()


func _check_castle_fall() -> void:
	if castle_hp <= 0.0 and current_phase != &"defeat":
		defeat()


func _unhandled_input(event: InputEvent) -> void:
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
	elif event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_ESCAPE:
				if council != null and council.visible:
					council.close()
				else:
					toggle_pause()
			KEY_F1:
				hud.toggle_help()
			KEY_F2:
				save_slot(1)
			KEY_F3:
				toggle_debug()
			KEY_F4:
				dev_next_wave()
			KEY_F5:
				dev_clear_enemies()
			KEY_F6:
				dev_resources()
			KEY_F7:
				dev_damage_castle()
			KEY_F8:
				dev_heal_castle()
			KEY_F9:
				dev_timescale()
			KEY_F10:
				dev_spawn_wagon()
			KEY_F11:
				toggle_fullscreen()
			KEY_F12:
				restart_current_game()
			KEY_C:
				toggle_council()
			KEY_G:
				toggle_gate()
			_:
				var direction := Vector2.ZERO
				if event.keycode == KEY_W: direction.y -= 1
				elif event.keycode == KEY_S: direction.y += 1
				elif event.keycode == KEY_A: direction.x -= 1
				elif event.keycode == KEY_D: direction.x += 1
				if direction != Vector2.ZERO:
					camera.position += direction * 55.0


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
			unit.queue_free()
	status_label.text = "DEV: враги зачищены"


func dev_resources() -> void:
	resources["food"] = float(resources["food"]) + 1000.0
	resources["gold"] = int(resources["gold"]) + 500
	status_label.text = "DEV: +1000 еды, +500 золота"


func dev_damage_castle() -> void:
	castle_hp = maxf(1.0, castle_hp - castle_max_hp * 0.2)


func dev_heal_castle() -> void:
	castle_hp = castle_max_hp


func dev_timescale() -> void:
	var scale := 3.0 if Engine.time_scale < 2.0 else 1.0
	Engine.time_scale = scale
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
	current_phase = &"siege"
	wave += 1
	build_time = 0.0
	status_label.text = "Волна %d началась!" % wave
	if director != null:
		director.launch_wave(wave)
	map_renderer.add_siege_equipment(wave, world_map.columns, world_map.rows)
	update_ui()


func spawn_initial_defenders() -> void:
	var center := world_map.to_world(world_map.castle_position)
	var defenders := [
		[&"shield", 12],
		[&"archer", 7],
		[&"pikeman", 5],
		[&"light_sword", 5],
		[&"crossbow", 4],
		[&"light_cavalry", 3],
		[&"heavy_cavalry", 2]
	]
	for group in defenders:
		for i in group[1]:
			spawn_unit(group[0], &"defender", center + Vector2(rng.randf_range(-90, 90), rng.randf_range(-70, 70)))


func spawn_unit(kind: StringName, faction: StringName, position: Vector2) -> BattleUnit:
	var unit: BattleUnit = BattleUnitScript.new()
	unit.configure(faction, kind)
	unit.game_ref = self
	unit.position = position
	unit.add_to_group("battle_units")
	add_child(unit)
	return unit


## ---------- Ворота и стены ----------

func toggle_gate() -> void:
	gate_open = not gate_open
	if map_renderer != null:
		map_renderer.set_gate_closed(not gate_open)
	var text := "Ворота закрыты — враг не пройдёт" if not gate_open else "Ворота открыты"
	status_label.text = text
	hud.add_warning("🚪 " + text)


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
		council.open("⚑ Военный совет — волна %d отражена" % wave)


## Покупка улучшения: true — куплено (золото списано, эффект применён).
func apply_upgrade(id: String) -> bool:
	if not upgrade_levels.has(id):
		return false
	var spec: Dictionary = {}
	for entry in UPGRADE_CATALOG:
		if str(entry["id"]) == id:
			spec = entry
			break
	if spec.is_empty():
		return false
	var level := int(upgrade_levels[id])
	if level >= int(spec["levels"]):
		return false
	var price := int(spec["cost"][level])
	if int(resources["gold"]) < price:
		return false
	resources["gold"] = int(resources["gold"]) - price
	upgrade_levels[id] = level + 1
	_apply_upgrade_effects(id, level + 1)
	return true


func _apply_upgrade_effects(id: String, level: int) -> void:
	match id:
		"walls":
			var ratio := 1.0 if castle_max_hp <= 0.0 else castle_hp / castle_max_hp
			castle_max_hp = BASE_CASTLE_HP * (1.0 + 0.2 * float(level))
			castle_hp = castle_max_hp * ratio
		"granary":
			resources["food"] = float(resources["food"]) + 30.0 * float(level)
	# Боевые улучшения бойцам применяет apply_supply_buffs.
	apply_supply_buffs()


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
	var smithy_l := float(upgrade_levels.get("smithy", 0))
	var marksmen_l := float(upgrade_levels.get("marksmen", 0))
	var garrison_l := float(upgrade_levels.get("garrison", 0))
	var spirit_l := float(upgrade_levels.get("spirit", 0))
	for unit in get_tree().get_nodes_in_group("battle_units"):
		if unit is BattleUnit and unit.faction == &"defender" and is_instance_valid(unit):
			var mult := 1.0 + 0.05 * minf(float(supply_stocks["weapons"]), 10.0) \
					+ 0.05 * smithy_l
			if unit.unit_kind in [&"archer", &"crossbow"]:
				mult += 0.08 * minf(float(supply_stocks["arrows"]), 8.0) + 0.10 * marksmen_l
			unit.damage_mult = minf(mult, 2.2)
			unit.extra_block = minf(
					0.03 * float(supply_stocks["armor"]) + 0.03 * garrison_l, 0.45)
			unit.cooldown_mult = maxf(0.6, 1.0 - 0.08 * spirit_l)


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


func _process(delta: float) -> void:
	elapsed_time += delta
	if current_phase == &"build":
		build_time -= delta
		if build_time <= 0.0:
			start_siege()
	elif current_phase == &"siege":
		_tick_starvation(delta)
		apply_castle_damage(delta)
		check_siege_end()
	update_ui()


func _tick_starvation(delta: float) -> void:
	# Еда расходуется гарнизоном во время осады; обозы её привозят.
	var drain_rate := 0.12
	if director != null:
		drain_rate = float(director._cfg("starvation/food_per_second_per_pop", 0.12))
	var drain := drain_rate * float(resources["population"])
	if fast_resources_enabled:
		drain *= 0.5
	resources["food"] = maxf(0.0, float(resources["food"]) - drain * delta)
	var was_starving := starving
	starving = float(resources["food"]) <= 0.0
	if starving and not was_starving:
		status_label.text = "ГОЛОД! Гарнизон ослаблен"
		hud.add_warning("💀 Продовольствие кончилось — гарнизон дерётся на 15% слабее!")
	# Голод бьёт по боевому духу защитников.
	var morale := 0.85 if starving else 1.0
	for unit in get_tree().get_nodes_in_group("battle_units"):
		if unit is BattleUnit and unit.faction == &"defender":
			unit.morale_mult = morale


func apply_castle_damage(delta: float) -> void:
	# Большой замок: урон — враги в зоне стен (+1.5 клетки), а не круг вокруг центра.
	var zone := world_map.castle_rect_world().grow(1.5 * WorldMap.TILE_SIZE)
	var enemies_near_castle := 0
	for unit in get_tree().get_nodes_in_group("battle_units"):
		if unit is BattleUnit and unit.faction == &"enemy":
			if zone.has_point(unit.global_position):
				enemies_near_castle += 1
	if enemies_near_castle > 0:
		castle_hp -= float(enemies_near_castle) * 1.8 * delta
	if castle_hp <= 0.0:
		defeat()


func _count_faction(faction: StringName) -> int:
	var count := 0
	for unit in get_tree().get_nodes_in_group("battle_units"):
		if unit is BattleUnit and unit.faction == faction and is_instance_valid(unit):
			count += 1
	return count


func check_siege_end() -> void:
	if _count_faction(&"enemy") > 0:
		return
	if director != null:
		director.wave_cleared()
	score += 100
	if wave >= victory_wave_target:
		current_phase = &"victory"
		status_label.text = "Победа: замок выдержал все %d волн" % victory_wave_target
		update_ui()
		return
	current_phase = &"build"
	build_time = 45.0
	resources["gold"] = int(resources["gold"]) + 45
	resources["food"] = float(resources["food"]) + 60.0 \
			+ 30.0 * float(upgrade_levels.get("granary", 0))
	starving = false
	status_label.text = "Волна отражена. Началось время подготовки."
	update_ui()
	if council != null:
		council.open_for_wave()


func defeat() -> void:
	if current_phase == &"defeat":
		return
	current_phase = &"defeat"
	if council != null and council.visible:
		council.close()
	if director != null:
		director.wave_cleared()
	status_label.text = "Замок пал"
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
	if current_phase == &"build":
		phase_text = "Подготовка: %d сек | Волна %d" % [ceili(build_time), wave + 1]
	elif current_phase == &"siege":
		phase_text = "Осада: волна %d | Замок: %d%%" % [wave, int(castle_hp / castle_max_hp * 100.0)]
	elif current_phase == &"defeat":
		phase_text = "Замок взят"
	elif current_phase == &"victory":
		phase_text = "Победа | Очки: %d" % score
	if starving:
		phase_text += " | ⚠ ГОЛОД"
	phase_label.text = phase_text
	if debug_visible:
		hud.update_debug(_build_debug_info())
	if hud != null:
		hud.update_unit_counts()
		if hud.council_button != null:
			hud.council_button.visible = current_phase == &"build"


func _build_debug_info() -> String:
	var state_names := ["СБОР", "ВЫДВИЖЕНИЕ", "ШТУРМ", "ОТХОД", "СЛОМ"]
	var lines := [
		"FPS: %d" % Engine.get_frames_per_second(),
		"Фаза: %s | Волна: %d | Очки: %d" % [current_phase, wave, score],
		"Замок: %d/%d | Еда: %d | Голод: %s" % [
			int(castle_hp), int(castle_max_hp), int(resources["food"]), "да" if starving else "нет"],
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


func restart_current_game() -> void:
	get_tree().paused = false
	paused = false
	pause_panel.visible = false
	Engine.time_scale = 1.0
	var map_sizes := [Vector2i(72, 52), Vector2i(96, 68), Vector2i(128, 88)]
	var selected_size: Vector2i = map_sizes[game_map_size]
	world_map.generate(selected_size.x, selected_size.y, 0)
	map_renderer.setup(world_map.columns, world_map.rows)
	map_renderer.set_buildings([])
	gate_open = true
	map_renderer.set_gate_closed(false)
	resources = {"gold": 120, "food": 220, "population": 30}
	supply_stocks = {"arrows": 0, "armor": 0, "weapons": 0}
	upgrade_levels = {"walls": 0, "garrison": 0, "marksmen": 0, "smithy": 0, "spirit": 0, "granary": 0}
	castle_hp = BASE_CASTLE_HP
	castle_max_hp = BASE_CASTLE_HP
	wave = 0
	score = 0
	build_time = 45.0
	starving = false
	current_phase = &"build"
	if director != null:
		director.wave_cleared()
		director.carryover_points = 0
		director.used_tactics.clear()
		director.used_names.clear()
	for unit in get_tree().get_nodes_in_group("battle_units"):
		if is_instance_valid(unit):
			unit.queue_free()
	spawn_initial_defenders()
	if council != null:
		council.reset_run()
	apply_supply_buffs()
	queue_redraw()
	update_ui()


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
		"wave": wave,
		"score": score,
		"elapsed_time": elapsed_time,
		"phase": str(current_phase),
		"build_time": build_time,
		"castle_hp": castle_hp,
		"castle_max_hp": castle_max_hp,
		"resources": resources,
		"supplies": supply_stocks.duplicate(true),
		"upgrades": upgrade_levels.duplicate(true),
		"council": council.get_save_data() if council != null else {},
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
	var map_sizes := [Vector2i(72, 52), Vector2i(96, 68), Vector2i(128, 88)]
	var selected_size: Vector2i = map_sizes[game_map_size]
	world_map.generate(selected_size.x, selected_size.y, int(data["seed"]))
	map_renderer.setup(world_map.columns, world_map.rows)
	gate_open = true
	map_renderer.set_gate_closed(false)
	resources = data["resources"].duplicate(true)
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
	castle_hp = float(data["castle_hp"])
	castle_max_hp = float(data["castle_max_hp"])
	for unit in get_tree().get_nodes_in_group("battle_units"):
		if is_instance_valid(unit):
			unit.queue_free()
	for unit_data in data["units"]:
		var unit: BattleUnit = BattleUnitScript.new()
		unit.configure(StringName(unit_data["faction"]), StringName(unit_data["kind"]))
		unit.game_ref = self
		unit.position = Vector2(float(unit_data["x"]), float(unit_data["y"]))
		unit.hp = float(unit_data["hp"])
		unit.add_to_group("battle_units")
		add_child(unit)
	apply_supply_buffs()
	if current_phase == &"siege" and director != null:
		director.current_wave = wave
		director.adopt_existing_enemies()
	status_label.text = "Игра загружена из слота %d" % slot
	queue_redraw()
	update_ui()
