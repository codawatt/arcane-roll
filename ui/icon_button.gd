class_name IconButton
extends Button
## Button whose symbol and caption stand together in the middle. Godot's own Button
## pins the icon to the edge when the text is centered. Leave `text` and `icon` empty.

@export var caption := "":
	set(value):
		caption = value
		accessibility_name = value
		_refresh()
@export var symbol: Texture2D:
	set(value):
		symbol = value
		_refresh()
@export var symbol_size := 48.0:
	set(value):
		symbol_size = value
		_refresh()
@export var gap := 20.0:
	set(value):
		gap = value
		_refresh()


func _get_minimum_size() -> Vector2:
	return _content_size() + get_theme_stylebox("normal").get_minimum_size()


func _draw() -> void:
	var content := _content_size()
	var left := (size.x - content.x) / 2.0
	var color := _content_color()
	if symbol != null:
		var at := Vector2(left, (size.y - symbol_size) / 2.0)
		draw_texture_rect(symbol, Rect2(at, Vector2.ONE * symbol_size), false, color)
		left += symbol_size + gap
	var font := get_theme_font("font")
	var font_size := get_theme_font_size("font_size")
	var ascent := font.get_ascent(font_size)
	var baseline := (size.y + ascent - font.get_descent(font_size)) / 2.0
	draw_string(
		font, Vector2(left, baseline), caption, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color
	)


func _content_size() -> Vector2:
	var font_size := get_theme_font_size("font_size")
	var words := get_theme_font("font").get_string_size(
		caption, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size
	)
	if symbol == null:
		return words
	return Vector2(symbol_size + gap + words.x, maxf(words.y, symbol_size))


func _content_color() -> Color:
	match get_draw_mode():
		DRAW_DISABLED:
			return get_theme_color("font_disabled_color")
		DRAW_PRESSED, DRAW_HOVER_PRESSED:
			return get_theme_color("font_pressed_color")
		DRAW_HOVER:
			return get_theme_color("font_hover_color")
	return get_theme_color("font_color")


func _refresh() -> void:
	update_minimum_size()
	queue_redraw()
