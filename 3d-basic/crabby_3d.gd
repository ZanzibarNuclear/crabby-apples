class_name CrabbyApple3D
extends CharacterBody3D

# Jaw chomp + four-leg crab scurry + ledge pace.
#
# Rest pose is the wide grin. A "skull" bone sits at the apple centre.
# "jaw" is a child of skull; its pivot is behind the mouth at opening height.
# Lower teeth are skinned to jaw, so they travel on an arc around that pivot.
# Closing is extra rotation around the jaw bone's local X (left-right).
#
# Each leg is a hip → knee → ankle chain parented to skull. Vertex groups
# bind the mesh to those bones so joints actually bend. The scurry is a
# four-phase gait: two legs are always in stance (on the ground) while the
# other two swing (lift, reach forward, touch down).
#
# On a ledge the apple paces end to end, then turns 180° and walks back.
# Stance foot tips are held on the walk surface. Chew and wriggle keep running.
#
# Node after import: CharacterBody3D / crabby_apple / CrabbyApple / Skeleton3D.
# Pose bones; do not rotate the Jaw or Leg mesh objects.
#
# Godot 4 bone pose is absolute (not rest-relative). Compose onto rest.

@export var chomp_degrees := 30.0
@export var chomp_hz := 1.2
@export var scurry_hz := 1.7
@export var scurry_lift_deg := 22.0
@export var scurry_reach_deg := 20.0
@export var scurry_knee_deg := 28.0
@export var scurry_ankle_deg := 12.0
@export var pace := true
@export var walk_speed := 0.72
@export var turn_seconds := 0.55
@export var foot_drop := 0.128
@export var ledge_top_y := 0.0

const _LEG_PHASES := [
	["FL", 0.00],
	["FR", 0.50],
	["BL", 0.25],
	["BR", 0.75],
]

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
	for row in _LEG_PHASES:
		var prefix: String = row[0]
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
	print("PACE ledge x=", min_x, "..", max_x, " z=", z)


func _yaw_for(sign: float) -> float:
	# Mesh faces CharacterBody -Z (instance is yawed 180°). -PI/2 looks +X.
	return -PI * 0.5 if sign > 0.0 else PI * 0.5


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
	# Same axis as Blender: extra rotation around the jaw bone's local X.
	# Sign matches the build script (close angle is negative).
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
	# Stance 0–0.5: foot planted, reach forward → back (travel).
	# Swing 0.5–1: lift, extra knee/ankle flex, reach back → forward.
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


func pose_scurry(t: float) -> void:
	if _skel == null:
		return
	for row in _LEG_PHASES:
		var prefix: String = row[0]
		var phase: float = row[1]
		var c := _scurry_cycle(t * scurry_hz + phase)
		var lift: float = c.x
		var reach: float = c.y
		var knee: float = c.z
		var ank: float = c.w
		# Match Blender XYZ: hip (reach, 0, lift), knee (knee, 0, 0), ankle (-ank, 0, 0).
		# Local +Z is Vector3(0, 0, 1), not Vector3.FORWARD (which is -Z).
		_pose_leg_joint(
			"%s_hip" % prefix,
			Quaternion(Vector3.RIGHT, reach) * Quaternion(Vector3(0.0, 0.0, 1.0), lift)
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
	for row in _LEG_PHASES:
		var prefix: String = row[0]
		var phase: float = row[1]
		if fposmod(_t * scurry_hz + phase, 1.0) < 0.5:
			out.append(prefix)
	return out


func _pace_on_ledge(delta: float) -> void:
	if _skel == null:
		return
	# Face along the ledge and glide. Stance tips stay on the walk surface;
	# the body is clamped to the brick so a wriggle cannot slide off.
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
	# 0 at rest (wide open), 1 at fully closed. Cosine so t=0 is the grin.
	var closed := 0.5 * (1.0 - cos(_t * TAU * chomp_hz))
	set_jaw_closed(closed)
	pose_scurry(_t)
	if _skel:
		_skel.force_update_all_bone_transforms()
	if not pace:
		return
	if _turning:
		_step_turn(delta)
	else:
		_pace_on_ledge(delta)
