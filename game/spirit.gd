class_name Spirit
extends RefCounted

var team: int
var pos: Vector2
var previous: Vector2
var hp: float
var destination: Vector2
# Shared order target, before each spirit gets its formation offset.
var flag := Vector2.INF
var attacking_home := false
var waypoints := PackedVector2Array()
var rejoin := false
var pursuit_origin: Vector2
var retreating := false
var chase_delay := 0.0
var cooldown := 0.0
var face := 1.0
var serial: int

# Animation follows simulation time, including pause and missed frames.
var travel := 0.0
var struck_at := -1.0

func _init(id: int, faction: int, at: Vector2, health: float) -> void:
	serial = id
	team = faction
	pos = at
	previous = at
	hp = health
	destination = at

# Area Control orders belong to the spirits that received them.
var area := -1
var goal := -1
var route := PackedInt32Array()
