class_name Territories
extends RefCounted

const CAPTURE_TIME := 3.0
const NEUTRAL := -1

class Border:
	var a: int
	var b: int
	var start: Vector2
	var end: Vector2
	enum Kind { OPEN, LAKE, RIDGE }
	var kind := Kind.OPEN

	func center() -> Vector2:
		return (start + end) / 2

class Area:
	var id: int
	var center: Vector2
	var polygon: PackedVector2Array
	# Only passable borders are neighbors. Use IDs to avoid reference cycles.
	var neighbors: Dictionary[int, Border] = {}
	var distance := PackedInt32Array()
	var owner := NEUTRAL
	var claimant := NEUTRAL
	var progress := 0.0
	var spawn := 0.0
	var troops: Dictionary[int, Array] = {}

	func enter(u: Spirit) -> void:
		u.area = id
		if not troops.has(u.team):
			troops[u.team] = []
		troops[u.team].append(u)

	func count(team: int) -> int:
		return troops[team].size() if troops.has(team) else 0

	func stationed(team: int) -> int:
		var total := 0
		if troops.has(team):
			for u: Spirit in troops[team]:
				if u.goal == id:
					total += 1
		return total

	# Only expose the next crossing of troops actually free to march.
	func headings() -> Array[int]:
		var next: Array[int] = []
		if troops.size() == 1 and troops.has(owner):
			for u: Spirit in troops[owner]:
				if not u.route.is_empty() and u.route[0] not in next:
					next.append(u.route[0])
		return next

	func clear_claim() -> void:
		progress = 0.0
		claimant = NEUTRAL

var areas: Array[Area] = []
var borders: Array[Border] = []
var starts: Array[int] = []

func _init(players: int, rng: RandomNumberGenerator, terrain: int) -> void:
	var count := maxi(12, 4 * players)
	# Jitter a roughly square lattice, then relax once to avoid tiny slivers.
	var rows := roundi(sqrt(count / Field.SIZE.aspect()))
	for y in rows:
		var columns := count / rows + int(y < count % rows)
		for x in columns:
			var a := Area.new()
			a.id = areas.size()
			a.center = Field.SIZE * Vector2((x+rng.randf_range(0.21,0.79))/columns,
				(y+rng.randf_range(0.21,0.79))/rows)
			areas.append(a)
	for a in areas:
		a.polygon = _cell(a)
	for a in areas:
		var mean := Vector2.ZERO
		for p in a.polygon:
			mean += p
		a.center = a.center.lerp(mean/a.polygon.size(), 0.52)
	for a in areas:
		a.polygon = _cell(a)
		for i in a.polygon.size():
			var p := a.polygon[i-1]
			var q := a.polygon[i]
			if p.distance_squared_to(q) < 0.0001:
				continue
			var mid := (p+q)/2
			if mid.x <= 0 or mid.y <= 0 or mid.x >= Field.SIZE.x or mid.y >= Field.SIZE.y:
				continue
			var other := nearest(mid, a.id)
			if other <= a.id:
				continue
			var edge := Border.new()
			edge.a = a.id
			edge.b = other
			edge.start = p
			edge.end = q
			borders.append(edge)
	_connect(rng, terrain)
	# Spread starting areas by actual travel hops, breaking ties by distance.
	starts.append(rng.randi_range(0,count-1))
	while starts.size() < players:
		var best := -1.0
		var choice := -1
		for a in areas:
			var score := INF
			for i in starts:
				score = minf(score, a.distance[i]*200.0 + a.center.distance_to(areas[i].center))
			if score > best:
				best = score
				choice = a.id
		starts.append(choice)
	for i in range(players-1,0,-1):
		var j := rng.randi_range(0,i)
		var temp := starts[i]
		starts[i] = starts[j]
		starts[j] = temp
	for i in players:
		areas[starts[i]].owner = i

func nearest(p: Vector2, except := -1) -> int:
	var best := INF
	var result := -1
	for a in areas:
		var d := a.center.distance_squared_to(p)
		if a.id != except and d < best:
			best = d
			result = a.id
	return result

# Clip the rectangle to the points closer to this site than to every other
# site. Convex cells let spirits walk directly to a crossing or another spirit.
func _cell(a: Area) -> PackedVector2Array:
	var poly := PackedVector2Array([Vector2.ZERO, Vector2(Field.SIZE.x,0),
		Field.SIZE, Vector2(0,Field.SIZE.y)])
	for b in areas:
		if b == a:
			continue
		var normal := b.center - a.center
		var mid := (a.center + b.center)/2
		var clipped := PackedVector2Array()
		for i in poly.size():
			var p := poly[i-1]
			var q := poly[i]
			var f := normal.dot(p-mid)
			var g := normal.dot(q-mid)
			if (f > 0) != (g > 0):
				clipped.append(p.lerp(q, f / (f-g)))
			if g <= 0:
				clipped.append(q)
		poly = clipped
	return poly

func _connect(rng: RandomNumberGenerator, terrain: int) -> void:
	# Keep a spanning tree of wide crossings before closing any borders.
	borders.sort_custom(func(x: Border,y: Border):
		return x.start.distance_to(x.end) > y.start.distance_to(y.end))
	var component := range(areas.size())
	var blocked := 0
	for edge in borders:
		var left: int = component[edge.a]
		var right: int = component[edge.b]
		if left != right:
			for i in component.size():
				if component[i] == left:
					component[i] = right
		elif edge.start.distance_to(edge.end) < 2.5 or rng.randf() < [0.12,0.37,0.7][terrain]:
			edge.kind = Border.Kind.LAKE if blocked % 2 == 0 else Border.Kind.RIDGE
			blocked += 1
			continue
		areas[edge.a].neighbors[edge.b] = edge
		areas[edge.b].neighbors[edge.a] = edge
	for a in areas:
		a.distance.resize(areas.size())
		a.distance.fill(-1)
		a.distance[a.id] = 0
		var queue := [a.id]
		for i in areas.size():
			var from: int = queue[i]
			for next in areas[from].neighbors:
				if a.distance[next] == -1:
					a.distance[next] = a.distance[from] + 1
					queue.append(next)

# Shortest routes always decrease the remaining hop count. Score ties
# along the actual crossings, without assuming a stop at friendly centers.
class Route:
	var steps := PackedInt32Array()
	var foreign := 0
	var length := INF

func route(start: int, goal: int, team: int) -> PackedInt32Array:
	return _route(areas[start], areas[start].center, goal, team).steps

func _route(a: Area, from: Vector2, goal: int, team: int) -> Route:
	var best := Route.new()
	if a.id == goal:
		best.length = from.distance_to(a.center)
		return best
	for id in a.neighbors:
		if areas[id].distance[goal] != a.distance[goal]-1:
			continue
		var gate := a.neighbors[id].center()
		var candidate := _route(areas[id],gate,goal,team)
		candidate.foreign += int(areas[id].owner != team)
		candidate.length += from.distance_to(gate)
		if best.steps.is_empty() or candidate.foreign < best.foreign or (
				candidate.foreign == best.foreign and candidate.length < best.length):
			best = candidate
			best.steps.insert(0,id)
	return best
