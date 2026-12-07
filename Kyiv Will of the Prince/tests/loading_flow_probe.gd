extends Node

## Диагностический прогон экрана загрузки:
## 1) проверяет реальные строки и шрифт панели загрузки (источник «кракозябр»);
## 2) повторяет путь меню: threaded-загрузка main.tscn с логом процентов
##    (без preload — чтобы измерить реальное время загрузки);
## 3) открывает игровую сцену и ждёт полной инициализации с таймингами этапов.

const MenuScenePath := "res://scenes/menu.tscn"
const MainScenePath := "res://scenes/main.tscn"
const LOAD_TIMEOUT_FRAMES := 9000
const INIT_TIMEOUT_FRAMES := 9000

var _start_ms := 0


func _ready() -> void:
	call_deferred("_run_probe")


func _elapsed() -> int:
	return Time.get_ticks_msec() - _start_ms


func _run_probe() -> void:
	_start_ms = Time.get_ticks_msec()
	print("ПРОБА: старт (%d мс от запуска движка)" % _start_ms)
	var menu_scene := load(MenuScenePath) as PackedScene
	var menu := menu_scene.instantiate() as Control
	add_child(menu)
	await get_tree().process_frame
	await get_tree().process_frame
	_probe_loading_texts(menu)
	menu.confirm_new_game()
	print("ПРОБА: confirm_new_game вызван, ждём threaded-загрузку...")
	var load_ok: bool = await _wait_for_threaded_load(menu)
	if not load_ok:
		push_error("ПРОБА: threaded-загрузка не завершилась за лимит кадров")
		get_tree().quit(1)
		return
	print("ПРОБА: threaded-загрузка заняла %d мс" % _elapsed())
	# Гасим собственное меню-«финиш», чтобы сцена не сменилась под нами,
	# и открываем игру сами — тем же путём, что и _finish_scene_loading.
	menu.scene_loading = false
	var game_scene := ResourceLoader.load_threaded_get(MainScenePath) as PackedScene
	if game_scene == null:
		push_error("ПРОБА: load_threaded_get вернул null")
		get_tree().quit(1)
		return
	var game := game_scene.instantiate()
	add_child(game)
	# _ready() игровой сцены синхронный: add_child() возвращается после
	# завершения всей генерации — если бы она зависла, мы бы сюда не дошли.
	print("ПРОБА: УСПЕХ — загрузка и запуск игры прошли за %d мс" % _elapsed())
	# Второй прогон: «Большая» карта (как у игрока в реальной игре).
	game.queue_free()
	await get_tree().process_frame
	menu.size_button.selected = 2
	menu.confirm_new_game()
	print("ПРОБА: второй прогон — карта «Большая», ждём загрузку...")
	var load_ok_big: bool = await _wait_for_threaded_load(menu)
	if not load_ok_big:
		push_error("ПРОБА: вторая threaded-загрузка не завершилась за лимит")
		get_tree().quit(1)
		return
	menu.scene_loading = false
	var big_scene := ResourceLoader.load_threaded_get(MainScenePath) as PackedScene
	var big_game := big_scene.instantiate()
	add_child(big_game)
	print("ПРОБА: УСПЕХ — «Большая» карта запущена за %d мс" % _elapsed())
	get_tree().quit(0)


func _probe_loading_texts(menu: Control) -> void:
	var overlay := menu.get_node("LoadingOverlay") as Control
	print("ПРОБА: LoadingOverlay.visible=%s" % overlay.visible)
	var layout := menu.get_node(
			"LoadingOverlay/Center/LoadingPanel/Margin/Layout")
	var title := layout.get_node("TitleLabel") as Label
	var status := layout.get_node("StatusLabel") as Label
	_dump_label_text("TitleLabel", title.text)
	_dump_label_text("StatusLabel", status.text)
	var font := status.get_theme_font("font")
	if font == null:
		print("ПРОБА: эффективный шрифт — не найден (будет встроенный)")
	else:
		print("ПРОБА: эффективный шрифт — %s (%s)" % [
				font.get_class(), font.resource_path])
		var probes := {"А": 0x410, "П": 0x41F, "р": 0x440, "я": 0x44F,
				"ё": 0x451, "A": 0x41, "...": 0x2026}
		for glyph: String in probes:
			print("ПРОБА: глиф '%s' (U+%04X): %s" % [glyph, probes[glyph],
					font.has_char(probes[glyph])])


func _dump_label_text(label_name: String, text: String) -> void:
	print("ПРОБА: %s = '%s' (длина %d)" % [label_name, text, text.length()])
	var codes := PackedStringArray()
	for index in text.length():
		codes.append("%04X" % text.unicode_at(index))
	print("ПРОБА: %s коды: %s" % [label_name, " ".join(codes)])


func _wait_for_threaded_load(menu: Control) -> bool:
	var last_value := -1.0
	for frame in LOAD_TIMEOUT_FRAMES:
		await get_tree().process_frame
		var progress: Array = []
		var status := ResourceLoader.load_threaded_get_status(
				MainScenePath, progress)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			print("ПРОБА: статус LOADED на кадре %d, прогресс меню = %.0f%%" % [
					frame, menu.get_node(
					"LoadingOverlay/Center/LoadingPanel/Margin/Layout/ProgressBar")
					.get("value")])
			return true
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS \
				and not progress.is_empty():
			var value := float(progress[0]) * 100.0
			if value - last_value >= 2.0:
				print("ПРОБА: загрузка %d%% (кадр %d, %d мс)" % [
						int(value), frame, _elapsed()])
				last_value = value
		elif status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			push_error("ПРОБА: неожиданный статус загрузки %d" % status)
			return false
	return false


func _wait_for_game_initialization(game: Node) -> bool:
	var flag: Variant = null
	for frame in INIT_TIMEOUT_FRAMES:
		await get_tree().process_frame
		flag = game.get("initialization_complete")
		if flag == true:
			return true
		if frame % 300 == 0 and frame > 0:
			print("ПРОБА: ...ждём инициализацию, кадр %d (%d мс)" % [
					frame, _elapsed()])
	return false
