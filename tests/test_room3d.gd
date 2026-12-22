extends "res://tests/test_base.gd"
## The 3D office: you can walk to everything in it, furniture stops you, and people go
## round things rather than through them.

const StageView := preload("res://scripts/room3d/stage_view.gd")
const Room := preload("res://scripts/room3d/office_room_3d.gd")
const Person := preload("res://scripts/room3d/person.gd")
const STEP := 0.12

var room: Room


func _make() -> void:
	room = Room.new()
	tree.root.add_child(room)
	await tree.process_frame


func teardown() -> void:
	if is_instance_valid(room):
		room.queue_free()


## Every place you can get to from where you start, on a fine grid.
func _reachable() -> Dictionary:
	var seen := {}
	var queue: Array[Vector2i] = [Vector2i.ZERO]
	seen[Vector2i.ZERO] = Room.START
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n := c + d
			if seen.has(n):
				continue
			var p := Room.START + Vector2(n) * STEP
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
