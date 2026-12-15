extends SceneTree

const Order = Battle.Order
const Dispatch = Battle.Dispatch
const Stat = House.Stat
const Build = House.Build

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
	await _terrain()
	await _settings()
	await _unit_types()
	_spirit_motion()
	_battle_cursor()
	_updates()
	_navigation()
	_formation()
	_contacts()
	_economy()
	_army_limits()
	_upgrade_prices()
	_wells()
	_patrol()
	_personalities()
	_dispatch()
	_dispatch_keys()
	await _command_flags()
	_auto_upgrades()
	_danger()
	_field_atlas()
	_upgrade_shortcuts()
	_builds()
	_upgraded_combat()
	_commands()
	_retreat()
	await _command_buttons()
	await _battle_layout()
	_combat_feedback()
	_auto_attack()
	_fight()
	_endings()
	failures += await preload("res://tests/areas.gd").new().run(root)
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
	main.sounds.enabled = false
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
			h.set_build(Build.MANUAL)
			check(h.army.size() == 5 and h.army[0].hp == 60, "Equal starting spirits")
			var rate: int = 12 if h.id == 0 else [4, 7, 12, 15, 18][level]
			for i in 600:
				main.game._economy(h)
			check(h.army.size() == 5 + rate, "Base spirits per minute at difficulty %d" % level)
			check(h.buy(Stat.SPAWN) and is_equal_approx(h.interval(), 60.0 / (rate * 1.009)), "Spawn bonus scales the chosen base rate")
	main.free()

	var last_start := INF
	var last_interval := INF
	for level in Battle.Difficulty.values():
		var sim := Battle.new(3, 53, false, level)
		var rival := sim.houses[1]
		var start := rival.think
		for i in ceili(start / Battle.DT):
			sim.tick()
		check(start < last_start and rival.think < last_interval, "Stronger rivals act sooner and more often")
		check(rival.army[0].waypoints.size() > 0, "The first Classic order sends a patrol")
		last_start = start
		last_interval = rival.think

		# The nearest sanctuary is intact. The farther one is almost destroyed.
		rival.style = House.Style.OPPORTUNIST
		sim.houses[0].home = rival.home + Vector2(30, 0)
		sim.houses[2].home = rival.home + Vector2(40, 0)
		sim.houses[2].shield = 0
		sim.houses[2].hp = 1
		check(sim._raid_target(rival) == (0 if level <= Battle.Difficulty.EASY else 2),
			"Only Normal and above compare defenses before raiding")

func _terrain() -> void:
	var main := preload("res://game/main.gd").new()
	var path := "user://test-terrain-%d.cfg" % OS.get_process_id()
	main.ui.settings_path = path
	root.add_child(main)
	main.sounds.enabled = false
	check(main.ui.terrain == Field.Density.MEDIUM, "New profiles start on Medium terrain")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	var last_count := 0
	for level in Field.Density.values():
		await process_frame
		var id := "less_terrain" if level == Field.Density.LOW else "more_terrain"
		check(main.ui.buttons.has(id), "Choose terrain from the main menu")
		if not main.ui.buttons.has(id):
			break
		click.position = main.ui.buttons[id].get_center()
		main._input(click)
		seed(83)
		main.start()
		var field := main.game.field
		check(field.barriers.size() > last_count, "Higher terrain adds obstacles to the same map")
		last_count = field.barriers.size()
		var rocks := field.barriers.filter(func(b): return not b.lake)
		check(rocks.size() >= 2 and rocks.size() % 2 == 0 and rocks.size() < last_count, "Every level has lakes and paired ridges")
		for i in range(1, rocks.size(), 2):
			var a: Field.Barrier = rocks[i - 1]
			var b: Field.Barrier = rocks[i]
			var axis := a.center.direction_to(b.center)
			var gap := b.center - a.center - axis * (a.radii + b.radii)
			check(is_equal_approx(gap.length(), Field.PASS_WIDTH), "Ridges leave a formation-wide gap")
			var middle := a.center + axis * a.radii + gap / 2
			var step := axis.orthogonal() * 4
			check(field.clear(middle - step, middle + step), "The pass is open to movement")
		main._action("quit")
	main.free()
	var fresh := GameUI.new()
	fresh.settings_path = path
	root.add_child(fresh)
	check(fresh.terrain == Field.Density.HIGH, "The terrain choice survives a restart")
	fresh.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _settings() -> void:
	var main := preload("res://game/main.gd").new()
	root.add_child(main)
	main.sounds.enabled = false
	var event := InputEventKey.new()
	event.pressed = true
	for menu in [GameUI.Mode.TITLE, GameUI.Mode.PAUSE, GameUI.Mode.RESULTS]:
		if menu == GameUI.Mode.PAUSE:
			main.start()
		main.ui.mode = menu
		await process_frame
		check(main.ui.buttons.has("settings"), "Each menu offers settings")
		main._action("settings")
		await process_frame
		check(main.ui.buttons.has("update"), "Settings offers the main build download")
		event.keycode = KEY_ENTER
		main._input(event)
		check(main.ui.mode == GameUI.Mode.SETTINGS, "Enter in settings keeps the game stopped")
		event.keycode = KEY_ESCAPE
		main._input(event)
		check(main.ui.mode == menu, "Escape returns to the menu that opened settings")
	main.free()

func _unit_types() -> void:
	var main := preload("res://game/main.gd").new()
	var path := "user://test-army-%d.cfg" % OS.get_process_id()
	main.ui.settings_path = path
	root.add_child(main)
	main.sounds.enabled = false
	check(main.ui.unit_type == UnitArt.Type.SUN_GATE, "A new profile starts with Sun Gate")
	check(UnitArt.from_setting("unknown") == UnitArt.Type.SUN_GATE, "Unknown unit types fall back to Sun Gate")
	main.start()
	main._action("pause")
	main._action("settings")
	await process_frame
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	var army := main.game.houses[0].army.duplicate()
	var types := ["Sun Gate", "Big Shadow", "Uprooted", "Hole Thief", "Springheel"]
	for i in types.size():
		var id := "unit_" + str(types[i])
		check(main.ui.buttons.has(id), "Settings offers " + id)
		if not main.ui.buttons.has(id):
			continue
		click.position = main.ui.buttons[id].get_center()
		main._input(click)
		check(main.board.type_for(0) == i, "Clicking %s changes the player army" % id)
		check(main.game.houses[0].army == army and main.game.elapsed == 0, "Switching keeps the paused army")
		check(main.board.type_for(1) == 1, "Switching leaves the rival unchanged")
	main.free()
	var fresh := preload("res://game/main.gd").new()
	fresh.ui.settings_path = path
	root.add_child(fresh)
	fresh.sounds.enabled = false
	fresh.start()
	check(fresh.board.type_for(0) == UnitArt.Type.SPRINGHEEL, "A new game uses the saved army")
	fresh.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func _spirit_motion() -> void:
	var atlas := Rect2(Vector2.ZERO,UnitArt.SPIRITS.get_size())
	var u := Spirit.new(1,0,Vector2.ZERO,60)
	for kind in UnitArt.NAMES.size():
		u.pos = Vector2.RIGHT * Battle.SPEED * Battle.DT
		u.travel = u.pos.x
		var start := UnitArt.pose(kind,u,1.0,0.0)
		var end := UnitArt.pose(kind,u,1.1,1.0)
		check(start != end, "A stride advances between simulation ticks")
		check(end == UnitArt.pose(kind,u,5.0,1.0), "Walking follows distance, independent of the clock")
		u.pos = Vector2.ZERO
		var idle := UnitArt.pose(kind,u,1.1,1.0)
		u.struck_at = 1.1
		var strike := UnitArt.pose(kind,u,1.1,1.0)
		check(start.position.y < idle.position.y and idle.position.y < strike.position.y,
			"Walking, idle and strike have separate poses")
		check(UnitArt.pose(kind,u,1.7,1.0).position.y == idle.position.y, "Strike returns to idle")
		u.pos = Vector2.RIGHT * Battle.SPEED * Battle.DT
		check(UnitArt.pose(kind,u,1.2,1.0) == end, "A full step resumes walking after a strike")
		for pose in [start,end,idle,strike,UnitArt.portrait(kind)]:
			check(atlas.encloses(pose), "Spirit frames stay inside the atlas")
		u.struck_at = -1.0
	for sim: Battle in [Battle.new(2,81),Conquest.new(2,81)]:
		var walker := sim.houses[0].army[0]
		if not sim.territories:
			sim.order([walker],sim.houses[1].home)
		sim.tick()
		check(walker.travel > 0 and is_equal_approx(walker.travel,walker.previous.distance_to(walker.pos)),
			"Both modes advance the stride by the actual movement")

func _battle_cursor() -> void:
	var ui := GameUI.new()
	root.add_child(ui)
	ui.mode = GameUI.Mode.PLAY
	ui._process(0)
	check(ui.mouse_default_cursor_shape == Control.CURSOR_CROSS, "Battlefield uses the battle cursor")
	ui.buttons["pause"] = Rect2(ui.get_local_mouse_position(), Vector2(10, 10))
	ui._process(0)
	check(ui.mouse_default_cursor_shape == Control.CURSOR_POINTING_HAND, "Battle buttons keep the hand")
	ui.buttons.clear()
	ui.mode = GameUI.Mode.PAUSE
	ui._process(0)
	check(ui.mouse_default_cursor_shape == Control.CURSOR_ARROW, "Pausing restores the menu cursor")
	ui.free()

func _updates() -> void:
	var path := "res://project.godot"
	var size := FileAccess.open(path, FileAccess.READ).get_length()
	var asset := {
		"name": GameUpdater.ARCHIVE, "state": "uploaded", "label": "Build 42",
		"size": size, "digest": "sha256:" + FileAccess.get_sha256(path)
	}
	var release := {"assets": [{"name": "other"}, asset]}
	var package := GameUpdater._asset(JSON.parse_string(JSON.stringify(release)))
	check(not package.is_empty() and GameUpdater._verified(path, package), "Accept the published Linux archive only when its checksum and size match")
	asset.size += 1
	check(not GameUpdater._verified(path, asset), "Reject a partial download")
	asset.size = size
	asset.digest = "sha256:" + "0".repeat(64)
	check(not GameUpdater._verified(path, asset), "Reject a changed download before installation")
	asset.digest = null
	check(GameUpdater._asset(release).is_empty(), "Ignore releases without a checksum")

func _navigation() -> void:
	for seats in range(2, 13):
		var sim := Battle.new(seats, 27 + seats)
		var field := sim.field
		check(field.homes.size() == seats, "Every army needs a home")
		check(not field.wells.is_empty(), "Every map has gold wells")
		for well in field.wells:
			for home in field.homes:
				check(well.center.distance_to(home) > Field.WELL_RADIUS + 3.4, "Wells start outside home armies")
			for i in 16:
				var edge := well.center + Vector2.from_angle(i * TAU / 16) * Field.WELL_RADIUS
				check(field.clear(well.center, edge), "Wells are clear of obstacles")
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

class CountingField extends Field:
	var additions := 0

	func _add_vertex(point: Vector2) -> int:
		additions += 1
		return super(point)

func _formation() -> void:
	var sim := Battle.new(12, 14808)
	var rng := RandomNumberGenerator.new()
	rng.seed = 14808
	var field := CountingField.new(12, rng)
	sim.field = field
	field.additions = 0
	var me := sim.houses[0]
	while me.army.size() < House.ARMY_LIMIT:
		sim._spawn(me)
	var goal := sim.houses[1].home
	for h in sim.houses:
		if h.home.distance_to(me.home) > goal.distance_to(me.home):
			goal = h.home
	sim.order(me.army, goal)
	var detours := 0
	for i in me.army.size():
		var u := me.army[i]
		var expected := sim.field.open_point(goal + Vector2.from_angle(i * 2.39996) * (0.70 * sqrt(i)))
		check(not u.waypoints.is_empty() and u.waypoints[-1] == expected, "Each spirit keeps its own formation slot")
		if u.waypoints.size() > 1:
			detours += 1
		var start := u.pos
		for point in u.waypoints:
			check(sim.field.clear(start, point), "Every leg of a shared detour clears the terrain")
			start = point
		# Consume the path as in _advance. This must not change another spirit's route.
		u.waypoints.clear()
	check(detours > 100 and field.additions < detours, "Most blocked orders skip the two A* endpoint insertions")

func _contacts() -> void:
	var sim := Battle.new(2, 414)
	var h := sim.houses[0]
	var enemy := sim.houses[1].army[0]
	var u := h.army[0]
	var edge := h.home.snapped(Vector2.ONE * Field.CELL)
	u.pos = edge - Vector2(0.2, 0)
	enemy.pos = edge + Vector2(0.2, 0)
	h.army.assign([u])
	sim.houses[1].army.assign([enemy])
	sim.tick()
	check(u.hp == 50 and enemy.hp == 50, "Opponents fight across a cell boundary")
	check(u.pos.distance_to(enemy.pos) > 0.4, "Neighbors across the boundary separate")
	for attacker in [u,enemy]:
		var pose := UnitArt.pose(0,attacker,sim.elapsed,0.5)
		check(pose.position.y >= 2*UnitArt.CELL, "Crowd separation preserves the strike pose")
	enemy.pos = sim.houses[1].home
	var before := u.pos
	sim.tick()
	check(u.pos == before, "Departed units leave no stale contact")

func _economy() -> void:
	var sim := Battle.new(8, 781)
	var h := sim.houses[0]
	check(not h.buy(1), "No overdrafts")
	h.rally = h.home + Vector2.RIGHT * 7
	for i in 51:
		sim.tick()
	check(h.army.size() == 6 and is_equal_approx(h.gold, 5.1), "Spawning and income")
	check(h.army.back().destination.distance_to(h.rally) < 1.5, "New unit follows rally")
	check(not h.army.back().retreating, "Reinforcements can fight on the way")
	h.gold = 18.5
	h.army[0].hp -= 10
	check(h.buy(Stat.HEALTH, House.BATCH), "Buy a partial batch")
	check(h.levels[Stat.HEALTH] == 3 and h.gold == 0.5, "Charge only for affordable levels")
	check(is_equal_approx(h.army[0].hp, h.vitality() - 10), "Health preserves missing hit points")
	h.gold = h.cost(Stat.SPAWN, 20)
	check(h.buy(Stat.SPAWN, 20) and h.interval() < 5, "Faster spawns")
	for i in 2500:
		sim._economy(h)
	check(h.army.size() > 50, "Spawning continues past 50 spirits")
	check(h.army.back().hp == h.vitality(), "New spirits inherit upgraded health")

	sim = Battle.new(2, 781)
	var normal := sim.houses[0]
	var fast := sim.houses[1]
	fast.set_build(Build.MANUAL)
	fast.gold = fast.cost(Stat.SPAWN, 20)
	fast.buy(Stat.SPAWN, 20)
	for i in 500:
		sim._economy(normal)
		sim._economy(fast)
	check(fast.army.size() > normal.army.size(), "Spawn upgrades add reinforcements")
	check(is_equal_approx(normal.gold, 50) and is_equal_approx(fast.gold, 50), "Production does not change income")

func _army_limits() -> void:
	var sim := Battle.new(2, 781, false, Battle.Difficulty.VERY_HARD)
	sim.houses[1].levels[Stat.SPAWN] = 20
	for h in sim.houses:
		h.set_build(Build.MANUAL)
		var full_step := Battle.DT / h.interval()
		var rates := {150: 1.0, 151: 0.98, 175: 0.5, 199: 0.02}
		for size: int in rates:
			for i in range(h.army.size(), size):
				sim._spawn(h)
			h.spawn = 0.0
			sim._economy(h)
			check(is_equal_approx(h.spawn, full_step * rates[size]), "Spawn rate at %d spirits" % size)
		h.spawn = 0.9999
		sim._economy(h)
		check(h.army.size() == 200, "The last spirit can spawn")
		sim._spawn(h)
		check(h.army.size() == 200, "No spirit can spawn above the limit")
		var progress := h.spawn
		var gold := h.gold
		for i in 100:
			sim._economy(h)
		check(h.army.size() == 200 and h.spawn == progress and h.gold > gold, "A full army pauses spawning but keeps earning gold")
		h.army.pop_back()
		sim._economy(h)
		check(is_equal_approx(h.spawn - progress, full_step * 0.02), "Spawning resumes after a loss")

func _upgrade_prices() -> void:
	var sim := Battle.new(5, 781)
	var h := sim.houses[0]
	h.gold = 24
	check(h.buy(Stat.HEALTH, 4) and h.gold == 0, "Opening levels cost six gold each")
	check(h.price(Stat.HEALTH) == 6 and h.cost(Stat.HEALTH, 5) == 34, "Level five costs six, then seven each")
	h.gold = 33.5
	check(h.affordable(Stat.HEALTH, 5) == 4 and h.affordable(Stat.SPAWN, 5) == 5, "Batch preview depends on the stat")
	check(h.buy(Stat.HEALTH, 5) and h.levels[Stat.HEALTH] == 8 and h.gold == 6.5, "Partial batch crosses a price increase")
	check(not h.buy(Stat.HEALTH) and h.gold == 6.5, "Wait for the full next price")
	check(h.buy(Stat.SPAWN) and h.gold == 0.5, "Other stats still start at six")
	h.gold = 14
	check(h.buy(Stat.HEALTH, 2) and h.gold == 0 and h.price(Stat.HEALTH) == 8, "Price rises again after ten levels")

	h.set_build(Build.CUSTOM, [Stat.HEALTH, Stat.SPAWN])
	h.gold = 7
	h.auto_buy()
	check(h.gold == 7 and h.priorities[0] == Stat.HEALTH, "Auto waits for its turn even if the other stat costs less")
	h.gold += 1
	h.auto_buy()
	check(h.levels[Stat.HEALTH] == 11 and h.gold == 0 and h.priorities[0] == Stat.SPAWN, "Auto pays the new price before alternating")

	var bot := sim.houses[1]
	bot.set_build(Build.SWARM)
	bot.gold = 90
	bot.auto_buy()
	bot.set_build(Build.TANK)
	check(bot.next_stat() == Stat.REGEN, "Tank targets regeneration after switching from Swarm")
	bot.gold = 30
	bot.auto_buy()
	check(bot.levels == [5,5,0,0,5,5] and bot.next_stat() == Stat.HEALTH,
		"Regeneration catches up before Tank resumes its listed order")
	bot.gold = 6
	bot.auto_buy()
	check(bot.levels[Stat.HEALTH] == 5 and bot.gold == 6, "Bot saves for its next health upgrade")
	bot.gold += 1
	bot.auto_buy()
	check(bot.levels[Stat.HEALTH] == 6 and bot.gold == 0, "Bot pays the same increased price")

func _builds() -> void:
	var sim := Battle.new(8, 765)
	for h in sim.houses:
		h.set_build(Build.MANUAL)
		for i in 6000:
			sim._economy(h)
			# Spend ten minutes of passive income on one, two or all six stats.
			var stat := h.id if h.id < 6 else h.total_levels() % (2 if h.id == 6 else 6)
			h.buy(stat)
		if h.id < 6:
			check(h.levels[h.id] == 54 and is_equal_approx(h.gold, 11), "Single-stat build")
			h.gold = h.cost(h.id, 46)
			h.buy(h.id, 46)
			check(h.levels[h.id] == 100, "Specialize without a level cap")
			var fresh := House.new(0, Vector2.ZERO)
			var start := fresh.bonus(h.id, 1)
			check(is_equal_approx(fresh.bonus(h.id, 60), 60 * start), "Full value for the first 60 levels")
			var next := h.bonus(h.id, 1) - h.bonus(h.id)
			check(0 < next and next < start and (h.id == Stat.REGEN or start < 0.02), "Small, diminishing gains")
		elif h.id == 6:
			check(h.levels == [34, 33, 0, 0, 0, 0] and is_equal_approx(h.gold, 6), "Dual focus")
		else:
			check(h.levels == [15, 15, 14, 14, 14, 14] and is_equal_approx(h.gold, 2), "Balanced build")
	check(sim.houses[Stat.CRIT].bonus(Stat.CRIT, 1000) < 1.0, "Critical chance stays below 100%")

func _upgraded_combat() -> void:
	var sim := Battle.new(8, 536)
	var h := sim.houses[0]
	var u := h.army[0]
	var enemy := sim.houses[1].army[0]
	for stat in [Stat.DAMAGE, Stat.ATTACK, Stat.CRIT]:
		h.gold = h.cost(stat, 100)
		h.buy(stat, 100)
	u.pos = h.home
	sim.order([u], h.home + Vector2.RIGHT * 6)
	sim._act(u, h)
	check(is_equal_approx(u.pos.distance_to(h.home), Battle.SPEED * Battle.DT), "Movement speed stays fixed")
	enemy.pos = u.pos + Vector2.RIGHT * 2
	enemy.hp = 5000
	sim._index(enemy)
	sim.order([u], h.home, Order.ATTACK_MOVE)
	var hits := 0
	var crits := 0
	for i in 200:
		var before := enemy.hp
		sim._act(u, h)
		if enemy.hp < before:
			hits += 1
			var damage := before - enemy.hp
			check(damage == 18 or damage == 36, "Damage upgrades apply before critical hits")
			if damage == 36:
				crits += 1
	check(hits > 20, "Attack speed increases sustained damage")
	check(crits > 0 and crits < hits, "Critical chance doubles some hits")

	sim = Battle.new(2, 123)
	h = sim.houses[0]
	h.levels[Stat.DAMAGE] = 20
	u = h.army[0]
	u.pos = sim.houses[1].home
	sim._act(u, h)
	check(is_equal_approx(sim.houses[1].shield, 480 - 12 * Battle.STONE_DAMAGE), "Damage applies to sanctuaries")

	sim = Battle.new(2, 123)
	h = sim.houses[0]
	h.levels[Stat.REGEN] = 20
	u = h.army[0]
	u.hp = 50
	h.army[1].hp = 59.99
	var dead := h.army[2]
	dead.hp = 0
	for i in 10:
		sim.tick()
	check(is_equal_approx(u.hp, 51.6), "Twenty levels regenerate 1.6 HP per second")
	check(h.army[1].hp == h.vitality() and dead.hp == 0, "Healing respects max HP and cannot revive spirits")

func _wells() -> void:
	var sim := Battle.new(8, 781)
	var h := sim.houses[0]
	var rival := sim.houses[1]
	var wells := sim.field.wells
	var well := wells[0]
	for house in sim.houses:
		house.think = 100
	h.army[0].pos = well.center
	h.army[1].pos = well.center + Vector2.RIGHT
	sim.tick()
	check(well.owner == h.id and is_equal_approx(h.gold, 0.15), "Two spirits earn one well bonus")
	rival.army[0].pos = well.center
	sim.tick()
	check(well.owner == Field.Well.CONTESTED and is_equal_approx(h.gold, 0.25)
		and is_equal_approx(rival.gold, 0.2), "Contested wells pay neither side")
	h.army[0].pos = h.home
	h.army[1].pos = h.home
	sim.tick()
	check(well.owner == rival.id and is_equal_approx(rival.gold, 0.35), "Control transfers on departure")
	rival.army[0].hp = 0
	sim.tick()
	check(well.owner == Field.Well.EMPTY and rival.income() == 1, "Dead spirits cannot hold a well")
	var rates := [1.5, 1.9, 2.2, 2.4, 2.4]
	for i in rates.size():
		var before := h.gold
		h.army[i].pos = wells[4 - i].center
		sim.tick()
		check(is_equal_approx(h.income(), rates[i]) and is_equal_approx(h.gold - before, rates[i] * Battle.DT),
			"Income with %d uncontested wells" % (i + 1))
	check(h.well_guards.keys().find(wells[4]) == 0, "The first captured well keeps the highest rate")
	h.army[0].pos = h.home
	sim.tick()
	check(h.well_guards.keys().find(wells[0]) == 3 and is_equal_approx(h.income(), 2.4),
		"A spare well pays when another is lost")
	h.army[1].pos = h.home
	sim.tick()
	check(is_equal_approx(h.income(), 2.2), "Three remaining wells pay the first three rates")

func _patrol() -> void:
	var sim := Battle.new(2, 781)
	var well := sim.field.wells[0]
	var a := sim.houses[0].home
	var b := sim.houses[1].home
	check(sim.field.wells.size() == 1 and is_equal_approx(a.distance_to(well.center), b.distance_to(well.center)),
		"Both duelists have equal distance to the shared ring")
	check(not sim.field.clear(a, b), "A lake splits the attack route")
	var previous := a
	var distance := 0.0
	for point in sim.field.path(a, b):
		var closest := Geometry2D.get_closest_point_to_segment(well.center, previous, point)
		check(closest.distance_to(well.center) > Battle.SIGHT, "The short shore bypasses the ring guards")
		distance += previous.distance_to(point)
		previous = point
	check(previous == b and distance < a.distance_to(well.center) + b.distance_to(well.center),
		"The direct attack takes the shorter shore")
	for i in 400:
		sim.tick()
		if well.owner == 1:
			break
	check(well.owner == 1 and sim.houses[1].income() == 1.5, "Bots take and earn from wells")

func _personalities() -> void:
	var sim := Battle.new(5, 414)
	var repeat := Battle.new(5, 414)
	var styles := {}
	for h: House in sim.houses.slice(1):
		styles[h.style] = true
		check(h.style == repeat.houses[h.id].style, "Map seed reproduces rival styles")
		check(h.build == repeat.houses[h.id].build and h.build in Battle.STYLE_BUILDS[h.style], "Bots use seeded builds for their style")
		h.gold = 6 * House.BASE_PRICE
		sim._economy(h)
		sim._bot(h)
		var patrol := h.army.filter(func(u): return not u.waypoints.is_empty())
		check(patrol.size() == (3 if h.style == House.Style.EXPANSIONIST else 2), "Expansionists send larger patrols")
		check(h.total_levels() == 6, "Each style spends the same budget")
	check(styles.size() == 4, "All four styles appear before repeating")
	var duelists := {}
	for i in 12:
		duelists[Battle.new(2, 20+i).houses[1].style] = true
	check(duelists.size() > 1, "The duel opponent varies between maps")

func _dispatch() -> void:
	var sim := Battle.new(8, 781)
	var h := sim.houses[0]
	var rings := sim.field.wells
	for well in rings.slice(0, 3):
		for i in 2:
			sim._spawn(h)
			h.army.back().pos = well.center
	sim.houses[1].army[0].pos = rings[2].center
	sim._spawn(h)
	var scout: Spirit = h.army.back()
	scout.pos = sim.houses[1].home
	sim._update_wells()
	var available := sim.forces()
	check(available.home == h.army.slice(0, 5), "Home orders leave the rings and scout alone")
	check(available.group(Dispatch.HALF).size() == 3, "Send half rounds up")
	check(available.group(Dispatch.ALL_IN) == h.army, "All in includes the guards and scout")
	check(sim.dispatch(Dispatch.ONE, rings[0].center) == 1, "Send just one spirit")
	check(sim.dispatch(Dispatch.HALF, rings[1].center) == 2, "Half uses the remaining four")
	check(sim.dispatch(Dispatch.HOME, rings[2].center) == 2, "Send the last two without waiting for movement")
	check(rings[0].contains(h.army[0].destination) and rings[1].contains(h.army[1].destination),
		"Rapid orders do not redirect departing spirits")
	check(sim.dispatch(Dispatch.ONE, scout.pos) == 0, "An empty home sends nobody")
	sim.dispatch(Dispatch.ALL_IN, scout.pos)
	check(sim.dispatch(Dispatch.REGROUP, h.home) == 9, "Regroup redirects fighters as well as home and ring reserves")
	check(scout.destination.distance_to(h.home) < 3, "Regroup redirects the scout")
	check(sim.forces().home.size() == 5 and sim.dispatch(Dispatch.ONE, scout.pos) == 1,
		"Spirits regrouping inside home can be sent again immediately")
	for well in rings.slice(0, 3):
		check(h.army.filter(func(u): return well.contains(u.destination)).size() == 1, "Keep one guard even at a contested ring")

func _auto_upgrades() -> void:
	var main := preload("res://game/main.gd").new()
	main._ready()
	main.sounds.enabled = false
	main.start()
	var h := main.game.houses[0]
	h.gold = 30
	main.game.tick()
	check(h.total_levels() == 0 and h.next_stat() == -1, "Manual purchasing by default")
	main._action("build1")
	check(h.levels == [2,0,0,0,2,1] and h.next_stat() == Stat.CRIT, "Tank spends savings and rotates evenly")
	main._action("build1")
	check(h.next_stat() == Stat.CRIT, "Reselecting the active build preserves the next purchase")
	main._action("buy3")
	h.gold = 5.9
	main.game.tick()
	check(h.levels[Stat.DAMAGE] == 1 and h.next_stat() == Stat.CRIT, "One-off resumes the same turn")
	main._action("buy2")
	main._action("buy2")
	check(h.one_off == -1, "Second click cancels the one-off")
	main._action("buy1")
	main._action("build2")
	check(h.one_off == -1 and h.priorities == [Stat.HEALTH, Stat.SPAWN, Stat.CRIT], "Switching clears a pending override")
	h.gold = 18
	main.game.tick()
	check(h.levels == [2,2,0,1,2,2], "Swarm catches up spawn rate and crit chance before buying health")
	main._action("build7")
	main._action("pick3")
	main._action("pick0")
	main._action("pick3")
	main._action("cancel_build")
	check(h.build == Build.SWARM and h.custom.is_empty(), "Cancel leaves the active cycle intact")
	main._action("build7")
	for stat in [4,2,1,0]:
		main._action("pick" + str(stat))
	h.gold = 30
	main._action("apply_build")
	check(h.build == Build.CUSTOM and h.custom == [4,2,1,0] and h.next_stat() == Stat.ATTACK, "Custom repeats the chosen order")
	main._action("build0")
	h.gold = 36
	main.game.tick()
	check(h.build == Build.MANUAL and h.whole_gold() == 36, "Manual stops spending")
	main._action("build7")
	check(main.ui.picks == [4,2,1,0], "Custom remembers the original order this match")
	main._action("cancel_build")
	main.start()
	check(main.game.houses[0].build == Build.MANUAL and main.game.houses[0].custom.is_empty(), "New match resets auto-buy")
	main.free()

func _danger() -> void:
	var sim := Battle.new(2, 414)
	var me := sim.houses[0]
	var rival := sim.houses[1]
	rival.think = 100
	sim.order(rival.army, me.home, Order.ATTACK_MOVE)
	sim.tick()
	var wave := sim.incoming[rival.id]
	check(wave.count == 5 and wave.eta > 0 and me.shield == House.MAX_SHIELD, "See the raid before the first hit")
	rival.army[0].hp = 0
	rival.army[1].pos = me.home + Vector2.RIGHT * 6
	rival.army[1].waypoints.clear()
	sim.tick()
	check(sim.incoming[rival.id].count == 4 and sim.incoming[rival.id].eta < wave.eta, "ETA and size update as a raid changes")
	sim.recall_all(rival)
	sim.tick()
	check(sim.incoming.is_empty(), "Retreat clears the warning")
	sim._siege(rival, me, 100)
	check(me.shield_status() == "Recharge in 15s", "Shield delay starts on a hit")
	for i in 160:
		sim._economy(me)
	check(me.shield_status() == "Full in 2s", "Recharging estimates time to full")
	sim._siege(rival, me, 10)
	check(me.shield_status() == "Recharge in 15s", "A fresh hit resets the delay")

func _field_atlas() -> void:
	var sim := Battle.new(3, 112)
	var home := sim.houses[0].home
	var far := sim.houses[1].army[0]
	var near := sim.houses[2].army[0]
	far.pos = home + Vector2(10, 0)
	near.pos = home + Vector2(0, 15)
	far.attacking_home = true
	near.attacking_home = true
	far.waypoints = PackedVector2Array([home + Vector2(10, 12), home])
	sim._update_incoming()
	check(sim.incoming[1].approach == far.waypoints[0], "The arrow follows the lead spirit's detour")
	check(FieldAtlas.next_raid(sim) == 2, "Time the first arrival even when another raid is closer")
	near.pos = home
	sim._update_incoming()
	check(FieldAtlas.next_raid(sim) == 1, "An ongoing siege leaves the timer for the next arrival")
	sim.recall_all(sim.houses[1])
	sim._update_incoming()
	check(FieldAtlas.next_raid(sim) == -1, "Hide the timer when no more raids are on the way")

	var ui := GameUI.new()
	var atlas := ui.atlas
	atlas.area = Rect2(26, 748, 258, 186)
	var front := atlas.area.position + Vector2(114, 100)
	atlas.markers.assign([Rect2(front - Vector2(32, 6), Vector2(20, 20)),
		Rect2(front + Vector2(-22, 21), Vector2(16, 16)), Rect2(front - Vector2(6, 6), Vector2(12, 12))])
	var box := atlas._timer_box(front)
	check(atlas.area.encloses(box) and box.get_center().distance_to(front) < 40, "Keep the countdown near the arrow")
	for marker in atlas.markers:
		check(not box.intersects(marker), "The timer leaves home, the ring and the arrow visible")
	ui.free()

func _upgrade_shortcuts() -> void:
	check(House.STATS == ["Health", "Spawn rate", "Attack rate", "Damage", "Regeneration", "Crit chance"], "Six upgrades in shortcut order")
	var main := preload("res://game/main.gd").new()
	main._ready()
	main.sounds.enabled = false
	main.start()
	var h := main.game.houses[0]
	h.gold = 1000
	var event := InputEventKey.new()
	event.pressed = true
	event.alt_pressed = true
	for i in House.STATS.size():
		event.keycode = KEY_1 + i
		main._input(event)
		check(h.levels[i] == 1, "Alt + %d buys the matching upgrade" % (i + 1))
	check(main.game.forces().home == h.army, "Upgrading never sends spirits")
	event.echo = true
	main._input(event)
	check(h.levels[Stat.CRIT] == 1, "Holding a shortcut does not repeat the purchase")
	h.gold = 31
	main._action("buy0", true)
	check(h.levels[0] == 6 and h.gold == 0, "Shift-click pays four times six plus seven")
	h.gold = 6
	event.echo = false
	event.keycode = KEY_1
	main._input(event)
	check(h.levels[0] == 6 and h.gold == 6 and main.ui.notice.contains("7 gold"), "Shortcut reports the next price")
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
	check(h.kills == 1 and is_equal_approx(h.gold, 0.1), "Kills count without paying gold")
	for i in 5:
		sim.tick()
	check(u.pos.distance_to(u.destination) < old.distance_to(u.destination), "Resume after combat")
	enemy = other.army[0]
	enemy.pos = u.pos + Vector2.RIGHT
	var target := u.pos - Vector2.RIGHT * 6
	u.cooldown = 0
	sim.order([u], target)
	sim.tick()
	check(u.cooldown > 0 and enemy.hp < 60, "New orders engage nearby enemies immediately")
	h.rally = target
	sim.recall_all(h)
	check(h.rally == h.home and u.retreating, "Retreat overrides rally")
	for i in 60:
		sim.tick()
	check(not u.retreating and u.pos.distance_to(h.home) < 9, "Retreat reaches home")

func _dispatch_keys() -> void:
	var main := preload("res://game/main.gd").new()
	root.add_child(main)
	main.ui.area_control = false
	main.sounds.enabled = false
	main.ui.bots = 1
	main.size = Vector2(1440, 960)
	seed(414)
	main.start()
	var h := main.game.houses[0]
	var key := InputEventKey.new()
	key.pressed = true
	var well := main.game.field.wells[0]
	var target := main.game.houses[1].home
	# Place the minimap under the headless pointer at the chosen destination.
	main.ui.minimap = Rect2(main.get_local_mouse_position() - target, Field.SIZE)
	h.army[3].pos = well.center
	h.army[4].pos = well.center
	key.keycode = KEY_1
	key.ctrl_pressed = true
	main._input(key)
	key.ctrl_pressed = false
	key.shift_pressed = true
	main._input(key)
	key.shift_pressed = false
	check(main.game.forces().home.size() == 3, "Old group shortcuts do not send spirits")
	for code in [KEY_1, KEY_2, KEY_3, KEY_4, KEY_R]:
		for spirit in h.army:
			spirit.destination = spirit.pos
			spirit.flag = Vector2.INF
			spirit.waypoints.clear()
		key.keycode = code
		main._input(key)
		var sent := h.army.filter(func(spirit): return spirit.destination.distance_to(target) < 3)
		var expected := {KEY_1: 1, KEY_2: 2, KEY_3: 3, KEY_4: 5, KEY_R: 4}
		check(sent.size() == expected[code], "Send at the minimap pointer with " + OS.get_keycode_string(code))
	var destination := h.army[0].destination
	var rally := well.center
	main.ui.minimap = Rect2(main.get_local_mouse_position() - rally, Field.SIZE)
	key.keycode = KEY_C
	main._input(key)
	check(h.rally.is_equal_approx(rally) and h.army[0].destination == destination, "C only changes future orders")
	main.game._spawn(h)
	var recruit: Spirit = h.army.back()
	var enemy := main.game.houses[1].army[0]
	enemy.pos = recruit.pos + Vector2.RIGHT
	main.game.tick()
	check(recruit.destination.distance_to(rally) < 1.5 and recruit.cooldown > 0, "Reinforcements fight on the way to the rally")
	key.keycode = KEY_X
	main._input(key)
	check(h.rally == h.home, "X resets rally")
	for spirit in h.army:
		check(spirit.retreating and spirit.destination.distance_to(h.home) < 5, "X recalls everyone")
	main.free()

func _command_flags() -> void:
	var main := preload("res://game/main.gd").new()
	root.add_child(main)
	main.ui.area_control = false
	main.set_process(false)
	main.sounds.enabled = false
	main.ui.bots = 9
	main.size = Vector2(1440,960)
	seed(414)
	main.start()
	await process_frame
	var ui := main.ui
	var sim := main.game
	var h := sim.houses[0]
	var ring := sim.field.wells[0].center
	var rival := sim.houses[1].home
	for i in 4:
		sim._spawn(h)
	var map := ui.minimap
	var point := func(at: Vector2):
		ui.minimap.position = main.get_local_mouse_position() - at / Field.SIZE * map.size
	var press := func(code: Key):
		var key := InputEventKey.new()
		key.pressed = true
		key.keycode = code
		main._input(key)

	point.call(ring + Vector2.RIGHT * 2)
	press.call(KEY_2)
	point.call(rival)
	press.call(KEY_1)
	var forces := sim.forces()
	check(forces.flags.size()==2 and forces.flags[ring].count()==5 and forces.home.size()==3,
		"Each destination has a flag as soon as the spirits leave")
	point.call(ring + Vector2.DOWN * 5)
	press.call(KEY_F)
	check(ui.source==ring and sim.forces().home.size()==3, "F picks a nearby flag without sending")
	point.call(rival + Vector2.RIGHT)
	press.call(KEY_2)
	forces = sim.forces()
	check(forces.flags[ring].count()==2 and forces.flags[rival].count()==4 and forces.home.size()==3,
		"Half redirects three of five in flight and merges with the other flag")
	check(ui.source==Vector2.INF, "A flag is used for one order")
	press.call(KEY_1)
	check(sim.forces().home.size()==2, "The next order comes from home")

	for u in forces.flags[ring].ready:
		u.pos = ring
		u.waypoints.clear()
	sim.houses[1].army[0].pos = ring
	sim._update_wells()
	ui.minimap = map
	main._focus(ring)
	await process_frame
	forces = sim.forces()
	check(ui.flag_boxes.has(ring) and ui.flag_at(ui.flag_boxes[ring].get_center(),forces)==ring,
		"The whole battlefield flag is a target")
	check(ui.flag_at(main.board.pos(ring),forces)==ring, "F can also target the flag pole")
	var pennant := ui.atlas.flag_boxes[ring]
	check(map.encloses(pennant) and ui.flag_at(pennant.get_center(),forces)==ring,
		"The minimap pennant itself selects the flag")
	check(ui.flag_at(ui.deck.get_center(),forces)==Vector2.INF, "F cannot select through controls")
	point.call(ring)
	press.call(KEY_F)
	point.call(rival)
	press.call(KEY_3)
	forces = sim.forces()
	check(forces.flags[ring].guarded and forces.flags[ring].ready.is_empty() and forces.flags[rival].count()==6,
		"Send all from a contested ring leaves one guard")
	var focus := main.board.ground.focus
	press.call(KEY_TAB)
	check(ui.source==rival and main.board.ground.focus==focus, "Tab skips guards and keeps the camera still")
	press.call(KEY_ESCAPE)
	check(ui.source==Vector2.INF and ui.mode==GameUI.Mode.PLAY, "Escape cancels the flag without pausing")
	var flank := h.home + Vector2(4,4)
	point.call(flank)
	press.call(KEY_TAB)
	press.call(KEY_1)
	forces = sim.forces()
	check(forces.flags.size()==3 and forces.flags[rival].count()==5 and forces.home.size()==2,
		"Tab then 1 splits a group at a nearby defensive position without a click")
	ui.minimap = map
	await process_frame
	h.rally = rival
	main._command(map.position + h.home / Field.SIZE * map.size,"C")
	check(h.rally==h.home, "A nearby flag cannot intercept a rally reset on the minimap home marker")
	point.call(flank)
	press.call(KEY_TAB)
	var first := ui.source
	press.call(KEY_TAB)
	check(first!=ui.source and ui.source!=ring, "Tab cycles between ready groups")
	for u in forces.flags[ui.source].ready:
		u.hp = 0
	press.call(KEY_3)
	check(sim.forces().home.size()==2 and ui.notice.contains("No spirits ready"),
		"A lost flag never falls back to sending the home defenders")
	point.call(ring)
	press.call(KEY_C)
	sim._spawn(h)
	check(sim.forces().flags[ring].count()==2, "Reinforcements join their rally flag")
	press.call(KEY_F)
	press.call(KEY_X)
	check(ui.source==Vector2.INF and sim.forces().flags.is_empty(), "Retreat clears all command flags")
	main.free()

func _command_buttons() -> void:
	var main := preload("res://game/main.gd").new()
	root.add_child(main)
	main.ui.area_control = false
	main.sounds.enabled = false
	main.ui.bots = 1
	main.size = Vector2(1440, 960)
	seed(414)
	main.start()
	await process_frame
	var ui := main.ui
	var h := main.game.houses[0]
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	for id in ["1", "2", "3", "4", "R", "C", "X"]:
		check(ui.buttons.has(id), "Order button for " + id)
	click.position = ui.buttons["1"].get_center()
	main._input(click)
	check(ui.pending == "1" and main.game.forces().home.size() == 5, "A button waits for a destination")
	click.position = ui.minimap.get_center()
	click.button_index = MOUSE_BUTTON_RIGHT
	main._input(click)
	check(ui.pending == "1" and main.game.forces().home.size() == 5, "Right click does nothing")
	click.button_index = MOUSE_BUTTON_LEFT
	main._input(click)
	var at := main.game.field.open_point(Field.SIZE / 2)
	check(not main.panning and ui.pending == "" and h.army[0].destination.is_equal_approx(at),
		"Left click on the minimap sends once without panning")
	main._input(click)
	check(main.panning and main.game.forces().home.size() == 4, "The next minimap click pans again")
	click.pressed = false
	main._input(click)
	click.pressed = true
	click.position = ui.buttons["R"].get_center()
	main._input(click)
	click.position = main.size / 2
	main._input(click)
	check(ui.pending == "" and main.game.forces().home.is_empty(), "Regroup works on the battlefield")
	click.position = ui.buttons["C"].get_center()
	main._input(click)
	var cancel := InputEventKey.new()
	cancel.pressed = true
	cancel.keycode = KEY_ESCAPE
	main._input(cancel)
	check(ui.pending == "" and ui.mode == GameUI.Mode.PLAY, "Escape cancels targeting")
	main._input(click)
	click.position = ui.minimap.get_center()
	main._input(click)
	check(h.rally.is_equal_approx(at), "Rally button sets a destination")
	click.position = ui.buttons["X"].get_center()
	main._input(click)
	check(h.rally == h.home and h.army[0].retreating and ui.pending == "", "Retreat button acts immediately")
	var width := main.board.ground.zoom_width
	for button in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		click.button_index = button
		main._input(click)
		check(main.board.ground.zoom_width == width, "Wheel input leaves the view unchanged")
	main.free()

func _battle_layout() -> void:
	var terrain := Terrain.new()
	terrain.view(Field.SIZE/2,58,Vector2(1260,840))
	var small := terrain.size
	terrain.view(Field.SIZE/2,58,Vector2(1920,1080))
	check(terrain.size.x > small.x and terrain.region(Vector2(1920,1080)).size.x >= 1920,
		"A full HD window gets a sharper terrain bake")
	terrain.view(Field.SIZE/2,58,Vector2(1260,840))
	check(terrain.size == small, "The terrain allocation follows the window back down")
	terrain.free()
	var main := preload("res://game/main.gd").new()
	root.add_child(main)
	main.ui.area_control = false
	main.set_process(false)
	main.sounds.enabled = false
	main.ui.bots = 11
	main.start()
	var ui: GameUI = main.ui
	var h: House = main.game.houses[0]
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	for extent: Vector2 in [Vector2(1440,960),Vector2(1920,960)]:
		main.size = extent
		await process_frame
		var actions := ui.buttons.keys()
		check(actions.size() == 24, "All commands and purchases stay one click away")
		check(ui.deck.position.y >= extent.y*0.83, "Commands leave the upper 83% free")
		check(ui.minimap.size == Vector2(248,182), "Compact controls preserve minimap precision")
		var badge := Rect2(ui.deck.position+Vector2(60,-34),Vector2(120,30))
		check(ui._label_opacity(badge)==0, "A world label cannot touch a panel")
		badge.position.y -= 10
		check(is_equal_approx(ui._label_opacity(badge),0.5), "Labels fade at the panel edge")
		badge.position.y -= 10
		check(ui._label_opacity(badge)==1, "Labels away from panels stay clear")
		for id in actions:
			var box: Rect2 = ui.buttons[id]
			check(Rect2(Vector2.ZERO,extent).encloses(box), "Visible battle button " + id)
			check(not ui.can_target(box.get_center()), "Cannot send through " + id)
			for other in actions:
				if id < other:
					check(not box.intersects(ui.buttons[other]), "Separate targets for %s and %s" % [id,other])
		check(ui.can_target(ui.minimap.get_center()), "Minimap remains a valid target")
		check(ui.can_target(extent/2), "The center remains playable")
		var ground := main.board.ground
		for center in [Vector2.ZERO,Field.SIZE/2,Field.SIZE]:
			main._focus(center)
			var sample := ground.region(extent)
			check(Rect2(Vector2.ZERO,ground.size).grow(0.01).encloses(sample), "Panning stays on the terrain texture")
			var point := ground.focus + Vector2(3,4)
			var pixel := main.board.pos(point)
			check(ground.pick(pixel,extent).distance_to(point)<0.01, "Panning keeps the command target under the cursor")
			var baked := sample.position + pixel/extent*sample.size
			var offset := point-Field.SIZE/2
			offset.y = offset.y*Terrain.TILT - main.game.field.altitude(point)*cos(Terrain.ANGLE)
			var expected := Vector2(ground.size)/2 + offset*ground.size.x/Terrain.MAP_WIDTH
			check(baked.distance_to(expected)<0.01, "Sprites stay registered with the baked ground")
	click.position = ui.buttons["2"].get_center()
	main._input(click)
	click.position = ui.deck.position+Vector2(30,18)
	main._input(click)
	check(ui.pending == "2" and main.game.forces().home.size()==5, "Panel gaps cannot consume an order")
	click.position = ui.buttons["help"].get_center()
	main._input(click)
	await process_frame
	check(ui.guide == 1 and ui.pending == "", "Controls opens directly on the command reference")
	click.position = ui.buttons["guide2"].get_center()
	main._input(click)
	check(ui.guide == 2, "Read the economy guide without unpausing")
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_RIGHT
	main._input(key)
	check(ui.guide == 0, "Arrow keys wrap around the guide")
	key.keycode = KEY_TAB
	key.shift_pressed = true
	main._input(key)
	check(ui.guide == 2 and ui.mode == GameUI.Mode.HELP, "Shift+Tab goes back without unpausing")
	main._action("back")
	await process_frame
	h.gold = 30
	click.position = ui.buttons["buy2"].get_center()
	click.shift_pressed = true
	main._input(click)
	check(h.levels[2]==5 and h.whole_gold()==0, "Shift buys five from the attack card")
	main._warning()
	main._action("C")
	check(ui.danger_until > main.game.elapsed, "Targeting does not dismiss an attack warning")
	var target := ui.minimap.position + main.game.houses[1].home / Field.SIZE * ui.minimap.size
	main._command(target,"3")
	check(ui.notice.contains("5 sent"), "Sending through the minimap confirms the count")
	check(main.board.order_at.distance_to(main.game.houses[1].home)<0.001 and main.board.order_time==main.game.elapsed,
		"The minimap and battlefield mark the same successful order")
	main._command(target,"3")
	check(ui.notice.contains("No spirits available") and main.board.order_time<0,
		"A failed dispatch explains the empty garrison and clears the old marker")
	main.start()
	check(ui.danger_until==0 and ui.notice.is_empty(), "A new battle clears warnings and order feedback")
	var house := main.game.houses[0]
	var base := house.home
	check(main.board._density(base)==0, "Small formations keep their normal scale")
	while house.army.size() < House.ARMY_LIMIT:
		main.game._spawn(house)
	main.game.tick()
	main.board.refresh(0.5)
	check(main.board._density(base)>0, "Crowded ranks leave space around the sanctuary")
	check(main.game.forces().home.size()==House.ARMY_LIMIT, "Every guard remains available")
	for rival in main.game.houses.slice(1):
		main.game.order(rival.army,base)
	main.game._update_incoming()
	await process_frame
	var compact: Rect2 = ui.buttons["raids"]
	check(main.game.incoming.size()==11 and compact.size.y < 200, "Eleven raids fit a short summary")
	main._action("1")
	click.position = compact.end-Vector2(45,24)
	main._input(click)
	await process_frame
	var expanded: Rect2 = ui.buttons["raids"]
	check(expanded.size.y >= compact.size.y+8*32 and ui.pending=="1",
		"Expanding the full raid list preserves targeting")
	var last := expanded.end-Vector2(30,18)
	check(not ui.can_target(last), "Expanded raids block accidental orders")
	click.position = last
	main._input(click)
	await process_frame
	check(ui.buttons["raids"]==compact and ui.can_target(last), "Collapsing returns field space")
	click.position = compact.get_center()
	main._input(click)
	for id in range(5,12):
		main.game.incoming.erase(id)
	await process_frame
	check(not ui.raids_expanded and "raids" not in ui.buttons, "A shorter raid list resets expansion")
	main.free()

func _combat_feedback() -> void:
	var sim := Battle.new(2,781)
	var board := Battlefield.new()
	root.add_child(board)
	board.start(sim)
	board.refresh(0.0)
	board.banner_space[0] = Vector2.ONE
	var well := sim.field.wells[0]
	var guard := sim.houses[0].army[0]
	var foe := sim.houses[1].army[0]
	guard.pos = well.center
	sim._update_wells()
	foe.pos = guard.pos + Vector2.RIGHT
	sim._index(foe)
	sim._act(guard,sim.houses[0])
	sim.elapsed += 2*Battle.DT
	board.refresh(0.5)
	check(foe in board.hurt and foe.hp>0 and board.hurt[foe] > sim.elapsed,
		"A hit on a surviving target starts on the first frame after a hitch")
	check(board.banner_space[0].x==1 and board.banner_space[0].y>0,
		"A two-tick delay keeps the banner in motion")
	sim.elapsed += Battle.DT
	board.refresh(0.5)
	check(foe not in board.hurt, "The impact flash clears by the next tick")
	guard.cooldown = 0
	foe.hp = 1
	sim._act(guard,sim.houses[0])
	board.refresh(0.5)
	check(well in board.captures and board.strikes.size()==1 and foe in board.hurt and foe.hp==0,
		"A capture and a lethal hit trigger separate visual cues")
	sim.elapsed += 1
	sim._update_wells()
	board.refresh(0.5)
	check(board.captures.is_empty() and board.strikes.is_empty() and board.hurt.is_empty(),
		"Effects expire and a held ring does not replay its capture")
	var challenger := sim.houses[1].army[1]
	challenger.pos = well.center
	sim._index(challenger)
	guard.pos = well.center+Vector2.DOWN*3
	sim._index(guard)
	var ring := board.rings[well]
	for occupant in [Field.Well.CONTESTED,guard.team,challenger.team]:
		sim.elapsed += Battle.DT
		sim._update_wells()
		board.refresh(0.5)
		check(well.owner==occupant and (well in board.captures)==(occupant==challenger.team),
			"Only a new owner pulses after a contest")
		if occupant == Field.Well.CONTESTED:
			check(ring.counts=={0:1,1:1} and ring.side==Vector2.UP,
				"Contested counts include living spirits only and clear the lower fight")
			challenger.pos = sim.houses[1].home
		else:
			check(ring.counts.is_empty() and ring.side==Vector2.UP,
				"The income label stays clear when the fight resolves")
			guard.pos = sim.houses[0].home
			challenger.pos = well.center
	guard.pos = well.center+Vector2.UP*3
	sim.elapsed += Battle.DT
	board.refresh(0.5)
	check(ring.side==Vector2.LEFT, "A fight across both edges moves the label beside the ring")
	board.free()

func _retreat() -> void:
	var sim := Battle.new(8, 144)
	var h := sim.houses[0]
	var other := sim.houses[1]
	var u := h.army[0]
	var enemy := other.army[0]
	u.pos = other.home - Vector2.RIGHT * 8
	enemy.pos = other.home + Vector2.RIGHT
	sim._index(enemy)
	var target := other.home + Vector2.RIGHT * 3
	sim.order([u], target)
	sim._order(u, target, Order.RETREAT)
	for i in 44:
		sim._act(u, h)
	check(u.pos == target and not u.retreating, "Retreat lasts until arrival")
	check(enemy.hp == 60 and other.shield == House.MAX_SHIELD, "Bypass both bases and enemies")
	sim._act(u, h)
	check(enemy.hp == 50, "Guard on arrival")
	u.cooldown = 0
	u.chase_delay = 1.5
	sim._act(u, h)
	check(enemy.hp == 40, "Chase limit never prevents an in-range strike")

	var barrier := sim.field.barriers[0]
	var offset := Vector2.RIGHT * (barrier.radii.x + 1)
	u.pos = barrier.center - offset
	sim._order(u, barrier.center + offset, Order.RETREAT)
	check(u.waypoints.size() > 1, "Retreat detour")
	for i in 150:
		if u.waypoints.is_empty():
			break
		check(u.retreating, "Keep retreating across waypoints")
		sim._act(u, h)
	check(u.pos == u.destination and not u.retreating, "Finish detour")

func _auto_attack() -> void:
	var sim := Battle.new(2, 781)
	var h := sim.houses[0]
	var rival := sim.houses[1]
	h.army.resize(1)
	rival.army.resize(1)
	var u := h.army[0]
	var enemy := rival.army[0]
	var well := sim.field.wells[0]
	u.pos = well.center - Vector2.RIGHT * 3.4
	enemy.pos = well.center + Vector2.RIGHT * 3.4
	sim.tick()
	check(well.owner == Field.Well.CONTESTED and u.pos.x > u.previous.x and enemy.pos.x < enemy.previous.x,
		"Idle guards close on each other across a contested ring")
	for i in 10:
		sim.tick()
	check(u.hp == 50 and enemy.hp == 50, "Both guards strike after closing to melee range")

	# Hold the targets still so the attacker must cover the whole distance.
	sim = Battle.new(2, 781)
	h = sim.houses[0]
	u = h.army[0]
	u.pos = Vector2(16.5, 2)
	sim.order([u], u.pos + Vector2.LEFT * 12, Order.ATTACK_MOVE)
	enemy = sim.houses[1].army[0]
	enemy.pos = u.pos + Vector2.RIGHT * 8.25
	enemy.hp = 10
	var next := sim.houses[1].army[1]
	next.pos = enemy.pos + Vector2.RIGHT * 1.25
	sim._index(enemy)
	sim._index(next)
	for i in 35:
		sim._act(u, h)
	check(enemy.hp == 0 and next.hp == 50, "Attack-move engages at the limit and continues to the next enemy")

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
	check(is_equal_approx(h.gold,7.6), "A quarter of the stone earns 7.5 gold")
	for i in 149:
		sim._economy(enemy)
	check(enemy.shield == 0, "Recharge delay")
	for i in 102:
		sim._economy(enemy)
	check(enemy.shield == 480 and enemy.hp == 720, "Only the shield recharges")
	sim._siege(ally,enemy,2000)
	check(is_equal_approx(ally.gold,22.6), "The remaining stone earns 22.5 gold with no overkill or final hit bonus")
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
