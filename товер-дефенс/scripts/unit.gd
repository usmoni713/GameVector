class_name BattleUnit
extends Node2D

var faction: StringName = &"defender"
var unit_kind: StringName = &"shield"
var max_hp: float = 100.0
var hp: float = 100.0
var damage: float = 12.0
var attack_range: float = 24.0
var speed: float = 24.0
var armor: float = 0.2
var attack_cooldown: float = 0.8
var cooldown: float = 0.0
var target: BattleUnit
var destination: Vector2
var armor_class: StringName = &"none"
var armor_melee: float = 0.0
var armor_ranged: float = 0.0
var pierce_ratio: float = 0.0
var charge_bonus: float = 1.0
var vs_cavalry_mult: float = 1.0
var charge_used: bool = false
var balance_key: StringName = &"militia"
var unit_sprite: Sprite2D
var selected: bool = false
var order_mode: StringName = &"search"
var formation_offset: Vector2 = Vector2.ZERO
var move_destination: Vector2 = Vector2.ZERO
var move_destination_active: bool = false
var shields_raised: bool = false
## ---------- Полевые приказы ИИ (генералы врага) ----------
signal died(unit: BattleUnit)
var army_general: Node = null
var ai_rally_point: Vector2 = Vector2.ZERO
var ai_aggro_range: float = 110.0
var retreat_point: Vector2 = Vector2.ZERO
var game_ref: Node = null
var morale_mult: float = 1.0
## Припасы из совета подкреплений: оружие/стрелы (урон) и броня (блок).
var damage_mult: float = 1.0
var extra_block: float = 0.0
var is_general_banner: bool = false
## Модификаторы строя (черепаха/клин/круг/крылья/колонна)
var form_speed_mult: float = 1.0
var form_ranged_block: float = 0.0
var form_charge_mult: float = 1.0
## Подкоп (сапа)
var dig_point: Vector2 = Vector2.ZERO
var dig_time_total: float = 14.0
var dig_progress: float = 0.0
## Вылазки — тревожим гарнизон, держим дистанцию
var harass_anchor: Vector2 = Vector2.ZERO
var harass_timer: float = 0.0
## ---------- Стены/башни/ворота ----------
var on_wall := false
var garrison_point := Vector2.ZERO
## ---------- Путь по сетке (обход стен/воды) ----------
var path_waypoints: PackedVector2Array = PackedVector2Array()
var path_index := 0
var path_goal := Vector2.ZERO
var path_cooldown := 0.0
## Модификатор скорости атаки (прокачка «Боевой дух»).
var cooldown_mult := 1.0
## ---------- Процедурная анимация (спрайты однослойные) ----------
var anim_last_pos := Vector2.ZERO
var walk_phase := 0.0
var attack_anim := 0.0
var attack_dir := Vector2.ZERO
var hit_flash := 0.0
var visual_lift := 0.0


func configure(p_faction: StringName, p_kind: StringName) -> void:
	faction = p_faction
	unit_kind = p_kind
	var balance := load_balance()
	# Новые типы врагов берут статы прямо из JSON по своему имени.
	if balance["units"].has(str(p_kind)):
		balance_key = p_kind
	else:
		match p_kind:
			&"shield", &"enemy":
				balance_key = &"militia"
			&"light_sword", &"enemy_heavy":
				balance_key = &"swordsman"
			&"pikeman":
				balance_key = &"spearman"
			&"archer":
				balance_key = &"archer"
			&"crossbow":
				balance_key = &"crossbowman"
			&"light_cavalry":
				balance_key = &"light_cavalry"
			&"heavy_cavalry":
				balance_key = &"heavy_cavalry"
			_:
				balance_key = &"militia"

	var unit_data: Dictionary = balance["units"][str(balance_key)]
	var armor_data: Dictionary = balance["armor_classes"][str(unit_data["armor_class"])]
	armor_class = StringName(unit_data["armor_class"])
	max_hp = float(unit_data["hp"])
	damage = float(unit_data["damage"])
	attack_cooldown = float(unit_data["attack_interval"])
	attack_range = float(unit_data["range"]) * 8.0
	speed = float(unit_data["base_speed"]) * 8.0 * float(armor_data["speed_mult"])
	pierce_ratio = float(unit_data["pierce_ratio"])
	charge_bonus = float(unit_data["charge_bonus"])
	vs_cavalry_mult = float(unit_data["vs_cavalry_mult"])
	armor_melee = float(armor_data["block_melee"])
	armor_ranged = float(armor_data["block_ranged"])
	hp = max_hp
	destination = global_position
	create_unit_sprite()
	queue_redraw()


func create_unit_sprite() -> void:
	if is_instance_valid(unit_sprite):
		unit_sprite.queue_free()
	unit_sprite = Sprite2D.new()
	unit_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var texture_name := "militia"
	match unit_kind:
		&"shield": texture_name = "militia"
		&"archer": texture_name = "archer"
		&"crossbow": texture_name = "crossbowman"
		&"pikeman": texture_name = "spearman"
		&"light_sword": texture_name = "swordsman"
		&"light_cavalry": texture_name = "light_cavalry"
		&"heavy_cavalry": texture_name = "heavy_cavalry"
		&"enemy", &"enemy_infantry":
			texture_name = "militia"
		&"enemy_heavy": texture_name = "swordsman"
		&"enemy_archer": texture_name = "archer"
		&"enemy_spear": texture_name = "spearman"
		&"enemy_cav": texture_name = "light_cavalry"
		&"enemy_champion", &"enemy_general":
			texture_name = "heavy_cavalry"
		&"enemy_catapult":
			# Осадная машина — отдельный спрайт из папки siege
			unit_sprite.texture = load("res://assets_improved/pixel_native/siege/catapult.png")
			unit_sprite.scale = Vector2(0.6, 0.6)
			add_child(unit_sprite)
			return
		&"enemy_trebuchet":
			unit_sprite.texture = load("res://assets_improved/pixel_native/siege/trebuchet.png")
			unit_sprite.scale = Vector2(0.55, 0.55)
			add_child(unit_sprite)
			return
	var team := "blue" if faction == &"defender" else "red"
	var texture_path := "res://assets_improved/pixel_native/units/%s_%s.png" % [texture_name, team]
	unit_sprite.texture = load(texture_path)
	unit_sprite.scale = Vector2(1.0, 1.0)
	unit_sprite.position = Vector2.ZERO
	add_child(unit_sprite)


func load_balance() -> Dictionary:
	var file := FileAccess.open("res://data/unit_balance.json", FileAccess.READ)
	if file == null:
		push_error("Missing unit balance file")
		return {"units": {}, "armor_classes": {}}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) == TYPE_DICTIONARY:
		return parsed
	push_error("Invalid unit balance JSON")
	return {"units": {}, "armor_classes": {}}


func _process(delta: float) -> void:
	cooldown = maxf(0.0, cooldown - delta)
	attack_anim = maxf(0.0, attack_anim - delta)
	hit_flash = maxf(0.0, hit_flash - delta)
	_update_wall_state()
	_tick_visuals(delta)
	if order_mode == &"stop":
		return
	if move_destination_active:
		var move_distance := global_position.distance_to(move_destination)
		if move_distance > 8.0:
			var move_direction := (move_destination - global_position).normalized()
			_try_step(move_direction * speed * delta)
			queue_redraw()
			return
		move_destination_active = false

	if selected and shields_raised:
		target = find_target()
		if target != null:
			var shield_distance := global_position.distance_to(target.global_position)
			if shield_distance <= effective_range() and cooldown <= 0.0:
				var outgoing_damage := damage
				target.take_damage(outgoing_damage, global_position, &"melee", pierce_ratio)
				cooldown = attack_cooldown * cooldown_mult
			queue_redraw()
		return

	if order_mode == &"hold":
		target = find_target()
		if target != null:
			var hold_distance := global_position.distance_to(target.global_position)
			if hold_distance <= effective_range() and cooldown <= 0.0:
				target.take_damage(damage, global_position, &"melee", pierce_ratio)
				cooldown = attack_cooldown * cooldown_mult
		queue_redraw()
		return

	# ---------- Полевые приказы ИИ-генералов ----------
	if order_mode == &"rally":
		_tick_rally(delta)
		return
	if order_mode == &"raid":
		_tick_raid(delta)
		return
	if order_mode == &"retreat":
		_tick_retreat(delta)
		return
	if order_mode == &"dig":
		_tick_dig(delta)
		return
	if order_mode == &"harass":
		_tick_harass(delta)
		return
	if order_mode == &"bombard":
		_tick_bombard(delta)
		return
	if order_mode == &"stand_range":
		_tick_stand_range(delta)
		return
	if order_mode == &"garrison":
		_tick_garrison(delta)
		return

	target = find_target()
	if target == null:
		return
	var distance := global_position.distance_to(target.global_position)
	# Рассеянный отряд (знамя пало) бьёт только то, что близко — не гонится через карту.
	if faction == &"enemy" and distance > ai_aggro_range:
		queue_redraw()
		return
	if distance <= effective_range():
		if cooldown <= 0.0:
			_attack_target(target)
		queue_redraw()
		return
	# Штурм стен: цель за сплошным кольцом — лестница у ближайшей башни.
	if _should_scale_wall(target):
		_tick_scale_wall(delta, target)
		queue_redraw()
		return
	_step_toward(target.global_position, delta)
	queue_redraw()


func find_target() -> BattleUnit:
	var nearest: BattleUnit
	var nearest_distance := INF
	for other in get_tree().get_nodes_in_group("battle_units"):
		if not is_instance_valid(other) or other == self:
			continue
		if other is BattleUnit and other.faction != faction:
			var distance := global_position.distance_to(other.global_position)
			if distance < nearest_distance:
				nearest = other
				nearest_distance = distance
	return nearest


func take_damage(amount: float, source: Vector2, damage_kind: StringName = &"melee", pierce: float = 0.0) -> void:
	var block := armor_melee if damage_kind == &"melee" else armor_ranged
	# Строй (черепаха/круг) даёт дополнительную защиту от стрел.
	if damage_kind == &"ranged" and form_ranged_block > 0.0:
		block = maxf(block, form_ranged_block)
	if shields_raised:
		block = maxf(block, 0.55 if damage_kind == &"melee" else 0.65)
	# Стоящий на стене недосягаем для ближнего боя с земли.
	if on_wall and damage_kind == &"melee" and not _point_on_wall(source):
		block = maxf(block, 0.45)
	# Броня из припасов добавляется к классу брони (потолок 85%).
	block = clampf(block + extra_block, 0.0, 0.85)
	var effective_block := block * (1.0 - pierce)
	hp -= amount * (1.0 - effective_block)
	hit_flash = 0.14
	if hp <= 0.0:
		died.emit(self)
		queue_free()
	queue_redraw()


## ---------- Обработчики полевых приказов ----------

func _step_toward(point: Vector2, delta: float) -> void:
	path_cooldown = maxf(0.0, path_cooldown - delta)
	# Прямая видимость — шагаем напрямик со скольжением.
	if _line_passable(global_position, point):
		_drop_path()
		_try_step((point - global_position).normalized() * speed * form_speed_mult * delta)
		return
	# Перекрыто. Маршрута нет — строим (с задержкой), пока не выйдет.
	if path_index >= path_waypoints.size():
		if path_cooldown <= 0.0:
			_request_path(point)
		_try_step((point - global_position).normalized() * speed * form_speed_mult * delta)
		return
	# Идём по маршруту: дошли до точки — переходим к следующей.
	var waypoint := path_waypoints[path_index]
	if global_position.distance_to(waypoint) < 10.0:
		path_index += 1
		waypoint = point if path_index >= path_waypoints.size() else path_waypoints[path_index]
	_try_step((waypoint - global_position).normalized() * speed * form_speed_mult * delta)
	# Цель сильно сместилась — пересчитываем маршрут.
	if global_position.distance_to(path_goal) > 56.0 and path_cooldown <= 0.0:
		_request_path(point)


func _attack_target(victim: BattleUnit) -> void:
	var outgoing := damage * morale_mult * damage_mult
	if unit_kind in [&"pikeman", &"enemy_spear"] \
			and victim.unit_kind in [&"light_cavalry", &"heavy_cavalry", &"enemy_cav"]:
		outgoing *= vs_cavalry_mult
	if not charge_used and unit_kind in [&"light_cavalry", &"heavy_cavalry", &"enemy_cav", &"enemy_champion"]:
		outgoing *= charge_bonus * form_charge_mult
		charge_used = true
	var damage_kind := &"ranged" if unit_kind in [&"archer", &"crossbow", &"enemy_archer"] else &"melee"
	victim.take_damage(outgoing, global_position, damage_kind, pierce_ratio)
	cooldown = attack_cooldown * cooldown_mult
	# Анимация выпада в сторону жертвы.
	attack_anim = 0.18
	attack_dir = (victim.global_position - global_position).normalized()


func _tick_rally(delta: float) -> void:
	# Держим точку сбора/строй; врага в радиусе атаки бьём с места.
	target = find_target()
	if target != null and global_position.distance_to(target.global_position) <= effective_range():
		if cooldown <= 0.0:
			_attack_target(target)
		queue_redraw()
		return
	var rally := ai_rally_point if ai_rally_point != Vector2.ZERO else global_position
	if global_position.distance_to(rally) > 8.0:
		_step_toward(rally, delta)
	queue_redraw()


func _tick_raid(delta: float) -> void:
	# Рейдеры игнорируют бой: их цель — обозы с едой.
	var wagon: Node = _nearest_wagon()
	if wagon == null:
		order_mode = &"search"
		return
	if global_position.distance_to(wagon.global_position) <= 30.0:
		if cooldown <= 0.0:
			wagon.take_damage(damage * morale_mult, global_position)
			cooldown = attack_cooldown * cooldown_mult
	else:
		_step_toward(wagon.global_position, delta)
	queue_redraw()


func _nearest_wagon() -> Node:
	if game_ref == null:
		return null
	var best: Node = null
	var best_distance := INF
	for wagon in game_ref.get_wagons():
		if is_instance_valid(wagon):
			var distance := global_position.distance_to(wagon.global_position)
			if distance < best_distance:
				best_distance = distance
				best = wagon
	return best


func _tick_retreat(delta: float) -> void:
	# Отходим, отбиваясь на ходу.
	target = find_target()
	if target != null and global_position.distance_to(target.global_position) <= effective_range() \
			and cooldown <= 0.0:
		_attack_target(target)
	var point := retreat_point if retreat_point != Vector2.ZERO else ai_rally_point
	if point != Vector2.ZERO:
		_step_toward(point, delta)
	queue_redraw()


func _tick_dig(delta: float) -> void:
	# Сапа: идём к стене, копаем туннель, обрушаем кладку.
	if dig_progress <= 0.0 and global_position.distance_to(dig_point) > 16.0:
		_step_toward(dig_point, delta)
		queue_redraw()
		return
	dig_progress += delta
	queue_redraw()
	if dig_progress >= dig_time_total:
		if game_ref != null and game_ref.has_method("apply_sap_damage"):
			game_ref.apply_sap_damage(damage * 6.0)
		order_mode = &"search"


func _tick_harass(delta: float) -> void:
	# Вылазка: подходим на выстрел, бьём, отходим, если прижали.
	harass_timer -= delta
	if harass_timer <= 0.0:
		order_mode = &"search"
		return
	target = find_target()
	if target == null:
		if global_position.distance_to(harass_anchor) > 10.0:
			_step_toward(harass_anchor, delta)
		queue_redraw()
		return
	var distance := global_position.distance_to(target.global_position)
	if distance < 70.0:
		var away := (global_position - target.global_position).normalized()
		_try_step(away * speed * form_speed_mult * delta)
	elif distance <= effective_range():
		if cooldown <= 0.0:
			_attack_target(target)
	else:
		_step_toward(target.global_position, delta)
	queue_redraw()


func _tick_bombard(delta: float) -> void:
	# Осадная машина: выходит на позицию и обстреливает замок.
	if game_ref == null:
		return
	var castle: Vector2 = game_ref.castle_center()
	if global_position.distance_to(castle) > attack_range:
		if ai_rally_point != Vector2.ZERO:
			_step_toward(ai_rally_point, delta)
		else:
			_step_toward(castle, delta)
	elif cooldown <= 0.0:
		game_ref.apply_catapult_hit(damage * morale_mult)
		cooldown = attack_cooldown * cooldown_mult
	queue_redraw()


func _draw() -> void:
	var health_ratio := clampf(hp / max_hp, 0.0, 1.0)
	if unit_kind in [&"enemy_catapult", &"enemy_trebuchet"]:
		# Тело машины рисует спрайт из siege/; здесь только полоса здоровья.
		draw_rect(Rect2(-11.0, -30.0, 22.0, 2.5), Color(0.12, 0.12, 0.12))
		draw_rect(Rect2(-11.0, -30.0, 22.0 * health_ratio, 2.5), Color(0.9, 0.5, 0.2))
		return
	var bar_width := 14.0
	var bar_color := Color(0.2, 0.85, 0.3)
	if faction == &"enemy":
		bar_color = Color(0.9, 0.3, 0.25)
	if is_general_banner:
		# Знамя генерала: древко, вымпел, золотая полоска здоровья
		draw_line(Vector2(0.0, 2.0), Vector2(0.0, -26.0), Color(0.35, 0.22, 0.12), 2.0)
		draw_polygon(PackedVector2Array([
			Vector2(0.0, -26.0), Vector2(16.0, -22.0), Vector2(0.0, -18.0)
		]), PackedColorArray([Color(0.75, 0.15, 0.12)]))
		draw_circle(Vector2(0.0, -26.0), 3.0, Color(0.95, 0.85, 0.3))
		draw_rect(Rect2(-9.0, -16.0, 18.0, 3.5), Color(0.12, 0.12, 0.12))
		draw_rect(Rect2(-9.0, -16.0, 18.0 * health_ratio, 3.5), Color(0.95, 0.8, 0.25))
	elif unit_kind == &"enemy_general":
		pass
	else:
		draw_rect(Rect2(-7.0, -12.0, bar_width, 2.5), Color(0.12, 0.12, 0.12))
		draw_rect(Rect2(-7.0, -12.0, bar_width * health_ratio, 2.5), bar_color)
	if selected:
		draw_circle(Vector2.ZERO, 10.0, Color(1.0, 0.82, 0.25, 0.15), false, 2.0)
	if shields_raised:
		draw_rect(Rect2(-10.0, -3.0, 20.0, 6.0), Color(0.75, 0.82, 0.9))
	if order_mode == &"dig":
		# Прогресс подкопа: нарастающие комья земли у стены
		var progress := clampf(dig_progress / maxf(0.1, dig_time_total), 0.0, 1.0)
		draw_rect(Rect2(-8.0, 6.0, 16.0 * progress, 3.0), Color(0.45, 0.3, 0.15))
		draw_circle(Vector2.ZERO, 14.0 * progress, Color(0.4, 0.28, 0.12, 0.25))


## ---------- Передвижение с препятствиями (вода/стены/закрытые ворота) ----------

## Виден ли прямой путь: замер тайлов по линии каждые 8 пикселей.
func _line_passable(from: Vector2, to: Vector2) -> bool:
	var distance := from.distance_to(to)
	if distance < 1.0:
		return true
	var steps := ceili(distance / 8.0)
	for i in steps + 1:
		if not _tile_passable(from.lerp(to, float(i) / float(steps))):
			return false
	return true


## Маршрут по сетке от текущей клетки к цели.
func _request_path(point: Vector2) -> void:
	path_cooldown = 0.4
	path_goal = point
	path_waypoints = PackedVector2Array()
	path_index = 0
	if game_ref == null or game_ref.get("world_map") == null:
		return
	var wm: WorldMap = game_ref.world_map
	var found := wm.find_path(wm.to_grid(global_position), wm.to_grid(point),
			bool(game_ref.get("gate_open")))
	if not found.is_empty():
		path_waypoints = found
		path_index = 0


func _drop_path() -> void:
	path_waypoints = PackedVector2Array()
	path_index = 0

func _tile_passable(point: Vector2) -> bool:
	if game_ref == null or game_ref.get("world_map") == null:
		return true
	var wm: WorldMap = game_ref.world_map
	var cell := wm.to_grid(point)
	var tile: int = wm.get_tile(cell.x, cell.y)
	if tile == WorldMap.Tile.WATER or tile == WorldMap.Tile.KEEP \
			or tile == WorldMap.Tile.BUILDING or tile == WorldMap.Tile.PALISADE:
		return false
	if tile == WorldMap.Tile.WALL:
		return on_wall
	if tile == WorldMap.Tile.GATE:
		return on_wall or bool(game_ref.get("gate_open"))
	# Мосты и поля проходимы (лес — обычная суша для юнитов).
	return true


## Шаг со скольжением вдоль препятствия: если прямо нельзя,
## пробуем по X и по Y отдельно.
func _try_step(step: Vector2) -> void:
	var next := global_position + step
	if _tile_passable(next):
		global_position = next
	elif _tile_passable(Vector2(next.x, global_position.y)):
		global_position = Vector2(next.x, global_position.y)
	elif _tile_passable(Vector2(global_position.x, next.y)):
		global_position = Vector2(global_position.x, next.y)


func effective_range() -> float:
	return attack_range * (1.3 if on_wall else 1.0)


func _point_on_wall(point: Vector2) -> bool:
	if game_ref == null or game_ref.get("world_map") == null:
		return false
	var wm: WorldMap = game_ref.world_map
	var cell := wm.to_grid(point)
	var tile: int = wm.get_tile(cell.x, cell.y)
	return tile == WorldMap.Tile.WALL or tile == WorldMap.Tile.GATE


func _update_wall_state() -> void:
	if game_ref == null or game_ref.get("world_map") == null:
		on_wall = false
		return
	var wm: WorldMap = game_ref.world_map
	var cell := wm.to_grid(global_position)
	var tile: int = wm.get_tile(cell.x, cell.y)
	on_wall = tile == WorldMap.Tile.WALL or tile == WorldMap.Tile.GATE


## ---------- Процедурная анимация ----------

func _tick_visuals(delta: float) -> void:
	if unit_sprite == null:
		return
	var walking := global_position.distance_to(anim_last_pos) > 0.4
	anim_last_pos = global_position
	if walking:
		walk_phase += delta * 11.0
	var bob := (sin(walk_phase) * 1.6) if walking else 0.0
	var lift_target := -9.0 if on_wall else 0.0
	visual_lift = lerpf(visual_lift, lift_target, minf(1.0, delta * 9.0))
	var lift := visual_lift
	var lunge := Vector2.ZERO
	if attack_anim > 0.0:
		lunge = attack_dir * 4.5 * (attack_anim / 0.18)
	unit_sprite.position = Vector2(0.0, bob + lift) + lunge
	if hit_flash > 0.0:
		unit_sprite.modulate = Color(1.8, 0.5, 0.5)
	else:
		unit_sprite.modulate = Color(1.0, 1.0, 1.0)


## ---------- Новые приказы игрока ----------

func _tick_stand_range(delta: float) -> void:
	# «Стать на расстоянии»: не подпускать врага, держать дистанцию.
	target = find_target()
	if target == null:
		return
	var dist := global_position.distance_to(target.global_position)
	var ideal := effective_range() * 0.8
	if dist < ideal:
		_try_step((global_position - target.global_position).normalized()
				* speed * form_speed_mult * delta)
	elif dist > effective_range():
		_try_step((target.global_position - global_position).normalized()
				* speed * form_speed_mult * delta)
	elif cooldown <= 0.0:
		_attack_target(target)
	queue_redraw()


func _tick_garrison(delta: float) -> void:
	# Гарнизон: подняться по ближайшей башне, затем идти по стене к своей точке.
	if game_ref == null or game_ref.get("world_map") == null:
		order_mode = &"hold"
		return
	if not on_wall:
		var climb := nearest_climb_point(global_position)
		if climb == Vector2.ZERO:
			order_mode = &"hold"
			return
		if global_position.distance_to(climb) > 24.0:
			_step_toward(climb, delta)
			return
		on_wall = true  # поднялись по башне
	_walk_wall_toward(delta, garrison_point)
	target = find_target()
	if target != null and global_position.distance_to(target.global_position) <= effective_range() \
			and cooldown <= 0.0:
		_attack_target(target)
	queue_redraw()


## ---------- Штурм стен: подъём/спуск/ходьба по периметру ----------

## Ближайшая точка подъёма на стены к точке (мировые координаты).
func nearest_climb_point(from_point: Vector2) -> Vector2:
	if game_ref == null or game_ref.get("world_map") == null:
		return Vector2.ZERO
	var best := Vector2.ZERO
	var best_distance := INF
	for point in (game_ref.world_map as WorldMap).climb_points_world():
		var distance := from_point.distance_to(point)
		if distance < best_distance:
			best_distance = distance
			best = point
	return best


## Прямой путь перекрыт, а обхода по сетке нет — цель за сплошным кольцом стен.
func _should_scale_wall(target: BattleUnit) -> bool:
	if game_ref == null or on_wall:
		return false
	# Штурмуют враги при закрытых воротах; защитники лезут по приказу гарнизона.
	if faction != &"enemy" or bool(game_ref.get("gate_open")):
		return false
	if target.on_wall:
		return true
	if _line_passable(global_position, target.global_position):
		return false
	var wm: WorldMap = game_ref.world_map
	return wm.find_path(wm.to_grid(global_position), wm.to_grid(target.global_position),
			bool(game_ref.get("gate_open"))).is_empty()


func _tick_scale_wall(delta: float, target: BattleUnit) -> void:
	if not on_wall:
		var climb := nearest_climb_point(global_position)
		if climb == Vector2.ZERO:
			_step_toward(target.global_position, delta)
			return
		if global_position.distance_to(climb) > 24.0:
			_step_toward(climb, delta)
			return
		on_wall = true  # взобрались по лестнице у башни
	# На стене: цель на стене — идём по периметру и бьём; иначе слезаем к цели.
	if target.on_wall:
		_walk_wall_toward(delta, target.global_position)
		if global_position.distance_to(target.global_position) <= effective_range() \
				and cooldown <= 0.0:
			_attack_target(target)
		return
	_descend_toward(delta, target.global_position)


## Ходьба по центр-линии периметра стен к точке.
func _walk_wall_toward(delta: float, goal: Vector2) -> void:
	var wm: WorldMap = game_ref.world_map
	var my_t := float(wm.wall_t(global_position))
	var goal_t := float(wm.wall_t(goal))
	var ring := float(wm.wall_perimeter_length())
	var diff := fposmod(goal_t - my_t + ring * 0.5, ring) - ring * 0.5
	if absf(diff) > 8.0:
		var step_amount := signf(diff) * minf(absf(diff), speed * form_speed_mult * delta)
		global_position = wm.wall_point(my_t + step_amount)


## Спуск со стены в сторону цели: идём по периметру к ближайшей к цели
## точке и слезаем с внешней/внутренней стороны.
func _descend_toward(delta: float, goal: Vector2) -> void:
	var wm: WorldMap = game_ref.world_map
	var climb := nearest_climb_point(goal)
	if climb == Vector2.ZERO:
		on_wall = false
		return
	var my_t := float(wm.wall_t(global_position))
	var climb_t := float(wm.wall_t(climb))
	var ring := float(wm.wall_perimeter_length())
	var diff := fposmod(climb_t - my_t + ring * 0.5, ring) - ring * 0.5
	if absf(diff) > 8.0:
		var step_amount := signf(diff) * minf(absf(diff), speed * form_speed_mult * delta)
		global_position = wm.wall_point(my_t + step_amount)
		return
	# Слезаем: шаг с кольца в сторону цели.
	on_wall = false
	_try_step((goal - global_position).normalized() * 26.0)
