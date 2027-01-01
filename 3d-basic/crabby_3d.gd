class_name CrabbyApple3D
extends CharacterBody3D

# Jaw chomp + crab-horse hybrid gait + ledge pace.
#
# Crabs walk sideways, horses walk forward. A crabby apple walks at 45° to
# its body. Changing direction is a 90° yaw, which swaps which front leg leads.
#
# Front / side / back are relative to travel. Phases are 90° apart (walk).
# Front: lift, reach, settle, pull back. Back is that circle 180° later
# (push back, lift, retract, settle). Both side legs use the front circle
# (reach toward travel, then push back); mirrored laterals so the two side
# circles run opposite relative to the body. Stance is the bottom half of
# the cycle so at least one foot is always planted. The body jostles
# (bounce / pitch / roll) from that gait; the camera follows a terrace
# point so the view does not shake. Pace is stop-and-go at mixed speeds.
#
# Scripted walk, including a two-apple bump loop on the terrace. Motion on
# the ledge uses the capsule and move_and_collide so bumps are real physics
# reactions. Fall / splat path is unchanged.
#
# Godot 4 bone pose is absolute. Compose rest * extra.

@export var chomp_degrees := 30.0
@export var chomp_hz := 1.2
@export var scurry_hz := 1.35
@export var stride_len := 0.11
@export var stride_lift := 0.09
@export var lift_flex := 0.20
@export var side_sweep := 0.055
@export var bounce_amp := 0.024
@export var jostle_pitch_deg := 5.5
@export var jostle_roll_deg := 4.0
@export var flail_hz := 2.35
@export var flail_reach_deg := 30.0
@export var flail_lift_deg := 34.0
@export var flail_knee_deg := 42.0
@export var flail_ankle_deg := 16.0
@export var gravity := 11.0
@export var land_settle_s := 0.32
@export var splat_on_land := true
@export var squash_y := 0.38
@export var squash_xz := 1.52
@export var squash_s := 0.22
@export var pancake_hold_s := 0.95
@export var pile_hold_s := 1.85
@export var absorb_s := 1.45
@export var pace := true
@export var walk_speed := 0.72
@export var turn_seconds := 0.5
@export var loop_script := false
@export var bump_push := 0.62
@export var bump_impact := 0.85
@export var foot_drop := 0.128
@export var ledge_top_y := 0.0
@export var wriggle_s := 5.0
@export var climb_out_s := 1.85
@export var stuck_sink := 0.26
@export var trip_s := 0.34
@export var recover_s := 0.48
@export var slip_s := 0.42
@export var climb_speed := 1.08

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
var _gait_t := 0.0
var _ledge_min_x := -4.0
var _ledge_max_x := 4.0
var _ledge_z := 0.0
var _drop_end_sign := 0.0
var _lower_y := 0.0
var _lower_min_x := -4.0
var _lower_max_x := 4.0
var _air_vel_x := 0.0
var _walk_sign := 1.0
var _script: Array = []
var _script_i := 0
var _cue_t := 0.0
var _turning := false
var _turn_t := 0.0
var _yaw_from := 0.0
var _yaw_to := 0.0
var _heading_yaw := 0.0
var _speed_mul := 0.9
var _speed_target := 0.9
var _beat_i := 0
var _beat_t := 0.0
var _bounce_y := 0.0
var _jostle_pitch := 0.0
var _jostle_roll := 0.0
var _airborne := false
var _vel_y := 0.0
var _flail_t := 0.0
var _flail_phase: Dictionary = {}
var _flail_hz_mul: Dictionary = {}
var _settling := false
var _settle_t := 0.0
var _splatting := false
var _dropping_body := false
var _squashing := false
var _splatted := false
var _squash_t := 0.0
var _drop_vel := 0.0
var _visual: Node3D
var _body_mi: MeshInstance3D
var _body_bottom_local := 0.30
var _debris: Array = []
var _fx: Array = []
var _jaw_splat := 0.0
var _chunked := false
var _absorbing := false
var _pile_t := 0.0
var _absorb_t := 0.0
var _pile_center := Vector3.ZERO
var _flesh_mat: StandardMaterial3D
var _juice_mat: StandardMaterial3D
var _stain_mat: StandardMaterial3D
var _eye_mat: Material
var _partner: CrabbyApple3D
var _bumped := false
var _bump_vx := 0.0
var _bump_cool := 0.0
var _hit_pitch := 0.0
var _hit_roll := 0.0
var bump_count := 0
var last_bump_impact := 0.0
var _hole_mode := ""
var _hole_center := Vector3.ZERO
var _stuck_y := 0.0
var _hole_surface_y := 0.0
var _hole_t := 0.0
var _trip_sign := 1.0
var _trip_vx := 0.0
var _drop_phase := ""
var _climb_mode := ""
var _climb_grab := Vector3.ZERO
var _climb_dest_y := 0.0
var _climb_walk_z := 0.0
var _climb_t := 0.0

# Irregular threatening pace: creep, stare, lunge, hitch, walk, pause, burst, slow.
const _BEAT_SPEED := [0.40, 0.0, 1.42, 0.0, 0.86, 0.0, 1.28, 0.46]
const _BEAT_DUR := [1.55, 0.52, 0.72, 0.26, 1.70, 0.78, 0.88, 1.18]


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
	# Same flail on every leg; phases and rates are a bit uneven on purpose.
	_flail_phase["FL"] = 0.04
	_flail_phase["FR"] = 0.37
	_flail_phase["BL"] = 0.62
	_flail_phase["BR"] = 0.83
	_flail_hz_mul["FL"] = 1.00
	_flail_hz_mul["FR"] = 1.08
	_flail_hz_mul["BL"] = 0.93
	_flail_hz_mul["BR"] = 1.14
	_enable_bump_body()
	_visual = get_node_or_null("crabby_apple") as Node3D
	if _visual == null:
		_visual = find_child("crabby_apple", true, false) as Node3D
	_body_mi = find_child("Body", true, false) as MeshInstance3D
	if _body_mi and _visual:
		var world_aabb: AABB = _body_mi.global_transform * _body_mi.get_aabb()
		var local_aabb: AABB = _visual.global_transform.affine_inverse() * world_aabb
		_body_bottom_local = local_aabb.position.y
		print("Body bottom local y=", snappedf(_body_bottom_local, 0.001))
	_flesh_mat = _make_flesh_mat()
	_juice_mat = _make_juice_mat(0.82)
	_stain_mat = _make_juice_mat(0.55)
	var eye_src := find_child("Eye_L", true, false) as MeshInstance3D
	if eye_src:
		_eye_mat = eye_src.get_active_material(0)
	if _eye_mat == null:
		var eye_fb := StandardMaterial3D.new()
		eye_fb.albedo_color = Color(0.04, 0.03, 0.03)
		eye_fb.roughness = 0.08
		eye_fb.metallic = 0.12
		_eye_mat = eye_fb


func _enable_bump_body() -> void:
	collision_layer = 2
	collision_mask = 2
	motion_mode = MOTION_MODE_FLOATING
	axis_lock_linear_y = true
	axis_lock_linear_z = true
	safe_margin = 0.05
	var col := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if col:
		col.disabled = false


func set_partner(other: CrabbyApple3D) -> void:
	_partner = other


func script_busy() -> bool:
	return not _script.is_empty() and _script_i >= 0 and _script_i < _script.size()


func is_waiting_sync() -> bool:
	return _cue_act() == "sync"


func desync_gait(t_off: float, gait_off: float) -> void:
	_t += t_off
	_gait_t += gait_off
	_beat_i = (_beat_i + 3) % _BEAT_SPEED.size()


func configure_ledge(min_x: float, max_x: float, z: float, start_x: float = 1.0e8, start_sign: float = 1.0) -> void:
	_ledge_min_x = min_x
	_ledge_max_x = max_x
	_ledge_z = z
	_walk_sign = start_sign
	_turning = false
	_heading_yaw = _yaw_for(_walk_sign)
	_speed_mul = float(_BEAT_SPEED[0])
	_speed_target = _speed_mul
	_beat_i = 0
	_beat_t = 0.0
	rotation = Vector3(0.0, _heading_yaw, 0.0)
	var x := min_x if start_x > 1.0e7 else start_x
	position = Vector3(x, ledge_top_y, z)
	force_update_transform()
	print("PACE ledge x=", min_x, "..", max_x, " start=", x, " sign=", _walk_sign, " z=", z, " yaw=", _heading_yaw)


func set_drop_end(sign: float, lower_y: float, lower_min_x: float, lower_max_x: float) -> void:
	_drop_end_sign = sign
	_lower_y = lower_y
	_lower_min_x = lower_min_x
	_lower_max_x = lower_max_x
	print("DROP END sign=", sign, " floor y=", lower_y, " x=", lower_min_x, "..", lower_max_x)


func set_walk_script(cues: Array) -> void:
	_script = cues
	_script_i = 0
	_cue_t = 0.0
	if not _script.is_empty():
		_enter_cue()
		print("WALK SCRIPT cues=", _script.size())


func clear_walk_script() -> void:
	_script.clear()
	_script_i = 0
	_cue_t = 0.0


func hole_mode() -> String:
	return _hole_mode


func climb_phase() -> String:
	return _climb_mode


func is_climbing() -> bool:
	return _climb_mode != ""


func begin_climb(grab: Vector3, dest_y: float, walk_z: float) -> void:
	clear_walk_script()
	_turning = false
	_airborne = false
	_settling = false
	_hole_mode = ""
	_climb_mode = "to_shaft"
	_climb_grab = Vector3(grab.x, dest_y, grab.z)
	_climb_dest_y = dest_y
	_climb_walk_z = walk_z
	_climb_t = 0.0
	_speed_mul = 0.55
	_speed_target = 0.0
	print("CLIMB to_shaft x=", snappedf(global_position.x, 0.02), " ->", snappedf(grab.x, 0.02),
			" z=", snappedf(global_position.z, 0.02), " ->", snappedf(grab.z, 0.02),
			" y=", snappedf(global_position.y, 0.02), " dest_y=", snappedf(dest_y, 0.02))


func is_stuck() -> bool:
	return _hole_mode == "stuck"


func is_escaping() -> bool:
	return _hole_mode == "escape"


func is_smashing_through() -> bool:
	return _hole_mode == "smash"


func drop_phase() -> String:
	return _drop_phase


func fall_into_hole(center: Vector3, stuck_y: float = 1.0e8) -> void:
	clear_walk_script()
	_turning = false
	_airborne = false
	_settling = false
	_hole_mode = "drop_in"
	_drop_phase = "trip"
	_hole_center = center
	_hole_surface_y = ledge_top_y
	if stuck_y > 1.0e7:
		stuck_y = _hole_surface_y - _body_bottom_local - stuck_sink
	_stuck_y = stuck_y
	_hole_t = 0.0
	_vel_y = 0.0
	_trip_sign = signf(center.x - global_position.x)
	if _trip_sign == 0.0:
		_trip_sign = _walk_sign
	_trip_vx = _trip_sign * walk_speed * maxf(_speed_mul, 0.70)
	_speed_mul = 0.72
	_speed_target = 0.0
	_flail_t = 0.0
	if _visual:
		_visual.scale = Vector3.ONE
	print("HOLE trip x=", snappedf(global_position.x, 0.01), " rim=", snappedf(center.x, 0.01),
			" vx=", snappedf(_trip_vx, 0.02), " stuck_y=", snappedf(_stuck_y, 0.01))


func begin_escape() -> void:
	if _hole_mode != "stuck":
		return
	_hole_mode = "escape"
	_hole_t = 0.0
	print("HOLE wriggle-out")


func escape_u() -> float:
	if _hole_mode != "escape":
		return 0.0
	return clampf(_hole_t / maxf(climb_out_s, 0.05), 0.0, 1.0)


func smash_through_hole(land_y: float) -> void:
	if _hole_mode != "stuck" and _hole_mode != "escape":
		return
	_hole_mode = "smash"
	_hole_t = 0.0
	_vel_y = -0.55
	_flail_t = 0.0
	ledge_top_y = land_y
	splat_on_land = true
	print("HOLE smash-through land_y=", snappedf(land_y, 0.01), " splat")


func reset_on_ledge(min_x: float, max_x: float, z: float, start_x: float, start_sign: float, top_y: float) -> void:
	_hole_mode = ""
	_drop_phase = ""
	_airborne = false
	_settling = false
	_hole_t = 0.0
	clear_walk_script()
	if _visual:
		_visual.scale = Vector3.ONE
		_visual.position.y = 0.0
	ledge_top_y = top_y
	configure_ledge(min_x, max_x, z, start_x, start_sign)


func script_index() -> int:
	return _script_i


func _cue() -> Dictionary:
	if _script.is_empty() or _script_i < 0 or _script_i >= _script.size():
		return {}
	return _script[_script_i]


func _cue_act() -> String:
	return str(_cue().get("act", ""))


func _enter_cue() -> void:
	_cue_t = 0.0
	var c := _cue()
	if c.is_empty():
		return
	var act := str(c.get("act", ""))
	var tag := str(c.get("tag", ""))
	print("WALK cue=", _script_i, " act=", act, " tag=", tag, " x=", snappedf(global_position.x, 0.01))
	if str(c.get("until", "")) == "bump":
		_bumped = false
	if act == "turn":
		var new_sign := -_walk_sign
		if c.has("sign"):
			new_sign = float(c["sign"])
		_begin_turn(new_sign)
	elif act == "pause" or act == "stop" or act == "sync":
		_speed_target = 0.0
	elif act == "walk" or act == "drop":
		if c.has("sign"):
			_walk_sign = float(c["sign"])
			if not _turning:
				_heading_yaw = _yaw_for(_walk_sign)


func _next_cue() -> void:
	_script_i += 1
	if _script_i < _script.size():
		_enter_cue()
	elif loop_script and not _script.is_empty():
		_script_i = 0
		print("WALK SCRIPT loop")
		_enter_cue()
	else:
		print("WALK SCRIPT done")


func _cue_allows_drop() -> bool:
	var act := _cue_act()
	if act == "drop":
		return true
	if act == "walk":
		var to := float(_cue().get("to", 0.0))
		if _drop_end_sign > 0.0 and to >= _ledge_max_x - 0.02:
			return true
		if _drop_end_sign < 0.0 and to <= _ledge_min_x + 0.02:
			return true
	return _script.is_empty() and _drop_end_sign != 0.0


func _cue_speed() -> float:
	if not _cue().has("speed"):
		return -1.0
	return float(_cue()["speed"])


func _tick_script(delta: float) -> void:
	if _script.is_empty() or _airborne or _script_i >= _script.size():
		return
	var c := _cue()
	var act := str(c.get("act", ""))
	_cue_t += delta
	if act == "turn":
		if not _turning:
			_next_cue()
	elif act == "sync":
		_speed_target = 0.0
		if _partner != null and _partner.is_waiting_sync():
			if get_instance_id() < _partner.get_instance_id():
				_partner._next_cue()
				_next_cue()
	elif act == "pause" or act == "stop":
		_speed_target = 0.0
		_speed_mul = lerpf(_speed_mul, 0.0, 1.0 - exp(-8.0 * delta))
		if str(c.get("until", "")) == "bump" and _bumped:
			_bumped = false
			_next_cue()
		elif _cue_t >= float(c.get("dur", 0.55)):
			_next_cue()
	elif act == "walk" or act == "drop":
		if str(c.get("until", "")) == "bump" and _bumped:
			_bumped = false
			_next_cue()
			return
		var to := float(c.get("to", _ledge_max_x if _walk_sign > 0.0 else _ledge_min_x))
		if act == "drop":
			to = _ledge_max_x + 1.0 if _drop_end_sign > 0.0 else _ledge_min_x - 1.0
		if _walk_sign > 0.0 and global_position.x >= to:
			if not _airborne:
				_next_cue()
		elif _walk_sign < 0.0 and global_position.x <= to:
			if not _airborne:
				_next_cue()


func begin_drop(height: float) -> void:
	_clear_debris()
	_reset_visual()
	_show_skinned_legs(true)
	_airborne = true
	_settling = false
	_settle_t = 0.0
	_splatting = false
	_dropping_body = false
	_squashing = false
	_splatted = false
	_chunked = false
	_absorbing = false
	_pile_t = 0.0
	_absorb_t = 0.0
	_squash_t = 0.0
	_drop_vel = 0.0
	_vel_y = 0.15
	_flail_t = 0.0
	_speed_mul = 0.0
	_speed_target = 0.0
	var x := 0.5 * (_ledge_min_x + _ledge_max_x)
	global_position = Vector3(x, ledge_top_y + height, _ledge_z)
	rotation = Vector3(0.0, _heading_yaw, 0.0)
	print("FALL start y=", global_position.y, " x=", x, " height=", height)


func is_airborne() -> bool:
	return _airborne


func is_settling() -> bool:
	return _settling


func is_splatting() -> bool:
	return _splatting or _dropping_body or _squashing


func is_splatted() -> bool:
	return _splatted


func is_chunked() -> bool:
	return _chunked


func is_holding_pancake() -> bool:
	return _squashing and not _chunked and _squash_t >= squash_s


func is_absorbing() -> bool:
	return _absorbing


func _yaw_for(sign: float) -> float:
	return -PI * 0.25 if sign > 0.0 else PI * 0.25


func face_dir() -> Vector3:
	# Heading only — gait jostle must not yank the follow camera.
	return Vector3(-sin(_heading_yaw), 0.0, -cos(_heading_yaw))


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
	return u * TAU


func _is_side(prefix: String) -> bool:
	var r := _roles()
	return prefix == str(r["side_a"]) or prefix == str(r["side_b"])


func _heading_xform() -> Transform3D:
	var origin := Vector3(global_position.x, ledge_top_y, global_position.z)
	return Transform3D(Basis.from_euler(Vector3(0.0, _heading_yaw, 0.0)), origin)


func _heading_to_global(local: Vector3) -> Vector3:
	return _heading_xform() * local


func _gait_drive() -> float:
	return smoothstep(0.04, 0.38, absf(_speed_mul))


func _foot_target(prefix: String, u: float) -> Vector3:
	# D-shaped cycle in travel space, independent of rest orientation.
	# phi 0: start of lift at the back; pi/2: peak; pi: settle in front;
	# 3pi/2: mid pull/push on the ground. Trail is the same wheel 180° later.
	# Foot targets stay on the terrace; the body jostles above them.
	var phi := _gait_phi(prefix, u)
	var hip: Vector3 = to_global(_rest_hip_char[prefix])
	var rest: Vector3 = _heading_to_global(_rest_ank_char[prefix])
	var travel := Vector3(_walk_sign, 0.0, 0.0)
	var along := -stride_len * cos(phi)
	var height := stride_lift * maxf(0.0, sin(phi))
	var lateral := 0.0
	if _is_side(prefix):
		# Both sides reach toward the front of travel; laterals are mirrored
		# so the two circles run opposite relative to the body.
		var out_sign := 1.0 if rest.z >= global_position.z else -1.0
		lateral = out_sign * side_sweep * sin(phi)
		along *= 0.9
	elif prefix == str(_roles()["lead"]):
		along *= 1.08
	var cycled := rest + travel * along + Vector3.UP * height + Vector3(0.0, 0.0, lateral)
	if height <= 0.001:
		cycled.y = rest.y
	var drive := _gait_drive()
	var target: Vector3 = rest.lerp(cycled, drive)
	var to_t := target - hip
	var d := to_t.length()
	var l1: float = _len_1[prefix]
	var l2: float = _len_2[prefix]
	var maxd: float = (l1 + l2) * (1.0 - lift_flex if height > 0.001 and drive > 0.5 else 0.98)
	var mind: float = absf(l1 - l2) + 0.02
	if d > 1e-5:
		target = hip + to_t * (clampf(d, mind, maxd) / d)
	if height <= 0.001 or drive < 0.2:
		target.y = rest.y
	target.z = clampf(target.z, _ledge_z - 0.50, _ledge_z + 0.50)
	return target


func pose_gait(t: float) -> void:
	if _skel == null:
		return
	for prefix in _ALL_LEGS:
		var u := fposmod(t * scurry_hz + _phase_of(prefix), 1.0)
		_ik_leg(prefix, _foot_target(prefix, u))
	_skel.force_update_all_bone_transforms()
	var drive := _gait_drive()
	for prefix in _ALL_LEGS:
		var u := fposmod(t * scurry_hz + _phase_of(prefix), 1.0)
		var phi := _gait_phi(prefix, u)
		var pitch := deg_to_rad(26.0) * sin(phi) * drive
		var ank_i: int = _leg_idx["%s_ankle" % prefix]
		var rest_ank_q: Quaternion = _leg_rest["%s_ankle" % prefix]
		_skel.set_bone_pose_rotation(ank_i, rest_ank_q * Quaternion(Vector3.RIGHT, -pitch))


func _center_on_ledge() -> void:
	# Rest-footprint centre-line in heading space (ignore bounce/pitch).
	var zmin := 1.0e9
	var zmax := -1.0e9
	for prefix in _ALL_LEGS:
		var z := _heading_to_global(_rest_ank_char[prefix]).z
		zmin = minf(zmin, z)
		zmax = maxf(zmax, z)
	if zmin < zmax:
		global_position.z += _ledge_z - 0.5 * (zmin + zmax)


func _stance_prefixes() -> Array[String]:
	var out: Array[String] = []
	if _gait_drive() < 0.2:
		for prefix in _ALL_LEGS:
			out.append(prefix)
		return out
	for prefix in _ALL_LEGS:
		var u := fposmod(_gait_t * scurry_hz + _phase_of(prefix), 1.0)
		if sin(_gait_phi(prefix, u)) <= 0.0:
			out.append(prefix)
	return out


func planted_count() -> int:
	return _stance_prefixes().size()


func follow_point() -> Vector3:
	# In the air, follow the fruit. On the ledge, ignore foot-bounce so the
	# camera does not shake with the gait. After impact, follow the body.
	if _chunked:
		return _pile_center
	if _body_mi and (_dropping_body or _squashing or _splatted):
		var a: AABB = _body_mi.global_transform * _body_mi.get_aabb()
		return Vector3(a.get_center().x, a.get_center().y, _ledge_z)
	if _airborne or _hole_mode != "" or _climb_mode != "":
		return Vector3(global_position.x, global_position.y + 0.22, global_position.z)
	return Vector3(global_position.x, ledge_top_y, _ledge_z)


func _advance_beats(delta: float) -> void:
	_beat_t += delta
	var dur: float = float(_BEAT_DUR[_beat_i])
	if _beat_t >= dur:
		_beat_t = 0.0
		_beat_i = (_beat_i + 1) % _BEAT_SPEED.size()
		print("PACE beat=", _beat_i, " speed=", _BEAT_SPEED[_beat_i], " dur=", _BEAT_DUR[_beat_i])
	_speed_target = float(_BEAT_SPEED[_beat_i])
	var remain := absf((_ledge_max_x if _walk_sign > 0.0 else _ledge_min_x) - global_position.x)
	if _speed_target < 0.05 and remain < 0.70:
		_speed_target = 0.75
	var rate := 10.0 if _speed_target > _speed_mul + 0.05 else 6.5
	_speed_mul = lerpf(_speed_mul, _speed_target, 1.0 - exp(-rate * delta))


func _update_jostle() -> void:
	var drive := _gait_drive()
	var u := fposmod(_gait_t * scurry_hz, 1.0)
	# Down at each plant (twice per cycle). Pitch follows the lead reach.
	_bounce_y = -bounce_amp * 0.5 * (1.0 + cos(u * TAU * 2.0)) * drive
	_jostle_pitch = deg_to_rad(jostle_pitch_deg) * sin(u * TAU) * drive
	_jostle_roll = deg_to_rad(jostle_roll_deg) * sin((u + 0.25) * TAU) * drive


func _apply_heading_and_jostle() -> void:
	rotation = Vector3(_jostle_pitch + _hit_pitch, _heading_yaw, _jostle_roll + _hit_roll)
	global_position.y = ledge_top_y + _bounce_y


func _decay_hit(delta: float) -> void:
	_hit_pitch = lerpf(_hit_pitch, 0.0, 1.0 - exp(-7.0 * delta))
	_hit_roll = lerpf(_hit_roll, 0.0, 1.0 - exp(-7.0 * delta))
	_bump_cool = maxf(0.0, _bump_cool - delta)


func _cue_is_walk() -> bool:
	var act := _cue_act()
	return act == "walk" or act == "drop"


func _pace_on_ledge(delta: float) -> void:
	if _skel == null:
		return
	var cue_spd := _cue_speed()
	if cue_spd < 0.0:
		_advance_beats(delta)
	else:
		_speed_target = cue_spd
		var rate := 10.0 if _speed_target > _speed_mul + 0.05 else 6.5
		_speed_mul = lerpf(_speed_mul, _speed_target, 1.0 - exp(-rate * delta))
	_slide_on_ledge(delta, true)
	if _walk_sign > 0.0 and global_position.x >= _ledge_max_x:
		if _cue_allows_drop():
			_walk_off()
			return
		if _script.is_empty():
			_begin_turn(-1.0)
	elif _walk_sign < 0.0 and global_position.x <= _ledge_min_x:
		if _cue_allows_drop():
			_walk_off()
			return
		if _script.is_empty():
			_begin_turn(1.0)


func capsule_radius() -> float:
	var col := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if col and col.shape is CapsuleShape3D:
		return (col.shape as CapsuleShape3D).radius
	return 0.37


func _slide_on_ledge(delta: float, walking: bool) -> void:
	var walk_vx := 0.0
	if walking:
		walk_vx = _walk_sign * walk_speed * _speed_mul
	_bump_vx *= exp(-5.4 * delta)
	if absf(_bump_vx) < 0.02:
		_bump_vx = 0.0
	var motion := Vector3((walk_vx + _bump_vx) * delta, 0.0, 0.0)
	motion = _clip_against_partner(motion)
	var hit := move_and_collide(motion)
	if hit:
		_on_move_hit(hit)
	if not _airborne:
		global_position.x = clampf(global_position.x, _ledge_min_x, _ledge_max_x)


func _clip_against_partner(motion: Vector3) -> Vector3:
	if _partner == null or not is_instance_valid(_partner):
		return motion
	var min_sep := capsule_radius() + _partner.capsule_radius() + safe_margin
	var dx := _partner.global_position.x - global_position.x
	var away := -signf(dx)
	if away == 0.0:
		away = -_walk_sign
	if absf(dx) < min_sep:
		global_position.x += away * (min_sep - absf(dx) + 0.01)
		_register_bump(_partner)
		if signf(motion.x) != away and absf(motion.x) > 0.0:
			motion.x = 0.0
		return motion
	var next_dx := _partner.global_position.x - (global_position.x + motion.x)
	if absf(next_dx) < min_sep and signf(motion.x) == signf(dx):
		var allowed := absf(dx) - min_sep
		motion.x = signf(dx) * maxf(0.0, allowed)
		_register_bump(_partner)
	return motion


func _register_bump(other: CrabbyApple3D) -> void:
	if other == null:
		return
	var impact := absf(_walk_sign * walk_speed * _speed_mul) + absf(other._walk_sign * other.walk_speed * other._speed_mul)
	_apply_bump(other, signf(global_position.x - other.global_position.x), impact)
	other._apply_bump(self, signf(other.global_position.x - global_position.x), impact)


func _apply_bump(other: CrabbyApple3D, away: float, impact: float) -> void:
	if _bump_cool > 0.0:
		return
	if away == 0.0:
		away = -_walk_sign
	_bump_cool = 0.32
	_bump_vx += away * (bump_push + bump_impact * impact)
	_bump_vx = clampf(_bump_vx, -3.2, 3.2)
	_hit_pitch = -0.28 * away
	_hit_roll = 0.20 * away
	_bumped = true
	bump_count += 1
	last_bump_impact = impact
	print("BUMP ", name, " vs ", other.name, " x=", snappedf(global_position.x, 0.01),
			" sep=", snappedf(absf(global_position.x - other.global_position.x), 0.02),
			" impact=", snappedf(impact, 0.02), " push=", snappedf(_bump_vx, 0.02))


func _on_move_hit(hit: KinematicCollision3D) -> void:
	var other := hit.get_collider() as CrabbyApple3D
	if other == null:
		return
	_register_bump(other)
	var n := hit.get_normal()
	var leftover := hit.get_remainder().slide(n)
	if leftover.length_squared() > 1e-8:
		move_and_collide(leftover)


func _walk_off() -> void:
	_airborne = true
	_turning = false
	_settling = false
	_flail_t = 0.0
	_vel_y = 0.08
	_air_vel_x = _walk_sign * walk_speed * maxf(_speed_mul, 0.45)
	_speed_mul = 0.0
	_speed_target = 0.0
	ledge_top_y = _lower_y
	_ledge_min_x = _lower_min_x
	_ledge_max_x = _lower_max_x
	print("WALK OFF x=", snappedf(global_position.x, 0.001), " vx=", snappedf(_air_vel_x, 0.01),
			" floor_y=", ledge_top_y)


func _begin_turn(new_sign: float) -> void:
	if _turning:
		return
	_turning = true
	_turn_t = 0.0
	_walk_sign = new_sign
	_yaw_from = _heading_yaw
	_yaw_to = _yaw_for(new_sign)
	_speed_target = 0.0


func _step_turn(delta: float) -> void:
	_turn_t += delta
	_speed_mul = lerpf(_speed_mul, 0.0, 1.0 - exp(-8.0 * delta))
	var u := clampf(_turn_t / maxf(turn_seconds, 0.05), 0.0, 1.0)
	u = u * u * (3.0 - 2.0 * u)
	_heading_yaw = lerp_angle(_yaw_from, _yaw_to, u)
	if u >= 1.0:
		_turning = false
		_heading_yaw = _yaw_to
		_beat_t = 0.0
		_beat_i = 0
		_speed_target = float(_BEAT_SPEED[0])


func pose_flail(t: float) -> void:
	# Same kick on every leg: hip reach+lift, knee pump, ankle flick.
	# Phases and rates differ so they do not march in lockstep.
	if _skel == null:
		return
	for prefix in _ALL_LEGS:
		var phase: float = float(_flail_phase.get(prefix, 0.0))
		var hz_mul: float = float(_flail_hz_mul.get(prefix, 1.0))
		var phi := (t * flail_hz * hz_mul + phase) * TAU
		var reach := deg_to_rad(flail_reach_deg) * sin(phi)
		var lift := deg_to_rad(flail_lift_deg) * cos(phi)
		var knee := deg_to_rad(flail_knee_deg) * (0.48 + 0.52 * sin(phi + 0.85))
		var ank := deg_to_rad(flail_ankle_deg) * sin(phi + 0.45)
		var hip_n := "%s_hip" % prefix
		var kn_n := "%s_knee" % prefix
		var an_n := "%s_ankle" % prefix
		if not _leg_idx.has(hip_n):
			continue
		var hip_i: int = _leg_idx[hip_n]
		var kn_i: int = _leg_idx[kn_n]
		var an_i: int = _leg_idx[an_n]
		var extra_hip := Quaternion(Vector3.RIGHT, reach) * Quaternion(Vector3.FORWARD, lift)
		_skel.set_bone_pose_rotation(hip_i, _leg_rest[hip_n] * extra_hip)
		_skel.set_bone_pose_rotation(kn_i, _leg_rest[kn_n] * Quaternion(Vector3.RIGHT, knee))
		_skel.set_bone_pose_rotation(an_i, _leg_rest[an_n] * Quaternion(Vector3.RIGHT, -ank))


func _fall_in_air(delta: float) -> void:
	_vel_y -= gravity * delta
	global_position.y += _vel_y * delta
	global_position.x += _air_vel_x * delta
	_air_vel_x *= maxf(0.0, 1.0 - 0.45 * delta)
	_flail_t += delta
	var dive := clampf(-_vel_y / 9.5, 0.0, 1.0)
	rotation = Vector3(deg_to_rad(10.0) * dive, _heading_yaw, 0.0)
	if global_position.y <= ledge_top_y:
		_land()


func _land() -> void:
	_airborne = false
	_vel_y = 0.0
	_speed_mul = 0.0
	_speed_target = 0.0
	_air_vel_x = 0.0
	global_position.y = ledge_top_y
	_bounce_y = 0.0
	_jostle_pitch = 0.0
	_jostle_roll = 0.0
	rotation = Vector3(0.0, _heading_yaw, 0.0)
	print("LAND y=", global_position.y, " x=", snappedf(global_position.x, 0.001),
			" after t=", snappedf(_t, 0.01))
	if splat_on_land:
		_begin_splat()
	else:
		_settling = true
		_settle_t = 0.0


func _begin_splat() -> void:
	_splatting = true
	_dropping_body = true
	_squashing = false
	_splatted = false
	_chunked = false
	_absorbing = false
	_pile_t = 0.0
	_absorb_t = 0.0
	_drop_vel = 0.35
	_squash_t = 0.0
	_jaw_splat = 0.55
	_snap_broken_bones()
	_skel.force_update_all_bone_transforms()
	_detach_legs()
	print("BREAK legs=", _debris.size())


func _snap_broken_bones() -> void:
	# Awkward collapse: hips splay, knees fold too far, ankles twist.
	var snaps := {
		"FL": Vector4(1.22, 0.92, 1.70, -0.85),
		"FR": Vector4(-0.88, 1.12, 1.42, 0.95),
		"BL": Vector4(0.74, -1.08, 1.88, -0.42),
		"BR": Vector4(-1.18, -0.78, 1.28, 0.72),
	}
	for prefix in _ALL_LEGS:
		if not snaps.has(prefix):
			continue
		var v: Vector4 = snaps[prefix]
		var hip_n := "%s_hip" % prefix
		var kn_n := "%s_knee" % prefix
		var an_n := "%s_ankle" % prefix
		if not _leg_idx.has(hip_n):
			continue
		var hip_i: int = _leg_idx[hip_n]
		var kn_i: int = _leg_idx[kn_n]
		var an_i: int = _leg_idx[an_n]
		var extra_hip := Quaternion(Vector3.RIGHT, v.x) * Quaternion(Vector3.FORWARD, v.y)
		_skel.set_bone_pose_rotation(hip_i, _leg_rest[hip_n] * extra_hip)
		_skel.set_bone_pose_rotation(kn_i, _leg_rest[kn_n] * Quaternion(Vector3.RIGHT, v.z))
		_skel.set_bone_pose_rotation(an_i, _leg_rest[an_n] * Quaternion(Vector3.RIGHT, v.w))


func _find_leg_mi(prefix: String) -> MeshInstance3D:
	return find_child("Leg_%s" % prefix, true, false) as MeshInstance3D


func _show_skinned_legs(show: bool) -> void:
	for prefix in _ALL_LEGS:
		var mi := _find_leg_mi(prefix)
		if mi:
			mi.visible = show


func _reset_visual() -> void:
	if _visual == null:
		return
	_visual.visible = true
	_visual.scale = Vector3.ONE
	_visual.position.y = 0.0


func _clear_debris() -> void:
	for d in _debris:
		var n: Node = d.get("node")
		if n and is_instance_valid(n):
			n.queue_free()
	_debris.clear()
	for n in _fx:
		if n and is_instance_valid(n):
			n.queue_free()
	_fx.clear()


func _detach_legs() -> void:
	var garden := get_parent()
	if garden == null or _skel == null:
		return
	for prefix in _ALL_LEGS:
		var mi := _find_leg_mi(prefix)
		if mi == null:
			continue
		var com := (_joint_world(prefix, "hip") + _joint_world(prefix, "knee") + _ankle_world(prefix)) / 3.0
		var pack: Skeleton3D = _skel.duplicate() as Skeleton3D
		if pack == null:
			continue
		pack.name = "LooseSkel_%s" % prefix
		garden.add_child(pack)
		pack.global_transform = _skel.global_transform
		for i in _skel.get_bone_count():
			pack.set_bone_pose_rotation(i, _skel.get_bone_pose_rotation(i))
			pack.set_bone_pose_position(i, _skel.get_bone_pose_position(i))
			pack.set_bone_pose_scale(i, _skel.get_bone_pose_scale(i))
		pack.force_update_all_bone_transforms()
		var keep := "Leg_%s" % prefix
		var kids: Array = pack.get_children()
		for c in kids:
			if str(c.name) != keep:
				pack.remove_child(c)
				c.free()
		var kept := pack.get_node_or_null(keep) as MeshInstance3D
		if kept:
			kept.skeleton = NodePath("..")
			kept.visible = true
		var holder := Node3D.new()
		holder.name = "LooseLeg_%s" % prefix
		garden.add_child(holder)
		holder.global_position = com
		pack.reparent(holder, true)
		var lowest := minf(minf(_joint_world(prefix, "hip").y, _joint_world(prefix, "knee").y), _ankle_world(prefix).y)
		var radius := clampf(com.y - lowest + 0.04, 0.06, 0.18)
		var out := com - global_position
		out.y = 0.0
		if out.length_squared() < 1e-6:
			out = Vector3(1.0, 0.0, 0.0)
		out = out.normalized()
		var phase: float = float(_flail_phase.get(prefix, 0.3))
		var d := {
			"node": holder,
			"vel": out * (0.95 + 1.05 * phase) + Vector3(0.0, 1.45 + 0.75 * phase, 0.0),
			"omega": Vector3(5.5 + 6.0 * phase, -8.0 + 16.0 * phase, 3.0 - 9.0 * phase),
			"radius": radius,
		}
		_debris.append(d)
		mi.visible = false


func _on_ledge_xz(p: Vector3) -> bool:
	return p.x >= _ledge_min_x - 0.55 and p.x <= _ledge_max_x + 0.55 and absf(p.z - _ledge_z) < 0.72


func _step_debris(delta: float) -> void:
	if _absorbing:
		_step_absorb(delta)
		return
	for d in _debris:
		var node: Node3D = d["node"]
		if node == null or not is_instance_valid(node):
			continue
		var vel: Vector3 = d["vel"]
		var omega: Vector3 = d["omega"]
		var radius: float = d["radius"]
		vel.y -= gravity * delta
		vel.x *= maxf(0.0, 1.0 - 1.6 * delta)
		vel.z *= maxf(0.0, 1.0 - 1.6 * delta)
		node.global_position += vel * delta
		var q := Quaternion(Vector3.RIGHT, omega.x * delta) * Quaternion(Vector3.UP, omega.y * delta) * Quaternion(Vector3.FORWARD, omega.z * delta)
		node.quaternion = q * node.quaternion
		var p: Vector3 = node.global_position
		var kind := str(d.get("kind", "chunk"))
		if _on_ledge_xz(p):
			var z_lim := 0.50
			if absf(p.z - _ledge_z) > z_lim:
				p.z = clampf(p.z, _ledge_z - z_lim, _ledge_z + z_lim)
				vel.z *= -0.22
			var floor_y := ledge_top_y + radius
			if p.y < floor_y:
				p.y = floor_y
				if vel.y < 0.0:
					vel.y *= -0.18 if kind == "juice" else -0.22
					vel.x *= 0.48
					vel.z *= 0.48
					omega *= 0.38
				if absf(vel.y) < 0.35:
					vel.y = 0.0
					omega *= 0.5
				if kind == "juice":
					var puddle: float = float(d.get("puddle_xz", 2.4))
					node.scale = Vector3(puddle, 0.14, puddle)
					node.quaternion = Quaternion.IDENTITY
					omega = Vector3.ZERO
					radius = 0.012
					d["radius"] = radius
			node.global_position = p
		elif p.y < -6.0:
			vel = Vector3.ZERO
			omega = Vector3.ZERO
		d["vel"] = vel
		d["omega"] = omega
	if _chunked:
		_pile_t += delta
		if _pile_t >= pile_hold_s:
			_begin_absorb()


func _mesh_instances_under(n: Node) -> Array:
	var out: Array = []
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		out.append_array(_mesh_instances_under(c))
	return out


func _prep_fade_mat(node: Node) -> void:
	for mi_n in _mesh_instances_under(node):
		var mi: MeshInstance3D = mi_n
		var src: Material = mi.material_override
		if src == null:
			src = mi.get_active_material(0)
		if src == null:
			continue
		var dup: Material = src.duplicate()
		if dup is StandardMaterial3D:
			var sm: StandardMaterial3D = dup
			sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			var col := sm.albedo_color
			sm.albedo_color = Color(col.r, col.g, col.b, col.a)
		mi.material_override = dup


func _fade_mat(node: Node, alpha: float) -> void:
	for mi_n in _mesh_instances_under(node):
		var mi: MeshInstance3D = mi_n
		var mat := mi.material_override
		if mat is StandardMaterial3D:
			var sm: StandardMaterial3D = mat
			var col := sm.albedo_color
			sm.albedo_color = Color(col.r, col.g, col.b, alpha)


func _begin_absorb() -> void:
	if _absorbing:
		return
	_absorbing = true
	_absorb_t = 0.0
	print("ABSORB start debris=", _debris.size())
	for d in _debris:
		var node: Node3D = d.get("node")
		if node == null or not is_instance_valid(node):
			continue
		d["rest_pos"] = node.global_position
		d["rest_scale"] = node.scale
		d["vel"] = Vector3.ZERO
		d["omega"] = Vector3.ZERO
		_prep_fade_mat(node)
	for n in _fx:
		if n is MeshInstance3D and str(n.name) == "JuiceStain":
			_prep_fade_mat(n)


func _step_absorb(delta: float) -> void:
	_absorb_t += delta
	var u := clampf(_absorb_t / maxf(absorb_s, 0.05), 0.0, 1.0)
	u = u * u * (3.0 - 2.0 * u)
	for d in _debris:
		var node: Node3D = d.get("node")
		if node == null or not is_instance_valid(node):
			continue
		var rest_pos: Vector3 = d.get("rest_pos", node.global_position)
		var rest_scl: Vector3 = d.get("rest_scale", node.scale)
		var kind := str(d.get("kind", "chunk"))
		var sink := ledge_top_y + 0.006
		var p := rest_pos
		p.y = lerpf(rest_pos.y, sink, u)
		node.global_position = p
		var flat := Vector3(rest_scl.x * (1.0 + 0.55 * u), rest_scl.y * (1.0 - 0.88 * u), rest_scl.z * (1.0 + 0.55 * u))
		if kind == "juice":
			flat = Vector3(rest_scl.x * (1.0 + 0.35 * u), rest_scl.y * (1.0 - 0.55 * u), rest_scl.z * (1.0 + 0.35 * u))
		node.scale = flat
		var alpha := lerpf(1.0, 0.0, u)
		if kind == "juice":
			alpha = lerpf(0.82, 0.0, u)
		_fade_mat(node, alpha)
	for n in _fx:
		if n is MeshInstance3D and str(n.name) == "JuiceStain":
			var stain: MeshInstance3D = n
			stain.scale = Vector3(1.0 + 0.28 * u, 1.0, 1.0 + 0.28 * u)
			_fade_mat(stain, lerpf(0.55, 0.16, u))
	if u >= 1.0 and _absorb_t - delta < absorb_s:
		print("ABSORB done")


func _skin_mat() -> Material:
	if _body_mi:
		var m: Material = _body_mi.get_active_material(0)
		if m:
			return m
	var fb := StandardMaterial3D.new()
	fb.albedo_color = Color(0.55, 0.05, 0.04)
	fb.roughness = 0.42
	return fb


func _make_flesh_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.90, 0.68, 0.48)
	m.roughness = 0.55
	m.metallic = 0.0
	return m


func _make_juice_mat(alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.62, 0.03, 0.08, alpha)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.18
	m.metallic = 0.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _garden() -> Node:
	return get_parent()


func _add_blob(name: String, mat: Material, pos: Vector3, scl: Vector3, vel: Vector3, omega: Vector3, kind: String, puddle_xz: float = 1.0) -> void:
	var garden := _garden()
	if garden == null:
		return
	var holder := Node3D.new()
	holder.name = name
	garden.add_child(holder)
	holder.global_position = pos
	holder.scale = scl
	holder.quaternion = Quaternion(Vector3.UP, pos.x * 4.1 + pos.z * 1.7) * Quaternion(Vector3.RIGHT, pos.z * 3.3)
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 14
	sm.rings = 8
	mi.mesh = sm
	mi.material_override = mat
	holder.add_child(mi)
	var radius := 0.5 * scl.y
	_debris.append({
		"node": holder,
		"vel": vel,
		"omega": omega,
		"radius": radius,
		"kind": kind,
		"puddle_xz": puddle_xz,
	})


func _mi_world_center(mi: MeshInstance3D) -> Vector3:
	var a: AABB = mi.global_transform * mi.get_aabb()
	return a.get_center()


func _burst_pile() -> void:
	_chunked = true
	var center := global_position
	if _body_mi:
		var a: AABB = _body_mi.global_transform * _body_mi.get_aabb()
		center = a.get_center()
	center.y = ledge_top_y + 0.10
	_pile_center = Vector3(center.x, ledge_top_y + 0.08, _ledge_z)
	_spawn_eyes(center)
	_spawn_chunks(center)
	_spawn_juice(center)
	_gather_legs(center)
	if _visual:
		_visual.visible = false
	print("PILE chunks+eyes spawned at ", _pile_center, " debris=", _debris.size())


func _spawn_eyes(center: Vector3) -> void:
	var eye_l := find_child("Eye_L", true, false) as MeshInstance3D
	var eye_r := find_child("Eye_R", true, false) as MeshInstance3D
	var pos_l := center + Vector3(-0.16, 0.14, -0.10)
	var pos_r := center + Vector3(0.18, 0.16, -0.06)
	if eye_l:
		pos_l = _mi_world_center(eye_l)
	if eye_r:
		pos_r = _mi_world_center(eye_r)
	pos_l.y = maxf(pos_l.y, ledge_top_y + 0.08)
	pos_r.y = maxf(pos_r.y, ledge_top_y + 0.08)
	var eye_scl := Vector3(0.162, 0.152, 0.146)
	_add_blob("PileEye_L", _eye_mat, pos_l, eye_scl,
			Vector3(-0.55, 1.35, -0.22), Vector3(2.4, 6.5, -3.1), "eye")
	_add_blob("PileEye_R", _eye_mat, pos_r, eye_scl,
			Vector3(0.62, 1.48, 0.18), Vector3(-3.2, -5.8, 2.6), "eye")


func _spawn_chunks(center: Vector3) -> void:
	var skin := _skin_mat()
	# 6 chunks: three skin, three flesh. Uneven so they read as torn pieces.
	var specs := [
		{"n": "ChunkSkin_0", "skin": true, "off": Vector3(0.20, 0.12, 0.08), "scl": Vector3(0.28, 0.13, 0.20), "vel": Vector3(0.85, 1.55, 0.22)},
		{"n": "ChunkSkin_1", "skin": true, "off": Vector3(-0.22, 0.11, -0.10), "scl": Vector3(0.24, 0.11, 0.18), "vel": Vector3(-0.92, 1.40, -0.30)},
		{"n": "ChunkSkin_2", "skin": true, "off": Vector3(0.04, 0.14, 0.22), "scl": Vector3(0.20, 0.10, 0.26), "vel": Vector3(0.18, 1.72, 0.70)},
		{"n": "ChunkFlesh_0", "skin": false, "off": Vector3(-0.08, 0.13, 0.16), "scl": Vector3(0.22, 0.12, 0.16), "vel": Vector3(-0.40, 1.60, 0.48)},
		{"n": "ChunkFlesh_1", "skin": false, "off": Vector3(0.16, 0.12, -0.18), "scl": Vector3(0.18, 0.10, 0.22), "vel": Vector3(0.70, 1.38, -0.55)},
		{"n": "ChunkFlesh_2", "skin": false, "off": Vector3(-0.18, 0.15, 0.02), "scl": Vector3(0.16, 0.14, 0.14), "vel": Vector3(-0.78, 1.82, 0.08)},
	]
	for s in specs:
		var mat: Material = skin if bool(s["skin"]) else _flesh_mat
		var off: Vector3 = s["off"]
		var scl: Vector3 = s["scl"]
		var vel: Vector3 = s["vel"]
		var omega := Vector3(5.0 + off.z * 8.0, -7.0 + off.x * 10.0, 4.0 - off.y * 6.0)
		_add_blob(str(s["n"]), mat, center + off, scl, vel, omega, "chunk")


func _spawn_juice(center: Vector3) -> void:
	var garden := _garden()
	if garden == null:
		return
	var stain := MeshInstance3D.new()
	stain.name = "JuiceStain"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.34
	cyl.bottom_radius = 0.40
	cyl.height = 0.014
	cyl.radial_segments = 18
	stain.mesh = cyl
	stain.material_override = _stain_mat
	garden.add_child(stain)
	stain.global_position = Vector3(center.x, ledge_top_y + 0.008, center.z)
	_fx.append(stain)
	var drops := [
		Vector3(0.12, 0.22, 0.06),
		Vector3(-0.14, 0.24, -0.08),
		Vector3(0.02, 0.28, 0.14),
		Vector3(0.18, 0.20, -0.12),
		Vector3(-0.08, 0.26, 0.10),
		Vector3(0.06, 0.18, -0.16),
	]
	var i := 0
	for off in drops:
		var vel := Vector3(off.x * 6.5, 2.4 + off.y * 4.0, off.z * 6.5)
		_add_blob("Juice_%d" % i, _juice_mat, center + off, Vector3(0.08, 0.06, 0.08),
				vel, Vector3(8.0, -10.0 + float(i) * 3.0, 5.0), "juice", 0.22 + 0.03 * float(i))
		i += 1
	var parts := GPUParticles3D.new()
	parts.name = "JuiceBurst"
	parts.amount = 42
	parts.lifetime = 0.48
	parts.one_shot = true
	parts.explosiveness = 1.0
	parts.visibility_aabb = AABB(Vector3(-1.5, -0.4, -1.5), Vector3(3.0, 2.2, 3.0))
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 78.0
	pm.initial_velocity_min = 1.6
	pm.initial_velocity_max = 4.4
	pm.gravity = Vector3(0.0, -14.0, 0.0)
	pm.scale_min = 0.35
	pm.scale_max = 1.15
	pm.color = Color(0.70, 0.04, 0.09)
	parts.process_material = pm
	var draw := SphereMesh.new()
	draw.radius = 0.038
	draw.height = 0.076
	draw.radial_segments = 8
	draw.rings = 4
	draw.material = _juice_mat
	parts.draw_pass_1 = draw
	garden.add_child(parts)
	parts.global_position = center + Vector3(0.0, 0.08, 0.0)
	parts.emitting = true
	_fx.append(parts)


func _gather_legs(center: Vector3) -> void:
	for d in _debris:
		var node: Node3D = d.get("node")
		if node == null or not str(node.name).begins_with("LooseLeg"):
			continue
		var to := center - node.global_position
		to.y = 0.0
		var pull := to * 1.15
		pull.y = 0.55
		var vel: Vector3 = d["vel"]
		d["vel"] = vel * 0.45 + pull


func _drop_body(delta: float) -> void:
	if _visual == null:
		_dropping_body = false
		_squashing = true
		return
	_drop_vel -= gravity * delta
	_visual.position.y += _drop_vel * delta
	var target := -_body_bottom_local
	if _visual.position.y <= target:
		_visual.position.y = target
		_drop_vel = 0.0
		_dropping_body = false
		_squashing = true
		_squash_t = 0.0
		print("SPLAT body hit y=", snappedf(_visual.position.y, 0.003))


func _step_squash(delta: float) -> void:
	if _visual == null:
		_squashing = false
		_splatted = true
		_splatting = false
		if not _chunked:
			_burst_pile()
		return
	_squash_t += delta
	var u := clampf(_squash_t / maxf(squash_s, 0.05), 0.0, 1.0)
	u = u * u * (3.0 - 2.0 * u)
	var sy := lerpf(1.0, squash_y, u)
	var sx := lerpf(1.0, squash_xz * 1.08, u)
	var sz := lerpf(1.0, squash_xz * 0.90, u)
	_visual.scale = Vector3(sx, sy, sz)
	_visual.position.y = -_body_bottom_local * sy
	_jaw_splat = lerpf(_jaw_splat, 1.0, 1.0 - exp(-14.0 * delta))
	if u < 1.0:
		return
	if _squash_t - delta < squash_s:
		print("PANCAKE hold s=", pancake_hold_s)
	if not _chunked and _squash_t >= squash_s + pancake_hold_s:
		_burst_pile()
		_squashing = false
		_splatted = true
		_splatting = false
		print("SPLAT done scale=", _visual.scale, " chunked=", _chunked)


func _step_settle(delta: float) -> void:
	_settle_t += delta
	_speed_mul = 0.0
	_jostle_pitch = 0.0
	_jostle_roll = 0.0
	_bounce_y = 0.0
	rotation = Vector3(0.0, _heading_yaw, 0.0)
	global_position.y = ledge_top_y
	if _settle_t >= land_settle_s:
		_settling = false
		_beat_i = 0
		_beat_t = 0.0
		_speed_target = float(_BEAT_SPEED[0])
		_gait_t = 0.0
		print("WALK after land")


func _face_forward(delta: float) -> void:
	_heading_yaw = lerp_angle(_heading_yaw, 0.0, 1.0 - exp(-7.0 * delta))


func _pose_dangle(t: float) -> void:
	# Legs hang through the hole and kick below the floor. Body stays apple-shaped.
	if _skel == null:
		return
	for prefix in _ALL_LEGS:
		var rest: Vector3 = _rest_ank_char[prefix]
		var phase: float = float(_flail_phase.get(prefix, 0.0))
		var phi := (t * 2.35 + phase) * TAU
		var target_local := Vector3(rest.x * 0.12, rest.y - 0.18 + 0.05 * sin(phi), rest.z * 0.12 - 0.14)
		target_local.x += 0.028 * cos(phi * 1.15)
		target_local.z += 0.04 * sin(phi * 0.92)
		_ik_leg(prefix, to_global(target_local))


func _step_hole(delta: float) -> void:
	_hole_t += delta
	_flail_t += delta
	if _visual:
		_visual.scale = Vector3.ONE
	var chomp := chomp_hz * (1.85 if _hole_mode != "escape" else 1.45)
	set_jaw_closed(0.5 * (1.0 - cos(_t * TAU * chomp)))
	if _hole_mode == "drop_in":
		_step_drop_in(delta)
	elif _hole_mode == "stuck":
		_step_stuck(delta)
	elif _hole_mode == "escape":
		_step_escape(delta)
	elif _hole_mode == "smash":
		_step_smash(delta)


func _step_drop_in(delta: float) -> void:
	global_position.z = lerpf(global_position.z, _hole_center.z, 1.0 - exp(-4.5 * delta))
	var t0 := trip_s
	var t1 := t0 + recover_s
	var t2 := t1 + slip_s
	if _hole_t < t0:
		_step_trip(delta, clampf(_hole_t / maxf(t0, 0.05), 0.0, 1.0))
	elif _hole_t < t1:
		_step_recover(delta, clampf((_hole_t - t0) / maxf(recover_s, 0.05), 0.0, 1.0))
	elif _hole_t < t2:
		_step_slip(delta, clampf((_hole_t - t1) / maxf(slip_s, 0.05), 0.0, 1.0))
	else:
		_step_sink(delta)


func _ease(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


func _trip_roll(fwd_deg: float) -> float:
	# Negative Z when walking +X drops the leading (+X) side into the hole.
	return -_trip_sign * deg_to_rad(fwd_deg)


func _set_drop_phase(phase: String) -> void:
	if _drop_phase == phase:
		return
	_drop_phase = phase
	print("HOLE ", phase, " x=", snappedf(global_position.x, 0.02), " y=", snappedf(global_position.y, 0.02),
			" pitch_z=", snappedf(rad_to_deg(rotation.z), 0.1))


func _step_trip(delta: float, u: float) -> void:
	_set_drop_phase("trip")
	var e := _ease(u)
	# Foot catches the lip; body pitches forward, still carrying walk speed.
	_trip_vx = lerpf(_trip_vx, _trip_sign * 0.22, 1.0 - exp(-5.5 * delta))
	global_position.x += _trip_vx * delta
	global_position.y = _hole_surface_y - 0.045 * e
	rotation = Vector3(deg_to_rad(7.0) * e, _heading_yaw, _trip_roll(22.0 * e))
	_speed_mul = 0.85
	_pose_trip(_flail_t, e)


func _step_recover(delta: float, u: float) -> void:
	_set_drop_phase("recover")
	var e := _ease(u)
	# Lean back, try to sit on the trailing legs. Momentum barely reverses.
	_trip_vx = lerpf(_trip_vx, -_trip_sign * 0.10, 1.0 - exp(-6.0 * delta))
	global_position.x += _trip_vx * delta
	global_position.y = _hole_surface_y - lerpf(0.045, -0.016, e)
	var fwd := lerpf(22.0, -16.0, e)
	rotation = Vector3(deg_to_rad(lerpf(7.0, -9.0, e)), _heading_yaw, _trip_roll(fwd))
	_speed_mul = 0.40
	_pose_recover(_flail_t, e)


func _step_slip(delta: float, u: float) -> void:
	_set_drop_phase("slip")
	var e := _ease(u)
	# Recovery loses. Forward carry dumps the body over the rim; no hop.
	_trip_vx = lerpf(_trip_vx, _trip_sign * 0.85, 1.0 - exp(-4.2 * delta))
	global_position.x += _trip_vx * delta
	global_position.x = lerpf(global_position.x, _hole_center.x, 0.18 * e)
	_vel_y -= gravity * 0.55 * e * delta
	global_position.y += _vel_y * delta
	var floor_y := _hole_surface_y - 0.04 - 0.38 * e * e
	if global_position.y > floor_y:
		global_position.y = floor_y
	var fwd := lerpf(-16.0, 24.0, e)
	_heading_yaw = lerp_angle(_heading_yaw, 0.0, 1.0 - exp(-3.2 * delta))
	rotation = Vector3(deg_to_rad(lerpf(-9.0, 10.0, e)), _heading_yaw, _trip_roll(fwd))
	_speed_mul = 0.0
	if e < 0.42:
		_pose_recover(_flail_t, 1.0 - e)
	else:
		_pose_dangle(_flail_t)


func _step_sink(delta: float) -> void:
	_set_drop_phase("sink")
	_face_forward(delta)
	global_position.x = lerpf(global_position.x, _hole_center.x, 1.0 - exp(-6.5 * delta))
	global_position.z = lerpf(global_position.z, _hole_center.z, 1.0 - exp(-6.0 * delta))
	_vel_y -= gravity * 0.90 * delta
	global_position.y += _vel_y * delta
	var span := maxf(_hole_surface_y - _stuck_y, 0.05)
	var u := clampf((_hole_surface_y - global_position.y) / span, 0.0, 1.0)
	rotation = Vector3(deg_to_rad(4.0) * (1.0 - u), _heading_yaw, _trip_roll(22.0 * (1.0 - u)))
	_pose_dangle(_flail_t)
	if global_position.y <= _stuck_y:
		global_position.y = _stuck_y
		global_position.x = _hole_center.x
		global_position.z = _hole_center.z
		_vel_y = 0.0
		_drop_phase = "stuck"
		_hole_mode = "stuck"
		_hole_t = 0.0
		print("HOLE stuck y=", snappedf(global_position.y, 0.01), " body_bottom=",
				snappedf(global_position.y + _body_bottom_local, 0.01))


func _lead_leg(prefix: String) -> bool:
	var rest: Vector3 = _rest_ank_char[prefix]
	return rest.x * _trip_sign > 0.0


func _pose_trip(t: float, u: float) -> void:
	if _skel == null:
		return
	var rim_x := _hole_center.x - _trip_sign * 0.40
	for prefix in _ALL_LEGS:
		var rest: Vector3 = _heading_to_global(_rest_ank_char[prefix])
		var target: Vector3
		if _lead_leg(prefix):
			target = Vector3(lerpf(rest.x, rim_x, 0.55 + 0.28 * u), rest.y - 0.02 * u, rest.z)
		else:
			var phi := (t * 3.4 + float(_flail_phase.get(prefix, 0.0))) * TAU
			target = rest + Vector3(-_trip_sign * 0.05 * u, 0.03 + 0.05 * absf(sin(phi)), 0.025 * sin(phi))
		_ik_leg(prefix, target)


func _pose_recover(t: float, u: float) -> void:
	if _skel == null:
		return
	var rim_x := _hole_center.x - _trip_sign * 0.40
	for prefix in _ALL_LEGS:
		var rest: Vector3 = _heading_to_global(_rest_ank_char[prefix])
		var phi := (t * 4.1 + float(_flail_phase.get(prefix, 0.0))) * TAU
		var target: Vector3
		if _lead_leg(prefix):
			target = Vector3(lerpf(rest.x, rim_x, 0.40), rest.y + 0.04 * u + 0.03 * absf(sin(phi)), rest.z)
		else:
			target = rest + Vector3(-_trip_sign * 0.07 * u, 0.02 + 0.07 * absf(sin(phi)), 0.03 * cos(phi))
		_ik_leg(prefix, target)


func _step_stuck(_delta: float) -> void:
	_face_forward(_delta)
	var wob := sin(_hole_t * 11.0)
	global_position.x = _hole_center.x + wob * 0.012
	global_position.z = _hole_center.z + cos(_hole_t * 9.0) * 0.010
	global_position.y = _stuck_y + absf(sin(_hole_t * 8.0)) * 0.010
	rotation = Vector3(deg_to_rad(3.5) + sin(_hole_t * 6.5) * 0.03, _heading_yaw, cos(_hole_t * 7.0) * 0.04)
	_pose_dangle(_flail_t)


func _step_escape(_delta: float) -> void:
	var u := escape_u()
	var e := u * u * (3.0 - 2.0 * u)
	var left := 1.0 - e
	_face_forward(_delta)
	global_position.x = _hole_center.x + sin(_hole_t * 10.0) * 0.014 * left
	global_position.z = _hole_center.z + cos(_hole_t * 8.5) * 0.010 * left
	global_position.y = lerpf(_stuck_y, _hole_surface_y, e)
	rotation = Vector3(deg_to_rad(3.5) * left, _heading_yaw, 0.0)
	if e < 0.72:
		_pose_dangle(_flail_t)
	else:
		pose_gait(_gait_t)
		_gait_t += _delta * 0.55
	if u >= 1.0:
		_hole_mode = ""
		if _visual:
			_visual.scale = Vector3.ONE
		global_position = Vector3(_hole_center.x, _hole_surface_y, _hole_center.z)
		_heading_yaw = _yaw_for(_walk_sign)
		rotation = Vector3(0.0, _heading_yaw, 0.0)
		_speed_mul = 0.0
		_speed_target = 0.0
		print("HOLE climbed out")


func _step_smash(delta: float) -> void:
	if _visual:
		_visual.scale = Vector3.ONE
	global_position.x = _hole_center.x
	global_position.z = _hole_center.z
	_vel_y -= gravity * delta
	global_position.y += _vel_y * delta
	var dive := clampf(-_vel_y / 9.5, 0.0, 1.0)
	rotation = Vector3(deg_to_rad(16.0) * dive, _heading_yaw, 0.0)
	if _hole_t < 0.12:
		_pose_dangle(_flail_t)
	else:
		pose_flail(_flail_t)
	if global_position.y <= ledge_top_y:
		_hole_mode = ""
		_land()


func _pose_climb(t: float) -> void:
	if _skel == null:
		return
	var toward := 0.09
	for prefix in _ALL_LEGS:
		var rest: Vector3 = _rest_ank_char[prefix]
		var side := 0.0 if prefix.ends_with("L") else 0.5
		var phi := (t * 1.28 + side) * TAU
		var lift := 0.11 * maxf(0.0, sin(phi))
		var reach := 0.05 * sin(phi)
		var target_local := Vector3(rest.x * 0.85, rest.y + lift + reach, rest.z + toward)
		_ik_leg(prefix, to_global(target_local))


func _set_climb_phase(phase: String) -> void:
	if _climb_mode == phase:
		return
	_climb_mode = phase
	print("CLIMB ", phase, " y=", snappedf(global_position.y, 0.02),
			" x=", snappedf(global_position.x, 0.02), " z=", snappedf(global_position.z, 0.02))


func _step_climb(delta: float) -> void:
	_climb_t += delta
	_heading_yaw = lerp_angle(_heading_yaw, 0.0, 1.0 - exp(-6.0 * delta))
	if _climb_mode == "to_shaft":
		global_position.x = lerpf(global_position.x, _climb_grab.x, 1.0 - exp(-5.5 * delta))
		global_position.z = lerpf(global_position.z, _climb_grab.z, 1.0 - exp(-5.5 * delta))
		global_position.y = ledge_top_y
		rotation = Vector3(deg_to_rad(4.0), _heading_yaw, 0.0)
		_speed_mul = 0.45
		pose_gait(_gait_t)
		_gait_t += delta * 0.8
		if absf(global_position.x - _climb_grab.x) < 0.04 and absf(global_position.z - _climb_grab.z) < 0.04:
			global_position.x = _climb_grab.x
			global_position.z = _climb_grab.z
			_set_climb_phase("climb")
	elif _climb_mode == "climb":
		global_position.x = _climb_grab.x
		global_position.z = _climb_grab.z
		var dir := signf(_climb_dest_y - global_position.y)
		if dir == 0.0:
			dir = 1.0
		global_position.y += dir * climb_speed * delta
		var arrived := (dir > 0.0 and global_position.y >= _climb_dest_y) or (dir < 0.0 and global_position.y <= _climb_dest_y)
		if arrived:
			global_position.y = _climb_dest_y
			_set_climb_phase("to_walk")
		rotation = Vector3(deg_to_rad(9.0), _heading_yaw, 0.0)
		_pose_climb(_climb_t)
	elif _climb_mode == "to_walk":
		global_position.y = _climb_dest_y
		global_position.x = _climb_grab.x
		global_position.z = lerpf(global_position.z, _climb_walk_z, 1.0 - exp(-5.2 * delta))
		rotation = Vector3(0.0, _heading_yaw, 0.0)
		_speed_mul = 0.40
		pose_gait(_gait_t)
		_gait_t += delta * 0.7
		if absf(global_position.z - _climb_walk_z) < 0.035:
			global_position.z = _climb_walk_z
			global_position.y = _climb_dest_y
			ledge_top_y = _climb_dest_y
			_ledge_z = _climb_walk_z
			_climb_mode = ""
			_speed_mul = 0.0
			_heading_yaw = _yaw_for(_walk_sign)
			rotation = Vector3(0.0, _heading_yaw, 0.0)
			print("CLIMB done y=", snappedf(global_position.y, 0.02), " z=", snappedf(global_position.z, 0.02))


func _process(delta: float) -> void:
	if _skel == null or _jaw_idx < 0:
		return
	_t += delta
	if _climb_mode != "":
		var closed := 0.5 * (1.0 - cos(_t * TAU * chomp_hz * 1.15))
		set_jaw_closed(closed)
		_step_climb(delta)
		if _skel:
			_skel.force_update_all_bone_transforms()
		return
	if _hole_mode != "":
		_step_hole(delta)
		if _skel:
			_skel.force_update_all_bone_transforms()
		return
	if _airborne:
		_fall_in_air(delta)
	if _airborne:
		var chomp := chomp_hz * 1.55
		var closed := 0.5 * (1.0 - cos(_t * TAU * chomp))
		set_jaw_closed(closed)
		pose_flail(_flail_t)
	elif _dropping_body or _squashing or _splatted:
		set_jaw_closed(_jaw_splat)
		if _dropping_body:
			_drop_body(delta)
		elif _squashing:
			_step_squash(delta)
		_step_debris(delta)
	elif _settling:
		var closed := 0.5 * (1.0 - cos(_t * TAU * chomp_hz))
		set_jaw_closed(closed)
		_step_settle(delta)
		pose_gait(_gait_t)
		_center_on_ledge()
	else:
		var closed := 0.5 * (1.0 - cos(_t * TAU * chomp_hz))
		set_jaw_closed(closed)
		if pace:
			var act := _cue_act()
			var walking := _cue_is_walk() and not _turning
			if _turning or act == "turn":
				if _turning:
					_step_turn(delta)
				_slide_on_ledge(delta, false)
			elif act == "pause" or act == "stop" or act == "sync" or act == "":
				_speed_target = 0.0
				_speed_mul = lerpf(_speed_mul, 0.0, 1.0 - exp(-8.0 * delta))
				_slide_on_ledge(delta, false)
			elif walking:
				_pace_on_ledge(delta)
			else:
				_slide_on_ledge(delta, false)
			_tick_script(delta)
		if _airborne:
			var chomp_air := chomp_hz * 1.55
			set_jaw_closed(0.5 * (1.0 - cos(_t * TAU * chomp_air)))
			pose_flail(_flail_t)
		else:
			if pace:
				if _speed_mul > 0.05:
					_gait_t += delta * _speed_mul
				_decay_hit(delta)
				_update_jostle()
				_apply_heading_and_jostle()
				_center_on_ledge()
			pose_gait(_gait_t)
	if _skel:
		_skel.force_update_all_bone_transforms()
