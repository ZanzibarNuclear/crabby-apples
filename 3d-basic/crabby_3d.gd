class_name CrabbyApple3D
extends CharacterBody3D

# Jaw chomp + four-leg crab scurry.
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
# Node after import: CharacterBody3D / crabby_apple / CrabbyApple / Skeleton3D.
# Pose bones; do not rotate the Jaw or Leg mesh objects.
#
# Godot 4 bone pose is absolute (not rest-relative). Compose onto rest.

@export var chomp_degrees := 30.0
@export var chomp_hz := 1.2
@export var scurry_hz := 1.7
@export var scurry_lift_deg := 22.0
@export var scurry_reach_deg := 16.0
@export var scurry_knee_deg := 28.0
@export var scurry_ankle_deg := 12.0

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
	# x = lift, y = reach, z = knee, w = ankle. Stance 0–0.5, swing 0.5–1.
	u = fposmod(u, 1.0)
	var lift_m := deg_to_rad(scurry_lift_deg)
	var reach_m := deg_to_rad(scurry_reach_deg)
	var knee_m := deg_to_rad(scurry_knee_deg)
	var ank_m := deg_to_rad(scurry_ankle_deg)
	if u < 0.5:
		var t := u / 0.5
		return Vector4(0.0, reach_m * (1.0 - 2.0 * t), 0.06 * knee_m, 0.0)
	var t := (u - 0.5) / 0.5
	var swing := sin(t * PI)
	return Vector4(lift_m * swing, reach_m * (2.0 * t - 1.0), knee_m * swing, ank_m * swing)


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


func _process(delta: float) -> void:
	if _skel == null or _jaw_idx < 0:
		return
	_t += delta
	# 0 at rest (wide open), 1 at fully closed. Cosine so t=0 is the grin.
	var closed := 0.5 * (1.0 - cos(_t * TAU * chomp_hz))
	set_jaw_closed(closed)
	pose_scurry(_t)
