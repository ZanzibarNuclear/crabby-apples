class_name CrabbyGarden3D
extends Node3D

# Two hanging-garden terraces. The apple follows a scripted walk on the
# upper ledge (stop-and-go, a few direction changes), then walks off onto
# a second floor below (same bricks, shifted in X). Camera stays in front
# of the face.

const COLUMNS := 10
const APPLE_WIDTH := 1.16
const BODY_HEIGHT := 0.56
const GROUT := 0.024

@export var follow_camera := true
@export var cam_distance := 4.6
@export var cam_height := 1.28
@export var cam_look_y := 0.40
@export var cam_smooth := 5.5
@export var floor_gap := 3.35
@export var floor_shift_cells := 5.0

@onready var _apple: CrabbyApple3D = $CharacterBody3D
@onready var _cam: Camera3D = $Camera3D
@onready var _sun: DirectionalLight3D = $DirectionalLight3D

var _fill: OmniLight3D
var _rim: OmniLight3D
var _cam_origin := Vector3.ZERO
var _cam_face := Vector3(0.0, 0.0, -1.0)
var _cam_pos := Vector3.ZERO
var _cam_ready := false


func _ready() -> void:
	var thickness := BODY_HEIGHT * 0.5
	var width := APPLE_WIDTH
	var cell := APPLE_WIDTH
	var half := cell * float(COLUMNS) * 0.5
	var shift := cell * floor_shift_cells
	_build_terrace("Ledge", Vector3.ZERO, cell, width, thickness, COLUMNS,
			Color(0.62, 0.42, 0.30), Color(0.54, 0.38, 0.28))
	_build_terrace("Floor", Vector3(shift, -floor_gap, 0.0), cell, width, thickness, COLUMNS,
			Color(0.50, 0.36, 0.26), Color(0.44, 0.32, 0.24))
	var margin := 0.70
	var upper_min := -half + margin
	var upper_max := half + 0.06
	var lower_min := shift - half + 0.15
	var lower_max := shift + half - 0.15
	_apple.configure_ledge(upper_min, upper_max, 0.0, 0.0, -1.0)
	_apple.set_drop_end(1.0, -floor_gap, lower_min, lower_max)
	_apple.set_walk_script(_walk_script(upper_min, upper_max))
	_fill = OmniLight3D.new()
	_fill.name = "FaceFill"
	_fill.light_color = Color(1.0, 0.96, 0.90)
	_fill.light_energy = 1.35
	_fill.omni_range = 7.0
	_fill.shadow_enabled = false
	add_child(_fill)
	_rim = OmniLight3D.new()
	_rim.name = "Rim"
	_rim.light_color = Color(0.85, 0.90, 1.0)
	_rim.light_energy = 0.55
	_rim.omni_range = 6.0
	add_child(_rim)
	if _sun:
		_sun.light_energy = 1.25
		_sun.light_color = Color(1.0, 0.97, 0.92)
		_sun.shadow_enabled = true
	if _cam:
		_cam.current = true
		_cam.fov = 40.0
	_frame_face(1.0)


func _walk_script(_upper_min: float, upper_max: float) -> Array:
	# Choreography, not a strategy. Turns happen on purpose, including a
	# feint toward the drop, then the finale walk-off.
	return [
		{"act": "walk", "sign": -1.0, "to": -3.55},
		{"act": "turn", "sign": 1.0},
		{"act": "walk", "sign": 1.0, "to": 2.45},
		{"act": "pause", "dur": 0.58},
		{"act": "turn", "sign": -1.0},
		{"act": "walk", "sign": -1.0, "to": -1.65},
		{"act": "pause", "dur": 0.42},
		{"act": "turn", "sign": 1.0},
		{"act": "drop", "sign": 1.0, "to": upper_max + 1.0},
	]


func _process(delta: float) -> void:
	if not follow_camera or _cam == null or _apple == null:
		return
	_frame_face(delta)


func _frame_face(delta: float = 1.0) -> void:
	var origin: Vector3 = _apple.follow_point()
	var face: Vector3 = _apple.face_dir()
	if face.length_squared() < 1e-6:
		face = Vector3(0, 0, -1)
	face = face.normalized()
	var k := 1.0
	if cam_smooth > 0.0 and delta > 0.0 and delta < 1.0:
		k = 1.0 - exp(-cam_smooth * delta)
	if not _cam_ready:
		_cam_origin = origin
		_cam_face = face
		_cam_ready = true
		k = 1.0
	_cam_origin = _cam_origin.lerp(origin, k)
	_cam_face = _cam_face.lerp(face, k)
	if _cam_face.length_squared() > 1e-6:
		_cam_face = _cam_face.normalized()
	var look_y := cam_look_y
	var dist := cam_distance
	var height := cam_height
	if _apple.is_airborne():
		look_y = cam_look_y - 0.85
		dist = cam_distance + 2.3
		height = cam_height + 0.35
	elif _apple.is_chunked():
		look_y = 0.04
		dist = cam_distance - 0.9
		height = 0.70
	elif _apple.is_splatting() or _apple.is_splatted():
		look_y = 0.12
		dist = cam_distance - 0.35
		height = 0.95
	var look := _cam_origin + Vector3(0.0, look_y, 0.0)
	var desired := _cam_origin + _cam_face * dist + Vector3(0.0, height, 0.0)
	if not _cam_pos.length_squared() > 0.0:
		_cam_pos = desired
	_cam_pos = _cam_pos.lerp(desired, k)
	_cam.global_position = _cam_pos
	_cam.look_at(look, Vector3.UP)
	if _sun:
		var key_from := _cam_origin + _cam_face * 2.8 + Vector3(0.0, 2.5, 0.0) + _apple.global_transform.basis.x * 1.3
		_sun.look_at_from_position(key_from, look, Vector3.UP)
	if _fill:
		_fill.global_position = _cam_origin + _cam_face * 2.1 + Vector3(0.0, 0.85, 0.0)
	if _rim:
		_rim.global_position = _cam_origin - _cam_face * 2.4 + Vector3(0.0, 1.6, 0.0)


func _build_terrace(tname: String, origin: Vector3, cell: float, width: float, thickness: float, columns: int, warm: Color, cool: Color) -> void:
	var root := Node3D.new()
	root.name = tname
	root.position = origin
	add_child(root)
	var brick_len := cell - GROUT
	var half_span := cell * float(columns) * 0.5
	for i in columns:
		var mesh_i := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(brick_len, thickness, width)
		mesh_i.mesh = box
		var mat := StandardMaterial3D.new()
		mat.albedo_color = warm if i % 2 == 0 else cool
		mat.roughness = 0.82
		mat.metallic = 0.0
		mesh_i.set_surface_override_material(0, mat)
		var x := -half_span + cell * (float(i) + 0.5)
		mesh_i.position = Vector3(x, -thickness * 0.5, 0.0)
		root.add_child(mesh_i)
	var fascia := MeshInstance3D.new()
	var fascia_box := BoxMesh.new()
	fascia_box.size = Vector3(cell * float(columns) + 0.04, thickness + 0.02, 0.06)
	fascia.mesh = fascia_box
	var fascia_mat := StandardMaterial3D.new()
	fascia_mat.albedo_color = Color(0.40, 0.28, 0.22)
	fascia_mat.roughness = 0.9
	fascia.set_surface_override_material(0, fascia_mat)
	fascia.position = Vector3(0.0, -thickness * 0.5, width * 0.5 + 0.02)
	root.add_child(fascia)
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(cell * float(columns), thickness, width)
	col.shape = shape
	body.position = Vector3(0.0, -thickness * 0.5, 0.0)
	body.add_child(col)
	root.add_child(body)
	print("TERRACE ", tname, " columns=", columns, " top=", origin,
			" length=", cell * columns, " width=", width, " thickness=", thickness)
