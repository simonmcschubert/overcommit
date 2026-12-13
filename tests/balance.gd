extends SceneTree

func median(values: Array[int]) -> float:
	values.sort()
	var middle := values.size() / 2
	return (values[middle] + values[(values.size() - 1) / 2]) / 2.0

# Use actual bot decisions for every faction, including seat zero.
func _init() -> void:
	var rounds := 1
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		rounds = maxi(1, args[0].to_int())
	var areas := args.has("areas")
	var durations: Array[int] = []
	var purchases: Array[int] = []
	var at_eight_minutes: Array[int] = []
	var unfinished := 0
	for run in rounds:
		for seats: int in [8, 10, 12]:
			var map_seed := seats * 1234 + run
			var sim := Conquest.new(seats, map_seed, true) if areas else Battle.new(seats, map_seed, true)
			for i in 9000:
				sim.tick()
				if i + 1 == roundi(480 / Battle.DT):
					for h in sim.houses:
						if h.hp > 0:
							at_eight_minutes.append(h.total_levels())
				if sim.ended:
					break
			if sim.ended:
				durations.append(roundi(sim.elapsed))
				for h in sim.houses:
					if h.hp > 0:
						purchases.append(h.total_levels())
						print("Winner seat=%d levels=%d build=%s" % [h.id, h.total_levels(), h.levels])
			else:
				unfinished += 1
			print("seats=%d seed=%d duration=%ds remaining=%d" % [seats, map_seed, roundi(sim.elapsed), sim.remaining])
	if not durations.is_empty():
		print("Median completed match: %.1f s" % median(durations))
		print("Median winner upgrades: ", median(purchases))
	if not at_eight_minutes.is_empty():
		print("Median upgrades at 8 min for %d surviving armies: %.1f" % [at_eight_minutes.size(), median(at_eight_minutes)])
	print("Unfinished after 15 min: ", unfinished)
	quit()
