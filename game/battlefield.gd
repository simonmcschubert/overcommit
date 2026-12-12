class_name Battlefield
extends Control

const PALETTE := [
	Color("f74538"), Color("36cddd"), Color("ad80ff"), Color("88dc5d"),
	Color("ffc125"), Color("4477ff"), Color("f582d5"), Color("ecf1ed"),
	Color("ff761c"), Color("148b68"), Color("7352ac"), Color("5b2b47")
]
const BODY := preload("res://art/spirit.png")
const BASE := preload("res://art/sanctuary.png")
const RIDGE := preload("res://art/ridge.png")
const POOL := preload("res://art/pool.png")
const SCRUB := preload("res://art/heather.png")
const RUIN := preload("res://art/ruin.png")
const CANDLE := Color("ffe596")
const MOVE_COLOR := Color("86f7f6")
const SHADE := Color(0.08, 0.045, 0.04, 0.48)
const WELL_GOLD := Color("ffdb78")
var game: Battle
var ground: Terrain
var selected: Array[Spirit] = []
var base_selected := false
var alpha := 0.0
var units := Node2D.new()
var details := Node2D.new()
var spirits := {}
var flashes := []
var command := Battle.Order.ADVANCE
var dispatch := Battle.Dispatch.PUSH
var last_command := Battle.Order.ATTACK_MOVE
var order_at := Vector2.ZERO
var order_time := -1.0
var heather: Array[Vector2] = []

func start(sim: Battle) -> void:
	game = sim
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ground = Terrain.new()
	add_child(ground)
	ground.build(sim.field)
	var decor := RandomNumberGenerator.new()
	decor.seed = int(sim.field.phase * 100000)
	for i in 200:
		var p := Vector2(decor.randf() * Field.SIZE.x, decor.randf() * Field.SIZE.y)
		if sim.field.open_point(p) == p:
			heather.append(p)
	var dye := ShaderMaterial.new()
	dye.shader = preload("res://game/cloth.gdshader")
	units.material = dye
	add_child(units)
	add_child(details)
	units.draw.connect(_paint_armies)
	details.draw.connect(_paint_details)
	game.struck.connect(func(a, b, team, crit): flashes.append([a, b, team, crit, game.elapsed]))
	ground.view(game.houses[0].home.lerp(Field.SIZE / 2, 0.16), 58, size)

func pos(p: Vector2) -> Vector2:
	return ground.project(p, size)

func foot(u: Spirit) -> Vector2:
	return pos(u.previous.lerp(u.pos, alpha))

func height(u: Spirit) -> float:
	return (0.68 + 0.09 * sin(game.elapsed * 4 + u.serial)) * size.x / ground.zoom_width

func refresh(fraction: float) -> void:
	alpha = fraction
	selected = selected.filter(func(u): return u.hp > 0)
	while not flashes.is_empty() and flashes[0][4] + 0.3 <= game.elapsed:
		flashes.pop_front()
	queue_redraw()
	units.queue_redraw()
	details.queue_redraw()

func _draw() -> void:
	var scale_px := size.x / ground.zoom_width
	for i in heather.size():
		var extent := Vector2(1, 0.32) * scale_px * (1.3 + i % 4)
		draw_texture_rect(SCRUB, Rect2(pos(heather[i]) - extent * 0.5, extent), false, Color(1,1,1,0.82))
	for i in game.field.barriers.size():
		var b := game.field.barriers[i]
		var radius := b.radii * Vector2(1.0,Terrain.TILT) * scale_px
		var frame := Rect2(pos(b.center) - radius, 2 * radius)
		if b.lake:
			draw_texture_rect(POOL, frame.grow(scale_px * 0.7), false)
		else:
			frame.position.y -= 2.1 * scale_px
			frame.size.y += 2.1 * scale_px
			draw_texture_rect(RIDGE, frame, false)
		if not b.lake and i % 4 == 1:
			var width := scale_px * 5.6
			draw_texture_rect(RUIN, Rect2(pos(b.center) - Vector2(width * 0.5, width * 0.96), Vector2(width, width * 0.667)), false)
	for well in game.field.wells:
		_draw_well(well, scale_px)
	for h in game.houses:
		var color: Color = PALETTE[h.id]
		var at := pos(h.home)
		var radius := 3.1 * scale_px
		draw_set_transform(at, 0, Vector2(1, Terrain.TILT))
		draw_circle(Vector2.ZERO, radius, SHADE)
		draw_arc(Vector2.ZERO, radius, 0, TAU, 64, color if h.hp > 0 else Color.DIM_GRAY, 2.5, true)
		draw_arc(Vector2.ZERO, radius * 0.94, 0, TAU, 64, CANDLE, 1.0, true)
		if h.id == 0 and base_selected:
			draw_arc(Vector2.ZERO, radius * 1.11, 0, TAU, 64, Color.WHITE, 2, true)
		draw_set_transform(Vector2.ZERO)
		if h.hp <= 0:
			continue
		for u in h.army:
			var point := foot(u)
			if not Rect2(Vector2.ZERO, size).grow(70).has_point(point):
				continue
			draw_set_transform(point, 0, Vector2(1, 0.42))
			draw_circle(Vector2.DOWN * 2, scale_px * 0.67, SHADE)
			if u in selected:
				draw_arc(Vector2.ZERO, scale_px * 0.86, 0, TAU, 28, Color("fff7a4"), 2.2, true)
			draw_set_transform(Vector2.ZERO)

static func well_color(well: Field.Well) -> Color:
	if well.owner == Field.Well.CONTESTED:
		return Color.WHITE
	return PALETTE[well.owner] if well.owner >= 0 else WELL_GOLD

func _well_label(well: Field.Well) -> String:
	if well.owner == Field.Well.CONTESTED:
		return "Contested"
	var slot := game.houses[0].well_guards.size()
	if well.owner >= 0:
		slot = game.houses[well.owner].well_guards.keys().find(well)
	if slot >= House.WELL_LIMIT:
		return "At limit"
	return "◆ +%.1f/s" % House.WELL_INCOME[slot]

func _draw_well(well: Field.Well, scale_px: float) -> void:
	var center := pos(well.center)
	if not Rect2(Vector2.ZERO, size).grow(scale_px * 5).has_point(center):
		return
	var rim := PackedVector2Array()
	for i in 48:
		rim.append(pos(well.center + Vector2.from_angle(i * TAU / 48) * Field.WELL_RADIUS))
	var color := well_color(well)
	draw_colored_polygon(rim, Color(color, 0.15))
	rim.append(rim[0])
	draw_polyline(rim, Color("42240e"), 5, true)
	draw_polyline(rim, color, 2.5, true)
	for i in range(0, 48, 12):
		draw_circle(rim[i], 5, Color("42240e"))
		draw_circle(rim[i], 3, WELL_GOLD)
	var font := ThemeDB.fallback_font
	var label := _well_label(well)
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 16
	var at := rim[12] - Vector2(width / 2, 1)
	draw_rect(Rect2(at, Vector2(width, 25)), Color("24140ce6"))
	draw_string(font, at + Vector2(0, 18), label, HORIZONTAL_ALIGNMENT_CENTER, width, 16, WELL_GOLD)

func on_hand(h: House, point: Vector2) -> bool:
	var px := size.x / ground.zoom_width
	return Rect2(pos(h.home) - Vector2(3.2,7.6)*px,Vector2(6.4,9)*px).has_point(point)

func _paint_armies() -> void:
	var pixels := size.x / ground.zoom_width
	for h in game.houses:
		if h.hp > 0:
			var extent := pixels * 7.5
			units.draw_texture_rect(BASE, Rect2(pos(h.home) - Vector2(extent * 0.5, extent * 0.86), Vector2.ONE * extent), false, PALETTE[h.id])
	spirits.clear()
	var visible_units: Array[Spirit] = []
	for h in game.houses:
		for u in h.army:
			var point := foot(u) - Vector2(0, height(u))
			if Rect2(Vector2.ZERO, size).grow(70).has_point(point):
				spirits[u] = point
				visible_units.append(u)
	visible_units.sort_custom(func(a, b): return spirits[a].y < spirits[b].y)
	for u in visible_units:
		var w := pixels * 2.12
		units.draw_set_transform(spirits[u], 0, Vector2(u.face, 1))
		units.draw_texture_rect(BODY, Rect2(-w * 0.55, -w * 0.30, w, w * 0.60), false, PALETTE[u.team])
	units.draw_set_transform(Vector2.ZERO)

func _paint_details() -> void:
	var px := size.x / ground.zoom_width
	for h in game.houses:
		if h.hp <= 0:
			continue
		var at := pos(h.home)
		var center := at - Vector2(0, px * 4.93)
		var ring := px * 2.75
		details.draw_arc(center, ring, 0, TAU, 64, Color("553922"), 3, true)
		details.draw_arc(center, ring, 0, TAU * h.shield / House.MAX_SHIELD, 64, CANDLE, 1.4, true)
		for j in 12:
			var p := center + Vector2.from_angle(j * TAU / 12) * ring
			details.draw_line(p - Vector2.DOWN * 6, p, Color("6c4a2b"), 5)
			if j < h.shield * 12 / House.MAX_SHIELD:
				var wick := p - Vector2(0, 7 + sin(game.elapsed * 6 + j))
				details.draw_line(p, wick, CANDLE, 3)
				details.draw_circle(wick, 7, Color(1, 0.58, 0.10, 0.23))
				details.draw_circle(wick, 2.6, Color("fff6b8"))
		var rect := Rect2(at.x - 47, at.y + px * 2.7, 94, 8)
		details.draw_rect(rect.grow(2), Color("241816"))
		rect.size.x *= h.hp / House.MAX_HP
		details.draw_rect(rect, PALETTE[h.id])
		var title := "HOME" if h.id == 0 else "%d · %s" % [h.id + 1, House.STYLES[h.style]]
		var font := ThemeDB.fallback_font
		var label := Vector2(at.x - 100, rect.position.y + 25)
		_label(font, label, title, Color.WHITE)
		if h.shield < House.MAX_SHIELD:
			_label(font, label + Vector2(0, 19), h.shield_status(), CANDLE)
	for u: Spirit in spirits:
		if u.hp < game.houses[u.team].vitality() or u in selected:
			var bar := Rect2(spirits[u] - Vector2(12, px * 0.75), Vector2(24, 3))
			details.draw_rect(bar.grow(1), Color("1f1211"))
			bar.size.x *= u.hp / game.houses[u.team].vitality()
			details.draw_rect(bar, PALETTE[u.team])
	for event in flashes:
		var source := pos(event[0]) - Vector2(0, px * 0.7)
		var end := pos(event[1]) - Vector2(0, px * 0.7)
		var progress := minf(1, (game.elapsed + Battle.DT * alpha - event[4]) / 0.26)
		var spark := source.lerp(end, progress)
		details.draw_line(source.lerp(spark, 0.5), spark, PALETTE[event[2]], 3.0, true)
		details.draw_circle(spark, 6 if event[3] else 3, CANDLE)
		if event[3]:
			for i in 6:
				details.draw_line(spark, spark + Vector2.from_angle(i * TAU / 6) * progress * 24, CANDLE, 2.0)
	var me := game.houses[0]
	if me.rally != me.home:
		var p := pos(me.rally)
		details.draw_line(p, p + Vector2.UP * 38, Color.WHITE, 2.0)
		var flag: Color = MOVE_COLOR if me.rally_order == Battle.Order.MOVE_ONLY else PALETTE[0]
		details.draw_colored_polygon([p + Vector2(0,-38),p + Vector2(24,-32),p + Vector2(0,-23)], flag)
	if game.elapsed - order_time < 0.7:
		var ring := MOVE_COLOR if last_command == Battle.Order.MOVE_ONLY else CANDLE
		details.draw_arc(pos(order_at), 8 + (game.elapsed - order_time) * 28, 0, TAU, 36, ring, 2.5, true)

func _label(font: Font, at: Vector2, caption: String, color: Color) -> void:
	details.draw_string_outline(font, at, caption, HORIZONTAL_ALIGNMENT_CENTER, 200, 14, 5, Color("191313"))
	details.draw_string(font, at, caption, HORIZONTAL_ALIGNMENT_CENTER, 200, 14, color)
