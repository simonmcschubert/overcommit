class_name GameUI
extends Control

enum Mode { TITLE, PLAY, PAUSE, HELP, RESULTS }
const GOLD := Color("e6be78")
const LIGHT := Color("fff3db")
const MUTED := Color("c2b49e")
const DARK := Color("1b1716ed")
const COVER := preload("res://art/moor.png")
const SHORTCUTS := [
	["W A S D   /   Space", "Pan the battlefield  /  center on home"],
	["Left click   /   Drag", "Select one spirit or draw a box around a group"],
	["Q", "Select all spirits"],
	["E", "Move to the pointer, fighting along the way"],
	["R", "Move to the pointer without stopping to fight"],
	["X", "Retreat all to defend home and reset rally"],
	["Right click", "Break contact, then fight along the way"],
	["Ctrl + 1–3   /   1–3", "Save a group  /  recall a saved selection"],
	["Alt + 1–5", "Buy an upgrade, numbered from left to right"],
	["Select the hand", "Right click to send new spirits to a rally point"],
	["Minimap", "Left click to pan  /  E, R or right click to order"],
	["Esc   /   F11", "Pause or resume  /  toggle fullscreen"],
]
var mode := Mode.TITLE
var previous_mode := Mode.TITLE
var game: Battle
var board: Battlefield
var profile := ConfigFile.new()
var bots := 9:
	set(value):
		bots = clampi(value, 1, 11)
var difficulty: int = Battle.Difficulty.NORMAL:
	set(value):
		difficulty = clampi(value, Battle.Difficulty.VERY_EASY, Battle.Difficulty.VERY_HARD)
var sound := true
var buttons := {}
var hints := {}
var notice := ""
var expires := 0.0
var minimap := Rect2()
var dragging := false
var origin := Vector2.ZERO
var serif := SystemFont.new()
var hovered := ""
var result := ""

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	serif.font_names = PackedStringArray(["DejaVu Serif", "Liberation Serif", "Noto Serif"])
	profile.load("user://settings.cfg")
	bots = profile.get_value("settings", "bots", bots)
	difficulty = profile.get_value("settings", "difficulty", difficulty)
	sound = profile.get_value("settings", "sound", true)

func save() -> void:
	profile.set_value("settings", "bots", bots)
	profile.set_value("settings", "difficulty", difficulty)
	profile.set_value("settings", "sound", sound)
	profile.set_value("settings", "fullscreen", DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN)
	profile.save("user://settings.cfg")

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
	mouse_default_cursor_shape = CURSOR_POINTING_HAND if hovered != "" else CURSOR_ARROW
	queue_redraw()

func _text(caption: String, at: Vector2, height: int, color := LIGHT, width := -1.0, fancy := false) -> void:
	var font: Font = serif if fancy else ThemeDB.fallback_font
	var align := HORIZONTAL_ALIGNMENT_CENTER if width > 0 else HORIZONTAL_ALIGNMENT_LEFT
	draw_string(font, at, caption, align, width, height, color)

func _panel(rect: Rect2, fill := DARK, border := Color("947548")) -> void:
	draw_rect(rect, fill)
	draw_rect(rect, border, false, 1.4)
	draw_rect(rect.grow(-4), Color(border, 0.27), false, 1)

func _button(id: String, title: String, rect: Rect2, hot := false, description := "") -> void:
	buttons[id] = rect
	hints[id] = description
	var fill := Color("d7ac61") if hot else DARK
	if hovered == id:
		fill = fill.lightened(0.13)
	_panel(rect, fill, GOLD if hot or hovered == id else Color("896c46"))
	_text(title, rect.position + Vector2(0, rect.size.y / 2 + 6), 18, Color("221708") if hot else LIGHT, rect.size.x)

func _draw() -> void:
	buttons.clear()
	hints.clear()
	if game and mode != Mode.TITLE:
		_hud()
	if mode != Mode.PLAY:
		buttons.clear()
		hints.clear()
		if not game:
			var ratio := maxf(size.x / COVER.get_width(), size.y / COVER.get_height())
			var extent := COVER.get_size() * ratio
			draw_texture_rect(COVER, Rect2((size - extent) / 2, extent), false)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.035,0.02,0.04,0.6 if game else 0.26))
		if mode == Mode.HELP:
			_help()
		else:
			_menu()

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
	var extent := Vector2(556, 620 if mode == Mode.TITLE else 530)
	var rect := Rect2(center - extent / 2, extent)
	_panel(rect, Color("171313f2"), GOLD)
	var origin_y := rect.position.y + 60
	var left := center.x - 206
	var level: String = Battle.Difficulty.keys()[difficulty].capitalize()
	var banner := "T H E    B E L L    S P I R I T S" if mode == Mode.TITLE else level.to_upper() + " DIFFICULTY"
	_text("✦    %s    ✦" % banner, Vector2(left, origin_y), 14, GOLD, 412)
	_text(title, Vector2(center.x - 272,origin_y + 75), 55, LIGHT, 544, true)
	if mode == Mode.RESULTS:
		_text("%s   ·   %d spirits defeated   ·   Rank %d / %d" % [_clock(), game.houses[0].kills, 1 if result == "Victory" else game.remaining + 1, game.houses.size()], Vector2(left,center.y - 72), 18, LIGHT, 412)
	elif mode == Mode.TITLE:
		_text("Protect the sun. Be the last sanctuary standing.", Vector2(center.x - 255, origin_y + 115), 18, MUTED, 510)
		_stepper(Vector2(left, origin_y + 144), "1 rival" if bots == 1 else "%d rivals" % bots, "minus", "plus")
		_stepper(Vector2(left, origin_y + 202), "Difficulty   ·   " + level, "easier", "harder")
		var rates := "Base spawn rate   ·   You %d/min   ·   Each rival %d/min" % [House.SPIRITS_PER_MINUTE, Battle.BOT_SPIRITS_PER_MINUTE[difficulty]]
		_text(rates, Vector2(center.x - 255, origin_y + 278), 16, MUTED, 510)
	else:
		_text("%s   ·   %d sanctuaries standing" % [_clock(), game.remaining], Vector2(left,center.y - 70), 19, MUTED, 412)
	var title_button := "Begin battle" if mode == Mode.TITLE else ("Play again" if mode == Mode.RESULTS else "Resume")
	var actions_y := rect.end.y - 259
	_button("primary", title_button, Rect2(left,actions_y,412,60), true)
	_button("help", "How to play", Rect2(left,actions_y + 72,200,50))
	_button("sound", "Sound   " + ("On" if sound else "Off"), Rect2(left+212,actions_y + 72,200,50))
	_button("fullscreen", "Windowed" if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN else "Fullscreen", Rect2(left,actions_y + 134,200,50))
	_button("quit", "Quit" if mode == Mode.TITLE else ("End match" if mode == Mode.PAUSE else "Main menu"), Rect2(left+212,actions_y + 134,200,50))
	var matches: int = profile.get_value("stats", "matches", 0)
	var wins: int = profile.get_value("stats", "wins", 0)
	var kills: int = profile.get_value("stats", "kills", 0)
	var stats := "Battles  %d     ·     Wins  %d     ·     Kills  %d" % [matches,wins,kills]
	_text(stats, Vector2(left,rect.end.y - 34), 16, MUTED, 412)

func _help() -> void:
	var corner := size / 2 - Vector2(398,367)
	_panel(Rect2(corner,Vector2(796,734)),Color("191415fc"),GOLD)
	_text("How to play", corner + Vector2(0,66), 40, LIGHT,796,true)
	_text("Destroy every other hand. Keep the red sanctuary alive.",corner + Vector2(0,108),20,GOLD,796)
	for i in SHORTCUTS.size():
		var p := corner + Vector2(46,159 + 360.0 * i / SHORTCUTS.size())
		_text(SHORTCUTS[i][0],p,18,GOLD)
		_text(SHORTCUTS[i][1],p + Vector2(214,0),18)
	_text("Cliffs and deep water block movement. Every army is visible.",corner + Vector2(46,546),18,MUTED)
	_text("Candles recharge after 15 seconds of peace. Stone damage lasts.",corner + Vector2(46,576),18,MUTED)
	_text("Earn gold over time, for kills and for damaging stone.",corner + Vector2(46,606),18,MUTED)
	_button("back","Back",Rect2(corner + Vector2(248,648),Vector2(300,54)),true)

func _clock() -> String:
	return "%02d:%02d" % [int(game.elapsed) / 60, int(game.elapsed) % 60]

func _hud() -> void:
	var h := game.houses[0]
	var bottom := size.y - 20
	_panel(Rect2(20,18,642,66))
	_text("◆  %d gold" % int(h.gold),Vector2(42,59),22,GOLD)
	_text("%d / 50 spirits" % h.army.size(),Vector2(203,59),20)
	_text("%d standing" % game.remaining,Vector2(385,59),20)
	_text(_clock(),Vector2(566,59),21,GOLD)
	_button("pause","Pause   Esc",Rect2(size.x-156,18,136,54))
	_map()
	_panel(Rect2(20, bottom - 245, 270, 42))
	_text("Stone %d   ·   Shield %d" % [ceili(h.hp),ceili(h.shield)], Vector2(20,bottom-217), 17, LIGHT,270)
	var right := size.x - 20
	_button("all","All   Q",Rect2(right-636,bottom-158,116,48))
	_button("home","Home   Space",Rect2(right-511,bottom-158,164,48))
	_button("recall","Retreat   X",Rect2(right-338,bottom-158,164,48))
	_button("help","Controls",Rect2(right-165,bottom-158,165,48))
	for i in 5:
		var price := h.price(i)
		var box := Rect2(right - 636 + 129 * i, bottom-100,120,100)
		var id := "buy" + str(i)
		var available := price > 0 and h.gold >= price
		buttons[id] = box
		hints[id] = House.EFFECTS[i] + " per level"
		_panel(box, Color("443428") if hovered == id else DARK, GOLD if available else Color("886f56"))
		_text(House.STATS[i],box.position+Vector2(0,25),17,LIGHT,120)
		_text("Alt + %d" % (i + 1),box.position+Vector2(0,46),15,MUTED,120)
		for j in 3:
			draw_rect(Rect2(box.position + Vector2(23+26*j,56),Vector2(22,5)), GOLD if h.levels[i]>j else Color("655343"))
		_text(("◆ %d" % price) if price > 0 else "MAX",box.position+Vector2(0,86),19,GOLD if available else MUTED,120)
	var selection := "Select the hand to set a rally point"
	if board.base_selected:
		selection = "Right click to rally new spirits"
	elif not board.selected.is_empty():
		selection = "%d selected   ·   E attack-move   ·   R move" % board.selected.size()
	if hints.get(hovered,"") != "":
		selection = hints[hovered]
	_panel(Rect2(304,bottom-52,380,52))
	_text(selection,Vector2(304,bottom-19),18,LIGHT,380)
	if game.elapsed < expires:
		_panel(Rect2(size.x/2-210,105,420,48))
		_text(notice,Vector2(size.x/2-210,136),19,GOLD,420)
	if dragging:
		var r := Rect2(origin,get_local_mouse_position()-origin).abs()
		draw_rect(r, Color(1,0.9,0.5,0.16))
		draw_rect(r, GOLD, false,1.8)

func _map() -> void:
	minimap = Rect2(26,size.y-212,258,186)
	_panel(minimap.grow(6))
	var ratio := minimap.size / Field.SIZE
	for b in game.field.barriers:
		draw_set_transform(minimap.position + b.center * ratio,0,b.radii * ratio)
		draw_circle(Vector2.ZERO,1,Color("336473") if b.lake else Color("786454"))
	draw_set_transform(Vector2.ZERO)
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
