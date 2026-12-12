class_name FieldAtlas
extends RefCounted

enum Symbol { LAKE, RIDGE, HOME, CONTESTED }
const SYMBOLS := preload("res://art/field_atlas.svg")
const INK := Color("0b1318")
const IVORY := Color("fff6df")
const GOLD := Color("ffd164")

var canvas: Control
var area: Rect2
var ratio: Vector2
var pointer: Vector2
var closest_spirit: float
var hint := ""
var relief: ImageTexture
var phase := -1.0
var markers: Array[Rect2] = []
var trim := StyleBoxFlat.new()

func _init(owner: Control) -> void:
	canvas = owner
	trim.bg_color = INK
	trim.set_corner_radius_all(4)
	trim.set_border_width_all(1)

func _point(world: Vector2) -> Vector2:
	return area.position + world * ratio

func _symbol(kind: Symbol, at: Vector2, size: Vector2) -> void:
	var cell := SYMBOLS.get_height()
	var source := Rect2(kind * cell, 0, cell, cell)
	canvas.draw_texture_rect_region(SYMBOLS, Rect2(at - size / 2, size), source)

# The field's elevation never changes. Bake the contour lines once per match.
func _terrain(field: Field) -> void:
	trim.border_color = Color("d6af6b")
	canvas.draw_style_box(trim, area.grow(6))
	canvas.draw_rect(area.grow(3), Color("b79d6961"), false, 1)
	if field.phase != phase:
		phase = field.phase
		var image := Image.create(int(area.size.x), int(area.size.y), false, Image.FORMAT_RGB8)
		for y in image.get_height():
			for x in image.get_width():
				var p := Vector2(x, y) / ratio
				var h := field.altitude(p)
				var level := h * 2.6
				var contour := maxf(0, 1.0 - 6.0 * absf(level - roundf(level)))
				var edge := (p / Field.SIZE - Vector2(0.5, 0.5)).length_squared()
				var shade := h * 0.024 + contour * 0.047 - edge * 0.14
				image.set_pixel(x, y, Color(0.14 + shade, 0.24 + shade, 0.22 + shade))
		relief = ImageTexture.create_from_image(image)
	canvas.draw_texture_rect(relief, area, false)
	for b in field.barriers:
		var size := b.radii * ratio * 2.2
		_symbol(Symbol.LAKE if b.lake else Symbol.RIDGE, _point(b.center), size)
		if ((pointer - _point(b.center)) / (b.radii * ratio)).length_squared() < 1:
			hint = "Deep water   ·   Impassable" if b.lake else "Cliff   ·   Impassable"

func _camera(view: Terrain) -> void:
	var half := Vector2(view.zoom_width, view.zoom_width / canvas.size.aspect() / Terrain.TILT) * ratio / 2
	var frame := Rect2(_point(view.focus) - half, 2 * half).intersection(area)
	canvas.draw_rect(frame, Color("effff40a"))
	canvas.draw_rect(frame, Color("040a0f99"), false, 2.5)
	canvas.draw_rect(frame, Color("f6fff59e"), false, 1)
	for side in [Vector2(1,1), Vector2(1,-1), Vector2(-1,1), Vector2(-1,-1)]:
		var p: Vector2 = frame.get_center() - side * frame.size / 2
		var corner := PackedVector2Array([p + Vector2(9 * side.x, 0), p, p + Vector2(0, 9 * side.y)])
		canvas.draw_polyline(corner, INK, 3.5, true)
		canvas.draw_polyline(corner, IVORY, 2, true)

func _color(team: int) -> Color:
	var color: Color = Battlefield.PALETTE[team]
	return color.lightened(0.32) if color.v < 0.7 else color

func _spirits(h: House) -> int:
	var color := _color(h.id)
	var guards := 0
	var nearby := 0
	var closest := INF
	for u in h.army:
		if h.at_home(u):
			guards += 1
			continue
		var p := _point(u.pos)
		canvas.draw_circle(p, 2.5, INK, true, -1, true)
		canvas.draw_circle(p, 1.8, color, true, -1, true)
		var distance := p.distance_squared_to(pointer)
		if distance < 12 * 12:
			nearby += 1
			closest = minf(closest, distance)
	if closest < closest_spirit:
		closest_spirit = closest
		hint = "%s   ·   %d nearby" % ["Your army" if h.id == 0 else "Rival %d" % (h.id + 1), nearby]
	return guards

func _sanctuary(h: House, guards: int) -> void:
	var color := _color(h.id)
	var home := _point(h.home)
	markers.append(Rect2(home - Vector2(10,10), Vector2(20,20)))
	if h.id == 0:
		canvas.draw_circle(home, 15, Color("ff553427"), true, -1, true)
		_symbol(Symbol.HOME, home, Vector2(24,24))
	else:
		canvas.draw_set_transform(home, PI / 4)
		canvas.draw_rect(Rect2(-5.5,-5.5,11,11), INK)
		canvas.draw_rect(Rect2(-4,-4,8,8), color)
		canvas.draw_rect(Rect2(-4,-4,8,8), Color("fff6dfba"), false, 0.8, true)
		canvas.draw_rect(Rect2(-2,-2,4,4), INK)
		canvas.draw_set_transform(Vector2.ZERO)
		var dots := mini(3, ceili(guards / 8.0))
		for i in dots:
			canvas.draw_circle(home + Vector2((i - (dots - 1) * 0.5) * 3.6, 9), 1.35, color, true, -1, true)
	if pointer.distance_to(home) <= 10:
		hint = "%s   ·   %d at home" % ["Your sanctuary" if h.id == 0 else "Rival %d" % (h.id + 1), guards]

func _ring(well: Field.Well, board: Battlefield) -> void:
	var p := _point(well.center)
	markers.append(Rect2(p - Vector2(8,8), Vector2(16,16)))
	var owner := well.owner
	if owner == Field.Well.CONTESTED:
		_symbol(Symbol.CONTESTED, p, Vector2(18,18))
		if pointer.distance_to(p) <= 8:
			hint = "Contested ring   ·   No income"
		return
	var color := GOLD if owner == Field.Well.EMPTY else _color(owner)
	canvas.draw_circle(p, 7.3, INK, true, -1, true)
	canvas.draw_circle(p, 5, color, false, 1.9, true)
	if owner == Field.Well.EMPTY:
		canvas.draw_set_transform(p, PI / 4)
		canvas.draw_rect(Rect2(-1.7,-1.7,3.4,3.4), GOLD)
		canvas.draw_set_transform(Vector2.ZERO)
	elif owner == 0:
		canvas.draw_polyline(PackedVector2Array([p + Vector2(-2,0), p + Vector2(0,2), p + Vector2(3,-2)]), IVORY, 1.5, true)
	else:
		canvas.draw_circle(p, 1.6, color, true, -1, true)
	if pointer.distance_to(p) <= 8:
		var title := "Unclaimed gold ring" if owner < 0 else "Rival %d" % (owner + 1)
		if owner == 0:
			title = "Your gold ring"
		hint = "%s   ·   %s" % [title, board.well_label(well)]

func _flag(h: House) -> void:
	if h.rally == h.home:
		return
	var p := _point(h.rally)
	var color := Battlefield.MOVE_COLOR if h.rally_order == Battle.Order.MOVE_ONLY else _color(0)
	var dir := Vector2(-1 if p.x > area.end.x - 12 else 1, -1 if p.y < area.position.y + 17 else 1)
	var top := p - Vector2(0, 16 * dir.y)
	var flag := PackedVector2Array([top, top + Vector2(11,2) * dir, top + Vector2(8,5) * dir,
		top + Vector2(11,7) * dir, top + Vector2(0,6) * dir, top])
	canvas.draw_line(p, top, INK, 4)
	canvas.draw_polyline(flag, INK, 3, true)
	canvas.draw_colored_polygon(flag, color)
	canvas.draw_polyline(flag, IVORY, 1, true)
	canvas.draw_line(p, top, IVORY, 1.5)
	canvas.draw_circle(p, 2, IVORY, true, -1, true)
	var bounds := Rect2(p, Vector2(11,-16) * dir).abs().grow(2)
	markers.append(bounds)
	if bounds.has_point(pointer):
		hint = "Rally point   ·   " + ("Move only" if h.rally_order == Battle.Order.MOVE_ONLY else "Attack-move")

static func next_raid(game: Battle) -> int:
	var first := -1
	for team in game.incoming:
		var eta := game.incoming[team].eta
		if eta > 0 and (first < 0 or eta < game.incoming[first].eta):
			first = team
	return first

func _timer_box(at: Vector2) -> Rect2:
	# Try spaces near the arrow first, then move out past crowded objectives.
	var size := Vector2(30,18)
	for radius: float in [1.0, 1.6, 2.2, 3.0]:
		for i in 12:
			var offset := Vector2.from_angle((i + 2) * TAU / 12) * Vector2(24,20) * radius
			var box := Rect2((at + offset - size / 2).round(), size)
			if area.encloses(box) and not markers.any(func(r: Rect2): return box.intersects(r)):
				return box
	return Rect2(area.position + Vector2(2,2), size)

func _timer(at: Vector2, seconds: int, color: Color) -> void:
	var box := _timer_box(at)
	canvas.draw_line(at + at.direction_to(box.get_center()) * 5, box.get_center(), color, 1.2, true)
	trim.border_color = color
	canvas.draw_style_box(trim, box)
	canvas.draw_string(ThemeDB.fallback_font, box.position + Vector2(0,13), "%ds" % seconds,
		HORIZONTAL_ALIGNMENT_CENTER, box.size.x, 13, IVORY)

func _raids(game: Battle) -> void:
	var first := next_raid(game)
	var timed: Vector2
	var objectives := markers.size()
	for team in game.incoming:
		var wave := game.incoming[team]
		var at := _point(wave.front)
		var heading := (_point(wave.approach) - at).angle()
		# Keep the arrow just outside the objective when the lead spirit reaches it.
		for i in objectives:
			var center := markers[i].get_center()
			var radius := markers[i].size.x / 2 + 5
			if at.distance_to(center) < radius:
				at = center + Vector2.from_angle((at - center).angle()) * radius
				break
		at = at.clamp(area.position + Vector2(6,6), area.end - Vector2(6,6))
		var color := _color(team)
		canvas.draw_set_transform(at, heading)
		var arrow := PackedVector2Array([Vector2(5,0),Vector2(-4,-5),Vector2(-2,0),Vector2(-4,5),Vector2(5,0)])
		canvas.draw_polyline(arrow, INK, 4, true)
		canvas.draw_polyline(arrow, IVORY, 2, true)
		canvas.draw_colored_polygon(arrow, color)
		canvas.draw_set_transform(Vector2.ZERO)
		markers.append(Rect2(at - Vector2(6,6), Vector2(12,12)))
		if at.distance_to(pointer) <= 7:
			hint = "Rival %d   ·   %d attacking home" % [team + 1, wave.count]
		if team == first:
			timed = at
	if first >= 0:
		_timer(timed, ceili(game.incoming[first].eta), _color(first))

func draw(board: Battlefield, bounds: Rect2) -> void:
	area = bounds
	ratio = area.size / Field.SIZE
	pointer = canvas.get_local_mouse_position()
	closest_spirit = INF
	hint = ""
	markers.clear()
	var game := board.game
	_terrain(game.field)
	_camera(board.ground)
	# Draw all armies first so no team can cover another team's sanctuary.
	var defenders: Array[int] = []
	for h in game.houses:
		defenders.append(_spirits(h) if h.hp > 0 else 0)
	_flag(game.houses[0])
	for h in game.houses:
		if h.hp > 0:
			_sanctuary(h, defenders[h.id])
	for well in game.field.wells:
		_ring(well, board)
	_raids(game)
	if not area.has_point(pointer):
		hint = ""
