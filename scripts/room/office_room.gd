extends Control
## The SOC office at night in low-resolution pixel art (original art, drawn in code).
## Rendered at 320x180 and scaled up with crisp pixels. The office is 640 px wide; the
## camera follows the player, who walks left/right and up/down on the floor. Things to
## use: the laptop, the coffee machine, Dev (a colleague), doors, and a few curiosities.

const Style := preload("res://scripts/ui/style.gd")
const Sprites := preload("res://scripts/room/pixel_sprites.gd")
const CaseSession := preload("res://scripts/case/case_session.gd")
const Audio := preload("res://scripts/audio/audio.gd")
const DevNpc := preload("res://scripts/room/dev_npc.gd")

signal laptop_opened
signal board_requested  ## The case board by Morgan's door.
signal message(text: String)
signal pause_wanted  ## The browser took Esc for itself, to let go of the mouse.

const VIEW := Vector2i(320, 180)
const WORLD_W := 640
const FLOOR_TOP := 116
const WALK_MIN := Vector2(10, 126)
const WALK_MAX := Vector2(628, 172)
const SPEED := Vector2(78, 46)
const DESK_X := 310.0  ## Centre of the player's desk (world px).

var session: CaseSession
var shift_started := false
var board_cards := 0  ## Clues pinned on the case board, drawn as little cards.  ## Signed in at the laptop: the clock runs, so fast-forward works.
var dev := DevNpc.new()
var player := Vector2(150, 150)
var facing := 1.0
var open_incidents := 1
var worst_severity := "Medium"
var night_label := "Night shift"
var _walk := 0.0
var _moving := false
var _step_timer := 0.0
var paused := false  ## The pause menu is open: nobody moves.
var covered := Callable()  ## Says whether another screen (the rota, the case board) has the keys.
var _time := 0.0
var _opening := false
var _bg: ImageTexture
var _dawn: ImageTexture  # The window's sky at sunrise, faded in as the morning comes.
var _dark: ImageTexture  # The room with the lights off: dark, but for a pool of laptop light.
var _dialogue: Control
var _dlg_name: Label
var _dlg_text: RichTextLabel
var _dlg_options: VBoxContainer
var _talking := false
var _alert_time := -1.0  # Real seconds since an alert came in while you were away from the laptop.
var _alert_color := Color.WHITE
var _alert_beeps := 0
var _alert_since := 0.0  # Shift clock when it came in: the wallboard beeps on shift time.
var _lights_back := 9.0  # Real seconds since the lights came back on (they flicker first).
var _call: Dictionary = {}  # The desk call you picked up.
var _call_asked: Array = []
var _phone_spot := Vector2(PHONE_X, 132)  # Where you stand to pick up the desk phone.
const PHONE_X := DESK_X - 19.0  ## The desk phone, left of the laptop.

## Interactable things: id -> {pos (feet, world px), reach, prompt}
var spots := {
	"coffee": {"pos": Vector2(36, 132), "reach": Vector2(20, 22), "prompt": "Make a coffee"},
	"fridge": {"pos": Vector2(78, 132), "reach": Vector2(15, 22), "prompt": "Open the fridge"},
	"dev": {"pos": Vector2(112, 140), "reach": Vector2(18, 20), "prompt": "Talk to Dev"},
	"window": {"pos": Vector2(150, 128), "reach": Vector2(30, 8), "prompt": "Look outside"},
	"laptop": {"pos": Vector2(DESK_X, 132), "reach": Vector2(34, 24), "prompt": "Use laptop"},
	"deskphone": {"pos": Vector2(-999, -999), "reach": Vector2(9, 24), "prompt": "Answer the phone"},  # only while it rings
	"wallboard": {"pos": Vector2(392, 128), "reach": Vector2(26, 8), "prompt": "Read the wallboard"},
	"server": {"pos": Vector2(486, 130), "reach": Vector2(18, 16), "prompt": "Server room"},
	"plant": {"pos": Vector2(526, 132), "reach": Vector2(10, 14), "prompt": "Check the plant"},
	"board": {"pos": Vector2(552, 128), "reach": Vector2(11, 12), "prompt": "Look at the case board"},
	"lead": {"pos": Vector2(586, 130), "reach": Vector2(18, 16), "prompt": "Shift lead's office"},
}


func setup(s: CaseSession) -> void:
	session = s


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	_setup_look()
	_build_dialogue()
	spots.dev.pos = dev.pos


## What the office looks like: here, pixel art painted once (office_room_3d.gd has its own).
func _setup_look() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var bg := _paint_background()
	_bg = ImageTexture.create_from_image(bg)
	_dawn = ImageTexture.create_from_image(_paint_dawn(bg))


# --- Public API (also used by tests) -------------------------------------------------

func near(id: String) -> bool:
	var s: Dictionary = spots[id]
	var d: Vector2 = (player - s.pos).abs()
	return d.x <= s.reach.x and d.y <= s.reach.y


func near_desk() -> bool:
	return near("laptop")


## Puts you where you can use a spot (tests).
func stand_at(id: String) -> void:
	player = spots[id].pos


## The interactable the player is next to, or "".
func current_spot() -> String:
	if near("deskphone"):
		return "deskphone"  # A ringing phone wins over the laptop next to it.
	var best := ""
	var best_d := INF
	for id: String in spots:
		if near(id):
			var d: float = player.distance_to(spots[id].pos)
			if d < best_d:
				best_d = d
				best = id
	return best


## Uses whatever the player is next to. Returns the id used, or "".
func interact() -> String:
	if _opening or _talking:
		return ""
	var id := current_spot()
	# Tonight's shift can give a spot its own line (the server room is noisy on night 3).
	var tonight: Dictionary = session.data.get("room", {}).get("lines", {}) if session else {}
	if tonight.has(id):
		_say("", str(tonight[id]))
		return id
	match id:
		"laptop":
			_opening = true
			_alert_time = -1.0
			laptop_opened.emit()
		"coffee":
			var why := session.drink_coffee() if session else ""
			if why == "":
				Audio.play("coffee")
			var text := "You make a coffee. The machine wheezes like it hates you. (+%d focus, %d min)" % [
				int(CaseSession.COFFEE_FOCUS), int(CaseSession.COFFEE_MINUTES)]
			if why == "" and session.is_jittery():
				text += "\nYour hands have started to shake. Dev did say three was the limit."
			_say("" if why != "" else "Coffee machine", why if why != "" else text)
		"fridge":
			_open_fridge()
		"dev":
			_talk_to_dev()
		"deskphone":
			_answer_phone()
		"board":
			board_requested.emit()
		"window":
			_say("", _view_outside())
		"wallboard":
			_say("", "Open incidents: %d." % open_incidents if open_incidents > 0 else "Open incidents: none. Enjoy it while it lasts.")
		"server":
			_say("", "Server room. Badge access only, and your badge isn't on the list yet.")
		"plant":
			_say("", "The plant is thriving. Nobody knows who waters it.")
		"lead":
			_say("", "Morgan Reyes, SOC Shift Lead. The office is dark: Morgan is on call from home tonight.")
	return id


## A new alert came in while you're in the office: the wallboard and your laptop flash in
## its severity's colour, and the wallboard beeps every 3 minutes of shift time (every
## couple of seconds when fast-forwarding) until you open the laptop.
func notify_alert(color: Color) -> void:
	_alert_time = 0.0
	_alert_color = color
	_alert_beeps = 0
	_alert_since = session.clock if session else 0.0


func has_alert() -> bool:
	return _alert_time >= 0.0


## Picks up the desk phone: the caller's greeting, then what you can ask them. Each
## question takes a minute of the shift; some tell you things later nights remember.
func _answer_phone() -> void:
	var c := session.answer_desk_phone() if session else {}
	if c.is_empty():
		return
	Audio.play("pickup")
	_call = c
	_call_asked = []
	_call_menu(str(c.get("greeting", "Hello?")))


func _call_menu(text: String) -> void:
	var opts: Array = []
	for t: Dictionary in _call.get("topics", []):
		if _call_asked.has(t.label) or not session.line_on(t):
			continue
		var topic := t
		opts.append([t.label, func() -> void: _call_topic(topic)])
	opts.append(["Thanks. Bye.", func() -> void:
		Audio.play("beep")
		close_dialogue()])
	_show_dialogue("%s, on the phone" % str(_call.get("caller", "Caller")), text, opts)


func _call_topic(t: Dictionary) -> void:
	_call_asked.append(t.label)
	session.spend_minutes(1.0)
	if t.has("learn"):
		session.learn(str(t.learn.flag), str(t.learn.note))
	_call_menu(str(t.text))


func _open_fridge() -> void:
	var text := "A yoghurt labelled \"DO NOT EAT. This means you, Tom.\" Three energy drinks. One sad lemon."
	var snack := session.next_snack() if session else ""
	if snack == "":
		_say("", text + " You've already had your snacks.")
		return
	text += " And %s you brought from home." % snack
	_show_dialogue("", text, [
		["Eat %s (+%d focus, steadier for %d min, %d min)" % [snack, int(CaseSession.SNACK_FOCUS),
			int(CaseSession.SNACK_STEADY_MINUTES), int(CaseSession.SNACK_MINUTES)], func() -> void:
			var why := session.eat_snack()
			Audio.play("click", 0.7)
			_say("", why if why != "" else "You eat %s. Not exciting, but you feel steadier." % snack)],
		["Close the fridge", close_dialogue],
	])


func reset_after_laptop() -> void:
	_opening = false


## Seconds the room needs to show you sitting down before the desktop takes over.
func open_time() -> float:
	return 0.0


## A picture of the desktop you just left, for the laptop's screen.
func show_on_laptop(_desktop: Texture2D) -> void:
	pass


func is_talking() -> bool:
	return _talking


# --- Frame loop and input ----------------------------------------------------------

func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	dev.update(delta, session.clock if session else 0.0, _talking or paused)
	spots.dev.pos = dev.pos if dev.present() else Vector2(-999, -999)
	var ringing := session != null and not session.ringing_call().is_empty()
	spots.deskphone.pos = _phone_spot if ringing else Vector2(-999, -999)
	if _talking and current_spot() == "dev" and not dev.seated():
		dev.facing = signf(player.x - dev.pos.x)
	if _alert_time >= 0.0 and not paused:
		_alert_time += delta
		var due := int(((session.clock if session else 0.0) - _alert_since) / 180.0)
		if due > _alert_beeps:
			_alert_beeps = due
			Audio.play("beep", 1.3)
	var dir := _walk_keys(delta) if _free() else Vector2.ZERO
	_moving = dir != Vector2.ZERO
	_lights_back += delta
	if _moving and session:
		if not session.lights_on():
			_lights_back = 0.0
			Audio.play("click", 0.5)
		session.motion()
	_move(dir.normalized(), delta)
	queue_redraw()


## Whether you can walk about just now.
func _free() -> bool:
	return not _opening and not _talking and not paused and not (covered.is_valid() and covered.call())


## Which way the keys held down say to walk.
func _walk_keys(_delta: float) -> Vector2:
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		dir.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		dir.y += 1
	return dir


## Walks the player: `dir` is a unit vector, or zero when standing still.
func _move(dir: Vector2, delta: float) -> void:
	if not _moving:
		_walk = 0.0
		_step_timer = 0.0
		return
	if dir.x != 0:
		facing = signf(dir.x)
	player = (player + dir * SPEED * delta).clamp(WALK_MIN, WALK_MAX)
	_walk += delta * 8.0
	_step_timer -= delta
	if _step_timer <= 0.0:
		_step_timer = 0.34
		Audio.play("step", 1.0 if int(_walk) % 2 == 0 else 0.9)


func _gui_input(event: InputEvent) -> void:
	if _talking:
		return
	if event is InputEventKey and event.pressed and not event.echo \
			and event.keycode in [KEY_E, KEY_ENTER, KEY_SPACE]:
		interact()
		accept_event()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F \
			and shift_started and session and session.can_fast_forward():
		session.fast_forward = not session.fast_forward
		accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		grab_focus()


# --- Drawing -----------------------------------------------------------------------

func _cam_x() -> int:
	return clampi(int(round(player.x)) - VIEW.x / 2, 0, WORLD_W - VIEW.x)


func _draw() -> void:
	_draw_world()
	_draw_hud()


func _draw_world() -> void:
	var k := size.x / float(VIEW.x)
	var cam := _cam_x()
	draw_set_transform(Vector2(-cam * k, 0), 0.0, Vector2(k, k))
	draw_texture(_bg, Vector2.ZERO)
	_draw_dynamic()
	_draw_people()
	_draw_darkness()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Where on screen the prompt for a spot points.
func _prompt_anchor(id: String) -> Vector2:
	var k := size.x / float(VIEW.x)
	var lift := 52.0 if id == "dev" and dev.seated() else 44.0  # Above Dev's head at his desk.
	return Vector2((spots[id].pos.x - _cam_x()) * k, (spots[id].pos.y - lift) * k)


## What you see from the window, by the sky it's showing.
func _view_outside() -> String:
	var dawn := dawn_amount()
	if dawn > 0.5:
		return "The sun is coming up over the city. People are waking up and reaching for their inboxes. Nearly time to hand over."
	if dawn > 0.0:
		return "First light over the rooftops. Lights are coming on, one kitchen at a time, and the early buses are out."
	return "The city is mostly asleep. Somewhere out there, someone is opening an email they shouldn't."


## How far into sunrise the window's sky is, 0-1: from first light at about 06:40 to
## sunrise at about 08:15, Manchester's in mid-December (HM Nautical Almanac Office tables
## give 08:12 on 9 December). Most nights end long before.
func dawn_amount() -> float:
	var t := session.clock if session else 0.0
	return smoothstep(6.67 * 3600.0, 8.25 * 3600.0, t)


func _draw_dynamic() -> void:
	var dawn := dawn_amount()
	if dawn > 0.0:
		draw_texture(_dawn, Vector2(107, 23), Color(1, 1, 1, dawn))
	# Lit windows in the skyline flicker slowly.
	for i in 14:
		var x := 108 + (i * 37) % 70
		var y := 34 + (i * 13) % 40
		if sin(_time * 0.6 + i * 1.7) > 0.2:
			draw_rect(Rect2(x, y, 2, 2), Color("f2c66d"))
	_draw_dev_desk()
	# The case board: a card for every clue found, with a red thread joining them.
	for k in mini(board_cards, 12):
		var cx := 540 + (k % 4) * 6
		var cy := 50 + int(k / 4) * 8
		draw_rect(Rect2(cx, cy, 5, 6), Color("eee7d5"))
		draw_rect(Rect2(cx + 2, cy, 1, 1), Color("c0392b"))
	if board_cards > 1:
		draw_line(Vector2(542, 51), Vector2(540 + (mini(board_cards, 12) - 1) % 4 * 6 + 2, 51 + int((mini(board_cards, 12) - 1) / 4) * 8),
			Color("c0392b"), 1.0)
	# The desk phone: its light blinks and the handset rattles while it rings.
	if session and not session.ringing_call().is_empty() and fmod(_time, 0.5) < 0.3:
		draw_rect(Rect2(PHONE_X + 3, 94, 1, 1), Color("e5534b"))
		draw_rect(Rect2(PHONE_X - 5, 91, 10, 1), Color("9aa3ad"))
		draw_rect(Rect2(PHONE_X - 6, 88, 1, 2), Color(1, 1, 1, 0.5))
		draw_rect(Rect2(PHONE_X + 6, 88, 1, 2), Color(1, 1, 1, 0.5))
	# Coffee machine LED, laptop LED/screen, server keypad.
	draw_rect(Rect2(30, 84, 1, 1), Color("3fb68b") if sin(_time * 3.0) > 0 else Color("1f4a3b"))
	if session and session.analyst != "analyst":
		draw_rect(Rect2(DESK_X - 9, 87, 18, 10), Color("1d2a36"))
		draw_rect(Rect2(DESK_X - 8, 88, 16, 8), Color("2f7d6a") if sin(_time * 1.5) > -0.6 else Color("2a6f5e"))
	else:
		draw_rect(Rect2(DESK_X + 7, 96, 1, 1), Color("3fb68b") if sin(_time * 2.2) > 0 else Color("1f4a3b"))
	draw_rect(Rect2(497, 84, 2, 1), Color("e5534b") if sin(_time * 4.0) > 0 else Color("6e2a26"))
	# Steam from your mug.
	for i in 3:
		var sy := 88 - int(fmod(_time * 6.0 + i * 3.0, 9.0))
		draw_rect(Rect2(DESK_X + 20 + (i % 2), sy, 1, 1), Color(1, 1, 1, 0.35))
	# A new alert you haven't seen: the wallboard frame and your laptop screen flash.
	if _alert_time >= 0.0 and fmod(_alert_time, 1.0) < 0.55:
		draw_rect(Rect2(366, 36, 52, 32), _alert_color, false, 2.0)
		draw_rect(Rect2(DESK_X - 8, 88, 16, 8), Color(_alert_color, 0.85))
	# Wallboard count and the wall clock's digits.
	var sev: Color = Style.SEVERITY_COLORS.get(worst_severity, Style.ACCENT) if open_incidents > 0 else Style.ACCENT
	Sprites.text(self, "OPEN", Vector2(372, 42), Color("8b949e"))
	Sprites.text(self, str(open_incidents), Vector2(372, 52), sev, 2)
	Sprites.text(self, worst_severity.to_upper() if open_incidents > 0 else "CLEAR", Vector2(386, 56), sev)
	var t := session.clock if session else 9060.0
	Sprites.text(self, CaseSession.format_clock(t).left(5), Vector2(245, 34), Color("e0a43a"))


## Lights off: the room goes dark but for your laptop's glow. Coming back on, they flicker.
func _draw_darkness() -> void:
	var dark := session != null and not session.lights_on()
	var flicker := _lights_back < 0.5 and fmod(_lights_back, 0.2) < 0.1
	if not dark and not flicker:
		return
	if _dark == null:
		_dark = ImageTexture.create_from_image(_paint_darkness())
	draw_texture_rect(_dark, Rect2(0, 0, WORLD_W, VIEW.y), false)


## Dev's desk by the window: his screen glows while he works at it, and he sits behind
## the desk (only his top half shows above it), typing, now and then reading closer.
func _draw_dev_desk() -> void:
	var cx := 220
	if dev.mug_on_desk:
		draw_rect(Rect2(cx - 30, 94, 3, 4), Color("e9edf2"))
	if not dev.seated():
		return
	draw_rect(Rect2(cx + 4, 82, 16, 12), Color("23485a"))
	for i in 4:
		var y := 84 + (int(_time * 3.0) + i * 3) % 10
		draw_rect(Rect2(cx + 6, y, 6 + (i * 5) % 8, 1), Color("7fb7c9"))
	var lean := 1 if fmod(_time, 6.0) < 0.6 else 0  # reading something closer
	var top := Vector2i(cx - 14, 82 + lean)
	var rows: Array = Sprites.DEV.slice(0, 16 - lean)
	Sprites.draw_sprite(self, rows, top, false, Sprites.DEV_PAL)
	if fmod(_time, 0.3) < 0.15:  # typing
		draw_rect(Rect2(cx - 4, 97, 2, 1), Sprites.DEV_PAL.S)


func _draw_people() -> void:
	var people := [[player, "player"]]
	if dev.present() and not dev.seated():
		people.append([dev.pos, "dev"])
	people.sort_custom(func(a: Array, b: Array) -> bool: return a[0].y < b[0].y)
	for p: Array in people:
		var pos: Vector2 = p[0]
		var feet := Vector2i(int(round(pos.x)), int(round(pos.y)))
		draw_rect(Rect2(feet.x - 6, feet.y - 1, 12, 2), Color(0, 0, 0, 0.3))  # shadow
		if p[1] == "player":
			var frame := 0 if not _moving else (1 + int(_walk) % 2)
			Sprites.draw_sprite(self, Sprites.player_frame(frame), feet - Vector2i(6, 24), facing < 0)
		else:
			var frame := (1 + int(dev.walk_phase) % 2) if dev.walking() else 0
			var bob := 1 if not dev.walking() and fmod(_time, 3.0) < 0.15 else 0  # an occasional blink-nod
			Sprites.draw_sprite(self, Sprites.dev_frame(frame), feet - Vector2i(6, 25 - bob), dev.facing < 0, Sprites.DEV_PAL)
			if dev.carrying_mug:
				var hand := feet.x + (3 if dev.facing > 0 else -5)
				draw_rect(Rect2(hand, feet.y - 12, 2, 3), Color("e9edf2"))


func _draw_hud() -> void:
	var f := Style.font("ui_bold")
	var fm := Style.font("mono_bold")
	# Prompt above the thing you can use.
	var id := current_spot()
	if id != "" and not _opening and not _talking:
		var s: Dictionary = spots[id]
		var label := "E  " + str(s.prompt)
		var w := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 22
		var anchor := _prompt_anchor(id)
		var r := Rect2(anchor.x - w / 2, anchor.y - 34, w, 30)
		r.position.x = clampf(r.position.x, 8, size.x - w - 8)
		draw_rect(r, Color(Style.NIGHT, 0.95))
		draw_rect(r, Style.SODIUM, false, 2)
		draw_string(f, r.position + Vector2(11, 20), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("d1d7e0"))
	# Clock and focus, bottom-left.
	var o := Vector2(16, size.y - 96)
	var clock := CaseSession.format_clock(session.clock) if session else "02:31:00"
	draw_rect(Rect2(o, Vector2(272, 54)), Color("0d1117", 0.82))
	draw_string(fm, o + Vector2(12, 26), clock.left(5), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("e0a43a"))
	draw_string(f, o + Vector2(80, 24), night_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("8b949e"))
	var focus := session.focus if session else 100.0
	var tired := session != null and session.is_tired()
	draw_string(f, o + Vector2(12, 46), "Focus", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("8b949e"))
	draw_rect(Rect2(o + Vector2(60, 37), Vector2(150, 9)), Color("2a313b"))
	draw_rect(Rect2(o + Vector2(60, 37), Vector2(150 * focus / 100.0, 9)), Color("e5534b") if tired else (Color("e0a43a") if focus < 50 else Color("3fb68b")))
	if tired:
		draw_string(f, o + Vector2(216, 46), "tired", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("e5534b"))
	elif session != null and session.is_drowsy():
		draw_string(f, o + Vector2(216, 46), "drowsy", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("e0a43a"))
	elif session != null and session.is_jittery():
		draw_string(f, o + Vector2(216, 46), "jittery", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("e0a43a"))
	elif session != null and session.is_steady():
		draw_string(f, o + Vector2(216, 46), "steady", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("3fb68b"))
	var how := _how_to_move()
	var help := how + "   Esc pauses."
	var help_color := Color(0.75, 0.78, 0.82, 0.8)
	if not shift_started:
		help = how + "   Your shift starts when you sign in at your laptop."
	elif session and session.fast_forward:
		help = "Fast-forwarding: the clock runs %dx.   Press F for normal speed." % int(CaseSession.FAST_FORWARD)
		help_color = Style.SODIUM
	elif session and session.can_fast_forward():
		help = how + "   F to fast-forward.   Esc pauses."
	draw_string(Style.font("ui"), Vector2(20, size.y - 18), help, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, help_color)


func _how_to_move() -> String:
	return "Move with WASD or the arrow keys.   Press E to use things."


# --- Dialogue ------------------------------------------------------------------------

func _build_dialogue() -> void:
	_dialogue = PanelContainer.new()
	_dialogue.add_theme_stylebox_override("panel", Style.box(Color(Style.NIGHT, 0.96), Style.SODIUM, 2, 16, 2))
	_dialogue.visible = false
	add_child(_dialogue)
	var v := Style.vbox(8)
	_dialogue.add_child(v)
	_dlg_name = Style.label("", 14, Style.SODIUM, true)
	v.add_child(_dlg_name)
	_dlg_text = Style.rich("", false)
	_dlg_text.add_theme_font_size_override("normal_font_size", 16)
	# A fixed width so the text wraps (and measures its height) correctly.
	_dlg_text.custom_minimum_size = Vector2(728, 0)
	v.add_child(_dlg_text)
	_dlg_options = Style.vbox(4)
	v.add_child(_dlg_options)


func _show_dialogue(speaker: String, text: String, options: Array) -> void:
	_talking = true
	_dlg_name.text = speaker
	_dlg_name.visible = speaker != ""
	_dlg_text.text = Style.esc(text)
	for c in _dlg_options.get_children():
		_dlg_options.remove_child(c)  # Out now, so the box measures only the new options.
		c.queue_free()
	for i in options.size():
		var b := Style.button("%d.  %s" % [i + 1, options[i][0]])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var cb: Callable = options[i][1]
		b.pressed.connect(cb)
		_dlg_options.add_child(b)
	_dialogue.visible = true
	_place_dialogue()
	_place_dialogue.call_deferred()  # Again once the text has been laid out.


## Shrinks the dialogue box to its content and sits it above the bottom of the screen.
func _place_dialogue() -> void:
	_dialogue.reset_size()
	_dialogue.position = Vector2((size.x - _dialogue.size.x) / 2.0, size.y - _dialogue.size.y - 44)


func _say(speaker: String, text: String) -> void:
	_show_dialogue(speaker, text, [["OK", close_dialogue]])
	message.emit(text)


func close_dialogue() -> void:
	_dialogue.visible = false
	_talking = false
	grab_focus()


## Chooses dialogue option n (1-based); used by number keys and tests.
## The dialogue's current option buttons (old ones linger until the end of the frame).
func _live_options() -> Array:
	return _dlg_options.get_children().filter(func(b: Node) -> bool: return not b.is_queued_for_deletion())


func option_count() -> int:
	return _live_options().size()


func choose_option(n: int) -> void:
	var buttons := _live_options()
	if n >= 1 and n <= buttons.size():
		(buttons[n - 1] as Button).pressed.emit()


func _unhandled_key_input(event: InputEvent) -> void:
	if _talking and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode >= KEY_1 and event.keycode <= KEY_9:
			choose_option(event.keycode - KEY_0)
			get_viewport().set_input_as_handled()
		elif event.keycode in [KEY_ESCAPE, KEY_E] and option_count() == 1:
			close_dialogue()
			get_viewport().set_input_as_handled()


## Dev's lines come from tonight's shift data: greetings and topics can depend on flags
## from earlier nights ("if"/"unless") and on which incidents have come in ("after").
func _talk_to_dev() -> void:
	var dev: Dictionary = session.data.get("room", {}).get("dev", {}) if session else {}
	var greeting := "Alright?"
	for g: Dictionary in dev.get("greetings", []):
		if session.line_on(g):
			greeting = g.text
			break
	var opts: Array = []
	for t: Dictionary in dev.get("topics", []):
		if session.line_on(t):
			var text: String = t.text
			opts.append([t.label, func() -> void: _show_dialogue("Dev Chauhan", text, [["Back", _talk_to_dev]])])
	opts.append(["See you later.", close_dialogue])
	_show_dialogue("Dev Chauhan", greeting, opts)


# --- Background painting (once) ------------------------------------------------------

func _paint_background() -> Image:
	var img := Image.create(WORLD_W, VIEW.y, false, Image.FORMAT_RGBA8)
	var P := Sprites.PAL
	img.fill(P.wall)
	# Wall panels and trim.
	for x in range(0, WORLD_W, 40):
		img.fill_rect(Rect2i(x, 10, 1, FLOOR_TOP - 14), P.wall_dark)
	img.fill_rect(Rect2i(0, 0, WORLD_W, 8), P.ceiling)
	img.fill_rect(Rect2i(0, FLOOR_TOP - 4, WORLD_W, 4), P.trim)
	# Floor: wooden planks; kitchen tiles on the left.
	img.fill_rect(Rect2i(0, FLOOR_TOP, WORLD_W, VIEW.y - FLOOR_TOP), P.floor)
	for y in range(FLOOR_TOP + 6, VIEW.y, 8):
		img.fill_rect(Rect2i(0, y, WORLD_W, 1), P.floor_line)
		var off := (y / 8) % 2 * 24
		for x in range(off, WORLD_W, 48):
			img.fill_rect(Rect2i(x, y - 7, 1, 7), P.floor_line)
	for ty in range(FLOOR_TOP, VIEW.y, 8):
		for tx in range(0, 96, 8):
			img.fill_rect(Rect2i(tx, ty, 8, 8), P.tile_a if ((tx + ty) / 8) % 2 == 0 else P.tile_b)
	_paint_kitchen(img)
	_paint_window(img)
	_paint_desk(img, 220, false)
	_paint_desk(img, int(DESK_X), true)
	_paint_wall_items(img)
	_paint_doors(img)
	# The case board by Morgan's door: cork in a frame.
	img.fill_rect(Rect2i(536, 46, 30, 30), Sprites.PAL.frame)
	img.fill_rect(Rect2i(538, 48, 26, 26), Color("9a6b43"))
	# Light: the lamp over your desk and the kitchen strip light, dithered onto the floor.
	_light_cone(img, Vector2i(int(DESK_X), 8), 70, Color("ffd98a"), 0.16)
	_light_cone(img, Vector2i(40, 8), 46, Color("cfe8ff"), 0.10)
	# Moonlight from the window onto the floor.
	for y in range(FLOOR_TOP, VIEW.y):
		var spread := (y - FLOOR_TOP) / 2
		for x in range(124 + spread, 196 + spread):
			if (x + y) % 2 == 0 and x < WORLD_W:
				img.set_pixel(x, y, img.get_pixel(x, y).lerp(Color("9db4e0"), 0.12))
	return img


func _light_cone(img: Image, top: Vector2i, half_width_at_floor: int, color: Color, strength: float) -> void:
	img.fill_rect(Rect2i(top.x - 10, top.y, 20, 2), color)
	for y in range(top.y + 2, VIEW.y):
		var t := float(y - top.y) / float(VIEW.y - top.y)
		var half := int(lerpf(9.0, float(half_width_at_floor), t))
		for x in range(top.x - half, top.x + half):
			if x < 0 or x >= WORLD_W:
				continue
			var edge := absf(float(x - top.x)) / float(half)
			var a := strength * (1.0 - edge * 0.6)
			if edge > 0.75 and (x + y) % 2 == 1:
				continue  # dithered edge
			img.set_pixel(x, y, img.get_pixel(x, y).lerp(color, a))


func _paint_kitchen(img: Image) -> void:
	var P := Sprites.PAL
	img.fill_rect(Rect2i(2, 26, 60, 16), P.cabinet)                       # upper cabinets
	img.fill_rect(Rect2i(31, 26, 1, 16), P.cabinet_dark)
	img.fill_rect(Rect2i(2, 92, 62, 3), P.counter_top)                   # counter
	img.fill_rect(Rect2i(2, 95, 62, FLOOR_TOP - 95 + 6), P.cabinet)
	for x in [4, 24, 44]:
		img.fill_rect(Rect2i(x, 98, 18, 20), P.cabinet_dark)
		img.fill_rect(Rect2i(x + 8, 106, 2, 1), P.metal)
	img.fill_rect(Rect2i(24, 74, 14, 18), P.machine)                     # coffee machine
	img.fill_rect(Rect2i(26, 77, 10, 5), P.machine_dark)
	img.fill_rect(Rect2i(28, 86, 6, 6), P.mug)
	img.fill_rect(Rect2i(46, 86, 5, 6), Color("e5534b"))                   # someone's red mug
	img.fill_rect(Rect2i(66, 54, 24, FLOOR_TOP - 54 + 6), P.fridge)      # fridge
	img.fill_rect(Rect2i(66, 76, 24, 1), P.fridge_dark)
	img.fill_rect(Rect2i(86, 60, 1, 12), P.metal)
	img.fill_rect(Rect2i(86, 80, 1, 16), P.metal)
	Sprites.text_img(img, "KITCHEN", Vector2i(10, 16), P.sign)


func _paint_window(img: Image) -> void:
	var P := Sprites.PAL
	img.fill_rect(Rect2i(104, 20, 92, 64), P.frame)
	img.fill_rect(Rect2i(107, 23, 86, 58), P.sky)
	img.fill_rect(Rect2i(107, 23, 86, 18), P.sky_high)
	var heights := [30, 44, 22, 38, 50, 26, 34, 42, 28]
	var x := 107
	for i in heights.size():
		var w := 8 + (i * 5) % 6
		var h: int = heights[i]
		img.fill_rect(Rect2i(x, 81 - h, w, h), P.building)
		for wy in range(81 - h + 3, 79, 5):
			for wx in range(x + 2, x + w - 2, 3):
				if (wx * 7 + wy * 3 + i) % 5 == 0:
					img.fill_rect(Rect2i(wx, wy, 1, 2), P.window_lit)
		x += w + 1
		if x > 190:
			break
	img.fill_rect(Rect2i(176, 28, 5, 5), P.moon)
	img.fill_rect(Rect2i(178, 28, 3, 3), P.sky_high)
	img.fill_rect(Rect2i(149, 20, 2, 64), P.frame)
	img.fill_rect(Rect2i(102, 84, 96, 3), P.trim)


## The darkness when the lights are off, at half resolution: shade everywhere except a soft
## pool of light from your laptop over the desk. Painted the first time it's needed.
func _paint_darkness() -> Image:
	var img := Image.create(WORLD_W / 2, VIEW.y / 2, false, Image.FORMAT_RGBA8)
	var shade := Color(0.02, 0.03, 0.07)
	var glow := Vector2(DESK_X, 96)
	for y in img.get_height():
		for x in img.get_width():
			var d := Vector2((x * 2 - glow.x) * 0.75, (y * 2 - glow.y) * 1.5).length()
			img.set_pixel(x, y, Color(shade, 0.68 * smoothstep(8.0, 75.0, d)))
	return img


## The window glass at sunrise: only the sky (and moon) pixels change, so the skyline
## stays dark against it. Drawn over the night sky with growing opacity.
func _paint_dawn(bg: Image) -> Image:
	var P := Sprites.PAL
	var r := Rect2i(107, 23, 86, 58)
	var img := Image.create(r.size.x, r.size.y, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var top := Color("3d5d8f")
	var mid := Color("9a86a8")
	var low := Color("eaa475")
	for y in r.size.y:
		var k := float(y) / float(r.size.y - 1)
		var c := top.lerp(mid, k / 0.55) if k < 0.55 else mid.lerp(low, (k - 0.55) / 0.45)
		for x in r.size.x:
			var px := bg.get_pixel(r.position.x + x, r.position.y + y)
			if px.is_equal_approx(P.sky) or px.is_equal_approx(P.sky_high) or px.is_equal_approx(P.moon):
				img.set_pixel(x, y, c)
	return img


func _paint_desk(img: Image, cx: int, mine: bool) -> void:
	var P := Sprites.PAL
	if mine:
		img.fill_rect(Rect2i(cx - 8, 82, 16, 18), P.chair)                # chair back
		img.fill_rect(Rect2i(cx - 1, 100, 2, 18), P.chair_dark)
	img.fill_rect(Rect2i(cx - 34, 98, 68, 4), P.desk_top)                 # desk
	img.fill_rect(Rect2i(cx - 32, 102, 3, 18), P.desk_leg)
	img.fill_rect(Rect2i(cx + 29, 102, 3, 18), P.desk_leg)
	img.fill_rect(Rect2i(cx + 8, 102, 21, 13), P.desk_leg)
	img.fill_rect(Rect2i(cx + 17, 107, 3, 1), P.metal)
	if mine:
		img.fill_rect(Rect2i(cx - 10, 96, 20, 2), P.laptop)                # laptop (closed)
		img.fill_rect(Rect2i(cx + 18, 92, 4, 6), P.mug)                    # mug
		img.fill_rect(Rect2i(cx - 23, 94, 8, 4), P.monitor)               # desk phone
		img.fill_rect(Rect2i(cx - 24, 92, 10, 2), P.metal)                # its handset
		img.fill_rect(Rect2i(cx - 30, 92, 4, 6), P.plant_pot)              # tiny plant
		img.fill_rect(Rect2i(cx - 31, 87, 6, 5), P.leaf)
		img.fill_rect(Rect2i(cx + 24, 70, 2, 28), P.lamp)                  # desk lamp
		img.fill_rect(Rect2i(cx + 20, 68, 10, 4), P.lamp)
	else:
		img.fill_rect(Rect2i(cx - 14, 82, 12, 16), P.chair)               # Dev's chair, on the left
		img.fill_rect(Rect2i(cx + 2, 80, 20, 16), P.monitor)              # his monitor, on the right
		img.fill_rect(Rect2i(cx + 4, 82, 16, 12), P.screen_off)
		img.fill_rect(Rect2i(cx + 10, 96, 4, 2), P.monitor)
		img.fill_rect(Rect2i(cx + 23, 94, 8, 4), P.paper)


func _paint_wall_items(img: Image) -> void:
	var P := Sprites.PAL
	# Digital wall clock (digits drawn live).
	img.fill_rect(Rect2i(241, 30, 25, 11), P.frame)
	img.fill_rect(Rect2i(243, 32, 21, 7), P.screen_off)
	# Wallboard.
	img.fill_rect(Rect2i(366, 36, 52, 32), P.frame)
	img.fill_rect(Rect2i(368, 38, 48, 28), P.screen_off)
	for i in 5:
		img.fill_rect(Rect2i(370 + i * 9, 64 - (i * 3) % 7 - 2, 6, (i * 3) % 7 + 2), Color("2a6f5e"))
	# Poster.
	img.fill_rect(Rect2i(430, 40, 24, 32), P.poster)
	Sprites.text_img(img, "SEE", Vector2i(434, 44), P.sign_green)
	Sprites.text_img(img, "IT?", Vector2i(434, 51), P.sign_green)
	Sprites.text_img(img, "SAY", Vector2i(434, 60), P.sign_green)
	Sprites.text_img(img, "IT.", Vector2i(434, 67 - 1), P.sign_green)
	# Water cooler and plant.
	img.fill_rect(Rect2i(454, 84, 12, FLOOR_TOP - 84 + 6), P.cooler)
	img.fill_rect(Rect2i(455, 70, 10, 14), P.water)
	img.fill_rect(Rect2i(518, 104, 14, 14), P.plant_pot)
	for i in 5:
		img.fill_rect(Rect2i(516 + i * 4, 86 + (i % 2) * 4, 3, 18 - (i % 2) * 4), P.leaf)


func _paint_doors(img: Image) -> void:
	var P := Sprites.PAL
	for door: Array in [[474, "SERVERS", true], [574, "M.REYES", false]]:
		var x: int = door[0]
		img.fill_rect(Rect2i(x - 2, 46, 28, FLOOR_TOP - 46), P.frame)
		img.fill_rect(Rect2i(x, 48, 24, FLOOR_TOP - 48), P.door)
		img.fill_rect(Rect2i(x + 3, 52, 18, 24), P.door_panel)
		img.fill_rect(Rect2i(x + 3, 80, 18, 28), P.door_panel)
		img.fill_rect(Rect2i(x + 19, 84, 2, 3), P.metal)
		Sprites.text_img(img, door[1], Vector2i(x - 1, 38), P.sign)
		if door[2]:
			img.fill_rect(Rect2i(x + 22, 82, 4, 6), P.keypad)
