extends "res://tests/test_base.gd"
## The 3D office: you can walk to everything in it, furniture stops you, and people go
## round things rather than through them.

const StageView := preload("res://scripts/room3d/stage_view.gd")
const Room := preload("res://scripts/room3d/office_room_3d.gd")
const Person := preload("res://scripts/room3d/person.gd")
const Eyes := preload("res://scripts/room3d/first_person.gd")
const Settings := preload("res://scripts/case/settings.gd")
const STEP := 0.12

var room: Room


func _make(first_person := false) -> void:
	Settings.first_person = first_person
	room = Room.new()
	tree.root.add_child(room)
	await tree.process_frame


func teardown() -> void:
	if is_instance_valid(room):
		room.queue_free()
	Settings.first_person = OS.get_environment("LOOK") == "eyes"


## Every place you can get to from where you start, on a fine grid.
func _reachable() -> Dictionary:
	var seen := {}
	var queue: Array[Vector2i] = [Vector2i.ZERO]
	var from := room.player
	seen[Vector2i.ZERO] = from
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n := c + d
			if seen.has(n):
				continue
			var p := from + Vector2(n) * STEP
			if room._keep_clear(p).distance_to(p) > 0.01:
				continue  # Something is in the way.
			seen[n] = p
			queue.append(n)
	return seen


func test_you_can_walk_to_everything() -> void:
	await _make()
	room.spots.deskphone.pos = room._phone_spot
	var places := _reachable()
	check(places.size() > 3000, "most of the floor is open: %d places" % places.size())
	for id: String in room.spots:
		var best := ""
		for p: Vector2 in places.values():
			room.player = p
			if room.current_spot() == id:
				best = id
				break
		check_eq(best, id, "you can get to: %s" % id)


func test_start_is_clear() -> void:
	await _make()
	check(room._keep_clear(Room.START).distance_to(Room.START) < 0.001, "you don't start inside the furniture")
	check_eq(room.current_spot(), "", "or next to anything")


func test_furniture_stops_you() -> void:
	await _make()
	for push: Vector2 in [Vector2.UP, Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN, Vector2(1, -1).normalized(), Vector2(-1, -1).normalized()]:
		room.player = Room.START
		room._moving = true
		for i in 400:
			room._move(push, 0.033)
		check(Room.FLOOR.grow(0.001).has_point(room.player), "you stay in the room going %s" % push)
		for b: Array in Room.BLOCKS:
			if b[1] is Vector2:
				var q := (room.player - (b[0] as Vector2)).rotated(deg_to_rad(b[2]))
				check(absf(q.x) >= b[1].x or absf(q.y) >= b[1].y, "you aren't inside the thing at %s going %s" % [b[0], push])


func test_dev_walks_round_the_furniture() -> void:
	await _make()
	var seat: Vector2 = room.dev.places.desk
	for goal: String in ["coffee", "window", "exit"]:
		var route: Array = [room.dev.via, room.dev.places[goal]]
		for i in range(1, route.size()):
			var n := int((route[i] - route[i - 1]).length() / 0.1)
			for k in n:
				var p: Vector2 = route[i - 1].lerp(route[i], float(k) / n)
				if p.x < -9.4:
					continue  # Through the warehouse doors.
				for b: Array in Room.BLOCKS:
					if b[1] is Vector2:
						var q := (p - (b[0] as Vector2)).rotated(deg_to_rad(b[2]))
						check(absf(q.x) > b[1].x + 0.12 or absf(q.y) > b[1].y + 0.12, "Dev's way to the %s misses the thing at %s" % [goal, b[0]])
	check(seat.distance_to(room.dev.via) < 1.4, "he stands up next to his chair")


func test_you_sit_down_and_get_up_again() -> void:
	await _make()
	room.player = room.spots.laptop.pos
	check_eq(room.interact(), "laptop", "at the laptop")
	for i in 40:
		room._process(0.033)
	check(room.stage.player.seated and room._shown.distance_to(Room.SEAT) < 0.02, "you sit in the chair")
	room.reset_after_laptop()
	room._process(0.033)
	check(room.stage.player.seated, "still in it when you look up")
	room._moving = true
	for i in 30:
		room._move(Vector2.DOWN, 0.033)
	check(not room._seated and room.player.y > -3.4, "and you get up by walking off")


func test_feet_stay_on_the_floor() -> void:
	var p := Person.new("player")
	tree.root.add_child(p)
	p.speed = 2.4
	var last := {}
	var slid := 0.0
	var low := 1.0
	for i in 200:
		p.position.z += 2.4 / 60.0
		p.update(1.0 / 60.0)
		for side: String in ["L", "R"]:
			var at: Vector3 = p.skel.global_transform * p._at[p._id["foot." + side]].origin
			low = minf(low, at.y)
			var ph := fposmod(p.phase + (0.0 if side == "L" else 0.5), 1.0)
			if i > 60 and last.has(side) and ph > 0.12 and ph < 0.3:
				slid = maxf(slid, absf(at.z - last[side].z))
			last[side] = at
	check(low > 0.05, "ankles stay above the floor: %.3f" % low)
	check(slid < 0.012, "a planted foot moves less than 12 mm a frame: %.4f" % slid)
	p.queue_free()


## Runs a view at the given frame times, over and over, and returns the quality step it ends on.
func _quality_after(secs: float, frame: Callable) -> int:
	StageView.quality = 0
	StageView.auto_quality = true
	var view := StageView.new(SubViewport.new())
	var t := 0.0
	while t < secs:
		var d: float = frame.call(t)
		view._judge(d)
		t += d
	var got := StageView.quality
	view.stage.free()
	view.free()
	StageView.quality = 0
	StageView.auto_quality = true
	return got


func test_quality_follows_the_machine() -> void:
	check_eq(_quality_after(20.0, func(_t: float) -> float: return 0.016), 0, "a fast computer keeps full quality")
	check_eq(_quality_after(20.0, func(t: float) -> float: return 1.8 if t < 0.5 else 0.016), 0, "a hiccup while loading doesn't lower it")
	check_eq(_quality_after(20.0, func(_t: float) -> float: return 0.033), 0, "a 30 Hz screen gets it back, since lowering didn't help")
	check(_quality_after(20.0, func(_t: float) -> float: return 0.2 / (1.0 + StageView.quality)) == 3, "a slow computer goes to the lowest step")


# --- In first person ------------------------------------------------------------------------

func test_you_can_face_and_use_everything() -> void:
	await _make(true)
	room.spots.deskphone.pos = room._phone_spot
	var places := _reachable()
	check(places.size() > 4500, "the whole floor is open, front half too: %d places" % places.size())
	for id: String in room.spots:
		var best := ""
		for p: Vector2 in places.values():
			if p.distance_to(room.spots[id].pos) > 2.6:
				continue
			room.player = p
			room._shown = p
			room.eyes.face(room._eye(), room._mark(id))
			if room.current_spot() == id:
				best = id
				break
		check_eq(best, id, "you can walk up to, face and use: %s" % id)


func test_the_keyboard_alone_is_enough() -> void:
	await _make(true)
	room.spots.deskphone.pos = room._phone_spot
	for id: String in room.spots:
		room.stand_at(id)
		room.eyes.pitch = -0.05  # Arrow keys turn you, but can't look down.
		check_eq(room.current_spot(), id, "looking level, you can still use: %s" % id)


func test_straight_ahead_from_the_lift_is_your_laptop() -> void:
	await _make(true)
	for frame: float in [0.016, 0.05, 0.133]:  # A fast computer, a slow one, a very slow one.
		room.player = Room.LIFT
		room._vel = Vector2.ZERO
		room._moving = true
		var t := 0.0
		while t < 4.0 and failures.is_empty():
			room._move(Vector2.UP, frame)
			t += frame
			if t > 2.1:  # From where the chair stops you, for as long as you keep pushing.
				room._shown = room.player
				check_eq(room.current_spot(), "laptop", "after %.1f s of walking forwards in steps of %.3f, at %s" % [t, frame, room.player])


func test_you_use_what_you_face_not_what_is_near() -> void:
	await _make(true)
	check_eq(room.current_spot(), "", "nothing in reach out of the lift")
	room.stand_at("laptop")
	check_eq(room.current_spot(), "laptop", "facing the laptop")
	room.eyes.yaw += PI
	check_eq(room.current_spot(), "", "with your back to it, no")
	room.stand_at("fridge")
	check_eq(room.current_spot(), "fridge", "the fridge")
	room.eyes.face(room._eye(), room._mark("coffee"))
	check(room.current_spot() != "fridge", "not the fridge when you look past it")
	room.spots.deskphone.pos = room._phone_spot
	room.stand_at("laptop")
	room.eyes.face(room._eye(), room._mark("deskphone"))
	check_eq(room.current_spot(), "deskphone", "a ringing phone next to the laptop")


func test_you_walk_the_way_you_look() -> void:
	await _make(true)
	for yaw: float in [0.0, PI / 2.0, -PI / 2.0, PI, 0.7]:
		room.player = Vector2(-0.6, -1.2)
		room.eyes.yaw = yaw
		room._vel = Vector2.ZERO
		room._moving = true
		var from := room.player
		for i in 20:
			room._move(Vector2.UP, 0.03)
		var ahead := -room.eyes.basis().z
		var went := (room.player - from).normalized()
		check(went.dot(Vector2(ahead.x, ahead.z).normalized()) > 0.99, "forwards is ahead when you look %.2f" % yaw)
	room.eyes.yaw = 0.0
	room.eyes.turn(Vector2(100, 0))
	check(room.eyes.yaw < 0.0, "mouse to the right turns you right")
	room.eyes.turn(Vector2(0, -99999))
	check(room.eyes.pitch <= Eyes.UP, "and you can't look over backwards")


func test_catching_the_mouse_doesnt_turn_you() -> void:
	await _make(true)
	var from := room.eyes.yaw
	room.eyes.captured = true
	room.eyes.mouse_moved(Vector2(-392, -251))
	check_eq(room.eyes.yaw, from, "the jump when the pointer is caught is ignored")
	for i in 20:
		room.eyes.update(0.03, false)
	room.eyes.mouse_moved(Vector2(900, 0))
	check_eq(room.eyes.yaw, from, "and so is an impossible leap")
	room.eyes.mouse_moved(Vector2(40, 0))
	check(room.eyes.yaw < from, "after that the mouse turns you")


func test_first_person_stays_in_the_room() -> void:
	await _make(true)
	for k in 12:
		room.player = Room.LIFT
		room.eyes.yaw = k * TAU / 12.0
		room._moving = true
		for i in 300:
			room._move(Vector2.UP, 0.033)
		check(Room.WHOLE_FLOOR.grow(0.001).has_point(room.player), "you stay in the room")
		check(room._keep_clear(room.player).distance_to(room.player) < 0.02, "and out of the furniture")


func test_changing_the_view_while_you_play() -> void:
	await _make(true)
	room.player = Vector2(-1.0, 1.9)
	check(room.stage._mesh("front").visible and room.stage.player.through_eyes, "you see the front wall, not your own head")
	Settings.first_person = false
	room._process(0.03)
	check(not room.stage._mesh("front").visible and not room.stage._mesh("ceiling").visible, "the other camera needs them out of its way")
	check(Room.FLOOR.grow(0.001).has_point(room.player), "you're back in the part it shows")
	check(not room.spots.has("lift"), "with nothing to use where it can't look")
	Settings.first_person = true
	room._process(0.03)
	check(room.stage._mesh("front").visible and room.spots.has("lift"), "and back again")


func test_sitting_down_lowers_your_eyes() -> void:
	await _make(true)
	room.stand_at("laptop")
	check_eq(room.interact(), "laptop", "at the laptop")
	for i in 60:
		room._process(0.033)
		room.stage._process(0.033)
	check(absf(room.eyes.height - Eyes.SITTING) < 0.02, "sitting")
	check(room.stage.diving() > 0.99, "and leaning into the screen")
	room.reset_after_laptop()
	for i in 60:
		room._process(0.033)
		room.stage._process(0.033)
	check(room._seated and room.stage.diving() == 0.0, "still in the chair afterwards")
	room._moving = true
	for i in 40:
		room._move(Vector2.DOWN, 0.033)
	room._moving = false
	for i in 40:
		room._show_you(0.033)
		room._look(0.033)
	check(room.eyes.height > 1.55, "you stand up by walking off")


func test_a_tip_goes_away_before_anything_is_used() -> void:
	await _make(true)
	var tip := [true]
	room.before_use = func() -> bool:
		var was: bool = tip[0]
		tip[0] = false
		return was
	room.stand_at("fridge")
	check_eq(room.interact(), "", "the first press puts the tip away")
	check_eq(room.interact(), "fridge", "the next one opens the fridge")
