extends SceneTree

var failures := 0

func check(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1

func _init() -> void:
	_run.call_deferred()

func _run() -> void:
	_bot_count()
	_difficulty()
	_navigation()
	_economy()
	_upgrade_shortcuts()
	_commands()
	_shortcuts()
	_fight()
	_endings()
	print("Overcommit tests: %d failures" % failures)
	quit(1 if failures else 0)

func _bot_count() -> void:
	var ui := GameUI.new()
	for count in range(0, 13):
		ui.bots = count
		check(ui.bots == clampi(count, 1, 11), "Bot selection stays within 1–11")
	ui.free()

func _difficulty() -> void:
	var main := preload("res://game/main.gd").new()
	main._ready()
	main.bells.enabled = false
	main.ui.bots = 2
	check(main.ui.difficulty == Battle.Difficulty.NORMAL, "Default difficulty is Normal")
	main.ui.difficulty = -1
	check(main.ui.difficulty == Battle.Difficulty.VERY_EASY, "Minimum difficulty")
	main.ui.difficulty = 5
	check(main.ui.difficulty == Battle.Difficulty.VERY_HARD, "Maximum difficulty")
	for level in 5:
		main.ui.difficulty = level
		main.start()
		for h in main.game.houses:
			check(h.army.size() == 5 and h.army[0].hp == 60, "Equal starting spirits")
			var rate: int = 12 if h.id == 0 else [6, 9, 12, 15, 18][level]
			for i in 600:
				main.game._economy(h)
			check(h.army.size() == 5 + rate, "Base spirits per minute at difficulty %d" % level)
			check(h.buy(2) and h.interval() < 60.0 / rate, "Spawning upgrade speeds up production")
	main.free()

func _navigation() -> void:
	for seats in range(2, 13):
		var sim := Battle.new(seats, 27 + seats)
		var field := sim.field
		check(field.homes.size() == seats, "Every army needs a home")
		for h in sim.houses:
			check(h.army.size() == 5 and h.gold == 0 and h.hp == 960, "Equal starts")
			for other in sim.houses:
				if h != other:
					check(h.home.distance_to(other.home) > 18, "Spawn spacing")
		for b in field.barriers:
			var start := b.center - Vector2(b.radii.x + 1, 0)
			var end := b.center + Vector2(b.radii.x + 1, 0)
			check(not field.clear(start, end), "Blocked segment")
			var path := field.path(start, end)
			check(path.size() > 1 and path[-1] == end, "Detour reaches destination")
			for p in path:
				check(field.clear(start, p), "No waypoint crosses a barrier")
				start = p
			check(field.open_point(b.center) != b.center, "Order inside obstacle snaps to shore")
		check(field.graph.get_point_count() == field.barriers.size() * Field.SIDES, "No leaked path nodes")

func _economy() -> void:
	var sim := Battle.new(8, 781)
	var h := sim.houses[0]
	check(not h.buy(1), "No overdrafts")
	h.rally = h.home + Vector2.RIGHT * 7
	for i in 51:
		sim.tick()
	check(h.army.size() == 6 and is_equal_approx(h.gold, 5.1), "Spawning and income")
	check(h.army.back().destination.distance_to(h.rally) < 1.5, "New unit follows rally")
	h.gold = 1300
	for stat in 5:
		for i in 3:
			check(h.buy(stat), "Upgrade available")
		check(not h.buy(stat), "Upgrade level cap")
	check(h.gold == 0 and h.interval() < 5, "Upgrade prices and spawn speed")
	check(h.army[0].hp == 87, "Health reaches existing spirits")
	for i in 2000:
		sim._economy(h)
	check(h.army.size() == 50 and h.army.back().hp == 87, "Cap and new unit health")

func _upgrade_shortcuts() -> void:
	var main := preload("res://game/main.gd").new()
	main._ready()
	main.bells.enabled = false
	main.start()
	var h := main.game.houses[0]
	h.gold = 1000
	main._action("all")
	var event := InputEventKey.new()
	event.pressed = true
	event.alt_pressed = true
	for i in House.STATS.size():
		event.keycode = KEY_1 + i
		main._input(event)
		check(h.levels[i] == 1, "Alt + %d buys the matching upgrade" % (i + 1))
	check(main.board.selected == h.army, "Upgrading preserves the selected spirits")
	event.echo = true
	main._input(event)
	check(h.levels[4] == 1, "Holding a shortcut does not repeat the purchase")
	main.free()

func _commands() -> void:
	var sim := Battle.new(8, 414)
	var h := sim.houses[0]
	var u := h.army[0]
	var other := sim.houses[1]
	var enemy := other.army[0]
	enemy.pos = u.pos + Vector2.RIGHT
	enemy.hp = 5
	u.destination = h.home + Vector2(0,7)
	u.waypoints = sim.field.path(u.pos, u.destination)
	var old := u.pos
	sim.tick()
	check(h.kills == 1 and h.gold >= 2, "Kill bounty")
	for i in 5:
		sim.tick()
	check(u.pos.distance_to(u.destination) < old.distance_to(u.destination), "Resume after combat")
	enemy = other.army[0]
	enemy.pos = u.pos + Vector2.RIGHT
	var target := u.pos - Vector2.RIGHT * 6
	sim.order([u], target)
	sim.tick()
	check(u.pos.x < u.previous.x and enemy.hp == 60, "New movement disengages")
	h.rally = target
	sim.recall_all(h)
	check(h.rally == h.home and u.move_only, "Retreat overrides rally")
	for i in 60:
		sim.tick()
	check(not u.move_only and u.pos.distance_to(h.home) < 9, "Retreat reaches home")

func _shortcuts() -> void:
	var main := preload("res://game/main.gd").new()
	root.add_child(main)
	main.bells.enabled = false
	main.ui.bots = 1
	main.size = Vector2(1440, 960)
	seed(414)
	main.start()
	var h := main.game.houses[0]
	var u := h.army[0]
	var enemy := main.game.houses[1].army[0]
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_Q
	main._input(key)
	check(main.board.selected == h.army, "Q selects the entire army")

	main.board.selected.assign([u])
	h.army.resize(2)
	h.army[1].pos = h.home + Vector2.UP * 8
	u.pos = h.home.round()
	var target := u.pos + Vector2.DOWN * 7
	# Place the minimap under the headless pointer at the chosen destination.
	main.ui.minimap = Rect2(main.get_local_mouse_position() - target, Field.SIZE)
	h.rally = target
	enemy.pos = u.pos + Vector2.DOWN * 2
	key.keycode = KEY_E
	main._input(key)
	main.game.tick()
	check(u.destination.is_equal_approx(target) and u.cooldown > 0, "E attacks immediately on the way to the pointer")
	var hp := enemy.hp
	key.keycode = KEY_R
	main._input(key)
	for i in 28:
		main.game.tick()
	check(u.pos.is_equal_approx(target) and enemy.hp == hp, "R moves to the pointer without fighting")
	check(h.rally == target and h.army[1].waypoints.is_empty(), "R leaves the rally and unselected spirits alone")
	enemy.pos = target + Vector2.RIGHT * 2
	main.game.tick()
	check(u.cooldown > 0, "Spirits fight again after arriving")
	key.keycode = KEY_X
	main._input(key)
	check(h.rally == h.home, "X resets rally")
	for spirit in h.army:
		check(spirit.move_only and spirit.destination.distance_to(h.home) < 5, "X recalls everyone")

	var wheel := InputEventMouseButton.new()
	wheel.pressed = true
	var width := main.board.ground.zoom_width
	for button in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		wheel.button_index = button
		main._input(wheel)
		check(main.board.ground.zoom_width == width, "Wheel input leaves the view unchanged")
	main.free()

func _fight() -> void:
	var sim := Battle.new(8, 144)
	var h := sim.houses[0]
	var enemy := sim.houses[1]
	var ally := sim.houses[2]
	var u := h.army[0]
	u.pos = enemy.home
	sim.tick()
	check(enemy.shield == 480, "Units take priority over a base")
	sim._siege(h,enemy,480)
	check(is_equal_approx(h.gold,0.1) and enemy.hp == 960, "No shield bounty")
	sim._siege(h,enemy,240)
	check(is_equal_approx(h.gold,5.1), "Damage yields proportional credit")
	for i in 149:
		sim._economy(enemy)
	check(enemy.shield == 0, "Recharge delay")
	for i in 102:
		sim._economy(enemy)
	check(enemy.shield == 480 and enemy.hp == 720, "Only the shield recharges")
	sim._siege(ally,enemy,2000)
	check(is_equal_approx(ally.gold,15.1), "No overkill or final hit bonus")
	check(sim.remaining == 7 and enemy.army[0].hp <= 0, "Defeated faction eliminated")

func _endings() -> void:
	var sim := Battle.new(8, 1103)
	for i in range(1,8):
		sim._siege(sim.houses[0],sim.houses[i],2000)
	sim.tick()
	check(sim.ended and sim.remaining == 1, "Last sanctuary wins")
	sim = Battle.new(12, 8721)
	sim._siege(sim.houses[1],sim.houses[0],2000)
	sim.tick()
	check(sim.ended and sim.remaining == 11, "Player elimination ends the match")
