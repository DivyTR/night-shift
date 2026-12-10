extends Control
## The SOC office at night, side view. The player walks to their desk and opens the
## laptop, which reveals the analyst desktop. Everything is drawn in code (original art).

const Style := preload("res://scripts/ui/style.gd")

signal laptop_opened

const BASE := Vector2(1280, 720)
const FLOOR_Y := 560.0
const DESK_X := 905.0  ## Centre of the player's desk.
const INTERACT_RANGE := 140.0  ## Covers the whole desk (±110) plus a margin.
const SPEED := 260.0
const MIN_X := 70.0
const MAX_X := 1210.0

var player_x := 190.0
var facing := 1.0
var shift_clock := "02:31"
var open_incidents := 1
var worst_severity := "Medium"
var _walk := 0.0
var _moving := false
var _time := 0.0
var _opening := false
var _windows: Array = []  # skyline window lights: [Rect2, lit: bool, flicker phase]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var x := 92.0
	while x < 505.0:
		var w := rng.randf_range(34, 62)
		var h := rng.randf_range(90, 230)
		for wy in range(int(360 - h + 10), 352, 14):
			for wx in range(int(x + 6), int(x + w - 8), 11):
				_windows.append([Rect2(wx, wy, 5, 7), rng.randf() < 0.28, rng.randf() * TAU])
		x += w + rng.randf_range(4, 12)


func near_desk() -> bool:
	return absf(player_x - DESK_X) <= INTERACT_RANGE


## Opens the laptop if the player is at the desk. Returns true if it opened.
func interact() -> bool:
	if not near_desk() or _opening:
		return false
	_opening = true
	laptop_opened.emit()
	return true


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	var dir := 0.0
	if not _opening:
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			dir -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			dir += 1.0
	_moving = dir != 0.0
	if _moving:
		facing = dir
		player_x = clampf(player_x + dir * SPEED * delta, MIN_X, MAX_X)
		_walk += delta * 9.0
	else:
		_walk = 0.0
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and event.keycode in [KEY_E, KEY_ENTER, KEY_SPACE]:
		interact()
		accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		grab_focus()
		# Clicking the desk walks you there; clicking it again when close opens the laptop.
		var p := _to_base(event.position)
		if absf(p.x - DESK_X) < 120.0 and p.y > 400.0 and p.y < FLOOR_Y + 20.0:
			if near_desk():
				interact()
			else:
				player_x = DESK_X - 60.0
				facing = 1.0


func _to_base(p: Vector2) -> Vector2:
	return p / (size / BASE)


# --- Drawing -----------------------------------------------------------------------

func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, size / BASE)
	_draw_room()
	_draw_window()
	_draw_lights()
	_draw_wall_items()
	_draw_furniture()
	_draw_player()
	_draw_vignette()
	_draw_hud()


func _draw_room() -> void:
	draw_rect(Rect2(0, 0, 1280, FLOOR_Y), Color("161d29"))
	for i in 12:  # subtle wall panels
		draw_line(Vector2(i * 110 + 40, 30), Vector2(i * 110 + 40, FLOOR_Y - 18), Color(1, 1, 1, 0.025), 2)
	draw_rect(Rect2(0, 0, 1280, 28), Color("10151d"))
	draw_rect(Rect2(0, FLOOR_Y - 14, 1280, 14), Color("232c3a"))
	draw_rect(Rect2(0, FLOOR_Y, 1280, 160), Color("0e1218"))
	for i in 22:  # floor tiles in perspective
		var x0 := i * 64.0 - 40.0
		draw_line(Vector2(x0, FLOOR_Y), Vector2(x0 - 60, 720), Color(1, 1, 1, 0.03), 1)
	draw_line(Vector2(0, FLOOR_Y + 60), Vector2(1280, FLOOR_Y + 60), Color(1, 1, 1, 0.025), 1)


func _draw_window() -> void:
	var r := Rect2(80, 80, 440, 290)
	draw_rect(r, Color("070b14"))
	draw_rect(Rect2(r.position, Vector2(r.size.x, 120)), Color("0b1426"))
	draw_circle(Vector2(450, 135), 22, Color("e8e3c8"))
	draw_circle(Vector2(442, 129), 21, Color("0b1426"))  # crescent
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var x := 92.0
	while x < 505.0:
		var w := rng.randf_range(34, 62)
		var h := rng.randf_range(90, 230)
		draw_rect(Rect2(x, 360 - h, w, h), Color("111a2a"))
		x += w + rng.randf_range(4, 12)
	for win: Array in _windows:
		if win[1]:
			var flicker := 0.75 + 0.25 * sin(_time * 0.7 + win[2])
			draw_rect(win[0], Color(1.0, 0.82, 0.45, 0.55 * flicker))
	draw_rect(r, Color("2b3442"), false, 8)
	draw_line(Vector2(300, 80), Vector2(300, 370), Color("2b3442"), 6)
	draw_rect(Rect2(70, 368, 460, 12), Color("232c3a"))


func _draw_lights() -> void:
	for lx: float in [330.0, 905.0]:
		draw_rect(Rect2(lx - 60, 26, 120, 8), Color("2a3240"))
		var lit := lx == 905.0
		var cone := PackedVector2Array([Vector2(lx - 55, 34), Vector2(lx + 55, 34), Vector2(lx + 230, FLOOR_Y + 60), Vector2(lx - 230, FLOOR_Y + 60)])
		draw_colored_polygon(cone, Color(1.0, 0.93, 0.75, 0.07 if lit else 0.025))
		draw_rect(Rect2(lx - 55, 33, 110, 3), Color(1.0, 0.95, 0.8, 0.9 if lit else 0.25))


func _draw_wall_items() -> void:
	# Wall clock showing the shift time.
	var c := Vector2(680, 140)
	draw_circle(c, 38, Color("232c3a"))
	draw_circle(c, 33, Color("d9dde3"))
	var parts := shift_clock.split(":")
	var hh := float(parts[0].to_int() % 12) + parts[1].to_int() / 60.0
	var mm := float(parts[1].to_int())
	draw_line(c, c + Vector2.from_angle(hh / 12.0 * TAU - PI / 2) * 17, Color("161d29"), 4)
	draw_line(c, c + Vector2.from_angle(mm / 60.0 * TAU - PI / 2) * 26, Color("161d29"), 3)
	draw_circle(c, 3, Color("e5534b"))
	# Poster.
	draw_rect(Rect2(1010, 110, 170, 220), Color("1d2635"))
	draw_rect(Rect2(1010, 110, 170, 220), Color("2f3a4c"), false, 3)
	var f := Style.font("ui_bold")
	draw_string(f, Vector2(1028, 160), "SEE SOMETHING", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("3fb68b"))
	draw_string(f, Vector2(1028, 182), "ODD?", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("3fb68b"))
	draw_string(Style.font("ui"), Vector2(1028, 214), "Report it to", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("8b949e"))
	draw_string(Style.font("ui"), Vector2(1028, 232), "the SOC.", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("8b949e"))
	draw_circle(Vector2(1095, 285), 22, Color("3fb68b", 0.25))
	draw_circle(Vector2(1095, 285), 8, Color("3fb68b"))
	# Status screen on the wall (dark, the SOC wallboard).
	draw_rect(Rect2(570, 230, 230, 130), Color("0a0e13"))
	draw_rect(Rect2(570, 230, 230, 130), Color("2b3442"), false, 4)
	draw_string(f, Vector2(584, 256), "OPEN INCIDENTS", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("8b949e"))
	var sev_color: Color = Style.SEVERITY_COLORS.get(worst_severity, Style.ACCENT) if open_incidents > 0 else Style.ACCENT
	draw_string(f, Vector2(584, 300), str(open_incidents), HORIZONTAL_ALIGNMENT_LEFT, -1, 38, sev_color)
	draw_string(Style.font("ui"), Vector2(612, 300), worst_severity if open_incidents > 0 else "All clear",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, sev_color)
	var blink := 0.5 + 0.5 * sin(_time * 3.0)
	draw_circle(Vector2(780, 250), 5, Color(0.9, 0.33, 0.3, 0.4 + 0.6 * blink))
	for i in 5:
		draw_rect(Rect2(584 + i * 40, 340 - (i * 7 % 23), 26, 8 + (i * 7 % 23)), Color("3fb68b", 0.5))


func _draw_furniture() -> void:
	# A colleague's empty desk on the left.
	_desk(330.0, false)
	# Plant.
	draw_rect(Rect2(520, FLOOR_Y - 46, 34, 46), Color("4a3a2c"))
	for i in 7:
		var a := -PI / 2 + (i - 3) * 0.32
		draw_line(Vector2(537, FLOOR_Y - 44), Vector2(537, FLOOR_Y - 44) + Vector2.from_angle(a) * (50 + (i % 3) * 12), Color("2f6b4f"), 7)
	# Water cooler.
	draw_rect(Rect2(1150, FLOOR_Y - 120, 50, 120), Color("c9d1d9", 0.85))
	draw_rect(Rect2(1155, FLOOR_Y - 175, 40, 55), Color("79c0ff", 0.35))
	draw_rect(Rect2(1163, FLOOR_Y - 85, 10, 8), Color("e5534b"))
	draw_rect(Rect2(1177, FLOOR_Y - 85, 10, 8), Color("79c0ff"))
	# The player's desk.
	_desk(DESK_X, true)


func _desk(cx: float, mine: bool) -> void:
	var top := FLOOR_Y - 92.0
	# Chair behind the desk.
	draw_rect(Rect2(cx - 22, top - 58, 44, 60), Color("222a35"))
	draw_rect(Rect2(cx - 4, top, 8, 60), Color("1a212b"))
	# Desk.
	draw_rect(Rect2(cx - 110, top, 220, 12), Color("3a4453"))
	draw_rect(Rect2(cx - 104, top + 12, 10, 80), Color("2a3240"))
	draw_rect(Rect2(cx + 94, top + 12, 10, 80), Color("2a3240"))
	draw_rect(Rect2(cx + 30, top + 12, 64, 46), Color("2f3846"))
	if mine:
		# Closed laptop with a breathing power LED, and a mug.
		var glow := 0.5 + 0.5 * sin(_time * 2.2)
		if near_desk() and not _opening:
			draw_rect(Rect2(cx - 52, top - 14, 104, 12), Color("3fb68b", 0.25 + 0.2 * glow))
		draw_rect(Rect2(cx - 48, top - 9, 96, 9), Color("525c6b"))
		draw_rect(Rect2(cx - 48, top - 11, 96, 3), Color("6b7685"))
		draw_circle(Vector2(cx + 40, top - 5), 2, Color(0.25, 0.71, 0.55, 0.4 + 0.6 * glow))
		draw_rect(Rect2(cx + 62, top - 22, 18, 22), Color("d9dde3"))
		draw_arc(Vector2(cx + 82, top - 12), 6, -PI / 2, PI / 2, 8, Color("d9dde3"), 3)
		# Steam.
		for i in 3:
			var sx := cx + 66 + i * 5 + sin(_time * 2 + i) * 3
			draw_line(Vector2(sx, top - 26 - i * 2), Vector2(sx + 2, top - 40 - i * 3), Color(1, 1, 1, 0.12), 2)
	else:
		draw_rect(Rect2(cx - 40, top - 62, 80, 54), Color("0a0e13"))
		draw_rect(Rect2(cx - 40, top - 62, 80, 54), Color("2b3442"), false, 3)
		draw_rect(Rect2(cx - 6, top - 8, 12, 8), Color("2b3442"))


func _draw_player() -> void:
	var x := player_x
	var feet := FLOOR_Y + 2.0
	var swing := sin(_walk) * 10.0 if _moving else 0.0
	var bob := absf(sin(_walk)) * 3.0 if _moving else 0.0
	var f := facing
	# Shadow.
	draw_colored_polygon(_ellipse(Vector2(x, feet + 4), Vector2(30, 6)), Color(0, 0, 0, 0.35))
	# Legs (dark trousers) and shoes.
	for side in [-1.0, 1.0]:
		var off: float = side * swing
		var hip := Vector2(x + side * 7, feet - 52 - bob)
		var foot := Vector2(x + side * 7 + off, feet - 4)
		draw_line(hip, foot, Color("1f2633"), 11)
		draw_rect(Rect2(foot.x - 7 + f * 3, foot.y - 2, 16, 6), Color("0b0e12"))
	# Torso: teal hoodie.
	var body := Rect2(x - 19, feet - 108 - bob, 38, 60)
	draw_rect(body, Color("2a6f64"))
	draw_rect(Rect2(x - 19, feet - 56 - bob, 38, 6), Color("225a52"))
	# Lanyard and badge.
	draw_line(Vector2(x - 8, feet - 106 - bob), Vector2(x, feet - 78 - bob), Color("e0a43a"), 2)
	draw_line(Vector2(x + 8, feet - 106 - bob), Vector2(x, feet - 78 - bob), Color("e0a43a"), 2)
	draw_rect(Rect2(x - 6, feet - 79 - bob, 12, 15), Color("d9dde3"))
	draw_rect(Rect2(x - 4, feet - 76 - bob, 8, 3), Color("3fb68b"))
	# Arm (the near one), swinging opposite the legs.
	var shoulder := Vector2(x + f * 4, feet - 100 - bob)
	draw_line(shoulder, shoulder + Vector2(-swing * 0.8 + f * 4, 40), Color("2a6f64"), 10)
	draw_circle(shoulder + Vector2(-swing * 0.8 + f * 4, 42), 5, Color("c68a62"))
	# Head, hair, eye.
	var head := Vector2(x + f * 2, feet - 124 - bob)
	draw_circle(head, 16, Color("c68a62"))
	draw_colored_polygon(PackedVector2Array([head + Vector2(-17, -2), head + Vector2(-14, -14), head + Vector2(0, -19),
		head + Vector2(14, -14), head + Vector2(17, -3), head + Vector2(-f * 4, -8)]), Color("2a1d17"))
	draw_circle(head + Vector2(f * 8, -1), 2.2, Color("161d29"))
	# Headphones around the neck.
	draw_arc(Vector2(x, feet - 108 - bob), 13, PI * 0.1, PI * 0.9, 10, Color("161d29"), 4)


func _draw_vignette() -> void:
	for i in 6:
		var a := 0.05 * (6 - i) / 6.0
		draw_rect(Rect2(i * 12, i * 12, 1280 - i * 24, 720 - i * 24), Color(0, 0, 0, a), false, 12)


func _draw_hud() -> void:
	var f := Style.font("ui")
	var fb := Style.font("ui_bold")
	draw_string(fb, Vector2(28, 662), "02:31  ·  Night shift", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("e0a43a"))
	draw_string(f, Vector2(28, 686), "A / D or ← / → to walk    ·    E to use", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("8b949e"))
	if near_desk() and not _opening:
		var label := "E  Open laptop"
		var w := fb.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 24
		var r := Rect2(DESK_X - w / 2, FLOOR_Y - 190, w, 32)
		draw_rect(r, Color("161b22", 0.95))
		draw_rect(r, Color("3fb68b"), false, 2)
		draw_string(fb, r.position + Vector2(12, 21), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("d1d7e0"))
	elif player_x < 500.0:
		draw_string(f, Vector2(DESK_X - 70, FLOOR_Y - 150), "your desk  →", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.55, 0.58, 0.62, 0.6 + 0.4 * sin(_time * 2.0)))


static func _ellipse(c: Vector2, r: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 16:
		var a := i / 16.0 * TAU
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	return pts
