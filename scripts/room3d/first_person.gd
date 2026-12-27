extends RefCounted
## Your own eyes: which way you're looking, how high they are, and what you're facing.
## The office moves you about; this turns the mouse and the arrow keys into a view and
## keeps the mouse pointer captured while you're looking round.
##
## Yaw is a turn about the vertical, 0 towards the back wall and growing to the left;
## pitch is up from level, both in radians.

const Settings := preload("res://scripts/case/settings.gd")

const STANDING := 1.6
const SITTING := 1.2
const UP := 1.35  ## As far as you can look up, and down.
const TURN := 2.1  ## Radians a second with the arrow keys.
const PER_PIXEL := 0.0022  ## Radians a pixel of mouse, at sensitivity 1.
const LEAP := 600.0  ## A single movement of this many pixels isn't a hand: browsers report one now and then.
const SETTLE := 0.25  ## Seconds the mouse is ignored once captured: catching it is reported as a jump.
const MISS := 0.16  ## How far off (radians) from a thing's edge you can still use it.
const TOO_HIGH := 0.45  ## How much looking over or under it counts: the arrow keys can't look down at a desk.

## Things you can use: how close you must be (metres), and how wide they are to aim at.
const REACH := {
	"coffee": [1.8, 0.3], "fridge": [1.8, 0.55], "dev": [2.2, 0.4], "window": [2.3, 1.7], "laptop": [1.9, 0.5],
	"deskphone": [1.9, 0.24], "wallboard": [3.6, 0.95], "server": [2.0, 0.8], "plant": [1.8, 0.45],
	"board": [2.1, 0.45], "lead": [1.9, 0.5], "lift": [2.0, 0.6], "drinks": [1.9, 0.6], "whiteboard": [2.9, 1.0],
}

var yaw := 0.0
var pitch := 0.0
var height := STANDING
var captured := false  ## The pointer has been captured since we last asked for it.
var _wanted := false
var _held_for := 0.0
var _turn_to := Vector2.INF  # Where the view is being turned (yaw, pitch), e.g. to who's talking.


## A mouse movement while the pointer is captured.
func mouse_moved(px: Vector2) -> void:
	if _held_for >= SETTLE and px.length() < LEAP:
		turn(px)


## Turns the view by a mouse movement, in pixels.
func turn(px: Vector2) -> void:
	var k := PER_PIXEL * Settings.look_speed
	yaw = wrapf(yaw - px.x * k, -PI, PI)
	pitch = clampf(pitch - px.y * k, -UP, UP)
	_turn_to = Vector2.INF


func turn_by_keys(dir: float, delta: float) -> void:
	if dir != 0.0:
		yaw = wrapf(yaw - dir * TURN * delta, -PI, PI)
		_turn_to = Vector2.INF


## The yaw and pitch that look from `from` at `to`.
static func angles(from: Vector3, to: Vector3) -> Vector2:
	var d := to - from
	return Vector2(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))


## Looks at a point at once.
func face(from: Vector3, to: Vector3) -> void:
	var a := angles(from, to)
	yaw = a.x
	pitch = clampf(a.y, -UP, UP)
	_turn_to = Vector2.INF


## Eases the view round to a point; `lower` keeps it that much above the middle of the
## picture, clear of the dialogue box.
func ease_to(from: Vector3, to: Vector3, lower := 0.0) -> void:
	var a := angles(from, to)
	_turn_to = Vector2(a.x, clampf(a.y - lower, -UP, UP))


func let_go() -> void:
	_turn_to = Vector2.INF


func update(delta: float, seated: bool) -> void:
	_held_for = _held_for + minf(delta, 0.05) if captured else 0.0
	height = lerpf(height, SITTING if seated else STANDING, 1.0 - exp(-6.5 * delta))
	if _turn_to.is_finite():
		var k := 1.0 - exp(-6.0 * delta)
		yaw = lerp_angle(yaw, _turn_to.x, k)
		pitch = lerpf(pitch, _turn_to.y, k)


func basis() -> Basis:
	return Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)


## Which way you'd walk for keys pressed sideways (x) and forwards (-y), on the floor plan.
func way(keys: Vector2) -> Vector2:
	return keys.rotated(-yaw)


## The thing you're facing and near enough to use, or "". `things`: id -> its place in the world.
func target(eye: Vector3, things: Dictionary) -> String:
	var best := ""
	var least := INF
	for id: String in things:
		var d: Vector3 = things[id] - eye
		var flat := Vector2(d.x, d.z).length()
		if not REACH.has(id) or flat > float(REACH[id][0]):
			continue
		var a := angles(eye, things[id])
		var miss := Vector2(angle_difference(yaw, a.x), (a.y - pitch) * TOO_HIGH)
		var off := miss.length() - atan2(float(REACH[id][1]), maxf(d.length(), 0.1))
		if off > MISS:
			continue
		# Small and near things win over the big ones behind them.
		off = maxf(off, 0.0) + 0.02 * float(REACH[id][1]) + 0.02 * flat
		if off < least:
			least = off
			best = id
	return best


# --- The mouse pointer -------------------------------------------------------------------

## Call every frame with whether you're looking round just now. Returns true when the
## pointer was let go behind our back: browsers do that on Esc, and don't pass Esc on.
func hold_pointer(want: bool) -> bool:
	var held := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if want != _wanted:
		_wanted = want
		captured = false
		if want:
			grab()
		elif held:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return false
	if not want:
		return false
	if held:
		captured = true
	elif captured:
		captured = false
		return true
	return false


## Asks for the pointer. In a browser this only works just after a click or a key.
func grab() -> void:
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func has_pointer() -> bool:
	return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
