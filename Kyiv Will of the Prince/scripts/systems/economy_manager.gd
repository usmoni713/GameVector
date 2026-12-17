class_name EconomyManager
extends RefCounted

signal starving_changed(is_starving: bool)

const UPGRADE_CATALOG: Array[Dictionary] = [
	{
		"id": "walls",
		"branch": "defense",
		"label": "Защита от лестниц",
		"desc": "Вражеским отрядам нужно на 15% больше времени для подъёма за уровень",
		"levels": 3,
		"cost": [60, 100, 160]
	},
	{
		"id": "garrison",
		"branch": "defense",
		"label": "Щиты гарнизона",
		"desc": "Защитники +3% блока за уровень",
		"requires": {"walls": 1},
		"levels": 3,
		"cost": [50, 90, 140]
	},
	{
		"id": "smithy",
		"branch": "army",
		"label": "Кузница",
		"desc": "Всё войско +5% урона за уровень",
		"levels": 2,
		"cost": [80, 140]
	},
	{
		"id": "marksmen",
		"branch": "army",
		"label": "Стрельба",
		"desc": "Лучники и арбалетчики +10% урона за уровень",
		"requires": {"smithy": 1},
		"levels": 3,
		"cost": [55, 95, 150]
	},
	{
		"id": "spirit",
		"branch": "army",
		"label": "Боевой дух",
		"desc": "Скорость атаки +8% за уровень",
		"requires": {"marksmen": 1},
		"levels": 2,
		"cost": [70, 120]
	},
	{
		"id": "granary",
		"branch": "economy",
		"label": "Амбар",
		"desc": "+30 еды после каждой волны за уровень",
		"levels": 2,
		"cost": [40, 70]
	},
]

var resources: Dictionary = {
	"gold": 120, "food": 1200.0, "population": 30, "wood": 120, "stone": 80
}
var supply_stocks: Dictionary = {"arrows": 0, "armor": 0, "weapons": 0}
var upgrade_levels: Dictionary = {
	"walls": 0, "garrison": 0, "marksmen": 0, "smithy": 0, "spirit": 0, "granary": 0
}
var starving: bool = false
var _unit_buffer: Array[BattleUnit] = []


func set_starving(value: bool) -> void:
	if starving == value:
		return
	starving = value
	starving_changed.emit(value)


func tick_starvation(delta: float, drain_rate: float, food_multiplier: float) -> bool:
	var was_starving := starving
	var drain := drain_rate * float(resources.get("population", 0)) * food_multiplier
	resources["food"] = maxf(0.0, float(resources.get("food", 0.0)) - drain * delta)
	set_starving(float(resources["food"]) <= 0.0)
	return starving and not was_starving


func upgrade_failure_reason(id: String) -> String:
	var spec := _get_upgrade_spec(id)
	if spec.is_empty():
		return "Неизвестное улучшение: %s" % id
	var level := int(upgrade_levels.get(id, 0))
	if level >= int(spec["levels"]):
		return "Улучшение уже максимального уровня"
	if not upgrade_requirements_met(id):
		return "Не выполнены требования ветки улучшения"
	var price := int(spec["cost"][level])
	if int(resources.get("gold", 0)) < price:
		return "Не хватает золота: нужно %d" % price
	return ""


func apply_upgrade(id: String) -> bool:
	if not upgrade_failure_reason(id).is_empty():
		return false
	var level := int(upgrade_levels[id])
	var spec := _get_upgrade_spec(id)
	resources["gold"] = int(resources["gold"]) - int(spec["cost"][level])
	upgrade_levels[id] = level + 1
	_apply_upgrade_effect(id, level + 1)
	return true


func upgrade_requirements_met(id: String) -> bool:
	if int(upgrade_levels.get(id, 0)) > 0:
		return true
	var spec := _get_upgrade_spec(id)
	if spec.is_empty():
		return false
	var requirements: Dictionary = spec.get("requires", {})
	for prerequisite_id: Variant in requirements:
		if int(upgrade_levels.get(str(prerequisite_id), 0)) < int(requirements[prerequisite_id]):
			return false
	return true


func apply_course_upgrade(id: String, levels: int) -> int:
	var spec := _get_upgrade_spec(id)
	if spec.is_empty():
		push_error("Unknown political-course upgrade: %s" % id)
		return 0
	var applied := 0
	for _index in maxi(0, levels):
		var current_level := int(upgrade_levels.get(id, 0))
		if current_level >= int(spec["levels"]):
			break
		upgrade_levels[id] = current_level + 1
		_apply_upgrade_effect(id, current_level + 1)
		applied += 1
	return applied


func apply_supply_buffs(game: Node, course_modifiers: Dictionary) -> void:
	_unit_buffer.clear()
	for candidate: Node in game.get_tree().get_nodes_in_group("battle_units"):
		if candidate is BattleUnit and is_instance_valid(candidate):
			_unit_buffer.append(candidate)
	var enemy_cavalry_speed := float(course_modifiers.get("enemy_cavalry_speed_mult", 1.0))
	var smithy_level := float(upgrade_levels.get("smithy", 0))
	var marksmen_level := float(upgrade_levels.get("marksmen", 0))
	var garrison_level := float(upgrade_levels.get("garrison", 0))
	var spirit_level := float(upgrade_levels.get("spirit", 0))
	for unit: BattleUnit in _unit_buffer:
		unit.course_speed_mult = (
			enemy_cavalry_speed
			if (
				unit.faction == &"enemy"
				and unit.unit_kind in [&"enemy_cav", &"enemy_champion", &"enemy_general"]
			)
			else 1.0
		)
		if unit.faction != &"defender":
			continue
		var mult := (
			1.0
			+ 0.05 * minf(float(supply_stocks["weapons"]), 10.0)
			+ 0.05 * smithy_level
		)
		if unit.unit_kind in [&"archer", &"crossbow", &"horse_archer"]:
			mult += 0.08 * minf(float(supply_stocks["arrows"]), 8.0) + 0.10 * marksmen_level
			mult *= float(course_modifiers.get("ranged_damage_mult", 1.0))
		else:
			mult *= float(course_modifiers.get("melee_damage_mult", 1.0))
		mult *= float(course_modifiers.get("damage_mult", 1.0))
		unit.damage_mult = minf(mult, 2.2)
		unit.extra_block = minf(
			0.03 * float(supply_stocks["armor"])
			+ 0.03 * garrison_level
			+ float(course_modifiers.get("block_add", 0.0)),
			0.45
		)
		unit.cooldown_mult = (
			maxf(0.6, 1.0 - 0.08 * spirit_level)
			/ maxf(0.5, float(course_modifiers.get("attack_speed_mult", 1.0)))
		)
		unit.aura_damage_mult = 1.0
	_unit_buffer.clear()


func _get_upgrade_spec(id: String) -> Dictionary:
	for spec: Dictionary in UPGRADE_CATALOG:
		if str(spec["id"]) == id:
			return spec
	return {}


func _apply_upgrade_effect(id: String, level: int) -> void:
	if id == "granary":
		resources["food"] = float(resources["food"]) + 30.0 * float(level)
