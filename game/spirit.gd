class_name Spirit
extends RefCounted

var team: int
var pos: Vector2
var previous: Vector2
var hp: float
var destination: Vector2
var attacking_home := false
var waypoints := PackedVector2Array()
var rejoin := false
var pursuit_origin: Vector2
var move_only := false
var disengage := 0.0
var chase_delay := 0.0
var cooldown := 0.0
var face := 1.0
var serial: int

func _init(id: int, faction: int, at: Vector2, health: float) -> void:
	serial = id
	team = faction
	pos = at
	previous = at
	hp = health
	destination = at
