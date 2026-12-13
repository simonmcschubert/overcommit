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
const PLAZA := preload("res://art/plaza.svg")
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
var well_rims: Dictionary[Field.Well, PackedVector2Array] = {}
# Pad both sides of the simulation grid for interpolation at the map edges.
const STRIDE := int(Field.SIZE.x/Field.CELL)+3
var population := PackedInt32Array()
var population_time := -1.0
var banner_space := PackedVector2Array()
var visible_units: Array[Spirit] = []
var depth := PackedVector4Array()
var rear := PackedVector4Array()
var visible_bases: Array[House] = []
class Strike:
	var source: Vector2
	var target: Vector2
	var team: int
	var critical: bool
	var time: float

var strikes: Dictionary[Vector2i, Strike] = {}
var hurt: Dictionary[Spirit, float] = {}
var last_owner: Dictionary[Field.Well, int] = {}
var captures: Dictionary[Field.Well, float] = {}

# Keep labels on the clear side of a ring, including while a capture resolves.
class RingView:
	var above := -1.0
	var below := -1.0
	var left := -1.0
	var right := -1.0
	var middle := -1.0
	var side := Vector2.DOWN
	var counts: Dictionary[int, int] = {}

	func label_side(time: float, contested: bool) -> Vector2:
		if above < time and (contested or below >= time):
			return Vector2.UP
		if below < time:
			return Vector2.DOWN
		if left < time:
			return Vector2.LEFT
		if right < time:
			return Vector2.RIGHT
		return Vector2.ZERO

var rings: Dictionary[Field.Well, RingView] = {}
var pointed_area := -1
var order_at := Vector2.ZERO
var order_time := -1.0

# Batch the many small circles as tinted quads.
static var disc := _disc()
static var glow := _disc(true)

static func _disc(soft := false) -> Texture2D:
	var texture := GradientTexture2D.new()
	texture.gradient = Gradient.new()
	var clear := Color(1, 1, 1, 0)
	texture.gradient.offsets = PackedFloat32Array([0.0 if soft else 0.96, 1.0])
	texture.gradient.colors = PackedColorArray([Color.WHITE, clear])
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1, 0.5)
	return texture

static func dot(canvas: CanvasItem, at: Vector2, radius: float, color: Color) -> void:
	var extent := Vector2.ONE * radius
	canvas.draw_texture_rect(disc, Rect2(at - extent, extent * 2), false, color)

func _glow(at: Vector2, radius: Vector2, color: Color) -> void:
	draw_texture_rect(glow, Rect2(at-radius,2*radius), false, color)

func start(sim: Battle) -> void:
	game = sim
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ground = Terrain.new()
	add_child(ground)
	ground.build(sim.field)
	population.resize(STRIDE*(int(Field.SIZE.y/Field.CELL)+3))
	banner_space.resize(game.houses.size())
	for well in game.field.wells:
		rings[well] = RingView.new()
	_scatter(sim.field)
	var dye := ShaderMaterial.new()
	dye.shader = preload("res://game/cloth.gdshader")
	units.material = dye
	add_child(units)
	add_child(details)
	units.draw.connect(_paint_armies)
	details.draw.connect(_paint_details)
	game.struck.connect(_strike)
	game.damaged.connect(func(u: Spirit): hurt[u] = -1.0)
	ground.view(game.houses[0].home.lerp(Field.SIZE / 2, 0.16), 58, size)

# Merge simultaneous impacts on the same spot, keeping critical hits visible.
func _strike(source: Vector2, target: Vector2, team: int, critical: bool) -> void:
	var cell := Vector2i(target/1.6)
	var hit: Strike = strikes.get(cell)
	if not hit:
		hit = Strike.new()
		strikes[cell] = hit
	elif not critical and game.elapsed-hit.time < 0.16:
		return
	hit.source = source
	hit.target = target
	hit.team = team
	hit.critical = critical
	hit.time = game.elapsed

# Cosmetic clusters have their own seed and no effect on paths or match randomness.
func _scatter(field: Field) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(field.phase * 1000000)
	for i in 148:
		var p := Vector2(rng.randf_range(1,Field.SIZE.x-1),rng.randf_range(1,Field.SIZE.y-1))
		if field.open_point(p) != p or field.well_at(p):
			continue
		if field.homes.any(func(home: Vector2): return p.distance_squared_to(home)<36):
			continue
		var kind := rng.randi_range(0,2)
		var width := rng.randf_range(0.84,1.75)
		outcrops.append(Vector4(p.x,p.y,kind,width))
		if i % 2 == 0:
			outcrops.append(Vector4(p.x-0.62*width,p.y+0.18,2,0.6*width))
			outcrops.append(Vector4(p.x+0.55*width,p.y+0.29,1,0.46*width))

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

func type_for(team: int) -> int:
	return unit_type if team == 0 else team % UnitArt.NAMES.size()

func _stride(u: Spirit) -> float:
	return sin((game.elapsed + alpha * Battle.DT) * 8.0 + u.serial * 2.4)

func _height(u: Spirit, kind: int, pixels: float) -> float:
	var lift := 0.0
	if kind == UnitArt.Type.SPRINGHEEL:
		lift = 0.52 * absf(_stride(u))
	elif u.pos != u.previous:
		lift = 0.12 * absf(_stride(u))
	return (UNIT_SIZE[kind] * SOLE[kind] + lift) * pixels

func refresh(fraction: float) -> void:
	alpha = fraction
	if population_time != game.elapsed:
		population.fill(0)
		for cell in game.occupied:
			population[(cell.y+1)*STRIDE + cell.x+1] = game.bins[cell].units.size()
		# Interpolate banner travel with the troops as a crowd arrives or disperses.
		for h in game.houses:
			var target := _density(h.home)
			var prior := banner_space[h.id].y if game.elapsed-population_time < 0.55 else target
			banner_space[h.id] = Vector2(prior,move_toward(prior,target,0.2))
		population_time = game.elapsed
		for cell in strikes.keys():
			if game.elapsed-strikes[cell].time >= 0.4:
				strikes.erase(cell)
		for well in game.field.wells:
			_ring_view(well)
			# Defending an already owned ring against a brief contest isn't a new claim.
			if well.owner >= 0 and well.owner != last_owner.get(well,Field.Well.EMPTY):
				captures[well] = game.elapsed
			if well.owner != Field.Well.CONTESTED:
				last_owner[well] = well.owner
			if well.owner < 0 or game.elapsed-captures.get(well,-1.0) >= 0.8:
				captures.erase(well)
	# Start reactions at the first displayed frame, even after several simulation ticks.
	var now := game.elapsed+alpha*Battle.DT
	for u in hurt.keys():
		if hurt[u] < 0:
			hurt[u] = now
		elif now-hurt[u] >= (0.08 if u.hp > 0 else 0.8):
			hurt.erase(u)
	queue_redraw()
	units.queue_redraw()
	details.queue_redraw()

func _ring_view(well: Field.Well) -> void:
	var view := rings[well]
	view.counts.clear()
	# Check only nearby bins. Feet are at the bottom of each tall sprite.
	var nearby := Rect2i(Vector2i(well.center/Field.CELL)-Vector2i(2,1),Vector2i(5,4))
	for cell in game.occupied:
		if not nearby.has_point(cell):
			continue
		for u in game.bins[cell].units:
			var delta := u.pos-well.center
			if u.hp<=0 or delta.y < -6 or delta.y>8:
				continue
			# Briefly reserve the space so the plate doesn't flicker between sides.
			if delta.y > -1.5 and delta.y < 4:
				if delta.x < -2.6:
					view.left = game.elapsed+0.4
				elif delta.x > 2.6:
					view.right = game.elapsed+0.4
			if absf(delta.x)>4.8:
				continue
			if delta.y < -0.2:
				view.above = game.elapsed+0.4
			if delta.y > 2.4:
				view.below = game.elapsed+0.4
			if delta.y > -2 and delta.y < 4:
				view.middle = game.elapsed+0.4
			if well.owner==Field.Well.CONTESTED and well.contains(u.pos):
				view.counts[u.team] = view.counts.get(u.team,0)+1
	view.side = view.label_side(game.elapsed,well.owner==Field.Well.CONTESTED)

func banner_position(h: House) -> Vector2:
	var space := banner_space[h.id]
	var offset := 2.6+4.2*lerpf(space.x,space.y,alpha)
	return pos(h.home)+Vector2(0,size.x/ground.zoom_width*offset+16)

func _draw() -> void:
	var scale_px := size.x / ground.zoom_width
	var screen := Rect2(Vector2.ZERO, size)
	draw_texture_rect_region(ground.get_texture(), screen, ground.region(size))
	_landmarks(scale_px,screen)
	if game is Conquest:
		AreaView.field(self,game,scale_px)
		return
	for b in game.field.barriers:
		var radius := b.radii * Vector2(1.0,Terrain.TILT) * scale_px
		var frame := Rect2(pos(b.center) - radius, 2 * radius)
		if not screen.intersects(frame.grow(scale_px * 6)):
			continue
		_glow(frame.get_center()+Vector2(-1,0.6)*scale_px,radius*1.6,Color("713a6c45"))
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
		_glow(Vector2(0,5),Vector2.ONE*radius*1.35,Color("4427479a"))
		draw_circle(Vector2.ZERO, radius, SHADE)
		if h.hp > 0:
			var plaza := Vector2.ONE*radius
			draw_texture_rect(PLAZA,Rect2(-plaza, 2*plaza),false)
		draw_arc(Vector2.ZERO, radius, 0, TAU, 64, color if h.hp > 0 else Color.DIM_GRAY, 3, true)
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
	return "+%.1f/s" % House.WELL_INCOME[slot]

func _star(at: Vector2, width: float, color: Color, canvas: CanvasItem = self) -> void:
	if width < 0.5:
		return
	canvas.draw_colored_polygon([at+Vector2.UP*width,at+Vector2(0.22,-0.22)*width,at+Vector2.RIGHT*width,
		at+Vector2(0.22,0.22)*width,at+Vector2.DOWN*width,at+Vector2(-0.22,0.22)*width,
		at+Vector2.LEFT*width,at+Vector2(-0.22,-0.22)*width],color)

func _draw_well(well: Field.Well, scale_px: float) -> void:
	var center := pos(well.center)
	if not Rect2(Vector2.ZERO, size).grow(scale_px * 5).has_point(center):
		return
	# The ground contour never changes. Save it in map units and move the
	# whole ring when panning instead of sampling 48 heights every frame.
	if not well_rims.has(well):
		var contour := PackedVector2Array()
		for i in 48:
			var p := well.center + Vector2.from_angle(i * TAU / 48) * Field.WELL_RADIUS
			contour.append((pos(p)-center)/scale_px)
		well_rims[well] = contour
	var frame := Transform2D(0,Vector2.ONE*scale_px,0,center)
	var rim := frame * well_rims[well]
	var inner := frame.scaled_local(Vector2.ONE*0.91) * well_rims[well]
	var color := well_color(well)
	var contested := well.owner == Field.Well.CONTESTED
	var light := sin((game.elapsed + Battle.DT * alpha) * 4.0)
	var vacant := well.owner == Field.Well.EMPTY
	draw_colored_polygon(rim,Color(color,0.12 if vacant else 0.19))
	rim.append(rim[0])
	inner.append(inner[0])
	draw_polyline(rim,Color("6d432e") if vacant else Color("362134"),4.5,true)
	draw_polyline(rim,color,2.4,true)
	draw_polyline(inner,Color("fff3c5a0"),1.25,true)
	for i in [0,24]:
		var at := rim[i]
		var jewel := PackedVector2Array([at+Vector2(7,0),at+Vector2(0,5),at-Vector2(7,0),at-Vector2(0,5)])
		draw_colored_polygon(jewel,INK)
		_star(at,4.5,color)
		if contested:
			_glow(at,Vector2.ONE*(18+light*5),Color("ffffffbe"))
	if vacant:
		_glow(center-Vector2(0,13),Vector2.ONE*(39+2*light),Color("ffe16dbe"))
	elif well in captures:
		var phase := clampf((game.elapsed+Battle.DT*alpha-captures[well])/0.8,0,1)
		var pulse := frame.scaled_local(Vector2.ONE*(1.0+0.38*ease(phase,0.4))) * well_rims[well]
		pulse.append(pulse[0])
		draw_polyline(pulse,Color(color,0.85*(1-phase)),4,true)
		draw_polyline(pulse,Color(CANDLE,1-phase),2,true)
		for i in range(0,48,6):
			var spot := pulse[i]-Vector2(0,phase*18)
			_glow(spot,Vector2.ONE*17,Color(color,1-phase))
			_star(spot,9*(1-phase),Color("fff6cb"))

func on_base(h: House, point: Vector2) -> bool:
	var px := size.x / ground.zoom_width
	return Rect2(pos(h.home) - Vector2(3.2, 5.5) * px, Vector2(6.4, 6.8) * px).has_point(point)

# Project each cutout onto the salt in the same direction, even when it turns.
func _shadow(texture: Texture2D, at: Vector2, width: float, sole: float, facing := 1.0) -> void:
	units.draw_set_transform_matrix(Transform2D(Vector2(facing, 0), Vector2(0.93, -0.52), at))
	units.draw_texture_rect(texture, Rect2(-width * 0.5, -width * sole, width, width), false, UnitArt.SHADE)

# Blend the four nearest cell counts to keep ranks legible across cell edges.
func _density(at: Vector2) -> float:
	var grid := at.clamp(Vector2.ZERO,Field.SIZE) / Field.CELL + Vector2(0.5,0.5)
	var index := int(grid.y)*STRIDE + int(grid.x)
	var delta := grid - grid.floor()
	var top := lerpf(population[index],population[index+1],delta.x)
	var bottom := lerpf(population[index+STRIDE],population[index+STRIDE+1],delta.x)
	return smoothstep(5,23,lerpf(top,bottom,delta.y))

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
		var home := pos(h.home)
		var front := home.y
		if h in visible_bases:
			_shadow(UnitArt.BASES[kind], home, extent, 0.87)
			front += _density(h.home)*pixels*3.0
		for u in h.army:
			if not view.has_point(u.pos):
				continue
			var place := u.previous.lerp(u.pos,alpha)
			var at := pos(place)
			if not viewport.has_point(at):
				continue
			# Native vector sorting orders by screen y, then x, then the unit index.
			# Only scale the cutout. Its feet, path and combat positions stay fixed.
			var ratio := 1.0 - 0.55 * _density(place)
			var point := Vector4(at.y - _height(u,kind,pixels*ratio), at.x, visible_units.size(), ratio)
			var idle := u.waypoints.is_empty() and u.cooldown <= 0 and not u.rejoin
			if idle and not game.territories and at.y < front and h.at_home(u.pos):
				rear.append(point)
			else:
				depth.append(point)
			visible_units.append(u)
			if kind == UnitArt.Type.BIG_SHADOW:
				units.draw_set_transform(at)
				var wolf := Rect2(Vector2(-3.55, -0.15) * pixels*ratio, Vector2(3.6, 2.0) * pixels*ratio)
				units.draw_texture_rect(UnitArt.WOLF, wolf, false, UnitArt.SHADE)
			else:
				_shadow(UnitArt.UNITS[kind], at, pixels * ratio * UNIT_SIZE[kind], 0.5 + SOLE[kind], -u.face)
	_paint_spirits(rear,pixels,true)
	for h in visible_bases:
		var rect := Rect2(pos(h.home) - Vector2(0.5, 0.87) * extent, Vector2.ONE * extent)
		var base: Texture2D = UnitArt.BASES[type_for(h.id)]
		units.draw_texture_rect(base,rect.grow(3),false,Color("221424a6"))
		units.draw_texture_rect(base, rect, false, PALETTE[h.id])
	_paint_spirits(depth,pixels)
	_paint_fallen(pixels,view)
	depth.append_array(rear)

func _paint_spirits(layer: PackedVector4Array, pixels: float, behind := false) -> void:
	layer.sort()
	for point in layer:
		var u := visible_units[int(point.z)]
		var kind := type_for(u.team)
		var w: float = pixels * point.w * UNIT_SIZE[kind]
		var lean := _stride(u) * 0.09 if u.pos != u.previous else 0.0
		units.draw_set_transform(Vector2(point.y, point.x), lean, Vector2(-u.face, 1))
		var rect := Rect2(-w * 0.5, -w * 0.5, w, w)
		units.draw_texture_rect(UnitArt.UNITS[kind],rect,false,PALETTE[u.team])
		# The cloth shader uses translucent ink as a silhouette mask.
		if u in hurt:
			var age := maxf(0,game.elapsed+Battle.DT*alpha-hurt[u])
			units.draw_texture_rect(UnitArt.UNITS[kind],rect,false,Color("fff9e6",0.78*(1-age/0.08)))
		elif behind and point.w < 0.9:
			var shade := smoothstep(-1.0,6.0,game.houses[u.team].home.y-u.pos.y)
			var tint := Color("242041",shade*(1-point.w)*0.84)
			units.draw_texture_rect(UnitArt.UNITS[kind],rect,false,tint)
	units.draw_set_transform(Vector2.ZERO)

# Only the silhouette lingers. Fallen spirits leave the simulation immediately.
func _paint_fallen(px: float, view: Rect2) -> void:
	for u in hurt:
		if u.hp > 0 or not view.has_point(u.pos):
			continue
		var t := maxf(0,(game.elapsed+Battle.DT*alpha-hurt[u])/0.25)
		if t >= 1:
			continue
		var kind := type_for(u.team)
		var w: float = px*(1-0.55*_density(u.pos))*UNIT_SIZE[kind]
		var scale_xy := Vector2(-u.face*(1+0.12*sin(t*PI)),1-t*t)
		units.draw_set_transform(pos(u.pos),0,scale_xy)
		var rect := Rect2(-w*0.5,-w*(0.5+SOLE[kind]),w,w)
		var tint := Color.WHITE.lerp(PALETTE[u.team],smoothstep(0,0.65,t))
		units.draw_texture_rect(UnitArt.UNITS[kind],rect,false,Color(tint,0.96*(1-t*t)))
	units.draw_set_transform(Vector2.ZERO)

func _paint_details() -> void:
	var px := size.x / ground.zoom_width
	for h in visible_bases:
		var at := pos(h.home)
		var center := at - Vector2(0, px * 2.65)
		var ring := px * 3.6
		details.draw_arc(center, ring, -PI, 0, 64, Color("432233"), 4.5, true)
		details.draw_arc(center, ring, -PI, -PI + PI * h.shield / House.MAX_SHIELD, 64, CANDLE, 2.5, true)
		for j in 12:
			var p := center + Vector2.from_angle(-PI + (j + 0.5) * PI / 12) * ring
			details.draw_line(p - Vector2.DOWN * 6, p, Color("6c4a2b"), 5)
			if j < h.shield * 12 / House.MAX_SHIELD:
				var wick := p - Vector2(0, 7 + sin(game.elapsed * 6 + j))
				details.draw_line(p, wick, CANDLE, 3)
				details.draw_texture_rect(glow,Rect2(wick-Vector2(9,12),Vector2(18,24)),false,Color("ff9c2cab"))
				dot(details, wick, 2.4, Color("fff6b8"))
	var vitality := PackedFloat64Array()
	for h in game.houses:
		vitality.append(h.vitality())
	for point in depth:
		var u := visible_units[int(point.z)]
		var health := vitality[u.team]
		if u.hp < health:
			var width := 24*point.w
			var bar := Rect2(point.y - width/2, point.x - px * point.w * 1.18, width, 3)
			details.draw_rect(bar.grow(1), Color("1f1211"))
			bar.size.x *= u.hp / health
			details.draw_rect(bar, PALETTE[u.team])
	_paint_combat(px)
	var me := game.houses[0]
	if me.rally != me.home:
		var p := pos(me.rally)
		details.draw_line(p, p + Vector2.UP * 38, Color.WHITE, 2.0)
		details.draw_colored_polygon([p + Vector2(0,-38),p + Vector2(24,-32),p + Vector2(0,-23)], PALETTE[0])
	draw_order(details,pos(order_at))

func _paint_combat(px: float) -> void:
	var now := game.elapsed+Battle.DT*alpha
	var view := Rect2(Vector2.ZERO,size).grow(4*px)
	for cell in strikes:
		var hit := strikes[cell]
		var at := pos(hit.target)-Vector2(0,px*0.75)
		if not view.has_point(at):
			continue
		var t := minf(1,(now-hit.time)/0.4)
		var fade := 1-t*t
		var start := pos(hit.source)-Vector2(0,px*0.75)
		var direction := start.direction_to(at)
		var ink := Color(PALETTE[hit.team],fade)
		var light := Color(Color.WHITE,fade)
		var power := 1.45 if hit.critical else 1.0
		# A short streak follows the attacker's direction. Sparks peel away.
		var tail := start.lerp(at,ease(t,0.46))
		details.draw_line(tail,at,ink,6*power,true)
		details.draw_line(tail,at,light,2*power,true)
		var span := Vector2.ONE*px*power*(1.25-t)
		details.draw_texture_rect(glow,Rect2(at-span,2*span),false,Color("ff9424",fade))
		_star(at,16*power*(1-t),Color("af4a27",fade),details)
		_star(at,13*power*(1-t),light,details)
		for i in (6 if hit.critical else 3):
			var ray := direction.rotated((i-1)*TAU/6+0.45)*px*power
			var end := at+ray*(0.5+t*0.9)+Vector2(0,t*t*12)
			details.draw_line(end-ray*(1-t)*0.45,end,Color(CANDLE,fade),3,true)
	# A fallen spirit leaves a rising ember in its own color.
	for u in hurt:
		if u.hp > 0:
			continue
		var t := clampf((now-hurt[u])/0.8,0,1)
		var at := pos(u.pos)+Vector2(sin(t*TAU)*0.24,-0.7-3.6*t)*px
		if not view.has_point(at):
			continue
		var tint := Color(PALETTE[u.team],1-t*t)
		var span := Vector2(14,24)*(1-t*0.6)
		details.draw_texture_rect(glow,Rect2(at-span,2*span),false,tint)
		var tail := at+Vector2(-cos(t*TAU)*0.28,minf(0.7,t*4))*px
		var width := 8*(1-t*t)
		details.draw_colored_polygon([at-Vector2(width,0),at-Vector2(0,width),at+Vector2(width,0),tail],tint)
		dot(details,at,width,tint)
		dot(details,at,width*0.58,Color(Color.WHITE,1-t*t))

# Echo the same destination on the minimap without obscuring its objective.
func draw_order(canvas: CanvasItem, center: Vector2, bounds := Rect2()) -> Rect2:
	var age := game.elapsed + alpha * Battle.DT - order_time
	if age >= 0.65:
		return Rect2()
	var mini := bounds.has_area()
	var fade := minf(1.0,(0.65-age)*3)
	var radius := (9 + 12 * exp(-age*10)) if mini else (14 + 23 * exp(-age*10))
	# A diagonal chevron can point into a corner even at the smallest radius.
	var inset := bounds.grow(-6)
	var offset := PI/4 if mini and not inset.has_point(center) else 0.0
	for i in 4:
		var dir := Vector2.from_angle(offset+i*PI/2)
		var p := center + radius*dir
		if mini and not inset.has_point(p):
			continue
		var side := dir.orthogonal()*(4 if mini else 6)
		var end := p + dir*(4 if mini else 6)
		var mark := PackedVector2Array([end-side,p,end+side])
		canvas.draw_polyline(mark,Color(INK,fade),4 if mini else 5,true)
		canvas.draw_polyline(mark,Color(CANDLE,fade),2 if mini else 3,true)
	if not mini:
		canvas.draw_arc(center,8+age*38,0,TAU,36,Color(CANDLE,fade),2,true)
	return Rect2(center,Vector2.ZERO).grow(27 if mini else 44)
