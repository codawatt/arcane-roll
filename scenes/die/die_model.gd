class_name DieModel
extends Node3D
## What a die looks like: its model with its own materials, its size, a short pop, and the
## shine of the result face. The Die above it only moves and turns.

const STONE_SHADER := preload("res://scenes/die/dice_stone.gdshader")
const CORE_SHADER := preload("res://scenes/die/dice_core.gdshader")
## The shine: a band of light crosses the result face, then its runes stay lit.
const SHINE_TIME := 0.85
const SHINE_FADE_TIME := 0.35

var size := 1.0:
	set(value):
		size = value
		scale = Vector3.ONE * size

var _shape: DieShape
var _materials: Array[ShaderMaterial] = []  # Stone, walls of the cuts, core.
var _pulse_tween: Tween
var _shine_tween: Tween
var _lit := 0.0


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
	scale = Vector3.ONE * size
	_pulse_tween = create_tween()
	(
		_pulse_tween
		. tween_property(self, "scale", Vector3.ONE * size * (1.0 + amount), 0.08)
		. set_trans(Tween.TRANS_SINE)
		. set_ease(Tween.EASE_OUT)
	)
	(
		_pulse_tween
		. tween_property(self, "scale", Vector3.ONE * size, 0.4)
		. set_trans(Tween.TRANS_BACK)
		. set_ease(Tween.EASE_OUT)
	)


## Lets the face with the engraved number `view` (see DieShape) shine: a band of light runs
## over it, its runes light up, the number gets brighter and all other numbers cool down.
func shine(view: int) -> void:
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
	stone.set_shader_parameter("sweep_axis", (up.cross(normal) + up).normalized())
	var reach := sqrt(pow(_shape.radius, 2.0) - pow(_shape.face_distance, 2.0)) + 0.16
	for material: ShaderMaterial in _materials:
		material.set_shader_parameter("result_index", _shape.values.find(value))
	_stop_tween()
	_shine_tween = create_tween().set_parallel()
	(
		_shine_tween
		. tween_method(_set_sweep, -reach, reach, SHINE_TIME)
		. set_trans(Tween.TRANS_SINE)
		. set_ease(Tween.EASE_IN_OUT)
	)
	_shine_tween.tween_method(_set_lit, _lit, 1.0, SHINE_TIME * 0.6)


## All numbers glow alike again (a new roll starts).
func stop_shining() -> void:
	if not is_shining():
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
	_materials[0].set_shader_parameter("sweep", along)


func _set_lit(amount: float) -> void:
	_lit = amount
	for material: ShaderMaterial in _materials:
		material.set_shader_parameter("lit", amount)
