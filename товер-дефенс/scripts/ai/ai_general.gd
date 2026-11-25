class_name AIGeneral
extends Node2D
## Вражеский командующий. У каждого генерала СВОЯ историческая тактика:
## эскалада, обстрел стен, осадные машины, блокада, подкоп (сапа),
## ложное отступление, вылазки. Имена/тактики не повторяются (ведёт директор).
## ЭКОНОМИКА: чётный бюджет очков -> покупка отрядов (чётные числа),
## каждый отряд строится геометрической фигурой (acies/cuneus/testudo/orbis/cornu).
## Знамя генерала — юнит enemy_general; убей его — войско бьёт врассыпную.

signal announced(text: String)

enum State { GATHERING, ADVANCE, ASSAULT, RETREAT, BROKEN }

const FORMATION_SPACING := 24.0
const TIGHT_SPACING := 13.0
const GATHER_RADIUS := 46.0
const ADVANCE_ARRIVE := 100.0
const WEDGE_COUNTS := [6, 10, 28, 36]  # чётные треугольные числа

var game: Node2D
var director: Node
var display_name := "Генерал"
var tactic_id := "escalade"
var tactic: Dictionary = {}
var side := 0
var army: Array[BattleUnit] = []
var raiders: Array[BattleUnit] = []
var banner: BattleUnit = null

var state: State = State.GATHERING
var rally_point := Vector2.ZERO
var advance_point := Vector2.ZERO
var retreat_point := Vector2.ZERO
var gather_deadline := 0.0
var initial_strength := 1
var initial_value := 0
var plan: Array[Dictionary] = []
var used_formation := "acies"
var hold_deadline := 0.0
var feigned := false
var probe_timer := 0.0
var probe_count := 0
var raid_enabled := false
var raid_dispatched := false


func setup(p_game: Node2D, p_director: Node, p_name: String, p_tactic_id: String,
		p_side: int, p_rally: Vector2, p_advance: Vector2, p_retreat: Vector2) -> void:
	game = p_game
	director = p_director
	display_name = p_name
	tactic_id = p_tactic_id
	tactic = p_director.tactic_config(p_tactic_id)
	side = p_side
	rally_point = p_rally
	advance_point = p_advance
	retreat_point = p_retreat
	gather_deadline = Time.get_ticks_msec() * 0.001 + float(tactic.get("gather_timeout", 45.0))
	hold_deadline = gather_deadline + float(tactic.get("hold_timeout", 95.0))
	probe_timer = float(tactic.get("probe_interval", 22.0))
	# Вероятность, что генерал вообще займётся перерезанием подвоза.
	raid_enabled = randf() < float(tactic.get("raid_chance", 0.3))


## ---------- Покупка войска на очки (все отряды — чётные) ----------

func build_army(budget: int) -> Array[Dictionary]:
	var costs: Dictionary = director.unit_costs()
	var weights: Dictionary = tactic.get("weights", {})
	if weights.is_empty():
		weights = {"infantry": 5, "archer": 3, "spear": 2, "cav": 2, "champion": 1}
	weights = weights.duplicate(true)
	_apply_counter_weights(weights)

	plan.clear()
	var remaining := maxi(budget, 0)
	var guard := 0
	while remaining >= 2 and guard < 40:
		guard += 1
		var slot := _weighted_slot(weights, remaining, costs)
		if slot == "":
			break
		var cost := int(costs.get(slot, 2))
		var affordable := remaining / cost
		var qty := affordable - (affordable % 2)  # чётное число тел
		if qty < 2:
			weights[slot] = 0
			continue
		remaining -= qty * cost
		plan.append({
			"kind": _kind_for(slot), "slot": slot, "count": qty,
			"formation": _choose_formation(slot, qty)
		})
	if not _has_slot("infantry") and remaining >= 2:
		var cost := int(costs.get("infantry", 2))
		var qty := (remaining / cost) - (remaining / cost) % 2
		if qty >= 2:
			remaining -= qty * cost
			plan.append({"kind": &"enemy_infantry", "slot": "infantry",
					"count": qty, "formation": "acies"})
	director.carryover_points = remaining
	announce_army(remaining)
	return plan


func announce_army(leftover: int) -> void:
	var parts: Array = []
	for detachment in plan:
		parts.append("%s×%d (%s)" % [
			String(detachment["kind"]).trim_prefix("enemy_"),
			detachment["count"], detachment["formation"]])
	var suffix := " | резерв очков: %d" % leftover if leftover > 0 else ""
	announced.emit("⚔ %s — тактика «%s»: %s%s" % [display_name,
			tactic.get("название", tactic_id), ", ".join(parts), suffix])


func _has_slot(slot: String) -> bool:
	for detachment in plan:
		if detachment["slot"] == slot:
			return true
	return false


func _apply_counter_weights(weights: Dictionary) -> void:
	var cav := 0
	var ranged := 0
	for unit in game.get_tree().get_nodes_in_group("battle_units"):
		if unit is BattleUnit and unit.faction == &"defender":
			if unit.unit_kind in [&"light_cavalry", &"heavy_cavalry"]:
				cav += 1
			elif unit.attack_range >= 120.0:
				ranged += 1
	if cav >= 4:
		weights["spear"] = int(weights.get("spear", 0)) + 3
	if ranged >= 8:
		weights["archer"] = int(weights.get("archer", 0)) + 2


func _weighted_slot(weights: Dictionary, remaining: int, costs: Dictionary) -> String:
	var total := 0
	var slots: Array = []
	for slot in weights:
		var weight := int(weights[slot])
		if weight > 0 and int(costs.get(slot, 999)) <= remaining:
			total += weight
			slots.append(slot)
	if slots.is_empty() or total <= 0:
		return ""
	var roll := randi_range(1, total)
	for slot in slots:
		roll -= int(weights[slot])
		if roll <= 0:
			return slot
	return slots[0]


func _kind_for(slot: String) -> StringName:
	match slot:
		"archer": return &"enemy_archer"
		"spear": return &"enemy_spear"
		"cav": return &"enemy_cav"
		"champion": return &"enemy_champion"
		"catapult": return &"enemy_catapult"
		"trebuchet": return &"enemy_trebuchet"
	return &"enemy_infantry"


## ---------- Строи (римские тактики) ----------

func _choose_formation(slot: String, count: int) -> String:
	var preferred: String = tactic.get("prefers_formation", "acies")
	match slot:
		"infantry":
			if preferred == "testudo" and count >= 4 and _defense_ranged_count() >= 6:
				return "testudo"
			if preferred == "cuneus" and count in WEDGE_COUNTS:
				return "cuneus"
			if preferred == "orbis" and count >= 8:
				return "orbis"
			return "acies"
		"spear", "archer":
			return "acies"
		"cav":
			return "cornu" if count >= 4 else "column"
		"champion", "catapult", "trebuchet":
			return "column"
	return "acies"


func _defense_ranged_count() -> int:
	var count := 0
	for unit in game.get_tree().get_nodes_in_group("battle_units"):
		if unit is BattleUnit and unit.faction == &"defender" and unit.attack_range >= 120.0:
			count += 1
	return count


func formation_offsets(formation: String, count: int) -> Array[Vector2]:
	var offsets: Array[Vector2] = []
	match formation:
		"cuneus":
			offsets = _wedge_offsets(count)
		"testudo":
			offsets = _rect_offsets(count, TIGHT_SPACING)
		"orbis":
			offsets = _circle_offsets(count)
		"cornu":
			offsets = _wings_offsets(count)
		"column":
			offsets = _column_offsets(count)
		_:
			offsets = _rect_offsets(count, FORMATION_SPACING)
	return offsets


func _rect_offsets(count: int, spacing: float) -> Array[Vector2]:
	var offsets: Array[Vector2] = []
	var columns := 2
	for candidate in range(int(floor(sqrt(float(count)))), 1, -1):
		if count % candidate == 0:
			columns = candidate
			break
	if count % columns != 0:
		columns = 2  # чётное число всегда даёт точный прямоугольник 2×k
	for i in count:
		var x := float(i / columns) * spacing
		var y := (float(i % columns) - float(columns - 1) * 0.5) * spacing
		offsets.append(Vector2(x, y))
	return offsets


func _wedge_offsets(count: int) -> Array[Vector2]:
	var offsets: Array[Vector2] = []
	var row := 0
	var placed := 0
	while placed < count:
		var in_row := mini(row + 1, count - placed)
		for i in in_row:
			var y := (float(i) - float(in_row - 1) * 0.5) * FORMATION_SPACING
			offsets.append(Vector2(float(row) * FORMATION_SPACING, y))
		placed += in_row
		row += 1
	return offsets


func _circle_offsets(count: int) -> Array[Vector2]:
	var offsets: Array[Vector2] = []
	var radius := maxf(34.0, float(count) * 18.0 / TAU)
	for i in count:
		var angle := TAU * float(i) / float(count)
		offsets.append(Vector2(cos(angle), sin(angle)) * radius)
	return offsets


func _wings_offsets(count: int) -> Array[Vector2]:
	var offsets: Array[Vector2] = []
	var half := maxi(1, count / 2)
	for i in count:
		var wing := i / half
		var index_in_wing := i % half
		var wing_columns := ceili(sqrt(float(half)))
		var x := float(index_in_wing / wing_columns) * FORMATION_SPACING
		var y := (float(index_in_wing % wing_columns) - float(wing_columns - 1) * 0.5) \
				* FORMATION_SPACING + (float(wing) * 2.0 - 1.0) * 60.0
		offsets.append(Vector2(x, y))
	return offsets


func _column_offsets(count: int) -> Array[Vector2]:
	var offsets: Array[Vector2] = []
	for i in count:
		var y := (float(i % 2) - 0.5) * 14.0
		var x := float(i / 2) * 26.0
		offsets.append(Vector2(x, y))
	return offsets


func _world_offset(local: Vector2) -> Vector2:
	return local.rotated(_facing_angle())


func _facing_angle() -> float:
	return (director.castle_world() - rally_point).angle()


## ---------- Назначение юнитов ----------

func attach_banner(banner_unit: BattleUnit) -> void:
	banner = banner_unit
	banner.is_general_banner = true
	banner.army_general = self
	banner.game_ref = game
	banner.ai_aggro_range = 140.0
	banner.died.connect(_on_banner_died)
	_recruit(banner)


func recruit(unit: BattleUnit) -> void:
	_recruit(unit)


func _recruit(unit: BattleUnit) -> void:
	if unit in army:
		return
	army.append(unit)
	unit.army_general = self
	unit.game_ref = game
	unit.ai_aggro_range = float(tactic.get("aggro_range", 110.0))
	if state in [State.ASSAULT, State.BROKEN]:
		unit.order_mode = &"search"
	else:
		_assign_rally_slot(unit)


func _assign_rally_slot(unit: BattleUnit) -> void:
	var index := maxi(0, army.find(unit))
	var columns := ceili(sqrt(float(maxi(1, army.size()))))
	var local := Vector2(
		float(index / columns) * 26.0,
		(float(index % columns) - float(columns - 1) * 0.5) * 26.0)
	unit.ai_rally_point = rally_point + _world_offset(local)


## ---------- Стадии боя ----------

func _process(_delta: float) -> void:
	if state == State.BROKEN:
		return
	army = army.filter(func(unit): return is_instance_valid(unit))
	raiders = raiders.filter(func(unit): return is_instance_valid(unit))
	match state:
		State.GATHERING:
			_tick_gathering()
		State.ADVANCE:
			_tick_advance()
		State.ASSAULT:
			_tick_assault()
		State.RETREAT:
			_tick_retreat()
	if is_instance_valid(banner) and not is_instance_valid(banner.target):
		banner.ai_rally_point = _army_centroid()


func army_strength() -> int:
	var alive := 0
	for unit in army:
		if is_instance_valid(unit):
			alive += 1
	for unit in raiders:
		if is_instance_valid(unit):
			alive += 1
	return alive


func _army_centroid() -> Vector2:
	if army.is_empty():
		return rally_point
	var sum := Vector2.ZERO
	for unit in army:
		sum += unit.global_position
	return sum / float(army.size())


func _tick_gathering() -> void:
	var now := Time.get_ticks_msec() * 0.001
	var gathered := 0
	for unit in army:
		if unit.global_position.distance_to(unit.ai_rally_point) <= GATHER_RADIUS:
			gathered += 1
	var fraction := float(gathered) / float(maxi(1, army.size()))
	if fraction >= float(tactic.get("gather_threshold", 0.85)) or now >= gather_deadline:
		_begin_advance()


func _begin_advance() -> void:
	state = State.ADVANCE
	var index := 0
	for detachment in plan:
		var formation: String = detachment["formation"]
		used_formation = formation
		var offsets := formation_offsets(formation, int(detachment["count"]))
		for i in int(detachment["count"]):
			if index >= army.size():
				break
			var unit := army[index]
			unit.order_mode = &"rally"
			unit.ai_rally_point = advance_point + _world_offset(offsets[i])
			_apply_formation_mods(unit, formation, &"advance")
			if detachment["slot"] in ["catapult", "trebuchet"]:
				# Машины встают на огневую позицию ближе к замку и бомбардируют.
				unit.order_mode = &"bombard"
				unit.ai_rally_point += (director.castle_world() - advance_point).normalized() * 70.0
			index += 1
	# Принятая «обломочная» армия (после загрузки сейва) без плана строёв.
	if plan.is_empty():
		for unit in army:
			unit.order_mode = &"rally"
			unit.ai_rally_point = advance_point
	if tactic.has("sap_squad"):
		_send_sappers()
	if raid_enabled and not raid_dispatched:
		_try_dispatch_raid()
	announced.emit("⚔ %s: «%s — строй %s, выдвигаемся!» (%s)" % [
		display_name, tactic.get("название", tactic_id),
		_formation_russian(used_formation), _side_name()])


func _send_sappers() -> void:
	var squad_size := int(tactic.get("sap_squad", 4))
	var sent := 0
	for i in range(army.size() - 1, -1, -1):
		if sent >= squad_size:
			break
		var unit := army[i]
		if unit.unit_kind == &"enemy_infantry":
			army.remove_at(i)
			unit.order_mode = &"dig"
			unit.dig_point = director.sap_point(side)
			unit.dig_time_total = float(tactic.get("dig_time", 14.0))
			sent += 1


func _tick_advance() -> void:
	# Блокада: стоим на подступах, пока гарнизон не ослабнет голодом.
	if bool(tactic.get("hold_until_starvation", false)):
		var now := Time.get_ticks_msec() * 0.001
		if game.starving or now >= hold_deadline:
			_begin_assault()
			return
		return
	var engaged := false
	for unit in army:
		var target := unit.find_target()
		if target != null and unit.global_position.distance_to(target.global_position) <= unit.attack_range:
			engaged = true
			break
	var arrived := _army_centroid().distance_to(advance_point) <= ADVANCE_ARRIVE
	if arrived or (engaged and bool(tactic.get("assault_when_engaged", true))):
		_begin_assault()


func _begin_assault() -> void:
	state = State.ASSAULT
	for unit in army:
		unit.order_mode = &"search"
		if used_formation == "cuneus" and unit.unit_kind in [&"enemy_infantry", &"enemy_champion"]:
			_apply_formation_mods(unit, "cuneus", &"assault")
		elif used_formation == "cornu" and unit.unit_kind == &"enemy_cav":
			_apply_formation_mods(unit, "cornu", &"assault")
		else:
			_apply_formation_mods(unit, "acies", &"assault")
	if tactic_id == "probes":
		for unit in army:
			unit.order_mode = &"rally"
			unit.ai_rally_point = advance_point
	for unit in raiders:
		_apply_formation_mods(unit, "column", &"advance")
	_check_raid_fold_in()
	announced.emit("⚔ %s: «ШТУРМ! На приступ!» (%s)" % [display_name, _side_name()])


func _apply_formation_mods(unit: BattleUnit, formation: String, phase: StringName) -> void:
	var mods: Dictionary = director.formation_config(formation)
	if phase == &"assault" and formation == "testudo":
		mods = director.formation_config("acies")  # у стен черепаха распадается
	if phase == &"retreat":
		mods = director.formation_config("acies")
	unit.form_speed_mult = float(mods.get("speed_mult", 1.0))
	unit.form_ranged_block = float(mods.get("ranged_block", 0.0))
	unit.form_charge_mult = float(mods.get("charge_mult", 1.0))


func _formation_russian(formation: String) -> String:
	match formation:
		"cuneus": return "клин (cuneus)"
		"testudo": return "черепаха (testudo)"
		"orbis": return "круг (orbis)"
		"cornu": return "крылья (cornu)"
		"column": return "колонна"
	return "линия (acies)"


func _tick_assault() -> void:
	_check_raid_fold_in()
	var strength := float(army_strength()) / float(maxi(1, initial_strength))
	var retreat_at := float(tactic.get("retreat_at", 0.32))

	if tactic.has("feign_at") and not feigned and strength <= float(tactic["feign_at"]):
		feigned = true
		_begin_retreat()
		return

	if tactic_id == "probes":
		probe_timer -= get_process_delta_time()
		if probe_timer <= 0.0:
			probe_timer = float(tactic.get("probe_interval", 22.0))
			probe_count += 1
			var size := int(tactic.get("probe_size", 4))
			if _send_probe(size):
				announced.emit("🗡 %s: вылазка №%d — тревожим гарнизон!" % [display_name, probe_count])
			if probe_count >= int(tactic.get("probe_assault_after", 3)):
				for unit in army:
					unit.order_mode = &"search"
				announced.emit("⚔ %s: «Довольно щипать — общий штурм!»" % display_name)
				tactic_id = "escalade"
				return

	if strength <= retreat_at:
		_begin_retreat()


func _send_probe(size: int) -> bool:
	var sent := 0
	for i in range(army.size() - 1, -1, -1):
		if sent >= size:
			break
		var unit := army[i]
		army.remove_at(i)
		unit.order_mode = &"harass"
		unit.harass_anchor = advance_point
		unit.harass_timer = 16.0
		unit.ai_rally_point = advance_point
		sent += 1
	return sent > 0


func _tick_retreat() -> void:
	# Ложное отступление: гарнизон погнался далеко от стен — второй удар.
	if feigned:
		var pursuers := Vector2.ZERO
		var count := 0
		for unit in game.get_tree().get_nodes_in_group("battle_units"):
			if unit is BattleUnit and unit.faction == &"defender" and is_instance_valid(unit):
				pursuers += unit.global_position
				count += 1
		if count > 0:
			pursuers /= float(count)
			if pursuers.distance_to(director.castle_world()) > float(tactic.get("bait_distance", 420.0)):
				announced.emit("⚔ %s: «Теперь они далеко от стен — БЕЙТЕ!»" % display_name)
				_begin_assault()
				return


func _begin_retreat() -> void:
	state = State.RETREAT
	for unit in army:
		unit.order_mode = &"retreat"
		unit.retreat_point = retreat_point
		_apply_formation_mods(unit, "acies", &"retreat")
	for unit in raiders:
		unit.order_mode = &"retreat"
		unit.retreat_point = retreat_point
	announced.emit("🏳 %s: «Отходим!»" % display_name)


func _check_raid_fold_in() -> void:
	# Появилась новая цель (обоз) — снова высылаем рейдеров.
	if raid_enabled and not raid_dispatched and _raid_targets_exist():
		_try_dispatch_raid()
	if raiders.is_empty():
		return
	if not _raid_targets_exist():
		for unit in raiders:
			unit.order_mode = &"search"
		army.append_array(raiders)
		raiders.clear()
		raid_dispatched = false


func _raid_targets_exist() -> bool:
	if game == null:
		return false
	for wagon in game.get_wagons():
		if is_instance_valid(wagon):
			return true
	return false


func _try_dispatch_raid() -> void:
	var squad_size := int(director._cfg("raid/squad_size_max", 4))
	if bool(tactic.get("all_cav_raid", false)):
		squad_size = army.size()  # блокада: вся конница на перехват
	var assigned := try_assign_raiders(squad_size)
	if assigned > 0:
		raid_dispatched = true
		announced.emit("🗡 %s: «Рейдеры — перерезать подвоз еды!»" % display_name)


func try_assign_raiders(count: int) -> int:
	var assigned := 0
	for i in range(army.size() - 1, -1, -1):
		if assigned >= count:
			break
		var unit := army[i]
		if unit.unit_kind in [&"enemy_cav", &"enemy_champion"]:
			army.remove_at(i)
			raiders.append(unit)
			unit.order_mode = &"raid"
			unit.form_speed_mult = float(director.formation_config("column")["speed_mult"])
			assigned += 1
	return assigned


func _on_banner_died(_unit: BattleUnit) -> void:
	if state == State.BROKEN:
		return
	state = State.BROKEN
	for unit in army:
		if is_instance_valid(unit):
			if unit.unit_kind in [&"enemy_catapult", &"enemy_trebuchet"]:
				unit.order_mode = &"bombard"  # брошенные машины продолжают обстрел
			else:
				unit.order_mode = &"search"
			_apply_formation_mods(unit, "acies", &"retreat")
	for unit in raiders:
		if is_instance_valid(unit):
			unit.order_mode = &"search"
	director.on_general_broke(self)


func _side_name() -> String:
	match side:
		0: return "запад"
		1: return "восток"
		2: return "север"
		3: return "юг"
	return "фланг"
