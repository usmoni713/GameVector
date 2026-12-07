extends Control

const FONT_TEXTURE := preload("res://assets_improved/pixel_kit_v3/atlases/font_medieval.png")
const FONT_STYLE := "sm_light/"

var label_text := ""
var font_glyphs: Dictionary = {}
var font_style := FONT_STYLE
var horizontal_alignment := HORIZONTAL_ALIGNMENT_CENTER
var horizontal_padding := 0.0
var glyph_scale := 1.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func configure(text: String, glyphs: Dictionary, style: String = FONT_STYLE,
		alignment: int = HORIZONTAL_ALIGNMENT_CENTER,
		padding: float = 0.0, scale: float = 1.0) -> void:
	label_text = text
	font_glyphs = glyphs
	font_style = style
	horizontal_alignment = alignment
	horizontal_padding = padding
	glyph_scale = scale
	queue_redraw()


func _draw() -> void:
	var glyphs: Array[Dictionary] = []
	var text_width := 0.0
	var line_ascent := 0.0
	var line_descent := 0.0
	for character in label_text:
		var glyph_key := font_style + str(character.unicode_at(0))
		var glyph_data: Variant = font_glyphs.get(glyph_key)
		if typeof(glyph_data) != TYPE_DICTIONARY:
			push_error("Missing menu button font glyph: " + glyph_key)
			return
		var glyph: Dictionary = glyph_data
		var frame: Dictionary = glyph.get("frame", {})
		var ascent := float(glyph.get("ascent", 0.0))
		var descent := maxf(0.0, float(frame.get("h", 0.0)) - ascent)
		glyphs.append(glyph)
		text_width += float(glyph.get("advance", 0.0)) * glyph_scale
		line_ascent = maxf(line_ascent, ascent * glyph_scale)
		line_descent = maxf(line_descent, descent * glyph_scale)

	var baseline := (size.y - line_ascent - line_descent) * 0.5 + line_ascent
	var cursor := horizontal_padding
	if horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
		cursor = (size.x - text_width) * 0.5
	elif horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		cursor = size.x - text_width - horizontal_padding
	for glyph in glyphs:
		var frame: Dictionary = glyph.get("frame", {})
		var source := Rect2(float(frame.get("x", 0)), float(frame.get("y", 0)),
				float(frame.get("w", 0)), float(frame.get("h", 0)))
		if source.size.x > 1.0 and source.size.y > 1.0:
			var top := baseline - float(glyph.get("ascent", 0.0)) * glyph_scale - 1.0
			var destination := Rect2(cursor - 1.0, top,
					source.size.x * glyph_scale, source.size.y * glyph_scale)
			draw_texture_rect_region(FONT_TEXTURE, destination, source)
		cursor += float(glyph.get("advance", 0.0)) * glyph_scale
