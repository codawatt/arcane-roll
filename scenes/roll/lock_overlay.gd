class_name LockOverlay
extends Control
## Locked-state overlay: dims the screen, shows a padlock over the die and, when twist
## gestures are available, a phone miming the key twist. Tapping it unlocks: the
## shackle springs open, a ring runs outward and the overlay fades.

signal tapped

const FADE_IN_TIME := 0.25
const OPEN_TIME := 0.28  # The shackle springs open...
const FADE_OUT_TIME := 0.25  # ...then everything fades.
const HINT_OUT_TIME := 0.1
const ICON_COLOR := Color(0.95, 0.93, 1.0)
const BADGE_COLOR := Color(0.082, 0.071, 0.122, 0.92)
const BADGE_RADIUS := 150.0
const BODY_SIZE := Vector2(116.0, 92.0)
const SHACKLE_RADIUS := 36.0
const SHACKLE_LEG := 30.0
const SHACKLE_WIDTH := 15.0

var _shown := true
var _twist_hint := false
var _open := 0.0  # 0 = locked, 1 = shackle fully open.
var _tween: Tween
var _padlock_body := StyleBoxFlat.new()

@onready var _badge: Control = %Badge
@onready var _hint: Control = $Hint
@onready var _hint_label: Label = %HintLabel
@onready var _gesture: PhoneGesture = %Gesture


func _ready() -> void:
	_padlock_body.bg_color = ICON_COLOR
	_padlock_body.set_corner_radius_all(20)
	_padlock_body.corner_detail = 12
	gui_input.connect(_on_gui_input)
	_badge.draw.connect(_draw_badge)
	Settings.changed.connect(_apply_accent)
	_apply_accent()
	_update_hint()


## Opens or closes the lock. Calling it with the current state does nothing.
func set_shown(shown: bool) -> void:
	if shown == _shown:
		return
	_shown = shown
	mouse_filter = Control.MOUSE_FILTER_STOP if shown else Control.MOUSE_FILTER_IGNORE
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	if shown:
		visible = true
		_set_open(0.0)
		_hint.modulate.a = 1.0
		_gesture.restart()
		_tween.tween_property(self, "modulate:a", 1.0, FADE_IN_TIME)
		return
	_tween.tween_method(_set_open, _open, 1.0, OPEN_TIME).set_trans(Tween.TRANS_BACK).set_ease(
		Tween.EASE_OUT
	)
	# The hint has done its job and leaves first, before the next one appears.
	_tween.parallel().tween_property(_hint, "modulate:a", 0.0, HINT_OUT_TIME)
	_tween.tween_property(self, "modulate:a", 0.0, FADE_OUT_TIME)
	_tween.tween_callback(hide)


func set_twist_hint(enabled: bool) -> void:
	if enabled == _twist_hint:
		return
	_twist_hint = enabled
	_update_hint()


func _update_hint() -> void:
	_hint_label.text = "Tap or twist to unlock" if _twist_hint else "Tap to unlock"
	_gesture.visible = _twist_hint
	_gesture.restart()


func _apply_accent() -> void:
	_gesture.accent = UiStyle.accent()
	_badge.queue_redraw()


func _on_gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton  # Touch arrives as mouse via emulation.
	if click != null and click.pressed and _shown:
		tapped.emit()


func _set_open(value: float) -> void:
	_open = value
	_badge.queue_redraw()


func _draw_badge() -> void:
	var center := _badge.size / 2.0
	_badge.draw_circle(center, BADGE_RADIUS, BADGE_COLOR, true, -1.0, true)
	_badge.draw_circle(center, BADGE_RADIUS, UiStyle.accent(), false, 5.0, true)
	if _open > 0.0:  # A ring runs outward as the lock opens.
		var wave := clampf(_open, 0.0, 1.0)
		_badge.draw_circle(
			center,
			BADGE_RADIUS * (1.0 + 0.45 * wave),
			Color(UiStyle.accent(), 0.8 * (1.0 - wave)),
			false,
			5.0,
			true
		)
	_draw_padlock(center + Vector2(0.0, 26.0))


## Body, keyhole, and a shackle that lifts and swings around its right leg.
func _draw_padlock(at: Vector2) -> void:
	var top := at.y - BODY_SIZE.y / 2.0
	var hinge := Vector2(at.x + SHACKLE_RADIUS, top)
	var points := PackedVector2Array([Vector2(at.x - SHACKLE_RADIUS, top + 8.0)])
	for step in 25:
		var angle := PI + PI * step / 24.0
		points.append(Vector2(at.x, top - SHACKLE_LEG) + Vector2.from_angle(angle) * SHACKLE_RADIUS)
	points.append(hinge + Vector2(0.0, 8.0))
	var swing := Transform2D(0.42 * _open, hinge) * Transform2D(0.0, -hinge)
	for i in points.size():
		points[i] = swing * points[i] + Vector2(0.0, -10.0 * _open)
	points[-1] = hinge + Vector2(0.0, 8.0)  # The right leg stays in the body.
	_badge.draw_polyline(points, ICON_COLOR, SHACKLE_WIDTH, true)
	_badge.draw_circle(points[0], SHACKLE_WIDTH / 2.0, ICON_COLOR, true, -1.0, true)
	_badge.draw_style_box(_padlock_body, Rect2(at - BODY_SIZE / 2.0, BODY_SIZE))
	var hole := Color(BADGE_COLOR, 1.0)
	_badge.draw_circle(at + Vector2(0.0, -8.0), 11.0, hole, true, -1.0, true)
	_badge.draw_line(at + Vector2(0.0, -8.0), at + Vector2(0.0, 18.0), hole, 9.0, true)
