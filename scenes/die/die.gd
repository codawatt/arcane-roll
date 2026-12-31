class_name Die
extends Node3D
## One die of any shape. Knows from its DieShape which way every number points, reports the
## number along a direction, plays tumble animations that end exactly on a requested pose, and
## turns to show a number to the player. What it looks like is the work of its DieModel.
## It never decides results: RollResolver does.

signal roll_finished
## Emitted at every bounce during a roll; strength is 0..1.
signal impact(strength: float)
## Emitted once per roll when the free tumble ends and the settle begins.
signal tumble_finished
## Emitted when a turn_to() first reaches its pose; only a tiny settle is left after it.
signal turn_arrived

## The whole roll is simulated at this fixed step when it starts, then played
## back by elapsed time, so it looks identical at 30, 60 or 120 FPS.
const SIM_STEP := 1.0 / 240.0
const MIN_BOUNCE_SPEED := 0.6  # Below this the die stops hopping.
## From here on the rocking can no longer be seen (2 degrees). The rest of it, half a
## second, is replaced by a short ease onto the exact pose, so the die never seems stuck.
const REST_ANGLE := 0.035  # rad
const REST_SPIN := 0.35  # rad/s
const REST_EASE_STEPS := 24  # 0.1 s
## Spring of turn_to(): starts from standstill, overshoots by about 3% and settles.
const TURN_FREQUENCY := 12.0  # rad/s
const TURN_DAMPING := 0.74
const TURN_ARRIVE_TIME := 0.36  # Seconds until the pose is first reached.
const TURN_TIME := 0.8  # Seconds until the settle is too small to see.
## Seconds a new roll takes to bring a shown die back over its resting place.
const RETURN_TIME := 0.25

@export var shape: DieShape:
	set = set_shape

@export_group("Tumble")
## Spin speed in rad/s at intensity 0 and at intensity 1.
@export var min_spin_speed := 18.0
@export var max_spin_speed := 40.0
## How fast the spin slows down (exponential, per second).
@export var spin_drag := 1.6
## Extra random spin added at each bounce, per unit of impact speed.
@export var impact_spin_kick := 1.2

@export_group("Hop")
## Launch speed at intensity 0 and at intensity 1 (a die is about 1 unit wide).
@export var min_hop_speed := 3.5
@export var max_hop_speed := 6.5
@export var gravity := 25.0
## Fraction of speed kept after each bounce.
@export_range(0.0, 0.9) var bounce_restitution := 0.35

@export_group("Settle")
## Once on the ground and slower than this (rad/s), the die tips onto its nearest face.
@export var settle_start_speed := 7.0
## Spring frequency of a D6 in rad/s: higher = quicker settle. Dice with more faces have a
## shorter way to the next one and rock faster.
@export var settle_frequency := 8.0
## Below 1.0 the die overshoots and rocks before resting; lower = more rocking.
@export_range(0.1, 1.0) var settle_damping_ratio := 0.45
## Hard limit for one roll; the die always lands by then.
@export var max_roll_time := 4.0

@export_group("Preview settle")
## Spring used when the menu's spinning preview eases into its square-on rest.
## Higher frequency = snappier; lower damping = more overshoot.
@export var preview_settle_frequency := 7.0
@export_range(0.1, 1.0) var preview_settle_damping := 0.45

var _rest_position := Vector3.ZERO
var _rng := RandomNumberGenerator.new()  # Cosmetic only (tumble axes); never affects results.
var _rolling := false
var _frames: Array[Quaternion] = []  # Simulated orientation per SIM_STEP.
var _heights := PackedFloat32Array()  # Simulated hop height per SIM_STEP.
var _impact_times := PackedFloat32Array()
var _impact_strengths := PackedFloat32Array()
var _next_impact := 0
var _settle_start_time := 0.0
var _target := Quaternion.IDENTITY
var _correction := Quaternion.IDENTITY
var _play_time := 0.0
var _settling := false
var _settle_from := Basis.IDENTITY
var _settle_angle := 0.0
var _settle_velocity := 0.0
var _settle_target := 0.0
var _tumble_signaled := false
var _turn_tween: Tween
var _turn_from := Quaternion.IDENTITY
var _turn_target := Quaternion.IDENTITY
var _turn_from_offset := Vector3.ZERO
var _turn_target_offset := Vector3.ZERO
var _turn_announced := false
var _roll_start_offset := Vector3.ZERO  # Where the die was, relative to its resting place.
@onready var model: DieModel = $Model


func _ready() -> void:
	_rest_position = position
	_rng.randomize()
	set_process(false)
	if shape != null:
		model.build(shape)


func set_shape(value: DieShape) -> void:
	shape = value
	if is_node_ready() and shape != null:
		model.build(shape)


# --- Reading ---


## The value that is read from world_direction (straight above for a lying die).
func get_value_toward(world_direction: Vector3) -> int:
	return shape.value_toward(global_basis.orthonormalized().inverse() * world_direction)


## How squarely a value points along world_direction: 1.0 = exactly, 0.0 = sideways.
func get_alignment(value: int, world_direction: Vector3) -> float:
	var direction := global_basis.orthonormalized() * shape.read_direction(value)
	return direction.dot(world_direction.normalized())


## The value a viewer reads who looks at the die from view.z with view.y up: the engraved
## number that faces them, and on a D4 the one of its three numbers that stands upright.
func get_value_shown_to(view: Basis) -> int:
	return shape.view_values[_view_shown_to(view)]


## How squarely (x) and how upright (y) that number stands for the viewer; 1.0 = exactly.
func get_shown_alignment(view: Basis) -> Vector2:
	var own := global_basis.orthonormalized()
	var shown := _view_shown_to(view)
	return Vector2(
		(own * shape.view_normals[shown]).dot(view.z), (own * shape.view_ups[shown]).dot(view.y)
	)


func _view_shown_to(view: Basis) -> int:
	var local := global_basis.orthonormalized().inverse() * view
	var best := 0
	var best_match := -INF
	for i: int in shape.view_values.size():
		var fit := shape.view_normals[i].dot(local.z) + 0.05 * shape.view_ups[i].dot(local.y)
		if fit > best_match:
			best_match = fit
			best = i
	return best


# --- Rolling ---


## World position the die rests on; stays put while the die hops or is shown to the player.
func resting_place() -> Vector3:
	return get_parent_node_3d().to_global(_rest_position)


func is_rolling() -> bool:
	return _rolling


## Length in seconds of the current (or last) roll, known as soon as it starts.
func get_roll_duration() -> float:
	return maxf(0.0, (_frames.size() - 1) * SIM_STEP)


## Starts a tumble that ends exactly at `target` (world space) and emits roll_finished.
## intensity (0..1) scales spin and hop. spin_axis (world space, optional) sets the
## initial tumble direction (from the gyroscope when the phone is shaken).
func roll_to(target: Basis, intensity: float = 0.5, spin_axis: Vector3 = Vector3.ZERO) -> void:
	_settling = false
	_stop_turn()
	_roll_start_offset = position - _rest_position
	var strength := clampf(intensity, 0.0, 1.0)
	var axis := _random_tumble_axis() if spin_axis.is_zero_approx() else spin_axis.normalized()
	var natural_rest := _simulate(
		global_basis.get_rotation_quaternion(),
		axis * lerpf(min_spin_speed, max_spin_speed, strength),
		lerpf(min_hop_speed, max_hop_speed, strength)
	)
	_target = target.get_rotation_quaternion()
	_correction = _target * natural_rest.inverse()
	if _correction.w < 0.0:
		_correction = -_correction  # Same rotation, shorter way round.
	_play_time = 0.0
	_next_impact = 0
	_tumble_signaled = false
	_rolling = true
	set_process(true)


## Ends the current roll immediately on its target (Back, app paused).
func finish_roll_now() -> void:
	if _rolling:
		_land()


func is_settling() -> bool:
	return _settling


## Ends a spinning preview (spin_speed = current yaw speed in rad/s) by continuing in the
## same direction to the next angle at which the die looks lined up, then overshooting
## slightly and settling. The die stays flat.
func settle_spin(spin_speed: float) -> void:
	if _rolling or is_turning():
		return
	var direction := 1.0 if spin_speed >= 0.0 else -1.0
	var min_travel := absf(spin_speed) * 0.25  # Never stop sooner than the motion suggests.
	var travel := min_travel
	if shape.turn_symmetry > 0:
		var step := TAU / shape.turn_symmetry
		var to_square := fposmod(-_yaw_from_square() * direction, step)
		travel = to_square + step * maxi(0, ceili((min_travel - to_square) / step))
	_settle_target = direction * travel
	_settle_from = global_basis.orthonormalized()
	_settle_angle = 0.0
	_settle_velocity = spin_speed  # Start at the current speed: no visible jolt.
	_settling = true
	set_process(true)


# --- Showing a number to the player ---


## Orientation that shows `value` along view.z, upright for someone to whom view.y is up.
## A D4 has the number on three faces: the one closest to the current pose is used.
func pose_showing(value: int, view: Basis) -> Basis:
	var current := global_basis.get_rotation_quaternion()
	var best := Basis.IDENTITY
	var best_angle := INF
	for number: int in shape.views_of(value):
		var candidate := view * shape.facing(number)
		var angle := current.angle_to(candidate.get_rotation_quaternion())
		if angle < best_angle:
			best_angle = angle
			best = candidate
	return best


func is_turning() -> bool:
	return _turn_tween != null and _turn_tween.is_running()


## Turns smoothly to `target` (world space) while moving to `offset` from the resting
## place. Works from any pose, also in the middle of another turn.
func turn_to(target: Basis, offset: Vector3 = Vector3.ZERO, delay: float = 0.0) -> void:
	if _rolling:
		return
	_settling = false
	set_process(false)
	_stop_turn()
	_turn_from = global_basis.get_rotation_quaternion()
	_turn_target = target.get_rotation_quaternion()
	if _turn_from.dot(_turn_target) < 0.0:
		_turn_target = -_turn_target  # Same rotation, shorter way round.
	_turn_from_offset = position - _rest_position
	_turn_target_offset = offset
	_turn_announced = false
	_turn_tween = create_tween()
	if delay > 0.0:
		_turn_tween.tween_interval(delay)
	_turn_tween.tween_method(_set_turn, 0.0, TURN_TIME, TURN_TIME)
	_turn_tween.tween_callback(finish_turn_now)


## Lies the die flat again on its resting place, the way the last roll ended.
func return_to_rest() -> void:
	turn_to(Basis(_target))


## Ends the current turn immediately on its target (app paused).
func finish_turn_now() -> void:
	if _turn_tween == null:
		return
	_stop_turn()
	global_basis = Basis(_turn_target)
	position = _rest_position + _turn_target_offset
	_announce_turn()


func _stop_turn() -> void:
	if _turn_tween != null:
		_turn_tween.kill()
		_turn_tween = null


func _set_turn(time: float) -> void:
	var weight := _spring(time)
	global_basis = Basis(_turn_from.slerp(_turn_target, weight).normalized())
	position = _rest_position + _turn_from_offset.lerp(_turn_target_offset, weight)
	if time >= TURN_ARRIVE_TIME:
		_announce_turn()


func _announce_turn() -> void:
	if not _turn_announced:
		_turn_announced = true
		turn_arrived.emit()


## Damped spring from 0 to 1 that starts without a jolt.
static func _spring(time: float) -> float:
	var decay := TURN_DAMPING * TURN_FREQUENCY
	var swing := TURN_FREQUENCY * sqrt(1.0 - TURN_DAMPING * TURN_DAMPING)
	return 1.0 - exp(-decay * time) * (cos(swing * time) + decay / swing * sin(swing * time))


## Lets the face shine that shows `value` to a viewer (see get_value_shown_to).
func shine(value: int, view: Basis) -> void:
	model.shine(_view_of_value(value, view))


## The best result: the die jumps toward the player. Only its looks move, the die does not.
func celebrate(value: int, view: Basis, stage: Basis, vigor: float) -> void:
	model.celebrate(_view_of_value(value, view), stage, vigor)


## The worst result: it stumbles, with a vigor below 0 to the other side first.
func stumble(value: int, view: Basis, stage: Basis, vigor: float) -> void:
	model.stumble(_view_of_value(value, view), stage, vigor)


func _view_of_value(value: int, view: Basis) -> int:
	var shown := _view_shown_to(view)
	return shown if shape.view_values[shown] == value else shape.views_of(value)[0]


func _process(delta: float) -> void:
	if _settling:
		_step_settle(delta)
		return
	_play_time += delta
	while _next_impact < _impact_times.size() and _impact_times[_next_impact] <= _play_time:
		impact.emit(_impact_strengths[_next_impact])
		_next_impact += 1
	if not _tumble_signaled and _play_time >= _settle_start_time:
		_tumble_signaled = true
		tumble_finished.emit()
	var frame_position := _play_time / SIM_STEP
	var i := floori(frame_position)
	if i >= _frames.size() - 1:
		_land()
		return
	var weight := frame_position - i
	var simulated := _frames[i].slerp(_frames[i + 1], weight)
	# Steer the free simulation onto the requested pose. The correction blends in
	# while the die spins fast (where it is invisible) and is complete before it settles.
	var blend := smoothstep(0.0, maxf(_settle_start_time, SIM_STEP), _play_time)
	global_basis = Basis(Quaternion.IDENTITY.slerp(_correction, blend) * simulated)
	position = (
		_rest_position
		+ Vector3.UP * lerpf(_heights[i], _heights[i + 1], weight)
		+ _roll_start_offset * (1.0 - smoothstep(0.0, RETURN_TIME, _play_time))
	)


func _land() -> void:
	_rolling = false
	set_process(false)
	position = _rest_position
	global_basis = Basis(_target)  # Exact: removes any interpolation rounding.
	roll_finished.emit()


## Simulates a complete roll at a fixed step and records it for playback.
## Returns the flat pose the free simulation comes to rest in.
func _simulate(start: Quaternion, spin: Vector3, hop_speed: float) -> Quaternion:
	_frames.clear()
	_heights.clear()
	_impact_times.clear()
	_impact_strengths.clear()
	var orientation := start
	var angular_velocity := spin
	var height := 0.0
	var vertical_speed := hop_speed
	var settling := false
	var rest := start
	var frequency := settle_frequency * maxf(1.0, sqrt(PI / 4.0 / shape.half_gap()))
	var stiffness := frequency * frequency
	var damping := 2.0 * settle_damping_ratio * frequency
	var time := 0.0
	_settle_start_time = max_roll_time
	_frames.append(orientation)
	_heights.append(height)

	while time < max_roll_time:
		time += SIM_STEP

		# Hop: gravity with damped bounces. While tumbling, each bounce kicks the spin.
		if height > 0.0 or vertical_speed > 0.0:
			vertical_speed -= gravity * SIM_STEP
			height += vertical_speed * SIM_STEP
			if height <= 0.0:
				var impact_speed := -vertical_speed
				height = 0.0
				_impact_times.append(time)
				_impact_strengths.append(clampf(impact_speed / max_hop_speed, 0.0, 1.0))
				if not settling:
					angular_velocity += _random_tumble_axis() * impact_speed * impact_spin_kick
				vertical_speed = impact_speed * bounce_restitution
				if vertical_speed < MIN_BOUNCE_SPEED:
					vertical_speed = 0.0
		var grounded := height <= 0.0 and vertical_speed <= 0.0

		# Spin: free tumble with drag, then a spring tips the die onto its nearest face.
		if not settling:
			angular_velocity *= exp(-spin_drag * SIM_STEP)
			if grounded and angular_velocity.length() < settle_start_speed:
				settling = true
				_settle_start_time = time
				rest = _nearest_rest(orientation)
		else:
			var error := _rotation_between(orientation, rest)
			angular_velocity += (error * stiffness - angular_velocity * damping) * SIM_STEP
		orientation = _rotated(orientation, angular_velocity, SIM_STEP)

		_frames.append(orientation)
		_heights.append(height)
		if (
			settling
			and grounded
			and angular_velocity.length() < REST_SPIN
			and _rotation_between(orientation, rest).length() < REST_ANGLE
		):
			break

	if not settling:  # Safety net: time ran out before the die slowed down.
		rest = _nearest_rest(orientation)
		_settle_start_time = time
	for step in range(1, REST_EASE_STEPS + 1):
		_frames.append(orientation.slerp(rest, smoothstep(0.0, REST_EASE_STEPS, step)))
		_heights.append(0.0)
	_frames[-1] = rest  # The recording ends exactly at rest.
	return rest


## The flat pose closest to `orientation`: tip the most upward number straight up, keep the yaw.
func _nearest_rest(orientation: Quaternion) -> Quaternion:
	var up := (
		Basis(orientation)
		* shape.read_direction(shape.value_toward(orientation.inverse() * Vector3.UP))
	)
	var axis := up.cross(Vector3.UP)
	if axis.is_zero_approx():
		return orientation
	return Quaternion(axis.normalized(), up.angle_to(Vector3.UP)) * orientation


## Yaw around world up that the lying die is away from its lined-up pose, in which the number
## on top is upright for someone who looks along the world's -z.
func _yaw_from_square() -> float:
	var straight := shape.resting(get_value_toward(Vector3.UP), Vector3.FORWARD)
	var ahead := global_basis.orthonormalized() * straight.inverse() * Vector3.BACK
	return atan2(ahead.x, ahead.z)


func _step_settle(delta: float) -> void:
	var stiffness := preview_settle_frequency * preview_settle_frequency
	var damping := 2.0 * preview_settle_damping * preview_settle_frequency
	var steps := maxi(1, ceili(delta / SIM_STEP))  # Fixed sub-steps: stable at any frame rate.
	var dt := delta / steps
	for _i in steps:
		_settle_velocity += (
			((_settle_target - _settle_angle) * stiffness - _settle_velocity * damping) * dt
		)
		_settle_angle += _settle_velocity * dt
	if absf(_settle_target - _settle_angle) < 0.001 and absf(_settle_velocity) < 0.01:
		_settle_angle = _settle_target  # Land exactly square-on.
		_settling = false
		set_process(false)
	global_basis = Basis(Vector3.UP, _settle_angle) * _settle_from


## Mostly horizontal axis, so the die tumbles end over end rather than spinning like a top.
func _random_tumble_axis() -> Vector3:
	var angle := _rng.randf() * TAU
	return Vector3(cos(angle), _rng.randf_range(-0.5, 0.5), sin(angle)).normalized()


## World-space rotation (axis * angle) that turns `from` into `to` the short way.
static func _rotation_between(from: Quaternion, to: Quaternion) -> Vector3:
	var delta := to * from.inverse()
	if delta.w < 0.0:
		delta = -delta
	var angle := delta.get_angle()
	return Vector3.ZERO if angle < 0.0001 else delta.get_axis() * angle


static func _rotated(orientation: Quaternion, angular_velocity: Vector3, dt: float) -> Quaternion:
	var speed := angular_velocity.length()
	if speed < 0.000001:
		return orientation
	return (Quaternion(angular_velocity / speed, speed * dt) * orientation).normalized()
