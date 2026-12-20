class_name SupplyConvoyManager
extends Node

signal warning(text: String)

const SupplyWagonScene = preload("res://scenes/units/supply_wagon.tscn")
const MAX_POOLED_WAGONS := 8

var game: Node2D
var director: AIDirector
var supply_config: Dictionary = {}
var active_wagons: Array[SupplyWagon] = []
var _wagon_pool: Array[SupplyWagon] = []
var _wave_active: bool = false
var _wagon_timer: float = 0.0


func setup(p_game: Node2D, p_director: AIDirector, p_config: Dictionary) -> void:
	game = p_game
	director = p_director
	supply_config = p_config.get("supply", {})


func start_wave() -> void:
	_wave_active = true
	_wagon_timer = float(supply_config.get("first_wagon_delay", 14.0))


func wave_cleared() -> void:
	_wave_active = false
	_wagon_timer = 0.0
	while not active_wagons.is_empty():
		_recycle_wagon(active_wagons.back())


func reset() -> void:
	wave_cleared()


func spawn_wagon() -> SupplyWagon:
	if game == null or not is_instance_valid(game):
		push_error("SupplyConvoyManager cannot spawn a wagon without a valid game node")
		return null
	var world_map := game.get("world_map") as WorldMap
	if world_map == null or world_map.gate_cells.is_empty():
		push_error("SupplyConvoyManager cannot spawn a wagon without castle gate data")
		return null
	var wagon := _acquire_wagon()
	if wagon.get_parent() == null:
		game.add_child(wagon)
	var route_start := _wagon_entry_point(world_map)
	wagon.global_position = route_start
	wagon.configure(
		game,
		_wagon_destination(world_map),
		float(_supply_value("wagon_food", 35.0)),
		float(_supply_value("wagon_hp", 140.0)),
		float(_supply_value("wagon_speed", 60.0))
	)
	active_wagons.append(wagon)
	warning.emit("🛒 Обоз с продовольствием идёт к замку!")
	return wagon


func get_wagons() -> Array[SupplyWagon]:
	return active_wagons


func get_wagon_route_points() -> Dictionary:
	if game == null or not is_instance_valid(game):
		push_error("SupplyConvoyManager cannot get route points without a valid game node")
		return {}
	var world_map := game.get("world_map") as WorldMap
	if world_map == null or world_map.gate_cells.is_empty():
		push_error("SupplyConvoyManager cannot get route points without castle gate data")
		return {}
	var gate_cell: Vector2i = world_map.gate_cells[0]
	var entry_cell := Vector2i(gate_cell.x, world_map.rows - 1)
	var destination_cell := gate_cell + Vector2i.DOWN
	return {
		"entry": world_map.to_world(entry_cell),
		"destination": world_map.to_world(destination_cell)
	}


func _process(delta: float) -> void:
	if not _wave_active or game == null or StringName(game.get("current_phase")) != &"siege":
		return
	if director != null and director.has_pending_wave_spawns():
		return
	_wagon_timer -= delta
	if _wagon_timer > 0.0:
		return
	spawn_wagon()
	var interval := float(supply_config.get("wagon_interval", 26.0))
	var jitter := float(supply_config.get("wagon_interval_jitter", 6.0))
	interval += randf_range(-jitter, jitter)
	var course_manager := game.get("course_manager") as PoliticalCourseManager
	if course_manager != null and course_manager.enabled:
		interval *= course_manager.get_modifier("wagon_interval_mult")
	_wagon_timer = maxf(4.0, interval)


func _acquire_wagon() -> SupplyWagon:
	while not _wagon_pool.is_empty():
		var wagon: SupplyWagon = _wagon_pool.pop_back()
		if is_instance_valid(wagon):
			return wagon
	var wagon := SupplyWagonScene.instantiate() as SupplyWagon
	wagon.arrived.connect(_on_wagon_arrived)
	wagon.destroyed.connect(_on_wagon_destroyed)
	return wagon


func _recycle_wagon(wagon: SupplyWagon) -> void:
	active_wagons.erase(wagon)
	if not is_instance_valid(wagon):
		return
	wagon.deactivate_for_pool()
	if _wagon_pool.size() >= MAX_POOLED_WAGONS:
		wagon.queue_free()
		return
	_wagon_pool.append(wagon)


func _on_wagon_arrived(wagon: SupplyWagon) -> void:
	if not is_instance_valid(wagon):
		return
	var cargo_food := wagon.cargo_food
	_recycle_wagon(wagon)
	if game != null and is_instance_valid(game):
		game.call("on_wagon_arrived", cargo_food)


func _on_wagon_destroyed(wagon: SupplyWagon) -> void:
	_recycle_wagon(wagon)
	warning.emit("🔥 Обоз перехвачен! Продовольствие потеряно.")


func _wagon_entry_point(world_map: WorldMap) -> Vector2:
	var gate_cell: Vector2i = world_map.gate_cells[0]
	return world_map.to_world(Vector2i(gate_cell.x, world_map.rows - 1))


func _wagon_destination(world_map: WorldMap) -> Vector2:
	var gate_cell: Vector2i = world_map.gate_cells[0]
	return world_map.to_world(gate_cell + Vector2i.DOWN)


func _supply_value(key: String, fallback: float) -> float:
	return float(supply_config.get(key, fallback))
