class_name CrabbyApple3D
extends CharacterBody3D

# Jaw chomp + crab-horse hybrid gait + ledge pace.
#
# Crabs walk sideways, horses walk forward. A crabby apple walks at 45° to
# its body. Changing direction is a 90° yaw, which swaps which front leg leads.
#
# Front / side / back are relative to travel. Each foot tip traces a circle
# in travel space (lift, reach forward, set down, push back), independent of
# that leg's rest orientation. Side legs sweep around at the side. The back
# leg runs the circle in reverse.
#
# Godot 4 bone pose is absolute. Compose rest * extra.

@export var chomp_degrees := 30.0
@export var chomp_hz := 1.2
@export var scurry_hz := 1.35
@export var stride_deg := 36.0
@export var stride_lift := 0.10
@export var lift_flex := 0.22
@export var side_deg := 30.0
@export var pace := true
@export var walk_speed := 0.72
@export var turn_seconds := 0.5
@export var foot_drop := 0.128
@export var ledge_top_y := 0.0

const _ALL_LEGS := ["FL", "FR", "BL", "BR"]

var _skel: Skeleton3D
var _jaw_idx := -1
var _jaw_rest := Quaternion.IDENTITY
var _leg_idx: Dictionary = {}
var _leg_rest: Dictionary = {}
var _rest_hip_char: Dictionary = {}
var _rest_knee_char: Dictionary = {}
var _rest_ank_char: Dictionary = {}
var _len_1: Dictionary = {}
var _len_2: Dictionary = {}
var _t := 0.0
var _ledge_min_x := -4.0
var _ledge_max_x := 4.0
var _ledge_z := 0.0
var _walk_sign := 1.0
var _turning := false
var _turn_t := 0.0
var _yaw_from := 0.0
var _yaw_to := 0.0


func _ready() -> void:
	_skel = find_child("Skeleton3D", true, false) as Skeleton3D
	if _skel == null:
		_skel = _find_skeleton(self)
	if _skel == null:
		push_error("Skeleton3D missing. Reimport art/3d/crabby_apple.glb.")
		return
	_jaw_idx = _skel.find_bone("jaw")
	if _jaw_idx < 0:
		push_error("jaw bone missing on %s. Bones: %s" % [_skel.get_path(), _bone_names()])
		_skel = null
		return
	_skel.reset_bone_pose(_jaw_idx)
	_jaw_rest = _skel.get_bone_rest(_jaw_idx).basis.get_rotation_quaternion()
	print("Jaw bone ", _jaw_idx, " at ", _skel.get_path(), " rest=", _skel.get_bone_rest(_jaw_idx))
	for prefix in _ALL_LEGS:
		for joint in ["hip", "knee", "ankle"]:
			var name := "%s_%s" % [prefix, joint]
			var idx := _skel.find_bone(name)
			if idx < 0:
				push_error("leg bone missing: %s. Bones: %s" % [name, _bone_names()])
				continue
			_skel.reset_bone_pose(idx)
			_leg_idx[name] = idx
			_leg_rest[name] = _skel.get_bone_rest(idx).basis.get_rotation_quaternion()
	_skel.force_update_all_bone_transforms()
	for prefix in _ALL_LEGS:
		var hip_p := _joint_world(prefix, "hip")
		var knee_p := _joint_world(prefix, "knee")
		var ank_p := _joint_world(prefix, "ankle")
		_rest_hip_char[prefix] = to_local(hip_p)
		_rest_knee_char[prefix] = to_local(knee_p)
		_rest_ank_char[prefix] = to_local(ank_p)
		_len_1[prefix] = hip_p.distance_to(knee_p)
		_len_2[prefix] = knee_p.distance_to(ank_p)
		var hip_i: int = _leg_idx["%s_hip" % prefix]
		var along := (knee_p - hip_p).normalized()
		var bone_y := (_skel.global_transform * _skel.get_bone_global_pose(hip_i)).basis.y.normalized()
		print("Leg ", prefix, " hip", hip_p, " len", snappedf(_len_1[prefix], 0.001), "+", snappedf(_len_2[prefix], 0.001),
				" y_dot_along=", snappedf(bone_y.dot(along), 0.001))
	collision_layer = 0
	collision_mask = 0
	motion_mode = MOTION_MODE_FLOATING


func configure_ledge(min_x: float, max_x: float, z: float) -> void:
	_ledge_min_x = min_x
	_ledge_max_x = max_x
	_ledge_z = z
	_walk_sign = 1.0
	_turning = false
	rotation.y = _yaw_for(_walk_sign)
	position = Vector3(min_x, ledge_top_y, z)
	print("PACE ledge x=", min_x, "..", max_x, " z=", z, " yaw=", rotation.y)


func _yaw_for(sign: float) -> float:
	return -PI * 0.25 if sign > 0.0 else PI * 0.25


func face_dir() -> Vector3:
	return -global_transform.basis.z


func _roles() -> Dictionary:
	if _walk_sign > 0.0:
		return {"lead": "FL", "trail": "BR", "side_a": "FR", "side_b": "BL"}
	return {"lead": "FR", "trail": "BL", "side_a": "FL", "side_b": "BR"}


func _phase_of(prefix: String) -> float:
	var r := _roles()
	if prefix == str(r["lead"]):
		return 0.00
	if prefix == str(r["trail"]):
		return 0.50
	if prefix == str(r["side_a"]):
		return 0.25
	return 0.75


func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var s := _find_skeleton(c)
		if s:
			return s
	return null


func _bone_names() -> PackedStringArray:
	var names := PackedStringArray()
	for i in _skel.get_bone_count():
		names.append(_skel.get_bone_name(i))
	return names


func set_jaw_closed(closed: float) -> void:
	if _skel == null or _jaw_idx < 0:
		return
	closed = clampf(closed, 0.0, 1.0)
	var angle := -deg_to_rad(chomp_degrees) * closed
	_skel.set_bone_pose_rotation(_jaw_idx, _jaw_rest * Quaternion(Vector3.RIGHT, angle))


func _joint_world(prefix: String, joint: String) -> Vector3:
	var idx: int = _leg_idx.get("%s_%s" % [prefix, joint], -1)
	if idx < 0:
		return global_position
	return _skel.global_transform * _skel.get_bone_global_pose(idx).origin


func _ankle_world(prefix: String) -> Vector3:
	return _joint_world(prefix, "ankle")


func _bone_world(idx: int) -> Transform3D:
	return _skel.global_transform * _skel.get_bone_global_pose(idx)


func _aim_bone_y(idx: int, desired_y_world: Vector3) -> void:
	# Bone must be at rest relative to its (already posed) parent so current
	# Y is the rest-following axis. Extra is rest * conjugate(current, world).
	if desired_y_world.length_squared() < 1e-8:
		return
	var cur := _bone_world(idx)
	var from := cur.basis.y
	if from.length_squared() < 1e-8:
		return
	from = from.normalized()
	var to := desired_y_world.normalized()
	var rest_local: Quaternion = _leg_rest[_skel.get_bone_name(idx)]
	if from.dot(to) > 0.9999:
		_skel.set_bone_pose_rotation(idx, rest_local)
		return
	var extra_w := Quaternion(from, to)
	var cur_q := cur.basis.get_rotation_quaternion()
	var extra_local := cur_q.inverse() * extra_w * cur_q
	_skel.set_bone_pose_rotation(idx, rest_local * extra_local)


func _ik_leg(prefix: String, target: Vector3) -> void:
	var hip_i: int = _leg_idx.get("%s_hip" % prefix, -1)
	var knee_i: int = _leg_idx.get("%s_knee" % prefix, -1)
	var ank_i: int = _leg_idx.get("%s_ankle" % prefix, -1)
	if hip_i < 0 or knee_i < 0 or ank_i < 0:
		return
	_skel.reset_bone_pose(hip_i)
	_skel.reset_bone_pose(knee_i)
	_skel.reset_bone_pose(ank_i)
	_skel.force_update_all_bone_transforms()
	var hip_pos: Vector3 = to_global(_rest_hip_char[prefix])
	var rest_knee: Vector3 = to_global(_rest_knee_char[prefix])
	var l1: float = _len_1[prefix]
	var l2: float = _len_2[prefix]
	var dvec := target - hip_pos
	var d := dvec.length()
	var maxd: float = (l1 + l2) * 0.98
	var mind: float = absf(l1 - l2) + 0.02
	if d < 1e-5:
		return
	var dir := dvec / d
	d = clampf(d, mind, maxd)
	target = hip_pos + dir * d
	var pole := rest_knee - hip_pos
	var pole_h := pole - dir * pole.dot(dir)
	var pole_n := pole_h.normalized()
	if pole_n.length_squared() < 0.5:
		pole_n = Vector3.UP.cross(dir).normalized()
		if pole_n.length_squared() < 0.5:
			pole_n = Vector3.FORWARD.cross(dir).normalized()
	var x := (d * d + l1 * l1 - l2 * l2) / (2.0 * d)
	var h2 := l1 * l1 - x * x
	var h := sqrt(maxf(h2, 0.0))
	var knee_pos := hip_pos + dir * x + pole_n * h
	_aim_bone_y(hip_i, knee_pos - hip_pos)
	_skel.force_update_all_bone_transforms()
	var knee_now := _joint_world(prefix, "knee")
	_aim_bone_y(knee_i, target - knee_now)
	_skel.set_bone_pose_rotation(ank_i, _leg_rest["%s_ankle" % prefix])


func _gait_phi(prefix: String, u: float) -> float:
	var reverse: bool = prefix == str(_roles()["trail"])
	return (-u if reverse else u) * TAU


func _foot_target(prefix: String, u: float) -> Vector3:
	# Circle in the travel-vertical plane, around the hip, so the tip stays
	# reachable regardless of that leg's rest orientation.
	# phi 0: planted back; pi/2: lift; pi: planted forward; 3pi/2: push.
	# Trail runs the same circle backwards. Side legs also yaw around the hip.
	var r := _roles()
	var trail_name: String = str(r["trail"])
	var lead_name: String = str(r["lead"])
	var side_a: String = str(r["side_a"])
	var side_b: String = str(r["side_b"])
	var reverse: bool = prefix == trail_name
	var phi := (-u if reverse else u) * TAU
	var hip: Vector3 = to_global(_rest_hip_char[prefix])
	var rest: Vector3 = to_global(_rest_ank_char[prefix])
	var rel := rest - hip
	var travel := Vector3(_walk_sign, 0.0, 0.0)
	var axis := Vector3.UP.cross(travel)
	if axis.length_squared() < 0.25:
		axis = Vector3.FORWARD
	axis = axis.normalized()
	var amp := stride_deg
	if prefix == lead_name:
		amp *= 1.12
	elif reverse:
		amp *= 1.05
	elif prefix == side_a or prefix == side_b:
		amp *= 0.88
	var swing := deg_to_rad(amp) * -cos(phi)
	var q := Quaternion(axis, swing)
	if prefix == side_a or prefix == side_b:
		var out_sign := 1.0 if rest.z >= global_position.z else -1.0
		q = Quaternion(Vector3.UP, deg_to_rad(side_deg) * sin(phi) * out_sign) * q
	var shorten := 1.0 - lift_flex * maxf(0.0, sin(phi))
	var target := hip + q * rel * shorten
	target.y += stride_lift * maxf(0.0, sin(phi))
	# Keep the stance on the terrace even when a side leg sweeps.
	var half_w := 0.50
	target.z = clampf(target.z, _ledge_z - half_w, _ledge_z + half_w)
	return target


func pose_gait(t: float) -> void:
	if _skel == null:
		return
	for prefix in _ALL_LEGS:
		var u := fposmod(t * scurry_hz + _phase_of(prefix), 1.0)
		_ik_leg(prefix, _foot_target(prefix, u))
	_skel.force_update_all_bone_transforms()
	for prefix in _ALL_LEGS:
		var u := fposmod(t * scurry_hz + _phase_of(prefix), 1.0)
		var phi := _gait_phi(prefix, u)
		var pitch := deg_to_rad(26.0) * sin(phi)
		var ank_i: int = _leg_idx["%s_ankle" % prefix]
		var rest_ank_q: Quaternion = _leg_rest["%s_ankle" % prefix]
		_skel.set_bone_pose_rotation(ank_i, rest_ank_q * Quaternion(Vector3.RIGHT, -pitch))


func _pin_feet_to_ledge() -> void:
	var planted := _stance_prefixes()
	var min_tip := 1.0e9
	for prefix in planted:
		min_tip = minf(min_tip, _ankle_world(prefix).y - foot_drop)
	if min_tip < 1.0e8:
		global_position.y += ledge_top_y - min_tip
	else:
		global_position.y = ledge_top_y


func _center_on_ledge() -> void:
	# Fruit on the brick centre-line, then nudge so the live stance's Z
	# bounds sit on that line too. Walk-back used to leave him on the near lip.
	global_position.z = _ledge_z
	_skel.force_update_all_bone_transforms()
	var zmin := 1.0e9
	var zmax := -1.0e9
	for prefix in _ALL_LEGS:
		var z := _ankle_world(prefix).z
		zmin = minf(zmin, z)
		zmax = maxf(zmax, z)
	if zmin < zmax:
		global_position.z += _ledge_z - 0.5 * (zmin + zmax)


func _stance_prefixes() -> Array[String]:
	var out: Array[String] = []
	for prefix in _ALL_LEGS:
		var u := fposmod(_t * scurry_hz + _phase_of(prefix), 1.0)
		if sin(_gait_phi(prefix, u)) <= 0.02:
			out.append(prefix)
	return out


func _pace_on_ledge(delta: float) -> void:
	if _skel == null:
		return
	global_position.x += _walk_sign * walk_speed * delta
	_pin_feet_to_ledge()
	_center_on_ledge()
	if _walk_sign > 0.0 and global_position.x >= _ledge_max_x:
		_begin_turn(-1.0)
	elif _walk_sign < 0.0 and global_position.x <= _ledge_min_x:
		_begin_turn(1.0)
	global_position.x = clampf(global_position.x, _ledge_min_x, _ledge_max_x)


func _begin_turn(new_sign: float) -> void:
	if _turning:
		return
	_turning = true
	_turn_t = 0.0
	_walk_sign = new_sign
	_yaw_from = rotation.y
	_yaw_to = _yaw_for(new_sign)


func _step_turn(delta: float) -> void:
	_turn_t += delta
	var u := clampf(_turn_t / maxf(turn_seconds, 0.05), 0.0, 1.0)
	u = u * u * (3.0 - 2.0 * u)
	rotation.y = lerp_angle(_yaw_from, _yaw_to, u)
	_pin_feet_to_ledge()
	_center_on_ledge()
	if u >= 1.0:
		_turning = false
		rotation.y = _yaw_to


func _process(delta: float) -> void:
	if _skel == null or _jaw_idx < 0:
		return
	_t += delta
	var closed := 0.5 * (1.0 - cos(_t * TAU * chomp_hz))
	set_jaw_closed(closed)
	pose_gait(_t)
	if _skel:
		_skel.force_update_all_bone_transforms()
	if not pace:
		return
	if _turning:
		_step_turn(delta)
	else:
		_pace_on_ledge(delta)
