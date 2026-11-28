@tool
class_name ReinforcementCouncil
extends CanvasLayer
## Военный совет: меню прокачки между волнами (открывается автоматически
## после отражённой волны, кнопкой «⚑ Совет» или клавишей C).
## Вкладки:
##   Улучшения — постоянная прокачка партии (стены, гарнизон, стрельба,
##               кузница, боевой дух, амбар), уровни живут до конца партии.
##   Отряды    — наём подкреплений: колонна марширует и входит с южной дороги.
##   Припасы   — еда и стековые бонусы (стрелы/броня/оружие).
##   Курс      — политические фокусы и летопись похода.
## Экран ставит игру на паузу (get_tree().paused), колонны продолжают идти.

const PixelThemeScript = preload("res://scripts/pixel_art_theme.gd")
const UPGRADE_BRANCHES := [
	{"id": "defense", "label": "ОБОРОНА", "icon": "icon/shield"},
	{"id": "army", "label": "ВОЙСКО", "icon": "icon/sword"},
	{"id": "economy", "label": "СНАБЖЕНИЕ", "icon": "icon/food"},
]

## Отряды на заказ: kind, метка, размер отряда [мин, макс], цена за бойца.
const UNIT_KINDS := [
	{"kind": "shield", "label": "Пехота со щитом", "count": [8, 14], "cost": 8},
	{"kind": "archer", "label": "Лучники", "count": [6, 12], "cost": 12},
	{"kind": "pikeman", "label": "Копейщики", "count": [6, 10], "cost": 14},
	{"kind": "light_sword", "label": "Мечники", "count": [5, 9], "cost": 16},
	{"kind": "crossbow", "label": "Арбалетчики", "count": [4, 8], "cost": 18},
	{"kind": "light_cavalry", "label": "Лёгкая конница", "count": [3, 6], "cost": 26},
	{"kind": "heavy_cavalry", "label": "Тяжёлая конница", "count": [2, 4], "cost": 42},
	{"kind": "varangian", "label": "Варяжские гридни", "count": [4, 8], "cost": 32},
	{"kind": "horse_archer", "label": "Конные лучники", "count": [4, 6], "cost": 30},
	{"kind": "bogatyr", "label": "Добрыня Никитич", "count": [1, 1], "cost": 90},
]
## Припасы: type, метка, количество, цена, описание эффекта.
const SUPPLY_TYPES := [
	{"type": "food", "label": "Обоз с едой", "amount": 100, "cost": 25,
		"effect": "+100 еды в казну"},
	{"type": "arrows", "label": "Стрелы", "amount": 1, "cost": 20,
		"effect": "лучники и арбалетчики +8% урона (стак)"},
	{"type": "armor", "label": "Броня", "amount": 1, "cost": 25,
		"effect": "гарнизон +3% блока (стак)"},
	{"type": "weapons", "label": "Оружие", "amount": 1, "cost": 25,
		"effect": "гарнизон +5% урона (стак)"},
]
## Имена наёмных отрядов (откуда вышла колонна) — для духа и журнала.
const COLUMN_NAMES := [
	"Оукхолла", "Вестгейта", "Милбрука", "Стонхэвена", "Истмилла", "Грейстоуна",
	"Элмвуда", "Ривтона", "Брайерхилла", "Фарнхэма", "Дансфорда", "Хейлоу",
]

var game
var rng := RandomNumberGenerator.new()
var columns: Array = []  # марширующие колонны подкреплений
var used_names: Array = []
var active_tab := 0

var theme: Theme
var header_label: Label
var gold_label: Label
var status_label: Label
var columns_label: Label
var tab_buttons: Array = []
var content_scroll: ScrollContainer
var content_box: VBoxContainer


func _ready() -> void:
	if not Engine.is_editor_hint():
		return
	var preview_theme := PixelThemeScript.create_theme()
	var panel := get_node("Center/Panel") as PanelContainer
	panel.theme = preview_theme
	var gold_icon := get_node("Center/Panel/Margin/Layout/GoldRow/GoldIcon") as TextureRect
	if gold_icon.texture == null:
		gold_icon.texture = PixelThemeScript.frame_texture(&"icons", "icon/gold")
	var tab_names := ["UpgradeTab", "UnitsTab", "SuppliesTab", "CourseTab"]
	var tab_icons := ["icon/hammer", "icon/shield", "icon/warehouse", "icon/flag"]
	for index in tab_names.size():
		var button := get_node("Center/Panel/Margin/Layout/TabRow/" + tab_names[index]) as Button
		if button.icon == null:
			button.icon = PixelThemeScript.frame_texture(&"icons", tab_icons[index])
	var close_button := get_node("Center/Panel/Margin/Layout/CloseRow/CloseButton") as Button
	if close_button.icon == null:
		close_button.icon = PixelThemeScript.frame_texture(&"icons", "icon/play")


func setup(game_node) -> void:
	game = game_node
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	visible = false
	rng.randomize()
	theme = PixelThemeScript.create_theme()
	_build_ui()


func open(header_text: String) -> void:
	Sfx.play("ui_open_panel")
	visible = true
	get_tree().paused = true
	header_label.text = header_text
	_update_gold_label()
	_rebuild_content()
	status_label.text = "Прокачайте замок, наймите отряды или закупите припасы"


func close() -> void:
	Sfx.play("ui_close_panel")
	visible = false
	get_tree().paused = false
	if game.course_manager != null:
		game.course_manager.release_queued_events()


func open_for_wave() -> void:
	open("⚑ Военный совет — волна %d отражена" % game.wave)
	if game.course_manager != null and game.course_manager.enabled:
		_select_tab(3)


func refresh_campaign_tab() -> void:
	if tab_buttons.size() > 3:
		tab_buttons[3].visible = game.campaign_mode
	if not game.campaign_mode and active_tab == 3:
		_select_tab(0)


func _process(delta: float) -> void:
	if game == null or game.paused:
		return
	# Колонны маршируют в реальном времени: и пока открыт совет, и в бою.
	var arrived: Array = []
	for column in columns:
		column["elapsed"] = float(column["elapsed"]) + delta
		if float(column["elapsed"]) >= float(column["travel_time"]):
			arrived.append(column)
	for column in arrived:
		columns.erase(column)
		_on_column_arrived(column)
	if visible and not columns.is_empty():
		_update_columns_label()


func _on_column_arrived(column: Dictionary) -> void:
	game.on_reinforcement_arrived(column["payload"], str(column["name"]))
	if visible:
		status_label.text = "🚩 Колонна из %s прибыла на поле боя" % column["name"]


## ---------- Постройка интерфейса ----------

func _build_ui() -> void:
	var panel := get_node("Center/Panel") as PanelContainer
	panel.theme = theme
	var viewport_size := get_viewport().get_visible_rect().size
	panel.custom_minimum_size = Vector2(
			maxf(320.0, minf(1120.0, viewport_size.x - 32.0)),
			maxf(320.0, minf(650.0, viewport_size.y - 32.0)))
	var margin := get_node("Center/Panel/Margin") as MarginContainer
	margin.theme = theme
	margin.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	header_label = get_node("Center/Panel/Margin/Layout/HeaderLabel") as Label
	gold_label = get_node("Center/Panel/Margin/Layout/GoldRow/GoldLabel") as Label
	var gold_icon := get_node("Center/Panel/Margin/Layout/GoldRow/GoldIcon") as TextureRect
	if gold_icon.texture == null:
		gold_icon.texture = PixelThemeScript.frame_texture(&"icons", "icon/gold")
	var tab_row := get_node("Center/Panel/Margin/Layout/TabRow") as HBoxContainer
	var titles := [
		["Улучшения", "icon/hammer"],
		["Отряды", "icon/shield"],
		["Припасы", "icon/warehouse"],
		["Курс", "icon/flag"]
	]
	for index in titles.size():
		var tab_names := ["UpgradeTab", "UnitsTab", "SuppliesTab", "CourseTab"]
		var button := tab_row.get_node(tab_names[index]) as Button
		if button.icon == null:
			button.icon = PixelThemeScript.frame_texture(&"icons", titles[index][1])
		button.pressed.connect(_select_tab.bind(index))
		tab_buttons.append(button)
		if index == 3:
			button.visible = game.campaign_mode

	content_scroll = get_node("Center/Panel/Margin/Layout/ContentScroll") as ScrollContainer
	content_scroll.custom_minimum_size = Vector2(
			0.0, maxf(120.0, minf(260.0, viewport_size.y - 440.0)))
	content_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content_box = get_node("Center/Panel/Margin/Layout/ContentScroll/ContentBox") as VBoxContainer
	content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_box.add_theme_constant_override("separation", 4)
	columns_label = get_node("Center/Panel/Margin/Layout/ColumnsLabel") as Label
	status_label = get_node("Center/Panel/Margin/Layout/StatusLabel") as Label
	var close_button := get_node("Center/Panel/Margin/Layout/CloseRow/CloseButton") as Button
	if close_button.icon == null:
		close_button.icon = PixelThemeScript.frame_texture(&"icons", "icon/play")
	close_button.pressed.connect(close)


func _select_tab(index: int) -> void:
	active_tab = index
	for button_index in tab_buttons.size():
		var button: Button = tab_buttons[button_index]
		button.button_pressed = button_index == index
	_rebuild_content()


## ---------- Содержимое вкладок ----------

func _rebuild_content() -> void:
	for child in content_box.get_children():
		child.queue_free()
	match active_tab:
		0: _build_upgrades_tab()
		1: _build_hire_tab()
		2: _build_supplies_tab()
		3: _build_course_tab()
		_: _build_upgrades_tab()
	_update_columns_label()


## Вкладка «Улучшения»: постоянная прокачка из каталога игры.
func _build_upgrades_tab() -> void:
	var catalog: Array = game.UPGRADE_CATALOG
	for branch: Dictionary in UPGRADE_BRANCHES:
		var heading := HBoxContainer.new()
		heading.add_theme_constant_override("separation", 6)
		_add_icon(heading, str(branch["icon"]))
		var heading_label := Label.new()
		heading_label.text = str(branch["label"])
		heading_label.add_theme_font_size_override("font_size", 15)
		heading.add_child(heading_label)
		content_box.add_child(heading)
		for spec: Dictionary in catalog:
			if str(spec.get("branch", "")) != str(branch["id"]):
				continue
			var upgrade_id := str(spec["id"])
			var level := int(game.upgrade_levels.get(upgrade_id, 0))
			var max_level := int(spec["levels"])
			var row_panel := _make_row()
			var row := row_panel.get_child(0) as HBoxContainer
			_add_icon(row, _upgrade_icon(upgrade_id))
			var info := VBoxContainer.new()
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			info.add_theme_constant_override("separation", 1)
			row.add_child(info)
			var pips := ""
			for i in max_level:
				pips += "●" if i < level else "○"
			var title := Label.new()
			title.text = "%s  %s" % [str(spec["label"]), pips]
			info.add_child(title)
			var desc := Label.new()
			desc.text = str(spec["desc"])
			desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			var lock_reason := _upgrade_lock_text(spec)
			if not lock_reason.is_empty():
				desc.text += "\n" + lock_reason
			info.add_child(desc)
			var button := Button.new()
			button.custom_minimum_size = Vector2(190.0, 0.0)
			if level >= max_level:
				button.text = "Максимум"
				button.disabled = true
			elif not game.upgrade_requirements_met(upgrade_id):
				button.text = "Закрыто"
				button.tooltip_text = lock_reason
				button.disabled = true
			else:
				var price := int(spec["cost"][level])
				button.text = "Улучшить — %d золота" % price
				button.disabled = int(game.resources["gold"]) < price
				button.pressed.connect(_on_upgrade_pressed.bind(upgrade_id))
			row.add_child(button)
			content_box.add_child(row_panel)


func _upgrade_lock_text(spec: Dictionary) -> String:
	if int(game.upgrade_levels.get(str(spec["id"]), 0)) > 0:
		return ""
	var requirements: Dictionary = spec.get("requires", {})
	for prerequisite_id in requirements:
		var required_level := int(requirements[prerequisite_id])
		var current_level := int(game.upgrade_levels.get(str(prerequisite_id), 0))
		if current_level < required_level:
			return "Сначала улучшите «%s» до уровня %d" % [
				_upgrade_label(str(prerequisite_id)), required_level]
	return ""


func _on_upgrade_pressed(id: String) -> void:
	if game.apply_upgrade(id):
		status_label.text = "Улучшение применено: %s" % _upgrade_label(id)
		_update_gold_label()
		_rebuild_content()
	else:
		status_label.text = "Не хватает золота или улучшение максимально"


func _upgrade_label(id: String) -> String:
	for spec in game.UPGRADE_CATALOG:
		if str(spec["id"]) == id:
			return str(spec["label"])
	return id


## Вкладка «Отряды»: наём колонн подкреплений (фиксированный размер отряда).
func _build_hire_tab() -> void:
	for spec: Dictionary in UNIT_KINDS:
		if _is_course_unit(str(spec["kind"])) \
				and not game.course_manager.is_unit_unlocked(str(spec["kind"])):
			continue
		var squad_min := int(spec["count"][0])
		var squad_max := int(spec["count"][1])
		var squad := ceili((squad_min + squad_max) / 2.0)
		var unit_cost := _unit_price(str(spec["kind"]), int(spec["cost"]))
		var price := unit_cost * squad
		var row_panel := _make_row()
		var row := row_panel.get_child(0) as HBoxContainer
		_add_icon(row, _portrait_for_kind(str(spec["kind"])))
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 1)
		row.add_child(info)
		var title := Label.new()
		title.text = "%s ×%d" % [str(spec["label"]), squad]
		info.add_child(title)
		var desc := Label.new()
		desc.text = "%d золота за бойца · колонна придёт с южной дороги" % unit_cost
		info.add_child(desc)
		var button := Button.new()
		button.custom_minimum_size = Vector2(210, 0)
		button.text = "Нанять — %d золота" % price
		button.disabled = int(game.resources["gold"]) < price
		button.pressed.connect(order_units.bind(str(spec["kind"]), squad))
		row.add_child(button)
		content_box.add_child(row_panel)


## Вкладка «Припасы»: еда и стековые бонусы гарнизону.
func _build_supplies_tab() -> void:
	for supply: Dictionary in SUPPLY_TYPES:
		var row_panel := _make_row()
		var row := row_panel.get_child(0) as HBoxContainer
		_add_icon(row, _supply_icon(str(supply["type"])))
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 1)
		row.add_child(info)
		var title := Label.new()
		title.text = "%s +%d" % [str(supply["label"]), int(supply["amount"])]
		info.add_child(title)
		var desc := Label.new()
		desc.text = "%s · %d золота" % [str(supply["effect"]), int(supply["cost"])]
		info.add_child(desc)
		var button := Button.new()
		button.custom_minimum_size = Vector2(210, 0)
		button.text = "Заказать — %d золота" % int(supply["cost"])
		button.disabled = int(game.resources["gold"]) < int(supply["cost"])
		button.pressed.connect(order_supply.bind(str(supply["type"])))
		row.add_child(button)
		content_box.add_child(row_panel)


func _build_course_tab() -> void:
	var manager: PoliticalCourseManager = game.course_manager
	if manager == null or not manager.enabled:
		var unavailable := Label.new()
		unavailable.text = "Политический курс доступен только в режиме «Поход Владимира»."
		content_box.add_child(unavailable)
		return

	var summary := Label.new()
	var active_text := "Нет активного курса"
	if not manager.active_course_id.is_empty():
		var active_node: Dictionary = manager.get_course_nodes()[
				manager.active_course_id]
		active_text = "В работе: %s · осталось волн: %d" % [
			str(active_node.get("name", manager.active_course_id)),
			manager.waves_remaining]
	summary.text = "%d год · Воля: %d · Дружина %d / Земля %d / Церковь %d · %s" % [
		manager.get_available_year(), manager.will, int(manager.axes.get("d", 0)),
		int(manager.axes.get("z", 0)), int(manager.axes.get("c", 0)), active_text]
	summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content_box.add_child(summary)

	for branch: Dictionary in manager.get_branches():
		var branch_id := str(branch.get("id", ""))
		var heading := HBoxContainer.new()
		heading.add_theme_constant_override("separation", 6)
		_add_icon(heading, str(branch.get("icon", "icon/flag")))
		var heading_label := Label.new()
		heading_label.text = str(branch.get("name", branch_id)).to_upper()
		heading_label.add_theme_font_size_override("font_size", 15)
		heading.add_child(heading_label)
		content_box.add_child(heading)
		for node: Dictionary in manager.get_branch_nodes(branch_id):
			_add_course_row(manager, node)

	var history: Array = manager.get_chronicle()
	if not history.is_empty():
		var history_title := Label.new()
		history_title.text = "Летопись похода"
		history_title.add_theme_font_size_override("font_size", 15)
		content_box.add_child(history_title)
		for index in range(maxi(0, history.size() - 8), history.size()):
			var entry := Label.new()
			entry.text = str(history[index])
			entry.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			content_box.add_child(entry)


func _add_course_row(manager: PoliticalCourseManager, node: Dictionary) -> void:
	var node_id := str(node.get("id", ""))
	var node_state := manager.get_node_state(node_id)
	var row_panel := _make_row()
	var row := row_panel.get_child(0) as HBoxContainer
	_add_icon(row, "icon/crown" if node.get("waves", 1) > 1 else "icon/flag")
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 1)
	row.add_child(info)
	var title := Label.new()
	title.text = "%s · %s · %d Воли · %d волн" % [
		str(node.get("name", node_id)), str(node.get("year", "")),
		int(node.get("cost", 0)), int(node.get("waves", 1))]
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(title)
	var description := Label.new()
	description.text = str(node.get("description", ""))
	if node_state in ["locked", "excluded"]:
		description.text += "\n" + manager.get_lock_reason(node_id)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.add_theme_font_size_override("font_size", 12)
	info.add_child(description)
	var button := Button.new()
	button.custom_minimum_size = Vector2(150.0, 0.0)
	match node_state:
		"available":
			button.text = "Начать курс"
		"active":
			button.text = "Идёт: %d волн" % manager.waves_remaining
		"completed":
			button.text = "Завершён"
		"excluded":
			button.text = "Закрыт"
		_:
			button.text = "Недоступен"
			button.tooltip_text = manager.get_lock_reason(node_id)
	button.disabled = node_state != "available"
	button.pressed.connect(_start_course.bind(node_id))
	row.add_child(button)
	content_box.add_child(row_panel)


func _start_course(node_id: String) -> void:
	if game.course_manager.start_course(node_id):
		status_label.text = "Курс начат. Он завершится после указанного числа волн."
		_update_gold_label()
		_rebuild_content()
	else:
		status_label.text = game.course_manager.get_lock_reason(node_id)


func _make_row() -> PanelContainer:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel",
			PixelThemeScript.panel_style(&"ui", "panel/inset"))
	var inner := HBoxContainer.new()
	inner.add_theme_constant_override("separation", 8)
	row.add_child(inner)
	return row


func _add_icon(parent: HBoxContainer, frame_name: String) -> void:
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(36.0, 36.0)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.texture = PixelThemeScript.frame_texture(&"icons", frame_name)
	parent.add_child(icon)


func _upgrade_icon(id: String) -> String:
	match id:
		"walls":
			return "icon/castle"
		"garrison":
			return "icon/shield"
		"marksmen":
			return "icon/bow"
		"smithy":
			return "icon/sword"
		"spirit":
			return "icon/battle"
		_:
			return "icon/food"


func _portrait_for_kind(kind: String) -> String:
	match kind:
		"shield":
			return "portrait/militia"
		"light_sword":
			return "portrait/swordsman"
		"pikeman":
			return "portrait/spearman"
		"crossbow":
			return "portrait/crossbowman"
		"archer":
			return "portrait/archer"
		"light_cavalry":
			return "portrait/light_cavalry"
		"heavy_cavalry":
			return "portrait/heavy_cavalry"
		"varangian":
			return "portrait/swordsman"
		"horse_archer":
			return "portrait/light_cavalry"
		"bogatyr":
			return "portrait/heavy_cavalry"
	return "portrait/militia"


func _supply_icon(supply_type: String) -> String:
	match supply_type:
		"food":
			return "icon/food"
		"arrows":
			return "icon/arrows"
		"armor":
			return "icon/helmet"
		_:
			return "icon/sword"


## ---------- Заказ отрядов и припасов ----------

func order_units(unit_kind: String, squad: int) -> void:
	var spec: Dictionary = {}
	for entry in UNIT_KINDS:
		if str(entry["kind"]) == unit_kind:
			spec = entry
			break
	if spec.is_empty() or squad <= 0:
		return
	if _is_course_unit(unit_kind) and not game.course_manager.is_unit_unlocked(unit_kind):
		status_label.text = "Этот отряд ещё не открыт политическим курсом"
		return
	var price := _unit_price(unit_kind, int(spec["cost"])) * squad
	if int(game.resources["gold"]) < price:
		status_label.text = "Не хватает золота: нужно %d, есть %d" % [
			price, int(game.resources["gold"])]
		return
	game.resources["gold"] = int(game.resources["gold"]) - price
	_launch_column({"units": [{"kind": unit_kind, "count": squad}], "supplies": []},
			"🛡 %s ×%d" % [str(spec["label"]), squad])


func order_supply(supply_type: String) -> void:
	var supply: Dictionary = {}
	for entry in SUPPLY_TYPES:
		if str(entry["type"]) == supply_type:
			supply = entry
			break
	if supply.is_empty():
		return
	if int(game.resources["gold"]) < int(supply["cost"]):
		status_label.text = "Не хватает золота: нужно %d, есть %d" % [
			int(supply["cost"]), int(game.resources["gold"])]
		return
	game.resources["gold"] = int(game.resources["gold"]) - int(supply["cost"])
	_launch_column({"units": [], "supplies": [
			{"type": supply_type, "amount": int(supply["amount"])}]},
			"📦 %s +%d" % [str(supply["label"]), int(supply["amount"])])


func _launch_column(payload: Dictionary, summary: String) -> void:
	var travel_time := rng.randf_range(24.0, 44.0)
	if game.course_manager != null and game.course_manager.enabled:
		var travel_modifier := float(game.course_manager.get_modifier("march_time_mult"))
		if payload.get("units", []).is_empty():
			travel_modifier *= float(game.course_manager.get_modifier("wagon_interval_mult"))
		travel_time *= maxf(0.25, travel_modifier)
	columns.append({
		"name": _next_column_name(),
		"payload": payload,
		"summary": summary,
		"travel_time": travel_time,
		"elapsed": 0.0,
	})
	_update_gold_label()
	status_label.text = "Колонна вышла — придёт через ~%d сек" % int(travel_time)
	_update_columns_label()


func _next_column_name() -> String:
	for name_variant in COLUMN_NAMES:
		if not used_names.has(name_variant):
			used_names.append(name_variant)
			return name_variant
	return "соседнего поместья"


func _update_columns_label() -> void:
	if columns.is_empty():
		columns_label.text = ""
		return
	var parts: Array = []
	for column in columns:
		var remaining := maxi(0, ceili(
				float(column["travel_time"]) - float(column["elapsed"])))
		parts.append("🚩 %s — ⏳%dс" % [str(column["summary"]), remaining])
	columns_label.text = "В пути: " + ", ".join(parts)


func _update_gold_label() -> void:
	var stocks: Dictionary = game.supply_stocks
	var values := "💰 Золото: %d    🏹 Стрелы: %d    🛡 Броня: %d    ⚔ Оружие: %d" % [
		int(game.resources["gold"]), int(stocks["arrows"]),
		int(stocks["armor"]), int(stocks["weapons"])]
	if game.course_manager != null and game.course_manager.enabled:
		values += "    ✦ Воля: %d" % game.course_manager.will
	gold_label.text = values


func _is_course_unit(unit_kind: String) -> bool:
	return unit_kind in ["varangian", "horse_archer", "bogatyr"]


func _unit_price(unit_kind: String, base_cost: int) -> int:
	var multiplier := 1.0
	if game.course_manager != null and game.course_manager.enabled:
		multiplier *= game.course_manager.get_modifier("hire_cost_mult")
		if unit_kind in ["light_cavalry", "heavy_cavalry", "bogatyr"]:
			multiplier *= game.course_manager.get_modifier("cavalry_cost_mult")
		elif unit_kind == "crossbow":
			multiplier *= game.course_manager.get_modifier("crossbow_cost_mult")
	return maxi(1, int(round(float(base_cost) * multiplier)))


func kind_label(unit_kind: String) -> String:
	for spec in UNIT_KINDS:
		if str(spec["kind"]) == unit_kind:
			return str(spec["label"])
	return unit_kind


func column_summary(payload: Dictionary) -> String:
	var parts: Array = []
	for unit in payload["units"]:
		parts.append("%s×%d" % [kind_label(str(unit["kind"])), int(unit["count"])])
	for supply in payload["supplies"]:
		parts.append(str(supply["type"]))
	return ", ".join(parts)


## ---------- Сейв/загрузка/сброс ----------

func get_save_data() -> Dictionary:
	var columns_data: Array = []
	for column in columns:
		columns_data.append({
			"name": str(column["name"]),
			"summary": str(column["summary"]),
			"payload": column["payload"].duplicate(true),
			"travel_time": column["travel_time"],
			"elapsed": column["elapsed"],
		})
	return {"columns": columns_data, "used_names": used_names.duplicate(true)}


func load_save_data(data: Dictionary) -> void:
	reset_run()
	for column in data.get("columns", []):
		columns.append({
			"name": str(column["name"]),
			"summary": str(column.get("summary", "")),
			"payload": column["payload"].duplicate(true),
			"travel_time": float(column["travel_time"]),
			"elapsed": float(column["elapsed"]),
		})
	for name_used in data.get("used_names", []):
		used_names.append(str(name_used))


func reset_run() -> void:
	columns.clear()
	used_names.clear()
	rng.randomize()
	if visible:
		close()
