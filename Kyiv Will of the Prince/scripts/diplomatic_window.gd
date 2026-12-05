extends CanvasLayer

const CampaignAtlasScript = preload("res://scripts/campaign_atlas.gd")
const PixelThemeScript = preload("res://scripts/pixel_art_theme.gd")

var diplomatic_manager
var course_manager
var root: Control
var panel: PanelContainer
var title_label: Label
var left_portrait: TextureRect
var right_portrait: TextureRect
var speaker_label: Label
var text_label: Label
var event_image: TextureRect
var options_box: VBoxContainer
var dialogue_id := ""
var step_index := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_window()
	visible = false


func setup(p_diplomatic_manager, p_course_manager) -> void:
	diplomatic_manager = p_diplomatic_manager
	course_manager = p_course_manager


func open() -> void:
	_show_selector()
	visible = true
	if diplomatic_manager != null and diplomatic_manager.game != null:
		diplomatic_manager.game.paused_by_menu = true


func open_dialogue(p_dialogue_id: String) -> void:
	if diplomatic_manager == null or not diplomatic_manager.has_dialogue(p_dialogue_id):
		open()
		return
	dialogue_id = p_dialogue_id
	step_index = 0
	_show_step()
	visible = true
	if diplomatic_manager != null and diplomatic_manager.game != null:
		diplomatic_manager.game.paused_by_menu = true


func close() -> void:
	visible = false
	if diplomatic_manager != null and diplomatic_manager.game != null:
		diplomatic_manager.game.paused_by_menu = false


func _build_window() -> void:
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.01, 0.015, 0.022, 0.92)
	root.add_child(shade)

	panel = PanelContainer.new()
	panel.anchor_left = 0.08
	panel.anchor_right = 0.92
	panel.anchor_top = 0.10
	panel.anchor_bottom = 0.90
	panel.theme = PixelThemeScript.create_theme()
	root.add_child(panel)

	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 12)
	panel.add_child(margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	margin.add_child(layout)

	var header := HBoxContainer.new()
	layout.add_child(header)
	title_label = Label.new()
	title_label.text = "Дипломатическая встреча"
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(title_label)
	var close_button := Button.new()
	close_button.text = "Закрыть"
	close_button.pressed.connect(close)
	header.add_child(close_button)

	var portraits_row := HBoxContainer.new()
	layout.add_child(portraits_row)
	left_portrait = _portrait_texture_rect()
	right_portrait = _portrait_texture_rect()
	portraits_row.add_child(left_portrait)
	var center := VBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.add_theme_constant_override("separation", 6)
	portraits_row.add_child(center)
	speaker_label = Label.new()
	speaker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center.add_child(speaker_label)
	event_image = TextureRect.new()
	event_image.custom_minimum_size = Vector2(360, 180)
	event_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	event_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	event_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(event_image)
	portraits_row.add_child(right_portrait)

	text_label = Label.new()
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text_label.custom_minimum_size = Vector2(0, 64)
	text_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(text_label)
	options_box = VBoxContainer.new()
	options_box.add_theme_constant_override("separation", 6)
	layout.add_child(options_box)


func _portrait_texture_rect() -> TextureRect:
	var portrait := TextureRect.new()
	portrait.custom_minimum_size = Vector2(112, 112)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return portrait


func _show_selector() -> void:
	dialogue_id = ""
	title_label.text = "Дипломатические встречи"
	left_portrait.texture = CampaignAtlasScript.frame_texture(
			"portraits", "portrait/vladimir")
	right_portrait.texture = null
	speaker_label.text = "Выберите собеседника"
	event_image.texture = null
	text_label.text = "Исторические портреты и события доступны только из прикреплённого pixel_kit."
	_clear_options()
	var ids: Array[String] = diplomatic_manager.get_dialogue_ids()
	for dialogue_id_value in ids:
		var dialogue: Dictionary = diplomatic_manager.get_dialogue(dialogue_id_value)
		var button := Button.new()
		button.text = str(dialogue.get("title", dialogue_id_value))
		button.pressed.connect(open_dialogue.bind(dialogue_id_value))
		options_box.add_child(button)


func _show_step() -> void:
	var dialogue: Dictionary = diplomatic_manager.get_dialogue(dialogue_id)
	if dialogue.is_empty():
		_show_selector()
		return
	title_label.text = str(dialogue.get("title", "Дипломатическая встреча"))
	left_portrait.texture = CampaignAtlasScript.frame_texture(
			"portraits", "portrait/vladimir")
	var character_key := str(dialogue.get("character_key", ""))
	right_portrait.texture = CampaignAtlasScript.frame_texture(
			"portraits", character_key)
	var prefer_x3 := get_viewport().get_visible_rect().size.x >= 1600
	event_image.texture = CampaignAtlasScript.event_texture(
			str(dialogue.get("event_image", "")), prefer_x3)
	var steps: Array = dialogue.get("steps", [])
	if step_index < 0 or step_index >= steps.size():
		close()
		return
	var step: Dictionary = steps[step_index]
	speaker_label.text = str(step.get("speaker", dialogue.get("character_name", "")))
	text_label.text = str(step.get("text", ""))
	_clear_options()
	var options: Array = step.get("options", [])
	for option_index in options.size():
		var option: Dictionary = options[option_index]
		var button := Button.new()
		button.text = str(option.get("text", "Продолжить"))
		button.pressed.connect(_resolve_option.bind(option_index))
		options_box.add_child(button)


func _resolve_option(option_index: int) -> void:
	diplomatic_manager.resolve_option(dialogue_id, step_index, option_index)
	var dialogue: Dictionary = diplomatic_manager.get_dialogue(dialogue_id)
	var steps: Array = dialogue.get("steps", [])
	step_index += 1
	if step_index < steps.size():
		_show_step()
	else:
		close()


func _clear_options() -> void:
	for child in options_box.get_children():
		child.queue_free()
