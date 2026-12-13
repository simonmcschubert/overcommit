extends RefCounted

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1

func run(root: Window) -> int:
	_maps()
	_rival_orders()
	_very_easy()
	_orders()
	_capture()
	_growth()
	_elimination()
	await _controls(root)
	return failures

func _maps() -> void:
	for players in range(2,13):
		for level in Field.Density.values():
			var sim := Conquest.new(players,114+players,true,Battle.Difficulty.NORMAL,level)
			var map := sim.territories
			check(map.areas.size() == maxi(12,4*players), "Map scales with players")
			check(sim.field.wells.is_empty() and sim.field.barriers.is_empty(), "No Classic targets")
			for h in sim.houses:
				var home := map.areas[map.starts[h.id]]
				check(home.owner == h.id and home.count(h.id) == 5, "One starting area per player")
			for a in map.areas:
				check(map.nearest(a.center)==a.id and not a.distance.has(-1), "Every area is reachable")
				for id in a.neighbors:
					var edge := a.neighbors[id]
					var b := map.areas[id]
					check(b.neighbors.get(a.id)==edge and edge.kind==Territories.Border.Kind.OPEN,
						"Every passable border goes both ways")
					check(map.nearest(edge.center().move_toward(a.center,0.01))==a.id,
						"The crossing actually touches both areas")
				var route := map.route(a.id,map.starts[0],0)
				check(route.size()==a.distance[map.starts[0]], "Use the fewest crossings")
			for i in 60:
				sim.tick()
			check(sim.houses[0].army.any(func(u: Spirit): return u.area != map.starts[0] or u.goal != u.area),
				"Rivals start expanding")
	var map := Conquest.new(10,89).territories
	for start in map.areas:
		for end in map.areas:
			if start.distance[end.id] != 2:
				continue
			var options := start.neighbors.keys().filter(func(i): return i in end.neighbors)
			if options.size() < 2:
				continue
			for i in options:
				map.areas[i].owner = -1
			for i in options:
				map.areas[i].owner = 0
				check(map.route(start.id,end.id,0)[0] == i, "Prefer a friendly route on equal hops")
				map.areas[i].owner = -1
			return
	check(false,"Need a tie between two routes")

func _rival_orders() -> void:
	for level in Battle.Difficulty.values():
		var sim := Conquest.new(2, 88, false, level)
		var rival := sim.houses[1]
		# One defended target and eleven occupied sources, with no neutral land.
		for a in sim.territories.areas:
			if a.owner < 0:
				a.owner = rival.id
				rival.land += 1
				sim._spawn(rival, a.id)
		var opening: int = [90, 60, 30, 0, 0][level]
		if opening:
			sim.elapsed = opening - Battle.DT
			sim._plan(rival)
			check(rival.army.all(func(u): return u.goal == u.area), "Wait when no neutral targets remain")
		sim.elapsed = opening
		rival.next_wave = 0
		sim._plan(rival)
		var sent := 0
		for a in sim.territories.areas:
			if a.owner == rival.id and a.stationed(rival.id) == 0:
				sent += 1
		check(sent == [1, 2, 3, 5, 8][level], "Limit the number of sources ordered in one decision")

func _very_easy() -> void:
	# A beginner uses only R every ten seconds and leaves upgrades on Manual.
	for map_seed in [2004, 2011]:
		var sim := Conquest.new(10, map_seed, false, Battle.Difficulty.VERY_EASY)
		var map := sim.territories
		var target := map.starts[0]
		for i in 1200:
			if i > 0 and i % 100 == 0:
				if map.areas[target].owner == 0:
					var from := map.areas[target].center
					var nearest := INF
					for a in map.areas:
						if a.owner > 0 and from.distance_to(a.center) < nearest:
							nearest = from.distance_to(a.center)
							target = a.id
				sim.send(target, true)
			sim.tick()
			if sim.ended:
				break
		check(sim.houses[0].land > 0, "Simple attacks survive the Very Easy opening on map %d" % map_seed)

func _orders() -> void:
	var sim := Conquest.new(2,83)
	var map := sim.territories
	var home := map.areas[map.starts[0]]
	var me := sim.houses[0]
	sim.houses[1].think = INF
	var goal := home.distance.find(2)
	sim.toggle_source(home.id)
	check(sim.send(goal,false)==5 and sim.selected.is_empty(), "Send the five stationed units and clear selection")
	var first := map.areas[me.army[0].route[0]]
	var split := false
	var paused := false
	for i in 350:
		sim.tick()
		if first.progress>0:
			paused = true
			split = split or home.count(0)>0
			check(map.areas[goal].count(0)==0, "Finish capture before continuing")
		if map.areas[goal].owner == 0:
			break
	check(split and paused and first.owner==0 and me.land==3, "Cross individually and capture consecutive areas")
	check(home.owner==0 and home.count(0)>0, "New recruits stay at the source without a guard")
	var traveler := me.army[0]
	sim.send(home.id,true)
	for i in 250:
		sim.tick()
		if traveler.area==first.id:
			break
	check(traveler.area == first.id and traveler.goal == home.id, "A long order passes through a friendly area")
	first.spawn = 1.0
	sim.tick()
	var guard: Spirit = me.army.back()
	sim.toggle_source(first.id)
	sim.toggle_source(home.id)
	var count := sim.ready_count()
	check(count>=2 and sim.send(goal,false)==count and sim.selected.is_empty(), "Multi-area orders use stationed counts")
	check(guard.goal==goal and traveler.goal==home.id, "E leaves passing units on their route")
	check(sim.send(goal,true)==me.army.size() and traveler.goal==goal, "R includes passing units")

func _capture() -> void:
	var sim := Conquest.new(3,41)
	var map := sim.territories
	var home := map.areas[map.starts[0]]
	var enemy := sim.houses[1]
	var third := sim.houses[2]
	var me := sim.houses[0]
	enemy.think = INF
	third.think = INF
	for u in me.army:
		sim._leave(u)
	me.army.clear()
	var attacker := enemy.army[0]
	sim._leave(attacker)
	home.enter(attacker)
	attacker.pos = home.center
	attacker.goal = home.id
	for i in 20:
		sim.tick()
	check(home.owner==0 and is_equal_approx(home.progress,2.0), "An empty area keeps producing until capture")
	home.spawn = 0.99
	sim.tick()
	var defender := me.army[0]
	check(is_equal_approx(home.progress,2.0) and home.count(0)==1, "A last-second defender pauses capture")
	sim.toggle_source(home.id)
	sim.send(map.starts[2],false)
	sim.send(map.starts[1],true)
	attacker.pos = home.center.lerp(home.polygon[0],0.85)
	defender.pos = home.center.lerp(home.polygon[home.polygon.size()/2],0.85)
	var gap := attacker.pos.distance_to(defender.pos)
	sim.tick()
	check(gap>Battle.SIGHT and attacker.pos.distance_to(defender.pos)<gap and defender.area==home.id,
		"Even distant opponents engage before following a new order")
	check(defender.goal==map.starts[1],"The latest order wins")
	defender.hp = 0
	for i in 10:
		sim.tick()
	check(home.owner==1 and home.spawn==0 and home.progress==0, "Remaining second finishes capture and resets recruitment")
	check(me.land==0 and me.hp==0 and sim.ended,"A player without land or troops is out")
	var neutral := map.areas.filter(func(a): return a.owner<0)[0] as Territories.Area
	sim._leave(attacker)
	neutral.enter(attacker)
	sim._capture(neutral)
	sim._leave(attacker)
	sim._leave(third.army[0])
	neutral.enter(third.army[0])
	sim._capture(neutral)
	check(neutral.claimant==2 and neutral.progress==Battle.DT, "A new attacker earns its own capture progress")

func _growth() -> void:
	var sim := Conquest.new(2,71)
	var h := sim.houses[0]
	var a := sim.territories.areas[sim.territories.starts[0]]
	for land in [1,4,16]:
		h.land = land
		check(h.army_limit()==roundi(100*sqrt(land)) and is_equal_approx(60/h.interval(),12*sqrt(land)),
			"Production and army limit follow square root of land")
		check(h.income()==1.0,"Income stays fixed")
	a.spawn = 0.8
	h.land = 4
	sim._recruit(a)
	check(is_equal_approx(a.spawn,0.81), "Keep local progress and use the new rate")
	h.gold = 6
	check(h.buy(House.Stat.SPAWN) and h.interval()<2.5,"Spawn upgrade applies to the whole army")
	while h.army.size()<175:
		sim._spawn(h,a.id)
	check(is_equal_approx(h.spawn_multiplier(),0.5),"Slow down over the last quarter")
	h.land = 1
	sim._recruit(a)
	check(h.army.size()==175 and h.spawn_multiplier()==0 and is_equal_approx(a.spawn,0.81),
		"Over the new limit, keep survivors and pause local timers")

func _elimination() -> void:
	var sim := Conquest.new(2,2)
	var map := sim.territories
	var me := sim.houses[0]
	var other := sim.houses[1]
	other.think = INF
	var home := map.areas[map.starts[0]]
	home.owner = 1
	me.land = 0
	other.land = 2
	sim.tick()
	check(not sim.ended and me.hp>0 and me.spawn_multiplier()==0, "A landless army can still fight")
	for i in 29:
		sim.tick()
	check(home.owner==0 and me.land==1, "Survivors can reclaim land")
	for u in other.army:
		u.hp = 0
	other.land = 0
	map.areas[map.starts[1]].owner = 0
	sim.tick()
	check(sim.ended and sim.remaining==1 and map.areas.all(func(a): return a.owner==0),
		"Last army inherits neutral land")

func _controls(root: Window) -> void:
	var main := preload("res://game/main.gd").new()
	var path := "user://test-areas-%d.cfg" % OS.get_process_id()
	main.ui.settings_path = path
	root.add_child(main)
	main.size = Vector2(1440,960)
	main.set_process(false)
	main.sounds.enabled = false
	await root.get_tree().process_frame
	check(not main.ui.area_control and main.ui.buttons.has("areas"), "Classic default with an Area Control switch")
	main._action("areas")
	main.start()
	await root.get_tree().process_frame
	var sim := main.game as Conquest
	var home := sim.houses[0].home
	var key := InputEventKey.new()
	key.pressed = true
	main.ui.minimap = Rect2(main.get_local_mouse_position()-home,Field.SIZE)
	for code in [KEY_Q,KEY_Q,KEY_Q,KEY_C,KEY_X,KEY_1,KEY_F,KEY_TAB]:
		key.keycode = code
		main._input(key)
	check(sim.ready_count()==5 and sim.houses[0].army[0].goal==sim.territories.starts[0] and main.ui.notice.is_empty(),
		"Q toggles selection, reserved and classic keys do nothing")
	var target := Field.SIZE/2
	main.ui.minimap.position = main.get_local_mouse_position()-target
	key.keycode = KEY_SPACE
	main._input(key)
	check(main.board.ground.focus.is_equal_approx(target), "Space jumps via minimap")
	key.keycode = KEY_E
	main._input(key)
	check(sim.selected.is_empty() and sim.houses[0].army[0].goal==sim.territories.nearest(target),
		"E targets the minimap pointer")
	main._command(main.size/2+Vector2(350,0),"R")
	check(sim.houses[0].army[0].goal==sim.territories.nearest(main.board.ground.pick(main.size/2+Vector2(350,0),main.size)),
		"R targets the battlefield")
	main.free()
	var fresh := GameUI.new()
	fresh.settings_path = path
	root.add_child(fresh)
	check(fresh.area_control,"Remember the selected mode")
	fresh.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
