class_name ComicCutsceneManager
extends CanvasLayer

const ROOT := "res://assets_improved/pixel_kit/campaign/comics/"
const PixelThemeScript = preload("res://scripts/pixel_art_theme.gd")
const CUTSCENES := {
	"ransom": "vladimir_arrival.jpg",
	"four_faiths": "clergy_and_disease.jpg",
	"trade_guests": "trade_and_diplomacy.jpg",
	"spring_flood": "spring_flood.jpg",
	"drought": "drought.jpg",
	"steppe_raid": "steppe_raid.jpg",
}

var course_manager
var root: Control
var title_label: Label
var frame_view: TextureRect
var caption_label: Label
var step_label: Label
var next_button: Button
var options_box: VBoxContainer
var _frames: Array[Texture2D] = []
var _event_data: Dictionary = {}
var _on_choice: Callable
var _frame_index := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	visible = false


func setup(p_course_manager) -> void:
	course_manager = p_course_manager


func has_cutscene(event_id: String) -> bool:
	return CUTSCENES.has(event_id)


func present(event_id: String, event_data: Dictionary,
		on_choice: Callable) -> bool:
	if not CUTSCENES.has(event_id):
		return false
	var texture := load(ROOT + str(CUTSCENES[event_id])) as Texture2D
	if texture == null:
		push_error("ComicCutsceneManager: failed to load cutscene %s" % event_id)
		return false
	var image := texture.get_image()
	_frames = _make_frames(event_id, image)
	if _frames.is_empty():
		push_error("ComicCutsceneManager: no frames available for %s" % event_id)
		return false
	_event_data = event_data
	_on_choice = on_choice
	_frame_index = 0
	title_label.text = str(event_data.get("title", "Историческое событие"))
	caption_label.text = str(event_data.get("text", ""))
	_show_frame()
	visible = true
	return true


func _make_frames(event_id: String, image: Image) -> Array[Texture2D]:
	var rects: Array[Rect2i] = []
	if event_id == "spring_flood":
		rects = [
			Rect2i(4, 4, 410, 340), Rect2i(432, 4, 414, 340),
			Rect2i(862, 4, 414, 340), Rect2i(4, 366, 630, 350),
			Rect2i(644, 366, 632, 350),
		]
	else:
		rects = [
			Rect2i(4, 4, 496, 492), Rect2i(520, 4, 500, 492),
			Rect2i(4, 520, 496, 500), Rect2i(520, 520, 500, 500),
		]
	var result: Array[Texture2D] = []
	for rect in rects:
		if rect.position.x < 0 or rect.position.y < 0 \
				or rect.end.x > image.get_width() or rect.end.y > image.get_height():
			push_error("ComicCutsceneManager: invalid panel bounds for %s" % event_id)
			return []
		var panel := image.get_region(rect)
		result.append(ImageTexture.create_from_image(panel))
	return result


func _build_ui() -> void:
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.01, 0.015, 0.022, 0.96)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(shade)

	var panel := PanelContainer.new()
	panel.anchor_left = 0.06
	panel.anchor_right = 0.94
	panel.anchor_top = 0.04
	panel.anchor_bottom = 0.96
	panel.theme = PixelThemeScript.create_theme()
	root.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["margin_left", "margin_top", "margin_right", "margin_bottom"]:
		margin.add_theme_constant_override(side, 12)
	panel.add_child(margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	margin.add_child(layout)

	title_label = Label.new()
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", 20)
	layout.add_child(title_label)
	frame_view = TextureRect.new()
	frame_view.custom_minimum_size = Vector2(760, 420)
	frame_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	frame_view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	frame_view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	layout.add_child(frame_view)
	step_label = Label.new()
	step_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	layout.add_child(step_label)
	var caption_scroll := ScrollContainer.new()
	caption_scroll.custom_minimum_size.y = 56
	caption_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	layout.add_child(caption_scroll)
	caption_label = Label.new()
	caption_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption_scroll.add_child(caption_label)
	next_button = Button.new()
	next_button.text = "Следующий кадр"
	next_button.pressed.connect(_show_next_frame)
	layout.add_child(next_button)
	options_box = VBoxContainer.new()
	options_box.visible = false
	options_box.add_theme_constant_override("separation", 6)
	layout.add_child(options_box)


func _show_frame() -> void:
	frame_view.texture = _frames[_frame_index]
	step_label.text = "Кадр %d из %d" % [_frame_index + 1, _frames.size()]
	next_button.visible = true
	options_box.visible = false


func _show_next_frame() -> void:
	if _frame_index + 1 < _frames.size():
		_frame_index += 1
		_show_frame()
		return
	next_button.visible = false
	step_label.text = "Выберите последствия"
	_show_options()


func _show_options() -> void:
	for child in options_box.get_children():
		child.queue_free()
	for option: Dictionary in _event_data.get("options", []):
		if not _option_is_available(option):
			continue
		var button := Button.new()
		button.text = str(option.get("label", option.get("text", "Продолжить")))
		var preview := str(option.get("preview", ""))
		if not preview.is_empty():
			button.tooltip_text = preview
		button.pressed.connect(_choose_option.bind(str(option.get("id", ""))))
		options_box.add_child(button)
	options_box.visible = true
	if options_box.get_child_count() == 0:
		var continue_button := Button.new()
		continue_button.text = "Продолжить"
		continue_button.pressed.connect(_choose_option.bind(""))
		options_box.add_child(continue_button)


func _option_is_available(option: Dictionary) -> bool:
	if course_manager == null or course_manager.game == null:
		return true
	var required_course := str(option.get("requires_course", ""))
	if not required_course.is_empty() \
			and not course_manager.completed_focus.has(required_course):
		return false
	for resource_id in option.get("requires_resources", {}):
		if int(course_manager.game.resources.get(resource_id, 0)) \
				< int(option["requires_resources"][resource_id]):
			return false
	return true


func _choose_option(option_id: String) -> void:
	visible = false
	var callback := _on_choice
	_on_choice = Callable()
	_event_data.clear()
	_frames.clear()
	if callback.is_valid():
		callback.call(option_id)

