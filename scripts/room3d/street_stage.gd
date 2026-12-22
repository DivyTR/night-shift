extends SubViewport
## The title's street in 3D: the model from tools/blender/street.py with its baked light, a
## mirrored copy under the wet ground, traffic, a moon with a nightjar, and a camera that
## drifts, then flies in at your window when you clock in.

const StreetShader := preload("res://scripts/room3d/shaders/street.gdshader")
const RoadShader := preload("res://scripts/room3d/shaders/road.gdshader")
const PersonShader := preload("res://scripts/room3d/shaders/person.gdshader")
const GlowShader := preload("res://scripts/room3d/shaders/glow.gdshader")
const BeamShader := preload("res://scripts/room3d/shaders/beam.gdshader")
const HaloShader := preload("res://scripts/room3d/shaders/halo.gdshader")
const Person := preload("res://scripts/room3d/person.gd")
const SkyShader := preload("res://scripts/room3d/shaders/sky.gdshader")

const FROM := Vector3(1.7, 2.5, 22.0)
const AT := Vector3(1.7, 6.15, 0.0)
const FOV := 47.0
const WINDOW := Vector3(-3.23, 8.475, 0.0)  ## The middle of your window.
const SODIUM := Color(1.0, 0.6, 0.26)
const LAMPS := [Vector3(-7.6, 6.78, 4.05), Vector3(3.4, 6.78, 4.05), Vector3(14.2, 6.78, 4.05), Vector3(12.7, 4.2, -2.6), Vector3(6.9, 4.2, -2.6)]

var time := 0.0
var fly := 0.0  ## 0 on the pavement opposite, 1 at your window.
var camera: Camera3D
var _road: ShaderMaterial
var _movers := {}  # "car" and "truck": the nodes that move together, mirrored ones too.
var _lamp_glow: ShaderMaterial
var _sign: ShaderMaterial
var _bird: MeshInstance3D
var _beacon: MeshInstance3D
var _you: Person
var _sign_halo: ShaderMaterial


func _init() -> void:
	own_world_3d = true
	msaa_3d = Viewport.MSAA_4X
	size = Vector2i(1280, 720)
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	positional_shadow_atlas_size = 0


func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("05070d")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	camera = Camera3D.new()
	camera.fov = FOV
	camera.near = 0.05
	camera.far = 300.0
	add_child(camera)
	var light: Texture2D = load("res://assets/3d/street_light.png")
	_lamp_glow = _glow(3.2)
	_sign = _glow(1.35)
	var rooms := _glow(0.32)
	var tail := _glow(2.6)
	var metal := _metal()
	for flip: bool in [false, true]:
		var model := (load("res://assets/3d/street.glb") as PackedScene).instantiate() as Node3D
		if flip:  # What the puddles show.
			model.transform = Transform3D(Basis.from_scale(Vector3(1, -1, 1)), Vector3(0, -0.2, 0))
		add_child(model)
		var street := model.get_node("street") as MeshInstance3D
		for i in street.mesh.get_surface_count():
			var kind := str(street.mesh.surface_get_material(i).resource_name)
			var m := ShaderMaterial.new()
			if kind.ends_with("floor"):
				m.shader = RoadShader
				if not flip:
					_road = m
			else:
				m.shader = StreetShader
				m.set_shader_parameter("surface", 1 if kind.ends_with("brick") else 0)
			m.set_shader_parameter("t_light", light)
			street.set_surface_override_material(i, m)
		if flip:
			_hide_floor(street)
		for part: Array in [["glow_lamps", _lamp_glow], ["glow_sign", _sign], ["glow_rooms", rooms], ["car", metal], ["truck", metal], ["car_glow", tail], ["truck_glow", tail]]:
			(model.get_node(part[0]) as MeshInstance3D).material_override = part[1]
		for id: String in ["car", "truck"]:
			_movers.get_or_add(id, []).append_array([model.get_node(id), model.get_node(id + "_glow")])
	_make_sky()
	for i in 3:
		_beam(LAMPS[i] + Vector3(0, -3.3, 0), 6.5, 0.12, 3.0, SODIUM * 0.07)
		_halo(LAMPS[i] + Vector3(0, 0, 0.1), Vector2(3.4, 3.4), Vector2.ZERO, SODIUM * 0.42)
	_sign_halo = _halo(Vector3(-6.2, 14.65, -0.2), Vector2(13.5, 5.4), Vector2(0.6, 0.12), SODIUM * 0.16)
	_halo(WINDOW + Vector3(0, 0, 0.3), Vector2(4.6, 4.8), Vector2(0.2, 0.25), Color(1.0, 0.62, 0.3) * 0.16)
	_halo(Vector3(12.7, 2.2, -2.6), Vector2(9.0, 7.0), Vector2(0.3, 0.3), Color(1.0, 0.7, 0.4) * 0.09)
	_make_you()
	_move()


## The mirrored copy needs no ground of its own.
func _hide_floor(street: MeshInstance3D) -> void:
	var none := ShaderMaterial.new()
	none.shader = Shader.new()
	none.shader.code = "shader_type spatial;\nrender_mode unshaded;\nvoid fragment() { discard; }"
	for i in street.mesh.get_surface_count():
		if str(street.mesh.surface_get_material(i).resource_name).ends_with("floor"):
			street.set_surface_override_material(i, none)


func _glow(power: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = GlowShader
	m.set_shader_parameter("power", Vector3.ONE * power)
	return m


func _metal() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = PersonShader
	var pos: Array[Vector4] = []
	var col: Array[Vector4] = []
	for i in LAMPS.size():
		pos.append(Vector4(LAMPS[i].x, LAMPS[i].y, LAMPS[i].z, 13.0 if i < 3 else 5.0))
		col.append(Vector4(SODIUM.r, SODIUM.g, SODIUM.b, 1.0))
	m.set_shader_parameter("lamp_pos", pos)
	m.set_shader_parameter("lamp_col", col)
	m.set_shader_parameter("k_lamps", Vector3.ONE * 1.3)
	m.set_shader_parameter("k_ambient", Vector3(0.02, 0.025, 0.05))
	m.set_shader_parameter("rim", 0.5)
	return m


func _beam(at: Vector3, h: float, top: float, bottom: float, col: Color) -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = top
	cone.bottom_radius = bottom
	cone.height = h
	cone.cap_top = false
	cone.cap_bottom = false
	cone.radial_segments = 40
	var m := ShaderMaterial.new()
	m.shader = BeamShader
	m.set_shader_parameter("power", Vector3(col.r, col.g, col.b))
	var mi := MeshInstance3D.new()
	mi.mesh = cone
	mi.material_override = m
	mi.position = at
	add_child(mi)


func _halo(at: Vector3, s: Vector2, core: Vector2, col: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = HaloShader
	m.set_shader_parameter("power", Vector3(col.r, col.g, col.b))
	m.set_shader_parameter("core", core)
	var q := QuadMesh.new()
	q.size = s
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.position = at
	add_child(mi)
	# And in the puddles, drawn before the ground that lets it through.
	var wet := mi.duplicate() as MeshInstance3D
	wet.material_override = m.duplicate()
	wet.material_override.render_priority = -1
	wet.position.y = -0.2 - at.y
	add_child(wet)
	return m


## You, at the desk behind the warm window, lit by its lamp and your screen.
func _make_you() -> void:
	var floor_y := WINDOW.y - 1.675
	_you = Person.new("player")
	_you.position = Vector3(WINDOW.x + 0.3, floor_y, -1.62)
	_you.seated = true
	_you.action = "type"
	_you.seat_y = 0.5
	_you.keys = [Vector3(WINDOW.x + 0.2, floor_y + 0.85, -1.22), Vector3(WINDOW.x + 0.02, floor_y + 0.85, -1.22)]
	_you.look = Vector3(WINDOW.x - 0.12, floor_y + 1.02, -1.0)
	add_child(_you)
	var m := _you.material
	m.set_shader_parameter("lamp_pos", [Vector4(WINDOW.x - 0.4, floor_y + 1.45, -0.8, 0.5), Vector4(WINDOW.x, floor_y + 2.8, -1.4, 1.1), Vector4.ZERO, Vector4.ZERO, Vector4.ZERO] as Array[Vector4])
	m.set_shader_parameter("lamp_col", [Vector4(1.0, 0.66, 0.34, 1), Vector4(1.0, 0.72, 0.45, 1), Vector4.ZERO, Vector4.ZERO, Vector4.ZERO] as Array[Vector4])
	m.set_shader_parameter("k_laptop", Vector3(0.6, 0.8, 1.0) * 0.8)
	m.set_shader_parameter("screen_pos", [Vector4(WINDOW.x - 0.2, floor_y + 1.0, -1.05, 0.12), Vector4.ZERO, Vector4.ZERO, Vector4.ZERO] as Array[Vector4])
	m.set_shader_parameter("screen_dir", [Vector4(0.45, 0.1, -0.89, 0), Vector4.ZERO, Vector4.ZERO, Vector4.ZERO] as Array[Vector4])


func _make_sky() -> void:
	var sky := ShaderMaterial.new()
	sky.shader = SkyShader
	sky.set_shader_parameter("span", Vector2(280, 90))
	sky.set_shader_parameter("horizon", 12.0)
	sky.set_shader_parameter("grain_scale", 4.2)
	sky.set_shader_parameter("moon_at", Vector2(9.0, 38.5))
	sky.set_shader_parameter("moon_size", 3.1)
	sky.set_shader_parameter("moon_full", 1.0)
	var quad := QuadMesh.new()
	quad.size = Vector2(280, 90)
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = sky
	mi.position = Vector3(6, 31, -62)
	add_child(mi)
	# The nightjar: two wings and a body, dark against the moon.
	_bird = MeshInstance3D.new()
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color("04060c")
	black.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bird.material_override = black
	add_child(_bird)
	_beacon = MeshInstance3D.new()
	var dot := SphereMesh.new()
	dot.radius = 0.09
	dot.height = 0.18
	_beacon.mesh = dot
	var red := black.duplicate() as StandardMaterial3D
	red.albedo_color = Color("ff5a45")
	_beacon.material_override = red
	_beacon.position = Vector3(-0.9, 16.25, -1.6)
	add_child(_beacon)


func _flap(up: float) -> void:
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: float in [-1.0, 1.0]:
		var elbow := Vector3(s * 0.8, 0.45 * up, 0)
		var tip := Vector3(s * 1.75, 0.1 * up, 0)
		for v: Vector3 in [Vector3(0, 0.12, 0), elbow + Vector3(0, 0.12, 0), Vector3(0, -0.2, 0),
				elbow + Vector3(0, 0.12, 0), elbow + Vector3(0, -0.26, 0), Vector3(0, -0.2, 0),
				elbow + Vector3(0, 0.12, 0), tip, elbow + Vector3(0, -0.26, 0)]:
			im.surface_add_vertex(v)
	for v: Vector3 in [Vector3(-0.13, 0.15, 0), Vector3(0.13, 0.15, 0), Vector3(0, -0.85, 0), Vector3(-0.13, 0.15, 0), Vector3(0.13, 0.15, 0), Vector3(0, 0.32, 0)]:
		im.surface_add_vertex(v)
	im.surface_end()
	_bird.mesh = im


func _process(delta: float) -> void:
	time += delta
	_you.update(delta)
	_move()


func _move() -> void:
	# The car on the near lane, the 4 am truck on the far one.
	var car := -34.0 + fmod(time + 4.0, 13.0) * 9.0
	var truck := 40.0 - fmod(time + 2.0, 21.0) * 7.0
	for n: Node3D in _movers.car:
		n.position = Vector3(car, 0, 9.4)
	for n: Node3D in _movers.truck:
		n.position = Vector3(truck, 0, 5.75)
	_road.set_shader_parameter("beams", [Vector4(car + 1.6, 9.4, 1.0, 1.6), Vector4(truck - 3.8, 5.75, -1.0, 1.8)] as Array[Vector4])
	var fly_by := fmod(time + 10.0, 17.0)
	_bird.visible = fly_by < 6.0
	_bird.position = Vector3(-14.0 + fly_by * 9.0, 57.0 + sin(fly_by * 1.7) * 1.2, -58.0)
	_flap(sin(time * 11.0) * (0.4 + 0.6 * float(fmod(time, 1.7) < 1.1)))
	_beacon.visible = fmod(time, 1.6) < 0.25
	var buzz := 1.0 if fmod(time, 9.7) > 0.09 and fmod(time + 2.0, 13.3) > 0.06 else 0.4  # The sign's old tubes.
	_sign.set_shader_parameter("power", Vector3.ONE * 1.35 * buzz)
	_sign_halo.set_shader_parameter("power", Vector3(SODIUM.r, SODIUM.g, SODIUM.b) * 0.16 * buzz)
	# A slow drift, then in at the window.
	var from := FROM + Vector3(sin(time * 0.13) * 0.7, sin(time * 0.17) * 0.12, 0)
	var e := fly * fly * (3.0 - 2.0 * fly)
	var goal := WINDOW + Vector3(0.14, -0.14, 1.0)
	var p := from.lerp(goal, e) + Vector3(0, sin(e * PI) * 0.8, 0)
	var at := AT.lerp(WINDOW + Vector3(0.14, -0.3, -1.5), smoothstep(0.0, 0.55, e))
	camera.transform = Transform3D(Basis.IDENTITY, p).looking_at(at)
