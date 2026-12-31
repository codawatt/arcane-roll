extends Node
## Plays the real app from the menu to the result, many times, and checks what the player
## sees, with every kind of dice: the number, the values on top after landing, and the
## numbers that are turned to the camera and shine.
## Also leaves, pauses and rolls again at awkward moments.
## Ends by itself, with exit code 1 if a check failed. Run with tests/run_tests.sh, which
## starts one part each ("-- rolls D4 D6", "-- moments D20") with --fixed-fps: the app runs on
## a fixed clock as fast as the computer can, with the same steps every time.

const ROLLS := 14  # Per kind of dice.
const EXTREMES_TIME := 3.0  # Seconds until both the celebration and the stumble are over.
const TIMEOUT := 20.0  # Seconds of app time that any single step may take.

var _main: Node
var _tray: DiceTray
var _camera: Camera3D
var _failures := 0
var _checks := 0


func _ready() -> void:
	OS.low_processor_usage_mode = false  # No waiting between frames.
	# Without a window the screen would be a square, on which nothing ever leaves the sides.
	get_window().content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	var parts := OS.get_cmdline_user_args()
	_main = (load("res://scenes/main/main.tscn") as PackedScene).instantiate()
	add_child(_main)
	_tray = _main.get_node("World/DiceTray")
	_camera = _main.get_node("World/CameraRig/Camera3D")
	var screen := get_viewport().get_visible_rect().size
	_check(screen == Vector2(1080.0, 1920.0), "the test looks at a phone, not at %s" % screen)
	var kinds := DiceKind.ALL.filter(func(kind: String) -> bool: return kind in parts)
	if kinds.is_empty():
		kinds = DiceKind.ALL
	if parts.is_empty() or "menu" in parts:
		await _test_menu()
		_test_gestures()
	for kind: String in kinds:
		if parts.is_empty() or "rolls" in parts:
			await _start(kind)
			await _test_rolls()
		if parts.is_empty() or "moments" in parts:
			await _start(kind)
			await _test_quick_reroll()
			await _test_pause()
			await _test_extremes()
			await _test_leaving()
	print(
		(
			"[FlowTest] %s: %d checks, %d failed"
			% ["PASS" if _failures == 0 else "FAIL", _checks, _failures]
		)
	)
	_main.queue_free()
	for player: AudioStreamPlayer in Sfx.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
	for i in 60:  # The sound mixer runs in real time: let it put away what it played.
		OS.delay_msec(10)
		await get_tree().process_frame
	get_tree().quit(0 if _failures == 0 else 1)


func _test_menu() -> void:
	var menu := _main._current_screen as MainMenu
	_check(menu != null, "the app starts on the menu")
	for panel: BottomSheet in [menu._customize_panel, menu._credits_panel]:
		panel.open()
		await _seconds(1.0)
		_check(panel.is_open() and panel.visible, "%s opens" % panel.name)
		_check(_main._current_screen.handle_back(), "Back closes %s first" % panel.name)
		await _seconds(1.0)
		_check(not panel.visible, "%s is gone after closing" % panel.name)
	await _test_choosing(menu)
	menu = _main._current_screen as MainMenu
	menu._on_start_pressed()
	await _seconds(0.5)
	_check(_roll() != null, "Start leads to the roll screen")
	_check(_roll()._state == RollController.State.LOCKED, "the dice start locked")
	_roll()._on_roll_pressed()
	_check(_roll()._state == RollController.State.LOCKED, "locked dice do not roll")


## Every kind is one tap away, from any other one, also when tapped quickly.
func _test_choosing(menu: MainMenu) -> void:
	_check(_tray.kind == Settings.dice_kind, "the menu shows the saved dice")
	_check(menu._picker.selected == _tray.kind, "the bar marks the saved dice")
	for kind: String in ["D4", "D20", "D100", "D6", "D12", "D8", "D10", "D100", "D4"]:
		await _tap(menu, kind)
		await _until_changed()
		_check(_tray.kind == kind, "a tap on %s brings the %s" % [kind, kind])
		_check(menu._picker.selected == kind, "the bar marks the chosen dice")
		_check(_tray.dice.size() == (2 if kind == "D100" else 1), "one die, two for D100")
		await _seconds(0.6)
		for die: Die in _tray.dice:
			_check(die.model.scale.x > 0.8, "the new dice have their full size")
	for kind: String in ["D6", "D8", "D20", "D12", "D10"]:
		await _tap(menu, kind)
	await _until_changed()
	_check(_tray.kind == "D10" and Settings.dice_kind == "D10", "quick taps end on the last one")
	await _tap(menu, "D12")
	menu._on_start_pressed()  # Start before the new dice are loaded.
	await _seconds(0.5)
	_check(_tray.kind == Settings.dice_kind, "Start waits for the chosen dice")
	_main._handle_back()
	await _seconds(0.5)
	menu = _main._current_screen as MainMenu
	_check(menu._picker.selected == "D12", "the menu remembers the choice")


## A real tap in the middle of the field, so covered or misplaced buttons are noticed.
func _tap(menu: MainMenu, kind: String) -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = menu._picker._buttons[kind].get_global_rect().get_center()
		event.global_position = event.position
		get_viewport().push_input(event, true)
	await get_tree().process_frame


func _until_changed() -> void:
	var left := TIMEOUT
	while _tray.kind != Settings.dice_kind and left > 0.0:
		OS.delay_msec(1)  # Loading runs in real time.
		await get_tree().process_frame
		left -= get_process_delta_time()
	_check(left > 0.0, "the dice change in time")


## A fresh roll screen with these dice.
func _start(kind: String) -> void:
	if _roll() != null:
		_main._handle_back()
		await _seconds(2.0)
	Settings.dice_kind = kind
	_tray.set_kind(kind)
	(_main._current_screen as MainMenu)._on_start_pressed()
	await _seconds(2.5)
	_check(_tray.kind == kind and _roll() != null, "%s is ready" % kind)


func _test_rolls() -> void:
	var sides := DiceKind.sides(_tray.kind)
	var seen := {}
	_roll()._resolver = RollResolver.new(_seed_with_many_values())
	_roll()._on_unlock_pressed()
	for i: int in ROLLS:
		_roll()._start_roll(randf(), Vector3.ZERO)
		for die: Die in _tray.dice:
			_check(die.is_rolling(), "every die rolls")
		await _until(RollController.State.REVEALING)
		var result: int = _roll()._result
		seen[result] = true
		_check(result >= 1 and result <= sides, "the result is on the dice")
		_check_lying(result)
		await _until(RollController.State.RESULT)
		_check(_roll()._result_label.text == str(result), "the number is the result")
		await _seconds(1.0)
		_check_shown(result)
		_check(
			_tray.dice.all(func(die: Die) -> bool: return die.model.is_shining()),
			"the result shines"
		)
		_roll()._on_roll_again_pressed()
		_check(_roll()._state == RollController.State.READY, "Roll again leads to ready")
		await _seconds(1.2)
		_check(
			not _tray.dice.any(func(die: Die) -> bool: return die.model.is_shining()),
			"the shine ends"
		)
		_check_lying(result)
	_check(seen.size() >= _wanted_values(), "%d different results came up" % seen.size())


## All values of small dice and at least ten of large ones.
func _wanted_values() -> int:
	return mini(DiceKind.sides(_tray.kind), 10)


## Fixed start for the random results, so that the test tries many values every time.
## (Whether they come evenly is what fairness_test checks.)
func _seed_with_many_values() -> int:
	for candidate: int in 100_000:
		var resolver := RollResolver.new(candidate)
		var values := {}
		for i: int in ROLLS:
			values[resolver.roll_result(_tray.kind)] = true
		if values.size() >= _wanted_values():
			return candidate
	return 0


## A new roll while the dice are still on their way back from the last reveal.
func _test_quick_reroll() -> void:
	_roll()._on_unlock_pressed()
	for i in 6:
		_roll()._on_roll_pressed()
		await _until(RollController.State.RESULT)
		_roll()._on_roll_again_pressed()
		await get_tree().process_frame
		_roll()._on_roll_pressed()
		_check(_roll()._state == RollController.State.ROLLING, "rolls at once")
		await _until(RollController.State.REVEALING)
		_check_lying(_roll()._result)
		await _until(RollController.State.RESULT)
		_roll()._on_roll_again_pressed()


func _test_pause() -> void:
	_roll()._on_roll_pressed()
	await _seconds(0.2)
	_roll().on_app_paused()
	_check(_roll()._state == RollController.State.RESULT, "a pause while rolling shows the result")
	_check_shown(_roll()._result)
	_roll()._on_roll_again_pressed()
	_roll()._on_roll_pressed()
	await _until(RollController.State.REVEALING)
	_roll().on_app_paused()
	_check(_roll()._state == RollController.State.RESULT, "a pause while turning shows the result")
	_check_shown(_roll()._result)


## The highest result is celebrated, the lowest one stumbles, their neighbors do neither.
## Whatever the visible dice do, the number stays the same and they end where they belong.
func _test_extremes() -> void:
	var sides := DiceKind.sides(_tray.kind)
	var thuds := [0]
	var count := func() -> void: thuds[0] += 1
	_tray.thudded.connect(count)
	for result: int in [sides, 1, sides - 1, 2]:
		var special := result == sides or result == 1
		await _show_result(result)
		await _seconds(0.3)
		var acting := _tray.dice.filter(func(die: Die) -> bool: return die.model.is_acting())
		_check(acting.size() == (_tray.dice.size() if special else 0), "%d acts or not" % result)
		_check(_tray._sparkles.is_bursting() == (result == sides), "sparkles only for the highest")
		_check(thuds[0] == (1 if result == 1 else 0), "one thud, only for the lowest")
		for i in 20:
			_check_apart_and_visible()
			await _seconds(0.1)
		await _seconds(EXTREMES_TIME - 2.3)
		_check(_roll()._result_label.text == str(result), "the number stays %d" % result)
		_check_shown(result)
		_check_models_in_place()
		_check(not _tray._sparkles.visible, "the sparkles are gone")
		thuds[0] = 0
	# Rolling again in the middle of it ends it at once.
	for result: int in [sides, 1]:
		for moment: float in [0.05, 0.3, 0.9]:
			await _show_result(result)
			await _seconds(moment)
			_roll()._on_roll_again_pressed()
			await _seconds(0.4)
			_check_models_in_place()
			_check(not _tray._sparkles.visible, "no sparkles after rolling again")
			thuds[0] = 0
			await _seconds(0.5)
			_check(thuds[0] == 0, "no late thud")
	_tray.thudded.disconnect(count)


## Plays a roll that ends with `result`.
func _show_result(result: int) -> void:
	if _roll()._state == RollController.State.RESULT:
		_roll()._on_roll_again_pressed()
	for candidate: int in 100_000:
		if RollResolver.new(candidate).roll_result(_tray.kind) == result:
			_roll()._resolver = RollResolver.new(candidate)
			break
	_roll()._on_roll_pressed()
	await _until(RollController.State.RESULT)
	_check(_roll()._result == result, "the roll gives %d" % result)


func _check_models_in_place() -> void:
	for die: Die in _tray.dice:
		_check(die.model.position.is_zero_approx(), "the visible die is back in its place")
		var straight := Basis.from_scale(Vector3.ONE * die.model.size)
		_check(die.model.basis.is_equal_approx(straight), "it stands straight again")


## Also while they jump and stumble the dice stay on the screen and never touch.
func _check_apart_and_visible() -> void:
	var screen := get_viewport().get_visible_rect()
	for die: Die in _tray.dice:
		var middle := _camera.unproject_position(die.model.global_position)
		var edge := (
			die.model.global_position
			+ _camera.global_basis.x * die.shape.radius * die.model.global_basis.get_scale().x
		)
		var half := _camera.unproject_position(edge).x - middle.x
		_check(middle.x - half > 0.0 and middle.x + half < screen.size.x, "it stays on the screen")
	if _tray.dice.size() == 2:
		var gap := _tray.dice[0].model.global_position.distance_to(
			_tray.dice[1].model.global_position
		)
		_check(
			gap > 2.0 * _tray.dice[0].shape.radius * _tray.dice[0].model.size,
			"the acting dice never touch"
		)


## Back at each moment: the menu must get dice that lie flat and spin.
func _test_leaving() -> void:
	for state: int in RollController.State.values():
		if not _main._current_screen is RollController:
			_main._show_roll_screen()
			await get_tree().process_frame
		if state > RollController.State.LOCKED and _roll()._state == RollController.State.LOCKED:
			_roll()._on_unlock_pressed()
		if state > RollController.State.READY:
			if _roll()._state == RollController.State.RESULT:
				_roll()._on_roll_again_pressed()
			_roll()._on_roll_pressed()
			await _until(state)
		var moment: String = RollController.State.keys()[state]
		_main._handle_back()
		await _seconds(2.0)
		_check(_main._current_screen is MainMenu, "Back from %s leads to the menu" % moment)
		_check_lying(DiceKind.total(_tray.kind, _tray.values_on_top()))
		var before := _tray.dice[-1].global_basis
		await _seconds(0.5)
		_check(
			not _tray.dice[-1].global_basis.is_equal_approx(before),
			"preview spins after %s" % moment
		)


## Every moment of both gestures can be drawn at small and large size.
func _test_gestures() -> void:
	for kind: int in PhoneGesture.Gesture.values():
		var phone := PhoneGesture.new()
		phone.gesture = kind as PhoneGesture.Gesture
		for extent: float in [40.0, 164.0, 340.0]:
			phone.size = Vector2(extent, extent)
			phone._unit = extent / 1.45
			for corner: Vector2 in phone._to_screen(PhoneGesture._outline(0.27, 0.5, 0.095, 0.04)):
				_check(Rect2(Vector2.ZERO, phone.size).has_point(corner), "phone fits its box")
		phone.free()


## The dice lie flat in their places with `result` on top.
func _check_lying(result: int) -> void:
	var values := DiceKind.values_for(_tray.kind, result)
	for i: int in _tray.dice.size():
		var die := _tray.dice[i]
		_check(die.get_value_toward(Vector3.UP) == values[i], "%d lies on top" % values[i])
		_check(die.get_alignment(values[i], Vector3.UP) > 0.999, "the die lies flat")
		_check(die.global_position.is_equal_approx(die.resting_place()), "it lies in its place")
	if _tray.dice.size() == 2:
		var gap := _tray.dice[0].position.distance_to(_tray.dice[1].position)
		_check(
			gap > 2.0 * _tray.dice[0].shape.radius * _tray.dice[0].model.size,
			"two dice never touch"
		)


## What a player reads who looks through the camera, and that all of it is on the screen.
func _check_shown(result: int) -> void:
	var values := DiceKind.values_for(_tray.kind, result)
	var screen := get_viewport().get_visible_rect()
	for i: int in _tray.dice.size():
		var die := _tray.dice[i]
		var eye := (_camera.global_position - die.global_position).normalized()
		var right := _camera.global_basis.y.cross(eye).normalized()
		var view := Basis(right, eye.cross(right), eye)
		_check(die.get_value_shown_to(view) == values[i], "%d faces the player" % values[i])
		var fit := die.get_shown_alignment(view)
		var wanted := cos(deg_to_rad(die.shape.show_turn.length())) - 0.01
		_check(fit.x > wanted, "it faces them squarely (%.2f)" % fit.x)
		_check(fit.y > 0.93, "it stands upright (%.2f)" % fit.y)
		for side: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3.DOWN]:
			var rim := (
				die.global_position
				+ _camera.global_basis * side * die.shape.radius * die.model.size
			)
			_check(screen.has_point(_camera.unproject_position(rim)), "the die fits the screen")


func _roll() -> RollController:
	return _main._current_screen as RollController


func _until(state: int) -> void:
	var left := TIMEOUT
	while _roll()._state != state and left > 0.0:
		await get_tree().process_frame
		left -= get_process_delta_time()
	_check(left > 0.0, "reaches %s in time" % RollController.State.keys()[state])


func _seconds(time: float) -> void:
	await get_tree().create_timer(time).timeout


func _check(passed: bool, what: String) -> void:
	_checks += 1
	if not passed:
		_failures += 1
		push_error("[FlowTest] FAIL: " + what)
