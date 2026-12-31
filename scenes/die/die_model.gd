class_name DieModel
extends Node3D
## What a die looks like: its model with its own materials, its size, a short pop, the shine
## of the result face, and how it takes the best and the worst result. The Die above it only
## moves and turns. All of this is looks: the Die alone decides which number is read.

## The falling die of a worst result hits the ground.
signal thudded

const STONE_SHADER := preload("res://scenes/die/dice_stone.gdshader")
const CORE_SHADER := preload("res://scenes/die/dice_core.gdshader")
## The shine: a band of light crosses the result face, then its runes stay lit.
const SHINE_TIME := 0.85
const SHINE_FADE_TIME := 0.35

## The best result: the die jumps at the player and back, while a rainbow crosses it twice.
## Right, up and toward the player. A little up, so that the number below stays free.
const JUMP := Vector3(0.0, 0.20, 1.45)
const JUMP_OUT_TIME := 0.24
const JUMP_HOLD_TIME := 0.1
const JUMP_BACK_TIME := 0.42
const RAINBOW_SHINE_TIME := 0.36
const RAINBOW_PAUSE := 0.05
## How colorful the runes stay after it.
const RAINBOW_REST := 0.55

## The worst result: the die hops, drops with a thud, stumbles from side to side, hangs its
## head, shakes it slowly and pulls itself together. Seconds from the start.
const DROP_TIME := 0.24
const HANG_TIME := 0.98
const RECOVER_TIME := 1.85
const STUMBLE_TIME := 2.35
const HOP_HEIGHT := 0.20
const DROP_DEPTH := 0.10
const STUMBLE_TILT := 0.62  # rad
const HANG_PITCH := 0.30  # rad
const SHAKE_YAW := 0.20  # rad
const CALM_TIME := 0.18

var size := 1.0:
	set(value):
		size = value
		_place()

var _shape: DieShape
var _materials: Array[ShaderMaterial] = []  # Stone, walls of the cuts, core.
var _pulse_tween: Tween
var _shine_tween: Tween
var _lit := 0.0
var _pop := 1.0
var _act_tween: Tween
## Where the acting die is, seen by the player: x is right, y is up, z is toward them.
var _act := Transform3D.IDENTITY
var _stage := Basis.IDENTITY  # Those three directions in the world.


## Puts the model of `shape` in place, with materials of its own: two dice of the same kind
## can then shine independently.
func build(shape: DieShape) -> void:
	for child: Node in get_children():
		child.free()
	_shape = shape
	var body := shape.model.instantiate() as Node3D
	add_child(body)
	var stone := ShaderMaterial.new()
	stone.shader = STONE_SHADER
	stone.set_shader_parameter("color_map", shape.color_map)
	stone.set_shader_parameter("normal_map", shape.normal_map)
	stone.set_shader_parameter("mask_map", shape.mask_map)
	var walls := ShaderMaterial.new()
	walls.shader = CORE_SHADER
	walls.set_shader_parameter("is_wall", true)
	var core := ShaderMaterial.new()
	core.shader = CORE_SHADER
	_materials = [stone, walls, core]
	var instance := get_mesh_instance()
	for i: int in _materials.size():
		instance.set_surface_override_material(i, _materials[i])
	_set_lit(0.0)


func get_mesh_instance() -> MeshInstance3D:
	return find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D


## Brief pop for feedback (unlock, result).
func pulse(amount: float = 0.12) -> void:
	if _pulse_tween != null:
		_pulse_tween.kill()
	_set_pop(1.0)
	_pulse_tween = create_tween()
	(
		_pulse_tween
		. tween_method(_set_pop, 1.0, 1.0 + amount, 0.08)
		. set_trans(Tween.TRANS_SINE)
		. set_ease(Tween.EASE_OUT)
	)
	(
		_pulse_tween
		. tween_method(_set_pop, 1.0 + amount, 1.0, 0.4)
		. set_trans(Tween.TRANS_BACK)
		. set_ease(Tween.EASE_OUT)
	)


## Lets the face with the engraved number `view` (see DieShape) shine: a band of light runs
## over it, its runes light up, the number gets brighter and all other numbers cool down.
func shine(view: int) -> void:
	var reach := _choose(view)
	_shine_tween = create_tween().set_parallel()
	_sweep_across(_shine_tween, reach, SHINE_TIME)
	_shine_tween.tween_method(_set_lit, _lit, 1.0, SHINE_TIME * 0.6)


## The best result: a jump toward the player with a quick double shine in all colors.
## stage: the player's right, up, and the direction toward them. vigor: 1 = the whole way.
func celebrate(view: int, stage: Basis, vigor: float) -> void:
	var reach := _choose(view)
	_set_all("rainbow", 1.0)
	_shine_tween = create_tween()
	_sweep_across(_shine_tween, reach, RAINBOW_SHINE_TIME)
	_shine_tween.parallel().tween_method(_set_lit, _lit, 1.0, RAINBOW_SHINE_TIME * 0.6)
	_shine_tween.tween_interval(RAINBOW_PAUSE)
	# The runes that the first band has lit stay lit while the second one passes.
	_shine_tween.tween_callback(_set_all.bind("all_runes", true))
	_sweep_across(_shine_tween, reach, RAINBOW_SHINE_TIME)
	_shine_tween.tween_method(_set_rainbow, 1.0, RAINBOW_REST, 0.9)

	_start_acting(stage)
	_act_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_act_tween.tween_method(_set_jump, 0.0, vigor, JUMP_OUT_TIME)
	_act_tween.tween_interval(JUMP_HOLD_TIME)
	_act_tween.tween_method(_set_jump, vigor, 0.0, JUMP_BACK_TIME)


## The worst result: no shine, the light flickers and the die stumbles.
## vigor: how far it sways, 1 = the whole way; below 0 it trips to the other side first.
func stumble(view: int, stage: Basis, vigor: float) -> void:
	var reach := _choose(view)
	_set_sweep(reach)
	_shine_tween = create_tween()
	_shine_tween.tween_interval(DROP_TIME)
	var from := 0.0
	for step: Vector2 in [
		Vector2(0.75, 0.05),
		Vector2(0.1, 0.09),
		Vector2(0.6, 0.06),
		Vector2(0.2, 0.16),
		Vector2(0.8, 0.07),
		Vector2(0.45, 0.2),
		Vector2(1.0, 0.7)
	]:
		_shine_tween.tween_method(_set_lit, from, step.x, step.y)
		from = step.x

	_start_acting(stage)
	_act_tween.tween_method(_set_stumble.bind(vigor), 0.0, DROP_TIME, DROP_TIME)
	_act_tween.tween_callback(thudded.emit)
	_act_tween.tween_method(
		_set_stumble.bind(vigor), DROP_TIME, STUMBLE_TIME, STUMBLE_TIME - DROP_TIME
	)


## Ends whatever the die is doing: it goes back to its place, all numbers glow alike again.
func calm() -> void:
	stop_shining()
	if _act_tween != null:
		_act_tween.kill()
		_act_tween = null
	if _act.is_equal_approx(Transform3D.IDENTITY):
		_set_act(Transform3D.IDENTITY)
		return
	_act_tween = create_tween()
	(
		_act_tween
		. tween_method(_set_act, _act, Transform3D.IDENTITY, CALM_TIME)
		. set_trans(Tween.TRANS_SINE)
		. set_ease(Tween.EASE_OUT)
	)


func is_acting() -> bool:
	return _act_tween != null and _act_tween.is_running()


## Tells the materials which number counts. Returns how far from the middle of its face a
## band of light starts and ends.
func _choose(view: int) -> float:
	var value := _shape.view_values[view]
	var normal := _shape.view_normals[view]
	var up := _shape.view_ups[view]
	var stone := _materials[0]
	stone.set_shader_parameter("face_direction", normal)
	stone.set_shader_parameter("shown_face", float(_shape.face_of(view)))
	stone.set_shader_parameter("reads_corner", _shape.reads_corner())
	stone.set_shader_parameter("corner_direction", _shape.read_direction(value))
	stone.set_shader_parameter("corner_range", Vector2(0.10, 0.22) * _shape.radius)
	# From the lower left to the upper right, starting and ending just outside the face.
	_set_all("sweep_axis", (up.cross(normal) + up).normalized())
	var reach := sqrt(pow(_shape.radius, 2.0) - pow(_shape.face_distance, 2.0)) + 0.16
	_set_all("result_index", _shape.values.find(value))
	_stop_tween()
	_set_all("rainbow", 0.0)
	_set_all("all_runes", false)
	return reach


func _sweep_across(tween: Tween, reach: float, time: float) -> void:
	tween.tween_method(_set_sweep, -reach, reach, time).set_trans(Tween.TRANS_SINE).set_ease(
		Tween.EASE_IN_OUT
	)


## All numbers glow alike again (a new roll starts).
func stop_shining() -> void:
	if not is_shining() and _shine_tween == null:
		return
	_stop_tween()
	_shine_tween = create_tween()
	_shine_tween.tween_method(_set_lit, _lit, 0.0, SHINE_FADE_TIME)
	_shine_tween.tween_callback(_set_sweep.bind(-9.0))


func is_shining() -> bool:
	return _lit > 0.0


func _stop_tween() -> void:
	if _shine_tween != null:
		_shine_tween.kill()
		_shine_tween = null


func _set_sweep(along: float) -> void:
	_set_all("sweep", along)


func _set_lit(amount: float) -> void:
	_lit = amount
	_set_all("lit", amount)


func _set_rainbow(amount: float) -> void:
	_set_all("rainbow", amount)


func _set_all(parameter: String, value: Variant) -> void:
	for material: ShaderMaterial in _materials:
		material.set_shader_parameter(parameter, value)


# --- Acting: where the visible die is, while the Die itself stands still ---


func _start_acting(stage: Basis) -> void:
	if _act_tween != null:
		_act_tween.kill()
	_stage = stage.orthonormalized()
	_act_tween = create_tween()


func _set_act(place: Transform3D) -> void:
	_act = place
	_place()


## 0 = in its place, 1 = closest to the player. It leans back a little as it comes.
func _set_jump(amount: float) -> void:
	_set_act(Transform3D(Basis(Vector3.RIGHT, -0.10 * sin(amount * PI)), JUMP * amount))


func _set_stumble(time: float, vigor: float) -> void:
	var fallen := time - DROP_TIME
	var recovered := smoothstep(RECOVER_TIME, STUMBLE_TIME, time)
	var falling := minf(time / DROP_TIME, 1.0)
	# Up slowly, down fast: highest at 0.55 of the time.
	var height := HOP_HEIGHT * sin(PI * pow(falling, 1.16)) - DROP_DEPTH * pow(falling, 4.0)
	var tilt := 0.0
	var pitch := 0.0
	var yaw := 0.0
	if fallen > 0.0:
		# One short hop, then it trips from side to side, less each time.
		height += 0.06 * maxf(0.0, sin(PI * minf(fallen / 0.15, 1.0)))
		tilt = vigor * STUMBLE_TILT * exp(-2.7 * fallen) * sin(TAU * 2.2 * fallen)
		var hanging := smoothstep(HANG_TIME, HANG_TIME + 0.28, time)
		pitch = HANG_PITCH * hanging
		var shaking := hanging * (1.0 - smoothstep(RECOVER_TIME - 0.2, RECOVER_TIME + 0.15, time))
		yaw = signf(vigor) * SHAKE_YAW * shaking * sin(TAU * 1.9 * (time - HANG_TIME))
	var turn := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, tilt)
	# A tilting die rolls over its edge: it moves to the side to which it leans.
	var place := Vector3(-tilt * 0.75, height, 0.0)
	_set_act(Transform3D(Basis.IDENTITY.slerp(turn, 1.0 - recovered), place * (1.0 - recovered)))


func _set_pop(amount: float) -> void:
	_pop = amount
	_place()


## The act is thought from the player's side, this node hangs on a die that lies any way.
func _place() -> void:
	var extent := Vector3.ONE * size * _pop
	if _act == Transform3D.IDENTITY:
		transform = Transform3D(Basis.from_scale(extent), Vector3.ZERO)
		return
	var own := get_parent_node_3d().global_basis.orthonormalized()
	var seen := own.inverse() * _stage
	transform = Transform3D(
		seen * _act.basis * seen.inverse() * Basis.from_scale(extent), seen * _act.origin
	)
