extends SceneTree

const TownResidentScene = preload("res://scenes/units/town_resident.tscn")


func _initialize() -> void:
	var map := WorldMap.new()
	map.generate(108, 78, 1101)
	var walk_cells: Array[Vector2i] = []
	var bounds := map.castle_cell_bounds()
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var cell := Vector2i(x, y)
			if map.castle_contains_cell(cell) \
					and map.get_tile(x, y) in [WorldMap.Tile.COURTYARD, WorldMap.Tile.ROAD]:
				walk_cells.append(cell)
	var homes: Array[Dictionary] = []
	for building in map.buildings:
		if bool(building.get("residence", false)):
			homes.append(building)
	if walk_cells.is_empty() or homes.is_empty():
		push_error("Generated castle district has no resident routes or homes")
		quit(1)
		return

	var resident := TownResidentScene.instantiate() as TownResident
	var random := RandomNumberGenerator.new()
	random.seed = 919
	resident.setup(map, walk_cells, homes, "peasant_man", "a", random)
	resident._ready()
	if resident._sprite == null or resident._sprite.texture == null:
		push_error("Town resident atlas did not load (sprite: %s, atlas: %s, frames: %d)" % [
				str(resident._sprite), str(TownResident._atlas),
				TownResident._frames.size()])
		quit(1)
		return

	var home: Dictionary = homes[0]
	var door_cell: Vector2i = home["door_cell"]
	var nearest_cell := walk_cells[0]
	for cell in walk_cells:
		if cell.distance_squared_to(door_cell) < nearest_cell.distance_squared_to(door_cell):
			nearest_cell = cell
	resident.global_position = map.to_world(nearest_cell)
	var door_position := map.to_world(door_cell)
	if not resident._set_route(door_position, TownResident.ResidentState.GOING_HOME):
		push_error("Resident could not route to a castle home")
		quit(1)
		return
	for step in 1200:
		resident._process(0.1)
		if resident.state == TownResident.ResidentState.INSIDE:
			break
	if resident.state != TownResident.ResidentState.INSIDE or resident.visible:
		push_error("Resident did not enter the home and disappear")
		quit(1)
		return
	if resident._timer < 18.0 or resident._timer > 40.0:
		push_error("Resident home visit duration is outside the expected range")
		quit(1)
		return
	resident._process(resident._timer + 0.1)
	if resident.state != TownResident.ResidentState.IDLE or not resident.visible:
		push_error("Resident did not return to walking after resting")
		quit(1)
		return
	resident.free()
	print("Town resident home-visit test passed")
	quit(0)
