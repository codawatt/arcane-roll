class_name RollController
extends Screen
## Roll screen. Flow: LOCKED -> READY -> ROLLING -> REVEALING -> RESULT, plus
## RESULT -> READY (Roll Again). Confirm or Back leaves the screen. Each result comes from
## RollResolver before any animation starts; the dice only animate toward the poses built
## from that result, so animation can never change the outcome.
## The dice land with the result on top, like real dice. While REVEALING they then turn it
## straight to the player and its face shines, so there is no doubt which one counts.
## The highest result of the dice is celebrated, after the lowest one they stumble.

signal exit_requested
signal state_changed(new_state: State)

enum State { LOCKED, READY, ROLLING, REVEALING, RESULT }

## Tumble strength for the Roll button. A shake passes its own strength and gyro axis.
const BUTTON_ROLL_INTENSITY := 0.6
## Phone rotation maps onto the tumble with this sign: +1 = the die turns with the phone
## (chosen on device).
const SPIN_SIGN := 1.0
## Below this gyro speed (rad/s) the phone's rotation is ignored and the tumble axis is random.
const MIN_TWIST_SPEED := 1.0
## Gyro speed (rad/s) that counts as a full-strength twist.
const STRONG_TWIST_SPEED := 8.0
## Seconds the landed die rests before it turns, so the landing itself is seen.
const REVEAL_DELAY := 0.16

## Key twist unlocks and rolls again. Mirrors Settings.motion_gestures (user option).
var motion_gestures_enabled := true
var _state := State.LOCKED
var _tray: DiceTray
var _resolver := RollResolver.new()
var _result := 0  # Generated result of the current roll.
var _shown_values := PackedInt32Array()  # Read from the settled dice: what the player sees.
var _camera: Camera3D
var _status_tween: Tween
var _hint_text := ""
@onready var _hint: Control = %Hint
@onready var _hint_gesture: PhoneGesture = %HintGesture
@onready var _status_label: Label = %StatusLabel
@onready var _result_label: Label = %ResultLabel
@onready var _roll_button: Button = %RollButton
@onready var _roll_again_button: Button = %RollAgainButton
@onready var _confirm_button: Button = %ConfirmButton
@onready var _motion: MotionInput = $MotionInput
@onready var _lock_overlay: LockOverlay = %LockOverlay


## Called by Main before the screen enters the tree.
func setup(tray: DiceTray) -> void:
	_tray = tray
	_camera = tray.camera


func _ready() -> void:
	assert(_tray != null, "RollController.setup() must be called before the screen is added.")
	_motion.shake_detected.connect(_on_shake_detected)
	_motion.accelerometer_detected.connect(_refresh_ui)
	_motion.twist_detected.connect(_on_twist_detected)
	_motion.gyroscope_detected.connect(_refresh_ui)
	_lock_overlay.tapped.connect(_on_unlock_pressed)
	_roll_button.pressed.connect(_on_roll_pressed)
	_roll_again_button.pressed.connect(_on_roll_again_pressed)
	_confirm_button.pressed.connect(exit_requested.emit)
	_tray.roll_finished.connect(_on_roll_finished)
	_tray.impact.connect(_on_impact)
	_tray.tumble_finished.connect(Sfx.stop_rattle)
	_tray.turn_arrived.connect(_on_turn_arrived)
	_tray.thudded.connect(_on_thudded)
	Settings.changed.connect(_apply_settings)
	_apply_settings()


func _exit_tree() -> void:
	# The dice outlive this screen: disconnect explicitly, then land any roll in
	# progress (Back mid-roll) instead of leaving the dice frozen mid-air.
	Sfx.stop_rattle()
	if is_instance_valid(_tray):
		if _tray.roll_finished.is_connected(_on_roll_finished):
			_tray.roll_finished.disconnect(_on_roll_finished)
		if _tray.impact.is_connected(_on_impact):
			_tray.impact.disconnect(_on_impact)
		if _tray.tumble_finished.is_connected(Sfx.stop_rattle):
			_tray.tumble_finished.disconnect(Sfx.stop_rattle)
		if _tray.turn_arrived.is_connected(_on_turn_arrived):
			_tray.turn_arrived.disconnect(_on_turn_arrived)
		if _tray.thudded.is_connected(_on_thudded):
			_tray.thudded.disconnect(_on_thudded)
		_tray.finish_roll_now()
		if _state == State.REVEALING or _state == State.RESULT:
			_tray.return_to_rest()  # The menu's preview spins dice that lie flat.


## Android sent the app to the background: land the roll now, so the
## player returns to a result instead of a half-finished tumble.
func on_app_paused() -> void:
	if _state == State.ROLLING:
		_tray.finish_roll_now()  # Emits roll_finished, which starts the reveal.
	if _state == State.REVEALING:
		_tray.finish_turn_now()  # Emits turn_arrived, which shows the result.


# --- Input handlers: silently ignore requests that don't fit the current state ---


func _on_unlock_pressed() -> void:
	if _state == State.LOCKED:
		_change_state(State.READY)


func _on_roll_again_pressed() -> void:
	if _state == State.RESULT:
		_tray.return_to_rest()
		_change_state(State.READY)


func _on_roll_pressed() -> void:
	_start_roll(BUTTON_ROLL_INTENSITY, Vector3.ZERO)


## A deliberate shake rolls the die. The shake's strength and the phone's twist shape
## the tumble (intensity and direction); the result is still decided by RollResolver.
func _on_shake_detected(shake_intensity: float) -> void:
	# Read the gyro before _start_roll(): leaving Ready deactivates and resets MotionInput.
	var twist := MotionInput.device_to_world(_motion.angular_velocity, _camera) * SPIN_SIGN
	var twist_speed := twist.length()
	var twist_intensity := clampf(twist_speed / STRONG_TWIST_SPEED, 0.0, 1.0)
	var spin_axis := twist if twist_speed >= MIN_TWIST_SPEED else Vector3.ZERO
	_start_roll(maxf(shake_intensity, twist_intensity), spin_axis)


## Key twist: unlock when Locked, roll again on the Result screen. Ignored in other states.
func _on_twist_detected() -> void:
	if not motion_gestures_enabled:
		return
	match _state:
		State.LOCKED:
			_on_unlock_pressed()
		State.RESULT:
			_on_roll_again_pressed()


## GDD: sensors run only while unlocked (Ready). With motion gestures on (user option),
## they also run while Locked and on the Result screen to catch the key twist.
## They never run while the die is moving.
func _update_motion() -> void:
	var listening := (
		_state == State.READY
		or (motion_gestures_enabled and (_state == State.LOCKED or _state == State.RESULT))
	)
	_motion.set_active(listening)


func _apply_settings() -> void:
	motion_gestures_enabled = Settings.motion_gestures
	_hint_gesture.accent = UiStyle.accent()
	_update_motion()
	_refresh_ui()


func _twist_available() -> bool:
	return motion_gestures_enabled and _motion.has_gyroscope()


## Single entry point for roll requests: Roll button and shake gesture.
## intensity (0..1) and spin_axis only shape the animation, never the result.
func _start_roll(intensity: float, spin_axis: Vector3) -> void:
	if _state != State.READY:
		return  # E.g. a double-tap or a shake while already rolling.
	# Fairness order (GDD §4): the result is decided first, independent of animation.
	_result = _resolver.roll_result(_tray.kind)
	var targets := _resolver.rest_poses(_tray, _result)
	_change_state(State.ROLLING)
	_tray.roll_to(targets, intensity, spin_axis)
	Sfx.start_rattle(intensity)


# --- State machine ---


static func _is_allowed(from: State, to: State) -> bool:
	match from:
		State.LOCKED:
			return to == State.READY
		State.READY:
			return to == State.ROLLING
		State.ROLLING:
			return to == State.REVEALING
		State.REVEALING:
			return to == State.RESULT
		State.RESULT:
			return to == State.READY
	return false


func _change_state(to: State) -> void:
	if not _is_allowed(_state, to):
		push_error(
			"RollController: illegal transition %s -> %s" % [State.keys()[_state], State.keys()[to]]
		)
		return
	var from := _state
	_state = to
	_update_motion()
	_refresh_ui()
	_on_transition(from, to)
	state_changed.emit(_state)


func _refresh_ui() -> void:
	_roll_button.visible = _state == State.READY
	_roll_again_button.visible = _state == State.RESULT
	_confirm_button.visible = _state == State.RESULT
	_lock_overlay.set_twist_hint(_twist_available())
	_lock_overlay.set_shown(_state == State.LOCKED)
	if _state != State.RESULT:
		_result_label.text = ""
	_show_hint()


## What the player can do now, with the matching phone gesture beside it.
func _show_hint() -> void:
	match _state:
		State.READY when _motion.has_accelerometer():
			_set_hint("Shake or tap Roll", PhoneGesture.Gesture.SHAKE)
		State.READY:
			_set_hint("Tap Roll")
		State.RESULT when _twist_available():
			_set_hint("Twist to roll again", PhoneGesture.Gesture.TWIST)
		_:
			_set_hint("")  # Locked: the overlay explains. Moving: nothing distracts.


## Cross-fades the hint instead of letting it jump. gesture < 0 shows text only.
func _set_hint(text: String, gesture: int = -1) -> void:
	if _hint_text == text:
		return
	_hint_text = text
	if _status_tween != null:
		_status_tween.kill()
	_status_tween = create_tween()
	_status_tween.tween_property(_hint, "modulate:a", 0.0, 0.12)
	if text.is_empty():
		return
	_status_tween.tween_callback(
		func() -> void:
			_status_label.text = text
			_hint_gesture.visible = gesture >= 0
			if gesture >= 0:
				_hint_gesture.gesture = gesture as PhoneGesture.Gesture
	)
	_status_tween.tween_property(_hint, "modulate:a", 1.0, 0.2)


# --- Rolling ---


func _on_roll_finished() -> void:
	if _state != State.ROLLING:
		return
	Sfx.stop_rattle()  # In case the roll was cut short (fast-forward on pause).
	# GDD §4 steps 5-7: read the numbers from how the dice lie, verify, display.
	_verify_result()
	_shown_values = _tray.values_on_top()  # Always show what the dice show.
	_change_state(State.REVEALING)
	_tray.reveal(_shown_values, REVEAL_DELAY)


## The result has turned to the player: show the number together with it.
func _on_turn_arrived() -> void:
	if _state == State.REVEALING:
		_change_state(State.RESULT)


func _verify_result() -> void:
	if not RollResolver.verify(_tray, _result):
		# Only possible if a die's table or the resolver is broken; fail loudly in debug.
		push_error(
			(
				"Roll verification failed: %s generated %d, the dice show %s"
				% [_tray.kind, _result, _tray.values_on_top()]
			)
		)
		assert(false, "Roll verification failed")


# --- Feedback ---


## Sound and visual feedback for each state change.
func _on_transition(from: State, to: State) -> void:
	if from == State.LOCKED and to == State.READY:
		Sfx.play(Sfx.Sound.UNLOCK)
		_tray.pulse()
	elif to == State.RESULT:
		_present_result()


## The number pops in with a small overshoot, in the accent color. The dice pop once and
## light runs over the face with the result. The highest and the lowest result get their own
## show; the lowest has no chime, its sound is the thud.
func _present_result() -> void:
	var result := DiceKind.total(_tray.kind, _shown_values)
	if DiceKind.is_lowest(result):
		_tray.stumble(_shown_values)
	else:
		Sfx.play(Sfx.Sound.REVEAL)
		if DiceKind.is_highest(_tray.kind, result):
			_tray.celebrate(_shown_values)
		else:
			_tray.pulse(0.08)
			_tray.shine(_shown_values)
	_result_label.text = str(result)
	_result_label.add_theme_color_override("font_color", UiStyle.accent())
	_result_label.pivot_offset = _result_label.size / 2.0
	_result_label.scale = Vector2.ONE * 0.3
	_result_label.modulate.a = 0.0
	var tween := create_tween().set_parallel()
	(
		tween
		. tween_property(_result_label, "scale", Vector2.ONE, 0.45)
		. set_trans(Tween.TRANS_BACK)
		. set_ease(Tween.EASE_OUT)
	)
	tween.tween_property(_result_label, "modulate:a", 1.0, 0.15)


func _on_thudded() -> void:
	Sfx.play(Sfx.Sound.THUD)


func _on_impact(strength: float) -> void:
	Sfx.play_impact(strength)
