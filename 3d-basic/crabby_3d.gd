extends CharacterBody3D

# Jaw chomp demo.
#
# Rest pose is the wide grin. A "skull" bone sits at the apple centre.
# "jaw" is a child of skull; its pivot (bone head) is on the skull. Lower
# teeth are skinned to jaw, so they travel on an arc around that pivot.
# Closing is a rotation around the jaw bone's local X (left-right).
#
# Node after import: CharacterBody3D / crabby_apple / CrabbyApple (Skeleton3D).
# Pose the "jaw" bone; do not rotate the Jaw mesh object.

@export var chomp_degrees := 23.0
@export var chomp_hz := 1.2

var _skel: Skeleton3D
var _jaw_idx := -1
var _t := 0.0


func _ready() -> void:
	_skel = find_child("CrabbyApple", true, false) as Skeleton3D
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
	print("Jaw bone ", _jaw_idx, " at ", _skel.get_path(), " rest=", _skel.get_bone_pose(_jaw_idx))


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


func _process(delta: float) -> void:
	if _skel == null or _jaw_idx < 0:
		return
	_t += delta
	# 0 at rest (wide open), 1 at fully closed, sine so it eases both ways.
	var closed := 0.5 * (1.0 + sin(_t * TAU * chomp_hz))
	# Same axis as Blender: rotation around the jaw bone's local X.
	# Sign matches the build script (computed close angle is typically negative).
	var angle := -deg_to_rad(chomp_degrees) * closed
	_skel.set_bone_pose_rotation(_jaw_idx, Quaternion(Vector3.RIGHT, angle))
