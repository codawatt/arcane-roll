class_name RollResolver
extends RefCounted
## Decides each roll, independently of input and animation (GDD §4 "Rolling Fairness"):
##   1. roll_result() - a uniformly random number from 1 to the sides of the kind of dice.
##   2. rest_poses()  - for each die a lying pose that has its part of the number on top.
##   3. verify()      - confirms that the dice actually show the result.
## Motion input never reaches this class, so it cannot influence results.

## The number lands turned away from the player's view by an angle between these, to either
## side. Rests then don't look identical, two sides stay in view and the way to upright is short.
const MIN_REST_YAW_DEG := 15.0
const MAX_REST_YAW_DEG := 50.0
## A value must point within ~8 degrees of straight up to count as settled. The faces of a
## D20 are 42 degrees apart.
const MIN_VERIFIED_ALIGNMENT := 0.99

var _result_rng := RandomNumberGenerator.new()  # Results only.
var _pose_rng := RandomNumberGenerator.new()  # Cosmetic choices only; never affects results.


## Pass a seed >= 0 for reproducible tests. Real play uses the default (fresh random seeds).
func _init(seed_value: int = -1) -> void:
	if seed_value >= 0:
		_result_rng.seed = seed_value
		_pose_rng.seed = seed_value + 1
	else:
		_result_rng.randomize()
		_pose_rng.randomize()


## Uniform over 1..sides. randi_range uses unbiased bounded generation, so every result has
## exactly the same probability. A D100 is one draw from 1 to 100; its two dice only show it.
func roll_result(kind: String) -> int:
	return _result_rng.randi_range(1, DiceKind.sides(kind))


## One lying pose per die, together showing `result` on top.
## away: the horizontal direction in which the player looks.
func rest_poses(tray: DiceTray, result: int) -> Array[Basis]:
	var values := DiceKind.values_for(tray.kind, result)
	var poses: Array[Basis] = []
	for i: int in tray.dice.size():
		poses.append(rest_pose(tray.dice[i].shape, values[i], tray.away()))
	return poses


func rest_pose(shape: DieShape, value: int, away: Vector3) -> Basis:
	var yaw := deg_to_rad(_pose_rng.randf_range(MIN_REST_YAW_DEG, MAX_REST_YAW_DEG))
	return shape.resting(value, away, yaw if _pose_rng.randi_range(0, 1) == 0 else -yaw)


## True if the dice show `expected` on top and lie flat enough to be read without doubt.
static func verify(tray: DiceTray, expected: int) -> bool:
	var values := tray.values_on_top()
	for i: int in tray.dice.size():
		if tray.dice[i].get_alignment(values[i], Vector3.UP) < MIN_VERIFIED_ALIGNMENT:
			return false
	return DiceKind.total(tray.kind, values) == expected
