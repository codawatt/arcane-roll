extends Node3D
## Proves for every kind of dice that the shown results are uniform and always match the
## generated result. On start: ROLLS full rolls per kind (result -> lying poses -> reading ->
## verification) plus a chi-square check on the results that were read.
## Without a screen the test then ends, with exit code 1 if a check failed.
## Name kinds after "--" to test only these: -- D20 D100
## Otherwise: tap / click / Space performs a single roll (instant snap, no animation).

const ROLLS := 100_000
## A perfectly fair die fails the chi-square check by chance once in this many runs per kind.
const FALSE_ALARM_Z := 4.265  # 1 in 100,000: there are seven kinds and many runs.
## Set >= 0 to reproduce a specific run (the seed is printed every run); -1 = new seed.
const FIXED_SEED := -1

var _resolver: RollResolver
var _summary := PackedStringArray()

@onready var _tray: DiceTray = $DiceTray
@onready var _info_label: Label = $HUD/InfoLabel


func _ready() -> void:
	var seed_value := FIXED_SEED if FIXED_SEED >= 0 else randi()
	_resolver = RollResolver.new(seed_value)
	var passed := true
	var kinds := OS.get_cmdline_user_args()
	for kind: String in DiceKind.ALL:
		if kinds.is_empty() or kind in kinds:
			passed = _run_batch(kind) and passed
	var report := (
		"%s, seed %d\n%s" % ["PASS" if passed else "FAIL", seed_value, "\n".join(_summary)]
	)
	if passed:
		print("[FairnessTest] " + report)
	else:
		push_error("[FairnessTest] " + report)
	if DisplayServer.get_name() == "headless":
		get_tree().quit(0 if passed else 1)
	_info_label.text = report + "\n\nTap / Space: roll"


func _unhandled_input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if (touch != null and touch.pressed) or event.is_action_pressed("ui_accept"):
		_roll_once()


func _run_batch(kind: String) -> bool:
	_tray.set_kind(kind)
	var sides := DiceKind.sides(kind)
	var counts := PackedInt32Array()
	counts.resize(sides + 1)
	var wrong := 0
	for _i: int in ROLLS:
		var result := _resolver.roll_result(kind)
		_lay_down(result)
		if not RollResolver.verify(_tray, result):
			wrong += 1
		var read := DiceKind.total(kind, _tray.values_on_top())
		if read < 1 or read > sides:
			wrong += 1
		else:
			counts[read] += 1  # Tally what the player would see.
	var expected := float(ROLLS) / sides
	var chi_square := 0.0
	for value: int in range(1, sides + 1):
		chi_square += pow(counts[value] - expected, 2.0) / expected
	var limit := _chi_square_limit(sides - 1)
	_summary.append(
		(
			"  %-4s %d rolls: chi-square %.1f (limit %.1f), wrong %d"
			% [kind, ROLLS, chi_square, limit, wrong]
		)
	)
	return wrong == 0 and chi_square < limit


func _lay_down(result: int) -> void:
	var poses := _resolver.rest_poses(_tray, result)
	for i: int in poses.size():
		_tray.dice[i].basis = poses[i]


## Wilson and Hilferty's approximation of the chi-square distribution.
func _chi_square_limit(degrees: int) -> float:
	var part := 2.0 / (9.0 * degrees)
	return degrees * pow(1.0 - part + FALSE_ALARM_Z * sqrt(part), 3.0)


func _roll_once() -> void:
	var result := _resolver.roll_result(_tray.kind)
	_lay_down(result)
	_info_label.text = (
		"%s\n\nRolled: %d\nRead: %d\nVerified: %s\n\nTap / Space: roll"
		% [
			_tray.kind,
			result,
			DiceKind.total(_tray.kind, _tray.values_on_top()),
			RollResolver.verify(_tray, result)
		]
	)
