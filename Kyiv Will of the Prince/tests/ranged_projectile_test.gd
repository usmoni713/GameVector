extends Node


class FakeGame:
	extends Node2D
	var world_map = null
	var gate_open := true


func _ready() -> void:
	_run()


func _run() -> void:
	var game := FakeGame.new()
	add_child.call_deferred(game)
	await get_tree().process_frame
	var unit_scene: PackedScene = load("res://scenes/units/battle_unit.tscn")
	var shooter := unit_scene.instantiate() as BattleUnit
	var target := unit_scene.instantiate() as BattleUnit
	shooter.configure(&"defender", &"archer")
	target.configure(&"enemy", &"shield")
	shooter.game_ref = game
	target.game_ref = game
	shooter.order_mode = &"stop"
	target.order_mode = &"stop"
	shooter.attack_range = 100.0
	shooter.damage = 20.0
	shooter.position = Vector2(100.0, 100.0)
	target.position = Vector2(210.0, 100.0)
	shooter.add_to_group("battle_units")
	target.add_to_group("battle_units")
	game.add_child(shooter)
	game.add_child(target)

	shooter._tick_ranged_engagement(target, 0.01)
	if _projectile_count(game) != 0 or target.hp != target.max_hp:
		push_error("Archer must not fire beyond its configured firing range")
		get_tree().quit(1)
		return

	target.position = Vector2(180.0, 100.0)
	shooter._tick_ranged_engagement(target, 0.01)
	if _projectile_count(game) != 1 or target.hp != target.max_hp:
		push_error("Archer must launch an arrow and defer damage until impact")
		get_tree().quit(1)
		return

	for frame in range(30):
		await get_tree().process_frame
	if _projectile_count(game) != 0 or target.hp >= target.max_hp:
		push_error("Arrow must reach its target and apply ranged damage")
		get_tree().quit(1)
		return
	if not _projectile_pool_reuses_instances():
		push_error("Completed projectiles must be reset and reused from the game pool")
		get_tree().quit(1)
		return
	var siege_test_passed: bool = await _siege_projectiles_are_visible(unit_scene, game)
	if not siege_test_passed:
		get_tree().quit(1)
		return
	print("Ranged projectile and firing-range test passed")
	get_tree().quit(0)


func _projectile_count(parent: Node) -> int:
	var count := 0
	for child in parent.get_children():
		if child.is_in_group("ranged_projectiles"):
			count += 1
	return count


func _projectile_pool_reuses_instances() -> bool:
	var game_script: GDScript = load("res://scripts/game.gd")
	var game = game_script.new()
	var target := Node2D.new()
	game.add_child(target)
	target.add_to_group("battle_units")

	var projectile: ArrowProjectile = game.acquire_ranged_projectile()
	projectile.launch(target, 10.0, 0.0, Vector2.ZERO, "projectile/arrow")
	projectile.flight_progress = 0.75
	game.recycle_ranged_projectile(projectile)
	var reused: ArrowProjectile = game.acquire_ranged_projectile()
	var passed := reused == projectile and not reused.active \
			and not reused.visible and not reused.is_processing() \
			and is_zero_approx(reused.flight_progress)
	game.free()
	return passed


func _siege_projectiles_are_visible(unit_scene: PackedScene, game: FakeGame) -> bool:
	for siege_kind in [&"enemy_catapult", &"enemy_trebuchet"]:
		var shooter := unit_scene.instantiate() as BattleUnit
		var target := unit_scene.instantiate() as BattleUnit
		shooter.configure(&"enemy", siege_kind)
		target.configure(&"defender", &"swordsman")
		shooter.game_ref = game
		target.game_ref = game
		shooter.order_mode = &"stop"
		target.order_mode = &"stop"
		shooter.position = Vector2(300.0, 100.0)
		target.position = Vector2(400.0, 100.0)
		shooter.add_to_group("battle_units")
		target.add_to_group("battle_units")
		game.add_child(shooter)
		game.add_child(target)

		shooter._attack_target(target)
		var expected_kind := "projectile/boulder" \
				if siege_kind == &"enemy_trebuchet" else "projectile/stone"
		var projectile: ArrowProjectile
		for child in game.get_children():
			if child is ArrowProjectile and child.is_in_group("ranged_projectiles"):
				if child.projectile_kind == expected_kind:
					projectile = child
					break
		if projectile == null or target.hp != target.max_hp \
				or projectile.damage_kind != &"siege":
			push_error("Siege shots must launch visible projectiles and defer damage")
			return false
		if projectile._siege_projectile_frame(expected_kind).size == Vector2.ZERO:
			push_error("Missing visual atlas frame for siege projectile %s" % expected_kind)
			return false
		await get_tree().create_timer(projectile.flight_duration + 0.1).timeout
		if target.hp >= target.max_hp:
			push_error("Siege projectile did not apply damage on impact")
			return false
		shooter.remove_from_group("battle_units")
		target.remove_from_group("battle_units")
		shooter.queue_free()
		target.queue_free()
	return true
