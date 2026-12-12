extends Control

const Mode = GameUI.Mode
var ui := GameUI.new()
var sounds := Sounds.new()
var board: Battlefield
var game: Battle
var remainder := 0.0
var groups := [[], [], []]
var panning := false

func _ready() -> void:
	add_child(ui)
	add_child(sounds)
	sounds.enabled = ui.sound
	if ui.profile.get_value("settings", "fullscreen", false):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

func start() -> void:
	_clear()
	game = Battle.new(ui.bots + 1, randi(), false, ui.difficulty, ui.terrain)
	board = Battlefield.new()
	add_child(board)
	move_child(board, 0)
	board.unit_type = ui.unit_type
	board.start(game)
	ui.board = board
	ui.game = game
	ui.mode = Mode.PLAY
	ui.flash("Point and press 1 to send everyone at home", 5)
	game.fallen.connect(_fallen)
	game.warning.connect(_warning)
	game.struck.connect(_sound_hit)
	sounds.play(220)

func _warning() -> void:
	ui.flash("Home is under attack!   X to retreat", 4)
	sounds.play(147,-7)

func _fallen(team: int) -> void:
	ui.flash("Sanctuary %d has fallen" % (team + 1))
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
	ui.dragging = false
	panning = false
	remainder = 0.0
	groups = [[],[],[]]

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
			ui.dragging = false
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
			Mode.PLAY: _action("pause")
			Mode.CUSTOM: _action("cancel_build")
			Mode.PAUSE: _action("primary")
			Mode.HELP, Mode.SETTINGS: _action("back")
			Mode.RESULTS: _action("quit")
	elif key == KEY_ENTER and ui.mode in [Mode.TITLE, Mode.PAUSE, Mode.RESULTS]:
		_action("primary")
	elif ui.mode == Mode.PLAY:
		if event.get_modifiers_mask() == KEY_MASK_ALT and key >= KEY_1 and key <= KEY_6:
			_action("buy" + str(key - KEY_1))
			return
		match key:
			KEY_SPACE: _action("home")
			KEY_Q: _action("all")
			KEY_E: _command(get_local_mouse_position(), Battle.Order.ATTACK_MOVE)
			KEY_R: _command(get_local_mouse_position(), Battle.Order.MOVE_ONLY)
			KEY_C: _command(get_local_mouse_position(), Battle.Order.ATTACK_MOVE, true)
			KEY_X: _action("recall")
			KEY_1, KEY_2, KEY_3, KEY_4:
				var slot := int(key) - KEY_1
				if event.get_modifiers_mask() == 0:
					_command(get_local_mouse_position(), board.command, false, slot)
				elif slot < groups.size() and event.get_modifiers_mask() == KEY_MASK_CTRL:
					groups[slot] = board.selected.duplicate()
					ui.flash("Saved group %d" % (slot+1))
				elif slot < groups.size() and event.get_modifiers_mask() == KEY_MASK_SHIFT:
					board.base_selected = false
					board.dispatch = Battle.Dispatch.PUSH
					board.selected.clear()
					for unit in groups[slot]:
						if unit.hp > 0:
							board.selected.append(unit)
					ui.flash("Group %d   ·   %d spirits" % [slot+1,board.selected.size()])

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
		"update":
			if ui.updater.phase == GameUpdater.Phase.READY:
				ui.updater.cancel()
			else:
				ui.updater.start(ui.previous_mode == Mode.PAUSE)
		"back":
			ui.mode = ui.previous_mode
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
		"advance":
			board.command = Battle.Order.ADVANCE
		"attack_move":
			board.command = Battle.Order.ATTACK_MOVE
		"move_only":
			board.command = Battle.Order.MOVE_ONLY
		"all":
			board.base_selected = false
			board.dispatch = Battle.Dispatch.PUSH
			board.selected.assign(game.houses[0].army)
		"home":
			_focus(game.houses[0].home)
		"recall":
			board.dispatch = Battle.Dispatch.PUSH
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
			elif id.begins_with("send"):
				board.selected.clear()
				board.base_selected = false
				board.dispatch = int(id.right(1)) as Battle.Dispatch
				ui.flash("Right click to send   ·   " + Battle.DISPATCH_NAMES[board.dispatch])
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
		ui.dragging = false

func _focus(at: Vector2) -> void:
	board.ground.view(at, board.ground.zoom_width, size)

func _map_point(pixel: Vector2) -> Vector2:
	return (pixel - ui.minimap.position) / ui.minimap.size * Field.SIZE

func _mouse(event: InputEventMouseButton) -> void:
	var p := event.position
	if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed and ui.mode == Mode.PLAY:
		var mode := Battle.Order.MOVE_ONLY if event.shift_pressed else board.command
		var dispatch := board.dispatch if board.selected.is_empty() and not board.base_selected else -1
		_command(p, mode, board.base_selected, dispatch)
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	if not event.pressed:
		panning = false
		if ui.dragging and ui.mode == Mode.PLAY:
			ui.dragging = false
			_select(p)
		return
	var button := ui.hit(p)
	if button != "":
		_action(button, event.shift_pressed)
		return
	if ui.mode != Mode.PLAY:
		return
	if ui.minimap.has_point(p):
		panning = true
		_focus(_map_point(p))
	else:
		ui.dragging = true
		ui.origin = p

func _select(pixel: Vector2) -> void:
	board.selected.clear()
	board.base_selected = false
	board.dispatch = Battle.Dispatch.PUSH
	var drag := Rect2(ui.origin, pixel - ui.origin).abs()
	var me := game.houses[0]
	if drag.size.length() > 7:
		for u in me.army:
			if drag.has_point(board.foot(u) - Vector2(0,board.height(u))):
				board.selected.append(u)
		return
	var px := size.x / board.ground.zoom_width
	var nearest := px * 1.06
	for u in me.army:
		var distance := (board.foot(u) - Vector2(0,board.height(u))).distance_to(pixel)
		if distance < nearest:
			nearest = distance
			board.selected.assign([u])
	if board.selected.is_empty():
		board.base_selected = board.on_base(me,pixel)

func _command(pixel: Vector2, mode: Battle.Order, rally := false, dispatch := -1) -> void:
	if ui.hit(pixel) != "":
		return
	var mini := ui.minimap.has_point(pixel)
	var at := _map_point(pixel) if mini else board.ground.pick(pixel, size)
	if not mini and mode != Battle.Order.MOVE_ONLY:
		for h in game.houses:
			if h.hp > 0 and board.on_base(h, pixel):
				at = h.home
				break
	var me := game.houses[0]
	at = game.field.open_point(at)
	if rally:
		me.rally = me.home if at.distance_to(me.home) < 3.5 else at
		me.rally_order = mode if me.rally != me.home and mode == Battle.Order.MOVE_ONLY else Battle.Order.ATTACK_MOVE
		ui.flash("Rally at home" if me.rally == me.home else "Rally point set")
	elif dispatch >= 0:
		var sent := game.dispatch(dispatch, at, mode)
		board.dispatch = Battle.Dispatch.PUSH
		if sent == 0:
			ui.flash("No spirits available for " + Battle.DISPATCH_NAMES[dispatch], 1.5)
			return
		ui.flash("%s   ·   %d sent" % [Battle.DISPATCH_NAMES[dispatch], sent], 1.2)
	elif not board.selected.is_empty():
		game.order(board.selected, at, mode)
	else:
		ui.flash("Select spirits first   ·   C to rally new spirits")
		return
	board.last_command = mode
	board.order_at = at
	board.order_time = game.elapsed
	sounds.play(524,-20)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and ui and ui.mode == Mode.PLAY:
		_action("pause")
