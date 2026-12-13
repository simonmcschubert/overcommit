extends Control

const Mode = GameUI.Mode
var ui := GameUI.new()
var sounds := Sounds.new()
var board: Battlefield
var game: Battle
var remainder := 0.0
var panning := false

func _ready() -> void:
	add_child(ui)
	add_child(sounds)
	sounds.enabled = ui.sound
	if ui.profile.get_value("settings", "fullscreen", false):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

func start() -> void:
	_clear()
	if ui.area_control:
		game = Conquest.new(ui.bots + 1, randi(), false, ui.difficulty, ui.terrain)
	else:
		game = Battle.new(ui.bots + 1, randi(), false, ui.difficulty, ui.terrain)
	board = Battlefield.new()
	add_child(board)
	move_child(board, 0)
	board.unit_type = ui.unit_type
	board.start(game)
	ui.board = board
	ui.game = game
	ui.mode = Mode.PLAY
	ui.notice = ""
	ui.expires = 0.0
	game.fallen.connect(_fallen)
	game.warning.connect(_warning)
	game.struck.connect(_sound_hit)
	sounds.play(220)

func _warning() -> void:
	ui.danger_until = game.elapsed + 4.0
	sounds.play(147,-7)

func _fallen(team: int) -> void:
	ui.flash(("Army %d eliminated" if game is Conquest else "Sanctuary %d has fallen") % (team + 1))
	sounds.play(120 + 13 * team)

func _sound_hit(at: Vector2, _to: Vector2, _team: int, critical: bool) -> void:
	if Rect2(Vector2.ZERO, size).has_point(board.pos(at)):
		sounds.play(880 if critical else 660,-22,true)

func _clear() -> void:
	if board:
		board.queue_free()
	board = null
	game = null
	ui.board = null
	ui.game = null
	ui.danger_until = 0.0
	ui.raids_expanded = false
	ui.pending = ""
	panning = false
	remainder = 0.0

func _process(delta: float) -> void:
	if ui.mode != Mode.PLAY:
		return
	var pan := Vector2(int(Input.is_key_pressed(KEY_D)) - int(Input.is_key_pressed(KEY_A)),
		int(Input.is_key_pressed(KEY_S)) - int(Input.is_key_pressed(KEY_W)))
	var camera := board.ground
	camera.view(camera.focus + pan.normalized() * delta * camera.zoom_width * 0.72, camera.zoom_width, size)
	remainder += minf(delta, 0.5)
	while remainder >= Battle.DT:
		remainder -= Battle.DT
		game.tick()
		if game.ended:
			ui.pending = ""
			ui.finish()
			break
	board.refresh(remainder / Battle.DT)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		_key(event)
	elif event is InputEventMouseButton:
		_mouse(event)
	elif event is InputEventMouseMotion and panning and ui.mode == Mode.PLAY:
		_focus(_map_point(event.position))

func _key(event: InputEventKey) -> void:
	var key := event.keycode
	if key == KEY_F11:
		_action("fullscreen")
	elif key == KEY_ESCAPE:
		match ui.mode:
			Mode.PLAY:
				if ui.pending != "" or ui.source != Vector2.INF:
					ui.pending = ""
					ui.source = Vector2.INF
					ui.flash("Sending from home", 1.0)
				else:
					_action("pause")
			Mode.CUSTOM: _action("cancel_build")
			Mode.PAUSE: _action("primary")
			Mode.HELP, Mode.SETTINGS: _action("back")
			Mode.RESULTS: _action("quit")
	elif key == KEY_ENTER and ui.mode in [Mode.TITLE, Mode.PAUSE, Mode.RESULTS]:
		_action("primary")
	elif ui.mode == Mode.HELP and key in [KEY_LEFT, KEY_RIGHT, KEY_TAB]:
		var back := key == KEY_LEFT or (key == KEY_TAB and event.shift_pressed)
		ui.guide = posmod(ui.guide + (-1 if back else 1), GameUI.GUIDE_TABS.size())
	elif ui.mode == Mode.PLAY:
		if event.get_modifiers_mask() == KEY_MASK_ALT and key >= KEY_1 and key <= KEY_6:
			_action("buy" + str(key - KEY_1))
			return
		if event.get_modifiers_mask() != 0:
			return
		var id := OS.get_keycode_string(key)
		if key == KEY_SPACE:
			var p := get_local_mouse_position()
			if game is Conquest and ui.minimap.has_point(p):
				_focus(_map_point(p))
			else:
				_action("home")
		elif game is Conquest:
			if id in ["Q","E","R"]:
				_command(get_local_mouse_position(),id)
		elif key == KEY_F or key == KEY_TAB:
			_choose_flag(key == KEY_TAB)
		elif key == KEY_X:
			_action("X")
		elif id in GameUI.COMMANDS:
			_command(get_local_mouse_position(), id)

func _choose_flag(cycle: bool) -> void:
	var forces := game.forces()
	var target := Vector2.INF
	if cycle:
		# Keep the pointer and camera on the destination while browsing sources.
		var choices: Array[Vector2] = []
		for at in forces.flags:
			if not forces.flags[at].ready.is_empty():
				choices.append(at)
		choices.sort()
		if not choices.is_empty():
			target = choices[(choices.find(ui.source) + 1) % choices.size()]
	else:
		target = ui.flag_at(get_local_mouse_position(), forces)
	if target == Vector2.INF:
		ui.flash("No flags ready" if cycle else "Point at a flag or press Tab", 1.2)
		return
	ui.pending = ""
	ui.source = target
	ui.expires = 0.0
	sounds.play(392,-20)

func _action(id: String, shift := false) -> void:
	if ui.updater.busy():
		if id == "back":
			ui.updater.cancel()
		return
	match id:
		"primary":
			if ui.mode == Mode.PAUSE:
				ui.mode = Mode.PLAY
			else:
				start()
		"pause":
			ui.mode = Mode.PAUSE
		"quit":
			if ui.mode == Mode.TITLE:
				get_tree().quit()
			else:
				_clear()
				ui.mode = Mode.TITLE
				if ui.updater.phase == GameUpdater.Phase.READY:
					_action("settings")
					ui.updater.install()
		"help", "settings":
			ui.previous_mode = ui.mode
			ui.mode = Mode.HELP if id == "help" else Mode.SETTINGS
			if id == "help" and ui.previous_mode == Mode.PLAY:
				ui.guide = 1
		"update":
			if ui.updater.phase == GameUpdater.Phase.READY:
				ui.updater.cancel()
			else:
				ui.updater.start(ui.previous_mode == Mode.PAUSE)
		"back":
			ui.mode = ui.previous_mode
		"classic", "areas":
			ui.area_control = id == "areas"
			ui.save()
		"plus", "minus":
			ui.bots += 1 if id == "plus" else -1
			ui.save()
		"easier", "harder":
			ui.difficulty += 1 if id == "harder" else -1
			ui.save()
		"less_terrain", "more_terrain":
			ui.terrain += 1 if id == "more_terrain" else -1
			ui.save()
		"sound":
			ui.sound = not ui.sound
			sounds.enabled = ui.sound
			sounds.play(440)
			ui.save()
		"fullscreen":
			var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
			ui.save()
		"home":
			_focus(game.houses[0].home)
		"raids":
			ui.raids_expanded = not ui.raids_expanded
		"X":
			ui.pending = ""
			ui.source = Vector2.INF
			board.order_time = -1.0
			game.recall_all(game.houses[0])
			sounds.play(294)
			ui.flash("Returning home   ·   Rally reset")
		"cancel_build":
			ui.mode = Mode.PLAY
		"apply_build":
			game.houses[0].set_build(House.Build.CUSTOM, ui.picks)
			ui.mode = Mode.PLAY
		_:
			if id.begins_with("unit_"):
				ui.unit_type = UnitArt.from_setting(id.trim_prefix("unit_"))
				if board:
					board.unit_type = ui.unit_type
					board.refresh(board.alpha)
				ui.save()
			elif id in GameUI.COMMANDS:
				ui.pending = "" if ui.pending == id else id
			elif id.begins_with("guide"):
				ui.guide = int(id.right(1))
			elif id.begins_with("build"):
				var choice := int(id.right(1)) as House.Build
				if choice == House.Build.CUSTOM:
					ui.picks = game.houses[0].custom.duplicate()
					ui.mode = Mode.CUSTOM
				else:
					game.houses[0].set_build(choice)
			elif id.begins_with("pick"):
				var stat := int(id.right(1))
				if stat in ui.picks:
					ui.picks.erase(stat)
				else:
					ui.picks.append(stat)
			elif id.begins_with("buy"):
				var stat := int(id.right(1))
				var h := game.houses[0]
				if h.build != House.Build.MANUAL:
					h.one_off = -1 if h.one_off == stat else stat
					h.auto_buy()
				elif h.buy(stat, House.BATCH if shift else 1):
					sounds.play(784)
				else:
					ui.flash("Need %d gold for %s" % [h.price(stat), House.STATS[stat]], 1.2)
	if ui.mode != Mode.PLAY:
		panning = false
		ui.pending = ""

func _focus(at: Vector2) -> void:
	board.ground.view(at, board.ground.zoom_width, size)

func _map_point(pixel: Vector2) -> Vector2:
	return (pixel - ui.minimap.position) / ui.minimap.size * Field.SIZE

func _mouse(event: InputEventMouseButton) -> void:
	var p := event.position
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	if not event.pressed:
		panning = false
		return
	var button := ui.hit(p)
	if button != "":
		_action(button, event.shift_pressed)
	elif ui.mode == Mode.PLAY:
		if ui.pending != "":
			_command(p, ui.pending)
		elif ui.minimap.has_point(p):
			panning = true
			_focus(_map_point(p))

# An overlapping flag must not intercept an order aimed at a landmark.
func _classic_target(pixel: Vector2, at: Vector2, mini: bool) -> Vector2:
	for h in game.houses:
		if h.hp > 0 and (at.distance_to(h.home) < 3.5 if mini else board.on_base(h, pixel)):
			return h.home
	at = game.field.open_point(at)
	var well := game.field.well_at(at)
	if well:
		return well.center
	var flag := ui.flag_at(pixel, game.forces(), false)
	return at if flag == Vector2.INF else flag

func _command(pixel: Vector2, id: String) -> void:
	if not ui.can_target(pixel):
		return
	ui.pending = ""
	var mini := ui.minimap.has_point(pixel)
	var at := _map_point(pixel) if mini else board.ground.pick(pixel, size)
	if game is Conquest:
		if Rect2(Vector2.ZERO,Field.SIZE).has_point(at):
			_area_command(game, game.territories.nearest(at), id)
		return
	var source := ui.source
	ui.source = Vector2.INF
	at = _classic_target(pixel, at, mini)
	if id == "C":
		var me := game.houses[0]
		me.rally = me.home if at.distance_to(me.home) < 3.5 else at
		ui.flash("Rally at home" if me.rally == me.home else "Rally point set")
	else:
		var sent := game.dispatch(GameUI.SEND[id], at, source)
		if sent == 0:
			board.order_time = -1.0
			if source != Vector2.INF and id in ["1", "2", "3"]:
				ui.flash("No spirits ready at that flag", 1.5)
			else:
				ui.flash("No spirits available for " + GameUI.COMMANDS[id][0], 1.5)
			return
		ui.flash("%s   ·   %d sent" % [GameUI.COMMANDS[id][0], sent], 1.2)
	board.order_at = at
	board.order_time = game.elapsed
	sounds.play(524,-20)

func _area_command(sim: Conquest, target: int, id: String) -> void:
	if id == "Q":
		sim.toggle_source(target)
		ui.expires = 0.0
		sounds.play(440,-22)
		return
	var sent := sim.send(target, id == "R")
	if not sent:
		ui.flash("Select an area with stationed spirits using Q" if id == "E" else "No spirits available",1.3)
		return
	board.order_at = sim.territories.areas[target].center
	board.order_time = sim.elapsed
	ui.flash("%d spirits ordered to area %d" % [sent,target+1],1.3)
	sounds.play(524,-20)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and ui and ui.mode == Mode.PLAY:
		_action("pause")
