class_name AreaView
extends RefCounted

const Border = Territories.Border
const INK := Color("162333")
const GOLD := Color("ffde89")

# Sample along each edge so the visible borders follow the same elevation
# as picking and unit movement.
static func _project(board: Battlefield, polygon: PackedVector2Array) -> PackedVector2Array:
	var outline := PackedVector2Array()
	for i in polygon.size():
		var p := polygon[i-1]
		var q := polygon[i]
		var steps := ceili(p.distance_to(q)/1.5)
		for j in steps:
			outline.append(board.pos(p.lerp(q,float(j)/steps)))
	return outline

static func field(board: Battlefield, sim: Conquest, pixels: float) -> void:
	var visible := Rect2(Vector2.ZERO,board.size).grow(56)
	for a in sim.territories.areas:
		var shape := _project(board,a.polygon)
		var color: Color = Battlefield.PALETTE[a.owner] if a.owner >= 0 else Color("fff3db")
		var pointed := a.id == board.pointed_area
		if a.owner >= 0 or pointed:
			board.draw_colored_polygon(shape, Color(color,0.38 if pointed else 0.26))
		shape.append(shape[0])
		board.draw_polyline(shape,Color("3a253c99"),4,true)
		board.draw_polyline(shape,Color("fff5d5d9"),1.3,true)
		if a.owner >= 0 or pointed:
			var center := board.pos(a.center)
			for i in shape.size():
				shape[i] = shape[i].move_toward(center,5)
			board.draw_polyline(shape,Color(color,0.85),3,true)
	for edge in sim.territories.borders:
		var p := board.pos(edge.start)
		var q := board.pos(edge.end)
		if not visible.intersects(Rect2(p,q-p).abs().grow(4)):
			continue
		var mid := board.pos(edge.center())
		if edge.kind == Border.Kind.OPEN:
			# Paired chevrons mark an open crossing in either direction.
			board.draw_set_transform(mid,(q-p).angle())
			for side in [-1,1]:
				var arrow := PackedVector2Array([Vector2(-7,side*4),Vector2(0,side*10),Vector2(7,side*4)])
				board.draw_polyline(arrow,INK,5,true)
				board.draw_polyline(arrow,GOLD,2,true)
			board.draw_set_transform(Vector2.ZERO)
		else:
			var lake := edge.kind == Border.Kind.LAKE
			var texture := Battlefield.POOL if lake else Battlefield.RIDGE
			var n := maxi(1,ceili(p.distance_to(q)/(pixels*(10 if lake else 6))))
			for j in n:
				var at := board.pos(edge.start.lerp(edge.end,(j+0.5)/n))
				var w := p.distance_to(q) / n * 1.18
				var h := minf(w*0.75,pixels*(4.4 if lake else 3.8))
				board.draw_set_transform(at,wrapf((q-p).angle(),-PI/2,PI/2))
				board.draw_texture_rect(texture,Rect2(-w/2,-h/2,w,h),false)
			board.draw_set_transform(Vector2.ZERO)
	for id in sim.selected:
		var shape := _project(board,sim.territories.areas[id].polygon)
		shape.append(shape[0])
		board.draw_polyline(shape,INK,7,true)
		board.draw_polyline(shape,GOLD,4,true)
	for a in sim.territories.areas:
		if a.troops.size() != 1 or a.owner < 0:
			continue
		for dest in a.headings():
			var gate := board.pos(a.neighbors[dest].center())
			var start := board.pos(a.center)
			var dir := start.direction_to(gate)
			var at := gate - dir*34
			var color: Color = Battlefield.PALETTE[a.owner]
			board.draw_set_transform(at,dir.angle())
			var tip := PackedVector2Array([Vector2(11,0),Vector2(-6,10),Vector2(-3,0),Vector2(-6,-10),Vector2(11,0)])
			board.draw_polyline(tip,INK,5,true)
			board.draw_polyline(tip,Color.WHITE,2,true)
			board.draw_colored_polygon(tip.slice(0,4),color)
			board.draw_set_transform(Vector2.ZERO)
