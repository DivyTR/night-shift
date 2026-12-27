extends Node3D
## One of the night shift's people in 3D: a rigged model (tools/blender/people.py), posed in
## code every frame. The owner sets where they stand, how fast they move and what they are
## doing; this works out hips, feet, hands and head. Feet are planted with two-bone IK, so
## they don't slide, and hands go to real places (keys, a mug, a phone at the ear).
##
## Everything below is in the skeleton's own space: y up, +z the way they face, +x their left.

const SCENE := "res://assets/3d/people.glb"
const PersonShader := preload("res://scripts/room3d/shaders/person.gdshader")
const HIP_Y := 0.88

var who := "player"
var speed := 0.0  ## Ground speed in m/s; the legs keep up with it.
var seated := false
var seat_y := 0.505  ## Top of the seat, in metres.
var action := ""  ## "", "type", "mug", "phone", "reach", "talk", "listen"
var look: Variant = null  ## A point in the world to look at, or null.
var keys: Array[Vector3] = []  ## Where the wrists rest while typing (left, right), in the world.
var reach_to := Vector3.ZERO  ## What the right hand reaches for, in the world.
var talking := false
var frown := 0.0  ## -1 brows up (surprised) .. 1 brows down.
var material: ShaderMaterial
var skel: Skeleton3D
var phase := 0.0
var steps := 0  ## Footfalls so far, for the sound of them.
var held: Node3D  ## What's in the right hand, kept upright.
var height := 1.72
var through_eyes := false  ## You're looking out of this head: it isn't drawn, the rest is.

var _rest: Array[Transform3D] = []
var _at: Array[Transform3D] = []
var _turn: Array[Basis] = []
var _parent: PackedInt32Array = []
var _id := {}
var _scale := 1.0
var _walk := 0.0
var _sit := 0.0
var _lean := 0.0
var _yaw := 0.0
var _pitch := 0.0
var _time := 0.0
var _blink := 2.0
var _lid := 0.0
var _mouth := 0.0
var _brow := 0.0
var _hand_pos := {"L": Vector3.ZERO, "R": Vector3.ZERO}
var _hand_twist := {"L": 0.0, "R": 0.0}
var _hand_bend := {"L": 0.0, "R": 0.0}
var _elbow := {"L": Vector3.BACK, "R": Vector3.BACK}
var _fresh := true
var _seed := 0.0


func _init(p_who := "player") -> void:
	who = p_who
	name = p_who
	_seed = float(hash(p_who) % 100)
	var all := (load(SCENE) as PackedScene).instantiate()
	var rig := all.get_node(who + "_rig") as Node3D
	all.remove_child(rig)
	rig.owner = null
	add_child(rig)
	all.free()
	_scale = rig.scale.y
	height *= _scale
	skel = rig as Skeleton3D if rig is Skeleton3D else rig.find_children("*", "Skeleton3D", true, false)[0]
	material = ShaderMaterial.new()
	material.shader = PersonShader
	for m: MeshInstance3D in rig.find_children("*", "MeshInstance3D", true, false):
		m.material_override = material
		m.extra_cull_margin = 1.0
	for i in skel.get_bone_count():
		_id[str(skel.get_bone_name(i)).replace("_", ".")] = i
		_rest.append(skel.get_bone_global_rest(i))
		_at.append(_rest[i])
		_turn.append(Basis.IDENTITY)
		_parent.append(skel.get_bone_parent(i))


## A place in the world, in the skeleton's space.
func _local(p: Vector3) -> Vector3:
	return skel.global_transform.affine_inverse() * p


## Turns a bone (and what hangs from it) by `r`, given in rest-pose axes.
func _bend(b: String, r := Basis.IDENTITY, shift := Vector3.ZERO) -> void:
	var i: int = _id[b]
	var p := _parent[i]
	_turn[i] = _turn[p] * r
	var o := _at[p].origin + _turn[p] * (_rest[i].origin - _rest[p].origin + shift)
	_at[i] = Transform3D(_turn[i] * _rest[i].basis, o)


static func _frame(u: Vector3, n: Vector3) -> Basis:
	return Basis(u, n.cross(u), n)


## Two bones from `a` (its joint already placed) to a target, the middle joint towards `pole`.
## `side` says which way the joint folds in the rest pose: 1 like a knee, -1 like an elbow.
func _reach(a: String, b: String, c: String, to: Vector3, pole: Vector3, side: float) -> void:
	var ia: int = _id[a]
	var ib: int = _id[b]
	var ic: int = _id[c]
	var pa := _parent[ia]
	var s := _at[pa].origin + _turn[pa] * (_rest[ia].origin - _rest[pa].origin)
	var u0 := _rest[ib].origin - _rest[ia].origin
	var v0 := _rest[ic].origin - _rest[ib].origin
	var l1 := u0.length()
	var l2 := v0.length()
	var d := to - s
	var dist := clampf(d.length(), 0.12, (l1 + l2) * 0.999)
	var dir := d.normalized()
	var e := (pole - dir * pole.dot(dir)).normalized()
	var x := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var mid := s + dir * x + e * sqrt(maxf(l1 * l1 - x * x, 0.0))
	var end := s + dir * dist
	var n := dir.cross(e * side)
	var f0 := Vector3(0, 0, 1)
	var ru := u0.normalized()
	var rv := v0.normalized()
	var nu := ru.cross((f0 - ru * f0.dot(ru)).normalized())
	var nv := rv.cross((f0 - rv * f0.dot(rv)).normalized())
	_turn[ia] = _frame((mid - s).normalized(), n) * _frame(ru, nu).transposed()
	_turn[ib] = _frame((end - mid).normalized(), n) * _frame(rv, nv).transposed()
	_at[ia] = Transform3D(_turn[ia] * _rest[ia].basis, s)
	_at[ib] = Transform3D(_turn[ib] * _rest[ib].basis, mid)
	_at[ic].origin = end


static func _ease(rate: float, delta: float) -> float:
	return 1.0 - exp(-rate * delta)


func update(delta: float) -> void:
	_time += delta
	var t := _time + _seed
	var moving := speed > 0.08
	_walk = lerpf(_walk, 1.0 if moving else 0.0, 1.0 if _fresh else _ease(11.0, delta))
	_sit = lerpf(_sit, 1.0 if seated else 0.0, 1.0 if _fresh else _ease(9.0, delta))
	var stride := (0.62 + 0.4 * speed)  # Ground covered in one full cycle.
	if moving:
		var before := phase
		phase = fposmod(phase + speed * delta / stride, 1.0)
		if int(before * 2.0) != int(phase * 2.0):
			steps += 1
	elif _walk < 0.05:
		phase = 0.12
	var breath := sin(t * 1.7) * 0.5 + 0.5
	var sway := sin(t * 0.43) * (1.0 - _walk) * (1.0 - _sit)
	var bob := cos(phase * TAU * 2.0) * _walk

	# --- Hips and spine ---
	var hips := Vector3(sway * 0.016 + sin(phase * TAU) * 0.014 * _walk, HIP_Y - 0.012 - _walk * 0.035 - bob * 0.014, 0.0)
	hips = hips.lerp(Vector3(0, (seat_y + 0.082) / _scale + 0.01, -0.02), _sit)
	var hip_yaw := sin(phase * TAU) * 0.1 * _walk
	var i: int = _id.hips
	_turn[i] = Basis(Vector3.UP, hip_yaw) * Basis(Vector3.FORWARD, sway * 0.02) * Basis(Vector3.RIGHT, 0.04 * _walk - 0.06 * _sit)
	_at[i] = Transform3D(_turn[i] * _rest[i].basis, hips)
	var want_lean := 0.05 * _walk + _sit * (0.17 if action == "type" else 0.02)
	if action == "listen":
		want_lean += 0.03
	_lean = lerpf(_lean, want_lean, 1.0 if _fresh else _ease(7.0, delta))
	_look(delta)
	_bend("spine", Basis(Vector3.RIGHT, _lean * 0.5) * Basis(Vector3.UP, -hip_yaw * 0.8 + _yaw * 0.08))
	_bend("chest", Basis(Vector3.RIGHT, _lean * 0.5 - breath * 0.012) * Basis(Vector3.UP, -hip_yaw * 0.9 + _yaw * 0.12) * Basis(Vector3.FORWARD, -sway * 0.02),
		Vector3(0, breath * 0.004, 0))
	_bend("neck", Basis(Vector3.UP, _yaw * 0.3) * Basis(Vector3.RIGHT, _pitch * 0.35 - _lean * 0.4))
	var nod := sin(t * 5.3) * 0.035 * _mouth
	_bend("head", Basis(Vector3.UP, _yaw * 0.5) * Basis(Vector3.RIGHT, _pitch * 0.65 - _lean * 0.4 + nod) * Basis(Vector3.FORWARD, sin(t * 0.61) * 0.018 + _yaw * 0.05))

	# --- Legs ---
	for side: String in ["L", "R"]:
		var m := 1.0 if side == "L" else -1.0
		var p := fposmod(phase + (0.0 if side == "L" else 0.5), 1.0)
		var stand := Vector3(m * 0.093, 0.085, -0.012 + m * 0.012)
		var foot := stand
		var toe := 0.0  # Degrees the toes point down.
		var half := stride * 0.29 / _scale
		if p < 0.56:  # On the ground, going back at the speed of the floor.
			var k := p / 0.56
			foot.z += lerpf(half, -half, k)
			toe = lerpf(-20.0, 0.0, clampf(k * 5.0, 0.0, 1.0)) + 34.0 * smoothstep(0.62, 1.0, k)
		else:
			var k := (p - 0.56) / 0.44
			var s := k * k * (3.0 - 2.0 * k)
			foot.z += lerpf(-half, half, s)
			foot.y += sin(k * PI) * 0.085
			toe = lerpf(34.0, -20.0, smoothstep(0.0, 0.9, k))
		foot.y += maxf(sin(deg_to_rad(toe)), 0.0) * 0.12 + maxf(sin(deg_to_rad(-toe)), 0.0) * 0.045
		foot.x = lerpf(foot.x, m * 0.07, 0.6)
		foot = stand.lerp(foot, _walk)
		toe *= _walk
		foot = foot.lerp(Vector3(m * 0.115, 0.085 / _scale, 0.33 + m * 0.03), _sit)
		_reach("thigh." + side, "shin." + side, "foot." + side, foot, Vector3(m * 0.1, 0.55 * _sit, 1.0), 1.0)
		var f: int = _id["foot." + side]
		_turn[f] = Basis(Vector3.UP, hip_yaw * 0.3 + m * 0.1 * (1.0 - _walk)) * Basis(Vector3.RIGHT, deg_to_rad(toe))
		_at[f] = Transform3D(_turn[f] * _rest[f].basis, _at[f].origin)

	# --- Arms ---
	for side: String in ["L", "R"]:
		_arm(side, t, delta)

	# --- Face ---
	_blink -= delta
	if _blink < 0.0:
		_blink = randf_range(1.6, 5.2)
		_lid = 1.0
	_lid = move_toward(_lid, 0.0, delta * 7.0)
	var open := 1.0 - 0.92 * sin(clampf(_lid, 0.0, 1.0) * PI)
	var speak := 0.0
	if talking:
		speak = clampf(0.45 + 0.4 * sin(t * 17.0) + 0.3 * sin(t * 11.3 + 1.0) + 0.2 * sin(t * 5.1), 0.0, 1.0)
	_mouth = lerpf(_mouth, speak, _ease(22.0, delta))
	_brow = lerpf(_brow, frown - (0.5 * _mouth if talking else 0.0), _ease(8.0, delta))
	_bend("eyes")
	_bend("mouth", Basis.IDENTITY, Vector3(0, 0.001 - 0.004 * _mouth, 0.0015 * _mouth))
	_bend("brows", Basis.IDENTITY, Vector3(0, -0.006 * _brow, 0))
	for b in skel.get_bone_count():
		var q := _parent[b]
		var l := _at[b] if q < 0 else _at[q].affine_inverse() * _at[b]
		skel.set_bone_pose_position(b, l.origin)
		skel.set_bone_pose_rotation(b, l.basis.get_rotation_quaternion())
	skel.set_bone_pose_scale(_id.eyes, Vector3(1.0, open, 1.0))
	skel.set_bone_pose_scale(_id.mouth, Vector3(1.0 - 0.3 * _mouth, 1.0 + 2.1 * _mouth, 1.0 + 0.4 * _mouth))
	skel.set_bone_pose_scale(_id.head, Vector3.ONE * (0.001 if through_eyes else 1.0))
	_carry()
	_fresh = false


## Where the head turns: towards what's being looked at, as far as a neck allows.
func _look(delta: float) -> void:
	var yaw := 0.0
	var pitch := 0.0
	if look is Vector3:
		var head := Vector3(0, lerpf(1.56, 1.24, _sit), 0.03)
		var d := _local(look) - head
		yaw = clampf(atan2(d.x, d.z), -1.25, 1.25)
		if absf(atan2(d.x, d.z)) > 2.3:
			yaw = 0.0  # Behind them: they don't strain.
		pitch = clampf(-atan2(d.y, Vector2(d.x, d.z).length()), -0.5, 0.62)
	elif _walk < 0.3:
		yaw = sin((_time + _seed) * 0.31) * 0.22
		pitch = 0.03 + sin((_time + _seed) * 0.23) * 0.05
	var k := 1.0 if _fresh else _ease(6.5, delta)
	_yaw = lerp_angle(_yaw, yaw, k)
	_pitch = lerpf(_pitch, pitch, k)


## One arm: a hand target for what they're doing, eased so every change is a movement.
func _arm(side: String, t: float, delta: float) -> void:
	var m := 1.0 if side == "L" else -1.0
	var ch: int = _id.chest
	var sh := _at[ch].origin + _turn[ch] * (_rest[_id["arm." + side]].origin - _rest[ch].origin)
	# At rest: hanging, swinging with the walk (opposite the leg), or on the thighs.
	var a := -sin(phase * TAU + 0.6) * m * 0.5 * _walk * clampf(speed / 2.0, 0.5, 1.1)
	var hang := 0.478 - 0.07 * _walk
	var to := sh + Vector3(m * (0.055 + 0.012 * sin(t * 0.9 + m)), -hang * cos(a), hang * sin(a) + 0.035 + 0.06 * _walk)
	var pole := Vector3(m * 0.35, 0.0, -1.0)
	var twist := m * 0.35
	var bend := 0.1
	if _sit > 0.01:
		to = to.lerp(Vector3(m * 0.125, 0.70 / _scale, 0.24), _sit)
		pole = pole.lerp(Vector3(m * 0.8, -0.3, -0.6), _sit)
		twist = lerpf(twist, m * 1.35, _sit)
	var rate := 9.0
	match action:
		"type":
			if keys.size() == 2:
				to = _local(keys[0 if side == "L" else 1])
				var busy := 0.5 + 0.5 * signf(sin(t * 0.9) + 0.55)
				to += Vector3(sin(t * 2.3 + m) * 0.012, absf(sin(t * 13.0 + m * 1.3)) * 0.007 * busy, sin(t * 3.1 + m * 2.0) * 0.006)
				pole = Vector3(m * 0.75, -0.75, -0.25)
				twist = m * 1.42
				bend = -0.12
		"mug":
			if side == "R":
				# A sip now and then.
				var sip := smoothstep(0.0, 0.12, fposmod(t / 9.0, 1.0)) * (1.0 - smoothstep(0.2, 0.32, fposmod(t / 9.0, 1.0)))
				to = Vector3(-0.115, lerpf(1.08, 0.86, _sit), 0.235).lerp(Vector3(-0.075, lerpf(1.435, 1.12, _sit), 0.2), sip)
				pole = Vector3(-0.55, -0.8, -0.1)
				twist = -0.1
				bend = 0.1
		"phone":
			if side == "L":
				to = _at[_id.head].origin + _turn[_id.head] * Vector3(0.175, 0.03, 0.035)
				pole = Vector3(0.75, -0.65, 0.35)
				twist = 0.5
				bend = 0.25
		"reach":
			if side == "R":
				to = _local(reach_to)
				pole = Vector3(-0.6, -0.8, -0.2)
				twist = -0.5
				rate = 7.0
		"talk":
			var g := sin(t * 1.9 + m * 0.8) * 0.5 + 0.5
			var on := smoothstep(-0.2, 0.5, sin(t * 0.8 + m * 1.7))
			to = to.lerp(Vector3(m * 0.2, 1.02 + 0.1 * g - 0.32 * _sit, 0.25 + 0.05 * g), on)
			pole = pole.lerp(Vector3(m * 0.5, -0.8, -0.3), on)
			twist = lerpf(twist, -m * 0.5, on)
	var k := 1.0 if _fresh else _ease(rate, delta)
	if _walk > 0.6 and action in ["", "talk", "listen"]:
		k = maxf(k, _ease(20.0, delta))
	_hand_pos[side] = (_hand_pos[side] as Vector3).lerp(to, k)
	_hand_twist[side] = lerpf(_hand_twist[side], twist, k)
	_hand_bend[side] = lerpf(_hand_bend[side], bend, k)
	_elbow[side] = (_elbow[side] as Vector3).lerp(pole, k)
	_reach("arm." + side, "fore." + side, "hand." + side, _hand_pos[side], _elbow[side], -1.0)
	var fi: int = _id["fore." + side]
	var hi: int = _id["hand." + side]
	var u := (_rest[hi].origin - _rest[fi].origin).normalized()
	var n := u.cross(Vector3(0, 0, 1))
	_turn[hi] = _turn[fi] * Basis(u, _hand_twist[side]) * Basis(n, _hand_bend[side])
	_at[hi] = Transform3D(_turn[hi] * _rest[hi].basis, _at[hi].origin)


## Keeps what's in the right hand in the palm, upright.
func _carry() -> void:
	if held == null:
		return
	var h: int = _id["hand.R"]
	var u := (_rest[h].origin - _rest[_id["fore.R"]].origin).normalized()
	var palm := Vector3(0, 0, 1).cross(u).normalized()  # Towards the body in the rest pose.
	var grip := _at[h].origin + _turn[h] * (u * 0.062 + palm * 0.05)
	var mouth := _at[_id.head].origin + Vector3(0, 0.07, 0.12)
	var tip := 1.0 - smoothstep(0.08, 0.2, grip.distance_to(mouth))
	held.global_transform = skel.global_transform * Transform3D(Basis(Vector3.RIGHT, -0.75 * tip), grip - Vector3(0, 0.045, 0))


## Where a hand is, in the world.
func hand(side: String) -> Vector3:
	return skel.global_transform * _at[_id["hand." + side]].origin


## Where a phone goes: x runs from the ear to the mouth, y points away from the face.
func ear_grip() -> Transform3D:
	var h := _at[_id.head].origin
	var r := _turn[_id.head]
	var ear := Vector3(0.128, 0.135, 0.0)
	var mouth := Vector3(0.098, 0.045, 0.125)
	var along := (mouth - ear).normalized()
	var out := (Vector3(1, 0, 0.35) - along * along.dot(Vector3(1, 0, 0.35))).normalized()
	return skel.global_transform * Transform3D(r * Basis(along, out, along.cross(out)), h + r * ((ear + mouth) / 2.0))


func head_position() -> Vector3:
	return skel.global_transform * (_at[_id.head].origin + Vector3(0, 0.13, 0))
