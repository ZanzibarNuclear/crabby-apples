class_name CrabbyGarden3D
extends Node3D

# One hanging-garden ledge: ten bricks long, one apple wide.
# The apple paces the walk surface while chew and scurry keep running.

const COLUMNS := 10
const APPLE_WIDTH := 0.96
const BODY_HEIGHT := 0.56
const GROUT := 0.024

@export var follow_camera := true
@export var cam_offset := Vector3(0.0, 2.05, -7.2)
@export var cam_look := Vector3(0.0, 0.32, 0.0)

@onready var _apple: CrabbyApple3D = $CharacterBody3D
@onready var _cam: Camera3D = $Camera3D


func _ready() -> void:
	var thickness := BODY_HEIGHT * 0.5
	var width := APPLE_WIDTH
	var cell := APPLE_WIDTH
	_build_ledge(cell, width, thickness)
	var half := cell * float(COLUMNS) * 0.5
	var margin := 0.62
	_apple.configure_ledge(-half + margin, half - margin, 0.0)
	if _cam:
		_cam.current = true
		_cam.fov = 48.0


func _process(_delta: float) -> void:
	if not follow_camera or _cam == null or _apple == null:
		return
	var target: Vector3 = _apple.global_position
	# Bias toward the terrace centre so the ten bricks stay in frame at the ends.
	var cam_x := lerpf(target.x, 0.0, 0.28)
	_cam.global_position = Vector3(cam_x + cam_offset.x, target.y + cam_offset.y, cam_offset.z)
	_cam.look_at(target + cam_look, Vector3.UP)


func _build_ledge(cell: float, width: float, thickness: float) -> void:
	var root := Node3D.new()
	root.name = "Ledge"
	add_child(root)
	var brick_len := cell - GROUT
	var half_span := cell * float(COLUMNS) * 0.5
	var warm := Color(0.62, 0.42, 0.30)
	var cool := Color(0.54, 0.38, 0.28)
	for i in COLUMNS:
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
	# Front fascia so the slab thickness reads as a hanging terrace.
	var fascia := MeshInstance3D.new()
	var fascia_box := BoxMesh.new()
	fascia_box.size = Vector3(cell * float(COLUMNS) + 0.04, thickness + 0.02, 0.06)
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
	shape.size = Vector3(cell * float(COLUMNS), thickness, width)
	col.shape = shape
	body.position = Vector3(0.0, -thickness * 0.5, 0.0)
	body.add_child(col)
	root.add_child(body)
	print("LEDGE columns=", COLUMNS, " length=", cell * COLUMNS,
			" width=", width, " thickness=", thickness, " top_y=0")
