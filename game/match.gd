class_name Battle
extends RefCounted

signal struck(at: Vector2, target: Vector2, team: int, critical: bool)
signal damaged(spirit: Spirit)
signal fallen(team: int)
signal warning

enum Order { ATTACK_MOVE, RETREAT }
enum Dispatch { ONE, HALF, HOME, ALL_IN, REGROUP }

class Flag:
	var ready: Array[Spirit] = []
	var guarded := false

	func count() -> int:
		return ready.size() + int(guarded)

# The command bar and the orders use the same snapshot of available spirits.
class Forces:
	var home: Array[Spirit] = []
	var army: Array[Spirit] = []
	var mobile: Array[Spirit] = []
	var guards: Dictionary[Field.Well, Spirit] = {}
	var flags: Dictionary[Vector2, Flag] = {}

	func group(kind: Dispatch, source := Vector2.INF) -> Array[Spirit]:
		if kind == Dispatch.ALL_IN:
			return army
		if kind == Dispatch.REGROUP:
			return mobile
		var ready := home
		if source != Vector2.INF:
			# A flag can vanish in combat between choosing it and sending.
			if not flags.has(source):
				return []
			ready = flags[source].ready
		match kind:
			Dispatch.ONE: return ready.slice(0, 1)
			Dispatch.HALF: return ready.slice(0, ceili(ready.size() / 2.0))
			Dispatch.HOME: return ready
		return []

enum Difficulty { VERY_EASY, EASY, NORMAL, HARD, VERY_HARD }
# In difficulty order. Stagger decisions so the whole map doesn't move at once.
const BOT_SPIRITS_PER_MINUTE := [4, 7, House.SPIRITS_PER_MINUTE, 15, 18]
const FIRST_ORDER := [Vector2(25,35), Vector2(12,18), Vector2(4,6), Vector2(1,3), Vector2(0,1)]
const ORDER_INTERVAL := [Vector2(18,24), Vector2(12,16), Vector2(6,8), Vector2(3,5), Vector2(1.5,2.5)]
const ATTACK_AFTER := [90, 60, 30, 0, 0]

const DT := 0.1
# A defender spawning 3.4 from home can spot a siege 4.7 away on the far side.
const SIGHT := 8.25
const REACH := 2.45
const MAX_CHASE := 6.0
const SPEED := 2.5
const SEPARATION := 0.14
const MAX_SIEGE := 8
const SIEGE_REACH := 4.7
const STONE_DAMAGE := 0.30
# Even after moving and separating, a spirit shifts less than 0.8 per tick.
# A 2-unit cell and its neighbors cover all contacts within 1.2 units.
const CONTACT := 2.0
const STRIDE := int(Field.SIZE.x / CONTACT) + 2
const OFFSETS := [-STRIDE - 1, -STRIDE, -STRIDE + 1, -1, 0, 1, STRIDE - 1, STRIDE, STRIDE + 1]

class Bin:
	var units: Array[Spirit] = []
	var teams := 0

const Stat = House.Stat
const Style = House.Style
const Build = House.Build
const STYLE_BUILDS := {
	Style.AGGRESSIVE: [Build.BRAWLER, Build.SUSTAINED],
	Style.DEFENSIVE: [Build.TANK],
	Style.EXPANSIONIST: [Build.SWARM],
	Style.OPPORTUNIST: [Build.BURST, Build.BALANCED],
}

class Threat:
	var count := 0
	var eta := INF
	var front: Vector2
	var approach: Vector2

var incoming: Dictionary[int, Threat] = {}
var rng := RandomNumberGenerator.new()
var field: Field
var territories: Territories
var houses: Array[House] = []
var elapsed := 0.0
var remaining: int
var autopilot: bool
var bot_level: Difficulty
var ended := false
var serial := 0
var bins: Dictionary[Vector2i, Bin] = {}
var sight: Dictionary[Vector2i, Array] = {}
var contacts: Array[Array] = []
var active_contacts: Array[Array] = []
var occupied: Array[Vector2i] = []

func _init(count: int, map_seed: int, demo := false, difficulty: int = Difficulty.NORMAL,
		terrain: int = Field.Density.MEDIUM, area_control := false) -> void:
	rng.seed = map_seed
	var origins: Array[Vector2] = []
	if area_control:
		territories = Territories.new(count, rng, terrain)
		for id in territories.starts:
			origins.append(territories.areas[id].center)
	field = Field.new(count, rng, terrain, origins)
	_build_index()
	remaining = count
	autopilot = demo
	bot_level = difficulty
	var opening: Vector2 = FIRST_ORDER[bot_level]
	var styles := []
	for i in count:
		var house := House.new(i, field.homes[i])
		if territories:
			house.land = 1
		if i != 0:
			house.base_spawn_rate = BOT_SPIRITS_PER_MINUTE[difficulty]
		if i != 0 or autopilot:
			if styles.is_empty():
				styles = Style.values()
			house.style = styles.pop_at(rng.randi_range(0, styles.size() - 1))
			var choices: Array = STYLE_BUILDS[house.style]
			house.set_build(choices[rng.randi_range(0, choices.size() - 1)])
		houses.append(house)
		house.think = rng.randf_range(opening.x, opening.y)
		for j in 5:
			_spawn(house)

func _spawn(h: House, area := -1) -> void:
	if h.army.size() >= h.army_limit():
		return
	serial += 1
	var angle := serial * 2.39996
	var center := h.home
	if territories:
		if area < 0:
			area = territories.starts[h.id]
		center = territories.areas[area].center
	var at := center + Vector2.from_angle(angle) * 3.4
	var unit := Spirit.new(serial, h.id, at, h.vitality())
	unit.face = 1.0 if at.x < Field.SIZE.x / 2 else -1.0
	h.army.append(unit)
	if territories:
		territories.areas[area].enter(unit)
		unit.goal = area
	if h.rally != h.home:
		_order(unit, h.rally, Order.ATTACK_MOVE, null, Vector2.from_angle(angle) * 1.3)

func _order(u: Spirit, goal: Vector2, mode: Order, formation: Field.Formation = null,
		offset := Vector2.ZERO) -> void:
	u.attacking_home = false
	if u.team == 0:
		u.flag = goal if mode == Order.ATTACK_MOVE and goal != houses[0].home else Vector2.INF
	u.destination = field.open_point(goal + offset)
	u.waypoints = field.path(u.pos, u.destination, formation)
	u.rejoin = false
	u.retreating = mode == Order.RETREAT
	u.chase_delay = 0.0

func order(group: Array, target: Vector2, mode := Order.ATTACK_MOVE) -> void:
	var i := 0
	var formation := field.formation_for(group)
	for u: Spirit in group:
		if u.hp <= 0:
			continue
		var distance := (2.9 if mode == Order.RETREAT else 0.0) + 0.70 * sqrt(i)
		_order(u, target, mode, formation, Vector2.from_angle(i * 2.39996) * distance)
		u.attacking_home = u.team != 0 and target == houses[0].home
		i += 1

func forces() -> Forces:
	var h := houses[0]
	var available := Forces.new()
	for u in h.army:
		if u.hp <= 0:
			continue
		available.army.append(u)
		# Keep one guard even at contested rings and rings beyond the income limit.
		var well := field.well_at(u.pos)
		if well and not available.guards.has(well):
			available.guards[well] = u
		else:
			available.mobile.append(u)
		# A second order from home must not redirect spirits still on their way out.
		if u.flag == Vector2.INF:
			if not well and h.at_home(u.pos):
				available.home.append(u)
			continue
		if not available.flags.has(u.flag):
			available.flags[u.flag] = Flag.new()
		var flag := available.flags[u.flag]
		# Protect a resident guard, without detaching troops marching past.
		if well and well.contains(u.flag) and not flag.guarded:
			flag.guarded = true
		else:
			flag.ready.append(u)
	return available

func dispatch(kind: Dispatch, at: Vector2, source := Vector2.INF) -> int:
	var available := forces()
	if kind == Dispatch.REGROUP:
		# A spirit crossing a ring might still have an order to leave it.
		for well in available.guards:
			var guard := available.guards[well]
			if not well.contains(guard.destination):
				_order(guard, well.center, Order.ATTACK_MOVE)
			else:
				guard.flag = well.center
	var group := available.group(kind, source)
	order(group, at)
	return group.size()

func _update_incoming() -> void:
	incoming.clear()
	for h in houses:
		if h.id == 0 or h.hp <= 0:
			continue
		var wave: Threat = null
		for u in h.army:
			if not u.attacking_home:
				continue
			if not wave:
				wave = Threat.new()
				incoming[h.id] = wave
			wave.count += 1
			# Follow the planned detours. The last point is the formation offset.
			var distance := 0.0
			var from := u.pos
			if not u.rejoin:
				for i in range(u.waypoints.size() - 1):
					distance += from.distance_to(u.waypoints[i])
					from = u.waypoints[i]
			distance += from.distance_to(houses[0].home)
			var eta := maxf(0, distance - SIEGE_REACH) / SPEED
			if eta < wave.eta:
				wave.eta = eta
				wave.front = u.pos
				wave.approach = u.waypoints[0] if not u.rejoin and u.waypoints.size() > 1 else houses[0].home

func recall_all(h: House) -> void:
	# Leave future reinforcements at home as well.
	h.rally = h.home
	order(h.army, h.home, Order.RETREAT)

func _update_wells() -> void:
	var guards: Dictionary[Field.Well, Spirit] = {}
	for h in houses:
		if h.hp <= 0:
			continue
		for u in h.army:
			var well := field.well_at(u.pos)
			if not well or u.hp <= 0:
				continue
			if not guards.has(well):
				guards[well] = u
			elif guards[well] and guards[well].team != h.id:
				guards[well] = null
	for well in field.wells:
		var previous := well.owner
		var guard: Spirit = guards.get(well)
		well.owner = guard.team if guard else (Field.Well.CONTESTED if guards.has(well) else Field.Well.EMPTY)
		# Keep held rings in capture order so the oldest ones pay first.
		if previous >= 0 and previous != well.owner:
			houses[previous].well_guards.erase(well)
		if well.owner >= 0:
			houses[well.owner].well_guards[well] = guard

func _economy(h: House) -> void:
	h.gold += h.income() * DT
	h.auto_buy()
	h.since_hit += DT
	if h.since_hit >= House.RECHARGE_DELAY:
		h.shield = minf(House.MAX_SHIELD, h.shield + House.RECHARGE_RATE * DT)
	h.spawn += DT / h.interval()
	if h.spawn >= 1.0:
		h.spawn -= 1
		_spawn(h)

func _siege(h: House, defender: House, damage: float) -> void:
	if defender.id == 0 and defender.since_hit > 5.0:
		warning.emit()
	defender.since_hit = 0.0
	var absorbed := minf(damage, defender.shield)
	defender.shield -= absorbed
	var actual := minf(damage - absorbed, defender.hp)
	h.gold += actual * House.STONE_GOLD / House.MAX_HP
	defender.hp -= actual
	if defender.hp <= 0:
		remaining -= 1
		for u in defender.army:
			u.hp = 0
		fallen.emit(defender.id)

func _advance(u: Spirit, step: float) -> void:
	if u.rejoin:
		u.waypoints = field.path(u.pos, u.destination)
		u.rejoin = false
	if not u.waypoints.is_empty():
		var next := u.waypoints[0]
		if absf(next.x - u.pos.x) > 0.05:
			u.face = signf(next.x - u.pos.x)
		u.pos = u.pos.move_toward(next, step)
		if u.pos == next:
			u.waypoints.remove_at(0)
	if u.waypoints.is_empty():
		u.retreating = false

func _build_index() -> void:
	for i in STRIDE * (int(Field.SIZE.y / CONTACT) + 2):
		contacts.append([])
	for cell in field.regions:
		bins[cell] = Bin.new()
	# Bins reflect the start of the tick. A target may already have moved.
	var radius := ceili((SIGHT + SPEED * DT + SEPARATION) / Field.CELL)
	for cell in bins:
		var neighbors: Array[Bin] = []
		for x in range(cell.x - radius, cell.x + radius + 1):
			for y in range(cell.y - radius, cell.y + radius + 1):
				var bin: Bin = bins.get(Vector2i(x, y))
				if bin:
					neighbors.append(bin)
		sight[cell] = neighbors

func _contact_index(p: Vector2) -> int:
	return (int(p.y / CONTACT) + 1) * STRIDE + int(p.x / CONTACT) + 1

func _index(u: Spirit) -> void:
	var cell := Vector2i(u.pos / Field.CELL)
	var bin := bins[cell]
	if bin.units.is_empty():
		occupied.append(cell)
	bin.teams |= 1 << u.team
	bin.units.append(u)

func _contacts() -> void:
	for group in active_contacts:
		group.clear()
	active_contacts.clear()
	# Visit bins in the same x/y order as target selection.
	occupied.sort()
	for cell in occupied:
		for u in bins[cell].units:
			var index := _contact_index(u.pos)
			for offset: int in OFFSETS:
				var group := contacts[index + offset]
				if group.is_empty():
					active_contacts.append(group)
				group.append(u)

func _act(u: Spirit, h: House) -> void:
	u.previous = u.pos
	if u.cooldown > 0:
		u.cooldown -= DT
	u.chase_delay -= DT
	var step := SPEED * DT
	if u.retreating:
		_advance(u, step)
		return

	var closest: Spirit
	var best := INF
	var avoid := Vector2.ZERO
	var cell := Vector2i(u.pos / Field.CELL)
	var index := _contact_index(u.pos)
	for other: Spirit in contacts[index]:
		var d := u.pos.distance_squared_to(other.pos)
		if d < 1.44 and other != u and other.hp > 0:
			avoid += (u.pos - other.pos).normalized() * (1.2 - sqrt(d))
			if d < best and other.team != u.team and field.clear(u.pos, other.pos):
				closest = other
				best = d
	if not closest:
		for bin: Bin in sight[cell]:
			if (bin.teams & ~(1 << h.id)) == 0:
				continue
			for other in bin.units:
				var d := u.pos.distance_squared_to(other.pos)
				if d > SIGHT * SIGHT or d >= best:
					continue
				if other.team != u.team and other.hp > 0 and field.clear(u.pos, other.pos):
					closest = other
					best = d
	var objective: House
	if not closest:
		for id in field.regions[cell].homes:
			var rival := houses[id]
			if rival != h and rival.hp > 0 and u.pos.distance_squared_to(rival.home) < SIEGE_REACH * SIEGE_REACH:
				objective = rival
				break

	if closest and best > REACH * REACH:
		# A retreating scout cannot pull a group across the map indefinitely.
		# Only pause pursuit. An enemy in striking range always takes priority.
		if u.rejoin and u.pos.distance_to(u.pursuit_origin) >= MAX_CHASE:
			u.chase_delay = 1.65
		if u.chase_delay > 0:
			_advance(u, step)
			return
		if not u.rejoin:
			u.pursuit_origin = u.pos
		u.pos = u.pos.move_toward(closest.pos, step)
		u.rejoin = true
		u.face = 1 if closest.pos.x >= u.pos.x else -1
	elif closest or objective:
		var to := closest.pos if closest else objective.home
		u.face = 1 if to.x >= u.pos.x else -1
		var can_hit := true
		if objective:
			objective.attackers += 1
			can_hit = objective.attackers <= MAX_SIEGE
		if u.cooldown <= 0.00001 and can_hit:
			_hit(u, h, closest, objective)
	else:
		_advance(u, step)

	if avoid.length_squared() > 0.001:
		var proposed := u.pos + avoid.limit_length(1) * SEPARATION
		if proposed == field.open_point(proposed) and field.clear(u.pos, proposed):
			if u.waypoints.is_empty() or u.rejoin or field.clear(proposed, u.waypoints[0]):
				u.pos = proposed

func _hit(u: Spirit, h: House, closest: Spirit, objective: House = null) -> void:
	var to := closest.pos if closest else objective.home
	var critical := rng.randf() < h.bonus(Stat.CRIT)
	var damage := 10.0 * (1.0 + h.bonus(Stat.DAMAGE)) * (2 if critical else 1)
	u.cooldown += 1.0 / (1.0 + h.bonus(Stat.ATTACK))
	u.cooldown = maxf(u.cooldown, 0.1)
	u.struck_at = elapsed
	struck.emit(u.pos, to, h.id, critical)
	if closest:
		# A successful chase shouldn't make us back away from the next enemy.
		u.pursuit_origin = u.pos
		closest.hp -= damage
		# Fractional damage can leave rounding dust on a lethal hit.
		if closest.hp <= 0.000001:
			closest.hp = 0.0
			h.kills += 1
		damaged.emit(closest)
	else:
		_siege(h, objective, damage * STONE_DAMAGE)

func _ready_to_plan(h: House) -> bool:
	if h.id == 0 and not autopilot:
		return false
	h.think -= DT
	if h.think > 0:
		return false
	var delay: Vector2 = ORDER_INTERVAL[bot_level]
	h.think = rng.randf_range(delay.x, delay.y)
	return true

func tick() -> void:
	if ended:
		return
	elapsed += DT
	_update_wells()
	for cell in occupied:
		var bin := bins[cell]
		bin.units.clear()
		bin.teams = 0
	occupied.clear()
	for h in houses:
		if h.hp <= 0:
			continue
		_economy(h)
		h.attackers = 0
		if _ready_to_plan(h):
			_bot(h)
		var healing := h.bonus(Stat.REGEN) * DT
		var max_hp := h.vitality()
		for u in h.army:
			if healing > 0 and u.hp > 0:
				u.hp = minf(max_hp, u.hp + healing)
			_index(u)
	_contacts()
	# Rotate initiative so seat zero does not consistently land the first hit.
	var first := rng.randi_range(0, houses.size() - 1)
	for i in houses.size():
		var h := houses[(i + first) % houses.size()]
		for u in h.army:
			if u.hp > 0:
				_act(u, h)
				u.travel += u.previous.distance_to(u.pos)
	for h in houses:
		for i in range(h.army.size() - 1, -1, -1):
			if h.army[i].hp <= 0:
				h.army.remove_at(i)
	ended = remaining == 1 or (not autopilot and houses[0].hp <= 0)
	if not autopilot:
		_update_incoming()

func _patrol(h: House) -> bool:
	var held := h.well_guards.size()
	if elapsed < h.next_patrol or held >= House.WELL_LIMIT or h.army.size() < 5 + 4 * held:
		return false
	var target: Field.Well
	for well in field.wells:
		if well.owner == h.id:
			continue
		if not target or well.center.distance_squared_to(h.home) < target.center.distance_squared_to(h.home):
			target = well
	if not target:
		return false
	var group: Array[Spirit] = []
	for u in h.army:
		if u.waypoints.is_empty() and h.at_home(u.pos):
			group.append(u)
			if group.size() == (3 if h.style == Style.EXPANSIONIST else 2):
				order(group, target.center, Order.ATTACK_MOVE)
				h.next_patrol = elapsed + (28 if h.style == Style.EXPANSIONIST else 40)
				return true
	return false

func _bot(h: House) -> void:
	var style := h.style
	var pressure := 0
	for rival in houses:
		if rival != h and rival.hp > 0:
			for u in rival.army:
				if u.pos.distance_squared_to(h.home) < 13 * 13:
					pressure += 1

	if pressure >= 3 and not h.defending:
		h.defending = true
		h.raid = -1
		var formation := field.formation_for(h.army)
		for u in h.army:
			if u.pos.distance_squared_to(h.home) > 10 * 10:
				_order(u, h.home + Vector2.from_angle(u.serial) * 3, Order.RETREAT, formation)
	if h.defending:
		# A lone guard at a nearby well should not keep the army home.
		if pressure == 0 or (pressure < 3 and h.since_hit >= 5):
			h.defending = false
		return

	# Easier rivals spend their whole turn on a patrol or a raid.
	var patrolled := _patrol(h)
	if elapsed < ATTACK_AFTER[bot_level] or (bot_level <= Difficulty.EASY and patrolled):
		return

	if h.raid != -1 and houses[h.raid].hp <= 0:
		h.raid = -1
	var needed := 7 if elapsed > 330 else int([9, 13, 13, 11][style])
	if h.army.size() < needed or elapsed < h.next_wave:
		return
	if h.raid < 0 or elapsed >= h.reconsider:
		h.raid = _raid_target(h)
		if h.raid < 0:
			return
		h.reconsider = elapsed + (12 if style == Style.OPPORTUNIST else 45)
	var group: Array[Spirit] = []
	var reserve := int([1, 4, 3, 2][style]) if elapsed < 330 else 1
	var sentries := h.well_guards.values().slice(0, House.WELL_LIMIT)
	for u in h.army:
		if u in sentries:
			continue
		if reserve > 0 and h.at_home(u.pos):
			reserve -= 1
		elif u.waypoints.is_empty() and u.pos.distance_to(houses[h.raid].home) > 6:
			group.append(u)
	# Late reinforcements can cancel each other out indefinitely in small waves.
	var wave := 10 + 2 * style if elapsed > 420 else 3
	if group.size() >= wave:
		order(group, houses[h.raid].home, Order.ATTACK_MOVE)
		h.next_wave = elapsed + 10

# Only score rival armies when a wave needs a new destination.
func _raid_target(h: House) -> int:
	var target := -1
	var best := INF
	for rival in houses:
		if rival == h or rival.hp <= 0:
			continue
		var score := h.home.distance_to(rival.home)
		if bot_level >= Difficulty.NORMAL:
			var guards := 0
			for u in rival.army:
				if u.pos.distance_squared_to(rival.home) < 10 * 10:
					guards += 1
			var exposure := guards * 0.65 + rival.hp * 0.013 + rival.shield * 0.014
			score += exposure * (3.0 if h.style == Style.OPPORTUNIST else 1.0)
		# Notice competing raids on the open map rather than sending
		# reinforcements into the same contested siege forever.
		if bot_level >= Difficulty.HARD and elapsed > 180:
			for crowd in houses:
				if crowd != h and crowd != rival and crowd.hp > 0:
					for spirit in crowd.army:
						if spirit.pos.distance_squared_to(rival.home) < 225:
							score += 4.0
		if score < best:
			best = score
			target = rival.id
	return target
