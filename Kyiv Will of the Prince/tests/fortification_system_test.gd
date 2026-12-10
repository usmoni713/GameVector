extends SceneTree

const FortificationSystem = preload("res://scripts/worldgen/fortification_system.gd")
const TEST_SEED := 62026


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var map := WorldMap.new()
	map.generate(144, 102, TEST_SEED)
	if not _geometry_is_straight_and_towers_are_centered(map):
		push_error("Fortification geometry or tower hierarchy is invalid")
		quit(1)
		return

	var resources := {"wood": 1000, "stone": 1000, "gold": 1000}
	var poor_resources := {"wood": 0, "stone": 0, "gold": 0}
	if FortificationSystem.upgrade_to_stone(map, poor_resources) \
			or poor_resources != {"wood": 0, "stone": 0, "gold": 0}:
		push_error("Unaffordable upgrade modified resources")
		quit(1)
		return
	for structure: Dictionary in map.wall_segments + map.towers \
			+ map.fortification_gatehouses:
		if int(structure.get("material_tier", -1)) \
				!= FortificationSystem.MaterialTier.WOOD:
			push_error("Generated fortifications are not consistently wooden")
			quit(1)
			return
	var selectable_segment: Dictionary = map.wall_segments[0]
	var selectable_point: Vector2 = (
			selectable_segment["start"] + selectable_segment["finish"]) * 0.5
	if map.wall_segment_index_at(selectable_point) \
			!= int(selectable_segment["edge_index"]):
		push_error("Wall segment selection did not identify its edge")
		quit(1)
		return
	var original_segments: Array = map.wall_segments.duplicate(true)
	if not FortificationSystem.upgrade_to_stone(map, resources):
		push_error("Funded wooden fortification could not be upgraded")
		quit(1)
		return
	if resources != {"wood": 880, "stone": 920, "gold": 940} \
			or map.fortification_level != FortificationSystem.STONE_LEVEL \
			or not _geometry_was_preserved(original_segments, map.wall_segments):
		push_error("Upgrade did not debit resources, raise level, or preserve geometry")
		quit(1)
		return
	for structure: Dictionary in map.wall_segments + map.towers \
			+ map.fortification_gatehouses:
		if int(structure.get("material_tier", -1)) \
				!= FortificationSystem.MaterialTier.STONE:
			push_error("Fortification upgrade left mixed material tiers")
			quit(1)
			return
	var no_upgrade_resources := resources.duplicate(true)
	if FortificationSystem.upgrade_to_stone(map, resources) \
			or resources != no_upgrade_resources:
		push_error("A completed upgrade was charged twice")
		quit(1)
		return

	var built_edge := -1
	for edge_index in map.castle_wall_vertices().size():
		if FortificationSystem.build_gatehouse(map, edge_index, resources):
			built_edge = edge_index
			break
	if built_edge < 0 or map.fortification_gatehouses.size() != 2:
		push_error("No clear wall section accepted a recessed gatehouse")
		quit(1)
		return
	var gatehouse: Dictionary = map.fortification_gatehouses.back()
	if int(gatehouse["level"]) != FortificationSystem.STONE_LEVEL \
			or gatehouse["outer_cells"].is_empty() \
			or gatehouse["inner_cells"].is_empty():
		push_error("The gatehouse did not inherit the stone upgrade or create openings")
		quit(1)
		return
	for cell: Vector2i in gatehouse["outer_cells"] + gatehouse["inner_cells"]:
		if map.get_tile(cell.x, cell.y) != WorldMap.Tile.GATE \
				or not map.is_cell_passable(cell):
			push_error("Gate cells are not represented in navigation")
			quit(1)
			return
	var gate_entry: Vector2 = gatehouse["outer_center"] \
			- gatehouse["inward"] * WorldMap.TILE_SIZE
	var gate_exit: Vector2 = gatehouse["inner_center"] \
			+ gatehouse["inward"] * WorldMap.TILE_SIZE
	if map.find_path_world(gate_entry, gate_exit, true).is_empty():
		push_error("The open barbican tunnel is not traversable")
		quit(1)
		return
	FortificationSystem.set_gates_open(map, false)
	for gate: Dictionary in map.fortification_gatehouses:
		if bool(gate["open"]):
			push_error("Closing the gates did not update every gatehouse")
			quit(1)
			return
	for cell: Vector2i in gatehouse["outer_cells"] + gatehouse["inner_cells"]:
		if map.is_cell_passable(cell, false):
			push_error("Closed gate cells remained passable")
			quit(1)
			return
	if not map.find_path_world(gate_entry, gate_exit, false).is_empty():
		push_error("A closed barbican tunnel remained traversable")
		quit(1)
		return
	var restored_map := WorldMap.new()
	restored_map.generate(144, 102, TEST_SEED)
	FortificationSystem.restore_state(restored_map,
			FortificationSystem.save_state(map))
	if restored_map.fortification_level != map.fortification_level \
			or restored_map.fortification_gatehouses.size() \
					!= map.fortification_gatehouses.size():
		push_error("Fortification upgrade and gatehouse were not save-compatible")
		quit(1)
		return
	for structure: Dictionary in restored_map.wall_segments + restored_map.towers \
			+ restored_map.fortification_gatehouses:
		if int(structure.get("material_tier", -1)) \
				!= FortificationSystem.MaterialTier.STONE:
			push_error("Restored fortifications have mixed material tiers")
			quit(1)
			return
	print("Fortification system tests passed")
	quit(0)


func _geometry_is_straight_and_towers_are_centered(map: WorldMap) -> bool:
	var vertices := map.castle_wall_vertices()
	if map.wall_segments.is_empty() or map.fortification_gatehouses.size() != 1:
		print("Fortification diagnostic: segments=%d gatehouses=%d" % [
				map.wall_segments.size(), map.fortification_gatehouses.size()])
		return false
	var tower_wall_ratio := FortificationSystem.ROUND_TOWER_DIAMETER \
			/ FortificationSystem.WALL_THICKNESS
	if map.fortification_level != FortificationSystem.WOOD_LEVEL \
			or FortificationSystem.GATEHOUSE_DEPTH_CELLS != 2 \
			or tower_wall_ratio < 1.5 or tower_wall_ratio > 1.8:
		print("Fortification diagnostic: level=%d depth=%d ratio=%.3f" % [
				map.fortification_level, FortificationSystem.GATEHOUSE_DEPTH_CELLS,
				tower_wall_ratio])
		return false
	for vertex in vertices:
		var found_round_tower := false
		for tower: Dictionary in map.towers:
			if tower.get("cell", Vector2i(-1, -1)) == vertex \
					and str(tower.get("kind", "")) == "round_wood":
				found_round_tower = true
				break
		if not found_round_tower:
			print("Fortification diagnostic: missing corner round tower at %s" % str(vertex))
			return false
	var gate_support_count := 0
	for tower: Dictionary in map.towers:
		if bool(tower.get("gate_support", false)) \
				and str(tower.get("kind", "")).begins_with("square"):
			gate_support_count += 1
	if gate_support_count != 2:
		print("Fortification diagnostic: gate support count=%d" % gate_support_count)
		return false
	var gatehouse: Dictionary = map.fortification_gatehouses[0]
	var passage_center: Vector2 = gatehouse["outer_center"].lerp(
			gatehouse["inner_center"], 0.5)
	var passage_tangent: Vector2 = gatehouse["tangent"]
	for lane: float in [-0.5, 0.5]:
		var road_cell := map.to_grid(
				passage_center + passage_tangent * lane * WorldMap.TILE_SIZE)
		if map.get_tile(road_cell.x, road_cell.y) != WorldMap.Tile.ROAD:
			print("Fortification diagnostic: missing passage road at %s tile=%d" % [
					str(road_cell), map.get_tile(road_cell.x, road_cell.y)])
			return false
	for segment: Dictionary in map.wall_segments:
		var edge_index := int(segment["edge_index"])
		var edge_start := map.to_world(vertices[edge_index])
		var edge_end := map.to_world(vertices[(edge_index + 1) % vertices.size()])
		var direction := (edge_end - edge_start).normalized()
		var start: Vector2 = segment["start"]
		var finish: Vector2 = segment["finish"]
		if str(segment.get("kind", "")) == "perimeter" \
				and (absf((start - edge_start).cross(direction)) > 0.01 \
						or absf((finish - edge_start).cross(direction)) > 0.01):
			print("Fortification diagnostic: segment off edge %d: %s -> %s" % [
					edge_index, str(start), str(finish)])
			return false
	for tower in map.towers:
		if str(tower.get("kind", "")) != "square_wood" \
				or bool(tower.get("gate_support", false)):
			continue
		var center: Vector2 = tower["world_position"]
		var edge_index := int(tower["edge_index"])
		var midpoint := map.to_world(vertices[edge_index]).lerp(
				map.to_world(vertices[(edge_index + 1) % vertices.size()]), 0.5)
		if center.distance_to(midpoint) > 0.01:
			print("Fortification diagnostic: square tower is not centered on edge %d" \
					% edge_index)
			return false
		var ends_at_tower := false
		for segment: Dictionary in map.wall_segments:
			if int(segment["edge_index"]) == int(tower["edge_index"]) \
					and (center.distance_to(segment["start"]) <= 0.01 \
							or center.distance_to(segment["finish"]) <= 0.01):
				ends_at_tower = true
				break
		if not ends_at_tower:
			print("Fortification diagnostic: square tower endpoint missing at %s edge=%d" % [
					str(center), int(tower["edge_index"])])
			return false
	return true


func _geometry_was_preserved(before: Array, after: Array) -> bool:
	if before.size() != after.size():
		return false
	for index in before.size():
		if before[index]["start"] != after[index]["start"] \
				or before[index]["finish"] != after[index]["finish"] \
				or float(after[index]["hp"]) <= float(before[index]["hp"]) \
				or float(after[index]["armor"]) <= float(before[index]["armor"]):
			return false
	return true
