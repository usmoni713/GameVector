class_name DevMenuGallery
extends CanvasLayer
## DEV-ГАЛЕРЕЯ МЕНЮ: режимы просмотра и правки всех меню игры поверх 2D-сцены.
## Все меню игры строятся кодом и в редакторе не видны — этот режим показывает их
## прямо в игре, позволяет перетаскивать мышкой и выдаёт готовый код позиций.
##
## Клавиши (работают, когда галерея включена; сама галерея ставит игру на паузу):
##   U   — «все меню сразу» / выключить
##   I   — показать меню по одному (каждое нажатие — следующее)
##   P   — вывести готовый код позиций (консоль редактора + буфер обмена)
##   ЛКМ — перетащить свободную панель (у тех, что «таскается»)
##   Esc — выйти из режима (всё вернуть как было)
## Позиции после перетаскивания НЕ сохраняются сами: нажми P и перенеси код.

## Один пункт галереи:
##   name — подпись, node — узел меню (Control/Node2D/CanvasLayer),
##   draggable — можно ли таскать мышкой, code — имя свойства для печати кода,
##   solo_only — показывать только в режиме «по одному» (для полноэкранных),
##   show/hide — необязательные колбэки вместо простого visible (для совета).
var entries: Array = []
## Ставить ли игру на паузу в режиме галереи (в сцене игры — да, в меню — нет).
var pause_tree := true

var active := false
var mode_all := true
var solo_index := 0
var snapshot: Array = []  # [{node, visible, position}] — что вернуть на выходе
var labels: Array = []
var header: Label
var toast: Label
var toast_timer := 0.0
var dragging: Node = null
var drag_offset := Vector2.ZERO


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 90


## menu_entries — массив словарей {name, node, draggable, code, solo_only, show, hide}.
## should_pause — паузить ли дерево сцен, пока галерея открыта.
func setup(menu_entries: Array, should_pause := true) -> void:
	entries = menu_entries
	pause_tree = should_pause
	_build_labels()


func _build_labels() -> void:
	header = _make_label(Color(1.0, 0.92, 0.55))
	header.position = Vector2(16, 10)
	toast = _make_label(Color(0.6, 1.0, 0.6))
	toast.position = Vector2(16, 34)
	toast.visible = false
	labels.clear()
	for entry in entries:
		var label := _make_label(Color(1.0, 0.85, 0.4))
		label.visible = false
		labels.append(label)


func _make_label(color: Color) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 5)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


## ---------- Вход / выход из режима ----------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.is_action_pressed("dev_gallery_all"):
			_cycle_all_mode()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("dev_gallery_single"):
			_cycle_solo_mode()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("dev_print_positions") and active:
			_print_positions()
			get_viewport().set_input_as_handled()
		elif event.is_action_pressed("game_cancel") and active:
			_deactivate()
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and active:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_try_start_drag(event.global_position)
			else:
				dragging = null
	elif event is InputEventMouseMotion and active and dragging != null:
		dragging.global_position = event.global_position - drag_offset
		_refresh_labels()


func _cycle_all_mode() -> void:
	if not active:
		_activate()
		mode_all = true
	elif mode_all:
		_deactivate()
	else:
		mode_all = true
		_apply_mode()


func _cycle_solo_mode() -> void:
	if not active:
		_activate()
		mode_all = false
		solo_index = 0
	elif mode_all:
		mode_all = false
		solo_index = 0
	else:
		solo_index += 1
		if solo_index >= _solo_count():
			_deactivate()
			return
	_apply_mode()


func _solo_count() -> int:
	var count := 0
	for entry in entries:
		if not bool(entry.get("solo_only", false)):
			count += 1
	return count


## Индекс entry в общем списке для solo-режима (solo_only пропускаются).
func _solo_entry_index() -> int:
	var seen := 0
	for i in entries.size():
		if not bool(entries[i].get("solo_only", false)):
			if seen == solo_index:
				return i
			seen += 1
	return -1


func _activate() -> void:
	active = true
	snapshot.clear()
	for entry in entries:
		var node: Node = entry["node"]
		if not is_instance_valid(node):
			snapshot.append({"node": node, "visible": false, "position": Vector2.ZERO})
			continue
		var snap := {"node": node, "visible": node.visible, "position": Vector2.ZERO}
		if node is CanvasItem:
			snap["position"] = node.global_position
		snapshot.append(snap)
	if pause_tree:
		get_tree().paused = true
	_apply_mode()


func _deactivate() -> void:
	active = false
	dragging = null
	for entry in entries:
		var show_callback: Callable = entry.get("show", Callable())
		if show_callback.is_valid():
			var hide_callback: Callable = entry.get("hide", Callable())
			if hide_callback.is_valid():
				hide_callback.call()
	for snap in snapshot:
		var node: Node = snap["node"]
		if not is_instance_valid(node):
			continue
		node.visible = bool(snap["visible"])
		if node is CanvasItem:
			node.global_position = snap["position"]
	snapshot.clear()
	if pause_tree:
		get_tree().paused = false
	_apply_mode()


## Применить текущий режим: кто видим, где подписи, что в шапке.
func _apply_mode() -> void:
	var solo_only_shown := false
	for i in entries.size():
		var entry: Dictionary = entries[i]
		var node: Node = entry["node"]
		var show_callback: Callable = entry.get("show", Callable())
		var hide_callback: Callable = entry.get("hide", Callable())
		var shown := false
		if active:
			if mode_all:
				shown = not bool(entry.get("solo_only", false))
			else:
				shown = i == _solo_entry_index()
		if show_callback.is_valid():
			# Полноэкранные меню (совет) — через open/close, не через visible.
			if shown and not solo_only_shown:
				show_callback.call()
				solo_only_shown = true
			elif not shown and hide_callback.is_valid():
				hide_callback.call()
		elif is_instance_valid(node):
			node.visible = shown
	for label in labels:
		label.visible = active
	_refresh_labels()
	if active:
		if mode_all:
			header.text = "ПРОСМОТР МЕНЮ — все сразу | I — по одному | P — код позиций в буфер | ЛКМ — таскать | Esc — выход"
		else:
			var entry: Dictionary = entries[_solo_entry_index()]
			header.text = "ПРОСМОТР МЕНЮ %d/%d — %s | I — следующее | U — все сразу | P — код | Esc — выход" % [
				solo_index + 1, _solo_count(), str(entry["name"])]
	else:
		header.text = ""
	# open()/close() совета трогают паузу — возвращаем как надо.
	if pause_tree:
		get_tree().paused = active


func _refresh_labels() -> void:
	for i in entries.size():
		if not active:
			break
		var entry: Dictionary = entries[i]
		var node: Node = entry["node"]
		var label: Label = labels[i]
		if node is CanvasItem and is_instance_valid(node):
			label.position = node.global_position + Vector2(0, -24)
			label.text = "%s — (%d, %d) %d×%d%s" % [
				str(entry["name"]), int(node.global_position.x), int(node.global_position.y),
				int(node.get_size().x), int(node.get_size().y),
				"  🖐 таскается" if bool(entry.get("draggable", false)) else ""]
		else:
			# CanvasLayer (совет): подпись под шапкой.
			label.position = Vector2(16, 58 + 22 * i)
			label.text = "%s — полноэкранное меню" % str(entry["name"])
		if node == dragging:
			label.add_theme_color_override("font_color", Color(1.0, 0.6, 0.2))
		else:
			label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))


## ---------- Перетаскивание ----------

func _try_start_drag(mouse: Vector2) -> void:
	# Верхний по отрисовке — последний ребёнок, идём с конца.
	for i in range(entries.size() - 1, -1, -1):
		var entry: Dictionary = entries[i]
		if not bool(entry.get("draggable", false)):
			continue
		var node: Node = entry["node"]
		if not is_instance_valid(node) or not node.visible or not (node is CanvasItem):
			continue
		var rect := Rect2(node.global_position, node.get_size())
		if rect.has_point(mouse):
			dragging = node
			drag_offset = mouse - node.global_position
			_refresh_labels()
			return


## ---------- Печать кода позиций ----------

func _print_positions() -> void:
	var lines: Array = ["## --- DEV: позиции меню (галерея) ---"]
	for entry in entries:
		if not bool(entry.get("draggable", false)):
			continue
		var code := str(entry.get("code", ""))
		if code.is_empty():
			continue
		var node: Node = entry["node"]
		if not is_instance_valid(node) or not (node is CanvasItem):
			continue
		var pos: Vector2 = node.global_position
		lines.append("%s.position = Vector2(%d, %d)" % [code, int(pos.x), int(pos.y)])
	var text := "\n".join(lines)
	print(text)
	DisplayServer.clipboard_set(text)
	toast.text = "Скопировано %d строк позиций — вставь в скрипт меню (и в консоли редактора)" % (lines.size() - 1)
	toast.visible = true
	toast_timer = 4.0


func _process(delta: float) -> void:
	if toast_timer > 0.0:
		toast_timer -= delta
		if toast_timer <= 0.0:
			toast.visible = false
	if active and dragging == null:
		_refresh_labels()
