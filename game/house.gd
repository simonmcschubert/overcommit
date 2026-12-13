class_name House
extends RefCounted

const MAX_HP := 960.0
const MAX_SHIELD := 480.0
const STONE_GOLD := 30
const WELL_INCOME := [0.5, 0.4, 0.3, 0.2]
const WELL_LIMIT := len(WELL_INCOME)
const RECHARGE_DELAY := 15.0
const RECHARGE_RATE := 48.0
const HOME_RADIUS := 8.0
const SPIRITS_PER_MINUTE := 12
const ARMY_SOFT_CAP := 150
const ARMY_LIMIT := 200
const BASE_PRICE := 6
const LEVELS_PER_PRICE := 5
const BATCH := 5
enum Stat { HEALTH, SPAWN, ATTACK, DAMAGE, REGEN, CRIT }
enum Build { MANUAL, TANK, SWARM, BRAWLER, BURST, SUSTAINED, BALANCED, CUSTOM }
enum Style { AGGRESSIVE, DEFENSIVE, EXPANSIONIST, OPPORTUNIST }
const STYLES := ["Aggressive", "Defensive", "Expansionist", "Opportunist"]
const STATS := ["Health", "Spawn rate", "Attack rate", "Damage", "Regeneration", "Crit chance"]
# Regeneration is measured in HP per second. Other bonuses are fractions.
const PER_LEVEL := [0.013, 0.009, 0.010, 0.010, 0.08, 0.010]
const PRESETS := {
	Build.TANK: [Stat.HEALTH, Stat.REGEN, Stat.CRIT],
	Build.SWARM: [Stat.HEALTH, Stat.SPAWN, Stat.CRIT],
	Build.BRAWLER: [Stat.HEALTH, Stat.DAMAGE],
	Build.BURST: [Stat.DAMAGE, Stat.REGEN, Stat.CRIT],
	Build.SUSTAINED: [Stat.ATTACK, Stat.DAMAGE, Stat.REGEN],
	Build.BALANCED: [Stat.HEALTH, Stat.SPAWN, Stat.ATTACK, Stat.DAMAGE, Stat.REGEN, Stat.CRIT],
}
const FULL_VALUE_LEVELS := 60

var id: int
var home: Vector2
var hp := MAX_HP
var shield := MAX_SHIELD
var since_hit := 100.0
var gold := 0.0
var base_spawn_rate := SPIRITS_PER_MINUTE
var well_guards: Dictionary[Field.Well, Spirit] = {}
var spawn := 0.0
var land := -1 # Classic uses a fixed limit. Zero means a landless army.
var rally: Vector2
var levels: Array[int] = [0, 0, 0, 0, 0, 0]
var build := Build.MANUAL
var custom: Array[int] = []
var priorities: Array[int] = []
var one_off := -1
var army: Array[Spirit] = []
var kills := 0
var attackers := 0
var style := Style.AGGRESSIVE
var think := 0.0
var raid := -1
var next_wave := 0.0
var next_patrol := 0.0
var reconsider := 0.0
var defending := false

func _init(index: int, origin: Vector2) -> void:
	id = index
	home = origin
	rally = home

func bonus(stat: int, extra := 0) -> float:
	var rank := levels[stat] + extra
	if rank <= FULL_VALUE_LEVELS:
		return PER_LEVEL[stat] * rank
	# Later levels approach 100 levels' worth of bonuses without capping purchases.
	var excess := rank - FULL_VALUE_LEVELS
	var remaining := 100.0 - FULL_VALUE_LEVELS
	return PER_LEVEL[stat] * (FULL_VALUE_LEVELS + remaining * excess / (remaining + excess))

func vitality() -> float:
	return 60.0 * (1.0 + bonus(Stat.HEALTH))

func army_limit() -> int:
	return ARMY_LIMIT if land < 0 else roundi(100 * sqrt(land))

func spawn_multiplier() -> float:
	if land >= 0:
		var limit := army_limit()
		return clampf((limit - army.size()) / (limit * 0.25), 0.0, 1.0) if limit else 0.0
	return clampf(float(ARMY_LIMIT - army.size()) / (ARMY_LIMIT - ARMY_SOFT_CAP), 0.0, 1.0)

func interval() -> float:
	var speed := spawn_multiplier()
	if speed == 0.0:
		return INF
	var scale := sqrt(land) if land > 0 else 1.0
	return 60.0 / base_spawn_rate / (1.0 + bonus(Stat.SPAWN)) / speed / scale

func income() -> float:
	var total := 1.0
	for i in mini(well_guards.size(), WELL_LIMIT):
		total += WELL_INCOME[i]
	return total

func at_home(point: Vector2) -> bool:
	return point.distance_squared_to(home) <= HOME_RADIUS * HOME_RADIUS

func shield_status() -> String:
	if shield >= MAX_SHIELD:
		return ""
	if since_hit < RECHARGE_DELAY:
		return "Recharge in %ds" % ceili(RECHARGE_DELAY - since_hit)
	return "Full in %ds" % ceili((MAX_SHIELD - shield) / RECHARGE_RATE)

func set_build(choice: Build, picks: Array[int] = []) -> void:
	if choice == build and (choice != Build.CUSTOM or picks == custom):
		return
	if choice == Build.CUSTOM:
		if picks.is_empty():
			return
		custom = picks.duplicate()
		priorities = custom.duplicate()
	else:
		priorities.assign(PRESETS.get(choice, []))
	build = choice
	one_off = -1
	auto_buy()

func next_stat() -> int:
	if priorities.is_empty():
		return -1
	if one_off >= 0:
		return one_off
	if build == Build.CUSTOM:
		return priorities[0]
	var lowest := priorities[0]
	for stat in priorities:
		if levels[stat] < levels[lowest]:
			lowest = stat
	return lowest

func auto_buy() -> void:
	while not priorities.is_empty() and buy(next_stat()):
		if one_off >= 0:
			one_off = -1
		elif build == Build.CUSTOM:
			priorities.append(priorities.pop_front())

func total_levels() -> int:
	var total := 0
	for level in levels:
		total += level
	return total

func whole_gold() -> int:
	# Round off simulation error at whole gold boundaries.
	return floori(gold + 0.000001)

func price(stat: int, extra := 0) -> int:
	return BASE_PRICE + (levels[stat] + extra) / LEVELS_PER_PRICE

func cost(stat: int, count: int) -> int:
	var total := 0
	for i in count:
		total += price(stat, i)
	return total

func affordable(stat: int, amount: int) -> int:
	var budget := whole_gold()
	for i in amount:
		budget -= price(stat, i)
		if budget < 0:
			return i
	return amount

func buy(stat: int, amount := 1) -> bool:
	var count := affordable(stat, amount)
	if hp <= 0 or count <= 0:
		return false
	var old_health := vitality()
	gold = maxf(0.0, gold - cost(stat, count))
	levels[stat] += count
	if stat == Stat.HEALTH:
		var gained := vitality() - old_health
		for unit in army:
			if unit.hp > 0:
				unit.hp += gained
	return true
