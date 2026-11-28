@tool
class_name GameHUD
extends CanvasLayer
## HUD без кнопок на старте: ресурсы, фаза, лента событий, пауза (Esc).
## DEV: F3 — панель отладки, F1 — справка по горячим клавишам.

const PixelThemeScript = preload("res://scripts/pixel_art_theme.gd")
const WarningLineScene = preload("res://scenes/ui/hud_warning_line.tscn")

var game
var status_label: Label
var resource_label: Label
var phase_label: Label
var save_bar: HBoxContainer
var pause_panel: PanelContainer
var pixel_theme: Theme
var warning_feed: VBoxContainer
var warning_panel: PanelContainer
var debug_panel: PanelContainer
var debug_label: Label
var help_panel: PanelContainer
var help_scroll: ScrollContainer
var gold_value_label: Label
var food_value_label: Label
var population_value_label: Label
var arrows_value_label: Label
var armor_value_label: Label
var weapons_value_label: Label
var routes_button: Button
var course_status_panel: PanelContainer
var course_status_label: Label
var _warning_labels: Array = []


func _ready() -> void:
	if Engine.is_editor_hint():
		_apply_editor_preview()


func _apply_editor_preview() -> void:
	pixel_theme = PixelThemeScript.create_theme()
	var hud_root := get_node("HUDRoot") as Control
	hud_root.theme = pixel_theme
	for entry in [
		["GoldStat", "icon/gold"], ["FoodStat", "icon/food"],
		["PopulationStat", "icon/population"], ["ArrowsStat", "icon/arrows"],
		["ArmorStat", "icon/helmet"], ["WeaponsStat", "icon/sword"]
	]:
		var icon := get_node("HUDRoot/MainMargin/MainLayout/ResourcePanel/ResourceRow/%s/Icon" % entry[0]) as TextureRect
		if icon.texture == null:
			icon.texture = PixelThemeScript.frame_texture(&"icons", entry[1])
	var phase_icon := get_node("HUDRoot/MainMargin/MainLayout/PhasePanel/PhaseRow/PhaseIcon") as TextureRect
	if phase_icon.texture == null:
		phase_icon.texture = PixelThemeScript.frame_texture(&"icons", "icon/castle")
	var unit_icons := {
		"ShieldButton": "militia", "ArcherButton": "archer",
		"PikemanButton": "spearman", "LightSwordButton": "swordsman",
		"CrossbowButton": "crossbowman", "LightCavalryButton": "light_cavalry",
		"HeavyCavalryButton": "heavy_cavalry", "VarangianButton": "swordsman",
		"HorseArcherButton": "light_cavalry", "BogatyrButton": "heavy_cavalry"
	}
	for button_name in unit_icons:
		var button := get_node("HUDRoot/MainMargin/MainLayout/UnitBar/" + button_name) as Button
		if button.icon == null:
			button.icon = PixelThemeScript.frame_texture(
					&"icons", "portrait/%s" % unit_icons[button_name])
	var command_frames := [
		["HoldCommand", "defend"], ["AttackCommand", "attack"],
		["RangeCommand", "defend"], ["TightCommand", "gather"],
		["LineCommand", "scatter"], ["WallCommand", "defend"],
		["DismountCommand", "scatter"], ["GateCommand", "defend"]
	]
	for entry in command_frames:
		var button := get_node("HUDRoot/CommandBar/%s/Button" % entry[0]) as TextureButton
		var frame_prefix := "cmd/%s/rect/brown/" % entry[1]
		if button.texture_normal == null:
			button.texture_normal = PixelThemeScript.frame_texture(
					&"game_buttons", frame_prefix + "normal")
		if button.texture_hover == null:
			button.texture_hover = PixelThemeScript.frame_texture(
					&"game_buttons", frame_prefix + "hover")
		if button.texture_pressed == null:
			button.texture_pressed = PixelThemeScript.frame_texture(
					&"game_buttons", frame_prefix + "pressed")
		if button.texture_disabled == null:
			button.texture_disabled = PixelThemeScript.frame_texture(
					&"game_buttons", frame_prefix + "disabled")
	var icon_buttons := {
		"RoutesButton": "icon/trade",
		"CouncilButton": "icon/castle",
		"SaveSlot1": "icon/save", "SaveSlot2": "icon/save", "SaveSlot3": "icon/save",
		"LoadSlot1": "icon/load", "LoadSlot2": "icon/load", "LoadSlot3": "icon/load"
	}
	for button_path in icon_buttons:
		var button: Button
		if button_path == "RoutesButton":
			button = get_node("HUDRoot/RoutesButton") as Button
		elif button_path.begins_with("Save") or button_path.begins_with("Load"):
			button = get_node("HUDRoot/SaveBar/" + button_path) as Button
		else:
			button = get_node("HUDRoot/MainMargin/MainLayout/UnitBar/" + button_path) as Button
		if button.icon == null:
			button.icon = PixelThemeScript.frame_texture(&"icons", icon_buttons[button_path])
	for entry in [
		["ContinueButton", "icon/play"], ["RoutesButton", "icon/trade"],
		["SaveButton", "icon/save"], ["RestartButton", "icon/battle"]
	]:
		var button := get_node("HUDRoot/PausePanel/Layout/" + entry[0]) as Button
		if button.icon == null:
			button.icon = PixelThemeScript.frame_texture(&"icons", entry[1])


func setup(game_node: Node, _commands) -> void:
	game = game_node
	process_mode = Node.PROCESS_MODE_ALWAYS
	pixel_theme = PixelThemeScript.create_theme()
	_build()


func _build() -> void:
	var hud_root := get_node("HUDRoot") as Control
	hud_root.theme = pixel_theme
	hud_root.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	resource_label = get_node("HUDRoot/MainMargin/MainLayout/ResourceSummary") as Label
	_build_resource_panel(get_node("HUDRoot/MainMargin/MainLayout/ResourcePanel") as Container)
	course_status_panel = get_node("HUDRoot/MainMargin/MainLayout/CourseStatusPanel") as PanelContainer
	course_status_label = get_node("HUDRoot/MainMargin/MainLayout/CourseStatusPanel/CourseStatusLabel") as Label
	course_status_panel.theme = pixel_theme
	course_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	phase_label = get_node("HUDRoot/MainMargin/MainLayout/PhasePanel/PhaseRow/PhaseLabel") as Label
	phase_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var phase_icon := get_node("HUDRoot/MainMargin/MainLayout/PhasePanel/PhaseRow/PhaseIcon") as TextureRect
	if phase_icon.texture == null:
		phase_icon.texture = PixelThemeScript.frame_texture(&"icons", "icon/castle")
	status_label = get_node("HUDRoot/MainMargin/MainLayout/StatusLabel") as Label

	_build_unit_bar(get_node("HUDRoot/MainMargin/MainLayout/UnitBar") as Container)
	_build_command_bar()
	_build_routes_button()
	_build_warning_feed()
	_build_debug_panel()
	_build_help_panel()
	_build_save_panel()
	_build_pause_panel()
	get_viewport().size_changed.connect(_layout_overlays)
	_layout_overlays()


func _build_resource_panel(parent: Container) -> void:
	var panel := parent as PanelContainer
	panel.theme = pixel_theme
	gold_value_label = _configure_resource_stat(panel, "GoldStat", "icon/gold", "Золото")
	food_value_label = _configure_resource_stat(panel, "FoodStat", "icon/food", "Еда")
	population_value_label = _configure_resource_stat(
			panel, "PopulationStat", "icon/population", "Жители")
	arrows_value_label = _configure_resource_stat(panel, "ArrowsStat", "icon/arrows", "Стрелы")
	armor_value_label = _configure_resource_stat(panel, "ArmorStat", "icon/helmet", "Броня")
	weapons_value_label = _configure_resource_stat(panel, "WeaponsStat", "icon/sword", "Оружие")


func _configure_resource_stat(parent: Node, stat_name: String,
		icon_name: String, label_text: String) -> Label:
	var stat := parent.get_node("ResourceRow/" + stat_name)
	var icon := stat.get_node("Icon") as TextureRect
	if icon.texture == null:
		icon.texture = PixelThemeScript.frame_texture(&"icons", icon_name)
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return stat.get_node("Value") as Label


func update_resource_display() -> void:
	gold_value_label.text = "Золото: %d" % int(game.resources["gold"])
	food_value_label.text = "Еда: %d" % int(game.resources["food"])
	population_value_label.text = "Жители: %d" % int(game.resources["population"])
	arrows_value_label.text = "Стрелы: %d" % int(game.supply_stocks["arrows"])
	armor_value_label.text = "Броня: %d" % int(game.supply_stocks["armor"])
	weapons_value_label.text = "Оружие: %d" % int(game.supply_stocks["weapons"])


func update_course_display() -> void:
	if course_status_label == null:
		return
	var campaign_enabled: bool = game.course_manager != null \
			and game.course_manager.enabled
	course_status_panel.visible = campaign_enabled
	if not campaign_enabled:
		return
	var course: PoliticalCourseManager = game.course_manager
	course_status_label.text = "Воля: %d   ·   Дружина: %d   Земля: %d   Церковь: %d" % [
		course.will, int(course.axes.get("d", 0)), int(course.axes.get("z", 0)),
		int(course.axes.get("c", 0))]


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
	[&"varangian", "Варяги"],
	[&"horse_archer", "Конные лучники"],
	[&"bogatyr", "Добрыня Никитич"],
]


func _build_unit_bar(parent: Container) -> void:
	unit_bar = parent as HBoxContainer
	unit_bar.add_theme_constant_override("separation", 6)
	var button_nodes := {
		&"shield": "ShieldButton",
		&"archer": "ArcherButton",
		&"pikeman": "PikemanButton",
		&"light_sword": "LightSwordButton",
		&"crossbow": "CrossbowButton",
		&"light_cavalry": "LightCavalryButton",
		&"heavy_cavalry": "HeavyCavalryButton",
		&"varangian": "VarangianButton",
		&"horse_archer": "HorseArcherButton",
		&"bogatyr": "BogatyrButton",
	}
	for entry in DEFENDER_KINDS:
		var kind: StringName = entry[0]
		var button := unit_bar.get_node(button_nodes[kind]) as Button
		if button.icon == null:
			button.icon = PixelThemeScript.frame_texture(&"icons",
					"portrait/%s" % _portrait_for_kind(kind))
		button.tooltip_text = "Клик — выделить всех: %s (двойной клик по юниту тоже работает)" % entry[1]
		button.pressed.connect(_on_unit_shield_pressed.bind(kind))
		unit_buttons[kind] = button
	var counts_hint := unit_bar.get_node("CountsHint") as Label
	counts_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	council_button = unit_bar.get_node("CouncilButton") as Button
	if council_button.icon == null:
		council_button.icon = PixelThemeScript.frame_texture(&"icons", "icon/castle")
	council_button.tooltip_text = "Военный совет: прокачка замка, наём отрядов и припасов"
	council_button.pressed.connect(func(): game.toggle_council())
	council_button.visible = false


func _portrait_for_kind(kind: StringName) -> String:
	match kind:
		&"light_sword":
			return "swordsman"
		&"pikeman":
			return "spearman"
		&"crossbow":
			return "crossbowman"
		&"shield":
			return "militia"
		&"varangian":
			return "swordsman"
		&"horse_archer":
			return "light_cavalry"
		&"bogatyr":
			return "heavy_cavalry"
	return str(kind)


func _on_unit_shield_pressed(kind: StringName) -> void:
	game.unit_commands._select_all_of_kind(kind)


## Живое количество солдат каждого типа (вызывается из game.update_ui).
func update_unit_counts() -> void:
	for entry in DEFENDER_KINDS:
		var kind: StringName = entry[0]
		var button: Button = unit_buttons.get(kind)
		if button == null:
			continue
		var count: int = game._count_kind(kind)
		button.visible = count > 0 and game.course_manager != null \
				and game.course_manager.is_unit_unlocked(str(kind))
		button.text = str(count)


## ---------- Панель команд войск ----------

var command_bar: HBoxContainer


func _build_command_bar() -> void:
	command_bar = get_node("HUDRoot/CommandBar") as HBoxContainer
	command_bar.theme = pixel_theme
	command_bar.add_theme_constant_override("separation", 6)
	command_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	command_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	command_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	command_bar.position.y -= 10.0
	var commands := [
		["Позиция — удерживать строй", "Позиция", "defend",
				func(): game.unit_commands.command_hold_position()],
		["Атака — искать и уничтожать", "Атака", "attack",
				func(): game.unit_commands.command_search_destroy()],
		["Дистанция — держать рубеж", "Дистанция", "defend",
				func(): game.unit_commands.command_stand_range()],
		["Плотный строй", "Строй", "gather",
				func(): game.unit_commands.command_form_tight()],
		["Линия — растянуть отряд", "Линия", "scatter",
				func(): game.unit_commands.command_spread_line()],
		["На стены — занять башни", "На стены", "defend",
				func(): game.unit_commands.command_garrison_walls()],
		["Сойти со стен", "Сойти", "scatter",
				func(): game.unit_commands.command_dismount_walls()],
		["Ворота — открыть или закрыть", "Ворота", "defend",
				func(): game.unit_commands.command_toggle_gate()],
	]
	var command_nodes := [
		"HoldCommand", "AttackCommand", "RangeCommand", "TightCommand",
		"LineCommand", "WallCommand", "DismountCommand", "GateCommand"
	]
	for index in commands.size():
		var command: Array = commands[index]
		var item := command_bar.get_node(command_nodes[index]) as VBoxContainer
		var button := item.get_node("Button") as TextureButton
		var sprite_prefix := "cmd/%s/rect/brown/" % command[2]
		if button.texture_normal == null:
			button.texture_normal = PixelThemeScript.frame_texture(&"game_buttons",
					sprite_prefix + "normal")
		if button.texture_hover == null:
			button.texture_hover = PixelThemeScript.frame_texture(&"game_buttons",
					sprite_prefix + "hover")
		if button.texture_pressed == null:
			button.texture_pressed = PixelThemeScript.frame_texture(&"game_buttons",
					sprite_prefix + "pressed")
		if button.texture_disabled == null:
			button.texture_disabled = PixelThemeScript.frame_texture(&"game_buttons",
					sprite_prefix + "disabled")
		button.tooltip_text = "%s\nРаботает с выделенными отрядами" % command[0]
		button.pressed.connect(command[3])
		var label := item.get_node("Label") as Label
		label.text = command[1]


func _build_routes_button() -> void:
	routes_button = get_node("HUDRoot/RoutesButton") as Button
	routes_button.theme = pixel_theme
	if routes_button.icon == null:
		routes_button.icon = PixelThemeScript.frame_texture(&"icons", "icon/trade")
	routes_button.custom_minimum_size = Vector2(52.0, 52.0)
	routes_button.tooltip_text = "Карта поставок между городами (M)"
	routes_button.pressed.connect(game.toggle_supply_routes)


func _build_warning_feed() -> void:
	warning_panel = get_node("HUDRoot/WarningPanel") as PanelContainer
	warning_panel.theme = pixel_theme
	warning_panel.custom_minimum_size = Vector2(380.0, 0.0)
	warning_feed = get_node("HUDRoot/WarningPanel/WarningFeed") as VBoxContainer
	warning_feed.add_theme_constant_override("separation", 2)
	warning_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE


func add_warning(text: String) -> void:
	if warning_feed == null:
		return
	warning_panel.visible = true
	var label := WarningLineScene.instantiate() as Label
	label.text = text
	label.custom_minimum_size.x = maxf(0.0, warning_panel.custom_minimum_size.x - 32.0)
	warning_feed.add_child(label)
	_warning_labels.append(label)
	# В ленте не больше 6 строк, старые гаснут и исчезают.
	var fade_timer := get_tree().create_timer(7.0)
	fade_timer.timeout.connect(func():
		if not is_instance_valid(label):
			return
		var tween := create_tween()
		tween.tween_property(label, "modulate:a", 0.0, 1.2)
		tween.tween_callback(func():
			_warning_labels.erase(label)
			label.queue_free()
			if _warning_labels.is_empty() and is_instance_valid(warning_panel):
				warning_panel.visible = false))
	while _warning_labels.size() > 6:
		var old = _warning_labels.pop_front()
		if is_instance_valid(old):
			old.queue_free()


func _build_debug_panel() -> void:
	debug_panel = get_node("HUDRoot/DebugPanel") as PanelContainer
	debug_panel.theme = pixel_theme
	debug_panel.custom_minimum_size = Vector2(340, 10)
	debug_label = get_node("HUDRoot/DebugPanel/Layout/DebugLabel") as Label


func set_debug_visible(value: bool) -> void:
	if debug_panel != null:
		debug_panel.visible = value


func update_debug(text: String) -> void:
	if debug_label != null:
		debug_label.text = text


func _build_help_panel() -> void:
	help_panel = get_node("HUDRoot/HelpPanel") as PanelContainer
	help_panel.theme = pixel_theme
	help_scroll = get_node("HUDRoot/HelpPanel/Layout/HelpScroll") as ScrollContainer
	help_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	help_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var help_content := get_node("HUDRoot/HelpPanel/Layout/HelpScroll/HelpContent") as VBoxContainer
	help_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	help_content.add_theme_constant_override("separation", 2)


func _layout_overlays() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	if help_panel != null:
		var help_size := Vector2(
				minf(700.0, maxf(320.0, viewport_size.x - 32.0)),
				minf(460.0, maxf(260.0, viewport_size.y - 64.0)))
		help_panel.custom_minimum_size = help_size
		help_panel.size = help_size
		help_panel.position = Vector2((viewport_size.x - help_size.x) * 0.5, 32.0)
		help_scroll.custom_minimum_size.y = maxf(180.0, help_size.y - 48.0)
	if warning_panel != null:
		var warning_width := minf(420.0, maxf(240.0, viewport_size.x - 24.0))
		warning_panel.custom_minimum_size.x = warning_width
		warning_feed.custom_minimum_size.x = warning_width - 32.0
		for child in warning_feed.get_children():
			if child is Label:
				child.custom_minimum_size.x = warning_width - 32.0
	if pause_panel != null:
		var pause_size := Vector2(
				minf(380.0, maxf(240.0, viewport_size.x - 32.0)),
				minf(320.0, maxf(220.0, viewport_size.y - 32.0)))
		pause_panel.custom_minimum_size = pause_size
		pause_panel.size = pause_size
		pause_panel.position = (viewport_size - pause_size) * 0.5


func toggle_help() -> void:
	if help_panel != null:
		help_panel.visible = not help_panel.visible


func _build_save_panel() -> void:
	save_bar = get_node("HUDRoot/SaveBar") as HBoxContainer
	save_bar.theme = pixel_theme
	for slot in range(1, 4):
		var save_button := save_bar.get_node("SaveSlot%d" % slot) as Button
		if save_button.icon == null:
			save_button.icon = PixelThemeScript.frame_texture(&"icons", "icon/save")
		save_button.pressed.connect(game.save_slot.bind(slot))
		var load_button := save_bar.get_node("LoadSlot%d" % slot) as Button
		if load_button.icon == null:
			load_button.icon = PixelThemeScript.frame_texture(&"icons", "icon/load")
		load_button.pressed.connect(game.load_slot.bind(slot))


func _build_pause_panel() -> void:
	pause_panel = get_node("HUDRoot/PausePanel") as PanelContainer
	pause_panel.theme = pixel_theme
	pause_panel.add_theme_stylebox_override("panel",
			PixelThemeScript.panel_style(&"pause_trade", "pause/panel"))
	pause_panel.process_mode = Node.PROCESS_MODE_ALWAYS
	pause_panel.custom_minimum_size = Vector2(380, 320)
	var layout := get_node("HUDRoot/PausePanel/Layout") as VBoxContainer
	var buttons := [
		["ContinueButton", "icon/play", game.toggle_pause],
		["RoutesButton", "icon/trade", game.toggle_supply_routes],
		["SaveButton", "icon/save", game.toggle_save_menu],
		["RestartButton", "icon/battle", game.restart_current_game],
	]
	for entry in buttons:
		var button := layout.get_node(entry[0]) as Button
		if button.icon == null:
			button.icon = PixelThemeScript.frame_texture(&"icons", entry[1])
		button.pressed.connect(entry[2])
