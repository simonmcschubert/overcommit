class_name AreaView
extends RefCounted

const Border = Territories.Border
const INK := Color("162333")
const GOLD := Color("ffde89")

# Store the outlines in the same projected map coordinates as the terrain
# bake. Panning only moves the visible polygons.
var outlines: Array[PackedVector2Array] = []
var bounds: Array[Rect2] = []

func build(ground: Terrain, map: Territories) -> void:
	for a in map.areas:
		var shape := PackedVector2Array()
		for i in a.polygon.size():
			var p := a.polygon[i-1]
			var q := a.polygon[i]
			var steps := ceili(p.distance_to(q)/1.5)
			for j in steps:
				shape.append(ground.relief(p.lerp(q,float(j)/steps)))
		var rect := Rect2(shape[0],Vector2.ZERO)
		for p in shape:
			rect = rect.expand(p)
		outlines.append(shape)
		bounds.append(rect)

func field(board: Battlefield, sim: Conquest, pixels: float) -> void:
	var visible := Rect2(Vector2.ZERO,board.size).grow(56)
	var focus := board.ground.focus * Vector2(1,Terrain.TILT)
	var screen := Transform2D(0,Vector2.ONE*pixels,0,board.size/2-focus*pixels)
	for a in sim.territories.areas:
		if not visible.intersects(screen * bounds[a.id]):
			continue
		var shape := screen * outlines[a.id]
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
			_barrier(board,edge,p,q,pixels)
	for id in sim.selected:
		var shape := screen * outlines[id]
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

# Only the water follows the angle of the edge. Step upright outcrops down
# steep borders so the rock faces always catch light from above.
func _barrier(board: Battlefield, edge: Border, p: Vector2, q: Vector2, px: float) -> void:
	var lake := edge.kind == Border.Kind.LAKE
	var delta := q-p
	var length := delta.length()
	var slope := absf(delta.y) / length
	var span := 10.0 if lake else lerpf(6.6,2.8,slope)
	var n := maxi(1,ceili(length/(px*span)))
	var unit := length/n
	for j in n:
		var t := (j+0.5)/n
		if p.y > q.y:
			t = 1.0-t
		var at := board.pos(edge.start.lerp(edge.end,t))
		if lake:
			var w := unit*1.18
			var h := minf(w*0.75,px*4.4)
			board.draw_set_transform(at,wrapf(delta.angle(),-PI/2,PI/2))
			board.draw_texture_rect(Terrain.POOL,Rect2(-w/2,-h/2,w,h),false)
		else:
			var width := unit*lerpf(1.38,1.72,slope)
			var height := width*lerpf(0.48,0.82,slope)
			var texture: Texture2D = Terrain.RIDGES[1 + (edge.a+j)%2]
			var rect := Rect2(at-Vector2(width*0.5,height*0.66),Vector2(width,height))
			var shade := Vector2(width*0.72,height*0.5)
			board.draw_texture_rect(Battlefield.glow,Rect2(at-shade,2*shade),false,Color("221739ab"))
			board.draw_texture_rect(texture,rect,false)
	if lake:
		board.draw_set_transform(Vector2.ZERO)
