extends Node

## ============================================================================
## GameLogger — единый глобальный модуль логирования (Autoload).
## ============================================================================
## СТАНДАРТ ВЫЗОВА (обязателен для всех скриптов и всех ИИ-агентов,
## подробнее — CLAUDE.md и .github/copilot-instructions.md в корне репозитория):
##
##   GameLogger.info("Сообщение о событии", "система/скрипт", {"ключ": значение})
##   GameLogger.warn(...)   # нештатные, но переживаемые ситуации
##   GameLogger.error(...)  # критические ошибки (пишутся в файл мгновенно)
##   GameLogger.perf(...)   # замеры: FPS, память, время генерации в мс
##   GameLogger.trace(...)  # детальный спам-лог, по умолчанию ВЫКЛЮЧЕН
##
## ЗАПРЕЩЕНО: заводить собственные print()-логи, отдельные файлы логов или
## дублирующие логгеры в скриптах. print()/push_error() оставлены только
## движку и точкам, где логгер недоступен.
##
## Формат строки: [ЧЧ:ММ:СС.ммм] [LEVEL] [система] Сообщение | ключ=значение, ...
## Файлы: user://logs/latest.log (основной) + <папка проекта>/logs/latest.log
## (зеркало для чтения из IDE; в экспортированной сборке отключается).
## Ротация: прошлый latest.log переименовывается в session_<дата>.log,
## хранятся последние 4 архива. Лимит файла — 5 МБ, после лимита запись
## в файл останавливается (консоль и оверлей продолжают работать).
##
## Защита от спама: одинаковые (уровень+система+сообщение) в пределах 1 с
## группируются счётчиком; первый запрос после окна пишется строкой с «(×N)»,
## т.е. не чаще 1 строки в секунду на каждый вид сообщения.
## Поэтому вызовы из _process/_physics_process безопасны.
##
## Падения/сбои: Godot не даёт перехватить произвольную ошибку скрипта,
## поэтому аварийная устойчивость обеспечена частым сбросом буфера
## (каждые 1 с, ERROR/WARN — мгновенно, плюс при закрытии окна) — при крахе
## теряется не больше секунды лога. Не потокобезопасно: из потоков вызывать
## через call_deferred.
## ============================================================================

const ENABLED: bool = true

const LEVEL_INFO: String = "INFO"
const LEVEL_WARN: String = "WARN"
const LEVEL_ERROR: String = "ERROR"
const LEVEL_PERF: String = "PERF"
const LEVEL_TRACE: String = "TRACE"
const LEVEL_DEBUG: String = "DEBUG"  # устаревший синоним TRACE (совместимость)

const MAX_BUFFER: int = 30          # строк в оверлее (F3)
const FLUSH_LINES: int = 64         # досрочный сброс при таком числе строк
const FLUSH_INTERVAL_MS: int = 1000 # периодический сброс буфера в файл
const SPAM_WINDOW_MS: int = 1000    # окно группировки одинаковых сообщений
const SPAM_MAX_KEYS: int = 256      # защита от роста словаря спама
const MAX_FILE_BYTES: int = 5 * 1024 * 1024  # лимит размера одного лог-файла
const KEEP_ARCHIVED_SESSIONS: int = 4        # хранить архивов сессий
const LOG_DIR_USER: String = "user://logs"
const MIRROR_RELATIVE: String = "logs/latest.log"

var trace_enabled: bool = false

var _buffer: Array[Dictionary] = []
var _pending: Array[String] = []    # строки, ожидающие записи в файл
var _last_flush_ms: int = 0
var _file_bytes: int = 0
var _file_closed: bool = false      # лимит 5 МБ достигнут — файл закрыт
var _file: FileAccess = null
var _mirror_file: FileAccess = null
var _overlay: CanvasLayer = null
var _overlay_label: Label = null
var _overlay_visible: bool = false
var _spam_counts: Dictionary = {}   # ключ -> {count, last_emit_ms, last_line}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_last_flush_ms = Time.get_ticks_msec()
	_open_log_files()
	_write_session_header()
	_flush()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		_flush()


func _process(_delta: float) -> void:
	if _pending.is_empty():
		return
	if _pending.size() >= FLUSH_LINES \
			or Time.get_ticks_msec() - _last_flush_ms >= FLUSH_INTERVAL_MS:
		_flush()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_F3:
		toggle_overlay()


## ------------------------------------------------------------------ API ----

func info(message: String, system: String = "", context: Dictionary = {}) -> void:
	_log(LEVEL_INFO, message, system, context)


func warn(message: String, system: String = "", context: Dictionary = {}) -> void:
	_log(LEVEL_WARN, message, system, context)


func error(message: String, system: String = "", context: Dictionary = {}) -> void:
	_log(LEVEL_ERROR, message, system, context)


func perf(message: String, system: String = "", context: Dictionary = {}) -> void:
	_log(LEVEL_PERF, message, system, context)


func trace(message: String, system: String = "", context: Dictionary = {}) -> void:
	if not trace_enabled:
		return
	_log(LEVEL_TRACE, message, system, context)


## Устаревший синоим trace() — оставлен для совместимости со старыми вызовами.
func debug(message: String, system: String = "", context: Dictionary = {}) -> void:
	trace(message, system, context)


func set_trace_enabled(enabled: bool) -> void:
	trace_enabled = enabled
	info("TRACE %s" % ("включён" if enabled else "выключен"), "logger")


func toggle_overlay() -> void:
	if not ENABLED:
		return
	_overlay_visible = not _overlay_visible
	if _overlay_visible:
		_ensure_overlay()
		_update_overlay()
	else:
		_hide_overlay()


func get_recent() -> Array[Dictionary]:
	return _buffer.duplicate()


## Совместимость: логгер сам слушает F3 через _unhandled_input,
## поэтому напрямую этот метод вызывать не нужно.
func process_input(event: InputEvent) -> void:
	if event == null:
		return
	if event is InputEventKey and event.pressed and not event.echo \
			and event.keycode == KEY_F3:
		toggle_overlay()


## ------------------------------------------------------------ внутреннее ----

func _log(level: String, message: String, system: String, context: Dictionary) -> void:
	if not ENABLED:
		return
	if level == "":
		level = LEVEL_INFO

	var now_ms := Time.get_ticks_msec()
	var spam_key := "%s|%s|%s" % [level, system, message]
	if _spam_counts.has(spam_key):
		var state: Dictionary = _spam_counts[spam_key]
		state["count"] = int(state["count"]) + 1
		if now_ms - int(state["last_emit_ms"]) < SPAM_WINDOW_MS:
			return  # повтор в пределах окна — только счётчик
		message += " (×%d)" % (int(state["count"]) + 1)
		state["count"] = 0
		state["last_emit_ms"] = now_ms
	else:
		if _spam_counts.size() > SPAM_MAX_KEYS:
			_spam_counts.clear()
		_spam_counts[spam_key] = {
			"count": 0,
			"last_emit_ms": now_ms,
			"last_line": "",
		}

	var line := _format_line(level, message, system, context)
	var entry: Dictionary = {
		"level": level,
		"time": line.substr(1, 12),
		"message": message,
		"source": system,
	}
	_spam_counts[spam_key]["last_line"] = line

	_buffer.append(entry)
	if _buffer.size() > MAX_BUFFER:
		_buffer.pop_front()

	print(line)
	_pending.append(line)

	# ERROR/WARN пишутся в файл немедленно, чтобы пережить крах.
	if level == LEVEL_ERROR or level == LEVEL_WARN:
		_flush()
	_update_overlay()


func _format_line(level: String, message: String, system: String,
		context: Dictionary) -> String:
	var ms := int(Time.get_unix_time_from_system() * 1000.0) % 1000
	var stamp := "[%s.%03d]" % [Time.get_time_string_from_system(), ms]
	var text := message.replace("\n", "\\n")
	var system_tag := "[%s] " % system if system != "" else ""
	var line := "%s [%s] %s%s" % [stamp, level, system_tag, text]
	if not context.is_empty():
		var pairs: Array[String] = []
		for key in context:
			pairs.append("%s=%s" % [key, _stringify(context[key])])
		line += " | " + ", ".join(pairs)
	return line


func _stringify(value: Variant) -> String:
	if value is float:
		return "%.1f" % value
	if value is Vector2 or value is Vector2i:
		return str(value)
	return str(value)


func _open_log_files() -> void:
	# Основной файл: user://logs/latest.log
	var user_dir := DirAccess.open("user://")
	if user_dir != null and user_dir.make_dir_recursive("logs") == OK:
		_rotate_old_session(LOG_DIR_USER)
		_file = FileAccess.open(LOG_DIR_USER + "/latest.log", FileAccess.WRITE)
	# Зеркало в папке проекта (для мгновенного чтения из IDE). Работает при
	# запуске из редактора/исходников; в экспортированной сборке отключается.
	if OS.has_feature("editor"):
		var project_dir := ProjectSettings.globalize_path("res://")
		if project_dir != "":
			DirAccess.make_dir_recursive_absolute(project_dir.path_join("logs"))
			_mirror_file = FileAccess.open(project_dir.path_join(MIRROR_RELATIVE),
					FileAccess.WRITE)
	if _file == null and _mirror_file == null:
		print("[GameLogger] файл логов недоступен — только консоль/оверлей")


func _rotate_old_session(dir_path: String) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	if dir.file_exists("latest.log"):
		var stamp := Time.get_datetime_string_from_system(true)
		stamp = stamp.replace(":", "-")
		var archive := "session_%s.log" % stamp
		if dir.file_exists(archive):
			archive = "session_%s_%03d.log" % [
				stamp,
				int(Time.get_unix_time_from_system() * 1000.0) % 1000,
			]
		dir.rename("latest.log", archive)
	var archives: Array[String] = []
	for file_name in dir.get_files():
		if file_name.begins_with("session_") and file_name.ends_with(".log"):
			archives.append(file_name)
	archives.sort()
	while archives.size() > KEEP_ARCHIVED_SESSIONS:
		dir.remove(archives.pop_front())


func _write_session_header() -> void:
	var vi := Engine.get_version_info()
	var engine_version := "%d.%d.%d-%s.%s" % [vi.major, vi.minor, vi.patch,
			vi.status, vi.build]
	var window_size := Vector2i()
	var screen_size := Vector2i()
	if DisplayServer.get_name() != "headless":
		window_size = DisplayServer.window_get_size()
		screen_size = DisplayServer.screen_get_size(
				DisplayServer.window_get_current_screen())
	var header := [
		"================================================================",
		"Сессия %s" % Time.get_datetime_string_from_system(),
		"%s v%s | Godot %s | %s | CPU: %d ядер" % [
			ProjectSettings.get_setting("application/config/name", "?"),
			ProjectSettings.get_setting("application/config/version", "-"),
			engine_version, OS.get_name(), OS.get_processor_count(),
		],
		"Экран: %dx%d | Окно: %dx%d | Растяжение: %s | Локаль: %s" % [
			screen_size.x, screen_size.y, window_size.x, window_size.y,
			ProjectSettings.get_setting("display/window/stretch/mode", "-"),
			OS.get_locale(),
		],
		"Лог: %s/latest.log%s" % [LOG_DIR_USER, "" if _mirror_file == null
				else " (зеркало в папке проекта)"],
		"================================================================",
	]
	for line in header:
		print(line)
		_pending.append(line)


func _flush() -> void:
	if _pending.is_empty():
		return
	_last_flush_ms = Time.get_ticks_msec()
	if not _file_closed:
		for line in _pending:
			if _file != null:
				_file.store_line(line)
				_file_bytes += line.length() + 1
			if _mirror_file != null:
				_mirror_file.store_line(line)
		if _file != null:
			_file.flush()
		if _mirror_file != null:
			_mirror_file.flush()
		if _file_bytes >= MAX_FILE_BYTES:
			_file_closed = true
			var marker := "[GameLogger] лог превышен лимит %d МБ — запись в файл остановлена" % [
				MAX_FILE_BYTES / (1024 * 1024)]
			print(marker)
			if _file != null:
				_file.store_line(marker)
				_file.flush()
	_pending.clear()


func _level_color(level: String) -> String:
	if level == LEVEL_ERROR:
		return "#ff5555"
	if level == LEVEL_WARN:
		return "#ffff55"
	if level == LEVEL_PERF:
		return "#7fd7ff"
	if level == LEVEL_TRACE or level == LEVEL_DEBUG:
		return "#aaaaaa"
	return "#ffffff"


func _update_overlay() -> void:
	if not _overlay_visible:
		return
	if _overlay_label == null or not is_instance_valid(_overlay_label):
		return
	var lines: Array[String] = []
	for entry in _buffer:
		var level: String = entry.get("level", LEVEL_INFO)
		var color := _level_color(level)
		var time: String = entry.get("time", "")
		var msg: String = entry.get("message", "")
		var src: String = entry.get("source", "")
		var src_txt := " [%s]" % src if src != "" else ""
		lines.push_back("[color=%s]%s%s[/color] %s" % [color, time, src_txt, msg])
	if _overlay_label != null and is_instance_valid(_overlay_label):
		_overlay_label.text = "\n".join(lines)


func _ensure_overlay() -> void:
	if _overlay != null and is_instance_valid(_overlay):
		_overlay.visible = true
		return
	var tree := get_tree()
	if tree == null or not is_instance_valid(tree):
		return
	var root: Node = tree.get_root()
	if root == null or not is_instance_valid(root):
		return

	_overlay = CanvasLayer.new()
	_overlay.name = "LoggerOverlay"
	_overlay.layer = 10000
	_overlay.top_level = true

	var container := MarginContainer.new()
	container.anchor_left = 0.0
	container.anchor_top = 0.0
	container.anchor_right = 0.5
	container.anchor_bottom = 1.0
	container.margin_left = 10.0
	container.margin_top = 10.0
	container.margin_right = 10.0
	container.margin_bottom = 10.0
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var bg := ColorRect.new()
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
	if _overlay != null and is_instance_valid(_overlay):
		_overlay.visible = false
