class_name CrabbyApple3D
extends CharacterBody3D

# Jaw chomp + crab-horse hybrid gait + ledge pace.
#
# Crabs walk sideways, horses walk forward. A crabby apple walks at 45° to
# its body: the face is halfway between the travel axis and the camera.
# Changing direction is a 90° yaw, which swaps which front leg leads.
#
# At 45°, one front leg sits on the travel line (in front), the opposing
# back leg sits on the travel line (in back), and the other two sit at the
# sides. Walking +X: FL lead, BR trail. Walking -X: FR lead, BL trail.
#
# Godot 4 bone pose is absolute (not rest-relative). Compose onto rest.
# No AnimationPlayer clip — _process poses Skeleton3D bones each frame.

@export var chomp_degrees := 30.0
@export var chomp_hz := 1.2
@export var scurry_hz := 1.7
@export var scurry_lift_deg := 20.0
@export var scurry_reach_deg := 18.0
@export var scurry_knee_deg := 26.0
@export var scurry_ankle_deg := 12.0
@export var lead_bias_deg := 14.0
@export var trail_bias_deg := 12.0
@export var side_splay_deg := 16.0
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
			print("Leg bone ", name, " idx=", idx, " rest=", _skel.get_bone_rest(idx))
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
	# Mesh faces CharacterBody -Z (instance is yawed 180°).
	# -PI/2 looks +X, 0 looks -Z (camera). -PI/4 is 45° toward travel +X.
	# +PI/4 is 45° toward travel -X. Switching them is a 90° turn.
	return -PI * 0.25 if sign > 0.0 else PI * 0.25


func face_dir() -> Vector3:
	# Mesh faces CharacterBody -Z (the instance is yawed 180°).
	return -global_transform.basis.z


func _roles() -> Dictionary:
	# Measured at 45°: walking +X puts FL on the travel line in front and BR
	# in back. A 90° turn to walk -X swaps in FR / BL.
	if _walk_sign > 0.0:
		return {"lead": "FL", "trail": "BR", "side_a": "FR", "side_b": "BL"}
	return {"lead": "FR", "trail": "BL", "side_a": "FL", "side_b": "BR"}


func _phase_of(prefix: String) -> float:
	var r := _roles()
	if prefix == r["lead"]:
		return 0.00
	if prefix == r["trail"]:
		return 0.50
	if prefix == r["side_a"]:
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


func _pose_leg_joint(name: String, extra: Quaternion) -> void:
	if not _leg_idx.has(name):
		return
	var idx: int = _leg_idx[name]
	var rest: Quaternion = _leg_rest[name]
	_skel.set_bone_pose_rotation(idx, rest * extra)


func _scurry_cycle(u: float) -> Vector4:
	# x = lift, y = reach, z = knee, w = ankle.
	# Stance 0–0.5: planted, reach forward → back. Swing 0.5–1: lift and reach.
	u = fposmod(u, 1.0)
	var lift_m := deg_to_rad(scurry_lift_deg)
	var reach_m := deg_to_rad(scurry_reach_deg)
	var knee_m := deg_to_rad(scurry_knee_deg)
	var ank_m := deg_to_rad(scurry_ankle_deg)
	if u < 0.5:
		var t := u / 0.5
		return Vector4(0.0, reach_m * (2.0 * t - 1.0), 0.06 * knee_m, 0.0)
	var t := (u - 0.5) / 0.5
	var swing := sin(t * PI)
	return Vector4(lift_m * swing, reach_m * (1.0 - 2.0 * t), knee_m * swing, ank_m * swing)


func pose_gait(t: float) -> void:
	if _skel == null:
		return
	var r := _roles()
	var lead_b := -deg_to_rad(lead_bias_deg)
	var trail_b := deg_to_rad(trail_bias_deg)
	var splay := deg_to_rad(side_splay_deg)
	for prefix in _ALL_LEGS:
		var c := _scurry_cycle(t * scurry_hz + _phase_of(prefix))
		var lift: float = c.x
		var reach: float = c.y
		var knee: float = c.z
		var ank: float = c.w
		var splay_z := 0.0
		if prefix == r["lead"]:
			reach += lead_b
		elif prefix == r["trail"]:
			reach += trail_b
		elif prefix == r["side_a"]:
			splay_z = -splay if prefix.ends_with("L") else splay
			reach *= 0.45
		else:
			splay_z = -splay if prefix.ends_with("L") else splay
			reach *= 0.45
		# Hip: reach around local X, lift/splay around local +Z.
		_pose_leg_joint(
			"%s_hip" % prefix,
			Quaternion(Vector3.RIGHT, reach) * Quaternion(Vector3(0.0, 0.0, 1.0), lift + splay_z)
		)
		_pose_leg_joint("%s_knee" % prefix, Quaternion(Vector3.RIGHT, knee))
		_pose_leg_joint("%s_ankle" % prefix, Quaternion(Vector3.RIGHT, -ank))


func _ankle_world(prefix: String) -> Vector3:
	var idx: int = _leg_idx.get("%s_ankle" % prefix, -1)
	if idx < 0:
		return global_position
	return _skel.global_transform * _skel.get_bone_global_pose(idx).origin


func _pin_feet_to_ledge() -> void:
	var planted := _stance_prefixes()
	var min_tip := 1.0e9
	for prefix in planted:
		min_tip = minf(min_tip, _ankle_world(prefix).y - foot_drop)
	if min_tip < 1.0e8:
		global_position.y += ledge_top_y - min_tip
	else:
		global_position.y = ledge_top_y


func _stance_prefixes() -> Array[String]:
	var out: Array[String] = []
	for prefix in _ALL_LEGS:
		if fposmod(_t * scurry_hz + _phase_of(prefix), 1.0) < 0.5:
			out.append(prefix)
	return out


func _pace_on_ledge(delta: float) -> void:
	if _skel == null:
		return
	global_position.x += _walk_sign * walk_speed * delta
	global_position.z = _ledge_z
	_pin_feet_to_ledge()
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
	global_position.z = _ledge_z
	_pin_feet_to_ledge()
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
