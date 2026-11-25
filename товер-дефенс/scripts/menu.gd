extends Control

const PixelThemeScript = preload("res://scripts/pixel_art_theme.gd")

var slot_panel: PanelContainer
var setup_panel: PanelContainer
var difficulty_button: OptionButton
var size_button: OptionButton
var slot_button: OptionButton
var tutorial_check: CheckButton
var fast_resources_check: CheckButton
var waves_check: OptionButton
static var pending_config: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	theme = PixelThemeScript.create_theme()

	var background := TextureRect.new()
	background.texture = load("res://assets_improved/pixel_native/menu/menu_background.png")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(background)

	var panel := TextureRect.new()
	panel.texture = load("res://assets_improved/pixel_native/menu/panel.png")
	panel.position = Vector2(80, 150)
	panel.size = Vector2(360, 420)
	panel.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	panel.stretch_mode = TextureRect.STRETCH_SCALE
	panel.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(panel)

	var layout := VBoxContainer.new()
	layout.position = Vector2(125, 210)
	layout.size = Vector2(270, 300)
	layout.add_theme_constant_override("separation", 16)
	add_child(layout)

	var title := Label.new()
	title.text = "ALDMARK\nCALLS FOR AID"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	layout.add_child(title)

	add_menu_button(layout, "Новая игра", start_new_game)
	add_menu_button(layout, "Загрузить игру", show_slots)
	add_menu_button(layout, "Выход", quit_game)

	slot_panel = PanelContainer.new()
	slot_panel.visible = false
	slot_panel.position = Vector2(500, 230)
	slot_panel.size = Vector2(420, 260)
	add_child(slot_panel)

	var slot_layout := VBoxContainer.new()
	slot_layout.add_theme_constant_override("separation", 10)
	slot_panel.add_child(slot_layout)

	var slot_title := Label.new()
	slot_title.text = "Слоты сохранения"
	slot_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	slot_layout.add_child(slot_title)

	for slot in range(1, 4):
		var slot_row := HBoxContainer.new()
		slot_layout.add_child(slot_row)
		var load_button := Button.new()
		load_button.text = "Загрузить слот %d" % slot
		load_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		load_button.pressed.connect(load_slot.bind(slot))
		slot_row.add_child(load_button)
		var delete_button := Button.new()
		delete_button.text = "Удалить"
		delete_button.pressed.connect(delete_slot.bind(slot))
		slot_row.add_child(delete_button)

	var back_button := Button.new()
	back_button.text = "Назад"
	back_button.pressed.connect(show_slots)
	slot_layout.add_child(back_button)

	setup_panel = PanelContainer.new()
	setup_panel.visible = false
	setup_panel.position = Vector2(470, 150)
	setup_panel.size = Vector2(620, 430)
	add_child(setup_panel)

	var setup_layout := VBoxContainer.new()
	setup_layout.add_theme_constant_override("separation", 10)
	setup_panel.add_child(setup_layout)

	var setup_title := Label.new()
	setup_title.text = "Настройка осады"
	setup_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	setup_layout.add_child(setup_title)

	difficulty_button = add_option(setup_layout, "Сложность", ["Обучающая", "Стандартная", "Тяжёлая", "Экстремальная"])
	size_button = add_option(setup_layout, "Размер карты", ["Малая", "Средняя", "Большая"])
	slot_button = add_option(setup_layout, "Сохранение", ["Слот 1", "Слот 2", "Слот 3"])
	waves_check = add_option(setup_layout, "Количество волн", ["5", "7", "10", "Без лимита"])

	tutorial_check = CheckButton.new()
	tutorial_check.text = "Обучение и подсказки"
	tutorial_check.button_pressed = true
	setup_layout.add_child(tutorial_check)

	fast_resources_check = CheckButton.new()
	fast_resources_check.text = "Ускоренное производство"
	setup_layout.add_child(fast_resources_check)

	var setup_actions := HBoxContainer.new()
	setup_layout.add_child(setup_actions)
	var start_button := Button.new()
	start_button.text = "Начать осаду"
	start_button.pressed.connect(confirm_new_game)
	setup_actions.add_child(start_button)
	var setup_back := Button.new()
	setup_back.text = "Назад"
	setup_back.pressed.connect(show_setup)
	setup_actions.add_child(setup_back)


func add_menu_button(parent: Container, text: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(270, 52)
	button.add_theme_font_size_override("font_size", 20)
	var normal := load("res://assets_improved/pixel_native/menu/button_normal.png")
	var hover := load("res://assets_improved/pixel_native/menu/button_hover.png")
	var normal_style := StyleBoxTexture.new()
	normal_style.texture = normal
	normal_style.texture_margin_left = 12
	normal_style.texture_margin_top = 8
	normal_style.texture_margin_right = 12
	normal_style.texture_margin_bottom = 8
	var hover_style := StyleBoxTexture.new()
	hover_style.texture = hover
	hover_style.texture_margin_left = 12
	hover_style.texture_margin_top = 8
	hover_style.texture_margin_right = 12
	hover_style.texture_margin_bottom = 8
	button.add_theme_stylebox_override("normal", normal_style)
	button.add_theme_stylebox_override("hover", hover_style)
	button.add_theme_stylebox_override("pressed", hover_style)
	button.pressed.connect(callback)
	parent.add_child(button)


func add_option(parent: Container, label_text: String, values: Array) -> OptionButton:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = label_text
	label.custom_minimum_size = Vector2(190, 0)
	row.add_child(label)
	var button := OptionButton.new()
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for value in values:
		button.add_item(str(value))
	row.add_child(button)
	return button


func start_new_game() -> void:
	show_setup()


func show_setup() -> void:
	setup_panel.visible = not setup_panel.visible


func confirm_new_game() -> void:
	pending_config = {
		"difficulty": difficulty_button.selected,
		"map_size": size_button.selected,
		"save_slot": slot_button.selected + 1,
		"wave_count": [5, 7, 10, 0][waves_check.selected],
		"tutorial": tutorial_check.button_pressed,
		"fast_resources": fast_resources_check.button_pressed
	}
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func show_slots() -> void:
	slot_panel.visible = not slot_panel.visible


func load_slot(slot: int) -> void:
	var save_manager: SaveManager = load("res://scripts/save_manager.gd").new()
	if save_manager.load_game(slot).is_empty():
		return
	var game_scene := load("res://scenes/main.tscn")
	var packed_instance: Node = game_scene.instantiate()
	packed_instance.call_deferred("load_slot", slot)
	get_tree().root.add_child(packed_instance)
	get_tree().current_scene.queue_free()
	get_tree().current_scene = packed_instance


func delete_slot(slot: int) -> void:
	var save_manager: SaveManager = load("res://scripts/save_manager.gd").new()
	save_manager.delete_game(slot)


func quit_game() -> void:
	get_tree().quit()
