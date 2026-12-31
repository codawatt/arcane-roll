class_name DiceTray
extends Node3D
## The dice in play: one, or two side by side for a D100. Passes orders on to every die and
## reports once, when the last one is done.

signal roll_finished
## Emitted at every bounce of any die; strength is 0..1.
signal impact(strength: float)
signal tumble_finished
signal turn_arrived
signal kind_changed
## The dice of a worst result hit the ground.
signal thudded

const DIE_SCENE := preload("res://scenes/die/die.tscn")
## Two dice are smaller and stand this far apart (center to center, along the camera's right).
const PAIR_SCALE := 0.84
const PAIR_DISTANCE := 1.36
## They come less far toward the player with their result: they already fill the width.
const PAIR_SHOW_MOVE := 0.3
const PAIR_VIGOR := 0.42
## Closest a jumping die comes to the camera, per unit of its radius: it then fills nine
## tenths of the width of a phone.
const CLOSEST := 4.15
const SWAP_TIME := 0.16
## The sparkles of a best result start this far behind the dice.
const SPARKLES_BEHIND := 0.95

## The camera that looks at the dice. Decides what "side by side" and "upright" mean.
@export var camera: Camera3D

var kind := ""
var dice: Array[Die] = []

var _finished_rolls := 0
var _finished_tumbles := 0
var _arrived_turns := 0
var _wanted_kind := ""
var _swap_tween: Tween
var _sparkles := Sparkles.new()


func _process(_delta: float) -> void:
	# Loading the next kind of dice in the background keeps the menu smooth.
	for path: String in DiceKind.shape_paths(_wanted_kind):
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return
	set_process(false)
	_swap()


func _ready() -> void:
	set_process(false)
	add_child(_sparkles)


## Puts the dice of `new_kind` on the tray at once.
func set_kind(new_kind: String) -> void:
	_wanted_kind = new_kind
	set_process(false)
	if new_kind == kind:
		return
	kind = new_kind
	for die: Die in dice:
		die.free()
	dice.clear()
	var shapes := DiceKind.load_shapes(kind)
	for i: int in shapes.size():
		var die := DIE_SCENE.instantiate() as Die
		die.name = "Die%d" % (i + 1)
		die.shape = shapes[i]
		if shapes.size() > 1:
			die.position = _right() * PAIR_DISTANCE * (i - 0.5)
		die.roll_finished.connect(_on_die_roll_finished)
		die.impact.connect(impact.emit)
		die.tumble_finished.connect(_on_die_tumble_finished)
		die.turn_arrived.connect(_on_die_turn_arrived)
		add_child(die)
		if i == 0:
			die.model.thudded.connect(thudded.emit)  # Two dice fall together: one sound.
		die.global_basis = shapes[i].resting(highest(shapes[i]), away(), deg_to_rad(-32.0))
		dice.append(die)
	_set_size(1.0)
	kind_changed.emit()


## The same, for the menu: loads in the background, then the dice change with a small pop.
func change_kind(new_kind: String) -> void:
	if new_kind == _wanted_kind:
		return
	_wanted_kind = new_kind
	for path: String in DiceKind.shape_paths(new_kind):
		ResourceLoader.load_threaded_request(path)
	set_process(true)


## Finishes a change that is still loading (the player already pressed Start).
func finish_change() -> void:
	if _wanted_kind != kind:
		set_kind(_wanted_kind)
	if _swap_tween != null:
		_swap_tween.kill()
	_set_size(1.0)


func _swap() -> void:
	if _swap_tween != null:
		_swap_tween.kill()
	_swap_tween = create_tween()
	_swap_tween.tween_method(_set_size, 1.0, 0.0, SWAP_TIME).set_ease(Tween.EASE_IN)
	_swap_tween.tween_callback(_swap_now)


func _swap_now() -> void:
	set_kind(_wanted_kind)
	_set_size(0.0)
	_swap_tween = create_tween()
	(
		_swap_tween
		. tween_method(_set_size, 0.0, 1.0, SWAP_TIME * 2.2)
		. set_trans(Tween.TRANS_BACK)
		. set_ease(Tween.EASE_OUT)
	)


func _set_size(amount: float) -> void:
	var full := PAIR_SCALE if dice.size() > 1 else 1.0
	for die: Die in dice:
		die.model.size = maxf(amount, 0.01) * full


static func highest(shape: DieShape) -> int:
	return shape.values[-1]


## Horizontal direction in which the player looks: the top of a lying number points there.
func away() -> Vector3:
	var ahead := -camera.global_basis.z
	return Vector3(ahead.x, 0.0, ahead.z).normalized()


func _right() -> Vector3:
	return camera.global_basis.x.normalized()


# --- Orders to every die ---


## targets: one resting pose per die. Each die tumbles its own way.
func roll_to(targets: Array[Basis], intensity: float, spin_axis: Vector3 = Vector3.ZERO) -> void:
	_finished_rolls = 0
	_finished_tumbles = 0
	for i: int in dice.size():
		dice[i].model.calm()
		dice[i].roll_to(targets[i], intensity, spin_axis)


func finish_roll_now() -> void:
	for die: Die in dice:
		die.finish_roll_now()


## What the dice show to someone who reads them from above.
func values_on_top() -> PackedInt32Array:
	var values := PackedInt32Array()
	for die: Die in dice:
		values.append(die.get_value_toward(Vector3.UP))
	return values


## Turns every die until its number faces the player.
func reveal(values: PackedInt32Array, delay: float) -> void:
	_arrived_turns = 0
	for i: int in dice.size():
		dice[i].turn_to(dice[i].pose_showing(values[i], view_of(i)), _show_offset(i), delay)


## How the face with the result of die `i` stands in the world: z is where it points, y is
## its upper edge. It points at the camera itself, not only against its view direction:
## the two dice of a D100 lie beside the middle and turn a little toward each other.
func view_of(i: int) -> Basis:
	var place := dice[i].resting_place() + _show_offset(i)
	var turn := dice[i].shape.show_turn
	return (
		_stage_at(place)
		* Basis(Vector3.UP, deg_to_rad(turn.y))
		* Basis(Vector3.RIGHT, deg_to_rad(turn.x))
	)


func _show_offset(i: int) -> Vector3:
	var amount := PAIR_SHOW_MOVE if dice.size() > 1 else 1.0
	return camera.global_basis.orthonormalized() * dice[i].shape.show_move * amount


func finish_turn_now() -> void:
	for die: Die in dice:
		die.finish_turn_now()


func return_to_rest() -> void:
	_sparkles.fade()
	for die: Die in dice:
		die.model.calm()
		die.return_to_rest()


func shine(values: PackedInt32Array) -> void:
	for i: int in dice.size():
		dice[i].shine(values[i], view_of(i))


## The best result: every die jumps at the player, sparkles fly out from behind them.
func celebrate(values: PackedInt32Array) -> void:
	var middle := Vector3.ZERO
	for i: int in dice.size():
		middle += (dice[i].resting_place() + _show_offset(i)) / dice.size()
	var stage := _stage_at(middle)
	var room := camera.global_position.distance_to(middle) - CLOSEST * dice[0].shape.radius
	var vigor := minf(_vigor(), room / DieModel.JUMP.z)
	for i: int in dice.size():
		dice[i].celebrate(values[i], view_of(i), stage, vigor)
	_sparkles.burst(Transform3D(stage, middle - stage.z * SPARKLES_BEHIND))


## The worst result: every die falls and stumbles.
func stumble(values: PackedInt32Array) -> void:
	var side := 1.0 if randi() % 2 == 0 else -1.0
	for i: int in dice.size():
		dice[i].stumble(values[i], view_of(i), _stage_at(global_position), _vigor() * side)


## Two dice stand close together. They move side by side, in the same direction and less far,
## so that they neither touch nor leave the screen.
func _vigor() -> float:
	return PAIR_VIGOR if dice.size() > 1 else 1.0


## The player's right, their up, and the way from `place` to their eye.
func _stage_at(place: Vector3) -> Basis:
	var toward := (camera.global_position - place).normalized()
	var right := camera.global_basis.y.cross(toward).normalized()
	return Basis(right, toward.cross(right), toward)


func pulse(amount: float = 0.12) -> void:
	for die: Die in dice:
		die.model.pulse(amount)


func settle_spin(spin_speed: float) -> void:
	for die: Die in dice:
		die.settle_spin(spin_speed)


## Turns the lying dice on the spot (menu preview).
func spin(angle: float) -> void:
	for die: Die in dice:
		die.global_basis = (Basis(Vector3.UP, angle) * die.global_basis).orthonormalized()


func is_busy() -> bool:
	return dice.any(
		func(die: Die) -> bool: return die.is_rolling() or die.is_settling() or die.is_turning()
	)


# --- Reports ---


func _on_die_roll_finished() -> void:
	_finished_rolls += 1
	if _finished_rolls == dice.size():
		roll_finished.emit()


func _on_die_tumble_finished() -> void:
	_finished_tumbles += 1
	if _finished_tumbles == dice.size():
		tumble_finished.emit()


func _on_die_turn_arrived() -> void:
	_arrived_turns += 1
	if _arrived_turns == dice.size():
		turn_arrived.emit()
