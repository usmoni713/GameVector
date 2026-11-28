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
	print("Ranged projectile and firing-range test passed")
	get_tree().quit(0)


func _projectile_count(parent: Node) -> int:
	var count := 0
	for child in parent.get_children():
		if child.is_in_group("ranged_projectiles"):
			count += 1
	return count
