class_name Terrain
extends SubViewport

var camera := Camera3D.new()
var field: Field
var focus: Vector2
var zoom_width := 58.0
const ANGLE := PI * 0.31
const TILT := sin(ANGLE)

func build(map: Field) -> void:
	field = map
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.rotation.x = -ANGLE
	camera.current = true
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Outside the playable bounds a muted strip keeps the map edge recognizable.
	var padding := 16
	var stride := int(Field.SIZE.x) + 2 * padding + 1
	for y in range(-padding, int(Field.SIZE.y) + padding + 1):
		for x in range(-padding, int(Field.SIZE.x) + padding + 1):
			var p := Vector2(x, y)
			var height := field.altitude(p)
			var shade := 1.0 + 0.035 * sin(x * 0.26) * cos(y * 0.37) + 0.02 * height
			if not Rect2(Vector2.ZERO, Field.SIZE + Vector2.ONE).has_point(p):
				shade *= 0.36
			surface.set_color(Color(shade, shade, shade * 1.05))
			surface.set_uv(p / 21)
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
	mat.set_shader_parameter("grain", preload("res://art/meadow.png"))
	obj.material_override = mat
	add_child(obj)

func view(center: Vector2, width: float, screen: Vector2) -> void:
	var zoom := clampf(width, 36, minf(82, 88 * TILT * screen.aspect()))
	var half := Vector2(zoom, zoom / screen.aspect() / TILT) * 0.5
	center = center.clamp(half - Vector2(6, 12), Field.SIZE - half + Vector2(6, 12))
	# Terrain is static between camera changes. Render at the window's pixel density.
	var pixels := get_window().size if is_inside_tree() else Vector2i(screen)
	if focus == center and zoom_width == zoom and size == pixels:
		return
	size = pixels
	focus = center
	zoom_width = zoom
	render_target_update_mode = UPDATE_ONCE
	camera.size = zoom_width
	camera.position = Vector3(focus.x, 100 * TILT, focus.y + 100 * cos(ANGLE))

func project(p: Vector2, screen: Vector2) -> Vector2:
	var offset := p - focus
	offset.y = offset.y * TILT - field.altitude(p) * cos(ANGLE)
	return screen * 0.5 + offset * screen.x / zoom_width

func pick(pixel: Vector2, screen: Vector2) -> Vector2:
	var plane := (pixel - screen * 0.5) * zoom_width / screen.x
	var p := focus + plane
	for i in 5:
		p.y = focus.y + (plane.y + field.altitude(p) * cos(ANGLE)) / TILT
	return p
