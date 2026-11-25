class_name ReinforcementCouncil
extends CanvasLayer
## Военный совет: меню прокачки между волнами (открывается автоматически
## после отражённой волны, кнопкой «⚑ Совет» или клавишей C).
## Три вкладки:
##   Улучшения — постоянная прокачка партии (стены, гарнизон, стрельба,
##               кузница, боевой дух, амбар), уровни живут до конца партии.
##   Отряды    — наём подкреплений: колонна марширует и входит с южной дороги.
##   Припасы   — еда и стековые бонусы (стрелы/броня/оружие).
## Экран ставит игру на паузу (get_tree().paused), колонны продолжают идти.

const PixelThemeScript = preload("res://scripts/pixel_art_theme.gd")

## Отряды на заказ: kind, метка, размер отряда [мин, макс], цена за бойца.
const UNIT_KINDS := [
	{"kind": "shield", "label": "Пехота со щитом", "count": [8, 14], "cost": 8},
	{"kind": "archer", "label": "Лучники", "count": [6, 12], "cost": 12},
	{"kind": "pikeman", "label": "Копейщики", "count": [6, 10], "cost": 14},
	{"kind": "light_sword", "label": "Мечники", "count": [5, 9], "cost": 16},
	{"kind": "crossbow", "label": "Арбалетчики", "count": [4, 8], "cost": 18},
	{"kind": "light_cavalry", "label": "Лёгкая конница", "count": [3, 6], "cost": 26},
	{"kind": "heavy_cavalry", "label": "Тяжёлая конница", "count": [2, 4], "cost": 42},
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


func setup(game_node) -> void:
	game = game_node
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 20
	visible = false
	rng.randomize()
	theme = PixelThemeScript.create_theme()
	_build_ui()


func open(header_text: String) -> void:
	visible = true
	get_tree().paused = true
	header_label.text = header_text
	_update_gold_label()
	_rebuild_content()
	status_label.text = "Прокачайте замок, наймите отряды или закупите припасы"


func close() -> void:
	visible = false
	get_tree().paused = false


func open_for_wave() -> void:
	open("⚑ Военный совет — волна %d отражена" % game.wave)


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
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.theme = theme
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_bottom", 10)
	add_child(margin)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 6)
	margin.add_child(layout)

	header_label = Label.new()
	header_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header_label.text = "⚑ Военный совет"
	layout.add_child(header_label)

	gold_label = Label.new()
	gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(gold_label)

	var tab_row := HBoxContainer.new()
	tab_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tab_row.add_theme_constant_override("separation", 10)
	layout.add_child(tab_row)
	var titles := ["⬆ Улучшения", "⚔ Отряды", "📦 Припасы"]
	for index in titles.size():
		var button := Button.new()
		button.text = str(titles[index])
		button.toggle_mode = true
		button.button_pressed = index == 0
		button.pressed.connect(_select_tab.bind(index))
		tab_row.add_child(button)
		tab_buttons.append(button)

	content_scroll = ScrollContainer.new()
	content_scroll.custom_minimum_size = Vector2(0, 260)
	content_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(content_scroll)
	content_box = VBoxContainer.new()
	content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_box.add_theme_constant_override("separation", 4)
	content_scroll.add_child(content_box)

	columns_label = Label.new()
	columns_label.text = ""
	layout.add_child(columns_label)

	status_label = Label.new()
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(status_label)

	var close_row := HBoxContainer.new()
	close_row.alignment = BoxContainer.ALIGNMENT_END
	layout.add_child(close_row)
	var close_button := Button.new()
	close_button.text = "На поле боя (Esc)"
	close_button.pressed.connect(close)
	close_row.add_child(close_button)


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
		_: _build_supplies_tab()
	_update_columns_label()


## Вкладка «Улучшения»: постоянная прокачка из каталога игры.
func _build_upgrades_tab() -> void:
	var catalog: Array = game.UPGRADE_CATALOG
	for spec: Dictionary in catalog:
		var level := int(game.upgrade_levels.get(str(spec["id"]), 0))
		var max_level := int(spec["levels"])
		var row := _make_row()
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
		info.add_child(desc)
		var button := Button.new()
		button.custom_minimum_size = Vector2(210, 0)
		if level >= max_level:
			button.text = "Максимум"
			button.disabled = true
		else:
			var price := int(spec["cost"][level])
			button.text = "Купить — %d золота" % price
			button.disabled = int(game.resources["gold"]) < price
			button.pressed.connect(_on_upgrade_pressed.bind(str(spec["id"])))
		row.add_child(button)
		content_box.add_child(row)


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
		var squad_min := int(spec["count"][0])
		var squad_max := int(spec["count"][1])
		var squad := ceili((squad_min + squad_max) / 2.0)
		var price := int(spec["cost"]) * squad
		var row := _make_row()
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 1)
		row.add_child(info)
		var title := Label.new()
		title.text = "🛡 %s ×%d" % [str(spec["label"]), squad]
		info.add_child(title)
		var desc := Label.new()
		desc.text = "%d золота за бойца · колонна придёт с южной дороги" % int(spec["cost"])
		info.add_child(desc)
		var button := Button.new()
		button.custom_minimum_size = Vector2(210, 0)
		button.text = "Нанять — %d золота" % price
		button.disabled = int(game.resources["gold"]) < price
		button.pressed.connect(order_units.bind(str(spec["kind"]), squad))
		row.add_child(button)
		content_box.add_child(row)


## Вкладка «Припасы»: еда и стековые бонусы гарнизону.
func _build_supplies_tab() -> void:
	for supply: Dictionary in SUPPLY_TYPES:
		var row := _make_row()
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 1)
		row.add_child(info)
		var title := Label.new()
		title.text = "📦 %s +%d" % [str(supply["label"]), int(supply["amount"])]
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
		content_box.add_child(row)


func _make_row() -> PanelContainer:
	var row := PanelContainer.new()
	var inner := HBoxContainer.new()
	inner.add_theme_constant_override("separation", 8)
	row.add_child(inner)
	# Строку в content_box добавляет вызывающий.
	return row


## ---------- Заказ отрядов и припасов ----------

func order_units(unit_kind: String, squad: int) -> void:
	var spec: Dictionary = {}
	for entry in UNIT_KINDS:
		if str(entry["kind"]) == unit_kind:
			spec = entry
			break
	if spec.is_empty() or squad <= 0:
		return
	var price := int(spec["cost"]) * squad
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
	gold_label.text = "💰 Золото: %d    🏹 Стрелы: %d    🛡 Броня: %d    ⚔ Оружие: %d" % [
		int(game.resources["gold"]), int(stocks["arrows"]),
		int(stocks["armor"]), int(stocks["weapons"])]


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
