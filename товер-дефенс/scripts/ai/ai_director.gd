class_name AIDirector
extends Node
## Верховное командование врага.
## БЮДЖЕТ: на волну выдаётся чётное число очков:
##   even((base + per_wave * волна) * сложность) + перенос + очки выживших.
## ЦЕНЫ: считаются формулой из характеристик юнита (ополченец = 1 очко):
##   цена = ceil(sqrt(DPS * EHP) * range_mult * bonus_mult / база_ополченца)
##   скорость передвижения в цене не участвует.
## ТАКТИКИ: 7 исторических; на партию не повторяются.

signal warning(text: String)

const GeneralScript = preload("res://scripts/ai/ai_general.gd")
const WagonScript = preload("res://scripts/ai/supply_wagon.gd")

const SIDE_NAMES := ["западе", "востоке", "севере", "юге"]
const TILE := 32
## Множитель дальнего боя в цене (стрелок живёт дольше, чем успевает нанести).
const RANGED_PRICE_MULT := 2.2

var game: Node2D
var config: Dictionary = {}
var generals: Array = []
var wagons: Array = []
var wave_active := false
var current_wave := 0
var wagon_timer := 0.0
var carryover_points := 0
var used_tactics: Array = []
var used_names: Array = []
var _unit_costs: Dictionary = {}


func setup(p_game: Node2D) -> void:
	game = p_game
	config = _load_config()
	_unit_costs = _compute_unit_costs()


func _load_config() -> Dictionary:
	var file := FileAccess.open("res://data/ai_generals.json", FileAccess.READ)
	if file == null:
		push_warning("ai_generals.json не найден — работают встроенные значения")
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _cfg(path: String, fallback: Variant) -> Variant:
	var parts := path.split("/")
	var node: Variant = config
	for part in parts:
		if typeof(node) != TYPE_DICTIONARY or not node.has(part):
			return fallback
		node = node[part]
	return node


func tactic_config(id: String) -> Dictionary:
	return _cfg("tactics/%s" % id, {"название": id, "gather_timeout": 45.0,
			"gather_threshold": 0.85, "retreat_at": 0.32, "raid_chance": 0.4,
			"aggro_range": 110.0, "assault_when_engaged": true})


func formation_config(formation: String) -> Dictionary:
	return _cfg("formations/%s" % formation, {"speed_mult": 1.0,
			"ranged_block": 0.0, "charge_mult": 1.0})


## ---------- Цены из характеристик (ополченец = 1) ----------

func unit_costs() -> Dictionary:
	return _unit_costs


func _compute_unit_costs() -> Dictionary:
	var file := FileAccess.open("res://data/unit_balance.json", FileAccess.READ)
	if file == null:
		return {"infantry": 2, "archer": 2, "spear": 2, "cav": 3, "champion": 6, "catapult": 8}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"infantry": 2, "archer": 2, "spear": 2, "cav": 3, "champion": 6, "catapult": 8}
	var units: Dictionary = parsed.get("units", {})
	var armor: Dictionary = parsed.get("armor_classes", {})
	var base := _combat_power(units.get("militia", {}), armor)
	var costs := {}
	for slot in ["infantry", "archer", "spear", "cav", "champion", "catapult", "trebuchet"]:
		var kind := _slot_kind(slot)
		var stats: Dictionary = units.get(kind, {})
		if stats.is_empty():
			costs[slot] = 2
			continue
		var ratio := _combat_power(stats, armor) / maxf(1.0, base)
		costs[slot] = maxi(1, ceili(ratio))
	return costs


func _slot_kind(slot: String) -> StringName:
	match slot:
		"archer": return &"enemy_archer"
		"spear": return &"enemy_spear"
		"cav": return &"enemy_cav"
		"champion": return &"enemy_champion"
		"catapult": return &"enemy_catapult"
		"trebuchet": return &"enemy_trebuchet"
	return &"enemy_infantry"


func _combat_power(stats: Dictionary, armor: Dictionary) -> float:
	if stats.is_empty():
		return 1.0
	var damage := float(stats.get("damage", 7.0))
	var interval := maxf(0.1, float(stats.get("attack_interval", 1.2)))
	var hp := float(stats.get("hp", 60.0))
	var armor_class := StringName(str(stats.get("armor_class", "none")))
	var block_melee := float(armor.get(str(armor_class), {}).get("block_melee", 0.0))
	var dps := damage / interval
	var ehp := hp / maxf(0.1, 1.0 - block_melee)
	var power := sqrt(dps * ehp)
	var range_cells := float(stats.get("range", 1.2))
	if range_cells > 5.0:
		power *= RANGED_PRICE_MULT
	var bonus := 1.0
	bonus *= 1.0 + 0.25 * (float(stats.get("charge_bonus", 1.0)) - 1.0)
	bonus *= 1.0 + 0.30 * (float(stats.get("vs_cavalry_mult", 1.0)) - 1.0)
	return power * bonus


func points_for_count(count: int) -> int:
	# Оценочная стоимость выжившего войска (средняя цена пехоты).
	var avg := float(_unit_costs.get("infantry", 2))
	return int(round(float(count) * avg * float(_cfg("carryover/survivor_points_ratio", 0.3))))


## ---------- Бюджет волны (чётный, накопительный) ----------

func wave_budget(wave: int) -> int:
	var base := float(_cfg("budget/base", 14))
	var per_wave := float(_cfg("budget/per_wave", 7))
	var idx := clampi(game.difficulty_level, 0, 3)
	var mult: float = float(_cfg("difficulty_mult", [0.75, 1.0, 1.35, 1.75])[idx])
	var budget := int(round((base + per_wave * float(wave - 1)) * mult)) + carryover_points
	if budget % 2 != 0:
		budget += 1
	return maxi(4, budget)


## ---------- Запуск волны ----------

func launch_wave(wave: int) -> void:
	current_wave = wave
	wave_active = true
	var idx := clampi(game.difficulty_level, 0, 3)
	var per_wave_generals: Array = _cfg("generals_per_wave", [1, 1, 1, 2, 2, 2, 2, 2, 3, 3])
	var general_count := 1
	if wave - 1 < per_wave_generals.size():
		general_count = clampi(int(per_wave_generals[wave - 1]), 1, 3)
	else:
		general_count = 3
	var veteran_mult := _veteran_mult(wave)
	var sides := _pick_sides(general_count)

	var total_budget := wave_budget(wave)
	# Бюджет делится поровну и чётно между генералами.
	var share := total_budget / general_count
	share -= share % 2

	generals.clear()
	var spawn_index := 0
	for i in general_count:
		var general: AIGeneral = GeneralScript.new()
		var side: int = sides[i]
		var tactic_id := _pick_tactic()
		var general_name := _next_general_name()
		general.setup(game, self, general_name, tactic_id, side,
				_rally_point(side), _advance_point(side), _edge_point(side))
		game.add_child(general)
		general.announced.connect(func(text: String): warning.emit(text))
		generals.append(general)

		var banner: BattleUnit = game.spawn_unit(&"enemy_general", &"enemy",
				general.rally_point + Vector2(0.0, -30.0))
		if banner != null:
			banner.max_hp *= (1.0 + float(_cfg("general_hp_bonus", 0.6))) * veteran_mult
			banner.hp = banner.max_hp
			general.attach_banner(banner)

		var budget_for_general := share
		if i == general_count - 1:
			budget_for_general = maxi(share, total_budget - share * (general_count - 1))
			budget_for_general -= budget_for_general % 2
		var plan := general.build_army(budget_for_general)

		warning.emit("👁 Разведка: %s «%s» собирает войско на %s (бюджет %d)" % [
			general_name, tactic_config(tactic_id).get("название", tactic_id),
			SIDE_NAMES[side], budget_for_general])

		for detachment in plan:
			var offsets := general.formation_offsets(detachment["formation"], int(detachment["count"]))
			for u in int(detachment["count"]):
				var spawn_position: Vector2 = general.rally_point \
						+ general._world_offset(offsets[u]) \
						+ Vector2(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0))
				var unit: BattleUnit = game.spawn_unit(detachment["kind"], &"enemy", spawn_position)
				if unit != null:
					unit.max_hp *= veteran_mult
					unit.hp = unit.max_hp
					general.recruit(unit)
				spawn_index += 1

	for general in generals:
		general.initial_strength = maxi(1, general.army_strength())

	wagon_timer = float(_cfg("supply/first_wagon_delay", 14.0))


func _pick_tactic() -> String:
	var idx := clampi(game.difficulty_level, 0, 3)
	var pool: Array = _cfg("tactic_weights_by_difficulty", {}).get(str(idx + 1), ["escalade"])
	# Тактики не повторяются в партии.
	var fresh: Array = []
	for id in pool:
		if not id in used_tactics:
			fresh.append(id)
	if fresh.is_empty():
		# Все использованы — начинаем новый круг, но не подряд.
		for id in pool:
			if used_tactics.is_empty() or id != used_tactics[used_tactics.size() - 1]:
				fresh.append(id)
		if fresh.is_empty():
			fresh = pool.duplicate()
	var tactic_id: String = fresh[randi_range(0, fresh.size() - 1)]
	used_tactics.append(tactic_id)
	return tactic_id


func _next_general_name() -> String:
	var names: Array = _cfg("general_names", ["Генерал"])
	var fresh: Array = []
	for candidate in names:
		if not candidate in used_names:
			fresh.append(candidate)
	if fresh.is_empty():
		used_names.clear()
		fresh = names.duplicate()
	var chosen: String = fresh[randi_range(0, fresh.size() - 1)]
	used_names.append(chosen)
	return chosen


func _veteran_mult(wave: int) -> float:
	var start_wave := int(_cfg("veteran/start_wave", 5))
	var per_wave := float(_cfg("veteran/hp_per_wave", 0.06))
	var cap := float(_cfg("veteran/max_mult", 1.5))
	if wave < start_wave:
		return 1.0
	return minf(1.0 + per_wave * float(wave - start_wave + 1), cap)


func _pick_sides(count: int) -> Array:
	if count == 1:
		return [randi_range(0, 3)]
	if count == 2:
		return [[0, 1], [2, 3]][randi_range(0, 1)]
	return [[0, 1, 2], [0, 2, 3], [1, 2, 3]][randi_range(0, 2)]


## ---------- Геометрия ----------

func map_size() -> Vector2:
	return Vector2(game.world_map.columns * TILE, game.world_map.rows * TILE)


func castle_world() -> Vector2:
	return game.world_map.to_world(game.world_map.castle_position)


func _edge_point(side: int) -> Vector2:
	var size := map_size()
	match side:
		0: return Vector2(30.0, randf_range(80.0, size.y - 80.0))
		1: return Vector2(size.x - 30.0, randf_range(80.0, size.y - 80.0))
		2: return Vector2(randf_range(80.0, size.x - 80.0), 30.0)
		_: return Vector2(randf_range(80.0, size.x - 80.0), size.y - 30.0)


func _rally_point(side: int) -> Vector2:
	var point := _edge_point(side)
	var direction := (castle_world() - point).normalized()
	# Большой замок: сбор в 90px ЗА кольцом стен, а не от центра.
	var offset := _castle_wall_distance(direction) + 90.0
	return castle_world() - direction * offset


## Расстояние от центра замка до кольца стен вдоль направления (пиксели).
func _castle_wall_distance(direction: Vector2) -> float:
	var hw := float(WorldMap.CASTLE_HALF_W) * WorldMap.TILE_SIZE
	var hh := float(WorldMap.CASTLE_HALF_H) * WorldMap.TILE_SIZE
	var tx := hw / absf(direction.x) if absf(direction.x) > 0.001 else INF
	var ty := hh / absf(direction.y) if absf(direction.y) > 0.001 else INF
	return minf(tx, ty)


func _advance_point(side: int) -> Vector2:
	var castle := castle_world()
	var point := _edge_point(side)
	var direction := (castle - point).normalized()
	var wall := _castle_wall_distance(direction)
	var candidate := castle - direction * (wall + 280.0)
	if candidate.distance_to(castle) < wall + 200.0:
		candidate = castle - direction * (wall + 200.0)
	return candidate


func sap_point(side: int) -> Vector2:
	# Точка подкопа: чуть за стеной замка со стороны генерала.
	var castle := castle_world()
	var direction := Vector2.ZERO
	match side:
		0: direction = Vector2(-1, 0)
		1: direction = Vector2(1, 0)
		2: direction = Vector2(0, -1)
		_: direction = Vector2(0, 1)
	return castle + direction * (_castle_wall_distance(direction) + 26.0)


## ---------- Обозы с едой ----------

func _process(delta: float) -> void:
	if not wave_active or game.current_phase != &"siege":
		return
	wagon_timer -= delta
	if wagon_timer <= 0.0:
		_spawn_wagon()
		var base := float(_cfg("supply/wagon_interval", 26.0))
		var jitter := float(_cfg("supply/wagon_interval_jitter", 6.0))
		wagon_timer = base + randf_range(-jitter, jitter)


func _spawn_wagon() -> void:
	var wagon: SupplyWagon = WagonScript.new()
	game.add_child(wagon)
	wagon.global_position = _edge_point(randi_range(0, 3))
	wagon.configure(game, castle_world() + Vector2(randf_range(-40.0, 40.0), randf_range(-40.0, 40.0)),
			float(_cfg("supply/wagon_food", 35.0)), float(_cfg("supply/wagon_hp", 140.0)),
			float(_cfg("supply/wagon_speed", 60.0)))
	wagon.arrived.connect(_on_wagon_arrived)
	wagon.destroyed.connect(_on_wagon_destroyed)
	wagons.append(wagon)
	warning.emit("🛒 Обоз с продовольствием идёт к замку!")


func _on_wagon_arrived(wagon: SupplyWagon) -> void:
	wagons.erase(wagon)
	if game != null:
		game.on_wagon_arrived(wagon.cargo_food)


func _on_wagon_destroyed(_wagon: SupplyWagon) -> void:
	wagons.erase(_wagon)
	warning.emit("🔥 Обоз перехвачен! Продовольствие потеряно.")


func get_wagons() -> Array:
	return wagons


## ---------- События генералов ----------

func on_general_broke(general: AIGeneral) -> void:
	warning.emit("☠ Знамя %s пало — войско бьёт врассыпную!" % general.display_name)
	if game != null:
		game.on_general_slain()
	# Выжившие «несут опыт»: часть их стоимости уйдёт в бюджет следующей волны.
	var survivors := general.army_strength()
	if survivors > 0:
		var points := points_for_count(survivors)
		carryover_points += points
		warning.emit("🎲 Выжившие усилят следующую волну (+%d очков)" % points)


## ---------- Конец волны / загрузка ----------

func wave_cleared() -> void:
	wave_active = false
	for wagon in wagons:
		if is_instance_valid(wagon):
			wagon.queue_free()
	wagons.clear()
	for general in generals:
		if is_instance_valid(general):
			general.queue_free()
	generals.clear()


func adopt_existing_enemies() -> void:
	var survivors: Array[BattleUnit] = []
	for node in game.get_tree().get_nodes_in_group("battle_units"):
		if node is BattleUnit and node.faction == &"enemy" and is_instance_valid(node):
			survivors.append(node)
	if survivors.is_empty():
		return
	var centroid := Vector2.ZERO
	for unit in survivors:
		centroid += unit.global_position
	centroid /= float(survivors.size())
	var best_side := 0
	var best_distance := INF
	for side in 4:
		var distance := _edge_point(side).distance_to(centroid)
		if distance < best_distance:
			best_distance = distance
			best_side = side
	var general: AIGeneral = GeneralScript.new()
	general.setup(game, self, "Заместитель командующего", "escalade", best_side,
			_rally_point(best_side), _advance_point(best_side), _edge_point(best_side))
	game.add_child(general)
	general.announced.connect(func(text: String): warning.emit(text))
	generals.append(general)
	var banner: BattleUnit = game.spawn_unit(&"enemy_general", &"enemy",
			general.rally_point + Vector2(0.0, -30.0))
	if banner != null:
		banner.max_hp *= (1.0 + float(_cfg("general_hp_bonus", 0.6)))
		banner.hp = banner.max_hp
		general.attach_banner(banner)
	for unit in survivors:
		if unit.unit_kind != &"enemy_general":
			general.recruit(unit)
	general.initial_strength = maxi(1, general.army_strength())
	wave_active = true
	warning.emit("👁 Враг перегруппировывается под новым командующим!")
