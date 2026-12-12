extends Control
## Tiredness, on screen. Below CaseSession.FOCUS_DROWSY your eyelids get heavy: every so
## often the screen slowly closes part way and opens again (a warning). Below FOCUS_TIRED
## the blinks close fully and some become a nod: a longer blackout that costs a few minutes
## (main calls CaseSession.nod_off on `nodded_off`), more often the lower you go. At zero
## you fall asleep at the desk (`fell_asleep`; CaseSession.fall_asleep). The edges darken
## as focus drops, and when the office lights are off. Never takes input.
## Settings.screen_effects turns the drawing off; nods and sleep still happen.

signal nodded_off
signal fell_asleep

const CaseSession := preload("res://scripts/case/case_session.gd")
const Settings := preload("res://scripts/case/settings.gd")

const LID := Color(0.02, 0.015, 0.025)

var session: CaseSession
var active := false  ## Set by main: the shift is running and the game isn't paused.
var dark := false  ## The office lights are off: the screen is the only light.
var rng := RandomNumberGenerator.new()
var _wait := 6.0  # Seconds until the next blink.
var _t := -1.0  # Seconds into the current blink; -1 while your eyes are open.
var _len := 1.2
var _depth := 0.0  # How far the lids close, 0-1.
var _nod := false
var _sleep := false
var _sent := false
var _vignette: GradientTexture2D


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 15
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.25), Color(0, 0, 0, 1)])
	_vignette = GradientTexture2D.new()
	_vignette.gradient = g
	_vignette.fill = GradientTexture2D.FILL_RADIAL
	_vignette.fill_from = Vector2(0.5, 0.5)
	_vignette.fill_to = Vector2(1.05, 0.5)
	_vignette.width = 256
	_vignette.height = 256


## True while the eyes are closing, closed or opening.
func blinking() -> bool:
	return _t >= 0.0


## Closes the eyes now (tests; the timer normally decides).
func blink_now() -> void:
	if session:
		_start(session.focus)


func _process(delta: float) -> void:
	if not active or session == null or not session.timed:
		_t = -1.0
		queue_redraw()
		return
	var f := session.focus
	if _t < 0.0 and f <= 0.0:
		_start_sleep()
	elif _t < 0.0:
		if f < CaseSession.FOCUS_DROWSY:
			_wait -= delta
			if _wait <= 0.0:
				_start(f)
		else:
			_wait = maxf(_wait, 4.0)
	else:
		_t += delta
		if (_nod or _sleep) and not _sent and _t >= _len * 0.4:
			_sent = true  # Fully closed: the minutes go now, so the clock has moved when you wake.
			if _sleep:
				fell_asleep.emit()
			else:
				nodded_off.emit()
		if _t >= _len:
			_t = -1.0
			_wait = _interval(session.focus)
	queue_redraw()


func _start(f: float) -> void:
	_t = 0.0
	_sleep = false
	_sent = false
	# Below FOCUS_TIRED a blink may become a nod: 1 in 4 at 30%, more than half near zero.
	var nod_chance := lerpf(0.25, 0.55, clampf((CaseSession.FOCUS_TIRED - f) / CaseSession.FOCUS_TIRED, 0.0, 1.0))
	_nod = f < CaseSession.FOCUS_TIRED and rng.randf() < nod_chance
	if _nod:
		_len = 3.2
		_depth = 1.0
	elif f < CaseSession.FOCUS_TIRED:
		_len = 1.5
		_depth = 1.0
	else:
		_len = 1.2
		_depth = lerpf(0.4, 0.8, clampf((CaseSession.FOCUS_DROWSY - f) / (CaseSession.FOCUS_DROWSY - CaseSession.FOCUS_TIRED), 0.0, 1.0))


## Out of focus: the eyes close for a long time.
func _start_sleep() -> void:
	_t = 0.0
	_nod = false
	_sleep = true
	_sent = false
	_len = 5.0
	_depth = 1.0


func _interval(f: float) -> float:
	if f < CaseSession.FOCUS_TIRED:
		return rng.randf_range(8.0, 13.0)
	return rng.randf_range(14.0, 24.0)


## How closed the eyes are, 0-1, over the blink: down, a hold (longer for a nod), up.
func _closure() -> float:
	var p := _t / _len
	var down := 0.25 if _nod or _sleep else 0.35
	var up := 0.8 if _nod or _sleep else 0.55
	if p < down:
		return smoothstep(0.0, 1.0, p / down)
	if p < up:
		return 1.0
	return 1.0 - smoothstep(0.0, 1.0, (p - up) / (1.0 - up))


func _draw() -> void:
	if not active or session == null or not session.timed or not Settings.screen_effects:
		return
	var w := size.x
	var h := size.y
	var v := clampf((CaseSession.FOCUS_DROWSY - session.focus) / CaseSession.FOCUS_DROWSY, 0.0, 1.0) * 0.6
	if dark:
		v = maxf(v, 0.4)
	if v > 0.0:
		draw_texture_rect(_vignette, Rect2(Vector2.ZERO, size), false, Color(1, 1, 1, v))
	if _t < 0.0:
		return
	var c := _closure() * _depth
	draw_rect(Rect2(Vector2.ZERO, size), Color(LID, c * 0.45))  # Everything dims as the lids come down.
	var lid := h * 0.5 * c
	draw_rect(Rect2(0, 0, w, lid), LID)
	draw_rect(Rect2(0, h - lid, w, lid), LID)
	var soft := minf(1.0, c * 3.0)
	for i in 12:
		var a := (1.0 - float(i) / 12.0) * 0.85 * soft
		draw_rect(Rect2(0, lid + i * 4, w, 4), Color(LID, a))
		draw_rect(Rect2(0, h - lid - (i + 1) * 4, w, 4), Color(LID, a))
