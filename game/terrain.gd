class_name Terrain
extends SubViewport

var camera := Camera3D.new()
var field: Field
var focus: Vector2
var zoom_width := 58.0
const ANGLE := PI * 0.31
const TILT := sin(ANGLE)
const MARGIN := Vector2(6,12)
const MAP_WIDTH := Field.SIZE.x + 2*MARGIN.x

# Reuse one seamless cellular texture for all salt flats.
static var crust: NoiseTexture2D

func build(map: Field) -> void:
	field = map
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.rotation.x = -ANGLE
	camera.current = true
	# Bake the stationary mesh at 18 pixels per map unit. Panning only changes
	# the sampled rectangle, so the 3D pass stays idle even when moving.
	size = Vector2i(MAP_WIDTH*18, ceili((Field.SIZE.y + 2*MARGIN.y)*TILT*18))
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
	if not crust:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_CELLULAR
		noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		noise.fractal_type = FastNoiseLite.FRACTAL_NONE
		noise.frequency = 0.024
		crust = NoiseTexture2D.new()
		crust.width = 1024
		crust.height = 1024
		crust.seamless = true
		crust.normalize = false
		crust.noise = noise
	mat.set_shader_parameter("crust",crust)
	crust.changed.connect(func(): render_target_update_mode = UPDATE_ONCE)
	obj.material_override = mat
	add_child(obj)

func view(center: Vector2, width: float, screen: Vector2) -> void:
	var zoom := clampf(width, 36, minf(82, 88 * TILT * screen.aspect()))
	var half := Vector2(zoom, zoom / screen.aspect() / TILT) * 0.5
	focus = center.clamp(half - MARGIN, Field.SIZE - half + MARGIN)
	zoom_width = zoom

func region(screen: Vector2) -> Rect2:
	var pixels := size.x / MAP_WIDTH
	var center := Vector2(size)/2 + (focus-Field.SIZE/2)*Vector2(1,TILT)*pixels
	var extent := Vector2(zoom_width,zoom_width/screen.aspect())*pixels
	return Rect2(center-extent/2,extent)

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
