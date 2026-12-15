class_name GameUI
extends BattleHUD

enum Mode { TITLE, PLAY, PAUSE, HELP, RESULTS, SETTINGS, CUSTOM }
const BATTLE_CURSOR := preload("res://art/battle_cursor.svg")
const COVER := preload("res://art/salt_flats.webp")
const WORDMARK := preload("res://art/wordmark.svg")
const GUIDE_TABS := ["First battle","Commands","Economy"]

var mode := Mode.TITLE:
	set(value):
		mode = value
		source = Vector2.INF
		buttons.clear()
		hovered = ""
		guide = 0
var previous_mode := Mode.TITLE
var guide := 0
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
var area_control := false
var picks: Array[int] = []
var result := ""
var updater := GameUpdater.new()

func _init() -> void:
	super()
	add_child(updater)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	Input.set_custom_mouse_cursor(BATTLE_CURSOR, Input.CURSOR_CROSS, Vector2(26, 26))
	profile.load(settings_path)
	unit_type = UnitArt.from_setting(profile.get_value("settings", "unit_type", ""))
	bots = profile.get_value("settings", "bots", bots)
	difficulty = profile.get_value("settings", "difficulty", difficulty)
	terrain = profile.get_value("settings", "terrain", terrain)
	sound = profile.get_value("settings", "sound", true)
	area_control = profile.get_value("settings","area_control",false)

func _exit_tree() -> void:
	Input.set_custom_mouse_cursor(null, Input.CURSOR_CROSS)

func save() -> void:
	profile.set_value("settings", "unit_type", UnitArt.NAMES[unit_type])
	profile.set_value("settings", "bots", bots)
	profile.set_value("settings", "difficulty", difficulty)
	profile.set_value("settings", "terrain", terrain)
	profile.set_value("settings", "sound", sound)
	profile.set_value("settings","area_control",area_control)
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

func _process(_delta: float) -> void:
	var mouse := get_local_mouse_position()
	hovered = hit(mouse)
	if hovered != "":
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
	elif mode == Mode.PLAY and can_target(mouse):
		mouse_default_cursor_shape = CURSOR_CROSS
	else:
		mouse_default_cursor_shape = CURSOR_ARROW
	queue_redraw()

func _draw() -> void:
	buttons.clear()
	hud_panels.clear()
	if mode == Mode.PLAY:
		_hud()
		return
	if not game:
		_cover()
	if mode != Mode.TITLE:
		draw_rect(Rect2(Vector2.ZERO, size), Color("050e1cc7"))
	match mode:
		Mode.TITLE: _title()
		Mode.HELP: _help()
		Mode.SETTINGS: _settings()
		Mode.CUSTOM: _custom_build()
		_: _match_menu()

func _cover() -> void:
	var ratio := maxf(size.x / COVER.get_width(), size.y / COVER.get_height())
	var extent := COVER.get_size() * ratio
	draw_texture_rect(COVER, Rect2((size - extent) / 2, extent), false)
	if mode != Mode.TITLE:
		return
	draw_texture_rect(_wash(Color("061323f5"),Color("0a1c3600")),Rect2(0,0,size.x,size.y*0.49),false)
	draw_texture_rect(_wash(Color("06132300"),Color("071220fd")),Rect2(0,size.y*0.53,size.x,size.y*0.47),false)
	# Drifting flecks of sunlight over the flats. Independent of the simulation RNG.
	var t := Time.get_ticks_msec() * 0.001
	for i in 50:
		var p := Vector2(fposmod(i*137.1+t*9,size.x),size.y*(0.78-fposmod(i*0.43+t*0.043,0.5)))
		draw_circle(p, 1.0 + i % 3 * 0.6, Color(IVORY, 0.35 + 0.33 * sin(i+t*2)), true, -1, true)

func _title() -> void:
	var x := size.x/2
	var sun := Vector2(x, size.y*0.07)
	_sun(sun, 38)
	for side in [-1,1]:
		var dir := Vector2(side,0)
		draw_line(sun+dir*48, sun+dir*152, GOLD, 1.3)
		_diamond(sun+dir*156, 4)
	var mark := Rect2(x-468,sun.y+40,936,121)
	var shade := mark
	shade.position.y += 5
	draw_texture_rect(WORDMARK,shade,false,Color("14142bd4"))
	draw_texture_rect(WORDMARK,mark,false)
	var slogan := Vector2(x,mark.end.y+26)
	var goal := "Conquer the salt flats, area by area" if area_control else "Be the last sanctuary standing"
	draw_string_outline(ThemeDB.fallback_font, slogan+Vector2(-320,7),
		goal,HORIZONTAL_ALIGNMENT_CENTER,640,23,5,Color("13203794"))
	_text(goal,slogan,23,IVORY,bold)

	var row := Vector2(x-432,size.y-334)
	for i in 2:
		var id := "areas" if i else "classic"
		var active := area_control == bool(i)
		var box := Rect2(row+Vector2(158+276*i,-68),Vector2(272,54))
		buttons[id] = box
		_plate(box,GOLD if active else TILE,Color("d9a25d") if active else INK,
			IVORY if active or hovered==id else BRASS)
		var color := INK if active else IVORY
		_icon(Icon.FLAG if i else Icon.SHRINE,box.get_center()+Vector2(-87,0),25,color)
		_text("Area Control" if i else "Classic",box.get_center()+Vector2(12,0),22,color,bold)
	_panel(Rect2(row,Vector2(864,104)))
	_stepper(row,"Rivals",str(bots),"minus","plus",Icon.ARMY,bots>1,bots<11)
	_stepper(row+Vector2(288,0),"Terrain",Field.Density.keys()[terrain].capitalize(),
		"less_terrain","more_terrain",Icon.TERRAIN,terrain>0,terrain<2)
	_stepper(row+Vector2(576,0),"Difficulty",Battle.Difficulty.keys()[difficulty].capitalize(),
		"easier","harder",Icon.BATTLE,difficulty>0,difficulty<4)
	for offset in [288,576]:
		draw_line(row+Vector2(offset,18),row+Vector2(offset,86),LINE)
	var hint := _difficulty_hint()
	if hovered in ["less_terrain","more_terrain"]:
		hint = "Higher terrain closes more borders with lakes and ridges." if area_control else "Higher terrain adds more lakes and mountain passes."
	_text(hint,Vector2(x,row.y+130),17,LIGHT)
	_button("primary","Begin battle",Rect2(x-205,size.y-174,410,70),true,-1,26)
	var links := ["help","settings","quit"]
	for i in 3:
		var at := Vector2(x + (i-1)*204,size.y-54)
		var id: String = links[i]
		buttons[id] = Rect2(at-Vector2(94,24),Vector2(188,48))
		var label: String = ["How to play","Settings","Quit"][i]
		var w := ThemeDB.fallback_font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,20).x
		_icon([Icon.BOOK,Icon.SETTINGS,Icon.EXIT][i],at-Vector2(w/2+6,0),24)
		_text(label,at+Vector2(18,0),20,GOLD if hovered==id else LIGHT)
		if i<2:
			_diamond(at+Vector2(102,0),3,BRASS)

func _difficulty_hint() -> String:
	var hint := "%d areas" % maxi(12,4*(bots+1)) if area_control else "You recruit %d/min" % House.SPIRITS_PER_MINUTE
	var pace: Vector2 = Battle.ORDER_INTERVAL[difficulty]
	hint += "   ·   Rivals start at %d spirits/min and plan every %s–%ss" % [
		Battle.BOT_SPIRITS_PER_MINUTE[difficulty], str(pace.x).trim_suffix(".0"), str(pace.y).trim_suffix(".0")]
	var opening: int = Battle.ATTACK_AFTER[difficulty]
	if opening > 0:
		hint += ("   ·   Neutral targets for %ds" if area_control else "   ·   No raids for %ds") % opening
	return hint

func _stepper(at: Vector2, label: String, value: String, less: String, more: String,
		icon: int, can_less: bool, can_more: bool) -> void:
	var caption := label.to_upper()
	var half := bold.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x/2
	_icon(icon,at+Vector2(139-half,29),20)
	_text(caption,at+Vector2(158,29),15,GOLD,bold)
	_text(value,at+Vector2(144,67),27,LIGHT,SERIF)
	for side in [-1,1]:
		var id := more if side>0 else less
		var point := at + Vector2(144+side*108,62)
		var enabled := can_more if side>0 else can_less
		if enabled:
			buttons[id] = Rect2(point-Vector2(25,33),Vector2(50,66))
		if hovered == id:
			draw_circle(point,21,Color("ffffff1c"),true,-1,true)
		var tip := point+Vector2(side*3,0)
		draw_polyline([tip-Vector2(side*8,9),tip,tip-Vector2(side*8,-9)],
			GOLD if enabled else Color("ffffff3d"),2.6,true)

func _match_menu() -> void:
	var paused := mode == Mode.PAUSE
	var c := size/2
	var at := c - Vector2(292,300)
	_panel(Rect2(at,Vector2(584,600)),true)
	var title := "Paused" if paused else result
	if paused:
		_icon(Icon.PAUSE,at+Vector2(292,46),32)
	else:
		_icon(Icon.CUP if result=="Victory" else Icon.SHIELD,at+Vector2(292,46),40)
	_text(title,at+Vector2(292,103),52,IVORY,SERIF)
	var mode_label := "Area Control   ·   " if area_control else ""
	_text(mode_label+Battle.Difficulty.keys()[difficulty].capitalize()+" difficulty",at+Vector2(292,154),18,MUTED)
	var h := game.houses[0]
	var rank := 1 if result=="Victory" else game.remaining+1
	var labels := ["Time","Standing" if paused else "Rank","Kills"]
	var values := [_clock(),"%d / %d" % [game.remaining if paused else rank,game.houses.size()],str(h.kills)]
	for i in 3:
		var slot := at+Vector2(122+i*170,205)
		_text(labels[i].to_upper(),slot,15,GOLD,bold)
		_text(values[i],slot+Vector2(0,35),25,LIGHT)
		if i<2:
			draw_line(slot+Vector2(85,-6),slot+Vector2(85,44),LINE)
	_button("primary","Resume" if paused else "Play again",Rect2(at+Vector2(58,282),Vector2(468,66)),true,-1,23)
	_button("help","How to play",Rect2(at+Vector2(58,362),Vector2(228,54)),false,Icon.BOOK)
	_button("settings","Settings",Rect2(at+Vector2(298,362),Vector2(228,54)),false,Icon.SETTINGS)
	_button("quit","End match" if paused else "Main menu",Rect2(at+Vector2(58,430),Vector2(468,54)))
	draw_line(at+Vector2(58,514),at+Vector2(526,514),LINE)
	var totals := "Battles  %d     ·     Wins  %d     ·     Kills  %d" % [profile.get_value("stats","matches",0),
		profile.get_value("stats","wins",0),profile.get_value("stats","kills",0)]
	_text(totals, at+Vector2(292,554),17,MUTED)

func _heading(title: String, center: Vector2) -> void:
	var half := SERIF.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,42).x/2
	_text(title,center,42,IVORY,SERIF)
	for side in [-1,1]:
		var p := center + Vector2(side*(half+24),0)
		_diamond(p,5)
		draw_line(p,p+Vector2(side*76,0),BRASS)

func _unit_choice(i: int, box: Rect2) -> void:
	var id: String = "unit_" + UnitArt.NAMES[i]
	var chosen := i == unit_type
	var over := hovered == id
	if not updater.busy():
		buttons[id] = box
	var center := box.get_center()
	var sky := Rect2(box.position,Vector2(box.size.x,box.size.y-50))
	var origins := [Vector2(485,226), Vector2(765,245), Vector2(1130,190), Vector2(310,312), Vector2(820,230)]
	draw_texture_rect_region(COVER,sky,Rect2(origins[i],sky.size*2.0))
	draw_texture_rect(_wash(Color("1d305272"),Color("ffe2b79e")),sky,false)
	var lift := -5 if over else 0
	var base := Rect2(center+Vector2(-66,-103+lift),Vector2(149,149))
	var unit := Rect2(center+Vector2(-84,-19+lift),Vector2(80,80))
	draw_texture_rect(UnitArt.BASES[i],base,false)
	if i == UnitArt.Type.BIG_SHADOW:
		draw_texture_rect(UnitArt.WOLF,Rect2(unit.position+Vector2(-4,34),Vector2(90,47)),false,UnitArt.SHADE)
		unit = unit.grow(-13)
		unit.position += Vector2(24,-14)
	draw_texture_rect_region(UnitArt.SPIRITS,unit.grow(12),UnitArt.portrait(i))
	draw_rect(Rect2(box.position.x,box.end.y-50,box.size.x,50), Color("883424") if chosen else TILE)
	_text(UnitArt.NAMES[i],Vector2(center.x,box.end.y-25),20,IVORY if chosen else LIGHT,bold)
	draw_rect(box,GOLD if chosen or over else LINE,false,3 if chosen else 1)
	if chosen:
		var p := box.position+Vector2(24,24)
		draw_circle(p,16,Color("8e241c"),true,-1,true)
		draw_circle(p,16,GOLD,false,1.7,true)
		_icon(Icon.CHECK,p,19,IVORY)

func _toggle(id: String, label: String, active: bool, icon: int, at: Vector2) -> void:
	var box := Rect2(at,Vector2(495,74))
	if not updater.busy():
		buttons[id] = box
	_plate(box,TILE if id==hovered else Color("192c3d"),Color("142334"),GOLD if id==hovered else LINE)
	_icon(icon,at+Vector2(38,37),26)
	_left(label,at+Vector2(68,37),20)
	_right("On" if active else "Off",at+Vector2(390,37),18,IVORY if active else MUTED)
	var switch := at+Vector2(439,37)
	draw_line(switch-Vector2(15,0),switch+Vector2(15,0),GOLD if active else Color("526272"),27,true)
	for side in [-1,1]:
		draw_circle(switch+Vector2(side*15,0),13.5,GOLD if active else Color("526272"),true,-1,true)
	draw_circle(switch+Vector2(15 if active else -15,0),10,INK if active else LIGHT,true,-1,true)

func _settings() -> void:
	var at := size/2 - Vector2(557,373)
	_panel(Rect2(at,Vector2(1114,746)),true)
	_heading("Settings",at+Vector2(557,67))
	_left("Unit type",at+Vector2(54,141),25,IVORY,SERIF)
	_right("Changes your spirits and sanctuary. All five play the same.",at+Vector2(1060,141),17,MUTED)
	for i in UnitArt.NAMES.size():
		_unit_choice(i,Rect2(at+Vector2(54+i*204,173),Vector2(190,240)))
	_toggle("sound","Sound effects",sound,Icon.SOUND,at+Vector2(54,441))
	_toggle("fullscreen","Fullscreen",DisplayServer.window_get_mode()==DisplayServer.WINDOW_MODE_FULLSCREEN,
		Icon.DISPLAY,at+Vector2(565,441))
	_icon(Icon.UPDATE,at+Vector2(92,575),26)
	_left(updater.build_label(),at+Vector2(122,560),19,IVORY,bold)
	var paused := previous_mode == Mode.PAUSE
	var ready := updater.phase == GameUpdater.Phase.READY
	var box := Rect2(at+Vector2(752,547),Vector2(308,56))
	var status := updater.status
	if updater.busy():
		var progress := updater.progress()
		draw_rect(box,INK)
		draw_rect(Rect2(box.position,Vector2(box.size.x*progress,box.size.y)),Color("78562d"))
		if updater.phase == GameUpdater.Phase.DOWNLOADING:
			_text("%d%%" % int(progress*100),box.get_center(),18)
		else:
			_text("Please wait…",box.get_center(),18,MUTED)
	else:
		var label := "Update after battle" if paused else "Update and restart"
		_button("update","Cancel pending update" if ready else label,box)
	if status == "":
		status = "Installs when you return to the main menu." if paused else "Restarts only if a new build is available."
	_left(status,at+Vector2(122,589),17,MUTED)
	if updater.phase != GameUpdater.Phase.INSTALLING:
		_button("back","Cancel" if updater.busy() else "Back",Rect2(at+Vector2(407,643),Vector2(300,58)),true)

func _tabs(at: Vector2) -> void:
	for i in GUIDE_TABS.size():
		var box := Rect2(at+Vector2(308*i,0),Vector2(300,54))
		var id := "guide"+str(i)
		buttons[id] = box
		_plate(box,TILE if guide==i or hovered==id else INK,INK,GOLD if guide==i else LINE)
		_text(GUIDE_TABS[i],box.get_center(),20,GOLD if guide==i else LIGHT,bold)

func _lesson(i: int, box: Rect2) -> void:
	var center := box.get_center()
	_plate(box,TILE,Color("111e2c"),LINE,10)
	var p := center-Vector2(0,84)
	draw_circle(p,100,Color("f6c1770d"),true,-1,true)
	draw_circle(p,90,Color("ffcc7c42"),false,1,true)
	if i==0:
		draw_texture_rect(UnitArt.BASES[unit_type],Rect2(p-Vector2(85,92),Vector2(170,170)),false)
	elif i==1:
		draw_set_transform(p,0,Vector2(1,0.64))
		draw_circle(Vector2.ZERO,74,Color("f6c46635"),true,-1,true)
		draw_circle(Vector2.ZERO,74,GOLD,false,3,true)
		draw_set_transform(Vector2.ZERO)
		_reward(p,"+%.1f/s" % House.WELL_INCOME[0])
		for side in [-1,1]:
			_diamond(p+Vector2(side*74,0),7)
	else:
		var kind := unit_type
		for j in 3:
			var width := 116 if j==2 else 78
			var offset: Vector2 = [Vector2(-55,-20),Vector2(54,-20),Vector2(0,23)][j]
			var rect := Rect2(p+offset-Vector2.ONE*width/2,Vector2.ONE*width)
			draw_texture_rect_region(UnitArt.SPIRITS,rect.grow(11),UnitArt.portrait(kind))
	_text(["Defend home","Claim gold","Break their stone"][i],center+Vector2(0,57),25,IVORY,SERIF)
	var tips := [
		["Your red sanctuary spawns","spirits. Keep some home","to fend off raids."],
		["Point at a ring and press 1.","Leave a spirit there to earn","gold for army upgrades."],
		["Point at a rival and press 3","to send everyone at home.","Be the last sanctuary standing."]]
	for j in 3:
		_text(tips[i][j],center+Vector2(0,110+28*j),17,LIGHT)

func _reference(at: Vector2, heading: String, rows: Array) -> void:
	_left(heading,at,25,IVORY,SERIF)
	for i in rows.size():
		var p := at+Vector2(0,48+47*i)
		draw_line(p-Vector2(0,23),p+Vector2(482,-23),LINE)
		_left(rows[i][0],p,17,GOLD,bold)
		_left(rows[i][1],p+Vector2(144,0),17,LIGHT)

func _help() -> void:
	var at := size/2 - Vector2(557,383)
	_panel(Rect2(at,Vector2(1114,766)),true)
	_heading("How to play",at+Vector2(557,62))
	_tabs(at+Vector2(99,112))
	var left := at+Vector2(52,220)
	var right := at+Vector2(580,220)
	if area_control:
		_area_help(left,right)
		_button("back","Back",Rect2(at+Vector2(407,668),Vector2(300,58)),true)
		return
	match guide:
		0:
			for i in 3:
				_lesson(i,Rect2(at+Vector2(52+342*i,195),Vector2(326,440)))
		1:
			_reference(left,"Point and send",[
				["1   Send one","One spirit from home or a flag"],
				["2   Send half","Half the ready spirits, rounded up"],
				["3   Send all","Everyone ready at home or a flag"],
				["4   All in","Everyone, including ring guards"],
				["R   Regroup","Leave one guard per occupied ring"],
				["C   Rally","New spirits go here. Aim home to reset."],
				["X   Retreat","Return now and reset rally"],
				["Split forces","Press 2, then 3 at a second target"]])
			_reference(right,"Command flags",[
				["F   Pick flag","Point at a flag on the field or minimap"],
				["Tab   Cycle","Keep aiming and switch groups"],
				["1–3   Send","Aim to send from the gold flag"],
				["After sending","Use home again. Rings keep a guard."],
				["WASD / Space","Pan / return to your sanctuary"],
				["Minimap","Drag to pan. Hover for details."],
				["Esc","Cancel a command or pause / resume"],
				["F11","Toggle fullscreen"]])
		2:
			_reference(left,"Gold and upgrades",[
				["Income","1 gold/s from your sanctuary"],
				["First four rings","+0.5, 0.4, 0.3 and 0.2 gold/s"],
				["Contested","Pays nobody until one army remains"],
				["Stone damage","Share 30 gold per sanctuary"],
				["Price","6 gold, then +1 every five levels"],
				["Click / Alt + 1–6","Buy a level or override auto-buy"],
				["Shift + click","Buy up to five levels in Manual"],
				["Auto-buy","Pick a build or set a custom order"]])
			_reference(right,"On the battlefield",[
				["Shields","Candles recharge after 15s of peace"],
				["Stone","Lost health never recovers"],
				["Spawn speed","Slows above 150, stops at 200"],
				["Upgrade gains","Diminish after 60 levels per stat"],
				["Lakes / ridges","Block movement and sight"],
				["Raid timers","Estimate arrival before any fights"],
				["Rival diamonds","Dots show 1–8, 9–16 or 17+ guards"],
				["Ring markers","A check is yours. Swords mean a fight."]])
	_button("back","Back",Rect2(at+Vector2(407,668),Vector2(300,58)),true)

func _area_help(left: Vector2, right: Vector2) -> void:
	match guide:
		0:
			_reference(left,"Take the map",[
				["Start","Your five spirits guard one red area."],
				["Choose","Point at your area and press Q."],
				["Expand","Point at neutral land and press E."],
				["Capture","Hold it alone for three seconds."],
				["Recruit","Owned areas spawn even when empty."],
				["Borders","Cross at the marked passages."],
				["Terrain","Lakes and ridges close a border."],
				["Win","Eliminate every rival army."]])
			_reference(right,"Time your attack",[
				["Contact","Enemies in one area always fight."],
				["Reinforce","No one leaves until the fight ends."],
				["Contested","Combat pauses capture progress."],
				["Watch out","Defenders spawn until you take over."],
				["Wipeout","Lose all attackers and progress resets."],
				["Survival","Lose all land and you can still fight."],
				["Elimination","Lose both land and your last spirit."],
				["Victory","The last army claims the whole map."]])
		1:
			_reference(left,"Point and press",[
				["Q   Select","Toggle one or more source areas."],
				["E   Send","Send stationed spirits to the pointer."],
				["R   All in","Redirect your entire army."],
				["Selection","Sending clears your selection."],
				["WASD","Pan the camera."],
				["Space","Jump to the pointer on the minimap."],
				["Off minimap","Space returns to your start."],
				["Esc / F11","Pause or resume / toggle fullscreen"]])
			_reference(right,"On the march",[
				["Both maps","Hover and press a key. No clicks."],
				["Passing troops","Keep marching unless you press R."],
				["New recruits","Stay behind until ordered."],
				["Routes","Cross as few borders as possible."],
				["Ties","Prefer friendly land, then distance."],
				["Fighters","Finish combat and capture first."],
				["En route","Capture each area and continue."],
				["Arrows","Show the next border crossing."]])
		2:
			_reference(left,"Army upgrades",[
				["Income","1 gold per second at any size"],
				["Upgrades","Apply to every area and spirit."],
				["Price","6 gold, then +1 every five levels"],
				["Click / Alt + 1–6","Buy a level or override auto-buy"],
				["Shift + click","Buy up to five levels in Manual"],
				["Auto-buy","Pick a build or set a custom order"]])
			_reference(right,"Local recruitment",[
				["1 area","12 spirits/min, army limit 100"],
				["4 areas","24 spirits/min, army limit 200"],
				["16 areas","48 spirits/min, army limit 400"],
				["Production","Shared equally across your areas."],
				["Slowdown","Begins at 75% of your army limit."],
				["Over the limit","Keep survivors. Recruitment pauses."],
				["Capture","The new owner starts a fresh timer."],
				["Timers","Only your own timers are visible."]])

func _custom_build() -> void:
	var at := size/2-Vector2(416,304)
	_panel(Rect2(at,Vector2(832,608)),true)
	_heading("Custom build",at+Vector2(416,68))
	_text("Pick upgrades in order. Click again to remove one.",at+Vector2(416,125),19,MUTED)
	for i in House.STATS.size():
		var box := Rect2(at+Vector2(52+246*(i%3),166+132*(i/3)),Vector2(236,120))
		var slot := picks.find(i)
		var id := "pick"+str(i)
		buttons[id] = box
		_plate(box,Color("624730") if slot>=0 else TILE,INK,GOLD if hovered==id or slot>=0 else LINE)
		_icon(i,box.get_center()-Vector2(0,18),42,ACCENTS[i])
		_text(House.STATS[i],box.get_center()+Vector2(0,30),20)
		if slot>=0:
			var p := box.position+Vector2(27,27)
			draw_circle(p,15,GOLD,true,-1,true)
			_text(str(slot+1),p,18,INK,bold)
	_text("Auto-buy spends available gold and repeats this order.",at+Vector2(416,463),18,GOLD)
	_button("cancel_build","Cancel",Rect2(at+Vector2(52,504),Vector2(354,60)))
	var apply := Rect2(at+Vector2(426,504),Vector2(354,60))
	if picks.is_empty():
		_plate(apply,INK,INK,LINE)
		_text("Pick at least one",apply.get_center(),18,MUTED)
	else:
		_button("apply_build","Apply",apply,true)
