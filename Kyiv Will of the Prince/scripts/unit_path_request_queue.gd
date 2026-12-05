class_name UnitPathRequestQueue
extends RefCounted

const COMPACT_THRESHOLD := 64

var pending_ids: Array[int] = []
var pending_units: Dictionary = {}
var head := 0


func is_queued(unit: BattleUnit) -> bool:
	if not is_instance_valid(unit):
		return false
	return pending_units.has(unit.get_instance_id())


func queue(unit: BattleUnit) -> bool:
	if not is_instance_valid(unit) or not unit.path_request_pending:
		return false
	var unit_id := unit.get_instance_id()
	if pending_units.has(unit_id):
		return false
	pending_units[unit_id] = unit
	pending_ids.append(unit_id)
	return true


func forget(unit: BattleUnit) -> void:
	if not is_instance_valid(unit):
		return
	pending_units.erase(unit.get_instance_id())


func clear() -> void:
	pending_ids.clear()
	pending_units.clear()
	head = 0


func process(limit: int) -> void:
	var handled := 0
	while head < pending_ids.size() and handled < limit:
		var unit_id := pending_ids[head]
		head += 1
		handled += 1
		var unit := pending_units.get(unit_id) as BattleUnit
		pending_units.erase(unit_id)
		if not is_instance_valid(unit) or not unit.path_request_pending:
			continue
		unit.resolve_path_request()
	if head >= pending_ids.size():
		clear()
	elif head >= COMPACT_THRESHOLD:
		var pending: Array[int] = []
		for index in range(head, pending_ids.size()):
			pending.append(pending_ids[index])
		pending_ids = pending
		head = 0
