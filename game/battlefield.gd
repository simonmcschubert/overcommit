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
const OUTCROP := preload("res://art/outcrop.svg")
const INK := Color("111d2df5")
const CANDLE := Color("ffe596")
const SHADE := Color(0.13, 0.09, 0.35, 0.2)
const WELL_GOLD := Color("ffdb78")
var unit_type: int = UnitArt.Type.SUN_GATE
var game: Battle
var ground: Terrain
var alpha := 0.0
var units := Node2D.new()
var details := Node2D.new()
var outcrops := PackedVector4Array()
var visible_units: Array[Spirit] = []
var depth := PackedVector3Array()
var rear := PackedVector3Array()
var visible_bases: Array[House] = []
var flashes := []
var order_at := Vector2.ZERO
var order_time := -1.0

# Batch the many small circles as tinted quads.
static var disc := _disc()

static func _disc() -> Texture2D:
	var texture := GradientTexture2D.new()
	texture.gradient = Gradient.new()
	var clear := Color(1, 1, 1, 0)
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
	_scatter(sim.field)
	var dye := ShaderMaterial.new()
	dye.shader = preload("res://game/cloth.gdshader")
	units.material = dye
	add_child(units)
	add_child(details)
	units.draw.connect(_paint_armies)
	details.draw.connect(_paint_details)
	game.struck.connect(func(a, b, team, crit): flashes.append([a, b, team, crit, game.elapsed]))
	ground.view(game.houses[0].home.lerp(Field.SIZE / 2, 0.16), 58, size)

# Cosmetic clusters have their own seed and no effect on paths or match randomness.
func _scatter(field: Field) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(field.phase * 1000000)
	for i in 115:
		var p := Vector2(rng.randf_range(1,Field.SIZE.x-1),rng.randf_range(1,Field.SIZE.y-1))
		if field.open_point(p) != p or field.well_at(p):
			continue
		if field.homes.any(func(home: Vector2): return p.distance_squared_to(home)<36):
			continue
		var kind := rng.randi_range(0,2)
		outcrops.append(Vector4(p.x,p.y,kind,rng.randf_range(0.82,1.52)))
		if i % 3 == 0:
			outcrops.append(Vector4(p.x-0.8,p.y+0.12,2,0.72))

func _landmarks(px: float, screen: Rect2) -> void:
	var half := screen.size / Vector2(2*px,2*px*Terrain.TILT)
	var bounds := Rect2(ground.focus-half,2*half).grow(4)
	for v in outcrops:
		var place := Vector2(v.x,v.y)
		if bounds.has_point(place):
			var w := px*v.w
			var rect := Rect2(pos(place)-Vector2(0.5,0.7)*w,Vector2.ONE*w)
			draw_texture_rect_region(OUTCROP,rect,Rect2(v.z*256,0,256,256))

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
	while not flashes.is_empty() and flashes[0][4] + 0.3 <= game.elapsed:
		flashes.pop_front()
	queue_redraw()
	units.queue_redraw()
	details.queue_redraw()

func _draw() -> void:
	var scale_px := size.x / ground.zoom_width
	var screen := Rect2(Vector2.ZERO, size)
	draw_texture_rect_region(ground.get_texture(), screen, ground.region(size))
	_landmarks(scale_px,screen)
	for b in game.field.barriers:
		var radius := b.radii * Vector2(1.0,Terrain.TILT) * scale_px
		var frame := Rect2(pos(b.center) - radius, 2 * radius)
		if not screen.intersects(frame.grow(scale_px * 6)):
			continue
		if b.lake:
			draw_texture_rect(POOL, frame.grow(scale_px * 0.7), false)
			for i in 9:
				var p := Vector2.from_angle(2.4*i) * radius * (0.25 + 0.055*i)
				var glint := sin((game.elapsed + alpha*Battle.DT)*2.7 + i*11.4)
				if glint > 0.08:
					_star(frame.get_center()+p,glint*6,Color(Color.WHITE,glint))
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
		draw_set_transform(Vector2.ZERO)
		if h.hp > 0:
			visible_bases.append(h)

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

func _star(at: Vector2, width: float, color: Color) -> void:
	draw_colored_polygon([at+Vector2.UP*width,at+Vector2(0.22,-0.22)*width,at+Vector2.RIGHT*width,
		at+Vector2(0.22,0.22)*width,at+Vector2.DOWN*width,at+Vector2(-0.22,0.22)*width,
		at+Vector2.LEFT*width,at+Vector2(-0.22,-0.22)*width],color)

func _draw_well(well: Field.Well, scale_px: float) -> void:
	var center := pos(well.center)
	if not Rect2(Vector2.ZERO, size).grow(scale_px * 5).has_point(center):
		return
	var rim := PackedVector2Array()
	var inner := PackedVector2Array()
	for i in 48:
		var p := pos(well.center + Vector2.from_angle(i * TAU / 48) * Field.WELL_RADIUS)
		rim.append(p)
		inner.append(center.lerp(p,0.91))
	var color := well_color(well)
	var contested := well.owner == Field.Well.CONTESTED
	var light := sin((game.elapsed + Battle.DT * alpha) * 4.0)
	draw_colored_polygon(rim,Color(Color("42240e").lerp(color,0.48),0.34))
	rim.append(rim[0])
	inner.append(inner[0])
	draw_polyline(rim,Color("392025"),6,true)
	draw_polyline(rim,color,3.2,true)
	draw_polyline(inner,Color("ffefbca0"),1.7,true)
	for i in range(0,48,12):
		draw_circle(rim[i],7,INK,true,-1,true)
		_star(rim[i],6,color)
		if contested:
			dot(self,rim[i],11+light*4,Color(Color.WHITE,0.3))
	if well.owner == Field.Well.EMPTY:
		var at := center + Vector2(0,2*light)
		draw_circle(at,17,Color("392025e0"),true,-1,true)
		draw_circle(at,15,WELL_GOLD,false,2,true)
		_star(at,11,WELL_GOLD)
	var label := well_label(well)
	if well.owner >= 0:
		label = ("Yours   " if well.owner == 0 else "Rival %d   " % (well.owner+1)) + label
	var anchor := rim[36]-Vector2(0,16) if contested else rim[12]+Vector2(0,16)
	_banner(self,anchor,label,color)

func _banner(canvas: CanvasItem, at: Vector2, label: String, color: Color, h: House = null) -> void:
	var font := ThemeDB.fallback_font
	var half := ceilf(font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x/2)+16
	if h:
		half = maxf(half,59)
	var shape := PackedVector2Array([at+Vector2(-half,0),at+Vector2(12-half,-14),at+Vector2(half-12,-14),
		at+Vector2(half,0),at+Vector2(half-12,14),at+Vector2(12-half,14),at+Vector2(-half,0)])
	canvas.draw_colored_polygon(shape.slice(0,6),INK)
	canvas.draw_polyline(shape,Color("997643"),1.5,true)
	canvas.draw_string(font,at+Vector2(-half,5),label,HORIZONTAL_ALIGNMENT_CENTER,half*2,16,Color("fff3d4"))
	var bar := Rect2(at.x-half+11,at.y+11,half*2-22,6 if h else 3)
	canvas.draw_rect(bar.grow(1),INK)
	if h:
		bar.size.x *= h.hp/House.MAX_HP
	canvas.draw_rect(bar,color)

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
	rear.clear()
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
		var home := pos(h.home)
		for u in h.army:
			if not view.has_point(u.pos):
				continue
			var at := foot(u)
			if not viewport.has_point(at):
				continue
			# Native vector sorting orders by screen y, then x, then the unit index.
			var point := Vector3(at.y - height(u), at.x, visible_units.size())
			# Idle defenders behind their own sanctuary should not bury it.
			# Always draw marching or fighting spirits in front.
			if at.y < home.y and u.waypoints.is_empty() and u.cooldown<=0 and not u.rejoin and h.at_home(u.pos):
				rear.append(point)
			else:
				depth.append(point)
			visible_units.append(u)
			if kind == UnitArt.Type.BIG_SHADOW:
				units.draw_set_transform(at)
				var wolf := Rect2(Vector2(-3.55, -0.15) * pixels, Vector2(3.6, 2.0) * pixels)
				units.draw_texture_rect(UnitArt.WOLF, wolf, false, UnitArt.SHADE)
			else:
				_shadow(UnitArt.UNITS[kind], at, pixels * UNIT_SIZE[kind], 0.5 + SOLE[kind], -u.face)
	_paint_spirits(rear,pixels)
	for h in visible_bases:
		var rect := Rect2(pos(h.home) - Vector2(0.5, 0.87) * extent, Vector2.ONE * extent)
		units.draw_texture_rect(UnitArt.BASES[type_for(h.id)], rect, false, PALETTE[h.id])
	_paint_spirits(depth,pixels)
	depth.append_array(rear)

func _paint_spirits(layer: PackedVector3Array, pixels: float) -> void:
	layer.sort()
	for point in layer:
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
		var label := at + Vector2(0,px*2.6+16)
		var title := "Home" if h.id == 0 else "%d  ·  %s" % [h.id+1,House.STYLES[h.style]]
		_banner(details,label,title,PALETTE[h.id],h)
		if h.shield < House.MAX_SHIELD:
			_label(ThemeDB.fallback_font,label+Vector2(-100,35),h.shield_status(),CANDLE)
	var vitality := PackedFloat64Array()
	for h in game.houses:
		vitality.append(h.vitality())
	for point in depth:
		var u := visible_units[int(point.z)]
		var health := vitality[u.team]
		if u.hp < health:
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
		details.draw_colored_polygon([p + Vector2(0,-38),p + Vector2(24,-32),p + Vector2(0,-23)], PALETTE[0])
	var age := game.elapsed + alpha * Battle.DT - order_time
	if age < 0.65:
		var center := pos(order_at)
		var fade := minf(1.0,(0.65-age)*3)
		var radius := 14 + 23 * exp(-age*10)
		for i in 4:
			var dir := Vector2.from_angle(i*PI/2)
			var p := center + radius*dir
			var side := dir.orthogonal()*6
			var mark := PackedVector2Array([p+dir*6-side,p,p+dir*6+side])
			details.draw_polyline(mark,Color(INK,fade),5,true)
			details.draw_polyline(mark,Color(CANDLE,fade),3,true)
		details.draw_arc(center,8+age*38,0,TAU,36,Color(CANDLE,fade),2,true)

func _label(font: Font, at: Vector2, caption: String, color: Color) -> void:
	details.draw_string_outline(font, at, caption, HORIZONTAL_ALIGNMENT_CENTER, 200, 14, 5, Color("191313"))
	details.draw_string(font, at, caption, HORIZONTAL_ALIGNMENT_CENTER, 200, 14, color)
