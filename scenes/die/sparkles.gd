class_name Sparkles
extends MultiMeshInstance3D
## A burst of sparkles behind the dice, for a best result. Each time they form one of three
## patterns, with its own number of arms, turned at random. The whole burst is one draw call:
## the paths are computed in the shader.

enum Pattern { GALAXY, STAR, FLOWER }

const SHADER := preload("res://scenes/die/sparkles.gdshader")
const TAIL := 10  # Points of light per sparkle: itself and nine behind it.
const TAIL_DELAY := 0.011  # Seconds from one to the next.
const DUST := 44  # Small sparkles without a pattern, for depth.
const DURATION := 2.0
const FADE_TIME := 0.18
## The pattern leaves its place behind the dice when they are halfway toward the player.
const START_DELAY := 0.10
const FLASH := 90.0  # See the shader.

## Set by tests and films; a negative number means random.
var next_pattern := -1

var _rng := RandomNumberGenerator.new()  # Looks only; results come from RollResolver.
var _material := ShaderMaterial.new()
var _tween: Tween
var _data: Array[Color] = []
var _colors: Array[Color] = []


func _init() -> void:
	name = "Sparkles"
	_rng.randomize()
	_material.shader = SHADER
	var card := QuadMesh.new()
	card.size = Vector2.ONE
	card.material = _material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = card
	custom_aabb = AABB(Vector3(-4.0, -4.0, -0.5), Vector3(8.0, 8.0, 1.0))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Phones translate a shader when it is first drawn, which takes a moment. That moment is
## now, with a burst that cannot be seen, and not in the middle of the first real one.
func _ready() -> void:
	_add(Vector2.ZERO, 0.0, Color.WHITE, 0.0)
	_fill()
	_set_age(0.0)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if _tween == null:
		visible = false


## place: where the middle is; its z axis points at the player.
func burst(place: Transform3D) -> void:
	global_transform = place
	_data.clear()
	_colors.clear()
	var pattern := next_pattern if next_pattern >= 0 else _rng.randi_range(0, Pattern.size() - 1)
	match pattern:
		Pattern.GALAXY:
			_add_galaxy()
		Pattern.STAR:
			_add_star()
		Pattern.FLOWER:
			_add_flower()
	_add_dust()
	_data.append(Color(0.0, 0.0, START_DELAY, FLASH))
	_colors.append(Color(1.0, 1.0, 1.0, 3.3))
	_fill()
	_material.set_shader_parameter("fading", 1.0)
	_set_age(0.0)
	visible = true
	_restart()
	_tween.tween_method(_set_age, 0.0, DURATION, DURATION)
	_tween.tween_callback(hide)


## Ends a burst early (the player rolls again).
func fade() -> void:
	if not is_bursting():
		return
	_restart()
	_tween.tween_method(_set_fading, 1.0, 0.0, FADE_TIME)
	_tween.tween_callback(hide)


func is_bursting() -> bool:
	return _tween != null and _tween.is_running()


# --- Patterns: where every sparkle flies to, and when ---


## Arms that wind around the middle, one sparkle after the other.
func _add_galaxy() -> void:
	var arms := _rng.randi_range(3, 5)
	var hand := 1.0 if _rng.randi_range(0, 1) == 0 else -1.0
	var turn := _rng.randf() * TAU
	var per_arm := 80 / arms
	for arm: int in arms:
		for i: int in per_arm:
			var along := float(i) / (per_arm - 1)
			var angle := turn + TAU * arm / arms + hand * along * 2.1
			var target := Vector2.from_angle(angle) * lerpf(2.25, 0.85, along)
			var hue := float(arm) / arms + along * 0.3
			_add(_shaken(target, 0.05), along * 0.30, _rainbow(hue), lerpf(0.29, 0.16, along))
	_material.set_shader_parameter("swirl", hand * 1.25)


## The outline of a star that grows out of the middle, a beam running out to every point.
func _add_star() -> void:
	var points := _rng.randi_range(5, 7)
	var turn := PI / 2.0 + _rng.randf_range(-0.2, 0.2)
	var step := PI / points
	for edge: int in points * 2:
		var first := turn + step * edge
		var from := Vector2.from_angle(first) * (2.25 if edge % 2 == 0 else 1.12)
		var to := Vector2.from_angle(first + step) * (1.12 if edge % 2 == 0 else 2.25)
		for i: int in 6:
			var target := from.lerp(to, i / 6.0)
			var extent := 0.38 if i == 0 and edge % 2 == 0 else 0.18
			_add(_shaken(target, 0.015), 0.0, _rainbow(target.angle() / TAU), extent)
		if edge % 2 == 0:
			for i: int in 3:
				var color := _rainbow(first / TAU).lerp(Color.WHITE, 0.3)
				_add(from * (0.5 + 0.14 * i), 0.10 + 0.05 * i, color, 0.12)
	_material.set_shader_parameter("swirl", 0.3 * [-1.0, 1.0].pick_random())


## Petals around the middle that open one after the other.
func _add_flower() -> void:
	var petals := _rng.randi_range(5, 8)
	var turn := _rng.randf() * TAU
	var per_petal := 96 / petals
	for petal: int in petals:
		var middle := turn + TAU * petal / petals
		for i: int in per_petal:
			var around := TAU * i / per_petal
			var shape := Vector2(1.45 + 0.78 * cos(around), 0.62 * sin(around) * 5.0 / petals)
			var color := _rainbow(float(petal) / petals + 0.06 * sin(around))
			var extent := 0.28 if i == 0 else 0.18
			_add(_shaken(shape.rotated(middle), 0.025), 0.035 * petal, color, extent)
	_material.set_shader_parameter("swirl", 0.35 * [-1.0, 1.0].pick_random())


func _add_dust() -> void:
	for i: int in DUST:
		var target := Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.9, 2.9)
		_data.append(
			Color(target.x, target.y, START_DELAY + _rng.randf() * 0.35, _rng.randf() * 0.99)
		)
		var color := _rainbow(_rng.randf()).lerp(Color.WHITE, 0.4)
		_colors.append(Color(color, _rng.randf_range(0.05, 0.13)))


## One sparkle with its tail.
func _add(target: Vector2, delay: float, color: Color, extent: float) -> void:
	var chance := _rng.randf() * 0.99
	for i: int in TAIL:
		_data.append(Color(target.x, target.y, START_DELAY + delay + i * TAIL_DELAY, i + chance))
		_colors.append(Color(color, extent * (1.0 - 0.07 * i)))


func _shaken(target: Vector2, amount: float) -> Vector2:
	return target + Vector2(_rng.randfn(0.0, amount), _rng.randfn(0.0, amount))


static func _rainbow(turn: float) -> Color:
	return Color.from_hsv(fposmod(turn, 1.0), 0.78, 1.0)


# --- Drawing ---


func _fill() -> void:
	multimesh.instance_count = _data.size()
	for i: int in _data.size():
		multimesh.set_instance_transform(i, Transform3D.IDENTITY)
		multimesh.set_instance_custom_data(i, _data[i])
		multimesh.set_instance_color(i, _colors[i])


func _restart() -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween()


func _set_age(age: float) -> void:
	_material.set_shader_parameter("age", age)


func _set_fading(amount: float) -> void:
	_material.set_shader_parameter("fading", amount)
