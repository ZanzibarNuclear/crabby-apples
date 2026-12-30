class_name CrabbyApple3D
extends CharacterBody3D

# Jaw chomp demo.
#
# Rest pose is the wide grin. A "skull" bone sits at the apple centre.
# "jaw" is a child of skull; its pivot is behind the mouth at opening height.
# Lower teeth are skinned to jaw, so they travel on an arc around that pivot.
# Closing is extra rotation around the jaw bone's local X (left-right).
#
# Node after import: CharacterBody3D / crabby_apple / CrabbyApple / Skeleton3D.
# Pose the "jaw" bone; do not rotate the Jaw mesh object.
#
# Godot 4 bone pose is absolute (not rest-relative). Compose onto rest.

@export var chomp_degrees := 30.0
@export var chomp_hz := 1.2

var _skel: Skeleton3D
var _jaw_idx := -1
var _jaw_rest := Quaternion.IDENTITY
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


func _process(delta: float) -> void:
	if _skel == null or _jaw_idx < 0:
		return
	_t += delta
	# 0 at rest (wide open), 1 at fully closed. Cosine so t=0 is the grin.
	var closed := 0.5 * (1.0 - cos(_t * TAU * chomp_hz))
	set_jaw_closed(closed)
