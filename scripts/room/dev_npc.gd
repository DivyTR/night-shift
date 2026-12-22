extends RefCounted
## Dev Chauhan's night in the office. He works at the desk by the window and now and then
## gets up: a coffee (he comes back with the mug), a look out of the window, or a trip down
## to the warehouse floor, always once around the 4 am trucks he talks about. He stands
## still while you talk to him. Pure logic in world pixels (feet positions); the office
## room draws him. The 3D office sets `places`, `speed` and `via` in metres instead.

const DESK := Vector2(212, 132)  ## Where he stands up from and sits down at his desk.
const COFFEE := Vector2(46, 136)
const WINDOW := Vector2(150, 131)
const EXIT := Vector2(-14, 140)  ## Off the left edge: the stairs down to the warehouse.
const SPEED := 30.0
const TRUCKS_FROM := 3 * 3600 + 50 * 60  ## The 4 am trucks: he goes down once in this window.
const TRUCKS_TO := 4 * 3600 + 30 * 60

var places := {"desk": DESK, "coffee": COFFEE, "window": WINDOW, "exit": EXIT}
var speed := SPEED
var via := Vector2.INF  ## A point he passes on the way to and from his desk (round the chair).
var pos := DESK
var state := "desk"  ## desk, walk, coffee, window or away.
var facing := 1.0  ## 1 faces right (his screen), -1 left.
var heading := Vector2.RIGHT  ## Which way he last walked.
var walk_phase := 0.0
var carrying_mug := false
var mug_on_desk := false
var rng := RandomNumberGenerator.new()
var _path: Array[Vector2] = []
var _next := "desk"  # What he does on arriving.
var _timer := 50.0
var _trucks_done := false


func seated() -> bool:
	return state == "desk"


## In the room (not down in the warehouse).
func present() -> bool:
	return state != "away"


func walking() -> bool:
	return state == "walk"


## Moves his night on by `delta` real seconds. `clock` is the shift time; `frozen` while
## you're talking to him or the game is paused.
func update(delta: float, clock: float, frozen: bool) -> void:
	if frozen:
		return
	if state == "walk":
		var d := _path[0] - pos
		if d.length() <= speed * delta:
			pos = _path.pop_front()
			if _path.is_empty():
				_arrive()
		else:
			heading = d.normalized()
			pos += heading * speed * delta
			if absf(d.x) > 0.5:
				facing = signf(d.x)
			walk_phase += delta * 6.0
		return
	_timer -= delta
	if _timer > 0.0:
		return
	match state:
		"desk":
			_choose(clock)
		"coffee":
			carrying_mug = true
			_go(places.desk, "desk")
		"window":
			_go(places.desk, "desk")
		"away":
			pos = places.exit
			_go(places.desk, "desk")


func _choose(clock: float) -> void:
	var t := fmod(clock, 86400.0)
	if not _trucks_done and t >= TRUCKS_FROM and t < TRUCKS_TO:
		_trucks_done = true
		_go(places.exit, "away")
		return
	var roll := rng.randf()
	if roll < 0.45:
		_go(places.coffee, "coffee")
	elif roll < 0.75:
		_go(places.window, "window")
	else:
		_go(places.exit, "away")


func _go(target: Vector2, then: String) -> void:
	_path = [target]
	if state == "desk":
		pos = places.desk
	if via.is_finite() and (state == "desk" or then == "desk"):
		_path.push_front(via)
	state = "walk"
	_next = then


func _arrive() -> void:
	state = _next
	match state:
		"desk":
			if carrying_mug:
				carrying_mug = false
				mug_on_desk = true
			facing = 1.0
			_timer = rng.randf_range(40.0, 70.0)
		"coffee":
			facing = -1.0
			_timer = rng.randf_range(5.0, 7.0)
		"window":
			facing = -1.0
			_timer = rng.randf_range(6.0, 9.0)
		"away":
			_timer = rng.randf_range(60.0, 90.0)
