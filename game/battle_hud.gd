class_name BattleHUD
extends GameCanvas

const Build = House.Build
const Stat = House.Stat
const SEND := {
	"1": Battle.Dispatch.ONE, "2": Battle.Dispatch.HALF, "3": Battle.Dispatch.HOME,
	"4": Battle.Dispatch.ALL_IN, "R": Battle.Dispatch.REGROUP,
}
const COMMANDS := {
	"1": ["Send one", "Send one spirit from home to claim a ring"],
	"2": ["Send half", "Send half the spirits at home, rounded up"],
	"3": ["Send all", "Send every available spirit at home"],
	"4": ["All in", "Send everyone, including ring guards"],
	"R": ["Regroup", "Send everyone except one guard per ring"],
	"C": ["Rally", "Send future spirits here. Aim at home to reset."],
	"X": ["Retreat", "Bring everyone home and reset the rally point"],
}
const EFFECTS := [
	"Increase maximum spirit health.",
	"Spawn new spirits faster.",
	"Shorten the time between strikes.",
	"Deal more damage per strike.",
	"Recover health even in combat.",
	"Raise the chance of double damage.",
]
var game: Battle
var board: Battlefield
var notice := ""
var expires := 0.0
var minimap := Rect2()
var atlas := FieldAtlas.new(self)
var pending := ""
var source := Vector2.INF
var flag_boxes: Dictionary[Vector2, Rect2] = {}
var label_boxes: Array[Rect2] = []
var danger_until := 0.0
var raids_expanded := false
var hud_panels: Array[Rect2] = []
var deck := Rect2()
var resources := Rect2()
var map_frame := Rect2()

func can_target(point: Vector2) -> bool:
	if minimap.has_point(point):
		return true
	for rect in hud_panels:
		if rect.has_point(point):
			return false
	return Rect2(Vector2.ZERO,size).has_point(point)

# F accepts the whole badge and the ground around its pole. Aiming an
# order uses a smaller radius so nearby ground remains reachable.
func flag_at(pixel: Vector2, forces: Battle.Forces, picking := true) -> Vector2:
	if forces.flags.is_empty() or not can_target(pixel):
		return Vector2.INF
	var mini := minimap.has_point(pixel)
	var boxes := atlas.flag_boxes if mini else flag_boxes
	var best := (15.0 if mini else 52.0) if picking else (5.0 if mini else 28.0)
	var result := Vector2.INF
	for at in forces.flags:
		var anchor := minimap.position + at / Field.SIZE * minimap.size if mini else board.pos(at)
		var distance := pixel.distance_to(anchor)
		if boxes.has(at):
			var box := boxes[at]
			if box.has_point(pixel):
				return at
			if picking:
				distance = minf(distance, pixel.distance_to(box.get_center()))
		if distance < best:
			best = distance
			result = at
	return result

func flash(message: String, seconds := 2.0) -> void:
	notice = message
	expires = game.elapsed + seconds

func _clock() -> String:
	return "%02d:%02d" % [int(game.elapsed) / 60, int(game.elapsed) % 60]

func _bonus(h: House, stat: int, extra := 0) -> String:
	var value := h.bonus(stat, extra)
	if stat == Stat.REGEN:
		return "%.2f HP/s" % value
	return "%.2f%%" % (100 * value)

func _hud() -> void:
	var h := game.houses[0]
	var forces := null if game is Conquest else game.forces()
	label_boxes.clear()
	var width := minf(1584,size.x-32)
	var left := (size.x-width)/2
	var bottom := size.y-10
	map_frame = Rect2(left,bottom-198,264,198)
	minimap = map_frame.grow(-8)
	deck = Rect2(left+274,bottom-150,width-274,150)
	resources = Rect2(16,16,638,62)
	hud_panels.assign([resources,map_frame,deck])
	_resources(h)
	if game is Conquest:
		var p := get_local_mouse_position()
		var at := (p-minimap.position)/minimap.size*Field.SIZE if minimap.has_point(p) else board.ground.pick(p,size)
		board.pointed_area = game.territories.nearest(at) if can_target(p) and Rect2(Vector2.ZERO,Field.SIZE).has_point(at) else -1
	_plate(map_frame,TILE,INK,BRASS,8)
	atlas.draw(board,minimap,forces,source)
	_map_status(h)
	_plate(deck,Color("1b3042fc"),Color("0b1623fc"),BRASS,9)
	var orders_width := roundf(deck.size.x * 0.437)
	var divider := deck.position.x+orders_width
	draw_line(Vector2(divider,deck.position.y+12),Vector2(divider,bottom-12),LINE)
	if game is Conquest:
		_area_orders(game,deck.position+Vector2(12,4),orders_width-24)
	_upgrades(h,Vector2(divider+12,deck.position.y+4),deck.end.x-divider-24)
	if game is Conquest:
		_area_labels(game)
		return
	_incoming()
	if game.elapsed < danger_until:
		var warning := Rect2(16,87,334,42)
		hud_panels.append(warning)
		_plate(warning,Color("802d29"),Color("4e1b21"),Color("ffb888"))
		_icon(Icon.ALERT,warning.position+Vector2(23,21),21)
		_left("Home under attack   ·   X to retreat",warning.position+Vector2(43,21),16,IVORY,bold)
	_map_labels()
	var over := _command_flags(forces)
	_orders(deck.position+Vector2(12,4),orders_width-24,forces,over)

func _resources(h: House) -> void:
	_panel(resources)
	var at := resources.position+Vector2(0,31)
	coin(at+Vector2(31,0),30)
	_left(str(h.whole_gold()),at+Vector2(56,-11),21,GOLD,bold)
	_left("+%.1f/s" % h.income(),at+Vector2(56,12),16,GOLD)
	_icon(Icon.ARMY,at+Vector2(162,0),26,IVORY)
	_left("%d spirits" % h.army.size(),at+Vector2(185,-11),19,LIGHT)
	var speed := h.spawn_multiplier()
	var spawn := "+%.1f/min" % (60.0/h.interval()) if speed>0 else "Spawning paused"
	if speed>0 and speed<1:
		spawn = "Spawn speed %d%%" % roundi(speed*100)
	_left(spawn,at+Vector2(185,12),15 if speed<1 else 16,GOLD if speed<1 else MUTED)
	if game.territories:
		_icon(Icon.FLAG,at+Vector2(351,-12),19,IVORY)
		_left("1 area" if h.land==1 else "%d areas" % h.land,at+Vector2(370,-12),17,IVORY)
		_icon(Icon.ARMY,at+Vector2(351,12),19,MUTED)
		_left("Limit %d" % h.army_limit(),at+Vector2(370,12),17,LIGHT)
	else:
		_icon(Icon.STONE,at+Vector2(351,-12),19,IVORY)
		_left("Stone %d" % ceili(h.hp),at+Vector2(370,-12),17,IVORY)
		_icon(Icon.SHIELD,at+Vector2(351,12),19,Color("90dff4"))
		_left("Shield %d" % ceili(h.shield),at+Vector2(370,12),17,LIGHT)
	_icon(Icon.TIME,at+Vector2(505,-12),18,IVORY)
	_left(_clock(),at+Vector2(523,-12),18,IVORY,bold)
	_icon(Icon.SHRINE,at+Vector2(505,12),19,MUTED)
	_left("%d standing" % game.remaining,at+Vector2(523,12),17,LIGHT)
	for x in [135,328,482]:
		draw_line(at+Vector2(x,-14),at+Vector2(x,14),LINE)
	_button("help","Controls",Rect2(size.x-302,16,145,54),false,Icon.BOOK,17)
	_button("pause","Pause",Rect2(size.x-147,16,131,54),false,Icon.PAUSE,17)

	hud_panels.append(buttons["help"])
	hud_panels.append(buttons["pause"])

func _map_status(h: House) -> void:
	# Keep map intelligence separate from orders, including while aiming.
	var y := map_frame.position.y
	for message: String in [h.shield_status(), atlas.hint]:
		if message.is_empty():
			continue
		y -= 42
		var width := ThemeDB.fallback_font.get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x + 32
		var box := Rect2(map_frame.position.x,y,maxf(map_frame.size.x,width),36)
		hud_panels.append(box)
		_plate(box,TILE,INK,BRASS)
		_text(message,box.get_center(),17,IVORY if message==atlas.hint else GOLD)

func _orders(at: Vector2, width: float, forces: Battle.Forces, over: Vector2) -> void:
	var row := at + Vector2(width/2,13)
	if pending!="":
		_text("%s   ·   Click a destination   ·   Esc cancels" % COMMANDS[pending][0],row,17,GOLD,bold)
	elif source != Vector2.INF:
		var flag: Battle.Flag = forces.flags.get(source)
		var info := "Flag lost   ·   Tab to switch   ·   Esc for home"
		if flag and flag.ready.is_empty():
			info = "Guard stays here   ·   Tab to switch   ·   Esc for home"
		elif flag:
			var rival := game.field.homes.find(source)
			var name := "Ring" if game.field.well_at(source) else "Flag"
			if rival > 0:
				name = "Rival %d" % (rival+1)
			info = "%s   ·   %d ready" % [name,flag.ready.size()]
			if flag.guarded:
				info += "   ·   1 guard"
			info += "   ·   1–3 send   ·   Esc cancels"
		_text(info,row,16,GOLD,bold)
	elif game.elapsed<expires:
		_text(notice,row,17,GOLD,bold)
	elif hovered in COMMANDS:
		_text(COMMANDS[hovered][1],row,17,IVORY)
	elif forces.flags.is_empty() and notice.is_empty() and game.elapsed<5:
		_text("Point at a gold ring and press 1 to send a spirit",row,17,GOLD,bold)
	else:
		if forces.flags.is_empty():
			_left("Orders",at+Vector2(2,13),19,IVORY,bold)
		elif over!=Vector2.INF:
			_left("F  Pick flag (%d)   ·   Tab  Cycle" % forces.flags[over].count(),at+Vector2(2,13),16,FieldAtlas.FLAG_COLOR,bold)
		else:
			_left("F  Pick flag    ·    Tab  Cycle",at+Vector2(2,13),16,IVORY,bold)
		_right("%d ready at home" % forces.home.size(),at+Vector2(width-2,13),16,MUTED)

	var step := (width+6)/4
	var keys := ["1","2","3","4","R","C","X","home"]
	for index in keys.size():
		var id: String = keys[index]
		var box := Rect2(at+Vector2((index%4)*step,30+(index/4)*56),Vector2(step-6,51))
		buttons[id] = box
		var active: bool = pending==id or (pending=="" and source!=Vector2.INF and id in ["1","2","3"])
		var bg := Color("75412b") if active else TILE
		if hovered==id:
			bg = bg.lightened(0.10)
		_plate(box,bg,Color("45251b") if active else INK,GOLD if active or hovered==id else Color("ffffff20"),4)
		var home: bool = id=="home"
		var w := 58 if home else 25
		var p := box.position+Vector2(10,15)
		_keycap("Space" if home else id,p+Vector2(w/2,0),w,GOLD if not home else MUTED)
		var title: String = "Home" if home else COMMANDS[id][0]
		var count := -1
		if id in SEND:
			count = forces.group(SEND[id],source).size()
			_right(str(count),p+Vector2(box.size.x-22,0),19,IVORY if count else MUTED,bold)
		else:
			var icon: int = {"C":Icon.FLAG,"X":Icon.RECALL,"home":Icon.HOME}[id]
			_icon(icon,p+Vector2(box.size.x-31,0),20,Color("ff9880") if id=="X" else IVORY)
		_text(title,box.get_center()+Vector2(0,10),17,LIGHT if count!=0 else MUTED)

func _upgrades(h: House, at: Vector2, width: float) -> void:
	var manual := h.build == Build.MANUAL
	var amount := House.BATCH if manual and Input.is_key_pressed(KEY_SHIFT) else 1
	var upcoming := h.next_stat()
	_left("Upgrades",at+Vector2(2,13),19,IVORY,bold)
	_left("Lv %d" % h.total_levels(),at+Vector2(108,13),16,MUTED)
	var status := "Auto-buy off   ·   Shift + click buys up to five"
	if not manual:
		status = "%s   ·   %s %s" % [Build.keys()[h.build].capitalize(),"Once" if h.one_off>=0 else "Next",House.STATS[upcoming]]
	_right(status,at+Vector2(width,13),16,MUTED if manual else GOLD)
	var step := (width+6)/6
	for i in 6:
		var id := "buy"+str(i)
		var count := h.affordable(i,amount)
		var box := Rect2(at+Vector2(step*i,30),Vector2(step-6,70))
		buttons[id] = box
		var point := box.get_center()
		var tone: Color = ACCENTS[i]
		var edge := GOLD if i == upcoming or hovered==id else (Color(tone,0.64) if i in h.priorities else Color("ffffff20"))
		var bg := Color("304454") if hovered==id else TILE
		_plate(box,bg.lerp(tone,0.09 if count else 0.02),INK,edge,5)
		_icon(i,point+Vector2(-16,-18),27,tone)
		_left(str(h.levels[i]),point+Vector2(7,-18),18,IVORY,bold)
		_text("Regen" if i==Stat.REGEN else House.STATS[i],point+Vector2(0,5),16)
		coin(point+Vector2(-13,24),16,1.0 if count else 0.75)
		_left(str(h.cost(i,maxi(count,1))),point+Vector2(0,24),16,GOLD if count else MUTED,bold)
		if upcoming==i:
			_diamond(Vector2(point.x,box.position.y),5)
	_build_buttons(h.build,at+Vector2(0,105),width)
	if hovered.begins_with("buy") or hovered.begins_with("build"):
		_info(h,int(hovered.right(1)),amount)

func _build_buttons(selected: int, at: Vector2, width: float) -> void:
	var names := Build.keys()
	var widths := PackedFloat32Array()
	var padding := width + 4
	for i in names.size():
		names[i] = names[i].capitalize()
		var w := ThemeDB.fallback_font.get_string_size(names[i],HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
		widths.append(w)
		padding -= w
	var x := 0.0
	for i in names.size():
		var id := "build"+str(i)
		var left := roundf(x)
		x += widths[i] + padding/names.size()
		var box := Rect2(at+Vector2(left,0),Vector2(roundf(x)-left-4,32))
		buttons[id] = box
		var active := selected==i
		var bg := Color("415e72") if hovered==id else TILE
		_plate(box,GOLD if active else bg,Color("dbab60") if active else bg.darkened(0.24),IVORY if active else Color("ffffff20"),4)
		_text(names[i],box.get_center(),16,INK if active else LIGHT,bold if active else null)

func _info(h: House, index: int, amount: int) -> void:
	var purchase := hovered.begins_with("buy")
	var x := minf(buttons[hovered].get_center().x,deck.end.x-212)
	var box := Rect2(x-212,deck.position.y-154,424,142)
	hud_panels.append(box)
	_panel(box)
	var p := box.position+Vector2(22,28)
	if purchase:
		var count := maxi(1,h.affordable(index,amount))
		_icon(index,p+Vector2(12,0),27,ACCENTS[index])
		_left(House.STATS[index],p+Vector2(36,0),21,IVORY,bold)
		_keycap("Alt + %d" % (index+1),p+Vector2(341,0),82)
		_left(EFFECTS[index],p+Vector2(0,32),17,MUTED)
		_left("%s   →   %s" % [_bonus(h,index),_bonus(h,index,count)],p+Vector2(0,61),19,LIGHT)
		var action := "Buy %d for %d gold" % [count,h.cost(index,count)]
		if h.build != Build.MANUAL:
			action = "Cancel queued purchase" if h.one_off==index else "Buy once, then resume auto-buy"
		elif h.whole_gold()<h.price(index):
			action = "Need %d more gold" % (h.price(index)-h.whole_gold())
		_left(action,p+Vector2(0,90),17,GOLD)
	else:
		_left("Auto-buy   ·   "+Build.keys()[index].capitalize(),p,21,IVORY,bold)
		var hint := "Lowest level first. Ties follow this order."
		if index==Build.MANUAL:
			hint = "Stop auto-buy and keep your levels."
		elif index==Build.CUSTOM:
			hint = "Pause to choose your own upgrade order."
		_left(hint,p+Vector2(0,36),17,MUTED)
		if index==Build.MANUAL or index==Build.CUSTOM:
			_left("Shift + click buys up to five." if index==Build.MANUAL else "Apply to repeat the cycle.",p+Vector2(0,79),17,GOLD)
		else:
			var order: Array = House.PRESETS[index]
			var spacing := minf(128,384.0/order.size())
			for i in order.size():
				var slot := p+Vector2(190+spacing*(i+0.5-order.size()/2.0),72)
				_icon(order[i],slot,32,ACCENTS[order[i]])
				var label: String = ["Health","Spawn","Attack","Damage","Regen","Crit"][order[i]]
				_text(label,slot+Vector2(0,26),14,LIGHT)
				if i<order.size()-1:
					_icon(Icon.ARROW,slot+Vector2(spacing/2,0),16,MUTED)

func _incoming() -> void:
	if game.incoming.size() <= 4:
		raids_expanded = false
	if game.incoming.is_empty():
		return
	var teams := game.incoming.keys()
	teams.sort_custom(func(a: int,b: int): return game.incoming[a].eta < game.incoming[b].eta)
	# Four lines fit without covering a flank. Keep every raid on the minimap.
	var many := teams.size() > 4
	var shown := 3 if many and not raids_expanded else teams.size()
	var at := Vector2(size.x-302,82)
	var box := Rect2(at,Vector2(286,45+shown*32+(41 if many else 0)))
	hud_panels.append(box)
	_plate(box,Color("4a242cfa"),Color("211d2bfa"),Color("f09b6d"))
	_icon(Icon.ALERT,at+Vector2(24,22),19,Color("ffbb84"))
	_left("Incoming",at+Vector2(42,22),17,IVORY,bold)
	_right("Arrival",at+Vector2(269,22),15,IVORY)
	draw_line(at+Vector2(15,39),at+Vector2(270,39),LINE)
	for i in shown:
		var team: int = teams[i]
		var wave := game.incoming[team]
		var row := at+Vector2(0,57+i*32)
		_diamond(row+Vector2(23,0),7,Battlefield.PALETTE[team].lightened(0.18))
		_left("Rival %d" % (team+1),row+Vector2(40,0),16,LIGHT)
		_icon(Icon.ARMY,row+Vector2(118,0),18,MUTED)
		_left(str(wave.count),row+Vector2(134,0),16)
		_right("At home" if wave.eta<=0 else "~%ds" % ceili(wave.eta),row+Vector2(269,0),17,GOLD,bold)
	if many:
		var row := at + Vector2(0,62+shown*32)
		var count := 0
		for i in range(0 if raids_expanded else shown,teams.size()):
			count += game.incoming[teams[i]].count
		buttons["raids"] = box
		var foot := Rect2(row+Vector2(8,-18),Vector2(270,36))
		_plate(foot,Color("68483e") if hovered=="raids" else Color("423139"),Color("342530"),LINE,4)
		var label := "%d raids" % teams.size() if raids_expanded else "%d more" % (teams.size()-shown)
		_left(label,row+Vector2(18,0),16,IVORY)
		_icon(Icon.ARMY,row+Vector2(118,0),18,MUTED)
		_left(str(count),row+Vector2(134,0),16)
		_right("Collapse" if raids_expanded else "Show all",row+Vector2(246,0),16,GOLD,bold)
		var tip := row+Vector2(260,0)
		var dy := -3 if raids_expanded else 3
		draw_polyline([tip+Vector2(-6,-dy),tip+Vector2(0,dy),tip+Vector2(6,-dy)],GOLD,2,true)

func _command_flags(forces: Battle.Forces) -> Vector2:
	flag_boxes.clear()
	for at in forces.flags:
		var p := board.pos(at)
		if not can_target(p) or minimap.has_point(p):
			continue
		# Keep badges clear of the fight, income labels and other flags.
		var span := 108 if game.field.homes.has(at) or game.field.well_at(at) else 50
		for offset: Vector2 in [Vector2(span,-56),Vector2(-span,-56),Vector2(span,46),Vector2(-span,46)]:
			var box := Rect2((p+offset-Vector2(33,16)).round(),Vector2(66,32))
			if _label_opacity(box)<0.8 or label_boxes.any(func(r: Rect2): return r.intersects(box.grow(3))):
				continue
			flag_boxes[at] = box
			label_boxes.append(box)
			break
	var over := flag_at(get_local_mouse_position(),forces)
	if over!=Vector2.INF and over!=source and minimap.has_point(get_local_mouse_position()):
		var anchor := minimap.position + over / Field.SIZE * minimap.size
		draw_circle(anchor,11,FieldAtlas.FLAG_COLOR,false,1.5,true)
	for at in flag_boxes:
		var p := board.pos(at)
		var box := flag_boxes[at]
		var center := box.get_center()
		var color := GOLD if at==source else FieldAtlas.FLAG_COLOR
		var tip := center - Vector2(signf(center.x-p.x)*28,0)
		draw_line(p,tip,INK,4,true)
		draw_line(p,tip,color,1.8,true)
		draw_circle(p,5,INK,true,-1,true)
		draw_circle(p,3,color,true,-1,true)
		if at==source or at==over:
			_plate(box.grow(3),INK,INK,color,6)
			draw_circle(p,14,color,false,2,true)
		var bg := color if at==source else INK
		_plate(box,bg,bg,color,5)
		_icon(Icon.FLAG,center+Vector2(-18,0),21,INK if at==source else color)
		_text(str(forces.flags[at].count()),center+Vector2(10,0),17,INK if at==source else IVORY,bold)
	return over

# Place world labels after the panels so they respect this frame's layout.
func _map_labels() -> void:
	for h in game.houses:
		if h.hp <= 0:
			continue
		var title := "Home" if h.id == 0 else "%d  ·  %s" % [h.id+1,House.STYLES[h.style]]
		_banner(board.banner_position(h),title,Battlefield.PALETTE[h.id],h)
	for well in game.field.wells:
		var ring := board.rings[well]
		if well.owner == Field.Well.EMPTY and ring.middle < game.elapsed:
			_reward(board.pos(well.center),board.well_label(well),game.elapsed+Battle.DT*board.alpha)
			continue
		var dir := Vector2.UP if ring.side==Vector2.ZERO else ring.side
		var anchor := board.pos(well.center + dir * Field.WELL_RADIUS) + Vector2(0,dir.y*16)
		var label := board.well_label(well)
		if well.owner >= 0:
			label = ("Yours  ·  " if well.owner == 0 else "Rival %d  ·  " % (well.owner+1)) + label
		_banner(anchor,label,Battlefield.well_color(well),null,ring)

func _reward(center: Vector2, caption: String, time := 0.0) -> void:
	# Keep the rate visible when just the coin passes under a panel, or vice versa.
	var fade := _label_opacity(Rect2(center-Vector2(17,33),Vector2(34,38)))
	if fade > 0:
		coin(center-Vector2(0,14+2*sin(time*4)),34,fade)
	_banner(center+Vector2(0,21),caption,Battlefield.WELL_GOLD)

# Fade near the viewport and panel edges instead of clipping the text.
func _label_opacity(box: Rect2) -> float:
	var margin := box.position.min(size-box.end)
	# A screen edge needs less breathing room than another panel.
	var gap := minf(margin.x,margin.y)*2
	for panel in hud_panels:
		if gap <= 6:
			return 0.0
		var distance := (panel.position-box.end).max(box.position-panel.end)
		gap = minf(gap,maxf(distance.x,distance.y))
	return smoothstep(6,22,gap)

func _banner(at: Vector2, label: String, color: Color, h: House = null, ring: Battlefield.RingView = null) -> void:
	if not Rect2(Vector2.ZERO,size).has_point(at):
		return
	var font := ThemeDB.fallback_font
	var half := ceilf(font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x/2)+16
	var recharge := h and h.id != 0 and h.shield < House.MAX_SHIELD
	if h:
		half = maxf(half,59)
	elif ring and ring.counts.size()==2:
		half += 46
	if ring:
		at.x += ring.side.x * (half+6)
	var bounds := Rect2(at-Vector2(half,15),Vector2(2*half,56 if recharge else 34))
	var fade := _label_opacity(bounds)
	if fade == 0:
		return
	label_boxes.append(bounds)
	if ring and ring.side==Vector2.ZERO:
		fade *= 0.3
	var shape := PackedVector2Array([at+Vector2(-half,0),at+Vector2(12-half,-14),at+Vector2(half-12,-14),
		at+Vector2(half,0),at+Vector2(half-12,14),at+Vector2(12-half,14),at+Vector2(-half,0)])
	draw_colored_polygon(shape.slice(0,6),Color(Battlefield.INK,fade))
	draw_polyline(shape,Color(BRASS,fade),1.5,true)
	draw_string(font,at+Vector2(-half,5),label,HORIZONTAL_ALIGNMENT_CENTER,half*2,16,Color(IVORY,fade))
	var contested := ring and ring.counts.size()>=2
	var bar := Rect2(at.x-half+11,at.y+11,half*2-22,6 if h or contested else 3)
	draw_rect(bar.grow(1),Color(Battlefield.INK,fade))
	if contested:
		_contest(at,bar,ring.counts,fade)
		return
	if h:
		bar.size.x *= h.hp/House.MAX_HP
	draw_rect(bar,Color(color,fade))
	if recharge:
		var origin := at+Vector2(-100,35)
		draw_string_outline(font,origin,h.shield_status(),HORIZONTAL_ALIGNMENT_CENTER,200,14,5,Color(INK,fade))
		draw_string(font,origin,h.shield_status(),HORIZONTAL_ALIGNMENT_CENTER,200,14,Color(GOLD,fade))

# The strip shows actual spirits inside the ring, not an estimate of victory.
func _contest(at: Vector2, bar: Rect2, counts: Dictionary[int,int], fade: float) -> void:
	var teams := counts.keys()
	teams.sort()
	var total := 0
	for team in teams:
		total += counts[team]
	var x := bar.position.x
	for team in teams:
		var color := Color(Battlefield.PALETTE[team],fade)
		var width := bar.size.x*counts[team]/total
		draw_rect(Rect2(x,bar.position.y,width,bar.size.y),color)
		x += width
		if teams.size()==2:
			var side := -1 if team==teams[0] else 1
			_diamond(at+Vector2(side*86,0),6,color)
			_text(str(counts[team]),at+Vector2(side*64,0),16,Color(LIGHT,fade),bold)

func _area_orders(sim: Conquest, at: Vector2, width: float) -> void:
	var ready := sim.ready_count()
	_left("Area Control",at+Vector2(2,13),19,IVORY,bold)
	_right("%d selected   ·   %d ready" % [sim.selected.size(),ready],at+Vector2(width,13),16,GOLD if ready else MUTED)
	var step := (width+6)/3
	for i in 3:
		var box := Rect2(at+Vector2(step*i,32),Vector2(step-6,52))
		var active := i==1 and ready>0
		_plate(box,Color("824031") if active else TILE,INK,GOLD if active else LINE,5)
		_keycap(["Q","E","R"][i],box.position+Vector2(24,26),26,GOLD)
		_left(["Select","Send","All in"][i],box.position+Vector2(47,26),17,IVORY,bold)
		if i>0:
			_right(str(ready if i==1 else sim.houses[0].army.size()),box.end-Vector2(10,26),17,GOLD)
	var hint := "Point at your area and press Q to select it." if sim.houses[0].land else "No land left. Use R to retake an area."
	if not sim.selected.is_empty():
		hint = "Q toggles areas. Point at a destination and press E."
	if sim.elapsed < expires:
		hint = notice
	_left(hint,at+Vector2(2,104),16,IVORY)
	var detail := "Space over the minimap jumps to that spot."
	if board.pointed_area >= 0:
		var a := sim.territories.areas[board.pointed_area]
		detail = "Area %d   ·   " % (a.id+1)
		if a.owner == 0:
			var me := sim.houses[0]
			detail += "%d stationed   ·   " % a.stationed(0)
			detail += "Recruit in %.1fs" % ((1-a.spawn)*me.interval()*me.land) if me.spawn_multiplier()>0 else "Recruitment paused"
		else:
			detail += "Neutral" if a.owner < 0 else "Rival %d" % (a.owner+1)
			if a.troops.is_empty():
				detail += "   ·   Empty"
			elif a.troops.size()==1:
				var n := a.count(a.troops.keys()[0])
				detail += "   ·   1 spirit" if n==1 else "   ·   %d spirits" % n
			else:
				detail += "   ·   Contested"
	_left(detail,at+Vector2(2,129),16,GOLD)

# Try both sides of the formation so the capture clock doesn't cover
# arriving spirits. Keep the label inside the area it describes.
func _area_label_box(center: Vector2, width: float, a: Territories.Area, placed: Array[Rect2]) -> Rect2:
	var pixels := size.x/board.ground.zoom_width
	var best := Rect2()
	var fewest := INF
	for offset in [Vector2(0,4.3),Vector2(0,-5),Vector2(-4.4,0),Vector2(4.4,0),Vector2.ZERO]:
		var at: Vector2 = center+offset*pixels
		var box := Rect2(at-Vector2(width/2,15),Vector2(width,30))
		if _label_opacity(box)<0.4 or placed.any(func(other): return box.grow(6).intersects(other)):
			continue
		if not Geometry2D.is_point_in_polygon(board.ground.pick(at,size),a.polygon):
			continue
		var crowd := 0
		for team in a.troops:
			for u: Spirit in a.troops[team]:
				if box.grow(pixels).has_point(board.pos(u.pos)+Vector2.UP*pixels*0.8):
					crowd += 1
		if crowd < fewest:
			fewest = crowd
			best = box
		if not crowd:
			break
	return best

func _area_labels(sim: Conquest) -> void:
	var placed: Array[Rect2] = []
	for a in sim.territories.areas:
		if a.owner < 0 and a.troops.is_empty() and a.id != board.pointed_area:
			continue
		var point := board.pos(a.center)
		var selected := a.id in sim.selected
		var owner := "Neutral" if a.owner<0 else ("Yours" if a.owner==0 else "Rival %d" % (a.owner+1))
		if selected:
			owner = "Selected"
		if a.troops.size()>1:
			owner = "Fighting"
		elif a.claimant >= 0:
			owner = "Taking  %.1fs" % (Territories.CAPTURE_TIME-a.progress)
		var teams := a.troops.keys()
		teams.sort()
		var width := 140.0 + 54*maxi(0,teams.size()-1)
		if a.claimant >= 0 and teams.size()==1:
			width += 32
		var box := _area_label_box(point,width,a,placed)
		if not box.has_area():
			continue
		placed.append(box)
		var color: Color = Battlefield.PALETTE[a.owner] if a.owner>=0 else BRASS
		_plate(box,Battlefield.INK,INK,GOLD if selected else color,8)
		_left(owner,box.position+Vector2(10,15),16,IVORY,bold)
		for i in teams.size():
			var team: int = teams[i]
			var p := box.end-Vector2(47+54*(teams.size()-1-i),15)
			_diamond(p,6,Battlefield.PALETTE[team])
			_left(str(a.count(team)),p+Vector2(10,0),15,LIGHT,bold)
		if a.claimant>=0 or a.owner==0:
			var ratio := a.progress/Territories.CAPTURE_TIME if a.claimant>=0 else a.spawn
			var bar := Rect2(box.position.x+7,box.end.y-1,width-14,4)
			draw_rect(bar.grow(1),INK)
			bar.size.x *= ratio
			draw_rect(bar,Battlefield.PALETTE[a.claimant] if a.claimant>=0 else GOLD)
