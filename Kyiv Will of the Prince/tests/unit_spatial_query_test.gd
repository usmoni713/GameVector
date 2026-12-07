extends Node


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	var game_script: GDScript = load("res://scripts/game.gd")
	var unit_script: GDScript = load("res://scripts/unit.gd")
	var game = game_script.new()
	var defender := unit_script.new() as BattleUnit
	var nearby_enemy := unit_script.new() as BattleUnit
	var distant_enemy := unit_script.new() as BattleUnit
	var no_target_unit := unit_script.new() as BattleUnit
	defender.faction = &"defender"
	nearby_enemy.faction = &"enemy"
	distant_enemy.faction = &"enemy"
	defender.position = Vector2(20.0, 20.0)
	nearby_enemy.position = Vector2(40.0, 20.0)
	distant_enemy.position = Vector2(80.0, 20.0)
	game.unit_spatial_hash[Vector2i.ZERO] = [
		defender, nearby_enemy, distant_enemy
	]

	var results: Array = [distant_enemy]
	game.get_units_near_into(Vector2.ZERO, 50.0, results, &"defender")
	if results.size() != 1 or results[0] != defender:
		push_error("Reusable nearby-unit queries must clear and filter the output array")
		_finish_test(game, [defender, nearby_enemy, distant_enemy], 1)
		return

	game.get_units_near_into(Vector2.ZERO, 50.0, results)
	if results.size() != 2 or not results.has(defender) \
			or not results.has(nearby_enemy) or results.has(distant_enemy):
		push_error("Reusable nearby-unit queries must preserve radius filtering")
		_finish_test(game, [defender, nearby_enemy, distant_enemy], 1)
		return

	var returned: Array = game.get_units_near(Vector2.ZERO, 50.0)
	if returned.size() != results.size():
		push_error("The allocating nearby-unit wrapper must preserve its existing results")
		_finish_test(game, [defender, nearby_enemy, distant_enemy, no_target_unit], 1)
		return

	nearby_enemy.position = Vector2(140.0, 20.0)
	distant_enemy.position = Vector2(230.0, 20.0)
	distant_enemy.v2_dying = 0.1
	var spatial_index := UnitSpatialIndex.new()
	spatial_index.rebuild([defender, nearby_enemy, distant_enemy])
	var rebuilt_results: Array = []
	spatial_index.query_into(Vector2(130.0, 20.0), 30.0, rebuilt_results, &"enemy")
	if rebuilt_results.size() != 1 or rebuilt_results[0] != nearby_enemy:
		push_error("Rebuilt spatial buckets must filter across cell boundaries and skip dying units")
		_finish_test(game, [defender, nearby_enemy, distant_enemy, no_target_unit], 1)
		return

	no_target_unit.target_scan_timer = 0.25
	no_target_unit._acquire_target()
	if not is_equal_approx(no_target_unit.target_scan_timer, 0.25):
		push_error("Units without a target must honor the staggered rescan interval")
		_finish_test(game, [defender, nearby_enemy, distant_enemy, no_target_unit], 1)
		return

	if not _pooled_unit_resets_before_reuse():
		push_error("Pooled units must clear combat state and restore visuals when reused")
		_finish_test(game, [defender, nearby_enemy, distant_enemy, no_target_unit], 1)
		return

	print("Reusable unit spatial query and pooling test passed")
	_finish_test(game, [defender, nearby_enemy, distant_enemy, no_target_unit], 0)


func _pooled_unit_resets_before_reuse() -> bool:
	var unit_scene: PackedScene = load("res://scenes/units/battle_unit.tscn")
	var unit := unit_scene.instantiate() as BattleUnit
	add_child(unit)
	unit.configure(&"defender", &"light_sword")
	unit.add_to_group("battle_units")
	unit.selected = true
	unit.target_scan_timer = 0.8
	unit.on_wall = true
	unit.prepare_for_pool()
	var pooled_state_is_inactive: bool = unit.in_object_pool and not unit.visible \
			and not unit.is_processing() and not unit.is_in_group("battle_units")

	unit.configure(&"enemy", &"archer")
	var reused_state_is_clean: bool = not unit.in_object_pool and unit.visible \
			and unit.unit_sprite.visible and unit.is_processing() \
			and not unit.is_in_group("battle_units") and not unit.selected \
			and not unit.on_wall and unit.target == null \
			and unit.target_scan_timer <= BattleUnit.TARGET_RESCAN_INTERVAL
	unit.free()
	return pooled_state_is_inactive and reused_state_is_clean


func _finish_test(game: Object, units: Array, exit_code: int) -> void:
	for unit in units:
		unit.free()
	game.free()
	get_tree().quit(exit_code)
