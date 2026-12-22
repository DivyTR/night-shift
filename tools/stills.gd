extends SceneTree
## Renders the pictures taken from the 3D models: the desktop's wallpaper and Morgan's photo.
##   godot --rendering-driver opengl3 --path . -s tools/stills.gd   (needs a display)

const Street := preload("res://scripts/room3d/street_stage.gd")
const Person := preload("res://scripts/room3d/person.gd")
const OUT := "res://assets/3d/"


func _initialize() -> void:
	var street := Street.new()
	street.size = Vector2i(1600, 900)
	root.add_child(street)
	await process_frame
	street.time = 11.0
	await _save(street, "wallpaper.png")
	street.queue_free()

	var photo := SubViewport.new()
	photo.own_world_3d = true
	photo.msaa_3d = Viewport.MSAA_4X
	photo.size = Vector2i(240, 472)
	photo.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("93a1b4")
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	photo.add_child(we)
	root.add_child(photo)
	var morgan := Person.new("morgan")
	photo.add_child(morgan)
	var m := morgan.material
	m.set_shader_parameter("lamp_pos", [Vector4(1.2, 2.5, 1.9, 1.2), Vector4(-1.6, 1.9, 1.6, 1.2), Vector4.ZERO, Vector4.ZERO, Vector4.ZERO] as Array[Vector4])
	m.set_shader_parameter("lamp_col", [Vector4(1.0, 0.93, 0.84, 1), Vector4(0.5, 0.58, 0.75, 1), Vector4.ZERO, Vector4.ZERO, Vector4.ZERO] as Array[Vector4])
	m.set_shader_parameter("k_lamps", Vector3.ONE * 1.2)
	m.set_shader_parameter("k_ambient", Vector3(0.2, 0.21, 0.25))
	var cam := Camera3D.new()
	cam.fov = 24.0
	photo.add_child(cam)
	var face := morgan.head_position()
	morgan.look = Vector3(0.0, face.y, 3.0)
	for i in 30:
		morgan.update(0.05)
	cam.look_at_from_position(Vector3(0.12, face.y - 0.1, 3.0), Vector3(0.0, face.y - 0.3, 0.0))
	await _save(photo, "morgan.png")
	quit()


func _save(view: SubViewport, file: String) -> void:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	view.get_texture().get_image().save_png(OUT + file)
	print("saved ", file)
