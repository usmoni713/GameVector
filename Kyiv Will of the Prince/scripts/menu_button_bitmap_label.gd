extends Control

const FONT_TEXTURE := preload("res://assets_improved/pixel_kit_v3/atlases/font_medieval.png")
const FONT_STYLE := "sm_gold/"
const FONT_LINE_HEIGHT := 18.0

var label_text := ""
var font_glyphs: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func configure(text: String, glyphs: Dictionary) -> void:
	label_text = text
	font_glyphs = glyphs
	queue_redraw()


func _draw() -> void:
	var glyphs: Array[Dictionary] = []
	var text_width := 0.0
	var line_ascent := 0.0
	var line_descent := 0.0
	for character in label_text:
		var glyph_key := FONT_STYLE + str(character.unicode_at(0))
		var glyph_data: Variant = font_glyphs.get(glyph_key)
		if typeof(glyph_data) != TYPE_DICTIONARY:
			push_error("Missing menu button font glyph: " + glyph_key)
			return
		var glyph: Dictionary = glyph_data
		var frame: Dictionary = glyph.get("frame", {})
		var ascent := float(glyph.get("ascent", 0.0))
		var descent := maxf(0.0, float(frame.get("h", 0.0)) - ascent)
		glyphs.append(glyph)
		text_width += float(glyph.get("advance", 0.0))
		line_ascent = maxf(line_ascent, ascent)
		line_descent = maxf(line_descent, descent)

	var baseline := (size.y - line_ascent - line_descent) * 0.5 + line_ascent
	var cursor := (size.x - text_width) * 0.5
	for glyph in glyphs:
		var frame: Dictionary = glyph.get("frame", {})
		var source := Rect2(float(frame.get("x", 0)), float(frame.get("y", 0)),
				float(frame.get("w", 0)), float(frame.get("h", 0)))
		if source.size.x > 1.0 and source.size.y > 1.0:
			var top := baseline - float(glyph.get("ascent", 0.0)) - 1.0
			var destination := Rect2(cursor - 1.0, top,
					source.size.x, minf(source.size.y, FONT_LINE_HEIGHT))
			draw_texture_rect_region(FONT_TEXTURE, destination, source)
		cursor += float(glyph.get("advance", 0.0))
