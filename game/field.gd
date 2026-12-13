class_name Field
extends RefCounted

enum Density { LOW, MEDIUM, HIGH }
const SIZE := Vector2(132, 100)
const MARGIN := Vector2(1, 1)
const SIDES := 10
const WELL_RADIUS := 3.5
const PASS_WIDTH := 8.0
const CELL := 6.0

class Region:
	var obstacles: Array[Barrier] = []
	var wells: Array[Well] = []
	var homes: Array[int] = []

# Only large orders share detours and only within the same order.
class Formation:
	var routes: Dictionary[PackedVector2Array, float] = {}

	func remember(route: PackedVector2Array) -> void:
		var length := 0.0
		var middle := route.slice(0, -1)
		for i in range(1, middle.size()):
			length += middle[i - 1].distance_to(middle[i])
		routes[middle] = length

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
	var bounds: Rect2

	func _init(p: Vector2, r: Vector2, water: bool) -> void:
		center = p
		radii = r
		lake = water
		bounds = Rect2(p - r, 2 * r)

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
var regions: Dictionary[Vector2i, Region] = {}

func _init(count: int, rng: RandomNumberGenerator, density: int = Density.MEDIUM,
		origins: Array[Vector2] = []) -> void:
	phase = rng.randf_range(0, TAU)
	if origins.is_empty():
		_generate(count,rng,density)
	else:
		homes = origins
	_index_regions()
	for obstacle in barriers:
		for i in SIDES:
			# The chords between neighboring waypoints clear the ellipse.
			_add_vertex(obstacle.center + Vector2.from_angle(TAU * i / SIDES) * obstacle.radii * 1.09)

func _generate(count: int, rng: RandomNumberGenerator, density: int) -> void:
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

	# Slide a shared ring perpendicular to the route to keep it equidistant.
	var banks: Dictionary[Well, Vector2] = {}
	for home in homes:
		var nearest := INF
		var neighbor: Vector2
		for rival in homes:
			var distance := home.distance_squared_to(rival)
			if rival != home and distance < nearest:
				nearest = distance
				neighbor = rival
		var midpoint := (home + neighbor) / 2
		if not wells.any(func(w: Well): return w.center.distance_to(midpoint) < 10):
			var well := Well.new(midpoint)
			wells.append(well)
			banks[well] = home.direction_to(neighbor).orthogonal()

	# Aim for 2/3/6 lakes and 1/2/5 passes. Stop adding lakes when out of rings.
	var candidates := wells.duplicate()
	for i in [2, 3, 6][density]:
		while not candidates.is_empty():
			var well: Well = candidates.pop_at(rng.randi_range(0, candidates.size() - 1))
			if _add_lake(well, banks[well]):
				break
		if i > 0:
			_add_pass(rng)

func _index_regions() -> void:
	# A short line of sight can reach at most one cell beyond its start.
	for x in ceili(SIZE.x / CELL):
		for y in ceili(SIZE.y / CELL):
			var region := Region.new()
			regions[Vector2i(x, y)] = region
			var area := Rect2(Vector2(x, y) * CELL, Vector2.ONE * CELL)
			var nearby := area.grow(CELL)
			for obstacle in barriers:
				if nearby.intersects(obstacle.bounds, true):
					region.obstacles.append(obstacle)
			for well in wells:
				if area.grow(WELL_RADIUS).has_point(well.center):
					region.wells.append(well)
			for i in homes.size():
				if nearby.has_point(homes[i]):
					region.homes.append(i)

func _add_lake(well: Well, bank: Vector2) -> bool:
	# Offset the water toward the gold so a direct attack takes the other shore.
	for radii: Vector2 in [Vector2(11, 7), Vector2(8.5, 5.5), Vector2(6, 4)]:
		for side: Vector2 in [bank, -bank]:
			var center := well.center + side * 2.8
			var ring := center + side * ((radii * side).length() + WELL_RADIUS + 2)
			if _fits(center, radii, well) and _fits(ring, Vector2.ONE * WELL_RADIUS, well):
				barriers.append(Barrier.new(center, radii, true))
				well.center = ring
				return true
	return false

func _add_pass(rng: RandomNumberGenerator) -> void:
	for attempt in 600:
		var center: Vector2
		var across: Vector2
		if attempt < 100:
			# Straddle a route between bases with side-by-side or stacked ridges.
			var a := homes[rng.randi_range(0, homes.size() - 1)]
			var b := homes[rng.randi_range(0, homes.size() - 1)]
			if a == b:
				continue
			center = a.lerp(b, rng.randf_range(0.2, 0.8))
			across = Vector2.RIGHT if absf(b.y - a.y) > 0.6 * absf(b.x - a.x) else Vector2.DOWN
		else:
			# Once the direct routes are full, shape the open flanks.
			center = Vector2(rng.randf_range(15, 117), rng.randf_range(10, 90))
			across = Vector2.RIGHT if attempt % 2 else Vector2.DOWN
		var left := Vector2(rng.randf_range(7.5, 11), rng.randf_range(3, 4))
		var right := Vector2(rng.randf_range(7.5, 11), rng.randf_range(3, 4))
		if attempt >= 300:
			left = Vector2(6.5, 2.8)
			right = left
		var gap := Vector2.ONE * PASS_WIDTH / 2
		var start := center - across * (left + gap)
		var end := center + across * (right + gap)
		if _fits(start, left) and _fits(end, right):
			barriers.append(Barrier.new(start, left, false))
			barriers.append(Barrier.new(end, right, false))
			return

func _fits(center: Vector2, radii: Vector2, moving: Well = null) -> bool:
	var margin := radii + Vector2.ONE * 5
	if center != center.clamp(margin, SIZE - margin):
		return false
	for p in homes:
		if ((center - p) / (radii + Vector2.ONE * 8)).length_squared() < 1.0:
			return false
	for well in wells:
		if well != moving and ((center - well.center) / (radii + Vector2.ONE * (WELL_RADIUS + 2))).length_squared() < 1.0:
			return false
	for obstacle in barriers:
		if ((center - obstacle.center) / (radii + obstacle.radii + Vector2.ONE * 5)).length_squared() < 1.0:
			return false
	return true

func altitude(p: Vector2) -> float:
	return 1.3 * sin(p.x * 0.15 + phase) * cos(p.y * 0.13) + 0.52 * sin(p.y * 0.29 + p.x * 0.18 + phase) + 0.21 * cos(p.x * 0.41 - p.y * 0.28)

func well_at(p: Vector2) -> Well:
	for well in regions[Vector2i(p / CELL)].wells:
		if well.contains(p):
			return well
	return null

func open_point(p: Vector2) -> Vector2:
	p = p.clamp(MARGIN, SIZE - MARGIN)
	for obstacle in regions[Vector2i(p / CELL)].obstacles:
		var local := (p - obstacle.center) / obstacle.radii
		if local.length_squared() < 1.0:
			var normal := local.normalized() if local != Vector2.ZERO else Vector2.RIGHT
			return obstacle.center + normal * obstacle.radii * 1.02
	return p

func clear(a: Vector2, b: Vector2) -> bool:
	if a.distance_squared_to(b) <= CELL * CELL:
		for obstacle in regions[Vector2i(a / CELL)].obstacles:
			if obstacle.crosses(a, b):
				return false
		return true
	var bounds := Rect2(a, b - a).abs()
	for obstacle in barriers:
		if bounds.intersects(obstacle.bounds, true) and obstacle.crosses(a, b):
			return false
	return true

func _add_vertex(p: Vector2) -> int:
	var id := graph.get_point_count()
	graph.add_point(id, p)
	for i in id:
		if clear(p, graph.get_point_position(i)):
			graph.connect_points(i, id)
	return id

# Small groups can afford an independent A* search per spirit.
func formation_for(group: Array) -> Formation:
	return Formation.new() if group.size() > 48 else null

func path(a: Vector2, b: Vector2, formation: Formation = null) -> PackedVector2Array:
	var goal := open_point(b)
	if clear(a, goal):
		return PackedVector2Array([goal])
	if formation:
		# Never follow a distant group's route across the map. Bound extra travel
		# by one attack reach, even compared with an unobstructed straight line.
		var best := a.distance_to(goal) + Battle.REACH
		var shared := PackedVector2Array()
		for route in formation.routes:
			var distance := a.distance_to(route[0]) + formation.routes[route] + route[-1].distance_to(goal)
			if distance < best and clear(a, route[0]) and clear(route[-1], goal):
				shared = route
				best = distance
		if not shared.is_empty():
			shared = shared.duplicate()
			shared.append(goal)
			return shared
	var start := _add_vertex(a)
	var finish := _add_vertex(goal)
	var points := graph.get_point_path(start, finish)
	graph.remove_point(finish)
	graph.remove_point(start)
	var route := points.slice(1)
	if formation and route.size() > 1:
		formation.remember(route)
	return route
