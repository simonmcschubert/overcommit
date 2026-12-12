extends Control

const Mode = GameUI.Mode
var ui := GameUI.new()
var bells := Bells.new()
var board: Battlefield
var game: Battle
var remainder := 0.0
var groups := [[], [], []]
var panning := false

func _ready() -> void:
	add_child(ui)
	add_child(bells)
	bells.enabled = ui.sound
	if ui.profile.get_value("settings", "fullscreen", false):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

func start() -> void:
	_clear()
	game = Battle.new(ui.bots + 1, randi())
	board = Battlefield.new()
	add_child(board)
	move_child(board, 0)
	board.start(game)
	ui.board = board
	ui.game = game
	ui.mode = Mode.PLAY
	ui.flash("Q selects all   ·   Right click to move", 5)
	game.fallen.connect(_fallen)
	game.warning.connect(_warning)
	game.struck.connect(_sound_hit)
	bells.play(220)

func _warning() -> void:
	ui.flash("Home is under attack!   R to retreat", 4)
	bells.play(147,-7)

func _fallen(team: int) -> void:
	ui.flash("Sanctuary %d has fallen" % (team + 1))
	bells.play(120 + 13 * team)

func _sound_hit(at: Vector2, _to: Vector2, _team: int, critical: bool) -> void:
	if Rect2(Vector2.ZERO, size).has_point(board.pos(at)):
		bells.play(880 if critical else 660,-22,true)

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
			Mode.PAUSE: _action("primary")
			Mode.HELP: _action("back")
			Mode.RESULTS: _action("quit")
	elif key == KEY_ENTER and ui.mode != Mode.PLAY and ui.mode != Mode.HELP:
		_action("primary")
	elif ui.mode == Mode.PLAY:
		if event.get_modifiers_mask() == KEY_MASK_ALT and key >= KEY_1 and key <= KEY_5:
			_action("buy" + str(key - KEY_1))
			return
		match key:
			KEY_SPACE: _action("home")
			KEY_Q: _action("all")
			KEY_R: _action("recall")
			KEY_1, KEY_2, KEY_3:
				var slot := int(key) - KEY_1
				if event.ctrl_pressed:
					groups[slot] = board.selected.duplicate()
					ui.flash("Saved group %d" % (slot+1))
				else:
					board.base_selected = false
					board.selected.clear()
					for unit in groups[slot]:
						if unit.hp > 0:
							board.selected.append(unit)
					ui.flash("Group %d   ·   %d spirits" % [slot+1,board.selected.size()])

func _action(id: String) -> void:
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
		"help":
			ui.previous_mode = ui.mode
			ui.mode = Mode.HELP
		"back":
			ui.mode = ui.previous_mode
		"plus", "minus":
			ui.bots += 1 if id == "plus" else -1
			ui.save()
		"sound":
			ui.sound = not ui.sound
			bells.enabled = ui.sound
			bells.play(440)
			ui.save()
		"fullscreen":
			var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
			ui.save()
		"all":
			board.base_selected = false
			board.selected.assign(game.houses[0].army)
		"home":
			_focus(game.houses[0].home)
		"recall":
			game.recall_all(game.houses[0])
			bells.play(294)
			ui.flash("Returning home   ·   Rally reset")
		_:
			if id.begins_with("buy"):
				var stat := int(id.right(1))
				if game.houses[0].buy(stat):
					bells.play(784)
					ui.flash(House.EFFECTS[stat])
	if ui.mode != Mode.PLAY:
		panning = false
		ui.dragging = false

func _focus(at: Vector2) -> void:
	board.ground.view(at, board.ground.zoom_width, size)

func _map_point(pixel: Vector2) -> Vector2:
	return (pixel - ui.minimap.position) / ui.minimap.size * Field.SIZE

func _mouse(event: InputEventMouseButton) -> void:
	var p := event.position
	if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		panning = false
		if ui.dragging and ui.mode == Mode.PLAY:
			ui.dragging = false
			_select(p)
		return
	if not event.pressed:
		return
	var button := ui.hit(p)
	if button != "":
		if event.button_index == MOUSE_BUTTON_LEFT:
			_action(button)
		return
	if ui.mode != Mode.PLAY:
		return
	var mini := ui.minimap.has_point(p)
	var point := _map_point(p) if mini else board.ground.pick(p,size)
	match event.button_index:
		MOUSE_BUTTON_LEFT:
			if mini:
				panning = true
				_focus(point)
			else:
				ui.dragging = true
				ui.origin = p
		MOUSE_BUTTON_RIGHT:
			if not mini:
				for h in game.houses:
					if h.hp > 0 and board.on_hand(h,p):
						point = h.home
						break
			_command(point)
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			var factor := 0.88 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 0.88
			var camera := board.ground
			camera.view(camera.focus, camera.zoom_width * factor, size)
			if not mini:
				_focus(camera.focus + point - camera.pick(p, size))

func _select(pixel: Vector2) -> void:
	board.selected.clear()
	board.base_selected = false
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
		board.base_selected = board.on_hand(me,pixel)

func _command(at: Vector2) -> void:
	var me := game.houses[0]
	at = game.field.open_point(at)
	if board.base_selected:
		me.rally = me.home if at.distance_to(me.home) < 3.5 else at
		ui.flash("Rally at home" if me.rally == me.home else "Rally point set")
	elif not board.selected.is_empty():
		game.order(board.selected,at)
	else:
		ui.flash("Select spirits or the home sanctuary first")
		return
	board.order_at = at
	board.order_time = game.elapsed
	bells.play(524,-20)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and ui and ui.mode == Mode.PLAY:
		_action("pause")
