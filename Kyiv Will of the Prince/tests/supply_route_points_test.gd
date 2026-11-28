extends Node


class FakeGame:
	extends Node

	var resources := {"gold": 120, "food": 220}
	var world_map = null
	var paused := false
	var hud = null

	func update_ui() -> void:
		pass


func _ready() -> void:
	var menu_scene := load("res://scenes/ui/supply_routes_menu.tscn") as PackedScene
	var menu := menu_scene.instantiate() as SupplyRoutesMenu
	var game := FakeGame.new()
	add_child(game)
	add_child(menu)
	menu.setup(game)

	var route: Dictionary = menu.routes[0]
	menu.select_route(str(route["id"]))
	if not menu.action_button.disabled or menu.trade_route_points != 0 \
			or bool(route["revealed"]) \
			or int(game.resources["gold"]) != 120:
		push_error("A trade route must require a point before it can be opened")
		get_tree().quit(1)
		return

	menu.on_wave_cleared()
	if menu.trade_route_points != 1 or menu.action_button.disabled:
		push_error("Clearing a wave must award one trade-route point")
		get_tree().quit(1)
		return
	menu._confirm_selection()
	if menu.trade_route_points != 0 or not bool(route["revealed"]) \
			or int(game.resources["gold"]) != 120:
		push_error("Opening a route must spend one point, not gold")
		get_tree().quit(1)
		return

	menu.on_wave_cleared()
	var saved_data := menu.get_save_data()
	menu.rebuild_routes(saved_data)
	if menu.trade_route_points != 1:
		push_error("Trade-route points must persist in save data")
		get_tree().quit(1)
		return

	menu.reset_routes()
	if menu.trade_route_points != 0:
		push_error("Restarting must reset trade-route points")
		get_tree().quit(1)
		return

	menu.free()
	game.free()
	print("Supply route point tests passed")
	get_tree().quit(0)
