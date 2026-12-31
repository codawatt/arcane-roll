class_name DiceKind
extends RefCounted
## The kinds of dice the player can choose, and how the dice of a kind add up to one result.
## D100 is rolled with two dice, as at the table: one shows the tens, one the ones,
## and 00 with 0 counts as 100.

const ALL: Array[String] = ["D4", "D6", "D8", "D10", "D12", "D20", "D100"]
const DEFAULT := "D20"
## The carved dice of the published app are not in the public repository. Where they are
## missing, the plain ones take their place.
const FOLDERS: Array[String] = ["res://assets/dice", "res://assets/dice_plain"]
const SHAPES: Dictionary[String, Array] = {
	"D4": ["d4"],
	"D6": ["d6"],
	"D8": ["d8"],
	"D10": ["d10"],
	"D12": ["d12"],
	"D20": ["d20"],
	"D100": ["d100_tens", "d100_ones"],
}


## How many different results the kind has. They are always 1, 2, ... sides.
static func sides(kind: String) -> int:
	return kind.trim_prefix("D").to_int()


## What each die has to show for `result`.
static func values_for(kind: String, result: int) -> PackedInt32Array:
	if SHAPES[kind].size() == 1:
		return [result]
	var rest := result % 100  # 100 is 00 and 0.
	return [rest - rest % 10, rest % 10]


## The result the dice show together.
static func total(kind: String, values: PackedInt32Array) -> int:
	if SHAPES[kind].size() == 1:
		return values[0]
	var sum := values[0] + values[1]
	return 100 if sum == 0 else sum


## The best result a kind can have: 20 on a D20, 100 on a D100.
static func is_highest(kind: String, result: int) -> bool:
	return result == sides(kind)


static func is_lowest(result: int) -> bool:
	return result == 1


static func load_shapes(kind: String) -> Array[DieShape]:
	var shapes: Array[DieShape] = []
	for path: String in shape_paths(kind):
		shapes.append(load(path) as DieShape)
	return shapes


## The files of the dice of a kind, one per die.
static func shape_paths(kind: String) -> PackedStringArray:
	var paths := PackedStringArray()
	for shape: String in SHAPES[kind]:
		for folder: String in FOLDERS:
			var path := "%s/%s/%s.tres" % [folder, shape, shape]
			if ResourceLoader.exists(path):
				paths.append(path)
				break
	return paths
