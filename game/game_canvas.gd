class_name GameCanvas
extends Control

# Shared drawing and hit testing for the menus and command deck.
enum Icon { HEALTH, SPAWN, ATTACK, DAMAGE, REGEN, CRIT, GOLD, SHIELD,
	SHRINE, ARMY, TIME, PAUSE, BOOK, SETTINGS, EXIT, TERRAIN,
	BATTLE, SOUND, DISPLAY, UPDATE, SELECT, HOME, RECALL, ARROW,
	STONE, CHECK, ADVANCE, MOVE, FLAG, CUP, GEM, ALERT }
const ICONS := preload("res://art/insignia.svg")
const SERIF := preload("res://art/DejaVuSerif.ttf")
const GOLD := Color("f5ca7a")
const IVORY := Color("fff3d4")
const LIGHT := Color("f4f4ef")
const MUTED := Color("bccbd3")
const INK := Color("0d1926")
const BRASS := Color("a08557")
const LINE := Color("e0d3af40")
const TILE := Color("23384a")
const ACCENTS := [Color("ff9485"), Color("ffe198"), Color("77ddea"),
	Color("ffb278"), Color("a3e6ac"), Color("dcadff")]

var buttons := {}
var hovered := ""
var bold := FontVariation.new()
var washes := {}

func _init() -> void:
	bold.base_font = ThemeDB.fallback_font
	bold.variation_embolden = 0.55

func hit(point: Vector2) -> String:
	for id in buttons:
		if buttons[id].has_point(point):
			return id
	return ""

func _icon(index: int, center: Vector2, width := 24.0, color := GOLD) -> void:
	var cell := ICONS.get_width() / 8
	var source := Rect2((index % 8) * cell, (index / 8) * cell, cell, cell)
	draw_texture_rect_region(ICONS, Rect2(center - Vector2.ONE * width / 2, Vector2.ONE * width), source, color)

func coin(center: Vector2, width: float, opacity := 1.0) -> void:
	_icon(Icon.GOLD,center,width,Color(Color.WHITE,opacity))

# Position text by its optical middle, using the same baseline for a whole row.
func _text(value: String, center: Vector2, px: int, color := LIGHT, font: Font = null,
		align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	if not font:
		font = ThemeDB.fallback_font
	var at := center
	if align != HORIZONTAL_ALIGNMENT_LEFT:
		var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		at.x -= width * (0.5 if align == HORIZONTAL_ALIGNMENT_CENTER else 1.0)
	at.y += (font.get_ascent(px) - font.get_descent(px)) * 0.5
	draw_string(font, at.round(), value, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)

func _left(value: String, at: Vector2, px := 18, color := LIGHT, font: Font = null) -> void:
	_text(value, at, px, color, font, HORIZONTAL_ALIGNMENT_LEFT)

func _right(value: String, at: Vector2, px := 18, color := LIGHT, font: Font = null) -> void:
	_text(value, at, px, color, font, HORIZONTAL_ALIGNMENT_RIGHT)

func _wash(top: Color, bottom: Color) -> Texture2D:
	var key := Vector2i(top.to_rgba32(), bottom.to_rgba32())
	if key not in washes:
		var tex := GradientTexture2D.new()
		tex.width = 2
		tex.height = 128
		tex.fill_to = Vector2(0, 1)
		tex.gradient = Gradient.new()
		tex.gradient.colors = [top, bottom]
		washes[key] = tex
	return washes[key]

func _plate(r: Rect2, top: Color, bottom: Color, edge := Color.TRANSPARENT, cut := 7.0) -> void:
	var a := r.position
	var b := r.end
	var points := PackedVector2Array([a + Vector2(cut,0), Vector2(b.x-cut,a.y),
		Vector2(b.x,a.y+cut), b - Vector2(0,cut), b - Vector2(cut,0),
		Vector2(a.x+cut,b.y), Vector2(a.x,b.y-cut), a + Vector2(0,cut)])
	if top == bottom:
		draw_colored_polygon(points, top)
	else:
		# Interpolate the bevel colors directly, without swapping textures per tile.
		var high := top.lerp(bottom,cut/r.size.y)
		var low := bottom.lerp(top,cut/r.size.y)
		draw_polygon(points,PackedColorArray([top,top,high,low,bottom,bottom,low,high]))
	if edge.a > 0:
		points.append(points[0])
		draw_polyline(points, edge, 1.25, true)

func _diamond(at: Vector2, radius: float, color := GOLD) -> void:
	draw_colored_polygon([at + Vector2.UP * radius, at + Vector2.RIGHT * radius,
		at + Vector2.DOWN * radius, at + Vector2.LEFT * radius], color)

func _panel(r: Rect2, large := false) -> void:
	var cut := 18.0 if large else 9.0
	var shadow := r.grow(2)
	shadow.position.y += 4
	_plate(shadow, Color("04091259"), Color("04091259"), Color.TRANSPARENT, cut)
	_plate(r, Color("1b3042fc"), Color("0b1623fc"), BRASS, cut)
	var mid := Vector2(r.get_center().x,r.position.y)
	draw_line(mid - Vector2(44,0), mid + Vector2(44,0), GOLD, 2)
	_diamond(mid, 5, GOLD)
	if large:
		for side in [Vector2(1,1),Vector2(-1,1),Vector2(1,-1),Vector2(-1,-1)]:
			var p: Vector2 = r.get_center() - r.size * side / 2
			draw_polyline([p + side * Vector2(46,7), p + side * Vector2(21,7),
				p + side * Vector2(7,21), p + side * Vector2(7,46)], BRASS, 1.5, true)
			_diamond(p + side * 16, 3)

func _keycap(value: String, at: Vector2, width := 25.0, color := IVORY) -> void:
	var box := Rect2(at.x - width/2, at.y - 11, width, 22)
	_plate(box, INK, INK, Color(color, 0.28), 3)
	_text(value, at, 15, color, bold)

func _button(id: String, title: String, box: Rect2, primary := false, icon := -1, px := 19) -> void:
	buttons[id] = box
	var over := hovered == id
	var center := box.get_center()
	if primary:
		_plate(box, Color("d75437") if over else Color("be3929"), Color("7c1d1b"), GOLD, 11)
		var inset := box.grow(-4)
		_plate(inset, Color.TRANSPARENT, Color.TRANSPARENT, Color("ffdb9270"), 9)
		for side in [-1,1]:
			var end := center + Vector2(side*(box.size.x/2 - 22),0)
			_diamond(end, 5)
			draw_line(end, end - Vector2(18*side,0), GOLD, 1.4)
	else:
		_plate(box, TILE.lightened(0.09) if over else TILE, Color("162637"), GOLD if over else LINE)
	if icon >= 0:
		var half := ThemeDB.fallback_font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x * 0.5
		_icon(icon,center - Vector2(half+6,0),22)
		center.x += 16
	_text(title, center, px, IVORY if primary or over else LIGHT, bold if primary else null)

func _sun(center: Vector2, radius: float) -> void:
	for i in 16:
		var dir := Vector2.from_angle(i * TAU / 16)
		var base := center + dir * radius * 0.59
		var point := center + dir * radius * (1.0 if i%2 == 0 else 0.8)
		var arm := dir.orthogonal() * radius * 0.09
		draw_colored_polygon([base-arm,point,base+arm], GOLD)
	draw_circle(center, radius * 0.5, GOLD, false, 1.6, true)
	draw_circle(center, radius * 0.39, IVORY, true, -1, true)
