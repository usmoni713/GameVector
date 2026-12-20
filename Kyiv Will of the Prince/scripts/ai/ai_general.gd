class_name AIGeneral
extends Node2D
## Вражеский командующий. У каждого генерала СВОЯ историческая тактика:
## эскалада, обстрел стен, осадные машины, блокада, подкоп (сапа),
## ложное отступление, вылазки. Имена/тактики не повторяются (ведёт директор).
## ЭКОНОМИКА: очки покупают отряды; лимит волны может уменьшить последний отряд.
## Каждый отряд строится геометрической фигурой (acies/cuneus/testudo/orbis/cornu).
## Знамя генерала — юнит enemy_general; убей его — войско бьёт врассыпную.

signal announced(text: String)

enum State { GATHERING, ADVANCE, ASSAULT, RETREAT, BROKEN }

const FORMATION_SPACING := 24.0
const TACTIC_UPDATE_INTERVAL := 0.15
const TIGHT_SPACING := 13.0
const PHALANX_SPACING := 18.0
const DETACHMENT_GAP := 48.0
const GATHER_RADIUS := 46.0
const ADVANCE_ARRIVE := 100.0
const ASSAULT_STUCK_TIMEOUT := 5.0
const FAST_BLOCKADE_INFANTRY_SPEED := 32.0
const WEDGE_COUNTS := [6, 10, 28, 36]  # чётные треугольные числа

var game: Node2D
var director: AIDirector
var display_name := "Генерал"
var tactic_id := "escalade"
var tactic: Dictionary = {}
var defense_profile: Dictionary = {}
var side := 0
var army: Array[BattleUnit] = []
var raiders: Array[BattleUnit] = []
var banner: BattleUnit = null

var state: State = State.GATHERING
var rally_point := Vector2.ZERO
var advance_point := Vector2.ZERO
var retreat_point := Vector2.ZERO
var gather_deadline := 0.0
var gather_stuck_seconds := 0.0
var gather_last_centroid := Vector2.ZERO
var advance_deadline := 0.0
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
var tactic_update_timer := 0.0
var tactic_elapsed := 0.0


func setup(p_game: Node2D, p_director: AIDirector, p_name: String, p_tactic_id: String,
		p_side: int, p_rally: Vector2, p_advance: Vector2, p_retreat: Vector2) -> void:
	game = p_game
	director = p_director
	display_name = p_name
	tactic_id = p_tactic_id
	tactic = p_director.tactic_config(p_tactic_id)
	defense_profile = p_director.analyze_defense()
	side = p_side
	rally_point = p_rally
	advance_point = p_advance
	retreat_point = p_retreat
	gather_deadline = Time.get_ticks_msec() * 0.001 + float(tactic.get("gather_timeout", 45.0))
	hold_deadline = gather_deadline + float(tactic.get("hold_timeout", 95.0))
	probe_timer = float(tactic.get("probe_interval", 22.0))
	tactic_update_timer = randf_range(0.0, TACTIC_UPDATE_INTERVAL)
	# Вероятность, что генерал вообще займётся перерезанием подвоза.
	# Рейды начинаются не раньше волны из ТЗ (ai_generals.json → raid/start_wave = 3).
	var wave_num := int(game.get("wave")) if game != null else 999
	var raid_from_wave := int(p_director.config_value("raid/start_wave", 3))
	raid_enabled = wave_num >= raid_from_wave and randf() < float(tactic.get("raid_chance", 0.3))


## ---------- Покупка войска на очки ----------

func build_army(budget: int, max_units: int = -1) -> Array[Dictionary]:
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
	if max_units >= 0:
		var units_left := max_units
		var limited_plan: Array[Dictionary] = []
		for detachment in plan:
			if units_left <= 0:
				break
			var count := mini(int(detachment["count"]), units_left)
			var limited_detachment: Dictionary = detachment.duplicate()
			limited_detachment["count"] = count
			limited_detachment["formation"] = _choose_formation(
					str(detachment["slot"]), count)
			limited_plan.append(limited_detachment)
			units_left -= count
		if units_left > 0:
			limited_plan.append({
				"kind": &"enemy_infantry", "slot": "infantry",
				"count": units_left, "formation": "phalanx"
			})
		plan = limited_plan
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
	var defenders: Array[BattleUnit] = game.get_active_defenders()
	for unit: BattleUnit in defenders:
		if not is_instance_valid(unit):
			continue
		if unit.unit_kind in [&"light_cavalry", &"heavy_cavalry", &"horse_archer"]:
			cav += 1
		elif unit.unit_kind in [&"archer", &"crossbow"] or unit.attack_range >= 120.0:
			ranged += 1
	if cav >= 3 and int(weights.get("spear", 0)) > 0:
		weights["spear"] = int(weights["spear"]) + mini(4, ceili(float(cav) / 3.0))
	if ranged >= 6 and int(weights.get("cav", 0)) > 0:
		weights["cav"] = int(weights["cav"]) + mini(3, ceili(float(ranged) / 6.0))
	if int(defense_profile.get("wall_archers", 0)) >= 4:
		if int(weights.get("catapult", 0)) > 0:
			weights["catapult"] = int(weights["catapult"]) + 2
		if int(weights.get("trebuchet", 0)) > 0:
			weights["trebuchet"] = int(weights["trebuchet"]) + 2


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
			if count >= 4 and int(defense_profile.get("wall_archers", 0)) >= 4:
				return "testudo"
			if preferred == "testudo" and count >= 4 and _defense_ranged_count() >= 6:
				return "testudo"
			if preferred == "cuneus" and count in WEDGE_COUNTS:
				return "cuneus"
			if preferred == "orbis" and count >= 8:
				return "orbis"
			return "phalanx"
		"spear":
			return "phalanx"
		"archer":
			return "acies"
		"cav":
			return "cornu" if count >= 4 else "column"
		"champion", "catapult", "trebuchet":
			return "column"
	return "acies"


func _defense_ranged_count() -> int:
	var count := 0
	var defenders: Array[BattleUnit] = game.get_active_defenders()
	for unit: BattleUnit in defenders:
		if is_instance_valid(unit) and unit.attack_range >= 120.0:
			count += 1
	return count


func formation_offsets(formation: String, count: int) -> Array[Vector2]:
	var offsets: Array[Vector2] = []
	match formation:
		"phalanx":
			offsets = _phalanx_offsets(count)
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


func detachment_layout(detachments: Array[Dictionary]) -> Array[Dictionary]:
	var layouts: Array[Dictionary] = []
	var widths: Array[float] = []
	var total_width := 0.0
	for detachment in detachments:
		var offsets := formation_offsets(str(detachment["formation"]),
				int(detachment["count"]))
		var width := maxf(40.0, _formation_width(offsets))
		widths.append(width)
		total_width += width
	if detachments.size() > 1:
		total_width += DETACHMENT_GAP * float(detachments.size() - 1)
	var lateral_cursor := -total_width * 0.5
	for index in detachments.size():
		var detachment: Dictionary = detachments[index]
		var offsets := formation_offsets(str(detachment["formation"]),
				int(detachment["count"]))
		layouts.append({
			"offsets": offsets,
			"lateral": lateral_cursor + widths[index] * 0.5
		})
		lateral_cursor += widths[index] + DETACHMENT_GAP
	return layouts


func _formation_width(offsets: Array[Vector2]) -> float:
	if offsets.is_empty():
		return 0.0
	var min_lateral := INF
	var max_lateral := -INF
	for offset in offsets:
		min_lateral = minf(min_lateral, offset.y)
		max_lateral = maxf(max_lateral, offset.y)
	return max_lateral - min_lateral


func _phalanx_offsets(count: int) -> Array[Vector2]:
	var offsets: Array[Vector2] = []
	if count <= 0:
		return offsets
	var columns := mini(count, maxi(2, ceili(sqrt(float(count)) * 1.6)))
	for i in count:
		var row := floori(float(i) / float(columns))
		var column := i % columns
		offsets.append(Vector2(float(row) * PHALANX_SPACING,
				(float(column) - float(columns - 1) * 0.5) * PHALANX_SPACING))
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


func world_offset(local: Vector2) -> Vector2:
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


func release_unit(unit: BattleUnit) -> void:
	army.erase(unit)
	raiders.erase(unit)
	if banner == unit:
		banner = null


func _recruit(unit: BattleUnit) -> void:
	if unit in army:
		return
	army.append(unit)
	unit.army_general = self
	unit.game_ref = game
	unit.ai_aggro_range = float(tactic.get("aggro_range", 110.0))
	unit.ai_assault_point = director.assault_point(side)
	unit.assault_progress_position = unit.global_position
	unit.assault_stuck_seconds = 0.0
	unit.assault_recovery_count = 0
	match state:
		State.GATHERING:
			unit.order_mode = &"rally"
			_assign_rally_slot(unit)
		State.ADVANCE:
			unit.order_mode = &"rally"
			unit.ai_rally_point = advance_point
		State.ASSAULT:
			unit.order_mode = &"search"
		State.RETREAT:
			unit.order_mode = &"retreat"
			unit.retreat_point = retreat_point
		State.BROKEN:
			unit.order_mode = &"search"
			unit.ai_routed = true
			unit.ai_assault_point = Vector2.ZERO


func _assign_rally_slot(unit: BattleUnit) -> void:
	var index := maxi(0, army.find(unit))
	var columns := ceili(sqrt(float(maxi(1, army.size()))))
	var local := Vector2(
		float(index / columns) * 26.0,
		(float(index % columns) - float(columns - 1) * 0.5) * 26.0)
	unit.ai_rally_point = rally_point + world_offset(local)


## ---------- Стадии боя ----------

func _process(delta: float) -> void:
	if state == State.BROKEN:
		return
	tactic_elapsed += delta
	tactic_update_timer -= delta
	if tactic_update_timer > 0.0:
		return
	tactic_update_timer = TACTIC_UPDATE_INTERVAL
	var elapsed := tactic_elapsed
	tactic_elapsed = 0.0
	_prune_invalid_units(army)
	_prune_invalid_units(raiders)
	match state:
		State.GATHERING:
			_tick_gathering()
		State.ADVANCE:
			_tick_advance()
		State.ASSAULT:
			_tick_assault(elapsed)
		State.RETREAT:
			_tick_retreat()
	if is_instance_valid(banner) and not is_instance_valid(banner.target):
		banner.ai_rally_point = _army_centroid()


func _prune_invalid_units(units: Array[BattleUnit]) -> void:
	for index in range(units.size() - 1, -1, -1):
		if not is_instance_valid(units[index]):
			units.remove_at(index)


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
	var alive := 0
	for unit in army:
		if not is_instance_valid(unit):
			continue
		alive += 1
		if unit.global_position.distance_to(unit.ai_rally_point) <= GATHER_RADIUS:
			gathered += 1
	var fraction := float(gathered) / float(maxi(1, alive))
	var gather_threshold := clampf(float(tactic.get("gather_threshold", 0.85)), 0.0, 1.0)
	var centroid := _army_centroid()
	if gather_last_centroid == Vector2.ZERO:
		gather_last_centroid = centroid
	elif centroid.distance_squared_to(gather_last_centroid) < 64.0:
		gather_stuck_seconds += TACTIC_UPDATE_INTERVAL
	else:
		gather_stuck_seconds = 0.0
		gather_last_centroid = centroid
	if fraction >= gather_threshold or now >= gather_deadline or gather_stuck_seconds >= 12.0:
		_begin_advance()


func _begin_advance() -> void:
	state = State.ADVANCE
	advance_deadline = Time.get_ticks_msec() * 0.001 \
			+ float(tactic.get("advance_timeout", 60.0))
	var index := 0
	var formation_units: Array[BattleUnit] = []
	for unit in army:
		if unit != banner:
			formation_units.append(unit)
	var layouts := detachment_layout(plan)
	var assault_center: Vector2 = director.assault_point(side)
	for detachment_index in plan.size():
		var detachment: Dictionary = plan[detachment_index]
		var layout: Dictionary = layouts[detachment_index]
		var formation: String = detachment["formation"]
		used_formation = formation
		var offsets: Array[Vector2] = layout["offsets"]
		var lateral_offset := float(layout["lateral"])
		for i in int(detachment["count"]):
			if index >= formation_units.size():
				break
			var unit := formation_units[index]
			unit.order_mode = &"rally"
			var offset: Vector2 = offsets[i] + Vector2(0.0, lateral_offset)
			unit.ai_rally_point = advance_point + world_offset(offset)
			unit.ai_assault_point = assault_center \
					+ world_offset(Vector2(-offsets[i].x, offsets[i].y + lateral_offset))
			unit.army_formation = formation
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
	if raid_enabled and not raid_dispatched:
		_try_dispatch_raid()
	announced.emit("⚔ %s: «%s — строй %s, выдвигаемся!» (%s)" % [
		display_name, tactic.get("название", tactic_id),
		_formation_russian(used_formation), _side_name()])


func _tick_advance() -> void:
	var arrived := 0
	var formation_count := 0
	for unit: BattleUnit in army:
		if unit == banner:
			continue
		formation_count += 1
		if unit.global_position.distance_to(unit.ai_rally_point) <= ADVANCE_ARRIVE:
			arrived += 1
	var required := ceili(float(formation_count) * 0.9)
	var formation_ready := formation_count == 0 or arrived >= required
	# Блокада ждёт истощения, но только после того, как войско заняло строй.
	if bool(tactic.get("hold_until_starvation", false)):
		var now := Time.get_ticks_msec() * 0.001
		if formation_ready and (game.starving or now >= hold_deadline):
			_begin_assault()
		return
	if formation_ready or Time.get_ticks_msec() * 0.001 >= advance_deadline:
		_begin_assault()


func _begin_assault() -> void:
	state = State.ASSAULT
	for unit in army:
		if unit.unit_kind in [&"enemy_catapult", &"enemy_trebuchet"]:
			unit.order_mode = &"bombard"
			continue
		unit.order_mode = &"search"
		if unit.army_formation == "cuneus" \
				and unit.unit_kind in [&"enemy_infantry", &"enemy_champion"]:
			_apply_formation_mods(unit, "cuneus", &"assault")
		elif unit.army_formation == "cornu" and unit.unit_kind == &"enemy_cav":
			_apply_formation_mods(unit, "cornu", &"assault")
		else:
			_apply_formation_mods(unit, unit.army_formation, &"assault")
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
		"phalanx": return "фаланга"
		"cuneus": return "клин (cuneus)"
		"testudo": return "черепаха (testudo)"
		"orbis": return "круг (orbis)"
		"cornu": return "крылья (cornu)"
		"column": return "колонна"
	return "линия (acies)"


func _tick_assault(delta: float) -> void:
	_check_raid_fold_in()
	_monitor_assault_progress(delta)
	var strength := float(army_strength()) / float(maxi(1, initial_strength))
	var retreat_at := float(tactic.get("retreat_at", 0.32))
	if int(defense_profile.get("gate_defenders", 0)) <= 2:
		retreat_at *= 0.7

	if tactic.has("feign_at") and not feigned and strength <= float(tactic["feign_at"]):
		feigned = true
		_begin_retreat()
		return

	if tactic_id == "probes":
		probe_timer -= delta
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


func _monitor_assault_progress(delta: float) -> void:
	for unit: BattleUnit in army:
		if not is_instance_valid(unit) or unit == banner:
			continue
		if unit.on_wall or unit.climbing_wall:
			unit.assault_progress_position = unit.global_position
			unit.assault_stuck_seconds = 0.0
			continue
		if is_instance_valid(unit.target) \
				and unit.global_position.distance_squared_to(unit.target.global_position) \
				<= unit.effective_range() * unit.effective_range():
			unit.assault_progress_position = unit.global_position
			unit.assault_stuck_seconds = 0.0
			continue
		if unit.global_position.distance_squared_to(unit.assault_progress_position) >= 25.0:
			unit.assault_progress_position = unit.global_position
			unit.assault_stuck_seconds = 0.0
			unit.assault_recovery_count = 0
			continue
		unit.assault_stuck_seconds += delta
		if unit.assault_stuck_seconds < ASSAULT_STUCK_TIMEOUT:
			continue
		unit.assault_stuck_seconds = 0.0
		if unit.assault_recovery_count >= 2:
			unit.redirect_assault(director.assault_point(side))
			unit.assault_recovery_count = 0
			continue
		if unit.recover_stalled_assault():
			unit.assault_recovery_count += 1
		else:
			unit.redirect_assault(director.assault_point(side))
			unit.assault_recovery_count += 1


func _tick_retreat() -> void:
	# Ложное отступление: гарнизон погнался далеко от стен — второй удар.
	if feigned:
		var pursuers := Vector2.ZERO
		var count := 0
		var defenders: Array[BattleUnit] = game.get_active_defenders()
		for unit: BattleUnit in defenders:
			if is_instance_valid(unit):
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
	var squad_size := int(director.config_value("raid/squad_size_max", 4))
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
		var is_mounted_or_champion := unit.unit_kind in [&"enemy_cav", &"enemy_champion"]
		var is_fast_blockade_infantry := tactic_id == "blockade" \
				and unit.unit_kind in [&"enemy_infantry", &"enemy_spear", &"enemy_archer"] \
				and unit.speed >= FAST_BLOCKADE_INFANTRY_SPEED
		if is_mounted_or_champion or is_fast_blockade_infantry:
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
			unit.ai_routed = true
			unit.ai_assault_point = Vector2.ZERO
			if unit.unit_kind in [&"enemy_catapult", &"enemy_trebuchet"]:
				unit.order_mode = &"bombard"  # брошенные машины продолжают обстрел
			else:
				unit.order_mode = &"search"
			_apply_formation_mods(unit, "acies", &"retreat")
	for unit in raiders:
		if is_instance_valid(unit):
			unit.ai_routed = true
			unit.ai_assault_point = Vector2.ZERO
			unit.order_mode = &"search"
	director.on_general_broke(self)


func _side_name() -> String:
	match side:
		0: return "запад"
		1: return "восток"
		2: return "север"
		3: return "юг"
	return "фланг"
