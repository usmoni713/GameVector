@tool
class_name SupplyRoutesMenu
extends CanvasLayer

const PixelThemeScript = preload("res://scripts/pixel_art_theme.gd")
const WorldGeneratorScript = preload("res://scripts/supply_route_world.gd")
const RouteCityLabelScene = preload("res://scenes/ui/route_city_label.tscn")
const RouteDirectionButtonScene = preload("res://scenes/ui/route_direction_button.tscn")
const RouteListItemScene = preload("res://scenes/ui/route_list_item.tscn")
const RouteEmptyHintScene = preload("res://scenes/ui/route_empty_hint.tscn")
const ROUTE_POINT_COST := 1
const ROUTE_REACTIVATION_GOLD_COST := 25
const SUPPLY_INTERVAL_MIN := 70.0
const SUPPLY_INTERVAL_MAX := 115.0
const REINFORCEMENT_INTERVAL_MIN := 260.0
const REINFORCEMENT_INTERVAL_MAX := 390.0
const CASTLE_POSITION := Vector2(0.5, 0.5)
const ROUTE_COUNT := 8
const LEGACY_ROUTE_IDS := [
	"northvale", "grayhaven", "oakford", "stonewatch",
	"westmere", "rivergate", "sunfield"
]
const ROUTE_DIRECTIONS := [
	{"id": "north", "icon": "icon/arrow_up", "anchor": Vector2(0.5, 0.17)},
	{"id": "east", "icon": "icon/arrow_right", "anchor": Vector2(0.91, 0.5)},
	{"id": "south", "icon": "icon/arrow_down", "anchor": Vector2(0.5, 0.84)},
	{"id": "west", "icon": "icon/arrow_left", "anchor": Vector2(0.09, 0.5)}
]

var game
var routes: Array[Dictionary] = []
var trade_route_points := 0
var selected_route_id := ""
var pending_route_id := ""
var world_seed := 0
var world_data: Dictionary = {}
var previous_tree_paused := false
var theme: Theme
var map_panel: PanelContainer
var sidebar_panel: PanelContainer
var map_surface: Control
var map_view: SupplyRouteMapView
var city_marker_layer: Control
var direction_buttons: Dictionary = {}
var city_labels: Dictionary = {}
var route_buttons: Dictionary = {}
var route_list: VBoxContainer
var route_list_scroll: ScrollContainer
var route_count_label: Label
var route_points_label: Label
var selected_title: Label
var selected_details: Label
var action_button: Button
var status_label: Label
var gold_balance_label: Label
var food_balance_label: Label
var convoy_status_label: Label
var rng := RandomNumberGenerator.new()
var reinforcement_timer := 300.0


func _ready() -> void:
	if not Engine.is_editor_hint():
		return
	var preview_theme := PixelThemeScript.create_theme()
	var screen := get_node("Screen") as Control
	screen.theme = preview_theme
	var map_panel := get_node("Screen/OuterMargin/Layout/MapPanel") as PanelContainer
	map_panel.add_theme_stylebox_override("panel",
			PixelThemeScript.panel_style(&"ui", "panel/minimap_frame"))
	var sidebar_panel := get_node("Screen/OuterMargin/Layout/SidebarPanel") as PanelContainer
	sidebar_panel.add_theme_stylebox_override("panel",
			PixelThemeScript.panel_style(&"pause_trade", "pause/panel"))
	for panel_path in [
		"Screen/OuterMargin/Layout/SidebarPanel/SidebarMargin/Sidebar/SelectedPanel",
		"Screen/OuterMargin/Layout/SidebarPanel/SidebarMargin/Sidebar/ConvoyPanel"
	]:
		var panel := get_node(panel_path) as PanelContainer
		panel.add_theme_stylebox_override("panel",
				PixelThemeScript.panel_style(&"ui", "panel/inset"))
	for entry in [
		["Header/CloseButton", "pause_trade", "icon/close"],
		["Balances/GoldIcon", "icons", "icon/gold"],
		["Balances/FoodIcon", "icons", "icon/food"],
		["Legend/CastleLegend/CastleIcon", "icons", "icon/castle"],
		["Legend/RouteLegend/RouteIcon", "pause_trade", "route/h/0"]
	]:
		var node_path: String = "Screen/OuterMargin/Layout/SidebarPanel/SidebarMargin/Sidebar/" \
				+ str(entry[0])
		if entry[0] == "Header/CloseButton":
			var button := get_node(node_path) as Button
			if button.icon == null:
				button.icon = PixelThemeScript.frame_texture(StringName(entry[1]), entry[2])
		else:
			var icon := get_node(node_path) as TextureRect
			if icon.texture == null:
				icon.texture = PixelThemeScript.frame_texture(StringName(entry[1]), entry[2])


func setup(game_node) -> void:
	game = game_node
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 30
	visible = false
	rng.randomize()
	theme = PixelThemeScript.create_theme()
	_build_ui()
	rebuild_routes({})


func _build_ui() -> void:
	var screen := get_node("Screen") as Control
	screen.theme = theme
	screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	map_panel = get_node("Screen/OuterMargin/Layout/MapPanel") as PanelContainer
	map_panel.add_theme_stylebox_override("panel",
			PixelThemeScript.panel_style(&"ui", "panel/minimap_frame"))
	map_panel.custom_minimum_size = Vector2(480.0, 400.0)
	map_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_surface = get_node("Screen/OuterMargin/Layout/MapPanel/MapSurface") as Control
	map_view = get_node("Screen/OuterMargin/Layout/MapPanel/MapSurface/RouteMap") as SupplyRouteMapView
	map_view.setup(game, self)
	map_view.city_selected.connect(select_route)
	city_marker_layer = get_node(
			"Screen/OuterMargin/Layout/MapPanel/MapSurface/CityMarkerLayer") as Control
	sidebar_panel = get_node("Screen/OuterMargin/Layout/SidebarPanel") as PanelContainer
	sidebar_panel.add_theme_stylebox_override("panel",
			PixelThemeScript.panel_style(&"pause_trade", "pause/panel"))
	sidebar_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sidebar := get_node(
			"Screen/OuterMargin/Layout/SidebarPanel/SidebarMargin/Sidebar") as VBoxContainer
	var close_button := get_node(
			"Screen/OuterMargin/Layout/SidebarPanel/SidebarMargin/Sidebar/Header/CloseButton") as Button
	if close_button.icon == null:
		close_button.icon = PixelThemeScript.frame_texture(&"pause_trade", "icon/close")
	close_button.pressed.connect(close)
	gold_balance_label = get_node(
			"Screen/OuterMargin/Layout/SidebarPanel/SidebarMargin/Sidebar/Balances/GoldBalance") as Label
	food_balance_label = get_node(
			"Screen/OuterMargin/Layout/SidebarPanel/SidebarMargin/Sidebar/Balances/FoodBalance") as Label
	var gold_icon := get_node(
			"Screen/OuterMargin/Layout/SidebarPanel/SidebarMargin/Sidebar/Balances/GoldIcon") as TextureRect
	if gold_icon.texture == null:
		gold_icon.texture = PixelThemeScript.frame_texture(&"icons", "icon/gold")
	var food_icon := get_node(
			"Screen/OuterMargin/Layout/SidebarPanel/SidebarMargin/Sidebar/Balances/FoodIcon") as TextureRect
	if food_icon.texture == null:
		food_icon.texture = PixelThemeScript.frame_texture(&"icons", "icon/food")
	status_label = get_node(
			"Screen/OuterMargin/Layout/SidebarPanel/SidebarMargin/Sidebar/StatusLabel") as Label
	route_count_label = get_node(
			"Screen/OuterMargin/Layout/SidebarPanel/SidebarMargin/Sidebar/RouteCountLabel") as Label
	route_points_label = get_node(
			"Screen/OuterMargin/Layout/SidebarPanel/SidebarMargin/Sidebar/RoutePointsLabel") as Label
	route_list_scroll = get_node(
			"Screen/OuterMargin/Layout/SidebarPanel/SidebarMargin/Sidebar/RouteListScroll") as ScrollContainer
	route_list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	route_list = get_node(
			"Screen/OuterMargin/Layout/SidebarPanel/SidebarMargin/Sidebar/RouteListScroll/RouteList") as VBoxContainer
	route_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var selected_panel := get_node(
			"Screen/OuterMargin/Layout/SidebarPanel/SidebarMargin/Sidebar/SelectedPanel") as PanelContainer
	selected_panel.add_theme_stylebox_override("panel",
			PixelThemeScript.panel_style(&"ui", "panel/inset"))
	selected_title = get_node(
			"Screen/OuterMargin/Layout/SidebarPanel/SidebarMargin/Sidebar/SelectedPanel/SelectedMargin/SelectedLayout/SelectedTitle") as Label
	selected_details = get_node(
			"Screen/OuterMargin/Layout/SidebarPanel/SidebarMargin/Sidebar/SelectedPanel/SelectedMargin/SelectedLayout/SelectedDetails") as Label
	var convoy_panel := get_node(
			"Screen/OuterMargin/Layout/SidebarPanel/SidebarMargin/Sidebar/ConvoyPanel") as PanelContainer
	convoy_panel.add_theme_stylebox_override("panel",
			PixelThemeScript.panel_style(&"ui", "panel/inset"))
	convoy_status_label = get_node(
			"Screen/OuterMargin/Layout/SidebarPanel/SidebarMargin/Sidebar/ConvoyPanel/ConvoyLayout/ConvoyRow/ConvoyStatusLabel") as Label
	var castle_icon := get_node(
			"Screen/OuterMargin/Layout/SidebarPanel/SidebarMargin/Sidebar/Legend/CastleLegend/CastleIcon") as TextureRect
	if castle_icon.texture == null:
		castle_icon.texture = PixelThemeScript.frame_texture(&"icons", "icon/castle")
	var route_icon := get_node(
			"Screen/OuterMargin/Layout/SidebarPanel/SidebarMargin/Sidebar/Legend/RouteLegend/RouteIcon") as TextureRect
	if route_icon.texture == null:
		route_icon.texture = PixelThemeScript.frame_texture(&"pause_trade", "route/h/0")
	action_button = get_node(
			"Screen/OuterMargin/Layout/SidebarPanel/SidebarMargin/Sidebar/ActionButton") as Button
	action_button.pressed.connect(_confirm_selection)

	map_surface.resized.connect(_layout_map_overlays)
	_refresh_ui()
	get_viewport().size_changed.connect(_fit_to_viewport)
	_fit_to_viewport()


func _fit_to_viewport() -> void:
	if sidebar_panel == null:
		return
	var viewport_size := get_viewport().get_visible_rect().size
	var sidebar_width := clampf(viewport_size.x * 0.24, 268.0, 320.0)
	sidebar_panel.custom_minimum_size.x = sidebar_width
	map_panel.custom_minimum_size = Vector2(
			maxf(480.0, viewport_size.x - sidebar_width - 44.0),
			maxf(400.0, viewport_size.y - 12.0))
	call_deferred("_layout_map_overlays")


func open() -> void:
	if visible:
		return
	Sfx.play("ui_open_panel")
	if game.council != null and game.council.visible:
		game.council.close()
	previous_tree_paused = get_tree().paused
	visible = true
	get_tree().paused = true
	_refresh_ui()
	map_view.queue_redraw()


func close() -> void:
	if not visible:
		return
	Sfx.play("ui_close_panel")
	visible = false
	get_tree().paused = previous_tree_paused


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func _unhandled_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.is_action_pressed("game_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if game == null or get_tree().paused or bool(game.get("paused")):
		return
	var changed := false
	var active_routes: Array[Dictionary] = []
	for route in routes:
		if not bool(route["revealed"]):
			continue
		if bool(route["active"]):
			active_routes.append(route)
			if not bool(route["supply_in_transit"]):
				route["supply_timer"] = maxf(0.0, float(route["supply_timer"]) - delta)
				if float(route["supply_timer"]) <= 0.0:
					_start_supply_convoy(route)
					changed = true
		if bool(route["supply_in_transit"]):
			route["supply_elapsed"] = float(route["supply_elapsed"]) + delta
			if float(route["supply_elapsed"]) >= float(route["supply_duration"]):
				_deliver_supplies(route)
				changed = true
		if bool(route["reinforcement_in_transit"]):
			route["reinforcement_elapsed"] = \
					float(route["reinforcement_elapsed"]) + delta
			if float(route["reinforcement_elapsed"]) \
					>= float(route["reinforcement_duration"]):
				_deliver_reinforcements(route)
				changed = true
	if not active_routes.is_empty():
		reinforcement_timer = maxf(0.0, reinforcement_timer - delta)
		if reinforcement_timer <= 0.0:
			var source: Dictionary = active_routes[
					rng.randi_range(0, active_routes.size() - 1)]
			_start_reinforcement_convoy(source)
			reinforcement_timer = rng.randf_range(
					REINFORCEMENT_INTERVAL_MIN, REINFORCEMENT_INTERVAL_MAX)
			changed = true
	_refresh_tracking_display()
	if changed:
		_refresh_ui()
	if visible:
		map_view.queue_redraw()


func rebuild_routes(saved_routes: Dictionary) -> void:
	var saved_data: Dictionary = saved_routes
	trade_route_points = maxi(0, int(saved_routes.get("trade_route_points", 0)))
	if saved_routes.has("routes") \
			and typeof(saved_routes["routes"]) == TYPE_DICTIONARY:
		saved_data = saved_routes["routes"]
	world_seed = int(saved_routes.get("world_seed", _default_world_seed()))
	if world_seed == 0:
		world_seed = 1
	world_data = WorldGeneratorScript.generate(world_seed, ROUTE_COUNT)
	routes.clear()
	reinforcement_timer = maxf(0.0, float(saved_routes.get(
			"reinforcement_timer", rng.randf_range(
					REINFORCEMENT_INTERVAL_MIN, REINFORCEMENT_INTERVAL_MAX))))
	var generated_routes: Array = world_data.get("routes", [])
	for index in range(generated_routes.size()):
		var route: Dictionary = generated_routes[index].duplicate(true)
		var route_id := str(route["id"])
		var saved_value: Variant = saved_data.get(route_id, {})
		if typeof(saved_value) != TYPE_DICTIONARY or saved_value.is_empty():
			if index < LEGACY_ROUTE_IDS.size():
				saved_value = saved_data.get(LEGACY_ROUTE_IDS[index], {})
		var saved: Dictionary = saved_value \
				if typeof(saved_value) == TYPE_DICTIONARY else {}
		var was_active := bool(saved.get("active", false))
		route["revealed"] = bool(saved.get("revealed", was_active))
		route["active"] = was_active
		route["supply_timer"] = maxf(0.0, float(saved.get("supply_timer",
				rng.randf_range(SUPPLY_INTERVAL_MIN, SUPPLY_INTERVAL_MAX))))
		route["supply_elapsed"] = maxf(0.0, float(saved.get("supply_elapsed", 0.0)))
		route["supply_duration"] = maxf(1.0, float(saved.get("supply_duration", 30.0)))
		route["supply_in_transit"] = bool(saved.get("supply_in_transit", false))
		route["reinforcement_elapsed"] = maxf(
				0.0, float(saved.get("reinforcement_elapsed", 0.0)))
		route["reinforcement_duration"] = maxf(
				1.0, float(saved.get("reinforcement_duration", 40.0)))
		route["reinforcement_in_transit"] = bool(
				saved.get("reinforcement_in_transit", false))
		routes.append(route)
	if routes.is_empty():
		selected_route_id = ""
		pending_route_id = ""
	else:
		var selected_exists := false
		for route in routes:
			if bool(route["revealed"]) and str(route["id"]) == selected_route_id:
				selected_exists = true
				break
		if not selected_exists:
			selected_route_id = ""
			pending_route_id = ""
			for route in routes:
				if bool(route["revealed"]):
					selected_route_id = str(route["id"])
					break
	if map_view != null:
		map_view.set_world(world_data)
	_refresh_city_markers()
	_refresh_tracking_display()
	_refresh_ui()
	if map_view != null:
		map_view.queue_redraw()


func _default_world_seed() -> int:
	if game != null and game.world_map != null:
		return int(game.world_map.seed_value) ^ 7919
	return rng.randi()


func _refresh_city_markers() -> void:
	if city_marker_layer == null:
		return
	for child in city_marker_layer.get_children():
		child.queue_free()
	direction_buttons.clear()
	city_labels.clear()
	for route in routes:
		var route_id := str(route["id"])
		var city_label := RouteCityLabelScene.instantiate() as Label
		city_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0))
		city_label.add_theme_constant_override("shadow_offset_x", 1)
		city_label.add_theme_constant_override("shadow_offset_y", 1)
		city_marker_layer.add_child(city_label)
		city_labels[route_id] = city_label

	for direction in ROUTE_DIRECTIONS:
		var direction_id := str(direction["id"])
		var button := RouteDirectionButtonScene.instantiate() as Button
		button.size = button.custom_minimum_size
		button.tooltip_text = "Выбрать путь на %s" % _direction_name(direction_id)
		button.pressed.connect(_open_route_direction.bind(direction_id))
		city_marker_layer.add_child(button)
		var arrow_icon := button.get_node("ArrowIcon") as TextureRect
		arrow_icon.texture = PixelThemeScript.frame_texture(
				&"icons", str(direction["icon"]))
		arrow_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		direction_buttons[direction_id] = button
	_layout_map_overlays()


func _layout_map_overlays() -> void:
	if map_surface == null or city_marker_layer == null:
		return
	var map_size := map_surface.size
	if map_size.x <= 0.0 or map_size.y <= 0.0:
		return
	var map_inset := Vector2(8.0, 8.0)
	var map_extent := map_size - map_inset * 2.0
	var castle := map_inset + CASTLE_POSITION * map_extent
	for route in routes:
		var route_id := str(route["id"])
		if not city_labels.has(route_id):
			continue
		var city_position: Vector2 = route["position"]
		var city := map_inset + city_position * map_extent
		var city_label: Label = city_labels[route_id]
		city_label.text = str(route["name"]) if bool(route["revealed"]) else ""
		city_label.visible = bool(route["revealed"])
		city_label.position = city + Vector2(-70.0, 16.0)
	for direction in ROUTE_DIRECTIONS:
		var direction_id := str(direction["id"])
		if not direction_buttons.has(direction_id):
			continue
		var button: Button = direction_buttons[direction_id]
		var anchor: Vector2 = direction["anchor"]
		var center := map_inset + anchor * map_extent
		button.position = center - button.size * 0.5


func _direction_name(direction_id: String) -> String:
	match direction_id:
		"north":
			return "север"
		"east":
			return "восток"
		"south":
			return "юг"
		"west":
			return "запад"
	return direction_id


func _route_direction_for(route: Dictionary) -> String:
	var city_position: Vector2 = route["position"]
	var offset := city_position - CASTLE_POSITION
	if absf(offset.x) >= absf(offset.y):
		return "east" if offset.x >= 0.0 else "west"
	return "south" if offset.y >= 0.0 else "north"


func _next_route_in_direction(direction_id: String) -> Dictionary:
	var best_hidden: Dictionary = {}
	var best_paused: Dictionary = {}
	var hidden_distance := INF
	var paused_distance := INF
	for route in routes:
		if _route_direction_for(route) != direction_id:
			continue
		var distance: float = CASTLE_POSITION.distance_to(route["position"])
		if not bool(route["revealed"]) and distance < hidden_distance:
			hidden_distance = distance
			best_hidden = route
		elif bool(route["revealed"]) and not bool(route["active"]) \
				and distance < paused_distance:
			paused_distance = distance
			best_paused = route
	return best_hidden if not best_hidden.is_empty() else best_paused


func _open_route_direction(direction_id: String) -> void:
	var target := _next_route_in_direction(direction_id)
	if target.is_empty():
		status_label.text = "Все замки в этом направлении уже открыты."
		return
	if bool(target["revealed"]):
		pending_route_id = ""
		selected_route_id = str(target["id"])
		status_label.text = "Выбран путь до %s." % target["name"]
	else:
		pending_route_id = str(target["id"])
		selected_route_id = ""
		status_label.text = "Направление выбрано. Подтвердите открытие пути."
	_refresh_ui()
	map_view.queue_redraw()


func _confirm_selection() -> void:
	var pending := _route_by_id(pending_route_id)
	if not pending.is_empty() and not bool(pending["revealed"]):
		_activate_route(pending)
		return
	_toggle_selected_route()


func _activate_route(route: Dictionary) -> void:
	var was_revealed := bool(route["revealed"])
	if was_revealed:
		if int(game.resources["gold"]) < ROUTE_REACTIVATION_GOLD_COST:
			status_label.text = "Для возобновления пути нужно %d золота." \
					% ROUTE_REACTIVATION_GOLD_COST
			_refresh_ui()
			return
		game.resources["gold"] = int(game.resources["gold"]) \
				- ROUTE_REACTIVATION_GOLD_COST
	else:
		if trade_route_points < ROUTE_POINT_COST:
			status_label.text = "Для открытия пути нужно %d очко торговых путей." \
					% ROUTE_POINT_COST
			_refresh_ui()
			return
		trade_route_points -= ROUTE_POINT_COST
	route["revealed"] = true
	route["active"] = true
	route["supply_timer"] = rng.randf_range(SUPPLY_INTERVAL_MIN, SUPPLY_INTERVAL_MAX)
	selected_route_id = str(route["id"])
	pending_route_id = ""
	status_label.text = "Торговый путь до %s открыт." % route["name"] \
			if not was_revealed else "Торговля с %s возобновлена." % route["name"]
	if game.hud != null:
		game.hud.add_warning("Торговый путь открыт: %s." % route["name"])
	game.update_ui()
	_refresh_city_markers()
	_refresh_ui()
	map_view.queue_redraw()


func on_wave_cleared() -> void:
	trade_route_points += 1
	if game.hud != null:
		game.hud.add_warning("За отражённую волну: +1 очко торговых путей.")
	_refresh_ui()


func reset_routes() -> void:
	selected_route_id = ""
	pending_route_id = ""
	rebuild_routes({})


func get_save_data() -> Dictionary:
	var saved: Dictionary = {}
	for route in routes:
		saved[str(route["id"])] = {
			"revealed": bool(route["revealed"]),
			"active": bool(route["active"]),
			"supply_timer": float(route["supply_timer"]),
			"supply_elapsed": float(route["supply_elapsed"]),
			"supply_duration": float(route["supply_duration"]),
			"supply_in_transit": bool(route["supply_in_transit"]),
			"reinforcement_elapsed": float(route["reinforcement_elapsed"]),
			"reinforcement_duration": float(route["reinforcement_duration"]),
			"reinforcement_in_transit": bool(route["reinforcement_in_transit"])
		}
	return {
		"world_seed": world_seed,
		"trade_route_points": trade_route_points,
		"routes": saved,
		"reinforcement_timer": reinforcement_timer
	}


func select_route(route_id: String) -> void:
	var route := _route_by_id(route_id)
	if route.is_empty():
		return
	if bool(route["revealed"]):
		selected_route_id = route_id
		pending_route_id = ""
	else:
		selected_route_id = ""
		pending_route_id = route_id
	_refresh_ui()
	map_view.queue_redraw()


func _toggle_selected_route() -> void:
	var route := _route_by_id(selected_route_id)
	if route.is_empty():
		return
	if bool(route["active"]):
		route["active"] = false
		status_label.text = "Торговля с %s приостановлена." % route["name"]
	else:
		_activate_route(route)
		return
	game.update_ui()
	_refresh_ui()
	map_view.queue_redraw()


func _start_supply_convoy(route: Dictionary) -> void:
	route["supply_in_transit"] = true
	route["supply_elapsed"] = 0.0
	route["supply_duration"] = rng.randf_range(24.0, 38.0)
	route["supply_timer"] = rng.randf_range(SUPPLY_INTERVAL_MIN, SUPPLY_INTERVAL_MAX)
	status_label.text = "Обоз с припасами вышел из %s." % route["name"]
	if game.hud != null:
		game.hud.add_warning("Обоз из %s направляется к замку." % route["name"])


func _start_reinforcement_convoy(route: Dictionary) -> void:
	route["reinforcement_in_transit"] = true
	route["reinforcement_elapsed"] = 0.0
	route["reinforcement_duration"] = rng.randf_range(32.0, 50.0)
	status_label.text = "Военная помощь из %s в пути к замку." % route["name"]
	if game.hud != null:
		game.hud.add_warning("Из %s вышло редкое военное подкрепление." % route["name"])


func _deliver_supplies(route: Dictionary) -> void:
	route["supply_in_transit"] = false
	route["supply_elapsed"] = 0.0
	var food_amount := int(route["food"])
	game.resources["food"] = float(game.resources["food"]) + float(food_amount)
	var bonus_text := ""
	if rng.randf() < 0.2:
		var bonus_types: Array[String] = ["arrows", "armor", "weapons"]
		var bonus_type := bonus_types[rng.randi_range(0, bonus_types.size() - 1)]
		game.supply_stocks[bonus_type] = int(game.supply_stocks[bonus_type]) + 1
		bonus_text = " и 1 ед. военных припасов"
	if game.hud != null:
		game.hud.add_warning("Припасы из %s: +%d еды%s" % [
			route["name"], food_amount, bonus_text])
	game.update_ui()
	status_label.text = "Поставка из %s прибыла: +%d еды%s." % [
		route["name"], food_amount, bonus_text]


func _deliver_reinforcements(route: Dictionary) -> void:
	route["reinforcement_in_transit"] = false
	route["reinforcement_elapsed"] = 0.0
	var kinds: Array[String] = ["shield", "archer", "pikeman"]
	var kind := kinds[rng.randi_range(0, kinds.size() - 1)]
	var count := rng.randi_range(4, 7)
	var payload := {
		"units": [{"kind": kind, "count": count}],
		"supplies": []
	}
	game.on_reinforcement_arrived(payload, str(route["name"]))
	status_label.text = "Подкрепление из %s прибыло: %d бойцов." % [route["name"], count]


func _route_by_id(route_id: String) -> Dictionary:
	if route_id.is_empty():
		return {}
	for route in routes:
		if str(route["id"]) == route_id:
			return route
	return {}


func _selected_route() -> Dictionary:
	var route := _route_by_id(selected_route_id)
	return route if not route.is_empty() and bool(route["revealed"]) else {}


func _refresh_tracking_display() -> void:
	if convoy_status_label == null:
		return
	var lines: Array[String] = []
	var active_count := 0
	var reinforcement_in_transit := false
	for route in routes:
		if not bool(route["revealed"]):
			continue
		var route_active := bool(route["active"])
		var supply_in_transit := bool(route["supply_in_transit"])
		var war_in_transit := bool(route["reinforcement_in_transit"])
		if route_active:
			active_count += 1
		if not route_active and not supply_in_transit and not war_in_transit:
			continue
		if supply_in_transit:
			lines.append("Обоз: %dс" % [
				_seconds_remaining(route, "supply_elapsed", "supply_duration")])
		elif route_active and lines.size() < 2:
			lines.append("Поставка: %dс" % ceili(float(route["supply_timer"])))
		if war_in_transit:
			reinforcement_in_transit = true
			lines.append("Подкрепление: %dс" % _seconds_remaining(
					route, "reinforcement_elapsed", "reinforcement_duration"))
		if lines.size() >= 2:
			break
	if active_count > 0 and not reinforcement_in_transit and lines.size() < 2:
		lines.append("Помощь: ~%dс" % ceili(reinforcement_timer))
	convoy_status_label.text = "\n".join(lines) if not lines.is_empty() \
			else "Нет обозов"


func _seconds_remaining(route: Dictionary, elapsed_key: String,
		duration_key: String) -> int:
	return maxi(0, ceili(float(route[duration_key]) - float(route[elapsed_key])))


func _refresh_ui() -> void:
	if gold_balance_label == null:
		return
	gold_balance_label.text = str(int(game.resources["gold"]))
	food_balance_label.text = str(int(game.resources["food"]))
	var revealed_count := 0
	for route in routes:
		if bool(route["revealed"]):
			revealed_count += 1
	route_count_label.text = "ОТКРЫТЫЕ ПУТИ · %d/%d" % [revealed_count, routes.size()]
	route_points_label.text = "ОЧКИ ТОРГОВЫХ ПУТЕЙ · %d" % trade_route_points
	_refresh_route_list()

	for direction in ROUTE_DIRECTIONS:
		var direction_id := str(direction["id"])
		if not direction_buttons.has(direction_id):
			continue
		var target := _next_route_in_direction(direction_id)
		var button: Button = direction_buttons[direction_id]
		button.disabled = target.is_empty()
		button.tooltip_text = "Выбрать путь на %s" % _direction_name(direction_id) \
				if not target.is_empty() else "Все пути в этом направлении открыты"

	var pending := _route_by_id(pending_route_id)
	var selected := _selected_route()
	if not pending.is_empty() and not bool(pending["revealed"]):
		selected_title.text = "НЕИЗВЕСТНЫЙ ЗАМОК"
		selected_details.text = "Направление: %s\nНовый путь стоит %d очко торговых путей." % [
			_direction_name(_route_direction_for(pending)), ROUTE_POINT_COST]
		action_button.text = "ПОСТРОИТЬ · %d" % ROUTE_POINT_COST
		action_button.disabled = trade_route_points < ROUTE_POINT_COST
	elif not selected.is_empty():
		selected_title.text = str(selected["name"])
		selected_details.text = "%d дн. пути · до %d еды за обоз" % [
			int(selected["days"]), int(selected["food"])]
		if bool(selected["active"]):
			var supply_state := "Следующий обоз через %dс" \
					% ceili(float(selected["supply_timer"]))
			if bool(selected["supply_in_transit"]):
				supply_state = "Обоз у замка через %dс" % _seconds_remaining(
						selected, "supply_elapsed", "supply_duration")
			selected_details.text += "\n%s" % supply_state
			action_button.text = "ПРИОСТАНОВИТЬ ПУТЬ"
			action_button.disabled = false
		else:
			selected_details.text += "\nПуть приостановлен"
			action_button.text = "ВОЗОБНОВИТЬ · %d" % ROUTE_REACTIVATION_GOLD_COST
			action_button.disabled = int(game.resources["gold"]) \
					< ROUTE_REACTIVATION_GOLD_COST
	else:
		selected_title.text = "ВЫБЕРИТЕ НАПРАВЛЕНИЕ"
		selected_details.text = "Нажмите стрелку или знак «?» на карте, затем подтвердите путь."
		action_button.text = "ПОДТВЕРДИТЬ"
		action_button.disabled = true
	_refresh_tracking_display()


func _refresh_route_list() -> void:
	if route_list == null:
		return
	for child in route_list.get_children():
		child.queue_free()
	route_buttons.clear()
	var visible_routes := 0
	for route in routes:
		if not bool(route["revealed"]):
			continue
		visible_routes += 1
		var route_id := str(route["id"])
		var row := RouteListItemScene.instantiate() as Button
		row.button_pressed = route_id == selected_route_id
		row.icon = PixelThemeScript.frame_texture(&"icons", "icon/castle")
		row.text = "%s\n%d дн. пути   +%d еды" % [
			route["name"], int(route["days"]), int(route["food"])]
		row.add_theme_font_size_override("font_size", 13)
		row.pressed.connect(select_route.bind(route_id))
		route_list.add_child(row)
		route_buttons[route_id] = row
	if visible_routes == 0:
		var empty_label := RouteEmptyHintScene.instantiate() as Label
		route_list.add_child(empty_label)
