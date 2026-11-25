class_name GameHUD
extends CanvasLayer
## HUD без кнопок на старте: ресурсы, фаза, лента событий, пауза (Esc).
## DEV: F3 — панель отладки, F1 — справка по горячим клавишам.

const PixelThemeScript = preload("res://scripts/pixel_art_theme.gd")

var game
var status_label: Label
var resource_label: Label
var phase_label: Label
var save_bar: HBoxContainer
var pause_panel: PanelContainer
var pixel_theme: Theme
var warning_feed: VBoxContainer
var debug_panel: PanelContainer
var debug_label: Label
var help_panel: PanelContainer
var _warning_labels: Array = []


func setup(game_node: Node, _commands) -> void:
	game = game_node
	process_mode = Node.PROCESS_MODE_ALWAYS
	pixel_theme = PixelThemeScript.create_theme()
	_build()


func _build() -> void:
	var root := MarginContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = pixel_theme
	root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	root.add_theme_constant_override("margin_left", 12)
	root.add_theme_constant_override("margin_top", 12)
	root.add_theme_constant_override("margin_right", 12)
	root.add_theme_constant_override("margin_bottom", 12)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var main_layout := VBoxContainer.new()
	main_layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(main_layout)
	resource_label = Label.new()
	resource_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_layout.add_child(resource_label)
	phase_label = Label.new()
	phase_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_layout.add_child(phase_label)

	status_label = Label.new()
	status_label.text = "Подготовка к осаде. Управление: мышь — выделить/приказ, Esc — пауза, F1 — справка."
	main_layout.add_child(status_label)

	_build_unit_bar(main_layout)
	_build_command_bar()
	_build_warning_feed()
	_build_debug_panel()
	_build_help_panel()
	_build_save_panel()
	_build_pause_panel()


## ---------- Щиты отрядов: кнопки с живым количеством солдат ----------

var unit_bar: HBoxContainer
var unit_buttons: Dictionary = {}  # kind -> Button
var council_button: Button
const DEFENDER_KINDS := [
	[&"shield", "Пехота со щитом"],
	[&"archer", "Лучники"],
	[&"pikeman", "Копейщики"],
	[&"light_sword", "Мечники"],
	[&"crossbow", "Арбалетчики"],
	[&"light_cavalry", "Лёгкая конница"],
	[&"heavy_cavalry", "Тяжёлая конница"],
]


func _build_unit_bar(parent: Container) -> void:
	unit_bar = HBoxContainer.new()
	unit_bar.add_theme_constant_override("separation", 6)
	parent.add_child(unit_bar)
	var hint := Label.new()
	hint.text = "Отряды:"
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	unit_bar.add_child(hint)
	for entry in DEFENDER_KINDS:
		var kind: StringName = entry[0]
		var button := Button.new()
		button.text = "%s: 0" % entry[1]
		button.tooltip_text = "Клик — выделить всех: %s (двойной клик по юниту тоже работает)" % entry[1]
		button.pressed.connect(_on_unit_shield_pressed.bind(kind))
		unit_bar.add_child(button)
		unit_buttons[kind] = button
	var counts_hint := Label.new()
	counts_hint.name = "CountsHint"
	counts_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	unit_bar.add_child(counts_hint)
	council_button = Button.new()
	council_button.text = "⚑ Совет (C)"
	council_button.tooltip_text = "Военный совет: прокачка замка, наём отрядов и припасов"
	council_button.pressed.connect(func(): game.toggle_council())
	council_button.visible = false
	unit_bar.add_child(council_button)


func _on_unit_shield_pressed(kind: StringName) -> void:
	game.unit_commands._select_all_of_kind(kind)


## Живое количество солдат каждого типа (вызывается из game.update_ui).
func update_unit_counts() -> void:
	for entry in DEFENDER_KINDS:
		var kind: StringName = entry[0]
		var button: Button = unit_buttons.get(kind)
		if button == null:
			continue
		button.text = "%s: %d" % [entry[1], game._count_kind(kind)]


## ---------- Панель команд войск ----------

var command_bar: HBoxContainer


func _build_command_bar() -> void:
	command_bar = HBoxContainer.new()
	command_bar.add_theme_constant_override("separation", 6)
	command_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	command_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	command_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	command_bar.position.y -= 10.0
	add_child(command_bar)
	var commands := [
		["Держать позицию", func(): game.unit_commands.command_hold_position()],
		["Поиск и уничтожение", func(): game.unit_commands.command_search_destroy()],
		["Держать дистанцию", func(): game.unit_commands.command_stand_range()],
		["Плотный строй", func(): game.unit_commands.command_form_tight()],
		["Растянуться", func(): game.unit_commands.command_spread_line()],
		["На стены", func(): game.unit_commands.command_garrison_walls()],
		["Сойти со стен", func(): game.unit_commands.command_dismount_walls()],
		["Ворота", func(): game.unit_commands.command_toggle_gate()],
	]
	for command in commands:
		var button := Button.new()
		button.text = command[0]
		button.tooltip_text = "Работает с выделенными отрядами"
		button.pressed.connect(command[1])
		command_bar.add_child(button)


func _build_warning_feed() -> void:
	warning_feed = VBoxContainer.new()
	warning_feed.position = Vector2(12, 110)
	warning_feed.add_theme_constant_override("separation", 2)
	warning_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(warning_feed)


func add_warning(text: String) -> void:
	if warning_feed == null:
		return
	var label := Label.new()
	label.text = text
	label.modulate = Color(1.0, 0.9, 0.6)
	warning_feed.add_child(label)
	_warning_labels.append(label)
	# В ленте не больше 6 строк, старые гаснут и исчезают.
	var fade_timer := get_tree().create_timer(7.0)
	fade_timer.timeout.connect(func():
		if not is_instance_valid(label):
			return
		var tween := create_tween()
		tween.tween_property(label, "modulate:a", 0.0, 1.2)
		tween.tween_callback(label.queue_free))
	while _warning_labels.size() > 6:
		var old = _warning_labels.pop_front()
		if is_instance_valid(old):
			old.queue_free()


func _build_debug_panel() -> void:
	debug_panel = PanelContainer.new()
	debug_panel.visible = false
	debug_panel.position = Vector2(12, 320)
	debug_panel.custom_minimum_size = Vector2(340, 10)
	add_child(debug_panel)
	var layout := VBoxContainer.new()
	debug_panel.add_child(layout)
	var title := Label.new()
	title.text = "— DEV ПАНЕЛЬ (F3) —"
	layout.add_child(title)
	debug_label = Label.new()
	debug_label.text = ""
	layout.add_child(debug_label)


func set_debug_visible(value: bool) -> void:
	if debug_panel != null:
		debug_panel.visible = value


func update_debug(text: String) -> void:
	if debug_label != null:
		debug_label.text = text


func _build_help_panel() -> void:
	help_panel = PanelContainer.new()
	help_panel.visible = false
	help_panel.position = Vector2(380, 120)
	help_panel.custom_minimum_size = Vector2(360, 10)
	add_child(help_panel)
	var layout := VBoxContainer.new()
	help_panel.add_child(layout)
	var title := Label.new()
	title.text = "— УПРАВЛЕНИЕ —"
	layout.add_child(title)
	for line in [
		"ЛКМ — выделить отряд | ПКМ — приказ/снятие выделения",
		"Колесо — зум | WASD — камера | Esc — пауза | F11 — весь экран",
		"F1 — эта справка | F2 — сохранить (слот 1) | G — ворота",
		"U — галерея меню: все меню сразу (I — по одному,",
		"C — совет подкреплений (между волнами): разведка, отряды, припасы.",
		"Кнопки «Отряды» — выделить всех юнитов типа,",
		"Кнопки команд: держать позицию, поиск и уничтожение,",
		"держать дистанцию, плотный строй, растянуться (линией),",
		"на стены (через башни), сойти со стен.",
		"Юниты не проходят сквозь стены, воду и закрытые ворота.",
		"Со стен дальность атаки +30%, стрелки с земли почти не достают.",
		"DEV: F3 отладка, F4 начать волну, F5 зачистить врагов,",
		"F6 ресурсы, F7 урон замку, F8 ремонт, F9 ×3 время,",
		"F10 обоз, F12 заново"
	]:
		var label := Label.new()
		label.text = line
		layout.add_child(label)


func toggle_help() -> void:
	if help_panel != null:
		help_panel.visible = not help_panel.visible


func _build_save_panel() -> void:
	save_bar = HBoxContainer.new()
	save_bar.visible = false
	save_bar.position = Vector2(20, 90)
	add_child(save_bar)
	for slot in range(1, 4):
		var save_button := Button.new()
		save_button.text = "Слот %d: сохранить" % slot
		save_button.pressed.connect(game.save_slot.bind(slot))
		save_bar.add_child(save_button)
		var load_button := Button.new()
		load_button.text = "Загрузить %d" % slot
		load_button.pressed.connect(game.load_slot.bind(slot))
		save_bar.add_child(load_button)


func _build_pause_panel() -> void:
	pause_panel = PanelContainer.new()
	pause_panel.visible = false
	pause_panel.process_mode = Node.PROCESS_MODE_ALWAYS
	pause_panel.position = Vector2(420, 180)
	pause_panel.custom_minimum_size = Vector2(300, 220)
	add_child(pause_panel)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	pause_panel.add_child(layout)
	var title := Label.new()
	title.text = "Пауза"
	layout.add_child(title)
	_add_action_button(layout, "Продолжить", game.toggle_pause)
	_add_action_button(layout, "Сохранить игру", game.toggle_save_menu)
	_add_action_button(layout, "Заново", game.restart_current_game)


func _add_action_button(parent: Container, text: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.pressed.connect(callback)
	parent.add_child(button)
