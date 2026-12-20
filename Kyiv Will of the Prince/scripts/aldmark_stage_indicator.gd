extends Control

const PAPER := Color("#f4e8d0")
const INK := Color("#2b2a28")
const BROWN := Color("#5a4a32")

var state := 0


func _ready() -> void:
	custom_minimum_size = Vector2(22.0, 22.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var center := size * 0.5
	if state == 2:
		draw_rect(Rect2(center - Vector2(8.0, 8.0), Vector2(16.0, 16.0)), INK)
		draw_line(center + Vector2(-4.0, 0.0), center + Vector2(-1.0, 3.0), PAPER, 2.0, true)
		draw_line(center + Vector2(-1.0, 3.0), center + Vector2(5.0, -4.0), PAPER, 2.0, true)
		return
	var diamond := PackedVector2Array(
		[
			center + Vector2(0.0, -8.0),
			center + Vector2(8.0, 0.0),
			center + Vector2(0.0, 8.0),
			center + Vector2(-8.0, 0.0),
		]
	)
	if state == 1:
		draw_colored_polygon(diamond, BROWN)
	else:
		diamond.append(diamond[0])
		draw_polyline(diamond, Color(BROWN, 0.48), 1.5, true)
