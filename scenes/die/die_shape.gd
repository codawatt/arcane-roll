class_name DieShape
extends Resource
## One kind of die body: its model, its textures and which way every number points.
## The maker of the dice writes these files together with the models, so that the table and
## the engraving always agree. Do not edit them by hand.
##
## Most dice are read from the face on top. A D4 has no face on top: its result is the
## number at the upper corner, which stands on three faces.

@export var title := ""
@export var model: PackedScene
@export var color_map: Texture2D
@export var normal_map: Texture2D
@export var mask_map: Texture2D
@export var values := PackedInt32Array()
## For each value: the direction, in the die's own axes, that points up when it is rolled.
@export var read_directions := PackedVector3Array()
## Every number that is engraved: its value, the way its face looks and where its top points.
@export var view_values := PackedInt32Array()
@export var view_normals := PackedVector3Array()
@export var view_ups := PackedVector3Array()
## Quarter turns, thirds and so on after which the lying die looks lined up again. 0 = never.
@export var turn_symmetry := 0
@export var radius := 0.87  ## Center to corner.
@export var face_distance := 0.5  ## Center to face.
## How the die stands when it shows its result. It looks straight into the camera, except for
## these few degrees (x = its top leans toward the player, y = it turns to its right). A D6
## and a D4 need them: seen exactly from the front, they would be a flat square and triangle.
@export var show_turn := Vector2.ZERO
## How far it moves to show its result: right, up and toward the camera.
@export var show_move := Vector3.ZERO


func read_direction(value: int) -> Vector3:
	return read_directions[values.find(value)]


## The value whose direction is closest to `direction` (in the die's own axes).
func value_toward(direction: Vector3) -> int:
	var best := 0
	for i: int in range(1, values.size()):
		if read_directions[i].dot(direction) > read_directions[best].dot(direction):
			best = i
	return values[best]


## Half the angle between two neighboring results: how far the die can tip before the next
## one wins. 45 degrees on a D6, 21 on a D20.
func half_gap() -> float:
	var closest := PI
	for i: int in range(1, read_directions.size()):
		closest = minf(closest, read_directions[0].angle_to(read_directions[i]))
	return closest / 2.0


## True if the number stands in a corner of its face (D4) instead of filling the face.
func reads_corner() -> bool:
	return not read_directions[0].is_equal_approx(view_normals[view_values.find(values[0])])


## The engraved numbers that show `value`: one on most dice, three on a D4.
func views_of(value: int) -> PackedInt32Array:
	var found := PackedInt32Array()
	for i: int in view_values.size():
		if view_values[i] == value:
			found.append(i)
	return found


## The face on which the engraved number `view` stands, as the model counts its faces. The
## table goes face by face, every die has as many faces as values.
func face_of(view: int) -> int:
	@warning_ignore("integer_division")
	return view * values.size() / view_values.size()


## Rotation that brings the engraved number `view` upright in front of the z axis.
func facing(view: int) -> Basis:
	var normal := view_normals[view]
	var up := view_ups[view]
	return Basis(up.cross(normal), up, normal).transposed()


## Pose in which the die lies with `value` on top, its number upright for someone who looks
## along `away` (horizontal), then turned by `yaw`.
func resting(value: int, away: Vector3, yaw: float = 0.0) -> Basis:
	var up := read_direction(value)
	var top := view_ups[view_values.find(value)]
	top = (top - up * top.dot(up)).normalized()
	var own := Basis(up.cross(-top), up, -top)
	var toward := Vector3(-away.x, 0.0, -away.z).normalized()
	var world := Basis(Vector3.UP.cross(toward), Vector3.UP, toward)
	return Basis(Vector3.UP, yaw) * world * own.transposed()
