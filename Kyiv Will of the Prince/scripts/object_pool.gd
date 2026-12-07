class_name ObjectPool
extends RefCounted

var capacity := 0
var ready := false
var items: Array = []


func configure(p_capacity: int) -> void:
	capacity = maxi(0, p_capacity)
	if items.size() > capacity:
		items.resize(capacity)


func acquire() -> Variant:
	while not items.is_empty():
		var item: Variant = items.pop_back()
		if is_instance_valid(item):
			return item
	return null


func recycle(item: Variant) -> bool:
	if not is_instance_valid(item):
		return false
	if items.size() >= capacity:
		return false
	items.append(item)
	return true


func size() -> int:
	return items.size()


func is_empty() -> bool:
	return items.is_empty()


func clear() -> void:
	items.clear()
