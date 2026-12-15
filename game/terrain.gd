class_name Terrain
extends SubViewport

var field: Field
var focus: Vector2
var zoom_width := 58.0
const ANGLE := PI * 0.31
const TILT := sin(ANGLE)
const MARGIN := Vector2(6,12)
const MAP_WIDTH := Field.SIZE.x + 2*MARGIN.x

const RIDGES := [
	preload("res://art/ruins.webp"),
	preload("res://art/mesa.webp"),
	preload("res://art/quartz.webp")
]
const POOL := preload("res://art/oasis.webp")
const RELICS := preload("res://art/relics.webp")
const MOSAIC := Rect2(0,0,320,320)
var scenery: Node2D

func build(map: Field) -> void:
	field = map
	var camera := Camera3D.new()
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.rotation.x = -ANGLE
	camera.current = true
	camera.size = MAP_WIDTH
	camera.position = Vector3(Field.SIZE.x/2,100*TILT,Field.SIZE.y/2 + 100*cos(ANGLE))
	render_target_update_mode = UPDATE_ONCE
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Outside the playable bounds a muted strip keeps the map edge recognizable.
	var padding := 16
	var stride := int(Field.SIZE.x) + 2 * padding + 1
	for y in range(-padding, int(Field.SIZE.y) + padding + 1):
		for x in range(-padding, int(Field.SIZE.x) + padding + 1):
			var p := Vector2(x, y)
			var height := field.altitude(p)
			var shade := 1.0
			if not Rect2(Vector2.ZERO, Field.SIZE + Vector2.ONE).has_point(p):
				shade *= 0.36
			surface.set_color(Color(shade, shade, shade))
			surface.set_uv(p / 46)
			surface.add_vertex(Vector3(p.x, height, p.y))
			if x < Field.SIZE.x + padding and y < Field.SIZE.y + padding:
				var k := (y + padding) * stride + x + padding
				for index in [k, k+1, k+stride, k+1, k+stride+1, k+stride]:
					surface.add_index(index)
	surface.generate_normals()
	var obj := MeshInstance3D.new()
	obj.mesh = surface.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://game/moor.gdshader")
	mat.set_shader_parameter("salt", preload("res://art/salt_bed.webp"))
	mat.set_shader_parameter("phase", field.phase)
	obj.material_override = mat
	add_child(obj)
	# Paint static details into the same viewport as the mesh. Changing the
	# crop never redraws them, and resizing only scales the saved commands.
	scenery = Node2D.new()
	scenery.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(scenery)
	scenery.draw.connect(_bake)

func _bake() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(field.phase * 1000000)
	for i in 235:
		var p := Vector2(rng.randf_range(2,Field.SIZE.x-2),rng.randf_range(2,Field.SIZE.y-2))
		if field.open_point(p) != p or field.well_at(p):
			continue
		if field.homes.any(func(home: Vector2): return p.distance_squared_to(home) < 33):
			continue
		var kind := rng.randi_range(1,3)
		var width := rng.randf_range(0.85,2.4)
		_relic(p,kind,width)
		if i % 3 == 0:
			_relic(p + Vector2(0.57,0.16)*width,1,width*0.68)
			_relic(p - Vector2(0.67,0.08)*width,2,width*0.53)
	var ridge := 0
	for b in field.barriers:
		var center := relief(b.center)
		var radius := b.radii * Vector2(1,TILT)
		var rect := Rect2(center-radius, radius*2)
		_shade(center+Vector2(-1,0.55),radius*1.65,0.63)
		if b.lake:
			scenery.draw_texture_rect(POOL, rect.grow(0.7), false)
		else:
			var rock: Texture2D = RIDGES[ridge % RIDGES.size()]
			ridge += 1
			rect = rect.grow_side(SIDE_TOP,2.4)
			var shadow := Rect2(rect.position+Vector2(-1.6,0.75),rect.size)
			scenery.draw_texture_rect(rock,shadow,false,Color("3c305c99"))
			scenery.draw_texture_rect(rock,rect,false)
	for well in field.wells:
		var radius := Vector2(1,TILT) * Field.WELL_RADIUS
		var center := relief(well.center)
		_shade(center,radius*1.45,0.65)
		scenery.draw_texture_rect_region(RELICS,Rect2(center-radius,radius*2),MOSAIC)

func _relic(p: Vector2, kind: int, width: float) -> void:
	var at := relief(p)
	var rect := Rect2(at-Vector2(0.5,0.79)*width,Vector2.ONE*width)
	_shade(at-Vector2(0.18,0)*width,Vector2(0.86,0.3)*width,0.65)
	scenery.draw_texture_rect_region(RELICS,rect,Rect2((kind%2)*320,(kind/2)*320,320,320))

func _shade(center: Vector2, radius: Vector2, opacity: float) -> void:
	scenery.draw_texture_rect(Battlefield.glow,Rect2(center-radius,2*radius),false,Color(0.13,0.08,0.24,opacity))

func view(center: Vector2, width: float, screen: Vector2) -> void:
	var zoom := clampf(width, 36, minf(82, 88 * TILT * screen.aspect()))
	var half := Vector2(zoom, zoom / screen.aspect() / TILT) * 0.5
	focus = center.clamp(half - MARGIN, Field.SIZE - half + MARGIN)
	zoom_width = zoom
	# Bake for physical pixels, not the scaled UI. Use stepped sizes so a
	# window drag rarely reallocates the texture. Panning just moves the crop.
	var window := get_window() if is_inside_tree() else null
	var pixels: float = window.size.x if window else screen.x
	var density := clampi(ceili(pixels / zoom / 3) * 3, 18, 36)
	var target := Vector2i(MAP_WIDTH*density, ceili((Field.SIZE.y + 2*MARGIN.y)*TILT*density))
	if size != target:
		size = target
		if scenery:
			scenery.scale = Vector2.ONE * density
			scenery.position = Vector2(size)/2 - Field.SIZE/2 * Vector2(1,TILT) * density
		render_target_update_mode = UPDATE_ONCE

func region(screen: Vector2) -> Rect2:
	var pixels := size.x / MAP_WIDTH
	var center := Vector2(size)/2 + (focus-Field.SIZE/2)*Vector2(1,TILT)*pixels
	var extent := Vector2(zoom_width,zoom_width/screen.aspect())*pixels
	return Rect2(center-extent/2,extent)

func relief(p: Vector2) -> Vector2:
	return Vector2(p.x,p.y*TILT - field.altitude(p)*cos(ANGLE))

func project(p: Vector2, screen: Vector2) -> Vector2:
	var offset := relief(p) - focus * Vector2(1,TILT)
	return screen * 0.5 + offset * screen.x / zoom_width

func pick(pixel: Vector2, screen: Vector2) -> Vector2:
	var plane := (pixel - screen * 0.5) * zoom_width / screen.x
	var p := focus + plane
	for i in 5:
		p.y = focus.y + (plane.y + field.altitude(p) * cos(ANGLE)) / TILT
	return p
