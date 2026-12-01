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
		_finish_test(game, [defender, nearby_enemy, distant_enemy], 1)
		return

	print("Reusable unit spatial query test passed")
	_finish_test(game, [defender, nearby_enemy, distant_enemy], 0)


func _finish_test(game: Object, units: Array, exit_code: int) -> void:
	for unit in units:
		unit.free()
	game.free()
	get_tree().quit(exit_code)
