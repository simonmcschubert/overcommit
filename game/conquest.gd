class_name Conquest
extends Battle

const Area = Territories.Area
const ORDER_LIMIT := [1, 2, 3, 5, 8]
var selected: Array[int] = []

func _init(count: int, map_seed: int, demo := false, difficulty: int = Difficulty.NORMAL,
		terrain: int = Field.Density.MEDIUM) -> void:
	super(count, map_seed, demo, difficulty, terrain, true)

func _leave(u: Spirit) -> void:
	var a := territories.areas[u.area]
	a.troops[u.team].erase(u)
	if a.troops[u.team].is_empty():
		a.troops.erase(u.team)
		if u.team == a.claimant:
			a.clear_claim()

func toggle_source(id: int) -> void:
	if id in selected:
		selected.erase(id)
	elif territories.areas[id].owner == 0 or territories.areas[id].stationed(0):
		selected.append(id)

func ready_count() -> int:
	var count := 0
	for id in selected:
		count += territories.areas[id].stationed(0)
	return count

func send(target: int, everyone: bool) -> int:
	var sent := 0
	for a in territories.areas:
		if (everyone or a.id in selected) and a.troops.has(0):
			sent += _dispatch_area(a, 0, target, everyone)
	if sent > 0:
		selected.clear()
	return sent

func _dispatch_area(a: Area, team: int, target: int, everyone := false) -> int:
	var route := territories.route(a.id, target, team)
	var sent := 0
	for u: Spirit in a.troops[team]:
		if everyone or u.goal == a.id:
			u.goal = target
			u.route = route
			sent += 1
	return sent

func _recruit(a: Area) -> void:
	if a.owner < 0:
		return
	var h := houses[a.owner]
	if h.army.size() >= h.army_limit():
		return
	a.spawn += DT / (h.interval() * h.land)
	if a.spawn >= 1.0 - 0.000001:
		a.spawn = maxf(0, a.spawn-1)
		_spawn(h, a.id)

func _capture(a: Area) -> void:
	if a.troops.size() != 1:
		return
	var team: int = a.troops.keys()[0]
	if team == a.owner:
		return
	a.claimant = team
	a.progress += DT
	if a.progress < Territories.CAPTURE_TIME - 0.000001:
		return
	if a.owner >= 0:
		houses[a.owner].land -= 1
		selected.erase(a.id)
	a.owner = team
	houses[team].land += 1
	a.spawn = 0.0
	a.clear_claim()

func _move(u: Spirit, target: Vector2) -> void:
	if absf(target.x-u.pos.x) > 0.01:
		u.face = signf(target.x-u.pos.x)
	u.pos = u.pos.move_toward(target, SPEED*DT)

func _fight(u: Spirit, h: House, a: Area) -> void:
	var closest: Spirit
	var best := INF
	for team in a.troops:
		if team == h.id:
			continue
		for enemy: Spirit in a.troops[team]:
			var d := enemy.pos.distance_squared_to(u.pos)
			if enemy.hp > 0 and d < best:
				best = d
				closest = enemy
	if not closest:
		return
	if best > REACH * REACH:
		_move(u, closest.pos)
	else:
		u.face = 1 if closest.pos.x >= u.pos.x else -1
		if u.cooldown <= 0.00001:
			_hit(u, h, closest)

func _march(u: Spirit, h: House) -> void:
	u.previous = u.pos
	if u.cooldown > 0:
		u.cooldown -= DT
	var a := territories.areas[u.area]
	if a.troops.size() > 1:
		_fight(u, h, a)
	elif a.owner != h.id or u.route.is_empty():
		# A stable formation keeps new arrivals from stacking at the center.
		var radius := 0.65 + 3.0 * fmod(u.serial * 0.75487766, 1.0)
		_move(u, a.center + Vector2.from_angle(u.serial * 2.39996) * radius)
	else:
		var next := territories.areas[u.route[0]]
		var edge := a.neighbors[next.id]
		var gate := edge.start.lerp(edge.end, 0.25 + 0.5 * fmod(u.serial * 0.618034,1.0))
		_move(u, gate)
		if u.pos == gate:
			# Update occupancy immediately. A crossing pins even enemies
			# whose departure would otherwise occur later in this tick.
			_leave(u)
			u.pos = gate.move_toward(next.center, 0.001)
			next.enter(u)
			u.route = u.route.slice(1)

func tick() -> void:
	if ended:
		return
	elapsed += DT
	for cell in occupied:
		bins[cell].units.clear()
	occupied.clear()
	for h in houses:
		if h.hp > 0:
			h.gold += DT
			h.auto_buy()
	for a in territories.areas:
		_recruit(a)
	var first := rng.randi_range(0, houses.size()-1)
	for i in houses.size():
		var h := houses[(i+first)%houses.size()]
		if h.hp <= 0:
			continue
		if _ready_to_plan(h):
			_plan(h)
		var heal := h.bonus(Stat.REGEN) * DT
		var health := h.vitality()
		for u in h.army:
			if u.hp > 0:
				u.hp = minf(health, u.hp + heal)
				_march(u,h)
				u.travel += u.previous.distance_to(u.pos)
	for h in houses:
		for i in range(h.army.size()-1,-1,-1):
			var u := h.army[i]
			if u.hp <= 0:
				_leave(u)
				h.army.remove_at(i)
			else:
				_index(u)
	for a in territories.areas:
		_capture(a)
	for h in houses:
		if h.hp > 0 and h.land == 0 and h.army.is_empty():
			h.hp = 0
			remaining -= 1
			fallen.emit(h.id)
	ended = remaining == 1 or (not autopilot and houses[0].hp <= 0)
	if remaining == 1:
		for h in houses:
			if h.hp > 0:
				for a in territories.areas:
					a.owner = h.id
				h.land = territories.areas.size()

# Fronts compete for reinforcements. Prefer free expansion early, then
# concentrate a wave on an exposed neighbor instead of feeding it singles.
func _plan(h: House) -> void:
	var sources: Array[Area] = []
	var objectives: Array[Area] = []
	for a in territories.areas:
		if a.owner == h.id:
			if a.stationed(h.id) > 0:
				sources.append(a)
			if a.troops.size() > int(a.troops.has(h.id)):
				objectives.append(a)
			for id in a.neighbors:
				var b := territories.areas[id]
				if b.owner != h.id and b not in objectives:
					objectives.append(b)
	if sources.is_empty() or objectives.is_empty():
		return
	# If the last rival has massed its army, build a wave instead of
	# sending scattered recruits into the same fight one at a time.
	if bot_level >= Difficulty.HARD and remaining == 2 and h.land * 4 >= territories.areas.size() * 3:
		for rival in houses:
			if rival != h and h.army.size() < mini(2*rival.army.size(),h.army_limit()*3/4):
				return
	# Easier rivals start on a random front. Stronger ones move their largest
	# groups first so fresh recruits don't use up all the orders.
	var opening: bool = elapsed < ATTACK_AFTER[bot_level]
	var first := 0
	if bot_level <= Difficulty.EASY:
		first = rng.randi_range(0, sources.size()-1)
	else:
		sources.sort_custom(func(a: Area, b: Area): return a.stationed(h.id) > b.stationed(h.id))
	var orders: int = ORDER_LIMIT[bot_level]
	for i in sources.size():
		var src := sources[(first+i)%sources.size()]
		if src.troops.size()>1:
			continue
		var best := INF
		var target: Area
		var strength := src.stationed(h.id)
		for a in objectives:
			if a == src:
				continue
			# One crossing only during the opening. A shortcut to distant neutral
			# land could otherwise take the army through a rival's territory.
			if opening and (a.owner >= 0 or not a.troops.is_empty() or a.id not in src.neighbors):
				continue
			var score := a.distance[src.id] + rng.randf()*0.8
			if a.owner == h.id:
				score -= 2.0 if h.style == Style.DEFENSIVE else 0.6
			elif a.owner < 0:
				score -= 3.0 if h.style == Style.EXPANSIONIST else 1.5
			else:
				if bot_level >= Difficulty.HARD:
					score += minf(2.0, houses[a.owner].land * 0.3)
				if h.style == Style.AGGRESSIVE:
					score -= 0.8
			if bot_level >= Difficulty.NORMAL:
				var enemies := 0
				for team in a.troops:
					if team != h.id:
						enemies += a.count(team)
				score += clampf((enemies-strength)*0.25,0,2.0 if h.style==Style.OPPORTUNIST else 1.0)
			if score < best:
				best = score
				target = a
		if not target or (strength < 3 and target.owner >= 0 and elapsed < h.next_wave):
			continue
		_dispatch_area(src, h.id, target.id)
		orders -= 1
		if orders == 0:
			break
	if elapsed >= h.next_wave:
		h.next_wave = elapsed + 13.0
