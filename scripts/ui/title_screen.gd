extends Control
## The title screen: the Halden & Rowe building at night, in low-resolution pixel art
## (original, drawn in code). Your window is the only warm one on your floor. The play
## button is a time card: clocking in stamps the time on it and the week begins.

const Style := preload("res://scripts/ui/style.gd")
const Sprites := preload("res://scripts/room/pixel_sprites.gd")
const Audio := preload("res://scripts/audio/audio.gd")

signal clocked_in

const VIEW := Vector2i(320, 180)
const CARD := Rect2i(90, 124, 140, 42)
const GROUND := 150
const BAYER := [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
const MOON := Vector2i(262, 30)
const MY_WINDOW := Rect2i(67, 109, 6, 7)

var status_line := ""  ## Shown above the time card, e.g. "TONIGHT: NIGHT 2 OF 5".
var stamp_time := "02:31"
var _bg: ImageTexture
var _time := 0.0
var _hover := false
var _stamped_at := -1.0
var _done := false
var _stars: Array = []  # [Vector2i, phase, speed]
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	_setup_look()
	grab_focus.call_deferred()


func _setup_look() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_bg = ImageTexture.create_from_image(paint_scene(true))


## Seconds from the stamp to being gone.
func leave_time() -> float:
	return 1.5


## Clocks in: stamps the card, then fades out and emits clocked_in.
func clock_in() -> void:
	if _stamped_at < 0.0:
		_stamped_at = _time
		Audio.play("stamp", 1.25)


func is_clocking_in() -> bool:
	return _stamped_at >= 0.0


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	if _stamped_at >= 0.0 and not _done and _time - _stamped_at > leave_time():
		_done = true
		clocked_in.emit()
	queue_redraw()


func _scale() -> float:
	return maxf(size.x / VIEW.x, size.y / VIEW.y)


func _offset() -> Vector2:
	return (size - Vector2(VIEW) * _scale()) / 2.0


func _to_canvas(p: Vector2) -> Vector2:
	return (p - _offset()) / _scale()


func _over_card(p: Vector2) -> bool:
	return Rect2(CARD).has_point(_to_canvas(p))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover = _over_card(event.position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _over_card(event.position):
			clock_in()
			accept_event()
	elif event is InputEventKey and event.pressed and not event.echo \
			and event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_E]:
		clock_in()
		accept_event()


# --- Drawing every frame ---------------------------------------------------------------

func _draw() -> void:
	var k := _scale()
	draw_set_transform(_offset(), 0.0, Vector2(k, k))
	draw_texture(_bg, Vector2.ZERO)
	_draw_life()
	_draw_card()
	# The build, small in the corner, so playtesters can say which one they played.
	var version := "V" + str(ProjectSettings.get_setting("application/config/version", ""))
	Sprites.text(self, version, Vector2(VIEW.x - 4 - Sprites.text_width(version), VIEW.y - 8), Style.FAINT)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Fade in from black at the start, out to black once clocked in.
	var a := clampf(1.0 - _time / 0.8, 0.0, 1.0)
	if _stamped_at >= 0.0:
		a = maxf(a, clampf((_time - _stamped_at - 0.9) / 0.5, 0.0, 1.0))
	if a > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, a))


func _draw_life() -> void:
	# Stars twinkle.
	for s: Array in _stars:
		var v := sin(_time * float(s[2]) + float(s[1]))
		if v > 0.2:
			draw_rect(Rect2(s[0], Vector2.ONE), Color(0.85, 0.87, 0.95, 0.35 + 0.65 * v))
	# Aircraft warning light on the tower.
	if fmod(_time, 1.6) < 0.25:
		draw_rect(Rect2(163, 31, 2, 2), Color("e5534b"))
	# Two offices where someone else is working late, on and off.
	if fmod(_time, 13.0) < 8.0:
		draw_rect(Rect2(97, 87, 6, 7), Color("2b3757"))
	if fmod(_time + 5.0, 17.0) < 6.0:
		draw_rect(Rect2(150, 74, 4, 5), Color("324066"))
	# Your window: the desk lamp, and a monitor's glow that shifts a little.
	var glow := 0.5 + 0.5 * sin(_time * 1.3)
	draw_rect(Rect2(MY_WINDOW.position + Vector2i(1, 4), Vector2(2, 2)), Color("9ec3e0").lerp(Color("cfe3f2"), glow))
	# Traffic: a car on the near lane, the 4 am truck on the far lane.
	var car_t := fmod(_time + 3.0, 11.0)
	if car_t < 6.0:
		_draw_car(int(-24 + car_t * 62.0), 170)
	var truck_t := fmod(_time + 1.0, 19.0)
	if truck_t < 8.0:
		_draw_truck(int(340 - truck_t * 50.0), 161)
	# A nightjar crosses the moon now and then.
	var bird_t := fmod(_time + 9.0, 15.0)
	if bird_t < 5.0:
		var bx := -12.0 + bird_t * 72.0
		var by := 29.0 + 3.0 * sin(bx * 0.06)
		_draw_bird(Vector2(bx, by), int(_time * 6.0) % 2 == 0)


func _draw_car(x: int, y: int) -> void:
	# Headlight beam ahead (dithered), body, windows, lights.
	for i in 18:
		for j in range(-1 - i / 6, 2 + i / 6):
			if (i + j) % 2 == 0:
				draw_rect(Rect2(x + 15 + i, y + 1 + j, 1, 1), Color(1.0, 0.92, 0.65, 0.18 - i * 0.008))
	draw_rect(Rect2(x, y, 15, 4), Color("1f2638"))
	draw_rect(Rect2(x + 3, y - 3, 8, 3), Color("252d42"))
	draw_rect(Rect2(x + 4, y - 2, 3, 2), Color("3a4a6b"))
	draw_rect(Rect2(x + 8, y - 2, 2, 2), Color("3a4a6b"))
	draw_rect(Rect2(x + 14, y + 1, 1, 1), Color("ffe9b0"))
	draw_rect(Rect2(x, y + 1, 1, 1), Color("c0392b"))
	draw_rect(Rect2(x + 2, y + 4, 3, 1), Color("07080c"))
	draw_rect(Rect2(x + 10, y + 4, 3, 1), Color("07080c"))


func _draw_truck(x: int, y: int) -> void:
	for i in 16:
		for j in range(-1 - i / 6, 2 + i / 6):
			if (i + j) % 2 == 0:
				draw_rect(Rect2(x - 2 - i, y + 4 + j, 1, 1), Color(1.0, 0.92, 0.65, 0.16 - i * 0.008))
	draw_rect(Rect2(x, y - 5, 8, 10), Color("1f2638"))  # cab, facing left
	draw_rect(Rect2(x + 1, y - 4, 4, 3), Color("3a4a6b"))
	draw_rect(Rect2(x + 9, y - 9, 30, 14), Color("2b3040"))  # box
	draw_rect(Rect2(x + 9, y - 1, 30, 1), Style.SODIUM)
	Sprites.text(self, "H&R", Vector2(x + 18, y - 7), Color("8a90a3"))
	draw_rect(Rect2(x, y + 1, 1, 1), Color("ffe9b0"))
	draw_rect(Rect2(x + 38, y + 3, 1, 1), Color("c0392b"))
	for wx in [3, 14, 33]:
		draw_rect(Rect2(x + wx, y + 5, 4, 1), Color("07080c"))


func _draw_bird(p: Vector2, up: bool) -> void:
	var rows: Array = ["#.......#", ".#.....#.", "..##.##..", "....#....", "....#...."] if up \
		else [".........", ".........", "####.####", "...###...", "....#...."]
	for y in rows.size():
		for x in 9:
			if (rows[y] as String)[x] == "#":
				draw_rect(Rect2(int(p.x) + x, int(p.y) + y, 1, 1), Color("05070e"))


func _draw_card() -> void:
	var lift := -1 if _hover and _stamped_at < 0.0 else 0
	if _stamped_at >= 0.0 and _time - _stamped_at < 0.12:
		lift = 2  # ka-chunk
	var r := Rect2(CARD.position + Vector2i(0, lift), CARD.size)
	if status_line != "":
		var w := Sprites.text_width(status_line)
		Sprites.text(self, status_line, Vector2(160 - w / 2, CARD.position.y - 9), Style.SODIUM)
	draw_rect(Rect2(r.position + Vector2(2, 2), r.size), Color(0, 0, 0, 0.45))  # shadow
	draw_rect(r, Style.PAPER)
	draw_rect(r, Style.SODIUM if _hover else Style.PAPER_LINE, false, 1.0)
	var o := r.position
	Sprites.text(self, "HALDEN & ROWE", o + Vector2(5, 4), Style.INK)
	Sprites.text(self, "TIME CARD", o + Vector2(r.size.x - 5 - Sprites.text_width("TIME CARD"), 4), Style.INK_SOFT)
	draw_rect(Rect2(o + Vector2(4, 11), Vector2(r.size.x - 8, 1)), Style.PAPER_LINE)
	Sprites.big(self, "CLOCK IN", o + Vector2(7, 15), Style.INK, 2)
	# The column the clock stamps the time into.
	var slot := Rect2(o + Vector2(108, 14), Vector2(27, 16))
	for i in range(0, int(slot.size.x), 2):
		draw_rect(Rect2(slot.position + Vector2(i, 0), Vector2.ONE), Style.PENCIL)
		draw_rect(Rect2(slot.position + Vector2(i, slot.size.y - 1), Vector2.ONE), Style.PENCIL)
	for i in range(0, int(slot.size.y), 2):
		draw_rect(Rect2(slot.position + Vector2(0, i), Vector2.ONE), Style.PENCIL)
		draw_rect(Rect2(slot.position + Vector2(slot.size.x - 1, i), Vector2.ONE), Style.PENCIL)
	draw_rect(Rect2(o + Vector2(4, 32), Vector2(r.size.x - 8, 1)), Style.PAPER_LINE)
	Sprites.text(self, "PRESS ENTER", o + Vector2(5, 35), Style.PENCIL)
	Sprites.text(self, "NO.0412", o + Vector2(r.size.x - 5 - Sprites.text_width("NO.0412"), 35), Style.PENCIL)
	if _stamped_at >= 0.0:
		_draw_stamp(slot.position)


## The time clock's print, slightly uneven, as if the ribbon is running dry.
func _draw_stamp(o: Vector2) -> void:
	var red := Style.STAMP_RED
	Sprites.text(self, "IN", o + Vector2(10, 2), red)
	Sprites.text(self, stamp_time, o + Vector2(4, 9), red)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	for i in 7:
		draw_rect(Rect2(o + Vector2(rng.randi_range(3, 24), rng.randi_range(2, 14)), Vector2.ONE), Style.PAPER)


# --- Background painting (once) -------------------------------------------------------

## Paints the street scene. Without the title it doubles as the workstation's wallpaper.
func paint_scene(with_title := true) -> Image:
	_rng.seed = 1210  # The same city every time.
	_stars.clear()
	var img := Image.create(VIEW.x, VIEW.y, false, Image.FORMAT_RGBA8)
	_paint_sky(img)
	_paint_moon(img)
	_paint_far_city(img)
	_paint_tower(img)
	_paint_office(img)
	_paint_warehouse(img)
	_paint_street(img)
	if not with_title:
		return img
	# Title: paper-white letters with a warm shadow, and the tagline.
	var title := "NIGHT SHIFT"
	var tw := Sprites.big_width(title, 2)
	Sprites.big_img(img, title, Vector2i((VIEW.x - tw) / 2, 12), Style.PAPER, 2, Style.SODIUM_DIM)
	var tag := "THE LOGS NEVER SLEEP."
	Sprites.text_img(img, tag, Vector2i((VIEW.x - Sprites.text_width(tag)) / 2, 33), Color("8f96ab"))
	return img


func _dither(x: int, y: int) -> float:
	return (BAYER[y % 4][x % 4] + 0.5) / 16.0


func _paint_sky(img: Image) -> void:
	# Deep night at the top, the orange haze of street lamps over the city near the ground.
	var steps := [Color("05070f"), Color("080b18"), Color("0b1022"), Color("10162c"), Color("171b34"),
		Color("221f35"), Color("332734"), Color("45302f")]
	for y in VIEW.y:
		var t := pow(clampf(float(y) / float(GROUND), 0.0, 1.0), 1.7)
		var p := t * float(steps.size() - 1)
		var i := mini(int(p), steps.size() - 2)
		var f := p - float(i)
		for x in VIEW.x:
			img.set_pixel(x, y, steps[i + 1] if f > _dither(x, y) else steps[i])
	for n in 70:
		var pos := Vector2i(_rng.randi_range(0, VIEW.x - 1), _rng.randi_range(0, 95))
		if Vector2(pos).distance_to(Vector2(MOON)) < 20.0 or (pos.y > 8 and pos.y < 42 and pos.x > 85 and pos.x < 235):
			continue
		if n % 4 == 0:
			_stars.append([pos, _rng.randf() * TAU, _rng.randf_range(0.6, 1.8)])
		else:
			img.set_pixel(pos.x, pos.y, Color("aab1c8") if n % 3 == 0 else Color("5d6582"))


func _paint_moon(img: Image) -> void:
	for y in range(MOON.y - 18, MOON.y + 19):
		for x in range(MOON.x - 18, MOON.x + 19):
			var d := Vector2(x - MOON.x, y - MOON.y).length()
			if d <= 11.0:
				var c := Color("e8e1c4")
				if x - MOON.x < -5 and _dither(x, y) < 0.5:
					c = Color("cfc7a6")  # the shaded edge
				img.set_pixel(x, y, c)
			elif d <= 17.0 and _dither(x, y) < (17.0 - d) / 12.0:
				img.set_pixel(x, y, img.get_pixel(x, y).lerp(Color("39405f"), 0.5))  # halo
	for c: Vector2i in [Vector2i(3, -4), Vector2i(4, -3), Vector2i(-1, 3), Vector2i(5, 4), Vector2i(-3, -5)]:
		img.set_pixel(MOON.x + c.x, MOON.y + c.y, Color("cbc29d"))


func _paint_far_city(img: Image) -> void:
	var x := 0
	while x < VIEW.x:
		var w := _rng.randi_range(7, 18)
		var h := _rng.randi_range(16, 52)
		img.fill_rect(Rect2i(x, GROUND - h, w, h), Color("141a31"))
		for wy in range(GROUND - h + 3, GROUND - 4, 4):
			for wx in range(x + 2, mini(x + w - 2, VIEW.x), 3):
				var r := _rng.randf()
				if r < 0.07:
					img.set_pixel(wx, wy, Color("6b5530"))
				elif r < 0.12:
					img.set_pixel(wx, wy, Color("2a3352"))
		x += w + _rng.randi_range(0, 2)


func _paint_tower(img: Image) -> void:
	img.fill_rect(Rect2i(140, 36, 48, GROUND - 36), Color("0b0e1d"))
	img.fill_rect(Rect2i(186, 36, 2, GROUND - 36), Color("121730"))
	img.fill_rect(Rect2i(163, 31, 2, 5), Color("0b0e1d"))  # mast
	for wy in range(42, GROUND - 6, 8):
		for wx in range(144, 184, 6):
			img.fill_rect(Rect2i(wx, wy, 4, 5), Color("2b3757") if _rng.randf() < 0.08 else Color("10162d"))


func _paint_office(img: Image) -> void:
	var body := Color("0e1222")
	img.fill_rect(Rect2i(20, 66, 102, GROUND - 66), body)
	img.fill_rect(Rect2i(20, 66, 102, 2), Color("1a2036"))  # roof ledge
	img.fill_rect(Rect2i(119, 66, 3, GROUND - 66), Color("141a30"))  # lit edge
	for row in 6:
		for col in 9:
			var r := Rect2i(27 + col * 10, 76 + row * 11, 6, 7)
			if r.position.y + r.size.y > GROUND - 12:
				continue
			img.fill_rect(r, Color("0f1530"))
			img.fill_rect(Rect2i(r.position, Vector2i(r.size.x, 1)), Color("18203d"))
			if _rng.randf() < 0.07 and r != MY_WINDOW:
				img.fill_rect(r, Color("222c48"))
	# Your window: warm desk-lamp light, the edge of a chair, light spilling on the wall.
	var w := MY_WINDOW
	img.fill_rect(w, Style.SODIUM)
	img.fill_rect(Rect2i(w.position, Vector2i(w.size.x, 2)), Color("ffd58a"))
	img.fill_rect(Rect2i(w.position.x + 3, w.position.y + 4, 2, 3), Color("3a2a14"))  # someone at the desk
	for y in range(w.end.y, w.end.y + 6):
		for x in range(w.position.x - 2, w.end.x + 2):
			if _dither(x, y) < 0.35 - (y - w.end.y) * 0.05:
				img.set_pixel(x, y, img.get_pixel(x, y).lerp(Style.SODIUM, 0.25))
	# The rooftop sign, lit.
	var sign := "HALDEN & ROWE"
	var sw := Sprites.text_width(sign)
	var sx := 20 + (102 - sw) / 2
	img.fill_rect(Rect2i(sx - 3, 54, sw + 6, 9), Color("0a0d18"))
	img.fill_rect(Rect2i(sx + 2, 63, 1, 3), Color("1a2036"))
	img.fill_rect(Rect2i(sx + sw - 3, 63, 1, 3), Color("1a2036"))
	for y in range(50, 67):
		for x in range(sx - 6, sx + sw + 6):
			if _dither(x, y) < 0.18:
				img.set_pixel(x, y, img.get_pixel(x, y).lerp(Style.SODIUM, 0.2))
	Sprites.text_img(img, sign, Vector2i(sx, 56), Style.SODIUM)
	# Entrance with a dim lobby light.
	img.fill_rect(Rect2i(61, 136, 20, 2), Color("1a2036"))
	img.fill_rect(Rect2i(64, 139, 14, GROUND - 139), Color("2c2418"))
	img.fill_rect(Rect2i(70, 139, 1, GROUND - 139), Color("1a140c"))


func _paint_warehouse(img: Image) -> void:
	img.fill_rect(Rect2i(198, 106, 122, GROUND - 106), Color("10132a"))
	img.fill_rect(Rect2i(198, 106, 122, 2), Color("1a2036"))
	Sprites.text_img(img, "WAREHOUSE 2", Vector2i(206, 112), Color("4a5170"))
	for i in 3:
		var x := 210 + i * 36
		if i == 1:  # the night crew's open bay
			img.fill_rect(Rect2i(x, 124, 26, GROUND - 124), Color("3b2c17"))
			img.fill_rect(Rect2i(x + 3, 138, 7, 12), Color("1f170c"))  # crates
			img.fill_rect(Rect2i(x + 11, 142, 6, 8), Color("1f170c"))
			for y in range(GROUND, GROUND + 6):
				for xx in range(x - 4, x + 30):
					if _dither(xx, y) < 0.3:
						img.set_pixel(xx, y, img.get_pixel(xx, y).lerp(Style.SODIUM, 0.2))
		else:
			img.fill_rect(Rect2i(x, 124, 26, GROUND - 124), Color("171c33"))
			for y in range(126, GROUND, 3):
				img.fill_rect(Rect2i(x, y, 26, 1), Color("1d2340"))


func _paint_street(img: Image) -> void:
	img.fill_rect(Rect2i(0, GROUND, VIEW.x, 6), Color("1b1c26"))
	img.fill_rect(Rect2i(0, GROUND + 6, VIEW.x, 1), Color("2a2b38"))
	img.fill_rect(Rect2i(0, GROUND + 7, VIEW.x, VIEW.y - GROUND - 7), Color("0f1119"))
	for x in range(0, VIEW.x, 12):
		img.fill_rect(Rect2i(x, 167, 6, 1), Color("3b3d48"))
	for lx in [92, 240, 312]:
		img.fill_rect(Rect2i(lx, 118, 2, GROUND + 6 - 118), Color("1b1e29"))
		img.fill_rect(Rect2i(lx - 4, 116, 8, 2), Color("2b2f3a"))
		img.fill_rect(Rect2i(lx - 3, 118, 6, 1), Color("ffd68a"))
		for y in range(119, VIEW.y):
			var half := int(lerpf(3.0, 22.0, float(y - 119) / float(VIEW.y - 119)))
			for x in range(lx - half, lx + half + 2):
				if x < 0 or x >= VIEW.x:
					continue
				var edge := absf(float(x - lx)) / float(half + 1)
				if edge > 0.7 and _dither(x, y) < 0.5:
					continue
				img.set_pixel(x, y, img.get_pixel(x, y).lerp(Style.SODIUM, 0.16 * (1.0 - edge * 0.6)))
