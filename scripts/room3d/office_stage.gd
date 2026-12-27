extends SubViewport
## The 3D office: the model from tools/blender/office.py, its baked light layers, the live
## screens, the people and the camera. It knows nothing about the game: OfficeRoom3D tells
## it what's going on (lights, alerts, who is where) and shows its picture.
##
## Axes: x along the room, y up, z towards the camera. The room logic works on the floor
## plane, as Vector2(x, z) in metres.

const Screens := preload("res://scripts/room3d/office_screens.gd")
const RoomShader := preload("res://scripts/room3d/shaders/room.gdshader")
const PersonShader := preload("res://scripts/room3d/shaders/person.gdshader")
const GlowShader := preload("res://scripts/room3d/shaders/glow.gdshader")
const ScreenShader := preload("res://scripts/room3d/shaders/screen.gdshader")
const GlassShader := preload("res://scripts/room3d/shaders/glass.gdshader")
const BeamShader := preload("res://scripts/room3d/shaders/beam.gdshader")
const SkyShader := preload("res://scripts/room3d/shaders/sky.gdshader")
const SteamShader := preload("res://scripts/room3d/shaders/steam.gdshader")
const Person := preload("res://scripts/room3d/person.gd")

const BACK_Z := -6.4
const FOV := 33.0
## The hanging lamps, as in office.py: position, strength, colour. The last is the strip
## light over the kitchen counter.
const LAMPS := [
	[Vector3(0.7, 2.36, -4.25), 2.1, Color(1.0, 0.72, 0.42)],
	[Vector3(-2.9, 2.4, -4.25), 1.0, Color(1.0, 0.8, 0.58)],
	[Vector3(-8.3, 2.44, -3.7), 1.1, Color(0.92, 0.95, 1.0)],
	[Vector3(7.3, 2.44, -4.1), 1.0, Color(1.0, 0.8, 0.58)],
	[Vector3(-8.65, 1.6, -6.2), 0.3, Color(0.72, 0.88, 1.0)],
]
const NIGHT_TINT := Color(0.42, 0.56, 1.0)
const DAWN_TINT := Color(1.0, 0.62, 0.36)
const LAPTOP_TINT := Color(0.55, 0.72, 0.95)
const DEV_TINT := Color(0.4, 0.78, 0.95)
const SERVER_TINT := Color(0.22, 0.5, 1.0)

var screens: Screens
var camera: Camera3D
var lit := 1.0  ## The lamps, 0-1.
var dawn := 0.0
var first_person := false  ## The camera is your eyes (`eye`, `eye_fov`) rather than following you.
var eye := Transform3D.IDENTITY
var eye_fov := 58.0
var board_color := Color(0.45, 0.75, 0.85)
var alert := 0.0  ## 0-1: the wallboard and laptop flash in alert_color.
var alert_color := Color.WHITE
var dev_screen := 1.0
var time := 0.0
var _lit_materials: Array[ShaderMaterial] = []  # Everything that takes the shared light uniforms.
var _screen_mats := {}
var _lamp_glow: ShaderMaterial
var _beams: Array[ShaderMaterial] = []
var _refresh := 0.0
var model: Node3D
var player: Person
var dev: Person
var phone_ringing := false
var phone_held := false
var doors := 0.0  ## 0-1: how far the warehouse doors stand open.
var night_layers := 1.0  ## Moonlight, for the title.
var _sky: ShaderMaterial
var _cards: Node3D
var _card_count := -1
var _mugs := {}
var _handset_home := Vector3.ZERO

# The camera. `aim` is what the room wants to look at; the stage eases towards it.
var aim_from := Vector3(0.7, 3.9, 4.6)
var aim_at := Vector3(0.7, 0.95, -4.0)
var aim_rate := 3.2
var _cam_from := Vector3.ZERO
var _cam_at := Vector3.ZERO
var _cam_fresh := true
var _dive := 0.0  # 0 following you, 1 filling the view with the laptop's screen.
var _dive_to := 0.0
var _dive_time := 1.0
var _screen := Transform3D.IDENTITY  # The laptop's screen: its middle, facing you along +z.
var _screen_size := Vector2.ONE


func _init() -> void:
	own_world_3d = true
	msaa_3d = Viewport.MSAA_4X
	size = Vector2i(1280, 720)
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	positional_shadow_atlas_size = 0


func _ready() -> void:
	screens = Screens.new()
	add_child(screens)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("05070d")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR  # The shaders do their own: film.gdshaderinc.
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	camera = Camera3D.new()
	camera.fov = FOV
	camera.near = 0.02
	camera.far = 160.0
	add_child(camera)
	model = (load("res://assets/3d/office.glb") as PackedScene).instantiate()
	add_child(model)
	_dress()
	_make_beams()
	_make_extras()
	player = Person.new("player")
	dev = Person.new("dev")
	for p: Person in [player, dev]:
		add_child(p)
		_lit_materials.append(p.material)
	_apply_light()
	_move_camera(0.0)


func _make_extras() -> void:
	_sky = ShaderMaterial.new()
	_sky.shader = SkyShader
	var quad := QuadMesh.new()
	quad.size = Vector2(170, 44)  # From right up against the glass you see a long way round.
	_sky.set_shader_parameter("span", quad.size)
	_sky.set_shader_parameter("horizon", 18.0)
	_sky.set_shader_parameter("sky_top", 14.0)
	var city := MeshInstance3D.new()
	city.mesh = quad
	city.material_override = _sky
	city.position = Vector3(-4.2, -0.8, -24.0)
	add_child(city)
	_cards = Node3D.new()
	add_child(_cards)
	# Mugs: one in your hand, one in Dev's, one on his desk.
	var all := (load(Person.SCENE) as PackedScene).instantiate()
	var mug := all.get_node("mug") as MeshInstance3D
	for id: String in ["player", "dev", "dev_desk"]:
		var m := MeshInstance3D.new()
		m.mesh = mug.mesh
		m.material_override = _shared(PersonShader)
		m.visible = false
		add_child(m)
		_mugs[id] = m
		_steam(m, Vector3(0, 0.2, 0))
	_mugs.dev_desk.position = Vector3(-3.18, 0.752, -4.68)
	all.free()
	_steam(self, Vector3(1.17, 0.95, -4.54))  # Over the mug that's always on your desk.
	var h := _mesh("handset")
	_handset_home = h.get_aabb().get_center()
	# The laptop's screen, from its quad: UVs run left to right, bottom to top.
	var arr := _mesh("screen_laptop").mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var at := {}
	for i in v.size():
		at[Vector2i(uv[i].round())] = v[i]
	var bl: Vector3 = at[Vector2i(0, 1)]  # glTF flips v.
	var br: Vector3 = at[Vector2i(1, 1)]
	var tl: Vector3 = at[Vector2i(0, 0)]
	var right := (br - bl).normalized()
	var up := (tl - bl).normalized()
	_screen = Transform3D(Basis(right, up, right.cross(up)), (br + tl) / 2.0)
	_screen_size = Vector2((br - bl).length(), (tl - bl).length())


func _steam(parent: Node, at: Vector3) -> void:
	var m := ShaderMaterial.new()
	m.shader = SteamShader
	var q := QuadMesh.new()
	q.size = Vector2(0.11, 0.24)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.position = at
	parent.add_child(mi)


## Shows or hides a mug: "player", "dev" (in the hand) or "dev_desk".
func show_mug(id: String, on: bool) -> void:
	_mugs[id].visible = on
	var who: Person = player if id == "player" else (dev if id == "dev" else null)
	if who:
		who.held = _mugs[id] if on else null


## The case board's cards: one per clue, joined by a red thread.
func set_cards(n: int) -> void:
	n = mini(n, 12)
	if n == _card_count:
		return
	_card_count = n
	for c in _cards.get_children():
		c.queue_free()
	if n == 0:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pins: Array[Vector3] = []
	for i in n:
		var c := Vector3(7.62 + (i % 4) * 0.187, 1.88 - int(i / 4) * 0.24 + ((i * 7) % 3 - 1) * 0.012, -6.352)
		var turn := deg_to_rad(((i * 37) % 11 - 5) * 1.3)
		_slab(st, c, Vector2(0.13, 0.165), turn, Color("f3ecd9"))
		for k in 4:
			_slab(st, c + Vector3(0, 0.025 - k * 0.022, 0.002), Vector2(0.09 - 0.02 * ((i + k) % 3), 0.006), turn, Color("8a8577"))
		pins.append(c + Vector3(0, 0.066, 0.004))
		_slab(st, pins[-1], Vector2(0.016, 0.016), 0.7, Color("d0402f"))
	for i in range(1, n):
		var d := pins[i] - pins[i - 1]
		_slab(st, (pins[i] + pins[i - 1]) / 2.0 + Vector3(0, 0, 0.002), Vector2(d.length(), 0.006), atan2(d.y, d.x), Color("d0402f"))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _shared(PersonShader)
	_cards.add_child(mi)


## A flat, turned rectangle facing the room.
func _slab(st: SurfaceTool, c: Vector3, s: Vector2, turn: float, col: Color) -> void:
	var r := Vector3(cos(turn), sin(turn), 0) * s.x / 2.0
	var u := Vector3(-sin(turn), cos(turn), 0) * s.y / 2.0
	for v: Vector3 in [c - r - u, c + r + u, c + r - u, c - r - u, c - r + u, c + r + u]:
		st.set_color(Color(col, 0.0))
		st.set_normal(Vector3(0, 0, 1))
		st.add_vertex(v)


## Gives each part of the model its material.
func _dress() -> void:
	for part: String in ["office", "front", "ceiling"]:
		var mi := _mesh(part)
		var light := "office" if part == "office" else "front"
		for i in mi.mesh.get_surface_count():
			var m := _shared(RoomShader)
			m.set_shader_parameter("t_lamps", load("res://assets/3d/%s_lamps.png" % light))
			m.set_shader_parameter("t_a", load("res://assets/3d/%s_layers_a.png" % light))
			m.set_shader_parameter("t_b", load("res://assets/3d/%s_layers_b.png" % light))
			var kind := str(mi.mesh.surface_get_material(i).resource_name)
			m.set_shader_parameter("surface", 1 if kind.ends_with("floor") else (2 if kind.ends_with("water") else 0))
			m.set_shader_parameter("back_z", BACK_Z)
			mi.set_surface_override_material(i, m)
	for id: String in ["handset", "leaf_0", "leaf_1"]:  # Things that move: lit as people are.
		_mesh(id).material_override = _shared(PersonShader)
	_lamp_glow = ShaderMaterial.new()
	_lamp_glow.shader = GlowShader
	_mesh("glow_lamps").material_override = _lamp_glow
	_mesh("glow_front_lamps").material_override = _lamp_glow
	for id: String in ["glow_always", "glow_text", "glow_front"]:
		var m := ShaderMaterial.new()
		m.shader = GlowShader
		m.set_shader_parameter("power", Vector3.ONE * (1.7 if id == "glow_always" else 1.0))
		m.set_shader_parameter("blink", id == "glow_always")
		_mesh(id).material_override = m
	var glass := ShaderMaterial.new()
	glass.shader = GlassShader
	_mesh("glass").material_override = glass
	for id: String in Screens.REGIONS:
		var m := ShaderMaterial.new()
		m.shader = ScreenShader
		m.set_shader_parameter("tex", screens.get_texture())
		m.set_shader_parameter("region", Screens.region(id))
		_mesh("screen_" + id).material_override = m
		_screen_mats[id] = m


## Looks out of your eyes, or from the camera that follows you: then the front wall and the
## ceiling, which would be in its way, aren't there.
func look_through_eyes(on: bool) -> void:
	first_person = on
	player.through_eyes = on
	player.visible = true
	for id: String in ["front", "ceiling", "glow_front", "glow_front_lamps"]:
		_mesh(id).visible = on
	cut()


func _mesh(id: String) -> MeshInstance3D:
	return model.get_node(id) as MeshInstance3D


## A material that hears about every change of light.
func _shared(shader: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	_lit_materials.append(m)
	return m


func _make_beams() -> void:
	for i in 4:
		var h := 1.9
		var cone := CylinderMesh.new()
		cone.top_radius = 0.2
		cone.bottom_radius = 1.15
		cone.height = h
		cone.cap_top = false
		cone.cap_bottom = false
		cone.radial_segments = 40
		var m := ShaderMaterial.new()
		m.shader = BeamShader
		var mi := MeshInstance3D.new()
		mi.mesh = cone
		mi.material_override = m
		mi.position = LAMPS[i][0] + Vector3(0, -h / 2.0 - 0.02, 0)
		mi.set_meta("col", LAMPS[i][2] * (0.075 if i == 0 else 0.04))
		add_child(mi)
		_beams.append(m)
		m.set_meta("col", mi.get_meta("col"))


## Moves the camera into the laptop's screen over `secs`, until the screen is all there is.
func dive(secs: float) -> void:
	_dive_to = 1.0
	_dive_time = maxf(secs, 0.01)


## Starts filling the view with the laptop's screen and pulls back to the room.
func pull_back(secs: float) -> void:
	_dive = 1.0
	_dive_to = 0.0
	_dive_time = maxf(secs, 0.01)


## Shows a picture on the laptop from now on: the desktop as you left it.
func laptop_shows(picture: Texture2D) -> void:
	_screen_mats.laptop.set_shader_parameter("tex", picture)
	_screen_mats.laptop.set_shader_parameter("region", Vector4(0, 0, 1, 1))


func diving() -> float:
	return _dive


## Puts the camera where it wants to be at once.
func cut() -> void:
	_cam_fresh = true


func _move_camera(delta: float) -> void:
	var k := 1.0 if _cam_fresh else 1.0 - exp(-aim_rate * delta)
	_cam_fresh = false
	_cam_from = _cam_from.lerp(aim_from, k)
	_cam_at = _cam_at.lerp(aim_at, k)
	var room := eye if first_person else Transform3D(Basis.IDENTITY, _cam_from).looking_at(_cam_at)
	camera.fov = eye_fov if first_person else FOV
	_dive = move_toward(_dive, _dive_to, delta / _dive_time)
	if _dive <= 0.0:
		camera.transform = room
		return
	# In front of the screen, just near enough for it to fill the view.
	var aspect := float(size.x) / float(size.y)
	var t := tan(deg_to_rad(FOV) / 2.0)
	var dist := minf(_screen_size.y / 2.0 / t, _screen_size.x / 2.0 / (t * aspect)) * 0.985
	var end := Transform3D(_screen.basis, _screen.origin + _screen.basis.z * dist)
	var e := _dive * _dive * _dive * (_dive * (6.0 * _dive - 15.0) + 10.0)
	# Over your right shoulder on the way.
	var over := _screen.origin + Vector3(0.66, 0.85, 1.45)
	var p := room.origin.lerp(over, e).lerp(over.lerp(end.origin, e), e)
	if first_person:  # Just leaning in.
		p = room.origin.lerp(end.origin, e)
		camera.fov = lerpf(eye_fov, FOV, e)
	camera.transform = Transform3D(Basis(room.basis.get_rotation_quaternion().slerp(end.basis.get_rotation_quaternion(), smoothstep(0.05, 0.95, e))), p)
	player.visible = _dive < 0.5 if first_person else p.distance_to(player.head_position()) > 0.62 and _dive < 0.86


## A point of the room on the picture, 0-1 each way.
func on_screen(p: Vector3) -> Vector2:
	if camera.is_position_behind(p):
		return Vector2(-1, -1)
	return camera.unproject_position(p) / Vector2(size)


func _process(delta: float) -> void:
	time += delta
	_refresh -= delta
	if _refresh <= 0.0:
		_refresh = 0.25
		screens.time = time
		screens.refresh()
	for p: Person in [player, dev]:
		if p.visible or p == player:
			p.update(delta)
	_move_handset()
	for i in 2:
		var leaf := _mesh("leaf_%d" % i)
		var hinge := Vector3(-10.03, 0, -1.27 if i == 0 else -3.03)
		var turn := Basis(Vector3.UP, doors * 1.45 * (1.0 if i == 0 else -1.0))
		leaf.transform = Transform3D(turn, hinge - turn * hinge)
	_move_camera(delta)
	_apply_light()


## The desk phone's handset: on its cradle, rattling while it rings, or at your ear.
func _move_handset() -> void:
	var h := _mesh("handset")
	if phone_held:
		h.transform = player.ear_grip() * Transform3D(Basis(Vector3.UP, deg_to_rad(76.0)), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -_handset_home)
	elif phone_ringing and fmod(time, 1.1) < 0.62:
		var r := Basis(Vector3.FORWARD, sin(time * 71.0) * 0.045) * Basis(Vector3.UP, sin(time * 53.0) * 0.03)
		h.transform = Transform3D(r, _handset_home - r * _handset_home + Vector3(0, absf(sin(time * 60.0)) * 0.006, 0))
	else:
		h.transform = Transform3D.IDENTITY


static func _v(c: Color, k := 1.0) -> Vector3:
	return Vector3(c.r, c.g, c.b) * k


## Works out how bright each light layer is and tells every material.
func _apply_light() -> void:
	var flash := alert
	var night := 1.0 - dawn
	var k := {
		"k_lamps": Vector3.ONE * lit * lerpf(1.0, 0.75, dawn),
		"k_laptop": _v(LAPTOP_TINT.lerp(alert_color, flash), 0.8 + 1.6 * flash),
		"k_board": _v(board_color.lerp(alert_color, flash), 0.55 + 1.2 * flash),
		"k_dev": _v(DEV_TINT, 0.9 * dev_screen),
		"k_night": _v(NIGHT_TINT, 1.1 * night),
		"k_dawn": _v(DAWN_TINT, dawn),
		"k_servers": _v(SERVER_TINT, 1.5),
		"k_ambient": Vector3(0.008, 0.011, 0.02).lerp(Vector3(0.05, 0.045, 0.05), dawn),
	}
	var pos: Array[Vector4] = []
	var col: Array[Vector4] = []
	for l: Array in LAMPS:
		pos.append(Vector4(l[0].x, l[0].y, l[0].z, l[1]))
		col.append(Vector4(l[2].r, l[2].g, l[2].b, 1.0))
	var people: Array[Vector4] = []
	for p: Person in [player, dev]:
		var tall := p.height if not p.seated else 1.28
		people.append(Vector4(p.position.x, p.position.y, p.position.z, tall if p.visible else 0.0))
	var spos: Array[Vector4] = [Vector4(0.7, 0.93, -4.52, 0.10), Vector4(2.72, 2.2, -6.3, 0.55), Vector4(-2.85, 1.05, -4.42, 0.13), Vector4(-3.65, 1.85, -6.3, 1.0)]
	var sdir: Array[Vector4] = [Vector4(0, 0.3, 0.95, 0), Vector4(0, -0.15, 0.99, 0), Vector4(-0.927, 0.1, -0.375, 0), Vector4(0, 0, 1, 0)]
	var mirrors: Array[Vector4] = [Vector4(2.72, 2.2, 1.25, 0.66), Vector4(-3.65, 1.85, 1.95, 0.93), Vector4(-8.65, 1.25, 1.25, 0.34), Vector4(6.3, 1.2, 0.95, 1.1)]
	var mirror_col: Array[Vector4] = [
		_v4(_v(board_color.lerp(alert_color, flash), 0.12 + 0.5 * flash)),
		_v4(_v(NIGHT_TINT, 0.05 * night) + _v(DAWN_TINT, 0.7 * dawn)),
		_v4(_v(Color(0.72, 0.88, 1.0), 0.45 * lit)), _v4(_v(SERVER_TINT, 0.16))]
	for m in _lit_materials:
		for id: String in k:
			m.set_shader_parameter(id, k[id])
		m.set_shader_parameter("lamp_pos", pos)
		m.set_shader_parameter("lamp_col", col)
		m.set_shader_parameter("people", people)
		m.set_shader_parameter("screen_pos", spos)
		m.set_shader_parameter("screen_dir", sdir)
		m.set_shader_parameter("mirrors", mirrors)
		m.set_shader_parameter("mirror_col", mirror_col)
	_sky.set_shader_parameter("dawn", dawn)
	_lamp_glow.set_shader_parameter("power", Vector3.ONE * (0.02 + 3.4 * lit))
	for m in _beams:
		m.set_shader_parameter("power", _v(m.get_meta("col"), lit))
	_screen_mats.wallboard.set_shader_parameter("power", 1.25)
	_screen_mats.wallboard.set_shader_parameter("wash", _v(alert_color, 0.5 * flash))
	_screen_mats.laptop.set_shader_parameter("power", lerpf(1.6, 1.0, _dive))
	_screen_mats.laptop.set_shader_parameter("edge", lerpf(0.14, 0.0, _dive))
	_screen_mats.laptop.set_shader_parameter("wash", _v(alert_color, 1.1 * flash))
	_screen_mats.clock.set_shader_parameter("power", 1.8)
	_screen_mats.dev.set_shader_parameter("power", 1.5 * dev_screen)


static func _v4(v: Vector3) -> Vector4:
	return Vector4(v.x, v.y, v.z, 1.0)
