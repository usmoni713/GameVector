class_name PixelArtTheme
extends RefCounted

const ROOT := "res://assets_improved/pixel_native"


static func create_theme() -> Theme:
	var theme := Theme.new()
	var normal := _texture_style(ROOT + "/menu/button_normal.png", Vector2(6, 6))
	var hover := _texture_style(ROOT + "/menu/button_hover.png", Vector2(6, 6))

	for control_type in ["Button", "OptionButton"]:
		theme.set_stylebox("normal", control_type, normal)
		theme.set_stylebox("hover", control_type, hover)
		theme.set_stylebox("pressed", control_type, hover)
		theme.set_stylebox("disabled", control_type, normal)
		theme.set_color("font_color", control_type, Color(0.95, 0.83, 0.57))
		theme.set_color("font_hover_color", control_type, Color(1.0, 0.93, 0.72))
		theme.set_color("font_pressed_color", control_type, Color(0.98, 0.86, 0.62))

	theme.set_stylebox("panel", "PanelContainer", _texture_style(ROOT + "/menu/panel.png", Vector2(10, 10)))
	theme.set_color("font_color", "Label", Color(0.95, 0.86, 0.67))
	theme.set_color("font_color", "CheckButton", Color(0.95, 0.86, 0.67))
	return theme


static func _texture_style(path: String, margin: Vector2) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = load(path)
	style.texture_margin_left = margin.x
	style.texture_margin_top = margin.y
	style.texture_margin_right = margin.x
	style.texture_margin_bottom = margin.y
	return style
