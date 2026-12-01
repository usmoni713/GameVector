extends Node

const MainScene = preload("res://scenes/main.tscn")


func _ready() -> void:
	call_deferred("_run_test")


func _run_test() -> void:
	var game := MainScene.instantiate()
	add_child(game)
	await get_tree().process_frame

	var world_map: Variant = game.get("world_map")
	var renderer := game.get_node("MapRenderer") as MapRenderer
	if world_map == null or renderer.world_map != world_map:
		push_error("Main scene did not generate and assign its procedural map")
		get_tree().quit(1)
		return

	var sprite := renderer.get_node("MapSprite") as Sprite2D
	if sprite.texture == null:
		push_error("Procedural map renderer did not create its map texture")
		get_tree().quit(1)
		return

	print("Procedural main scene map startup passed")
	get_tree().quit(0)
