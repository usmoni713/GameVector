extends Node


class FakeGame:
	extends Node

	var resources := {"gold": 120, "food": 220}
	var supply_stocks := {"arrows": 0, "armor": 0, "weapons": 0}
	var reinforcements: Array[Dictionary] = []
	var world_map = null
	var paused := false
	var hud = null

	func update_ui() -> void:
		pass

	func on_reinforcement_arrived(payload: Dictionary, _city_name: String) -> void:
		reinforcements.append(payload)


func _ready() -> void:
	var menu_scene := load("res://scenes/ui/supply_routes_menu.tscn") as PackedScene
	var menu := menu_scene.instantiate() as SupplyRoutesMenu
	var game := FakeGame.new()
	add_child(game)
	add_child(menu)
	menu.setup(game)

	var city_type_counts := {}
	for city_route in menu.routes:
		var city_type := str(city_route["city_type"])
		city_type_counts[city_type] = int(city_type_counts.get(city_type, 0)) + 1
	for city_type in ["military", "trade", "farming", "production"]:
		if int(city_type_counts.get(city_type, 0)) != 2:
			push_error("Generated routes must include two cities of each type")
			get_tree().quit(1)
			return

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

	var revealed_route: Dictionary = menu.routes[0]
	revealed_route["revealed"] = true
	revealed_route["active"] = true
	menu.selected_route_id = str(revealed_route["id"])
	menu._refresh_ui()
	var route_row: Button = menu.route_buttons[str(revealed_route["id"])]
	if route_row.text.contains("+") or menu.selected_details.text.contains("еды") \
			or menu.convoy_status_label.text.contains("через"):
		push_error("The supply menu must not forecast cargo or arrival times")
		get_tree().quit(1)
		return

	var food_before := float(game.resources["food"])
	var gold_before := int(game.resources["gold"])
	menu._deliver_supplies({"city_type": "trade", "name": "Торговый"})
	var trade_food := float(game.resources["food"]) - food_before
	var trade_gold := int(game.resources["gold"]) - gold_before
	if trade_food < 12.0 or trade_food > 25.0 or trade_gold < 70 or trade_gold > 110:
		push_error("Trade cities must send little food and much gold")
		get_tree().quit(1)
		return

	food_before = float(game.resources["food"])
	menu._deliver_supplies({"city_type": "farming", "name": "Фермерский"})
	var farm_food := float(game.resources["food"]) - food_before
	if farm_food < 100.0 or farm_food > 180.0:
		push_error("Farming cities must send a large food shipment")
		get_tree().quit(1)
		return

	menu._deliver_supplies({"city_type": "production", "name": "Производственный"})
	for supply_type in ["arrows", "armor", "weapons"]:
		if int(game.supply_stocks[supply_type]) <= 0:
			push_error("Production cities must send arrows, armor, and weapons")
			get_tree().quit(1)
			return

	menu.reinforcement_timer = 0.0
	var non_military_route: Dictionary = {}
	var military_route: Dictionary = {}
	for city_route in menu.routes:
		city_route["active"] = false
		city_route["reinforcement_in_transit"] = false
		if str(city_route["city_type"]) == "military":
			military_route = city_route
		elif non_military_route.is_empty():
			non_military_route = city_route
	non_military_route["revealed"] = true
	non_military_route["active"] = true
	if str(non_military_route["city_type"]) == "military":
		push_error("Expected a non-military route for reinforcement source test")
		get_tree().quit(1)
		return
	menu._process(0.1)
	if bool(non_military_route["reinforcement_in_transit"]):
		push_error("Non-military cities must not send reinforcements")
		get_tree().quit(1)
		return

	military_route["revealed"] = true
	military_route["active"] = true
	menu.reinforcement_timer = 0.0
	menu._process(0.1)
	if not bool(military_route["reinforcement_in_transit"]):
		push_error("Military cities must dispatch reinforcements")
		get_tree().quit(1)
		return

	menu.free()
	game.free()
	print("Supply route city type tests passed")
	get_tree().quit(0)
