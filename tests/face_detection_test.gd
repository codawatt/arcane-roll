extends Node3D
## Verifies for every die that the app reads the number that is really engraved on it.
## On start, for each shape: the table covers all values; every number is found while lying
## tilted; every number can be turned upright to the camera; and the numbers cut into the
## model stand on the faces the table says. Without a screen the test then ends, with exit
## code 1 if anything was wrong.
## Then: tap / click / Space shows the values in turn, to compare by eye. K: next kind.
## T shows a random tilted orientation (desktop only).

const POSES_PER_VALUE := 60

var _failures := 0
var _checks := 0
var _shown := -1

@onready var _tray: DiceTray = $DiceTray
@onready var _camera: Camera3D = $CameraRig/Camera3D
@onready var _info_label: Label = $HUD/InfoLabel


func _ready() -> void:
	for kind: String in DiceKind.ALL:
		_tray.set_kind(kind)
		_check_results(kind)
		for i: int in _tray.dice.size():
			_check_reading(_tray.dice[i])
			_check_showing(i)
			_check_model(_tray.dice[i])
	if _failures == 0:
		print("[FaceDetectionTest] PASS: %d checks on %s" % [_checks, ", ".join(DiceKind.ALL)])
	else:
		push_error("[FaceDetectionTest] FAIL: %d of %d checks" % [_failures, _checks])
	if DisplayServer.get_name() == "headless":
		get_tree().quit(0 if _failures == 0 else 1)
	_tray.set_kind(Settings.dice_kind)
	_show_next()


func _unhandled_input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if (touch != null and touch.pressed) or event.is_action_pressed("ui_accept"):
		_show_next()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_T:
		for die: Die in _tray.dice:
			die.global_basis = _tilt(die.shape.half_gap() * 0.94) * die.global_basis
		_update_label("Tilted")
	elif event is InputEventKey and event.pressed and event.keycode == KEY_K:
		var next := (DiceKind.ALL.find(_tray.kind) + 1) % DiceKind.ALL.size()
		_tray.set_kind(DiceKind.ALL[next])
		_shown = -1
		_show_next()


## Every result can be shown, and the values of the dice add up to it again.
func _check_results(kind: String) -> void:
	for result: int in range(1, DiceKind.sides(kind) + 1):
		var values := DiceKind.values_for(kind, result)
		_check(values.size() == _tray.dice.size(), "%s: one value per die" % kind)
		_check(DiceKind.total(kind, values) == result, "%s: %d adds up" % [kind, result])
		for i: int in values.size():
			_check(
				values[i] in _tray.dice[i].shape.values, "%s: %d is on a die" % [kind, values[i]]
			)


func _check_reading(die: Die) -> void:
	var shape := die.shape
	var largest := shape.half_gap() * 0.94  # The intended value must still win.
	for value: int in shape.values:
		for i: int in POSES_PER_VALUE:
			die.global_basis = shape.resting(value, _tray.away(), randf() * TAU)
			_check(die.get_value_toward(Vector3.UP) == value, "%s lies with %d" % [die.name, value])
			_check(die.get_alignment(value, Vector3.UP) > 0.9999, "lies flat")
			die.global_basis = _tilt(largest) * die.global_basis
			_check(die.get_value_toward(Vector3.UP) == value, "%d is found when tilted" % value)


func _check_showing(i: int) -> void:
	var die := _tray.dice[i]
	var view := _tray.view_of(i)
	var place := die.resting_place() + _camera.global_basis * die.shape.show_move
	var straight := view.z.angle_to(_camera.global_position - place)
	_check(straight < deg_to_rad(28.0), "%s shows its result to the camera" % _tray.kind)
	_check(view.y.dot(_camera.global_basis.y) > 0.93, "upright for the player")
	for value: int in die.shape.values:
		die.global_basis = die.shape.resting(value, _tray.away(), randf_range(-0.9, 0.9))
		die.global_basis = die.pose_showing(value, view)
		_check(die.get_value_shown_to(view) == value, "%d is shown" % value)
		var fit := die.get_shown_alignment(view)
		_check(fit.x > 0.9999 and fit.y > 0.9999, "%d is shown squarely and upright" % value)
		_check(is_equal_approx(die.global_basis.determinant(), 1.0), "the die is not mirrored")


## Compares the table with the model: the floors of the cut numbers know their value.
func _check_model(die: Die) -> void:
	var shape := die.shape
	var mesh := die.model.get_mesh_instance().mesh
	_check(mesh.get_surface_count() == 3, "stone, walls and core")
	var core := mesh.surface_get_arrays(2)
	var points: PackedVector3Array = core[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = core[Mesh.ARRAY_NORMAL]
	var marks: PackedVector2Array = core[Mesh.ARRAY_TEX_UV2]
	var found := {}
	for i: int in points.size():
		var value := shape.values[roundi(marks[i].x)]
		var view := -1
		for candidate: int in shape.views_of(value):
			if shape.view_normals[candidate].dot(normals[i]) > 0.999:
				view = candidate
		_check(view >= 0, "a cut %d stands where the table says" % value)
		if view >= 0:
			found[view] = true
			var height := points[i].dot(shape.view_normals[view])
			_check(height < shape.face_distance and height > 0.1, "it lies below its face")
	_check(found.size() == shape.view_values.size(), "every number of the table is cut")


func _tilt(largest: float) -> Basis:
	var axis := Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1))
	return Basis(axis.normalized() if axis.length() > 0.01 else Vector3.RIGHT, randf() * largest)


func _show_next() -> void:
	_shown = (_shown + 1) % DiceKind.sides(_tray.kind)
	var values := DiceKind.values_for(_tray.kind, _shown + 1)
	for i: int in values.size():
		_tray.dice[i].global_basis = _tray.dice[i].shape.resting(values[i], _tray.away(), 0.4)
	_update_label("Expected %d on top" % (_shown + 1))


func _update_label(header: String) -> void:
	_info_label.text = (
		"%s: %s\nRead: %d\n\nTap / Space: next value\nK: next kind   T: random tilt"
		% [_tray.kind, header, DiceKind.total(_tray.kind, _tray.values_on_top())]
	)


func _check(passed: bool, what: String) -> void:
	_checks += 1
	if not passed:
		_failures += 1
		if _failures < 20:
			push_error("[FaceDetectionTest] FAIL: " + what)
