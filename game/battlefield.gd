class_name Battlefield
extends Control

const PALETTE := [
	Color("f74538"), Color("36cddd"), Color("ad80ff"), Color("88dc5d"),
	Color("ffc125"), Color("4477ff"), Color("f582d5"), Color("ecf1ed"),
	Color("ff761c"), Color("148b68"), Color("7352ac"), Color("5b2b47")
]
# The sprites are square, with different amounts of clear space below their feet.
const UNIT_SIZE := [1.90, 1.42, 2.26, 2.24, 2.14]
const SOLE := [0.48, 0.45, 0.35, 0.25, 0.48]
const BASE_SIZE := 6.1
const RIDGE := preload("res://art/ridge.png")
const POOL := preload("res://art/pool.png")
const CANDLE := Color("ffe596")
const MOVE_COLOR := Color("86f7f6")
const SHADE := Color(0.13, 0.09, 0.35, 0.2)
const WELL_GOLD := Color("ffdb78")
var unit_type: int = UnitArt.Type.SUN_GATE
var game: Battle
var ground: Terrain
var selected: Array[Spirit] = []
var base_selected := false
var alpha := 0.0
var units := Node2D.new()
var details := Node2D.new()
var visible_units: Array[Spirit] = []
var depth := PackedVector3Array()
var visible_bases: Array[House] = []
var flashes := []
var command := Battle.Order.ADVANCE
var dispatch := Battle.Dispatch.PUSH
var last_command := Battle.Order.ATTACK_MOVE
var order_at := Vector2.ZERO
var order_time := -1.0

# Batch the many small circles as tinted quads.
static var disc := _disc(false)
static var ring_texture := _disc(true)

static func _disc(ring: bool) -> Texture2D:
	var texture := GradientTexture2D.new()
	texture.gradient = Gradient.new()
	var clear := Color(1, 1, 1, 0)
	if ring:
		var edge := Color("312449")
		texture.gradient.offsets = PackedFloat32Array([0.79, 0.82, 0.85, 0.94, 0.97, 1.0])
		texture.gradient.colors = PackedColorArray([clear, edge, Color.WHITE, Color.WHITE, edge, clear])
	else:
		texture.gradient.offsets = PackedFloat32Array([0.96, 1.0])
		texture.gradient.colors = PackedColorArray([Color.WHITE, clear])
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1, 0.5)
	return texture

static func dot(canvas: CanvasItem, at: Vector2, radius: float, color: Color) -> void:
	var extent := Vector2.ONE * radius
	canvas.draw_texture_rect(disc, Rect2(at - extent, extent * 2), false, color)

func start(sim: Battle) -> void:
	game = sim
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ground = Terrain.new()
	add_child(ground)
	ground.build(sim.field)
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

func type_for(team: int) -> int:
	return unit_type if team == 0 else team % UnitArt.NAMES.size()

func _stride(u: Spirit) -> float:
	return sin((game.elapsed + alpha * Battle.DT) * 8.0 + u.serial * 2.4)

func height(u: Spirit) -> float:
	var kind := type_for(u.team)
	var lift := 0.0
	if kind == UnitArt.Type.SPRINGHEEL:
		lift = 0.52 * absf(_stride(u))
	elif u.pos != u.previous:
		lift = 0.12 * absf(_stride(u))
	return (UNIT_SIZE[kind] * SOLE[kind] + lift) * size.x / ground.zoom_width

func refresh(fraction: float) -> void:
	alpha = fraction
	for i in range(selected.size() - 1, -1, -1):
		if selected[i].hp <= 0:
			selected.remove_at(i)
	while not flashes.is_empty() and flashes[0][4] + 0.3 <= game.elapsed:
		flashes.pop_front()
	queue_redraw()
	units.queue_redraw()
	details.queue_redraw()

func _draw() -> void:
	var scale_px := size.x / ground.zoom_width
	var screen := Rect2(Vector2.ZERO, size)
	draw_texture_rect(ground.get_texture(), screen, false)
	for b in game.field.barriers:
		var radius := b.radii * Vector2(1.0,Terrain.TILT) * scale_px
		var frame := Rect2(pos(b.center) - radius, 2 * radius)
		if not screen.intersects(frame.grow(scale_px * 6)):
			continue
		if b.lake:
			draw_texture_rect(POOL, frame.grow(scale_px * 0.7), false)
		else:
			frame.position.y -= 2.1 * scale_px
			frame.size.y += 2.1 * scale_px
			var shade := Rect2(frame.position + Vector2(-1.6, 0.75) * scale_px, frame.size)
			draw_texture_rect(RIDGE, shade, false, UnitArt.SHADE)
			draw_texture_rect(RIDGE, frame, false)
	for well in game.field.wells:
		_draw_well(well, scale_px)
	visible_bases.clear()
	for h in game.houses:
		var at := pos(h.home)
		if not screen.grow(maxf(100, 9 * scale_px)).has_point(at):
			continue
		var color: Color = PALETTE[h.id]
		var radius := 3.1 * scale_px
		draw_set_transform(at, 0, Vector2(1, Terrain.TILT))
		draw_circle(Vector2.ZERO, radius, SHADE)
		draw_arc(Vector2.ZERO, radius, 0, TAU, 64, color if h.hp > 0 else Color.DIM_GRAY, 2.5, true)
		draw_arc(Vector2.ZERO, radius * 0.94, 0, TAU, 64, CANDLE, 1.0, true)
		if h.id == 0 and base_selected:
			draw_arc(Vector2.ZERO, radius * 1.11, 0, TAU, 64, Color.WHITE, 2, true)
		draw_set_transform(Vector2.ZERO)
		if h.hp > 0:
			visible_bases.append(h)

	var ring := Vector2(1, 0.48) * scale_px * 2.1
	for u in selected:
		var point := foot(u)
		if screen.grow(ring.x).has_point(point):
			draw_texture_rect(ring_texture, Rect2(point - ring / 2, ring), false)

static func well_color(well: Field.Well) -> Color:
	if well.owner == Field.Well.CONTESTED:
		return Color.WHITE
	return PALETTE[well.owner] if well.owner >= 0 else WELL_GOLD

func well_label(well: Field.Well) -> String:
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
	var label := well_label(well)
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 16
	var at := rim[12] - Vector2(width / 2, 1)
	draw_rect(Rect2(at, Vector2(width, 25)), Color("24140ce6"))
	draw_string(font, at + Vector2(0, 18), label, HORIZONTAL_ALIGNMENT_CENTER, width, 16, WELL_GOLD)

func on_base(h: House, point: Vector2) -> bool:
	var px := size.x / ground.zoom_width
	return Rect2(pos(h.home) - Vector2(3.2, 5.5) * px, Vector2(6.4, 6.8) * px).has_point(point)

# Project each cutout onto the salt in the same direction, even when it turns.
func _shadow(texture: Texture2D, at: Vector2, width: float, sole: float, facing := 1.0) -> void:
	units.draw_set_transform_matrix(Transform2D(Vector2(facing, 0), Vector2(0.93, -0.52), at))
	units.draw_texture_rect(texture, Rect2(-width * 0.5, -width * sole, width, width), false, UnitArt.SHADE)

func _paint_armies() -> void:
	var pixels := size.x / ground.zoom_width
	var extent := pixels * BASE_SIZE
	visible_units.clear()
	depth.clear()
	var half := Vector2(size.x, size.y / Terrain.TILT) / (2 * pixels)
	# Include the projected shadows, terrain relief and interpolation at the edges.
	var view := Rect2(ground.focus - half, 2 * half).grow(10)
	var viewport := Rect2(Vector2.ZERO, size).grow(pixels * 5)
	for h in game.houses:
		if h.hp <= 0:
			continue
		var kind := type_for(h.id)
		if h in visible_bases:
			_shadow(UnitArt.BASES[kind], pos(h.home), extent, 0.87)
		for u in h.army:
			if not view.has_point(u.pos):
				continue
			var at := foot(u)
			if not viewport.has_point(at):
				continue
			# Native vector sorting orders by screen y, then x, then the unit index.
			depth.append(Vector3(at.y - height(u), at.x, visible_units.size()))
			visible_units.append(u)
			if kind == UnitArt.Type.BIG_SHADOW:
				units.draw_set_transform(at)
				var wolf := Rect2(Vector2(-3.55, -0.15) * pixels, Vector2(3.6, 2.0) * pixels)
				units.draw_texture_rect(UnitArt.WOLF, wolf, false, UnitArt.SHADE)
			else:
				_shadow(UnitArt.UNITS[kind], at, pixels * UNIT_SIZE[kind], 0.5 + SOLE[kind], -u.face)
	units.draw_set_transform(Vector2.ZERO)
	for h in visible_bases:
		var rect := Rect2(pos(h.home) - Vector2(0.5, 0.87) * extent, Vector2.ONE * extent)
		units.draw_texture_rect(UnitArt.BASES[type_for(h.id)], rect, false, PALETTE[h.id])
	depth.sort()
	for point in depth:
		var u := visible_units[int(point.z)]
		var kind := type_for(u.team)
		var w: float = pixels * UNIT_SIZE[kind]
		var lean := _stride(u) * 0.09 if u.pos != u.previous else 0.0
		units.draw_set_transform(Vector2(point.y, point.x), lean, Vector2(-u.face, 1))
		units.draw_texture_rect(UnitArt.UNITS[kind], Rect2(-w * 0.5, -w * 0.5, w, w), false, PALETTE[u.team])
	units.draw_set_transform(Vector2.ZERO)

func _paint_details() -> void:
	var px := size.x / ground.zoom_width
	for h in visible_bases:
		var at := pos(h.home)
		var center := at - Vector2(0, px * 2.65)
		var ring := px * 3.6
		details.draw_arc(center, ring, -PI, 0, 64, Color("553922"), 3, true)
		details.draw_arc(center, ring, -PI, -PI + PI * h.shield / House.MAX_SHIELD, 64, CANDLE, 1.4, true)
		for j in 12:
			var p := center + Vector2.from_angle(-PI + (j + 0.5) * PI / 12) * ring
			details.draw_line(p - Vector2.DOWN * 6, p, Color("6c4a2b"), 5)
			if j < h.shield * 12 / House.MAX_SHIELD:
				var wick := p - Vector2(0, 7 + sin(game.elapsed * 6 + j))
				details.draw_line(p, wick, CANDLE, 3)
				dot(details, wick, 7, Color(1, 0.58, 0.10, 0.23))
				dot(details, wick, 2.6, Color("fff6b8"))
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
	for point in depth:
		var u := visible_units[int(point.z)]
		var health := game.houses[u.team].vitality()
		if u.hp < health or (u.team == 0 and u in selected):
			var bar := Rect2(point.y - 12, point.x - px * 1.18, 24, 3)
			details.draw_rect(bar.grow(1), Color("1f1211"))
			bar.size.x *= u.hp / health
			details.draw_rect(bar, PALETTE[u.team])
	for event in flashes:
		var source := pos(event[0]) - Vector2(0, px * 0.7)
		var end := pos(event[1]) - Vector2(0, px * 0.7)
		var progress := minf(1, (game.elapsed + Battle.DT * alpha - event[4]) / 0.26)
		var spark := source.lerp(end, progress)
		details.draw_line(source.lerp(spark, 0.5), spark, PALETTE[event[2]], 3.0, true)
		dot(details, spark, 6 if event[3] else 3, CANDLE)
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
