extends CanvasLayer

const CampaignAtlasScript = preload("res://scripts/campaign_atlas.gd")
const PixelThemeScript = preload("res://scripts/pixel_art_theme.gd")

var course_manager
var root: Control
var panel: PanelContainer
var map_view: Control
var map_canvas: Control
var map_lines: Node2D
var tooltip_panel: PanelContainer
var tooltip_label: Label
var close_button: Button
var zoom := 1.0
var dragging := false
var drag_position := Vector2.ZERO


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_window()
	visible = false


func setup(manager) -> void:
	course_manager = manager


func open() -> void:
	if course_manager == null or not course_manager.enabled:
		return
	if course_manager.game != null:
		course_manager.game.paused_by_menu = true
	visible = true
	_build_course_map()


func close() -> void:
	visible = false
	if course_manager != null and course_manager.game != null:
		course_manager.game.paused_by_menu = false


func _build_window() -> void:
	root = Control.new()
	root.name = "PoliticalCourseRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.015, 0.018, 0.025, 0.94)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(shade)

	panel = PanelContainer.new()
	panel.anchor_left = 0.04
	panel.anchor_right = 0.96
	panel.anchor_top = 0.05
	panel.anchor_bottom = 0.95
	panel.offset_left = 0
	panel.offset_right = 0
	panel.offset_top = 0
	panel.offset_bottom = 0
	panel.theme = PixelThemeScript.create_theme()
	root.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	panel.add_child(margin)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	margin.add_child(layout)

	var header := HBoxContainer.new()
	layout.add_child(header)
	var title := Label.new()
	title.text = "ПОЛИТИЧЕСКИЕ КУРСЫ ВЛАДИМИРА"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(title)
	close_button = Button.new()
	close_button.text = "Закрыть"
	close_button.pressed.connect(close)
	header.add_child(close_button)

	map_view = Control.new()
	map_view.name = "CourseMapView"
	map_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_view.mouse_filter = Control.MOUSE_FILTER_STOP
	map_view.clip_contents = true
	map_view.gui_input.connect(_on_map_input)
	layout.add_child(map_view)

	map_canvas = Control.new()
	map_canvas.name = "CourseMapCanvas"
	map_canvas.custom_minimum_size = Vector2(1550, 620)
	map_canvas.size = map_canvas.custom_minimum_size
	map_canvas.position = Vector2(20, 20)
	map_view.add_child(map_canvas)

	map_lines = Node2D.new()
	map_lines.name = "CourseLines"
	map_canvas.add_child(map_lines)

	tooltip_panel = PanelContainer.new()
	tooltip_panel.visible = false
	tooltip_panel.z_index = 100
	tooltip_panel.position = Vector2(360, 120)
	map_view.add_child(tooltip_panel)
	var tooltip_margin := MarginContainer.new()
	tooltip_margin.add_theme_constant_override("margin_left", 10)
	tooltip_margin.add_theme_constant_override("margin_top", 8)
	tooltip_margin.add_theme_constant_override("margin_right", 10)
	tooltip_margin.add_theme_constant_override("margin_bottom", 8)
	tooltip_panel.add_child(tooltip_margin)
	tooltip_label = Label.new()
	tooltip_label.custom_minimum_size = Vector2(260, 0)
	tooltip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tooltip_margin.add_child(tooltip_label)


func _build_course_map() -> void:
	for child in map_canvas.get_children():
		if child != map_lines:
			child.queue_free()
	for child in map_lines.get_children():
		child.queue_free()
	map_canvas.position = Vector2(20, 20)
	zoom = 1.0
	map_canvas.scale = Vector2.ONE

	var focus: Dictionary = course_manager.get_course_nodes()
	var branches: Array = course_manager.get_branches()
	var branch_x: Dictionary = {}
	for index in branches.size():
		var branch: Dictionary = branches[index]
		branch_x[str(branch.get("id", ""))] = 190.0 + index * 240.0

	var root_position := Vector2(775, 70)
	for node_id in focus:
		var node_data: Dictionary = focus[node_id]
		if str(node_id) == "root":
			continue
		var branch_id := str(node_data.get("branch", ""))
		var year := int(node_data.get("year", 980))
		var x := float(branch_x.get(branch_id, 775.0))
		var y := 145.0 + float(year - 980) * 10.0
		_add_focus_button(str(node_id), node_data, Vector2(x, y))

	_add_focus_button("root", focus["root"], root_position)

	for node_id in focus:
		var node_data: Dictionary = focus[node_id]
		var finish := _focus_position(str(node_id), node_data)
		for prerequisite in node_data.get("requires", []):
			var prerequisite_data: Dictionary = focus.get(str(prerequisite), {})
			var start := _focus_position(str(prerequisite), prerequisite_data)
			_add_dependency_line(start, finish,
					course_manager.get_opk_node_state(str(prerequisite)))
		for excluded_id in node_data.get("excludes", []):
			var excluded_data: Dictionary = focus.get(str(excluded_id), {})
			if excluded_data.is_empty():
				continue
			var excluded_position := _focus_position(str(excluded_id), excluded_data)
			_add_exclusion_line(finish, excluded_position)


func _focus_position(node_id: String, node_data: Dictionary) -> Vector2:
	if node_id == "root":
		return Vector2(775, 70)
	var branches: Array = course_manager.get_branches()
	var branch_index := 0
	for index in branches.size():
		if str(branches[index].get("id", "")) == str(node_data.get("branch", "")):
			branch_index = index
			break
	var year := int(node_data.get("year", 980))
	return Vector2(190.0 + branch_index * 240.0,
			145.0 + float(year - 980) * 10.0)


func _add_focus_button(node_id: String, node_data: Dictionary, position: Vector2) -> void:
	var button := TextureButton.new()
	button.custom_minimum_size = Vector2(48, 48)
	button.size = Vector2(48, 48)
	button.position = position - Vector2(24, 24)
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.tooltip_text = ""
	PixelThemeScript.apply_texture_button_skin(
			button, _focus_texture(node_id, node_data))
	button.pressed.connect(_start_opk_focus.bind(node_id))
	button.mouse_entered.connect(_show_focus_tooltip.bind(node_id, node_data))
	button.mouse_exited.connect(_hide_focus_tooltip)
	map_canvas.add_child(button)

	var label := Label.new()
	label.text = str(node_data.get("name", node_id))
	label.position = position + Vector2(-70, 30)
	label.custom_minimum_size = Vector2(140, 32)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_canvas.add_child(label)


func _focus_texture(node_id: String, node_data: Dictionary) -> Texture2D:
	var state: String = course_manager.get_opk_node_state(node_id)
	var icon_id := _focus_icon_id(node_id, node_data)
	var icon_state := "locked"
	if state == "completed":
		icon_state = "done"
	elif state == "available":
		icon_state = "available"
	elif state == "active":
		icon_state = "available"
	var texture := CampaignAtlasScript.frame_texture(
			"focus_icons", "focus/%s/%s" % [icon_id, icon_state])
	if texture != null:
		return texture
	return CampaignAtlasScript.frame_texture(
			"focus_icons", "focus/crown/%s" % icon_state)


func _focus_icon_id(node_id: String, node_data: Dictionary) -> String:
	match node_id:
		"P01", "P10", "P40": return "crown"
		"P02", "P09": return "pravda"
		"P03": return "grain"
		"P06": return "craft"
		"P04": return "posadniks"
		"P05": return "succession"
		"P07", "P15": return "church_build"
		"P08", "P22": return "mint"
		"P11", "P14", "P16": return "pagan_pantheon"
		"P12": return "toleration"
		"P13": return "baptism"
		"P17": return "books"
		"P18": return "clergy"
		"P19": return "tithe"
		"P20": return "unite_tribes"
		"P21": return "varangian_hire"
		"P23": return "bogatyrs"
		"P24": return "rampart_line"
		"P25": return "watchtowers"
		"P26": return "militia_levy"
		"P27": return "cavalry_reform"
		"P28": return "siege_craft"
		"P29": return "tribute"
		"P30": return "fortress_towns"
		"P31": return "greek_route"
		"P32": return "embassy"
		"P33": return "marriage"
		"P34": return "caravans"
		"P35": return "river_trade"
		"P36": return "cavalry_reform"
		"P37": return "horse_archers"
		"P38": return "feast"
		"P39": return "roads"
		"V1", "VP1", "VP2": return "pagan_pantheon"
		"V2": return "toleration"
		"VO1": return "baptism"
		"VO2": return "tithe"
		"VO3": return "books"
		"VI1": return "horse_archers"
		"VJ1": return "embassy"
		"VL1": return "embassy"
		"A1", "A2", "A3", "A4", "A5", "A6": return "druzhina"
		"B1", "B2", "B3", "B4", "B5", "B6": return "rampart_line"
		"C1", "C2", "C3", "C4", "C5", "C6": return "tribute"
		"D1", "D2", "D3", "D4", "D5", "D6": return "throne"
		"root": return "crown"
	return str(node_data.get("icon", "crown")).trim_prefix("icon/")


func _start_opk_focus(node_id: String) -> void:
	if course_manager.start_course_with_opk(node_id):
		_build_course_map()


func _show_focus_tooltip(node_id: String, node_data: Dictionary) -> void:
	var state: String = course_manager.get_opk_node_state(node_id)
	var requirements := "Нет особых требований"
	var requires: Array = node_data.get("requires", [])
	if not requires.is_empty():
		requirements = "Требуется: " + ", ".join(PackedStringArray(requires))
	var text := "[b]%s[/b]\n%s\n\nГод: %d\nСтоимость: 1 ОПК\nСостояние: %s\nТребования: %s" % [
		str(node_data.get("name", node_id)),
		str(node_data.get("description", "")),
		int(node_data.get("year", 980)),
		state,
		requirements]
	var modifiers: Dictionary = node_data.get("modifiers", {})
	if not modifiers.is_empty():
		text += "\nБонусы:"
		for modifier_id in modifiers:
			text += "\n• %s: %s" % [str(modifier_id), str(modifiers[modifier_id])]
	var effects: Array = node_data.get("effects", [])
	if not effects.is_empty():
		text += "\nЭффекты:"
		for effect in effects:
			text += "\n• %s: %s" % [str(effect.get("type", "")), str(effect)]
	tooltip_label.text = text
	tooltip_panel.visible = true
	var mouse_position: Vector2 = map_view.get_local_mouse_position()
	tooltip_panel.position = Vector2(
			clampf(mouse_position.x + 24, 20, map_view.size.x - 300),
			clampf(mouse_position.y + 24, 20, map_view.size.y - 220))


func _hide_focus_tooltip() -> void:
	tooltip_panel.visible = false


func _add_dependency_line(start: Vector2, finish: Vector2, state: String) -> void:
	var line := Line2D.new()
	line.width = 4.0
	line.points = PackedVector2Array([start, finish])
	if state == "completed":
		line.default_color = Color(0.95, 0.72, 0.22)
	elif state == "available":
		line.default_color = Color(0.45, 0.82, 0.44)
	else:
		line.default_color = Color(0.45, 0.48, 0.52)
	map_lines.add_child(line)


func _add_exclusion_line(start: Vector2, finish: Vector2) -> void:
	var line := Line2D.new()
	line.width = 3.0
	line.points = PackedVector2Array([start, finish])
	line.default_color = Color(0.78, 0.16, 0.14)
	map_lines.add_child(line)
	var midpoint := (start + finish) * 0.5
	var slash_a := Line2D.new()
	slash_a.width = 3.0
	slash_a.points = PackedVector2Array([
		midpoint + Vector2(-8, -8), midpoint + Vector2(8, 8)])
	slash_a.default_color = Color(0.78, 0.16, 0.14)
	map_lines.add_child(slash_a)


func _on_map_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			zoom = clampf(zoom + 0.1, 0.75, 1.8)
			map_canvas.scale = Vector2.ONE * zoom
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			zoom = clampf(zoom - 0.1, 0.75, 1.8)
			map_canvas.scale = Vector2.ONE * zoom
		elif event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE,
				MOUSE_BUTTON_RIGHT]:
			dragging = event.pressed
			drag_position = map_view.get_local_mouse_position()
	elif event is InputEventMouseMotion and dragging:
		var current: Vector2 = map_view.get_local_mouse_position()
		map_canvas.position += current - drag_position
		drag_position = current
