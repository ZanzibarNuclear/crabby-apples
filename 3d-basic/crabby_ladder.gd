class_name CrabbyLadder3D
extends Node3D

# Two rails and rungs through a floor hole. The shaft is a bit longer than
# the gap so the rails stick just past the floor above.

@export var rail_span := 0.40
@export var rail_thick := 0.048
@export var rung_spacing := 0.30
@export var rung_thick := 0.032

var bottom_y := 0.0
var top_y := 0.0
var grab_z := 0.0


func setup(world_x: float, world_z: float, bottom: float, top: float) -> void:
	position = Vector3(world_x, 0.0, world_z)
	bottom_y = bottom
	top_y = top
	grab_z = world_z - 0.18
	_build()
	print("LADDER x=", snappedf(world_x, 0.01), " z=", snappedf(world_z, 0.01),
			" y=", snappedf(bottom, 0.02), "..", snappedf(top, 0.02),
			" grab_z=", snappedf(grab_z, 0.02))


func grab_point() -> Vector3:
	return Vector3(global_position.x, 0.0, grab_z)


func shaft_x() -> float:
	return global_position.x


func _build() -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.46, 0.28, 0.14)
	wood.roughness = 0.78
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.32, 0.18, 0.09)
	dark.roughness = 0.86
	var length := top_y - bottom_y
	var mid_y := 0.5 * (top_y + bottom_y)
	for side in [-1.0, 1.0]:
		var rail := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(rail_thick, length, rail_thick)
		rail.mesh = box
		rail.set_surface_override_material(0, wood)
		rail.position = Vector3(side * rail_span * 0.5, mid_y, 0.0)
		add_child(rail)
	var y := bottom_y + 0.14
	var i := 0
	while y <= top_y - 0.08:
		var rung := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(rail_span + 0.04, rung_thick, 0.046)
		rung.mesh = box
		rung.set_surface_override_material(0, dark if i % 2 == 0 else wood)
		rung.position = Vector3(0.0, y, 0.0)
		add_child(rung)
		y += rung_spacing
		i += 1
