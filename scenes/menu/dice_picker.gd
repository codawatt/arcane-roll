class_name DicePicker
extends Control
## All kinds of dice side by side, one tap each. The chosen one lies on a plate in the
## player's accent color, which slides over to the next choice.

signal chosen(kind: String)

const ICONS: Dictionary[String, Texture2D] = {
	"D4": preload("res://assets/icons/die_d4.svg"),
	"D6": preload("res://assets/icons/die_d6.svg"),
	"D8": preload("res://assets/icons/die_d8.svg"),
	"D10": preload("res://assets/icons/die_d10.svg"),
	"D12": preload("res://assets/icons/die_d12.svg"),
	"D20": preload("res://assets/icons/die_d20.svg"),
	"D100": preload("res://assets/icons/die_d100.svg"),
}
const SLIDE_TIME := 0.24
const RIM := 10.0  # Space between the bar and the plate.
const QUIET_ALPHA := 0.72  # Kinds that are not chosen.

var selected := "":
	set = select

var _buttons: Dictionary[String, Button] = {}
var _plate_at := 0.0  # Position of the plate, counted in fields.
var _slide: Tween


func _ready() -> void:
	for kind: String in DiceKind.ALL:
		var button := Button.new()
		button.name = kind
		button.text = kind
		button.theme_type_variation = &"DiceButton"
		button.icon = ICONS[kind]
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		button.pressed.connect(_on_pressed.bind(kind))
		add_child(button)
		_buttons[kind] = button
	resized.connect(_lay_out)
	Settings.changed.connect(_refresh)
	_lay_out()
	_refresh()


func _draw() -> void:
	draw_style_box(get_theme_stylebox("panel", "DicePicker"), Rect2(Vector2.ZERO, size))
	if selected.is_empty():
		return
	var field := _field()
	var plate := Rect2(RIM + _plate_at * field.x, RIM, field.x, field.y)
	draw_style_box(get_theme_stylebox("plate", "DicePicker"), plate)


## Marks `kind` without telling anyone. The plate slides there if one was chosen before.
func select(kind: String) -> void:
	if kind == selected:
		return
	var place := float(DiceKind.ALL.find(kind))
	var first := selected.is_empty()
	selected = kind
	if _slide != null:
		_slide.kill()
	if first or not is_inside_tree():
		_move_plate(place)
	else:
		_slide = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_slide.tween_method(_move_plate, _plate_at, place, SLIDE_TIME)
	_refresh()


func _on_pressed(kind: String) -> void:
	if kind == selected:
		return
	select(kind)
	chosen.emit(kind)


func _move_plate(place: float) -> void:
	_plate_at = place
	queue_redraw()


func _field() -> Vector2:
	return Vector2((size.x - 2.0 * RIM) / DiceKind.ALL.size(), size.y - 2.0 * RIM)


## The fields reach from rim to rim, so there are no dead spots between them.
func _lay_out() -> void:
	var field := _field()
	for i: int in DiceKind.ALL.size():
		var button := _buttons[DiceKind.ALL[i]]
		button.position = Vector2(RIM + i * field.x, 0.0)
		button.size = Vector2(field.x, size.y)
	queue_redraw()


func _refresh() -> void:
	var plate := get_theme_stylebox("plate", "DicePicker") as StyleBoxFlat
	plate.bg_color = Settings.triangle_color
	for kind: String in _buttons:
		var color := UiStyle.text_on(Settings.triangle_color)
		if kind != selected:
			color = Color(UiStyle.LIGHT_TEXT, QUIET_ALPHA)
		_buttons[kind].add_theme_color_override("font_color", color)
		_buttons[kind].add_theme_color_override("icon_normal_color", color)
		for state: String in ["hover", "pressed", "hover_pressed", "focus"]:
			_buttons[kind].add_theme_color_override("font_%s_color" % state, color)
			_buttons[kind].add_theme_color_override("icon_%s_color" % state, color)
	queue_redraw()
