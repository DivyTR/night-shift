extends "res://scripts/room/office_room.gd"
## The office in 3D. Everything that happens in it (what you can use, the dialogue, the
## alerts, Dev's night) is the base room's; this moves people around a real floor, in
## metres, and shows it through a stage (office_stage.gd) with a camera that follows you.
##
## In first person (Settings) the same room is seen through your own eyes: first_person.gd
## has the view, and you use what you're facing. Then the half of the room behind the other
## camera is there too, as far as the lift at z = 2.4.
##
## Places are Vector2(x, z): x along the room, z towards the camera, the back wall at -6.4.

const Stage := preload("res://scripts/room3d/office_stage.gd")
const StageView := preload("res://scripts/room3d/stage_view.gd")
const Eyes := preload("res://scripts/room3d/first_person.gd")
const Settings := preload("res://scripts/case/settings.gd")

const WALK := 2.45  ## Metres a second.
const BODY := 0.24  ## Your radius.
const START := Vector2(-1.15, -2.0)
const SEAT := Vector2(0.7, -3.86)
const DEV_SEAT := Vector2(-3.565, -4.6)
const DEV_FACES := 1.186  ## His chair's turn: towards his desk, half to the camera.
const FLOOR := Rect2(-9.62, -6.05, 19.24, 6.9)
const WHOLE_FLOOR := Rect2(-9.62, -6.05, 19.24, 8.15)  ## In first person: up to the front wall.
const LIFT := Vector2(-0.6, 1.35)  ## In first person you start here, just out of the lift.
## Furniture you walk around: middle, half size, turn in degrees (or a radius).
const BLOCKS := [
	[Vector2(0.7, -4.5), Vector2(0.9, 0.41), 0.0], [Vector2(0.7, -3.86), 0.27],
	[Vector2(-3.0, -4.35), Vector2(0.75, 0.38), -112.0], [Vector2(-3.59, -4.59), 0.27],
	[Vector2(5.15, -2.55), Vector2(0.8, 0.39), 168.0], [Vector2(5.21, -3.33), 0.27],
	[Vector2(2.85, -6.15), Vector2(1.08, 0.25), 0.0], [Vector2(5.0, -6.2), Vector2(0.2, 0.2), 0.0],
	[Vector2(-8.65, -6.08), Vector2(1.32, 0.33), 0.0], [Vector2(-6.95, -6.04), Vector2(0.38, 0.37), 0.0],
	[Vector2(-9.62, -4.05), 0.2], [Vector2(9.66, -4.46), Vector2(0.32, 0.76), 0.0], [Vector2(9.6, -5.85), 0.22],
	[Vector2(9.42, -2.95), 0.24], [Vector2(-1.65, -5.5), Vector2(0.27, 0.22), 8.0], [Vector2(-1.18, -5.65), Vector2(0.18, 0.18), 0.0],
	[Vector2(-4.6, -0.42), Vector2(1.0, 0.44), 0.0], [Vector2(-4.45, -1.58), 0.42], [Vector2(7.5, -0.6), Vector2(0.66, 0.55), -7.0],
	[Vector2(1.88, -4.65), 0.13], [Vector2(6.4, -2.45), 0.13], [Vector2(-3.65, -6.3), Vector2(1.9, 0.16), 0.0],
	# By the front wall: the drinks machine, lockers, shelf, plant, bin and boxes.
	[Vector2(3.1, 1.97), Vector2(0.49, 0.41), 0.0], [Vector2(6.33, 2.15), Vector2(1.45, 0.27), 0.0],
	[Vector2(-8.0, 2.22), Vector2(0.87, 0.19), 0.0], [Vector2(4.22, 2.04), 0.2], [Vector2(1.95, 2.2), 0.17],
	[Vector2(9.35, 1.85), Vector2(0.27, 0.25), -8.0],
]
## In first person your chair is square, so walking up to it stops you there, facing the laptop,
## instead of sending you round it.
const CHAIR := [Vector2(0.7, -3.75), Vector2(0.36, 0.4), 0.0]
## Where each prompt points, and where you look while using the thing.
const MARKS := {
	"coffee": Vector3(-9.6, 1.35, -6.1), "fridge": Vector3(-6.95, 1.35, -5.75), "window": Vector3(-4.9, 1.75, -6.4),
	"laptop": Vector3(0.7, 1.08, -4.5), "deskphone": Vector3(0.13, 0.86, -4.55), "wallboard": Vector3(2.72, 2.2, -6.3),
	"server": Vector3(6.75, 1.5, -6.4), "plant": Vector3(9.42, 1.15, -2.95), "board": Vector3(7.9, 1.62, -6.35),
	"lead": Vector3(8.96, 1.55, -6.4), "dev": Vector3(-3.5, 1.35, -4.6),
	"lift": Vector3(-0.6, 1.4, 2.4), "drinks": Vector3(3.1, 1.25, 1.6), "whiteboard": Vector3(-4.2, 1.6, 2.4),
}
## What's in the half of the room you only see in first person.
const FRONT_SPOTS := {
	"lift": {"pos": Vector2(-0.6, 1.6), "reach": Vector2(0.6, 0.6), "prompt": "Call the lift"},
	"drinks": {"pos": Vector2(3.1, 1.1), "reach": Vector2(0.6, 0.5), "prompt": "Buy a drink"},
	"whiteboard": {"pos": Vector2(-4.2, 1.3), "reach": Vector2(1.0, 0.8), "prompt": "Read the whiteboard"},
}
var behind := Callable()  ## Says whether something covers the whole room (then it isn't drawn).
var before_use := Callable()  ## Returns true if E or a click did something else first (put a tip away).
var eyes := Eyes.new()
var first_person := false
var stage: Stage
var _view: StageView
var _vel := Vector2.ZERO
var _seated := false
var _shown := START  # Where you're drawn: eases into and out of the chair.
var _heading := 0.0
var _dev_shown := DEV_SEAT
var _dev_heading := DEV_FACES
var _using := ""  # What you're looking at or talking to.
var _act_left := 0.0
var _mug_left := 0.0
var _voice := 0.0
var _speaker := ""
var _steps := 0
var _warm := 0


func _init() -> void:
	player = START
	_phone_spot = Vector2(0.0, -3.72)
	spots = {
		"coffee": {"pos": Vector2(-9.25, -5.4), "reach": Vector2(0.75, 0.6), "prompt": "Make a coffee"},
		"fridge": {"pos": Vector2(-6.95, -5.35), "reach": Vector2(0.6, 0.6), "prompt": "Open the fridge"},
		"dev": {"pos": DEV_SEAT, "reach": Vector2(1.15, 1.15), "prompt": "Talk to Dev"},
		"window": {"pos": Vector2(-5.0, -5.85), "reach": Vector2(0.75, 0.4), "prompt": "Look outside"},
		"laptop": {"pos": Vector2(0.7, -3.5), "reach": Vector2(1.3, 0.75), "prompt": "Use laptop"},
		"deskphone": {"pos": Vector2(-999, -999), "reach": Vector2(0.6, 0.8), "prompt": "Answer the phone"},
		"wallboard": {"pos": Vector2(2.72, -5.45), "reach": Vector2(1.2, 0.5), "prompt": "Read the wallboard"},
		"server": {"pos": Vector2(6.4, -5.75), "reach": Vector2(0.85, 0.55), "prompt": "Server room"},
		"plant": {"pos": Vector2(8.95, -2.85), "reach": Vector2(0.55, 0.6), "prompt": "Check the plant"},
		"board": {"pos": Vector2(7.85, -5.8), "reach": Vector2(0.5, 0.5), "prompt": "Look at the case board"},
		"lead": {"pos": Vector2(8.95, -5.7), "reach": Vector2(0.55, 0.6), "prompt": "Shift lead's office"},
	}
	dev.places = {"desk": DEV_SEAT, "coffee": Vector2(-8.9, -5.45), "window": Vector2(-5.0, -5.75), "exit": Vector2(-11.9, -2.15)}  # Out on the landing, behind the doors.
	dev.speed = 1.25
	dev.via = Vector2(-4.25, -3.7)
	dev.pos = DEV_SEAT
	laptop_opened.connect(_sit_down)


func _setup_look() -> void:
	stage = Stage.new()
	add_child(stage)
	_view = StageView.new(stage)  # The prompts and the clock are drawn by the room itself.
	add_child(_view)
	if Settings.first_person:
		player = LIFT
		_shown = LIFT
		_see_through_eyes(true)
		eyes.face(_eye(), Vector3(0.9, 1.15, -6.4))


## Changes between your own eyes and the camera that follows you, wherever you are.
func _see_through_eyes(on: bool) -> void:
	first_person = on
	stage.look_through_eyes(on)
	for id: String in FRONT_SPOTS:
		if on:
			spots[id] = (FRONT_SPOTS[id] as Dictionary).duplicate()
		else:
			spots.erase(id)
	if on:
		eyes.yaw = wrapf(_heading - PI, -PI, PI)
		eyes.pitch = -0.05
	else:
		player = _keep_clear(player)
		eyes.hold_pointer(false)


## Where your eyes are.
func _eye() -> Vector3:
	var ahead := eyes.way(Vector2.UP) * 0.07
	return Vector3(_shown.x + ahead.x, eyes.height, _shown.y + ahead.y)


## Puts you by a spot, looking at it (tests).
func stand_at(id: String) -> void:
	if not first_person:
		super(id)
		return
	_show_dev(0.0)  # In case nobody has drawn a frame yet.
	player = _keep_clear((spots[id].pos as Vector2) + (Vector2(-0.45, 0.75) if id == "dev" else Vector2.ZERO))
	_shown = player
	_seated = false
	eyes.height = Eyes.STANDING
	eyes.face(_eye(), _mark(id))
	eyes.face(_eye(), _mark(id))  # Again: turning moves your eyes a little.


func _mark(id: String) -> Vector3:
	if id == "dev":
		return stage.dev.head_position()
	return Vector3(-4.6, 1.45, -6.4) if id == "window" else MARKS[id] as Vector3


## In first person, what you're facing and can reach.
func current_spot() -> String:
	if not first_person:
		return super()
	var things := {}
	for id: String in spots:
		if (spots[id].pos as Vector2).x > -900.0:
			things[id] = _mark(id)
	return eyes.target(_eye(), things)


## Nothing to paint: the stage's picture is already behind the room.
func _draw_world() -> void:
	pass


## No prompts or clock while the camera is on its way in or out of the laptop.
func _draw_hud() -> void:
	if stage.diving() >= 0.05:
		return
	super()
	if not first_person or _talking or _opening:
		return
	var c := (size / 2.0).round()
	if current_spot() != "":
		draw_arc(c, 7.0, 0.0, TAU, 32, Color(Style.SODIUM, 0.95), 2.0, true)
	draw_circle(c, 2.4, Color(0, 0, 0, 0.45))
	draw_circle(c, 1.6, Color(1, 1, 1, 0.9))
	if _free() and not eyes.has_pointer() and DisplayServer.get_name() != "headless":
		var f := Style.font("ui_bold")
		var t := "Click to look around with the mouse"
		draw_string(f, Vector2(0, size.y - 128), t, HORIZONTAL_ALIGNMENT_CENTER, size.x, 15, Color(1, 1, 1, 0.85))


func _how_to_move() -> String:
	if not first_person:
		return super()
	return "WASD to walk, mouse or left and right arrows to look.   E or click to use what you're facing."


func open_time() -> float:
	return 1.15


func _sit_down() -> void:
	_seated = true
	_vel = Vector2.ZERO
	_using = "laptop"
	stage.dive(1.55)


func reset_after_laptop() -> void:
	super()
	_seated = true
	_using = ""
	player = spots.laptop.pos
	_shown = SEAT
	eyes.height = Eyes.SITTING
	eyes.face(Vector3(SEAT.x, Eyes.SITTING, SEAT.y), Vector3(0.7, 1.16, -4.9))
	stage.pull_back(1.25)


func show_on_laptop(desktop: Texture2D) -> void:
	stage.laptop_shows(desktop)


func interact() -> String:
	if first_person and not _opening and not _talking and before_use.is_valid() and before_use.call():
		return ""
	var id := super()
	match id:
		"lift":
			_say("", "It's on its way down with nobody in it. You're here until half past eight.")
		"drinks":
			_say("", "It takes exact change. You have a badge, a pen and a bus ticket.")
		"whiteboard":
			_say("", "The evening shift's handover. Someone has drawn the network from memory, and given up in the middle.")
	if id == "" or id == "laptop":
		return id
	_using = id
	_seated = false
	match id:
		"coffee":
			_act_left = 1.4
			if session == null or session.focus > 0.0:
				_mug_left = 75.0
		"fridge", "plant":
			_act_left = 1.1
	return id


func _show_dialogue(speaker: String, text: String, options: Array) -> void:
	super(speaker, text, options)
	_speaker = speaker
	_voice = clampf(text.length() * 0.045, 0.8, 7.0) if speaker != "" else 0.0


func close_dialogue() -> void:
	super()
	_using = ""
	_speaker = ""
	_voice = 0.0


# --- Moving ------------------------------------------------------------------------------

func _move(dir: Vector2, delta: float) -> void:
	if _moving:
		_seated = false
		_using = ""
	if first_person:
		dir = eyes.way(dir)
	_vel = _vel.lerp(dir * WALK, 1.0 - exp(-14.0 * delta))
	if _vel.length() < 0.05:
		_vel = Vector2.ZERO
		return
	# In small steps, or a slow computer walks you into things and out of their far side.
	var steps := ceili(_vel.length() * delta / 0.06)
	for i in steps:
		var to := _keep_clear(player + _vel * delta / steps)
		if first_person and _against_chair(to) and absf(_vel.x) < -0.5 * _vel.y:
			to.x = player.x  # Head-on into your own chair: stop, don't slide along it.
		player = to


func _against_chair(p: Vector2) -> bool:
	var q := p - (CHAIR[0] as Vector2)
	var h := (CHAIR[1] as Vector2) + Vector2(BODY, BODY)
	return absf(q.x) < h.x and absf(q.y - h.y) < 0.01


## In first person the left and right arrows turn you instead.
func _walk_keys(delta: float) -> Vector2:
	if not first_person:
		return super(delta)
	var held := func(k: Key) -> float: return 1.0 if Input.is_key_pressed(k) else 0.0
	eyes.turn_by_keys(held.call(KEY_RIGHT) - held.call(KEY_LEFT), delta)
	return Vector2(held.call(KEY_D) - held.call(KEY_A),
		maxf(held.call(KEY_S), held.call(KEY_DOWN)) - maxf(held.call(KEY_W), held.call(KEY_UP)))


func _input(event: InputEvent) -> void:
	if not first_person or not is_visible_in_tree() or not _free() or not eyes.has_pointer():
		return
	if event is InputEventMouseMotion:
		eyes.mouse_moved(event.screen_relative)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			interact()
		get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if first_person and _free() and event is InputEventMouseButton and event.pressed:
		eyes.grab()
	super(event)


## Pushes a place out of the furniture and back inside the walls, so you slide along things.
func _keep_clear(p: Vector2) -> Vector2:
	for i in 2:
		for b: Array in (BLOCKS + [CHAIR] if first_person else BLOCKS):
			if b[1] is Vector2:
				var a := deg_to_rad(-b[2])  # The plan is mirrored: z runs the other way.
				var q := (p - (b[0] as Vector2)).rotated(-a)
				var h := (b[1] as Vector2) + Vector2(BODY, BODY)
				if absf(q.x) < h.x and absf(q.y) < h.y:
					if h.x - absf(q.x) < h.y - absf(q.y):
						q.x = h.x * signf(q.x)
					else:
						q.y = h.y * signf(q.y)
					p = (b[0] as Vector2) + q.rotated(a)
			else:
				p = _keep_off(p, b[0], float(b[1]) + BODY)
		if dev.present() and not dev.seated():
			p = _keep_off(p, dev.pos, 0.46)
		var room := WHOLE_FLOOR if first_person else FLOOR
		p = p.clamp(room.position, room.end)
	return p


static func _keep_off(p: Vector2, c: Vector2, r: float) -> Vector2:
	var d := p - c
	return c + (d.normalized() if d.length() > 0.001 else Vector2.DOWN) * r if d.length() < r else p


func _process(delta: float) -> void:
	# Under a cover it still draws a few frames once, so its shaders are ready when you see it.
	_warm += 1
	var on: bool = is_visible_in_tree() and (_warm < 4 or not (behind.is_valid() and behind.call()))
	if stage:
		stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
		stage.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	if stage and Settings.first_person != first_person:
		_see_through_eyes(Settings.first_person)
	super(delta)
	if first_person and eyes.hold_pointer(is_visible_in_tree() and _free()):
		pause_wanted.emit()
	if not on or stage == null:
		return
	_view.fit(delta)
	_show_you(delta)
	_show_dev(delta)
	_show_room(delta)
	_aim_camera()
	if first_person:
		_look(delta)
	# The corners stay dark only while there's a room to look at, not over the desktop.
	_view.vignette(0.42 * (1.0 - stage.diving()))


# --- Showing it --------------------------------------------------------------------------

func _show_you(delta: float) -> void:
	var p := stage.player
	var goal := SEAT if _seated else player
	var before := _shown
	_shown = _shown.lerp(goal, 1.0 - exp(-(9.0 if _seated else 16.0) * delta)) if _shown.distance_to(goal) > 0.004 else goal
	var v := (_shown - before) / maxf(delta, 0.001)
	p.position = Vector3(_shown.x, 0.02 if _seated else 0.0, _shown.y)
	p.speed = v.length() if not _seated else 0.0
	p.seated = _seated
	p.seat_y = 0.505
	p.look = null
	p.action = ""
	_act_left = maxf(_act_left - delta, 0.0)
	if not paused:
		_mug_left = maxf(_mug_left - delta, 0.0)
	var turn := _heading
	if _seated:
		turn = PI
		p.look = Vector3(0.7, 0.92, -4.55)
		p.action = "type"
		p.keys = [Vector3(0.61, 0.825, -4.2), Vector3(0.79, 0.825, -4.2)]
	elif _vel.length() > 0.35:
		turn = atan2(_vel.x, _vel.y)
	elif _using == "dev":
		turn = _towards(stage.dev.position)
		p.look = stage.dev.head_position()
		p.action = "listen"
	elif _using == "deskphone":
		turn = -0.75  # Half to the camera, phone at the ear.
		p.action = "phone"
	elif _using != "":
		var at: Vector3 = MARKS[_using]
		turn = _towards(at)
		p.look = at
	if _act_left > 0.0 and _using in ["coffee", "fridge", "plant"]:
		p.action = "reach"
		p.reach_to = MARKS[_using] + Vector3(0.05, -0.2, 0.2)
	elif _mug_left > 0.0 and p.action == "" and not _seated:
		p.action = "mug"
	stage.show_mug("player", _mug_left > 0.0 and _act_left <= 0.0 and not _seated and _using != "deskphone")
	stage.phone_held = _using == "deskphone" and _talking
	p.talking = false
	if first_person and not _seated:
		turn = eyes.yaw + PI
		_heading = turn
		p.look = null
	_heading = lerp_angle(_heading, turn, 1.0 - exp(-11.0 * delta))
	p.rotation.y = _heading
	if p.steps != _steps:
		_steps = p.steps
		Audio.play("step", 1.0 if _steps % 2 == 0 else 0.9)


func _towards(at: Vector3) -> float:
	return atan2(at.x - _shown.x, at.z - _shown.y)


func _show_dev(delta: float) -> void:
	var p := stage.dev
	p.visible = dev.present()
	_voice = maxf(_voice - delta, 0.0)
	stage.show_mug("dev", dev.carrying_mug and dev.present())
	stage.show_mug("dev_desk", dev.mug_on_desk)
	# The warehouse doors open for him and are shut again before he's gone from the landing.
	var in_doorway := dev.present() and dev.pos.x < -8.6 and dev.pos.x > -10.9 and absf(dev.pos.y + 2.15) < 0.6
	stage.doors = lerpf(stage.doors, 1.0 if in_doorway else 0.0, 1.0 - exp(-5.0 * delta))
	if not dev.present():
		_dev_shown = dev.pos
		return
	var before := _dev_shown
	# He steps round you rather than through you.
	var goal := dev.pos
	if dev.walking() and goal.distance_to(_shown) < 0.62:
		goal = _keep_off(goal, _shown, 0.62)
	_dev_shown = _dev_shown.lerp(goal, 1.0 - exp(-9.0 * delta))
	var speed := (_dev_shown - before).length() / maxf(delta, 0.001)
	p.position = Vector3(_dev_shown.x, 0.0, _dev_shown.y)
	p.seated = dev.seated()
	p.seat_y = 0.505
	p.speed = 0.0 if p.seated else speed
	p.look = null
	var talking := _talking and _using == "dev"
	var turn := DEV_FACES
	if dev.seated():
		p.action = "type"
		p.keys = [_dev_desk(Vector3(0.1, -0.3, 0.825)), _dev_desk(Vector3(-0.1, -0.3, 0.825))]
		p.look = _dev_desk(Vector3(0.0, 0.15, 1.05))
	elif dev.walking() and not talking:
		turn = atan2(dev.heading.x, dev.heading.y)
		p.action = "mug" if dev.carrying_mug else ""
	elif talking:
		turn = atan2(_shown.x - _dev_shown.x, _shown.y - _dev_shown.y)
		p.action = "mug" if dev.carrying_mug else ""
	elif dev.state == "coffee":
		turn = atan2(-9.6 - _dev_shown.x, -6.1 - _dev_shown.y)
		p.action = "reach"
		p.reach_to = Vector3(-9.45, 1.1, -5.85)
	else:
		turn = PI  # At the window.
		p.look = Vector3(_dev_shown.x + 0.6, 1.5, -12.0)
	p.talking = talking and _speaker != "" and _voice > 0.0
	if talking:
		p.look = stage.player.head_position()
		if p.action in ["type", ""]:
			p.action = "talk" if p.talking else "listen"
	_dev_heading = lerp_angle(_dev_heading, turn, 1.0 - exp(-8.0 * delta))
	p.rotation.y = _dev_heading


## A point on Dev's desk, given as in tools/blender/office.py.
static func _dev_desk(p: Vector3) -> Vector3:
	var q := Vector2(p.x, p.y).rotated(deg_to_rad(-112.0))
	return Vector3(-3.0 + q.x, p.z, -(4.35 + q.y))


func _show_room(delta: float) -> void:
	var dark := session != null and not session.lights_on()
	var flicker := _lights_back < 0.5 and fmod(_lights_back, 0.2) < 0.1
	stage.lit = lerpf(stage.lit, 0.0 if dark or flicker else 1.0, 1.0 - exp(-(9.0 if dark else 45.0) * delta))
	stage.dawn = dawn_amount()
	var flash := _alert_time >= 0.0 and fmod(_alert_time, 1.0) < 0.55
	stage.alert = lerpf(stage.alert, 1.0 if flash else 0.0, 1.0 - exp(-16.0 * delta))
	stage.alert_color = _alert_color
	stage.phone_ringing = session != null and not session.ringing_call().is_empty()
	stage.set_cards(board_cards)
	stage.dev_screen = lerpf(stage.dev_screen, 1.0 if dev.seated() else 0.25, 1.0 - exp(-2.0 * delta))
	var s := stage.screens
	s.clock = session.clock if session else 9060.0
	s.open_incidents = open_incidents
	s.worst = worst_severity
	s.night_label = night_label
	s.signed_in = shift_started


func _aim_camera() -> void:
	var y := _shown.y
	var x := clampf(_shown.x * 0.95, -6.2, 6.2)
	stage.aim_rate = 3.4
	stage.aim_from = Vector3(x, 3.55, 3.9 + (y + 2.0) * 0.22)
	stage.aim_at = Vector3(x, 1.02, -4.2 + (y + 3.0) * 0.12)
	if not _talking or _using == "":
		return
	stage.aim_rate = 2.8
	var you := Vector3(_shown.x, 1.25, _shown.y)
	if _using == "dev":
		# Both of you in the upper half of the picture, the words below.
		var him := Vector3(_dev_shown.x, 1.15 if dev.seated() else 1.4, _dev_shown.y)
		var mid := (you + him) / 2.0
		var across := maxf(absf(you.x - him.x), 0.6)
		stage.aim_at = mid + Vector3(0, -0.42, 0)
		stage.aim_from = mid + Vector3(0.55, 0.75, 2.7 + across * 0.7)
	elif _using == "deskphone":
		stage.aim_at = you + Vector3(0.1, -0.35, 0)
		stage.aim_from = you + Vector3(-0.7, 0.55, 3.1)
	else:
		var at: Vector3 = MARKS[_using]
		var mid := you.lerp(at, 0.55)
		stage.aim_at = mid + Vector3(0, -0.5, 0)
		stage.aim_from = Vector3(clampf(mid.x, -8.4, 8.4), 2.5, mid.z + 5.2)


## Your own view: it turns to whoever or whatever you're dealing with, and it's yours
## again as soon as that's over.
func _look(delta: float) -> void:
	if _talking and _using != "" and _using != "deskphone":
		eyes.ease_to(_eye(), _mark(_using), 0.16)
	elif not _talking:
		eyes.let_go()
	eyes.update(delta, _seated)
	stage.eye = Transform3D(eyes.basis(), _eye())
	stage.eye_fov = Settings.fov


func _prompt_anchor(id: String) -> Vector2:
	if first_person:
		return size / 2.0 + Vector2(0, 62)
	var at: Vector3 = MARKS[id] + Vector3(0, 0.12, 0)
	if id == "dev":
		at = stage.dev.head_position() + Vector3(0, 0.3, 0)
	elif id == "laptop":
		at.y = 1.2
	return stage.on_screen(at) * size


