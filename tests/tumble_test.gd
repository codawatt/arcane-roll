extends Node3D
## Manual check of tumble feel, reveal, verification and frame-rate independence.
## Tap / Space: roll at intensity 0.6.   1 / 2 / 3: roll at intensity 0 / 0.5 / 1.
## F: cycle the frame cap (uncapped / 30 / 60 / 120).
## K: next kind of dice.

const FPS_CAPS: Array[int] = [0, 30, 60, 120]

var _resolver := RollResolver.new()
var _result := 0
var _fps_cap_index := 0
var _roll_start_ms := 0
var _bounces := 0
var _last_report := "No roll yet"

@onready var _tray: DiceTray = $DiceTray
@onready var _info_label: Label = $HUD/InfoLabel


func _ready() -> void:
	_tray.set_kind(Settings.dice_kind)
	_tray.roll_finished.connect(_on_roll_finished)
	_tray.impact.connect(_on_impact)
	_tray.turn_arrived.connect(_on_turn_arrived)
	_refresh_label()


func _unhandled_input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if (touch != null and touch.pressed) or event.is_action_pressed("ui_accept"):
		_roll(0.6)
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_1:
			_roll(0.0)
		KEY_2:
			_roll(0.5)
		KEY_3:
			_roll(1.0)
		KEY_F:
			_fps_cap_index = (_fps_cap_index + 1) % FPS_CAPS.size()
			Engine.max_fps = FPS_CAPS[_fps_cap_index]
			_refresh_label()
		KEY_K:
			if not _tray.is_busy():
				var next := (DiceKind.ALL.find(_tray.kind) + 1) % DiceKind.ALL.size()
				_tray.set_kind(DiceKind.ALL[next])
				_result = 0
				_refresh_label()


func _reveal() -> void:
	if _result == 0:
		return
	var values := DiceKind.values_for(_tray.kind, _result)
	_tray.reveal(values, 0.16)


func _on_turn_arrived() -> void:
	if _result > 0 and not _tray.dice[0].is_rolling():
		_tray.shine(DiceKind.values_for(_tray.kind, _result))


func _roll(intensity: float) -> void:
	if _tray.dice[0].is_rolling():
		return
	_result = _resolver.roll_result(_tray.kind)
	_tray.roll_to(_resolver.rest_poses(_tray, _result), intensity)
	_roll_start_ms = Time.get_ticks_msec()
	_bounces = 0
	_last_report = "Rolling at intensity %.1f..." % intensity
	_refresh_label()


func _on_impact(_strength: float) -> void:
	_bounces += 1


func _on_roll_finished() -> void:
	_last_report = (
		"Rolled %d   Detected %d   Verified %s\nPlanned %.2f s   Measured %.2f s   Bounces %d"
		% [
			_result,
			DiceKind.total(_tray.kind, _tray.values_on_top()),
			RollResolver.verify(_tray, _result),
			_tray.dice[0].get_roll_duration(),
			(Time.get_ticks_msec() - _roll_start_ms) / 1000.0,
			_bounces
		]
	)
	_reveal()
	_refresh_label()


func _refresh_label() -> void:
	var cap := FPS_CAPS[_fps_cap_index]
	_info_label.text = (
		(
			"%s\n\n%s  (K)   FPS cap: %s  (F)\n"
			+ "Tap / Space: roll   1 / 2 / 3: intensity 0 / 0.5 / 1"
		)
		% [_last_report, _tray.kind, "none" if cap == 0 else str(cap)]
	)
