class_name UnitArt
extends RefCounted

# Cosmetic only. Settings store the name so adding a type cannot renumber a save.
enum Type { SUN_GATE, BIG_SHADOW, UPROOTED, HOLE_THIEF, SPRINGHEEL }
const NAMES := ["Sun Gate", "Big Shadow", "Uprooted", "Hole Thief", "Springheel"]
const UNITS := [
	preload("res://art/sun_gate.png"),
	preload("res://art/big_shadow.png"),
	preload("res://art/uprooted.png"),
	preload("res://art/hole_thief.png"),
	preload("res://art/springheel.png")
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
