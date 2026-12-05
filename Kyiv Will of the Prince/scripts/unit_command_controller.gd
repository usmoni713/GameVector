class_name UnitCommandController
extends Node2D

signal reserve_changed(kind: StringName, remaining: int)
signal selection_changed
signal gate_selection_changed
signal command_state_changed

var game
var reserve_units: Dictionary = {
	&"swordsman": 25,
	&"archer": 25,
}
const DEPLOYMENT_SPACING := 22.0
var selected_reserve_kind: StringName = &""
var selected_units: Array[BattleUnit] = []
var selected_gate_index := -1
var selected_formation: StringName = &"rectangle"
var right_button_held := false
var right_dragging := false
var drag_start := Vector2.ZERO
var last_left_click_kind: StringName = &""
var last_left_click_time := -1.0
const DOUBLE_RIGHT_CLICK_WINDOW := 0.3
var pending_right_click := false
var pending_right_click_time := -1.0
var pending_right_click_position := Vector2.ZERO
var pending_right_click_timer: Timer


func setup(game_node: Node) -> void:
	game = game_node
	set_process_unhandled_input(false)
	pending_right_click_timer = Timer.new()
	pending_right_click_timer.one_shot = true
	pending_right_click_timer.wait_time = DOUBLE_RIGHT_CLICK_WINDOW
	pending_right_click_timer.ignore_time_scale = true
	pending_right_click_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(pending_right_click_timer)
	pending_right_click_timer.timeout.connect(_execute_pending_right_click)


func reset_deployment_reserve() -> void:
	reserve_units = {
		&"swordsman": 25,
		&"archer": 25,
	}
	selected_reserve_kind = &""


func place_selected_unit(position: Vector2) -> void:
	if selected_reserve_kind.is_empty():
		return
	var reserve_kind := selected_reserve_kind
	var count := get_reserve_count(reserve_kind)
	if count <= 0:
		return
	var positions := _find_deployment_square(position, count)
	if positions.is_empty():
		game.status_label.text = "Не найдено свободного места для всего отряда квадратом."
		return
	var kind_map := {
		&"militia": &"shield",
		&"swordsman": &"light_sword",
		&"spearman": &"pikeman",
		&"archer": &"archer",
		&"crossbowman": &"crossbow",
		&"light_cavalry": &"light_cavalry",
		&"heavy_cavalry": &"heavy_cavalry"
	}
	for unit_position in positions:
		game.spawn_unit(kind_map[reserve_kind], &"defender", unit_position)
	reserve_units[reserve_kind] = 0
	selected_reserve_kind = &""
	reserve_changed.emit(reserve_kind, 0)
	game.status_label.text = "%s ×%d размещены квадратом." % [
		unit_name(reserve_kind), count
	]
	game.update_ui()


func _find_deployment_square(target_position: Vector2, count: int) -> Array[Vector2]:
	var map: WorldMap = game.world_map
	var candidate_centers: Array[Vector2] = []
	var bounds := map.castle_cell_bounds()
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var cell := Vector2i(x, y)
			if not map.castle_contains_cell(cell):
				continue
			var tile: int = map.get_tile(x, y)
			if tile in [WorldMap.Tile.COURTYARD, WorldMap.Tile.ROAD]:
				candidate_centers.append(map.to_world(cell))
	candidate_centers.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return a.distance_squared_to(target_position) < b.distance_squared_to(target_position))

	var occupied_positions: Array[Vector2] = []
	for unit in game.get_tree().get_nodes_in_group("battle_units"):
		if unit is BattleUnit and unit.faction == &"defender":
			occupied_positions.append(unit.global_position)
	for center in candidate_centers:
		var positions := _square_positions(center, count)
		if _is_clear_deployment_square(positions, occupied_positions):
			return positions
	return []


func _square_positions(center: Vector2, count: int) -> Array[Vector2]:
	var positions: Array[Vector2] = []
	var side := ceili(sqrt(float(count)))
	var half_span := float(side - 1) * DEPLOYMENT_SPACING * 0.5
	for index in count:
		var column := index % side
		var row := index / side
		positions.append(center + Vector2(
				float(column) * DEPLOYMENT_SPACING - half_span,
				float(row) * DEPLOYMENT_SPACING - half_span))
	return positions


func _is_clear_deployment_square(positions: Array[Vector2],
		occupied_positions: Array[Vector2]) -> bool:
	for position in positions:
		var cell: Vector2i = game.world_map.to_grid(position)
		if not game.world_map.castle_contains_cell(cell):
			return false
		var tile: int = game.world_map.get_tile(cell.x, cell.y)
		if tile not in [WorldMap.Tile.COURTYARD, WorldMap.Tile.ROAD]:
			return false
		for occupied in occupied_positions:
			if position.distance_squared_to(occupied) < 324.0:
				return false
	return true


func handle_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_cancel_pending_right_click()
			_handle_left_click(game.get_global_mouse_position())
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if event.pressed:
				right_button_held = true
				right_dragging = false
				drag_start = game.get_global_mouse_position()
			else:
				right_button_held = false
				if right_dragging:
					_cancel_pending_right_click()
					_complete_box_selection(game.get_global_mouse_position())
				else:
					_handle_right_click_release(game.get_global_mouse_position())
				right_dragging = false
	elif event is InputEventMouseMotion and right_button_held:
		if drag_start.distance_to(game.get_global_mouse_position()) >= 12.0:
			right_dragging = true
		queue_redraw()


func _process(_delta: float) -> void:
	_purge_dead()
	if right_button_held:
		queue_redraw()


## Убираем из выделения уничтоженных юнитов — иначе краш
## "assignment on a base object of type 'previously freed'".
func _purge_dead() -> void:
	var previous_size := selected_units.size()
	for i in range(selected_units.size() - 1, -1, -1):
		if not is_instance_valid(selected_units[i]) \
				or not selected_units[i].is_in_group("battle_units"):
			selected_units.remove_at(i)
	if selected_units.size() != previous_size:
		selection_changed.emit()


func forget_unit(unit: BattleUnit) -> void:
	if not is_instance_valid(unit):
		return
	unit.set_selected(false)
	var previous_size := selected_units.size()
	selected_units.erase(unit)
	if selected_units.size() != previous_size:
		selection_changed.emit()


func _draw() -> void:
	if not right_button_held or not right_dragging:
		return
	var current_position: Vector2 = game.get_global_mouse_position()
	var rect := Rect2(drag_start, current_position - drag_start).abs()
	draw_rect(rect, Color(1.0, 0.82, 0.25, 0.12), true)
	draw_rect(rect, Color(1.0, 0.82, 0.25), false, 2.0)


func select_reserve_unit(kind: StringName) -> void:
	selected_reserve_kind = kind
	game.status_label.text = "Разместите отряд в замке: " + unit_name(kind) + " (ЛКМ)"


func get_reserve_count(kind: StringName) -> int:
	return int(reserve_units.get(kind, 0))


func _handle_left_click(position: Vector2) -> void:
	if not selected_reserve_kind.is_empty():
		place_selected_unit(position)
		return
	var gate_index := _gatehouse_at(position)
	if gate_index >= 0:
		select_gatehouse(gate_index)
		return
	var clicked_unit: BattleUnit
	var nearest_distance := INF
	for unit in game.get_tree().get_nodes_in_group("battle_units"):
		if unit is BattleUnit and unit.faction == &"defender":
			var distance: float = unit.global_position.distance_to(position)
			if distance < 24.0 and distance < nearest_distance:
				clicked_unit = unit
				nearest_distance = distance
	if clicked_unit == null:
		_clear_all_selection()
		return

	var now := Time.get_ticks_msec() * 0.001
	if last_left_click_kind == clicked_unit.unit_kind and now - last_left_click_time < 0.45:
		_select_all_of_kind(clicked_unit.unit_kind)
	else:
		_clear_selection()
		_clear_gate_selection()
		clicked_unit.set_selected(true)
		selected_units.append(clicked_unit)
		selection_changed.emit()
	last_left_click_kind = clicked_unit.unit_kind
	last_left_click_time = now
	game.status_label.text = "Выбрано: %d" % selected_units.size()


func unit_name(kind: StringName) -> String:
	match kind:
		&"militia": return "пехота со щитом"
		&"swordsman": return "мечники со щитами"
		&"spearman": return "копейщики"
		&"archer": return "лучники"
		&"crossbowman": return "арбалетчики"
		&"light_cavalry": return "лёгкая конница"
		&"heavy_cavalry": return "тяжёлая конница"
	return str(kind)


func _clear_selection() -> void:
	for unit in selected_units:
		if is_instance_valid(unit):
			unit.set_selected(false)
	selected_units.clear()


func _clear_gate_selection() -> void:
	if selected_gate_index < 0:
		return
	selected_gate_index = -1
	if game != null and game.get("map_renderer") != null:
		game.map_renderer.set_selected_gatehouse(-1)
	gate_selection_changed.emit()


func _clear_all_selection() -> void:
	_clear_selection()
	_clear_gate_selection()
	selection_changed.emit()


func select_gatehouse(index: int) -> void:
	if game == null or game.world_map == null \
			or index < 0 or index >= game.world_map.fortification_gatehouses.size():
		return
	_clear_selection()
	selected_gate_index = index
	var gatehouse: Dictionary = game.world_map.fortification_gatehouses[index]
	if game.get("map_renderer") != null:
		game.map_renderer.set_selected_gatehouse(index)
	if game.get("camera") != null:
		game.camera.global_position = gatehouse["outer_center"]
	gate_selection_changed.emit()
	selection_changed.emit()


func _gatehouse_at(position: Vector2) -> int:
	if game == null or game.world_map == null:
		return -1
	for index in game.world_map.fortification_gatehouses.size():
		var gatehouse: Dictionary = game.world_map.fortification_gatehouses[index]
		var tangent: Vector2 = gatehouse.get("tangent", Vector2.RIGHT)
		var inward: Vector2 = gatehouse.get("inward", Vector2.DOWN)
		var half_width := float(gatehouse.get("width", 48.0)) * 0.5 + 12.0
		var half_thickness := float(gatehouse.get("thickness", 24.0)) * 0.5 + 12.0
		for center_key in ["outer_center", "inner_center"]:
			if not gatehouse.has(center_key):
				continue
			var offset: Vector2 = position - gatehouse[center_key]
			if absf(offset.dot(tangent)) <= half_width \
					and absf(offset.dot(inward)) <= half_thickness:
				return index
	return -1


func _handle_right_click_release(position: Vector2) -> void:
	var now := Time.get_ticks_msec() * 0.001
	if pending_right_click \
			and now - pending_right_click_time <= DOUBLE_RIGHT_CLICK_WINDOW:
		_cancel_pending_right_click()
		_clear_all_selection()
		game.status_label.text = "Выделение сброшено"
		return
	pending_right_click = true
	pending_right_click_time = now
	pending_right_click_position = position
	pending_right_click_timer.start()


func _execute_pending_right_click() -> void:
	if not pending_right_click:
		return
	pending_right_click = false
	pending_right_click_time = -1.0
	if not selected_units.is_empty():
		_issue_move_order(pending_right_click_position)


func _cancel_pending_right_click() -> void:
	pending_right_click = false
	pending_right_click_time = -1.0
	if pending_right_click_timer != null:
		pending_right_click_timer.stop()


func _select_all_of_kind(kind: StringName) -> void:
	_clear_selection()
	_clear_gate_selection()
	for unit in game.get_tree().get_nodes_in_group("battle_units"):
		if unit is BattleUnit and unit.faction == &"defender" and unit.unit_kind == kind:
			unit.set_selected(true)
			selected_units.append(unit)
	selection_changed.emit()
	game.status_label.text = "Выбраны все юниты типа: %d" % selected_units.size()


func _complete_box_selection(end_position: Vector2) -> void:
	var rect := Rect2(drag_start, end_position - drag_start).abs()
	_clear_selection()
	_clear_gate_selection()
	for unit in game.get_tree().get_nodes_in_group("battle_units"):
		if unit is BattleUnit and unit.faction == &"defender" and rect.has_point(unit.global_position):
			unit.set_selected(true)
			selected_units.append(unit)
	selection_changed.emit()
	game.status_label.text = "Выбрано рамкой: %d" % selected_units.size()


func _issue_move_order(destination: Vector2) -> void:
	_purge_dead()
	if selected_units.is_empty():
		return
	var map: WorldMap = game.world_map
	if map.is_fortification_world_point(destination):
		var center_t := float(map.wall_t(destination))
		var spacing := 26.0
		var first_offset := -float(selected_units.size() - 1) * spacing * 0.5
		for index in selected_units.size():
			var unit := selected_units[index]
			var slot_t := center_t + first_offset + float(index) * spacing
			unit.issue_wall_order(map.wall_point(slot_t))
		game.status_label.text = "Отряд занимает позиции на стене"
		return
	var offsets := _formation_offsets(selected_units.size(), selected_formation)
	for index in selected_units.size():
		var unit := selected_units[index]
		var unit_destination := destination + offsets[index]
		unit.issue_ground_order(unit_destination)
		unit.garrison_point = Vector2.ZERO
	game.status_label.text = "Отряд движется строем: " + str(selected_formation)


func _formation_offsets(count: int, formation: StringName) -> Array[Vector2]:
	var offsets: Array[Vector2] = []
	if count <= 0:
		return offsets
	match formation:
		&"rectangle":
			var columns := ceili(sqrt(count))
			for i in count:
				offsets.append(Vector2(float(i % columns) * 18.0 - columns * 9.0, float(i / columns) * 18.0))
		&"square":
			var side := ceili(sqrt(count))
			for i in count:
				offsets.append(Vector2(float(i % side) * 18.0 - side * 9.0, float(i / side) * 18.0 - side * 9.0))
		&"circle", &"hollow_circle":
			var radius := 72.0 if formation == &"circle" else 112.0
			for i in count:
				var angle := TAU * i / float(count)
				offsets.append(Vector2(cos(angle), sin(angle)) * radius)
		&"diamond":
			var side := ceili(sqrt(count))
			for i in count:
				var x := i % side
				var y := i / side
				offsets.append(Vector2(float(x - y) * 12.0, float(x + y - side) * 12.0))
		&"triangle":
			var row := 0
			var position_in_row := 0
			for i in count:
				if position_in_row >= row + 1:
					row += 1
					position_in_row = 0
				offsets.append(Vector2(float(position_in_row - row) * 18.0, float(row) * 18.0))
				position_in_row += 1
		&"shields":
			for i in count:
				offsets.append(Vector2(float(i % 10) * 14.0 - 63.0, float(i / 10) * 18.0))
		&"line":
			# Растянутся: одна шеренга с шагом 26px.
			var spacing := 26.0
			var half := float(count - 1) * spacing * 0.5
			for i in count:
				offsets.append(Vector2(float(i) * spacing - half, 0.0))
		_:
			for i in count:
				offsets.append(Vector2(float(i % 8) * 16.0 - 56.0, float(i / 8) * 16.0))
	return offsets


func set_formation(formation: StringName) -> void:
	_purge_dead()
	selected_formation = formation
	for unit in selected_units:
		if is_instance_valid(unit):
			unit.set_shields_raised(formation == &"shields")
	game.status_label.text = "Строй: " + str(formation)
	command_state_changed.emit()


func set_order(order: StringName) -> void:
	_purge_dead()
	for unit in selected_units:
		if is_instance_valid(unit):
			unit.order_mode = order
			if order != &"garrison":
				unit.garrison_point = Vector2.ZERO
	game.status_label.text = "Приказ: " + str(order)
	command_state_changed.emit()


## ---------- Команды войск (кнопки HUD) ----------

## «Защищать позиции»: стоят на месте, бьют только то, что подошло.
func command_hold_position() -> void:
	set_order(&"hold")
	game.hud.add_warning("🛡 Позиция держится — ждём врага")


## «Поиск и уничтожение»: сами находят и атакуют ближайшего врага.
func command_search_destroy() -> void:
	set_order(&"search")
	game.hud.add_warning("⚔ Поиск и уничтожение")


## «Стать на расстоянии»: стрелки держат дистанцию, отходят от напора.
func command_stand_range() -> void:
	set_order(&"stand_range")
	game.hud.add_warning("🏹 Держим дистанцию")


## «Встать в плотный строй»: квадрат в центре выделения.
func command_form_tight() -> void:
	_purge_dead()
	if selected_units.is_empty():
		return
	selected_formation = &"square"
	var centroid := Vector2.ZERO
	for unit in selected_units:
		if is_instance_valid(unit):
			centroid += unit.global_position
	centroid /= float(selected_units.size())
	_issue_move_order(centroid)
	game.hud.add_warning("🧱 Плотный строй — квадрат!")
	command_state_changed.emit()


func command_break_ranks() -> void:
	_purge_dead()
	if selected_units.is_empty():
		return
	selected_formation = &"rectangle"
	for unit in selected_units:
		if is_instance_valid(unit):
			unit.set_shields_raised(false)
	game.status_label.text = "Отряд рассыпался и держит обычный строй"
	game.hud.add_warning("↔ Отряд рассыпался")
	command_state_changed.emit()


## «Растянуться»: линия; второй клик по карте — куда растянуться.
func command_spread_line() -> void:
	_purge_dead()
	if selected_units.is_empty():
		return
	selected_formation = &"line"
	game.status_label.text = "Строй: линия — теперь клик по карте, чтобы растянуться"
	game.hud.add_warning("↔ Выберите точку на карте, чтобы растянуться в линию")
	command_state_changed.emit()


## «На стены»: поднимаются по башням и расходятся по периметру стен.
func command_garrison_walls() -> void:
	_purge_dead()
	if selected_units.is_empty():
		return
	var points: Array[Vector2] = game.wall_garrison_points(selected_units.size())
	for index in selected_units.size():
		var unit := selected_units[index]
		if is_instance_valid(unit):
			unit.garrison_point = points[index]
			unit.order_mode = &"garrison"
	game.status_label.text = "Гарнизон: на стены! (%d)" % selected_units.size()
	game.hud.add_warning("🏰 Гарнизон на стены — по башням на периметр!")
	command_state_changed.emit()


## «Сойти со стен»: спускаются к двору и снова в свободный поиск.
func command_dismount_walls() -> void:
	_purge_dead()
	for unit in selected_units:
		if is_instance_valid(unit):
			unit.garrison_point = Vector2.ZERO
			if unit.order_mode == &"garrison":
				unit.order_mode = &"search"
			var to_center: Vector2 = (game.castle_center() - unit.global_position).normalized()
			unit.move_destination = unit.global_position + to_center * 56.0
			unit.move_destination_active = true
	game.status_label.text = "Гарнизон сошёл со стен"
	command_state_changed.emit()


## «Ворота»: закрыть/открыть створы.
func command_toggle_gate() -> void:
	game.toggle_gate()


func command_halt() -> void:
	_purge_dead()
	for unit in selected_units:
		if not is_instance_valid(unit):
			continue
		unit.order_mode = &"stop"
		unit.move_destination_active = false
		unit.garrison_point = Vector2.ZERO
	game.status_label.text = "Выбранные бойцы остановлены"
	command_state_changed.emit()


func command_pike_wall() -> void:
	_purge_dead()
	var pikemen := 0
	for unit in selected_units:
		if not is_instance_valid(unit) or unit.unit_kind != &"pikeman":
			continue
		unit.order_mode = &"hold"
		unit.move_destination_active = false
		unit.garrison_point = Vector2.ZERO
		unit.set_shields_raised(true)
		pikemen += 1
	if pikemen == 0:
		game.status_label.text = "Для стены копий выделите копейщиков"
	else:
		game.status_label.text = "Копейщики сомкнули стену копий"
	command_state_changed.emit()


func command_toggle_fire() -> void:
	_purge_dead()
	if selected_units.is_empty():
		return
	var enable_fire := false
	for unit in selected_units:
		if is_instance_valid(unit) and not unit.fire_at_will:
			enable_fire = true
			break
	for unit in selected_units:
		if is_instance_valid(unit):
			unit.fire_at_will = enable_fire
	game.status_label.text = "Огонь по усмотрению" if enable_fire else "Огонь запрещён"
	command_state_changed.emit()


func command_split_selection() -> void:
	_purge_dead()
	if selected_units.size() < 2:
		game.status_label.text = "Для разделения выделите не менее двух бойцов"
		return
	var keep_count := ceili(float(selected_units.size()) * 0.5)
	for index in range(keep_count, selected_units.size()):
		selected_units[index].set_selected(false)
	selected_units.resize(keep_count)
	game.status_label.text = "Выделена половина отряда: %d бойцов" % keep_count
	selection_changed.emit()
