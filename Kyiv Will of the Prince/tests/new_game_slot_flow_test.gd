extends Node

## Проверка экрана выбора профиля (три щита) и загрузочного экрана.
## Фаза A: состояния по умолчанию, переключение Empty/Create, валидация имени,
## сохранение профиля, 100% загрузки БЕЗ автоперехода (кнопка «Начать игру»).
## Фаза B: клик «Начать игру» открывает игровую сцену; конфиг потреблён игрой.

const MenuScene := preload("res://scenes/menu.tscn")
const MenuScript := preload("res://scripts/menu.gd")
const SaveManagerScript := preload("res://scripts/save_manager.gd")

const TEST_PROFILE_NAME := "Князь Тест"
## Щит, на котором тест создаёт профиль (его имя уходит в user://profiles.json).
const PROFILE_SLOT := 1
const READY_TIMEOUT_FRAMES := 6000

var _failures: Array[String] = []


func _ready() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> bool:
	if not condition:
		_failures.append(message)
		push_error(message)
	return condition


func _card_path(slot: int) -> String:
	return "ProfilePanel/Margin/Layout/CardsBox/SlotCard%d" % slot


func _read_profiles() -> Dictionary:
	if not FileAccess.file_exists("user://profiles.json"):
		return {}
	var file := FileAccess.open("user://profiles.json", FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _write_profiles(profiles: Dictionary) -> void:
	var file := FileAccess.open("user://profiles.json", FileAccess.WRITE)
	if file == null:
		push_error("Не удалось записать user://profiles.json для очистки теста")
		return
	file.store_string(JSON.stringify(profiles, "  "))
	file.close()


func _restore_profile(old_name: String) -> void:
	var profiles := _read_profiles()
	if old_name.is_empty():
		profiles.erase(str(PROFILE_SLOT))
	else:
		profiles[str(PROFILE_SLOT)] = old_name
	_write_profiles(profiles)


func _run() -> void:
	var save_manager = SaveManagerScript.new()
	var old_name := str(_read_profiles().get(str(PROFILE_SLOT), ""))

	var menu := MenuScene.instantiate() as Control
	add_child(menu)
	await get_tree().process_frame

	# --- 1. Состояние по умолчанию при _ready(): Empty видим, Create скрыт. ---
	for slot in range(1, 4):
		var card := menu.get_node(_card_path(slot))
		if not _check(card.get_node("EmptyStateContainer").visible,
				"Щит %d: EmptyStateContainer должен быть виден при старте" % slot):
			await _finish(menu, old_name, 1)
			return
		if not _check(not card.get_node("CreateStateContainer").visible,
				"Щит %d: CreateStateContainer должен быть скрыт при старте" % slot):
			await _finish(menu, old_name, 1)
			return

	# --- 2. «Новая игра» открывает экран выбора профиля. ---
	menu.call("start_new_game")
	if not _check(menu.get_node("ProfilePanel").visible,
			"Кнопка «Новая игра» должна открыть экран выбора профиля"):
		await _finish(menu, old_name, 1)
		return
	if not _check(not menu.get_node("MainPanel").visible,
			"Главное меню должно скрываться за экраном профилей"):
		await _finish(menu, old_name, 1)
		return

	# --- 3. «Новый профиль» на щите 2: щит 2 в форме, остальные сброшены. ---
	menu.get_node(_card_path(2) + "/EmptyStateContainer/NewProfileButton") \
			.pressed.emit()
	var card2 := menu.get_node(_card_path(2))
	if not _check(not card2.get_node("EmptyStateContainer").visible
			and card2.get_node("CreateStateContainer").visible,
			"Щит 2: после «Новый профиль» Empty скрыт, Create виден"):
		await _finish(menu, old_name, 1)
		return
	if not _check(menu.get("selected_profile_slot") == 2,
			"Выбранным щитом должен стать щит 2"):
		await _finish(menu, old_name, 1)
		return

	# --- 4. «Новый профиль» на щите 1: щит 2 возвращается в пустое состояние. ---
	menu.get_node(_card_path(1) + "/EmptyStateContainer/NewProfileButton") \
			.pressed.emit()
	var card1 := menu.get_node(_card_path(1))
	if not _check(not card1.get_node("EmptyStateContainer").visible
			and card1.get_node("CreateStateContainer").visible,
			"Щит 1: после «Новый профиль» Empty скрыт, Create виден"):
		await _finish(menu, old_name, 1)
		return
	if not _check(card2.get_node("EmptyStateContainer").visible
			and not card2.get_node("CreateStateContainer").visible,
			"Щит 2: должен сброситься в пустое состояние при выборе другого щита"):
		await _finish(menu, old_name, 1)
		return
	for slot in range(1, 4):
		var card := menu.get_node(_card_path(slot))
		var empty_visible: bool = card.get_node("EmptyStateContainer").visible
		var create_visible: bool = card.get_node("CreateStateContainer").visible
		if not _check(empty_visible != create_visible,
				"Щит %d: состояния должны быть строго взаимоисключающими" % slot):
			await _finish(menu, old_name, 1)
			return

	# --- 5. «Начать» с пустым именем: форма остаётся, загрузка не стартует. ---
	menu.get_node(_card_path(1) + "/CreateStateContainer/CreateActions/StartButton").pressed.emit()
	var error_label := menu.get_node(
			_card_path(1) + "/CreateStateContainer/NameErrorLabel") as Label
	if not _check(str(error_label.get("text")) != "",
			"Пустое имя должно показывать подсказку «Имя не может быть пустым»"):
		await _finish(menu, old_name, 1)
		return
	if not _check(menu.get_node("ProfilePanel").visible
			and not menu.get_node("LoadingOverlay").visible,
			"Пустое имя не должно открывать экран загрузки"):
		await _finish(menu, old_name, 1)
		return

	# --- 6. Имя из пробелов тоже отклоняется (strip_edges). ---
	var name_edit := menu.get_node(
			_card_path(1) + "/CreateStateContainer/NameEdit") as LineEdit
	name_edit.text = "   "
	menu.get_node(_card_path(1) + "/CreateStateContainer/CreateActions/StartButton").pressed.emit()
	if not _check(str(error_label.get("text")) != ""
			and menu.get_node("ProfilePanel").visible,
			"Имя из пробелов должно отклоняться"):
		await _finish(menu, old_name, 1)
		return

	# --- 7. Валидное имя: сохранение профиля и переход на экран загрузки. ---
	name_edit.text = "  %s  " % TEST_PROFILE_NAME
	menu.get_node(_card_path(1) + "/CreateStateContainer/CreateActions/StartButton").pressed.emit()
	if not _check(str(_read_profiles().get(str(PROFILE_SLOT), "")) == TEST_PROFILE_NAME,
			"Имя профиля должно сохраниться в user://profiles.json (без пробелов)"):
		await _finish(menu, old_name, 1)
		return
	var config: Dictionary = MenuScript.pending_config
	if not _check(not config.is_empty()
			and str(config.get("profile_name", "")) == TEST_PROFILE_NAME
			and int(config.get("save_slot", -1)) == PROFILE_SLOT,
			"pending_config должен содержать имя профиля и его слот"):
		await _finish(menu, old_name, 1)
		return
	if not _check(not menu.get_node("ProfilePanel").visible
			and menu.get_node("LoadingOverlay").visible,
			"После «Начать» меню профилей скрыто, показан экран загрузки"):
		await _finish(menu, old_name, 1)
		return
	var start_button := menu.get_node(
			"LoadingOverlay/Center/LoadingPanel/Margin/Layout/StartGameButton") as Button
	if not _check(not start_button.visible,
			"Кнопка «Начать игру» должна быть скрыта, пока идёт загрузка"):
		await _finish(menu, old_name, 1)
		return

	# --- 8. 100% без автоперехода: кнопка видима, сцена на месте. ---
	var ready_seen := false
	for frame in READY_TIMEOUT_FRAMES:
		await get_tree().process_frame
		if bool(menu.get("scene_load_ready")):
			ready_seen = true
			break
	if not _check(ready_seen, "Загрузка не дошла до 100% за лимит кадров"):
		await _finish(menu, old_name, 1)
		return
	var progress := menu.get_node(
			"LoadingOverlay/Center/LoadingPanel/Margin/Layout/ProgressBar") \
			as ProgressBar
	if not _check(progress.value >= 100.0,
			"Прогресс-бар должен показать 100%"):
		await _finish(menu, old_name, 1)
		return
	if not _check(start_button.visible,
			"При 100% должна стать видимой кнопка «Начать игру»"):
		await _finish(menu, old_name, 1)
		return
	if not _check(get_tree().current_scene == self,
			"Смена сцены запрещена до клика игрока по «Начать игру»"):
		await _finish(menu, old_name, 1)
		return

	# --- 9. «Назад» с готового экрана: возврат в меню, сброс состояния. ---
	menu.call("_cancel_scene_loading")
	if not _check(not menu.get_node("LoadingOverlay").visible
			and not start_button.visible
			and menu.get_node("MainPanel").visible
			and not bool(menu.get("scene_load_ready")),
			"«Назад» должен закрыть экран загрузки и вернуть главное меню"):
		await _finish(menu, old_name, 1)
		return

	menu.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

	# --- 10. Фаза B: клик «Начать игру» открывает игровую сцену. ---
	MenuScript.pending_config = {
		"difficulty": 0,
		"map_size": 0,
		"save_slot": PROFILE_SLOT,
		"wave_count": 5,
		"tutorial": true,
		"fast_resources": false,
		"campaign_mode": false,
		"profile_name": TEST_PROFILE_NAME
	}
	var menu_b := MenuScene.instantiate() as Control
	add_child(menu_b)
	await get_tree().process_frame
	menu_b.call("_begin_scene_loading")
	var ready_b := false
	for frame in READY_TIMEOUT_FRAMES:
		await get_tree().process_frame
		if bool(menu_b.get("scene_load_ready")):
			ready_b = true
			break
	if not _check(ready_b, "Повторная загрузка не дошла до 100%"):
		await _finish(menu_b, old_name, 1)
		return
	# Подменяем current_scene болванкой: сменится она, а не тестовый узел.
	var dummy := Node.new()
	dummy.name = "TestSceneHolder"
	get_tree().root.add_child(dummy)
	get_tree().current_scene = dummy
	menu_b.get_node("LoadingOverlay/Center/LoadingPanel/Margin/Layout/StartGameButton") \
			.pressed.emit()
	for frame in 8:
		await get_tree().process_frame
	var current := get_tree().current_scene
	if not _check(current != null and current != dummy
			and current.name == "Main",
			"Клик по «Начать игру» должен открыть игровую сцену"):
		await _finish(menu_b, old_name, 1)
		return
	var game_profile: Variant = current.get("profile_name")
	if not _check(game_profile is String and str(game_profile) == TEST_PROFILE_NAME,
			"Игровая сцена должна получить имя профиля из конфига"):
		await _finish(menu_b, old_name, 1)
		return
	if not _check(MenuScript.pending_config.is_empty(),
			"Игровая сцена должна потреблять pending_config после старта"):
		await _finish(menu_b, old_name, 1)
		return

	await _finish(menu_b, old_name, 0)


func _finish(menu: Node, old_name: String, exit_code: int) -> void:
	_restore_profile(old_name)
	if is_instance_valid(menu):
		menu.queue_free()
	await get_tree().process_frame
	if _failures.is_empty():
		print("Тест профиля и загрузки пройден")
	else:
		push_error("Тест профиля и загрузки провален: %s" % " | ".join(_failures))
	get_tree().quit(exit_code)
