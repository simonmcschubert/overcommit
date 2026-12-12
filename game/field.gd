class_name Field
extends RefCounted

const SIZE := Vector2(132, 100)
const MARGIN := Vector2(1, 1)
const SIDES := 10
const WELL_RADIUS := 3.5

class Well:
	const EMPTY := -1
	const CONTESTED := -2
	var center: Vector2
	var owner := EMPTY

	func _init(at: Vector2) -> void:
		center = at

	func contains(point: Vector2) -> bool:
		return center.distance_squared_to(point) <= WELL_RADIUS * WELL_RADIUS

# Rendering, navigation and attack checks share the same boundaries.
class Barrier:
	var center: Vector2
	var radii: Vector2
	var lake: bool

	func _init(p: Vector2, r: Vector2, water: bool) -> void:
		center = p
		radii = r
		lake = water

	func crosses(a: Vector2, b: Vector2) -> bool:
		var start := (a - center) / radii
		var d := (b - a) / radii
		var t := clampf(-start.dot(d) / maxf(d.length_squared(), 0.000001), 0, 1)
		return (start + t * d).length_squared() < 1.0

var homes: Array[Vector2] = []
var wells: Array[Well] = []
var barriers: Array[Barrier] = []
var graph := AStar2D.new()
var phase: float

func _init(count: int, rng: RandomNumberGenerator) -> void:
	phase = rng.randf_range(0, TAU)
	# Farthest-candidate sampling, then shuffle so the first seat has no advantage.
	for i in count:
		var best := -1.0
		var chosen: Vector2
		for attempt in 72:
			var p := Vector2(rng.randf_range(10, 122), rng.randf_range(10, 90))
			var nearest := INF
			for home in homes:
				nearest = minf(nearest, home.distance_squared_to(p))
			if nearest > best:
				best = nearest
				chosen = p
		homes.append(chosen)
	for i in range(count - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var temp := homes[j]
		homes[j] = homes[i]
		homes[i] = temp

	# Nearest neighbors share a well halfway between their sanctuaries.
	for home in homes:
		var nearest := INF
		var midpoint: Vector2
		for rival in homes:
			var distance := home.distance_squared_to(rival)
			if rival != home and distance < nearest:
				nearest = distance
				midpoint = (home + rival) / 2
		if not wells.any(func(w: Well): return w.center.distance_to(midpoint) < 10):
			wells.append(Well.new(midpoint))

	for attempt in 400:
		if barriers.size() >= 16:
			break
		var lake := barriers.size() % 2 == 0
		var radii := Vector2(rng.randf_range(5.5, 8.5), rng.randf_range(3.0, 5.2) if lake else 2.7)
		var center := Vector2(rng.randf_range(12, 120), rng.randf_range(10, 90))
		if _fits(center, radii):
			barriers.append(Barrier.new(center, radii, lake))
	for obstacle in barriers:
		for i in SIDES:
			# The chords between neighboring waypoints clear the ellipse.
			_add_vertex(obstacle.center + Vector2.from_angle(TAU * i / SIDES) * obstacle.radii * 1.09)

func _fits(center: Vector2, radii: Vector2) -> bool:
	for p in homes:
		if ((center - p) / (radii + Vector2.ONE * 9)).length_squared() < 1.0:
			return false
	for well in wells:
		if ((center - well.center) / (radii + Vector2.ONE * (WELL_RADIUS + 2))).length_squared() < 1.0:
			return false
	for obstacle in barriers:
		if ((center - obstacle.center) / (radii + obstacle.radii + Vector2.ONE * 5)).length_squared() < 1.0:
			return false
	return true

func altitude(p: Vector2) -> float:
	return 1.3 * sin(p.x * 0.15 + phase) * cos(p.y * 0.13) + 0.52 * sin(p.y * 0.29 + p.x * 0.18 + phase) + 0.21 * cos(p.x * 0.41 - p.y * 0.28)

func open_point(p: Vector2) -> Vector2:
	p = p.clamp(MARGIN, SIZE - MARGIN)
	for obstacle in barriers:
		var local := (p - obstacle.center) / obstacle.radii
		if local.length_squared() < 1.0:
			var normal := local.normalized() if local != Vector2.ZERO else Vector2.RIGHT
			return obstacle.center + normal * obstacle.radii * 1.02
	return p

func clear(a: Vector2, b: Vector2) -> bool:
	for obstacle in barriers:
		if obstacle.crosses(a, b):
			return false
	return true

func _add_vertex(p: Vector2) -> int:
	var id := graph.get_point_count()
	graph.add_point(id, p)
	for i in id:
		if clear(p, graph.get_point_position(i)):
			graph.connect_points(i, id)
	return id

func path(a: Vector2, b: Vector2) -> PackedVector2Array:
	var goal := open_point(b)
	if clear(a, goal):
		return PackedVector2Array([goal])
	var start := _add_vertex(a)
	var finish := _add_vertex(goal)
	var points := graph.get_point_path(start, finish)
	graph.remove_point(finish)
	graph.remove_point(start)
	return points.slice(1)
