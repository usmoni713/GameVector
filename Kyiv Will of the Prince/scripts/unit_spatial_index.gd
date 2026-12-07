class_name UnitSpatialIndex
extends RefCounted

const CELL_SIZE := 128.0

var cells: Dictionary = {}


func clear() -> void:
	cells.clear()


func is_empty() -> bool:
	return cells.is_empty()


func rebuild(units: Array) -> void:
	cells.clear()
	for unit in units:
		if not is_instance_valid(unit) or not unit is BattleUnit \
				or unit.v2_dying >= 0.0:
			continue
		var cell := Vector2i(
				floori(unit.global_position.x / CELL_SIZE),
				floori(unit.global_position.y / CELL_SIZE))
		var cell_units: Array = cells.get(cell, [])
		cell_units.append(unit)
		cells[cell] = cell_units


func query_into(position: Vector2, radius: float, results: Array,
		faction: StringName = &"") -> void:
	results.clear()
	if radius < 0.0:
		return
	var min_cell := Vector2i(
			floori((position.x - radius) / CELL_SIZE),
			floori((position.y - radius) / CELL_SIZE))
	var max_cell := Vector2i(
			floori((position.x + radius) / CELL_SIZE),
			floori((position.y + radius) / CELL_SIZE))
	var radius_squared := radius * radius
	for cell_y in range(min_cell.y, max_cell.y + 1):
		for cell_x in range(min_cell.x, max_cell.x + 1):
			var cell_units: Variant = cells.get(Vector2i(cell_x, cell_y))
			if typeof(cell_units) != TYPE_ARRAY:
				continue
			for unit in cell_units:
				if not is_instance_valid(unit) or unit.v2_dying >= 0.0:
					continue
				if faction != &"" and unit.faction != faction:
					continue
				if position.distance_squared_to(unit.global_position) <= radius_squared:
					results.append(unit)
