class_name UiStyle
extends RefCounted
## Shared look and motion of the interface: the accent color the player picked
## (Settings.triangle_color), the primary buttons that wear it, and the press feedback.

const PRESSED_SCALE := 0.96
const PRESS_TIME := 0.07
const RELEASE_TIME := 0.22
const DARK_TEXT := Color("15121f")
const LIGHT_TEXT := Color("f2eeff")


## The accent, always bright enough to read on the dark interface.
static func accent() -> Color:
	return Settings.triangle_color.lightened(0.25)


## Dark or light, whichever is easier to read on `background`.
static func text_on(background: Color) -> Color:
	return DARK_TEXT if background.get_luminance() > 0.45 else LIGHT_TEXT


## Paints the theme's PrimaryButton variation in the accent color.
static func apply_accent(theme: Theme) -> void:
	var base := Settings.triangle_color
	var text := text_on(base)
	var fills := {
		"normal": base,
		"hover": base.lightened(0.1),
		"pressed": base.lightened(0.25),
	}
	for state: String in fills:
		(theme.get_stylebox(state, "PrimaryButton") as StyleBoxFlat).bg_color = fills[state]
	for item: String in ["font_color", "font_hover_color", "font_pressed_color"]:
		theme.set_color(item, "PrimaryButton", text)


## Buttons give way a little under the finger and spring back.
static func add_press_feedback(button: BaseButton) -> void:
	button.button_down.connect(_scale_to.bind(button, PRESSED_SCALE, PRESS_TIME, Tween.TRANS_SINE))
	button.button_up.connect(_scale_to.bind(button, 1.0, RELEASE_TIME, Tween.TRANS_BACK))


static func _scale_to(
	button: BaseButton, target: float, time: float, transition: Tween.TransitionType
) -> void:
	if not button.is_inside_tree():
		return
	button.pivot_offset = button.size / 2.0
	var tween := button.create_tween().set_trans(transition).set_ease(Tween.EASE_OUT)
	tween.tween_property(button, "scale", Vector2.ONE * target, time)


## Fades a control in.
static func fade_in(control: CanvasItem, time: float = 0.22) -> void:
	control.modulate.a = 0.0
	control.create_tween().tween_property(control, "modulate:a", 1.0, time)
