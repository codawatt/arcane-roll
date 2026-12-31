class_name PhoneGesture
extends Control
## Animated phone that shows a gesture: TWIST turns it like a key around its long axis,
## SHAKE swings it back and forth. Drawn as a small 3D model in real perspective, so it
## stays sharp at any size. Each cycle is one short, clear gesture followed by a rest.

enum Gesture { TWIST, SHAKE }

const LINE_COLOR := Color(0.95, 0.93, 1.0)
const SCREEN_COLOR := Color(0.11, 0.095, 0.17)
const EDGE_SHADE := 0.55  # Brightness of the phone's side compared to its front.

## The model, in units of the phone's height.
const HALF_WIDTH := 0.27
const HALF_HEIGHT := 0.5
const HALF_DEPTH := 0.04
const CORNER := 0.095
const BEZEL := 0.045
const EYE_DISTANCE := 2.6  # Smaller = stronger perspective.

const TWIST_PERIOD := 2.6
const TWIST_ANGLE := 1.05  # rad; about 60 degrees.
const TWIST_ORBIT := 0.44  # Radius of the arrow around the long axis.
const TWIST_ORBIT_Y := 0.58  # The arrow runs just below the phone.
const TWIST_LIFT := Vector3(0.0, 0.09, 0.0)  # Makes room for the arrow.
const ORBIT_PITCH := 0.3  # rad
const ARROW_START := -0.95  # rad, measured from the front.
const ARROW_END := 0.95
const ARROW_HEAD := 0.36

const SHAKE_PERIOD := 2.4
const SHAKE_TIME := 1.0  # Seconds of movement per cycle.
const SHAKE_SWINGS := 3.0
const SHAKE_REACH := 0.13
const SHAKE_LEAN := 0.16  # rad

@export var gesture := Gesture.TWIST:
	set(value):
		gesture = value
		_time = 0.0
		queue_redraw()

## Color of the die on the phone's screen and of the movement marks.
var accent := Color(0.75, 0.66, 1.0):
	set(value):
		accent = value
		queue_redraw()

var _time := 0.0
var _unit := 1.0  # Pixels per phone height.
var _pose := Transform3D.IDENTITY


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visibility_changed.connect(_on_visibility_changed)
	_on_visibility_changed()


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


## Starts the gesture from its first moment again, so it is never joined halfway.
func restart() -> void:
	_time = 0.0
	queue_redraw()


func _on_visibility_changed() -> void:
	set_process(is_visible_in_tree())


func _draw() -> void:
	_unit = minf(size.y / 1.45, size.x / 1.4)
	if gesture == Gesture.TWIST:
		_draw_twist(fmod(_time, TWIST_PERIOD))
	else:
		_draw_shake(fmod(_time, SHAKE_PERIOD))


## Quick turn, short hold, calm return, rest. The arrow runs ahead with the turn and is
## then drawn in from its tail. Nothing fades: marks grow and shrink, so they stay crisp.
func _draw_twist(time: float) -> void:
	var turn := smoothstep(0.35, 0.75, time) - smoothstep(1.35, 1.95, time)
	_pose = Transform3D(Basis(Vector3.UP, turn * TWIST_ANGLE), TWIST_LIFT)
	_draw_phone()
	_draw_orbit_arrow(smoothstep(1.2, 1.6, time), smoothstep(0.25, 0.72, time))


## Three quick swings that swell and fade, with marks on both sides that are strongest
## on the side the phone moves to.
func _draw_shake(time: float) -> void:
	var progress := clampf(time / SHAKE_TIME, 0.0, 1.0)
	var strength := sin(PI * progress)  # Starts and ends at rest.
	var swing := sin(TAU * SHAKE_SWINGS * progress) * strength
	_pose = Transform3D(
		Basis(Vector3.BACK, -swing * SHAKE_LEAN), Vector3(swing * SHAKE_REACH, 0.0, 0.0)
	)
	_draw_phone()
	for side: float in [-1.0, 1.0]:
		_draw_shake_marks(side, strength * (0.55 + 0.45 * maxf(0.0, swing * side)))


func _draw_phone() -> void:
	var back := _outline(HALF_WIDTH, HALF_HEIGHT, CORNER, -HALF_DEPTH)
	var front := _outline(HALF_WIDTH, HALF_HEIGHT, CORNER, HALF_DEPTH)
	var body := _to_screen(back)
	body.append_array(_to_screen(front))
	_fill(Geometry2D.convex_hull(body), LINE_COLOR.darkened(1.0 - EDGE_SHADE))
	_fill(_to_screen(front), LINE_COLOR)
	var glass := HALF_DEPTH + 0.001
	_fill(
		_to_screen(_outline(HALF_WIDTH - BEZEL, HALF_HEIGHT - BEZEL, CORNER - BEZEL, glass)),
		SCREEN_COLOR
	)
	# Speaker, so top and bottom are clear.
	_fill(_to_screen(_outline(0.05, 0.011, 0.011, glass, Vector2(0.0, 0.405))), LINE_COLOR)
	# The die on the screen turns with the phone and makes the turn readable.
	_fill(_to_screen(_outline(0.125, 0.125, 0.035, glass)), accent)
	for pip: float in [-0.062, 0.0, 0.062]:
		_fill(_to_screen(_outline(0.021, 0.021, 0.021, glass, Vector2(pip, pip))), SCREEN_COLOR)


## Arrow around the long axis, as if it lay on a ring that the phone stands in.
## from and to (0..1) are the visible part of its way.
func _draw_orbit_arrow(from: float, to: float) -> void:
	var start := lerpf(ARROW_START, ARROW_END, from)
	var end := lerpf(ARROW_START, ARROW_END, to)
	var head := minf(ARROW_HEAD, end - start)  # rad covered by the arrowhead.
	var grown := head / ARROW_HEAD
	if grown < 0.35:
		return  # Smaller, it would look like a speck of dirt.
	var line := PackedVector2Array()
	if end - start > head:
		for i in 25:
			line.append(_on_orbit(lerpf(start, end - head * 0.7, i / 24.0)))
		_stroke(line, _unit * 0.045, accent)
	var tip := _on_orbit(end)
	var base := _on_orbit(end - head)
	var across := (tip - base).orthogonal().normalized() * _unit * 0.075 * grown
	_fill(PackedVector2Array([tip, base + across, base - across]), accent)


## Screen position on the ring. Only the ring is seen from slightly above, so that it
## reads as a ring; the phone itself stays upright and straight.
func _on_orbit(angle: float) -> Vector2:
	var point := Vector3(sin(angle) * TWIST_ORBIT, 0.0, cos(angle) * TWIST_ORBIT)
	var seen := point.rotated(Vector3.RIGHT, ORBIT_PITCH)
	return _flatten(seen + Vector3(0.0, TWIST_LIFT.y - TWIST_ORBIT_Y, 0.0))


## Two curved lines beside the phone, the outer one shorter and darker.
func _draw_shake_marks(side: float, strength: float) -> void:
	if strength < 0.2:  # Too short to read as a line.
		return
	for i in 2:
		var radius := _unit * (0.55 + 0.1 * i)
		var spread := (0.36 - 0.08 * i) * strength
		var middle := 0.0 if side > 0.0 else PI
		var points := PackedVector2Array()
		for step in 17:
			var angle := middle + lerpf(-spread, spread, step / 16.0)
			points.append(size / 2.0 + Vector2.from_angle(angle) * radius)
		_stroke(points, _unit * 0.042 * sqrt(strength), accent.darkened(0.35 * i))


# --- Drawing helpers ---


## Rounded rectangle on the plane `z` of the phone.
static func _outline(
	half_width: float, half_height: float, radius: float, z: float, at := Vector2.ZERO
) -> PackedVector3Array:
	var points := PackedVector3Array()
	var inner := Vector2(half_width - radius, half_height - radius)
	var corners: Array[Vector2] = [
		Vector2(inner.x, inner.y),
		Vector2(-inner.x, inner.y),
		Vector2(-inner.x, -inner.y),
		Vector2(inner.x, -inner.y),
	]
	for corner in 4:
		for step in 9:
			var angle := (corner + step / 8.0) * PI / 2.0
			var point := at + corners[corner] + Vector2.from_angle(angle) * radius
			points.append(Vector3(point.x, point.y, z))
	return points


func _to_screen(points: PackedVector3Array) -> PackedVector2Array:
	var result := PackedVector2Array()
	for point: Vector3 in points:
		result.append(_project(point))
	return result


func _project(point: Vector3) -> Vector2:
	return _flatten(_pose * point)


func _flatten(world: Vector3) -> Vector2:
	var scaling := _unit * EYE_DISTANCE / (EYE_DISTANCE - world.z)
	return size / 2.0 + Vector2(world.x, -world.y) * scaling


## Line with round ends.
func _stroke(points: PackedVector2Array, width: float, color: Color) -> void:
	draw_polyline(points, color, width, true)
	for end: Vector2 in [points[0], points[-1]]:
		draw_circle(end, width / 2.0, color, true, -1.0, true)


## Filled shape with a smooth edge: polygons themselves are not antialiased.
## Points that fall together (round shapes, hulls) are dropped, they cannot be filled.
func _fill(points: PackedVector2Array, color: Color) -> void:
	var clean := PackedVector2Array()
	for point: Vector2 in points:
		if clean.is_empty() or point.distance_to(clean[-1]) > 0.05:
			clean.append(point)
	while clean.size() > 1 and clean[-1].distance_to(clean[0]) <= 0.05:
		clean.remove_at(clean.size() - 1)
	if clean.size() < 3:
		return
	draw_colored_polygon(clean, color)
	clean.append(clean[0])
	draw_polyline(clean, color, 1.5, true)
