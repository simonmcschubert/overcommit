class_name UnitArt
extends RefCounted

# Cosmetic only. Settings store the name so adding a type cannot renumber a save.
enum Type { SUN_GATE, BIG_SHADOW, UPROOTED, HOLE_THIEF, SPRINGHEEL }
const NAMES := ["Sun Gate", "Big Shadow", "Uprooted", "Hole Thief", "Springheel"]
# One atlas keeps depth-sorted armies batchable even when factions mix.
# Each character has three rows, walking, idle and striking, in that order.
const SPIRITS := preload("res://art/spirits.png")
const CELL := 112
const FRAMES := 16
const STRIDE := [1.50, 1.36, 1.68, 1.56, 1.34]
const SIZE := [3.05, 2.42, 3.03, 2.99, 2.94]
const SOLE := [0.77, 0.77, 0.77, 0.77, 0.795]
const HEIGHT := [2.13, 1.60, 2.23, 1.48, 2.34]
# Tight, horizontally centred bounds over all 48 poses of each character.
# Skip transparent texels around the figures in both the body and shadow passes.
const CROP := [
	Rect2(12,10,88,94), Rect2(14,15,84,83), Rect2(5,4,102,101),
	Rect2(3,32,106,76), Rect2(19,3,74,96)
]
const BASES := [
	preload("res://art/sun_gate_base.png"),
	preload("res://art/big_shadow_base.png"),
	preload("res://art/uprooted_base.png"),
	preload("res://art/hole_thief_base.png"),
	preload("res://art/springheel_base.png")
]
const WOLF := preload("res://art/wolf.svg")
const SHADE := Color(0.13, 0.09, 0.35, 0.45)

static func from_setting(value: Variant) -> int:
	var index := NAMES.find(value)
	return index if index >= 0 else Type.SUN_GATE

static func pose(kind: int, u: Spirit, now: float, alpha: float) -> Rect2:
	var row := kind * 3
	var frame: int
	var step := u.pos.distance_to(u.previous)
	# A hit can push neighbours apart in the same tick. Allow for rounding
	# at the separation limit, but switch to walking on a full step.
	if now-u.struck_at < 0.5 and step <= Battle.SEPARATION + 0.0001:
		row += 2
		frame = floori((now-u.struck_at)*FRAMES*2)
	elif step > 0.03:
		# Interpolate stride distance along with the feet, including partial
		# steps around obstacles. Neighbours start on different legs.
		var distance := u.travel - step * (1.0-alpha)
		frame = floori(distance * FRAMES / STRIDE[kind]) + u.serial*7
	else:
		row += 1
		frame = floori(now * 10) + u.serial*7
	var source: Rect2 = CROP[kind]
	source.position += Vector2(posmod(frame,FRAMES),row) * CELL
	return source

static func body(kind: int, pixels: float) -> Rect2:
	var rect: Rect2 = CROP[kind]
	var scale: float = pixels * SIZE[kind] / CELL
	rect.position = (rect.position - Vector2(0.5,SOLE[kind])*CELL)*scale
	rect.size *= scale
	return rect

static func portrait(kind: int) -> Rect2:
	return Rect2(8*CELL,kind*3*CELL,CELL,CELL)
