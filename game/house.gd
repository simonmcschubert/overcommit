class_name House
extends RefCounted

const MAX_HP := 960.0
const MAX_SHIELD := 480.0
const LIMIT := 50
const SPIRITS_PER_MINUTE := 12
const COSTS := [40, 80, 140]
const STATS := ["Attack rate", "Vitality", "Spawning", "Travel speed", "Critical hits"]
const EFFECTS := ["10% faster attacks", "15% more health", "10% faster production", "10% faster movement", "+5 points of critical chance"]

var id: int
var home: Vector2
var hp := MAX_HP
var shield := MAX_SHIELD
var since_hit := 100.0
var gold := 0.0
var base_spawn_rate := SPIRITS_PER_MINUTE
var spawn := 0.0
var rally: Vector2
var levels: Array[int] = [0, 0, 0, 0, 0]
var army: Array[Spirit] = []
var kills := 0
var attackers := 0
var think := 0.0
var raid := -1
var next_wave := 0.0
var reconsider := 0.0
var defending := false

func _init(index: int, origin: Vector2) -> void:
	id = index
	home = origin
	rally = home

func vitality() -> float:
	return 60.0 * (1.0 + 0.15 * levels[1])

func interval() -> float:
	return 60.0 / base_spawn_rate / (1.0 + 0.10 * levels[2])

func price(stat: int) -> int:
	return COSTS[levels[stat]] if levels[stat] < COSTS.size() else -1

func buy(stat: int) -> bool:
	var cost := price(stat)
	if hp <= 0 or cost < 0 or gold < cost:
		return false
	gold -= cost
	levels[stat] += 1
	if stat == 1:
		for unit in army:
			unit.hp += 9.0
	return true
