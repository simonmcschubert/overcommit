class_name GameUI
extends Control

enum Mode { TITLE, PLAY, PAUSE, HELP, RESULTS, SETTINGS, CUSTOM }
const Build = House.Build
const Stat = House.Stat
const BATTLE_CURSOR := preload("res://art/battle_cursor.svg")
const GOLD := Color("ffd086")
const LIGHT := Color("fff8eb")
const MUTED := Color("bfc8d5")
const DARK := Color("12233af5")
const COVER := preload("res://art/salt_flats.webp")
const SEND_HINTS := [
	"All spirits at home",
	"Half the spirits at home, rounded up",
	"Home and rings, keeping one per ring",
	"Every spirit, including those already fighting",
]
const SHORTCUTS := [
	["1   Push", "Send everyone at home to the pointer"],
	["2   Send half", "Send half from home, rounded up"],
	["3   Surge", "Send from home and rings. Leave one per ring."],
	["4   All in", "Send every spirit from across the map"],
	["W A S D   /   Space", "Pan the battlefield  /  center on home"],
	["Left click   /   Drag", "Select one spirit or draw a box around a group"],
	["Q   /   X", "Select all  /  retreat everyone and reset rally"],
	["E", "Move to the pointer, fighting along the way"],
	["R", "Move to the pointer without stopping to fight"],
	["C", "Rally new spirits at the pointer with attack-move"],
	["Right click", "Order selection or Push. Advance breaks contact first."],
	["Shift + right click", "Move without fighting for this order only"],
	["Ctrl / Shift + 1–3", "Save a group with Ctrl. Recall it with Shift."],
	["Click / Alt + 1–6", "Buy one level, or override the next auto purchase"],
	["Manual", "Save gold. Shift + click buys up to five levels."],
	["Auto-buy", "Pick a build to spend gold or make a Custom cycle."],
	["Select your base", "Right click to set a rally point for new spirits"],
	["Minimap", "Pan with left click. All orders work here too."],
	["Esc   /   F11", "Pause or resume  /  toggle fullscreen"],
]
var mode := Mode.TITLE
var previous_mode := Mode.TITLE
var game: Battle
var board: Battlefield
var profile := ConfigFile.new()
var settings_path := "user://settings.cfg"
var unit_type: int = UnitArt.Type.SUN_GATE
var bots := 9:
	set(value):
		bots = clampi(value, 1, 11)
var difficulty: int = Battle.Difficulty.NORMAL:
	set(value):
		difficulty = clampi(value, Battle.Difficulty.VERY_EASY, Battle.Difficulty.VERY_HARD)
var terrain: int = Field.Density.MEDIUM:
	set(value):
		terrain = clampi(value, Field.Density.LOW, Field.Density.HIGH)
var sound := true
var buttons := {}
var notice := ""
var expires := 0.0
var minimap := Rect2()
var dragging := false
var origin := Vector2.ZERO
var serif := SystemFont.new()
var hovered := ""
var picks: Array[int] = []
var result := ""
var updater := GameUpdater.new()

func _init() -> void:
	add_child(updater)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	Input.set_custom_mouse_cursor(BATTLE_CURSOR, Input.CURSOR_CROSS, Vector2(26, 26))
	serif.font_names = PackedStringArray(["DejaVu Serif", "Liberation Serif", "Noto Serif"])
	profile.load(settings_path)
	unit_type = UnitArt.from_setting(profile.get_value("settings", "unit_type", ""))
	bots = profile.get_value("settings", "bots", bots)
	difficulty = profile.get_value("settings", "difficulty", difficulty)
	terrain = profile.get_value("settings", "terrain", terrain)
	sound = profile.get_value("settings", "sound", true)

func _exit_tree() -> void:
	Input.set_custom_mouse_cursor(null, Input.CURSOR_CROSS)

func save() -> void:
	profile.set_value("settings", "unit_type", UnitArt.NAMES[unit_type])
	profile.set_value("settings", "bots", bots)
	profile.set_value("settings", "difficulty", difficulty)
	profile.set_value("settings", "terrain", terrain)
	profile.set_value("settings", "sound", sound)
	profile.set_value("settings", "fullscreen", DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN)
	profile.save(settings_path)

func finish() -> void:
	var win := game.houses[0].hp > 0
	result = "Victory" if win else "Defeat"
	for key in ["matches", "wins", "kills"]:
		var increment: int = {"matches":1, "wins":int(win), "kills":game.houses[0].kills}[key]
		profile.set_value("stats", key, profile.get_value("stats", key, 0) + increment)
	save()
	mode = Mode.RESULTS

func flash(message: String, seconds := 2.0) -> void:
	notice = message
	expires = game.elapsed + seconds

func hit(point: Vector2) -> String:
	for name in buttons:
		if buttons[name].has_point(point):
			return name
	return ""

func _process(_delta: float) -> void:
	hovered = hit(get_local_mouse_position())
	if hovered != "":
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
	else:
		mouse_default_cursor_shape = CURSOR_CROSS if mode == Mode.PLAY else CURSOR_ARROW
	queue_redraw()

func _text(caption: String, at: Vector2, height: int, color := LIGHT, width := -1.0, fancy := false) -> void:
	var font: Font = serif if fancy else ThemeDB.fallback_font
	var align := HORIZONTAL_ALIGNMENT_CENTER if width > 0 else HORIZONTAL_ALIGNMENT_LEFT
	draw_string(font, at, caption, align, width, height, color)

func _panel(rect: Rect2, fill := DARK, border := Color("947548")) -> void:
	draw_rect(rect, fill)
	draw_rect(rect, border, false, 1.4)
	draw_rect(rect.grow(-4), Color(border, 0.27), false, 1)

func _button(id: String, title: String, rect: Rect2, hot := false, font_size := 18) -> void:
	buttons[id] = rect
	var fill := Color("d7ac61") if hot else DARK
	if hovered == id:
		fill = fill.lightened(0.13)
	_panel(rect, fill, GOLD if hot or hovered == id else Color("896c46"))
	_text(title, rect.position + Vector2(0, rect.size.y / 2 + 6), font_size, Color("221708") if hot else LIGHT, rect.size.x)

func _draw() -> void:
	buttons.clear()
	if game and mode != Mode.TITLE:
		_hud()
	if mode != Mode.PLAY:
		buttons.clear()
		if not game:
			var ratio := maxf(size.x / COVER.get_width(), size.y / COVER.get_height())
			var extent := COVER.get_size() * ratio
			draw_texture_rect(COVER, Rect2((size - extent) / 2, extent), false)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.035,0.02,0.04,0.6 if game else 0.26))
		if mode == Mode.HELP:
			_help()
		elif mode == Mode.SETTINGS:
			_settings()
		elif mode == Mode.CUSTOM:
			_custom_build()
		else:
			_menu()

func _custom_build() -> void:
	var corner := size / 2 - Vector2(320, 186)
	_panel(Rect2(corner, Vector2(640, 372)), DARK, GOLD)
	_text("Custom build", corner + Vector2(0, 60), 36, LIGHT, 640, true)
	_text("Pick upgrades in order. Click again to remove one.", corner + Vector2(0, 100), 18, MUTED, 640)
	for i in House.STATS.size():
		var at := corner + Vector2(32 + 196 * (i % 3), 126 + 60 * (i / 3))
		var slot := picks.find(i)
		var prefix := "%d  " % (slot + 1) if slot >= 0 else ""
		_button("pick" + str(i), prefix + House.STATS[i], Rect2(at, Vector2(184, 50)), slot >= 0)
	_text("Apply spends available gold and repeats this order.", corner + Vector2(0, 270), 18, GOLD, 640)
	_button("cancel_build", "Cancel   Esc", Rect2(corner + Vector2(32, 294), Vector2(282, 50)))
	var apply := Rect2(corner + Vector2(326, 294), Vector2(282, 50))
	if picks.is_empty():
		_panel(apply)
		_text("Pick at least one", apply.position + Vector2(0, 31), 18, MUTED, apply.size.x)
	else:
		_button("apply_build", "Apply", apply, true)

func _stepper(at: Vector2, label: String, less: String, more: String) -> void:
	_button(less, "−", Rect2(at, Vector2(54,46)))
	_button(more, "+", Rect2(at + Vector2(358,0), Vector2(54,46)))
	_text(label, at + Vector2(0,30), 22, LIGHT, 412, true)

func _menu() -> void:
	var center := size / 2
	var title := "OVERCOMMIT"
	if mode == Mode.RESULTS:
		title = result
	elif mode == Mode.PAUSE:
		title = "Paused"
	var extent := Vector2(556, 678 if mode == Mode.TITLE else 530)
	var rect := Rect2(center - extent / 2, extent)
	_panel(rect, DARK, GOLD)
	var origin_y := rect.position.y + 60
	var left := center.x - 206
	var level: String = Battle.Difficulty.keys()[difficulty].capitalize()
	var banner: String = UnitArt.NAMES[unit_type].to_upper() if mode == Mode.TITLE else level.to_upper() + " DIFFICULTY"
	_text("✦    %s    ✦" % banner, Vector2(left, origin_y), 14, GOLD, 412)
	_text(title, Vector2(center.x - 272,origin_y + 75), 55, LIGHT, 544, true)
	if mode == Mode.RESULTS:
		_text("%s   ·   %d spirits defeated   ·   Rank %d / %d" % [_clock(), game.houses[0].kills, 1 if result == "Victory" else game.remaining + 1, game.houses.size()], Vector2(left,center.y - 72), 18, LIGHT, 412)
	elif mode == Mode.TITLE:
		_text("Be the last sanctuary standing on the salt flats.", Vector2(center.x - 255, origin_y + 115), 18, MUTED, 510)
		_stepper(Vector2(left, origin_y + 144), "1 rival" if bots == 1 else "%d rivals" % bots, "minus", "plus")
		_stepper(Vector2(left, origin_y + 202), "Terrain   ·   " + Field.Density.keys()[terrain].capitalize(), "less_terrain", "more_terrain")
		_stepper(Vector2(left, origin_y + 260), "Difficulty   ·   " + level, "easier", "harder")
		var rates := "Base spawn rate   ·   You %d/min   ·   Each rival %d/min" % [House.SPIRITS_PER_MINUTE, Battle.BOT_SPIRITS_PER_MINUTE[difficulty]]
		_text(rates, Vector2(center.x - 255, origin_y + 336), 16, MUTED, 510)
	else:
		_text("%s   ·   %d sanctuaries standing" % [_clock(), game.remaining], Vector2(left,center.y - 70), 19, MUTED, 412)
	var title_button := "Begin battle" if mode == Mode.TITLE else ("Play again" if mode == Mode.RESULTS else "Resume")
	var actions_y := rect.end.y - 259
	_button("primary", title_button, Rect2(left,actions_y,412,60), true)
	_button("help", "How to play", Rect2(left,actions_y + 72,200,50))
	_button("settings", "Settings", Rect2(left+212,actions_y + 72,200,50))
	_button("quit", "Quit" if mode == Mode.TITLE else ("End match" if mode == Mode.PAUSE else "Main menu"), Rect2(left,actions_y + 134,412,50))
	var matches: int = profile.get_value("stats", "matches", 0)
	var wins: int = profile.get_value("stats", "wins", 0)
	var kills: int = profile.get_value("stats", "kills", 0)
	var stats := "Battles  %d     ·     Wins  %d     ·     Kills  %d" % [matches,wins,kills]
	_text(stats, Vector2(left,rect.end.y - 34), 16, MUTED, 412)

func _unit_choice(index: int, rect: Rect2) -> void:
	var title: String = UnitArt.NAMES[index]
	var id := "unit_" + title
	buttons[id] = rect
	var chosen := index == unit_type
	var ink := Color("18263c")
	var fill := Color("ffbfaa") if chosen else Color("f5e1ce")
	if hovered == id:
		fill = fill.lightened(0.18)
	draw_rect(rect, fill)
	var center := rect.get_center()
	var base := Rect2(center + Vector2(-42,-86), Vector2(114,114))
	var unit := Rect2(center + Vector2(-70,-12), Vector2(68,68))
	draw_texture_rect(UnitArt.BASES[index], base, false)
	if index == UnitArt.Type.BIG_SHADOW:
		draw_texture_rect(UnitArt.WOLF, Rect2(unit.position + Vector2(-10,30), Vector2(78,42)), false, UnitArt.SHADE)
		unit = unit.grow(-12)
		unit.position += Vector2(27,-15)
	draw_texture_rect(UnitArt.UNITS[index], unit, false)
	_text(title, rect.position + Vector2(0,rect.size.y-18), 19, ink, rect.size.x)
	if chosen:
		draw_rect(rect.grow(3), GOLD, false, 3)
		var mark := rect.position + Vector2(20,20)
		draw_circle(mark, 13, ink, true, -1, true)
		draw_polyline([mark + Vector2(-6,0), mark + Vector2(-2,4), mark + Vector2(6,-5)], LIGHT, 3, true)

func _settings() -> void:
	var center := size / 2
	var left := center.x - 206
	_panel(Rect2(center - Vector2(514,353), Vector2(1028,706)), DARK, GOLD)
	_text("Settings", Vector2(left,center.y - 291),40,LIGHT,412,true)
	_text("Unit type", center + Vector2(-472,-241),22,GOLD)
	_text("Changes your army and base. All types play the same.", center + Vector2(-336,-241),18,MUTED)
	for i in UnitArt.NAMES.size():
		_unit_choice(i, Rect2(center + Vector2(-472 + i*192,-218), Vector2(176,198)))
	_button("sound", "Sound   " + ("On" if sound else "Off"), Rect2(left,center.y + 20,200,50))
	var fullscreen := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	_button("fullscreen", "Windowed" if fullscreen else "Fullscreen", Rect2(left+212,center.y + 20,200,50))
	var paused := previous_mode == Mode.PAUSE
	var ready := updater.phase == GameUpdater.Phase.READY
	var box := Rect2(left,center.y + 82,412,50)
	if updater.busy():
		_panel(box)
		var bar := box.grow(-5)
		var progress := updater.progress()
		bar.size.x *= progress
		draw_rect(bar, Color("79552d"))
		var caption := updater.status
		if updater.phase == GameUpdater.Phase.DOWNLOADING:
			caption += "   %d%%" % int(progress * 100)
		_text(caption, Vector2(left,center.y - 13),18,LIGHT,412)
	else:
		var label := "Update after battle" if paused else "Update and restart"
		_button("update", "Cancel pending update" if ready else label, box)
	_text(updater.build_label(), Vector2(left,center.y + 165),18,GOLD,412)
	var hint := "Restarts when you return to the main menu." if paused or ready else "Restarts only if a new build is available."
	if not updater.busy() and updater.status != "":
		hint = updater.status
	_text(hint, Vector2(left,center.y + 198),16,MUTED,412)
	if updater.phase != GameUpdater.Phase.INSTALLING:
		_button("back", "Cancel" if updater.busy() else "Back", Rect2(left,center.y + 248,412,54), true)

func _help() -> void:
	var corner := size / 2 - Vector2(398,427)
	_panel(Rect2(corner,Vector2(796,854)),DARK,GOLD)
	_text("How to play", corner + Vector2(0,66), 40, LIGHT,796,true)
	_text("Destroy the other bases. Defend your red sanctuary.",corner + Vector2(0,108),20,GOLD,796)
	for i in SHORTCUTS.size():
		var p := corner + Vector2(46,141 + 25 * i)
		_text(SHORTCUTS[i][0],p,18,GOLD)
		_text(SHORTCUTS[i][1],p + Vector2(214,0),18)
	_text("Spawning slows above %d spirits and stops at %d per army." % [House.ARMY_SOFT_CAP, House.ARMY_LIMIT],corner + Vector2(46,623),18,GOLD)
	_text("Incoming times estimate the first arrival. Fighting can delay it.",corner + Vector2(46,648),18,MUTED)
	_text("Candles recharge after 15 seconds of peace. Stone damage lasts.",corner + Vector2(46,673),18,MUTED)
	_text("Earn 1 gold/s plus a share of %d gold for damaging enemy stone." % House.STONE_GOLD,corner + Vector2(46,698),18,MUTED)
	_text("Guard up to 4 uncontested rings for +%.1f, +%.1f, +%.1f and +%.1f/s." % House.WELL_INCOME,corner + Vector2(46,723),18,GOLD)
	_text("Each stat starts at %d gold. +1 every %d levels. Gains shrink after %d." % [House.BASE_PRICE, House.LEVELS_PER_PRICE, House.FULL_VALUE_LEVELS],corner + Vector2(46,748),18,MUTED)
	_button("back","Back",Rect2(corner + Vector2(248,768),Vector2(300,54)),true)

func _clock() -> String:
	return "%02d:%02d" % [int(game.elapsed) / 60, int(game.elapsed) % 60]

func _hud() -> void:
	var h := game.houses[0]
	var bottom := size.y - 20
	_panel(Rect2(20,18,908,66))
	_text("◆  %d gold" % h.whole_gold(),Vector2(42,59),22,GOLD)
	_text("+%.1f/s" % h.income(),Vector2(203,59),20,GOLD)
	var speed := h.spawn_multiplier()
	if speed < 1.0:
		_text("%d / %d spirits" % [h.army.size(), House.ARMY_LIMIT],Vector2(291,48),20)
		var status := "Spawning paused" if speed == 0.0 else "Spawn speed %d%%" % roundi(100 * speed)
		_text(status,Vector2(291,69),16,GOLD)
	else:
		_text("%d spirits" % h.army.size(),Vector2(291,59),20)
	_text("%d standing" % game.remaining,Vector2(473,59),20)
	var total := h.total_levels()
	_text("1 upgrade" if total == 1 else "%d upgrades" % total,Vector2(640,59),20)
	_text(_clock(),Vector2(830,59),21,GOLD)
	_button("pause","Pause   Esc",Rect2(size.x-156,18,136,54))
	_map()
	_incoming()
	var shield := h.shield_status()
	var extra := 24 if shield else 0
	_panel(Rect2(20, bottom - 245 - extra, 270, 42 + extra))
	_text("Stone %d   ·   Shield %d" % [ceili(h.hp),ceili(h.shield)], Vector2(20,bottom-217), 17, LIGHT,270)
	if shield:
		_text(shield, Vector2(20,bottom-242), 17, GOLD,270)
	var right := size.x - 20
	_button("all","Select all   Q",Rect2(right-636,bottom-198,146,42))
	_button("home","Home   Space",Rect2(right-481,bottom-198,164,42))
	_button("recall","Retreat   X",Rect2(right-308,bottom-198,150,42))
	_button("help","Controls",Rect2(right-149,bottom-198,149,42))
	var amount := House.BATCH if h.build == Build.MANUAL and Input.is_key_pressed(KEY_SHIFT) else 1
	_orders(h, bottom, amount)
	_upgrades(h, bottom, right, amount)
	if game.elapsed < expires:
		var x := minf(size.x/2-240, size.x-990) if game.incoming.size() > 2 else size.x/2-240
		_panel(Rect2(x,105,480,48))
		_text(notice,Vector2(x,136),19,GOLD,480)
	if dragging:
		var r := Rect2(origin,get_local_mouse_position()-origin).abs()
		draw_rect(r, Color(1,0.9,0.5,0.16))
		draw_rect(r, GOLD, false,1.8)

func _orders(h: House, bottom: float, amount: int) -> void:
	var left := 304.0
	var width := 466.0
	var quick := not board.base_selected and board.selected.is_empty()
	var x := left
	for i in Battle.DISPATCH_NAMES.size():
		var text := "%d  %s" % [i + 1, Battle.DISPATCH_NAMES[i]]
		var button_width := 130 if i == Battle.Dispatch.HALF else 102
		_button("send" + str(i), text, Rect2(x, bottom-198, button_width, 42), quick and board.dispatch == i)
		x += button_width + 10
	_button("advance", "Advance", Rect2(left, bottom-148, 136, 42), board.command == Battle.Order.ADVANCE)
	_button("attack_move", "Attack-move", Rect2(left+146, bottom-148, 164, 42), board.command == Battle.Order.ATTACK_MOVE)
	_button("move_only", "Move only", Rect2(left+320, bottom-148, 146, 42), board.command == Battle.Order.MOVE_ONLY)
	var title := ""
	var hint := ""
	if board.base_selected:
		title = "Right click to rally new spirits"
		if h.rally == h.home:
			hint = "New spirits defend home"
		else:
			hint = "Rally order   ·   " + ("Move only" if h.rally_order == Battle.Order.MOVE_ONLY else "Attack-move")
	elif not board.selected.is_empty():
		title = "%d selected   ·   Right click to order" % board.selected.size()
		hint = "E attack-move   ·   R move only   ·   X retreat"
	if quick or hovered.begins_with("send"):
		var kind := int(hovered.right(1)) if hovered.begins_with("send") else board.dispatch
		title = "%s   ·   Right click to send %d" % [Battle.DISPATCH_NAMES[kind], game.dispatch_group(kind).size()]
		hint = SEND_HINTS[kind]
	if hovered.begins_with("buy"):
		var stat := int(hovered.right(1))
		var count := maxi(1, h.affordable(stat, amount))
		title = "%s   %s  →  %s" % [House.STATS[stat], _bonus(h, stat), _bonus(h, stat, count)]
		hint = "Shift + click buys up to %d levels" % House.BATCH
		if h.build != Build.MANUAL:
			hint = "Click to cancel the one-off" if h.one_off == stat else "Click to buy this next, then resume the build"
		elif count > 1:
			hint = "Buy %d levels for %d gold" % [count, h.cost(stat, count)]
	elif hovered.begins_with("build"):
		var choice := int(hovered.right(1))
		title = "Auto-buy   ·   " + Build.keys()[choice].capitalize()
		if choice == Build.MANUAL:
			hint = "Stop auto-buy and keep all purchased levels"
		elif choice == Build.CUSTOM:
			hint = "Choose any upgrades and their order"
		elif choice == Build.BALANCED:
			hint = "Buy all six in order, from left to right"
		else:
			var names := PackedStringArray()
			for stat in House.PRESETS[choice]:
				names.append(House.STATS[stat])
			hint = " → ".join(names)
	elif hovered == "advance":
		hint = "Break contact briefly, then fight along the way"
	elif hovered == "attack_move":
		hint = "Fight nearby enemies, then continue"
	elif hovered == "move_only":
		hint = "Ignore combat until arrival"
	_panel(Rect2(left, bottom-100, width, 100))
	_text(title, Vector2(left, bottom-69), 19, LIGHT, width)
	_text(hint, Vector2(left, bottom-43), 17, MUTED, width)
	var status := "Auto-buy off   ·   Pick a build to spend your gold"
	if h.build != Build.MANUAL:
		var next := h.next_stat()
		status = "%s   ·   %s %s   ◆ %d" % [Build.keys()[h.build].capitalize(), "One-off" if h.one_off >= 0 else "Next", House.STATS[next], h.price(next)]
	_text(status, Vector2(left, bottom-15), 16, GOLD, width)

func _bonus(h: House, stat: int, extra := 0) -> String:
	var value := h.bonus(stat, extra)
	if stat == Stat.REGEN:
		return "%.2f HP/s" % value
	return "%.2f%%" % (100 * value)

func _upgrades(h: House, bottom: float, right: float, amount: int) -> void:
	var upcoming := h.next_stat()
	for i in House.STATS.size():
		var count := h.affordable(i, amount)
		var box := Rect2(right - 636 + 107 * i, bottom-148,101,100)
		var id := "buy" + str(i)
		buttons[id] = box
		var active := i in h.priorities
		var next := i == upcoming
		_panel(box, Color("443428") if hovered == id or active else DARK, GOLD if count or next else Color("886f56"))
		_text("Regen" if i == Stat.REGEN else House.STATS[i], box.position+Vector2(0,23), 16, LIGHT, box.size.x)
		_text("Alt + %d" % (i + 1), box.position+Vector2(0,43), 15, MUTED, box.size.x)
		_text(_bonus(h, i), box.position+Vector2(0,66), 16, GOLD, box.size.x)
		var cost := "Lv %d    ◆ %d" % [h.levels[i], h.cost(i, maxi(1, count))]
		_text(cost, box.position+Vector2(0,87), 15, GOLD if count or next else MUTED, box.size.x)
	for i in Build.size():
		_button("build" + str(i), Build.keys()[i].capitalize(), Rect2(right-636+80*i, bottom-40,76,40), h.build == i, 14)

func _incoming() -> void:
	var y := 18
	for team in game.incoming:
		var wave := game.incoming[team]
		var color: Color = Battlefield.PALETTE[team]
		var at := Vector2(size.x - 496, y)
		_panel(Rect2(at, Vector2(326, 46)), Color("38191af5"), Color("f9916b"))
		draw_circle(at + Vector2(19,23), 6, color)
		var status := "at home" if wave.eta <= 0 else "incoming in ~%ds" % ceili(wave.eta)
		_text("Rival %d   ·   %d %s" % [team + 1, wave.count, status], at + Vector2(33,29), 17)
		var front := minimap.position + wave.front * minimap.size / Field.SIZE
		draw_circle(front, 7, Color.WHITE, false, 1.5, true)
		y += 52

func _map() -> void:
	minimap = Rect2(26,size.y-212,258,186)
	_panel(minimap.grow(6))
	var ratio := minimap.size / Field.SIZE
	for b in game.field.barriers:
		draw_set_transform(minimap.position + b.center * ratio,0,b.radii * ratio)
		draw_circle(Vector2.ZERO,1,Color("336473") if b.lake else Color("786454"))
	draw_set_transform(Vector2.ZERO)
	for well in game.field.wells:
		var center := minimap.position + well.center * ratio
		draw_circle(center, 7, Color("161111"))
		draw_circle(center, 5.5, Battlefield.well_color(well), false, 2, true)
		if well.owner == Field.Well.CONTESTED:
			draw_line(center + Vector2(-4, 4), center + Vector2(4, -4), Color.WHITE, 2, true)
	for h in game.houses:
		if h.hp <= 0:
			continue
		var point := minimap.position + h.home * ratio
		var color: Color = Battlefield.PALETTE[h.id]
		for u in h.army:
			draw_circle(minimap.position + u.pos * ratio, 1.65, color)
		draw_set_transform(point, PI*0.25)
		draw_rect(Rect2(-5,-5,10,10), color)
		draw_rect(Rect2(-5,-5,10,10), Color.WHITE if h.id == 0 else MUTED, false, 1.2)
		draw_set_transform(Vector2.ZERO)
	var view := board.ground
	var half := Vector2(view.zoom_width, view.zoom_width / size.aspect() / Terrain.TILT) * ratio / 2
	var frame := Rect2(minimap.position + view.focus * ratio - half, 2 * half)
	draw_rect(frame.intersection(minimap),Color.WHITE,false,1.5)
