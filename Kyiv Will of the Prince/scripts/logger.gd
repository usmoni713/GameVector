extends Node

## Изолированный модуль логирования. Не содержит игровой логики.
## Все методы используют явные проверки безопасности вместо исключений (в GDScript нет try/catch).

const ENABLED: bool = true
const MAX_BUFFER: int = 30

const LEVEL_INFO: String = "INFO"
const LEVEL_WARN: String = "WARN"
const LEVEL_ERROR: String = "ERROR"
const LEVEL_DEBUG: String = "DEBUG"

var _buffer: Array[Dictionary] = []
var _overlay: CanvasLayer = null
var _overlay_label: Label = null
var _overlay_visible: bool = false

func info(message: String, source: String = "") -> void:
	_log(LEVEL_INFO, message, source)

func warn(message: String, source: String = "") -> void:
	_log(LEVEL_WARN, message, source)

func error(message: String, source: String = "") -> void:
	_log(LEVEL_ERROR, message, source)

func debug(message: String, source: String = "") -> void:
	_log(LEVEL_DEBUG, message, source)

func _log(level: String, message: String, source: String) -> void:
	## Проверка включения логирования
	if not ENABLED:
		return

	## Валидация входных данных перед использованием
	if level == "":
		level = LEVEL_INFO
	if source == "":
		source = ""

	## Форматирование времени
	var now: String = Time.get_time_string_from_system()
	var ms: int = (Time.get_ticks_msec() % 1000)
	var stamp: String = "[%s.%03d]" % [now, ms]

	## Формирование записи словаря entry (структура сохранена)
	var entry: Dictionary = {
		"level": level,
		"time": stamp,
		"message": message,
		"source": source
	}

	## Безопасное добавление в буфер с ограничением размера
	_buffer.append(entry)
	if _buffer.size() > MAX_BUFFER:
		_buffer.pop_front()

	## Вывод в консоль с префиксами уровней
	var prefix: String = "[I] "
	if level == LEVEL_ERROR:
		prefix = "[E] "
	elif level == LEVEL_WARN:
		prefix = "[W] "
	elif level == LEVEL_DEBUG:
		prefix = "[D] "
	var tag: String = ""
	if source != "":
		tag = "[" + source + "] "
	print("%s%s%s%s" % [stamp, prefix, tag, message])

	## Обновление оверлея (внутри есть собственная проверка на null)
	_update_overlay()

func _level_color(level: String) -> String:
	if level == LEVEL_ERROR:
		return "#ff5555"
	elif level == LEVEL_WARN:
		return "#ffff55"
	elif level == LEVEL_DEBUG:
		return "#aaaaaa"
	return "#ffffff"

func _update_overlay() -> void:
	## Защита от неинициализированного оверлея
	if not _overlay_visible:
		return
	if _overlay_label == null or not is_instance_valid(_overlay_label):
		return

	var lines: Array[String] = []
	for entry in _buffer:
		## Безопасное получение значений из словаря со значениями по умолчанию
		var level: String = entry.get("level", LEVEL_INFO)
		var color: String = _level_color(level)
		var time: String = entry.get("time", "")
		var msg: String = entry.get("message", "")
		var src: String = entry.get("source", "")
		var src_txt: String = ""
		if src != "":
			src_txt = " [%s]" % src
		lines.push_back("[color=%s]%s%s[/color] %s" % [color, time, src_txt, msg])

	if _overlay_label != null and is_instance_valid(_overlay_label):
		_overlay_label.text = "\n".join(lines)

func toggle_overlay() -> void:
	## Безопасное переключение оверлея
	if not ENABLED:
		return
	_overlay_visible = not _overlay_visible
	if _overlay_visible:
		_ensure_overlay()
		_update_overlay()
	else:
		_hide_overlay()

func _ensure_overlay() -> void:
	## Проверка существующего оверлея
	if _overlay != null and is_instance_valid(_overlay):
		_overlay.visible = true
		return

	## Защита от отсутствия дерева сцены
	var tree: SceneTree = get_tree()
	if tree == null or not is_instance_valid(tree):
		return
	var root: Node = tree.get_root()
	if root == null or not is_instance_valid(root):
		return

	## Создание нового оверлея
	_overlay = CanvasLayer.new()
	_overlay.name = "LoggerOverlay"
	_overlay.layer = 10000
	_overlay.top_level = true

	var container: MarginContainer = MarginContainer.new()
	container.anchor_left = 0.0
	container.anchor_top = 0.0
	container.anchor_right = 0.5
	container.anchor_bottom = 1.0
	container.margin_left = 10.0
	container.margin_top = 10.0
	container.margin_right = 10.0
	container.margin_bottom = 10.0
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var bg: ColorRect = ColorRect.new()
	bg.color = Color(0, 0, 0, 0.6)
	bg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bg.size_flags_vertical = Control.SIZE_EXPAND_FILL
	container.add_child(bg)

	_overlay_label = Label.new()
	_overlay_label.name = "LoggerLabel"
	_overlay_label.anchor_left = 0.0
	_overlay_label.anchor_top = 0.0
	_overlay_label.anchor_right = 1.0
	_overlay_label.anchor_bottom = 1.0
	_overlay_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_overlay_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_overlay_label.autowrap = true
	_overlay_label.bbcode_enabled = true
	_overlay_label.add_theme_font_size_override("font_size", 12)
	container.add_child(_overlay_label)

	_overlay.add_child(container)
	root.add_child(_overlay)
	_update_overlay()

func _hide_overlay() -> void:
	## Проверка валидности перед скрытием
	if _overlay != null and is_instance_valid(_overlay):
		_overlay.visible = false

func get_recent() -> Array[Dictionary]:
	## Возврат копии буфера без исключений
	return _buffer.duplicate()

func process_input(event: InputEvent) -> void:
	## Безопасная обработка входного события
	if event == null:
		return
	if not ENABLED:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		toggle_overlay()
