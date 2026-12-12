extends SceneTree

# Use actual bot decisions for every faction, including seat zero.
func _init() -> void:
	var rounds := 1
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		rounds = maxi(1, args[0].to_int())
	var durations: Array[int] = []
	var unfinished := 0
	for run in rounds:
		for seats: int in [8, 10, 12]:
			var map_seed := seats * 1234 + run
			var sim := Battle.new(seats, map_seed, true)
			for i in 9000:
				sim.tick()
				if sim.ended:
					break
			if sim.ended:
				durations.append(roundi(sim.elapsed))
			else:
				unfinished += 1
			print("seats=%d seed=%d duration=%ds remaining=%d" % [seats, map_seed, roundi(sim.elapsed), sim.remaining])
	durations.sort()
	if not durations.is_empty():
		print("Median completed match %d s" % durations[durations.size()/2])
	print("Unfinished after 15 min: ", unfinished)
	quit()
