class_name CrabbyGarden3D
extends Node3D

# Two terraces stacked on the same footprint. A round hole in the upper
# floor lets a ladder through; the rails stick just past the slab. The
# apple walks the camera-side path around the hole, then climbs.
# Camera on the face side (-Z).

const COLUMNS := 10
const APPLE_WIDTH := 1.16
const BODY_HEIGHT := 0.56
const GROUT := 0.024
const TERRACE_Z := 2.20
const WALK_Z := -0.78
const HOLE_Z := 0.06
const HOLE_RADIUS := 0.38

@export var follow_camera := true
@export var cam_distance := 6.35
@export var cam_height := 3.20
@export var cam_look_y := -0.12
@export var cam_smooth := 3.6
@export var hole_brick := 5
@export var floor_gap := 3.35
@export var apple_start_x := -2.35
@export var ladder_overshoot := 0.36

@onready var _apple: CrabbyApple3D = $CharacterBody3D
@onready var _cam: Camera3D = $Camera3D
@onready var _sun: DirectionalLight3D = $DirectionalLight3D

const LadderScript := preload("res://3d-basic/crabby_ladder.gd")

var _ladder: Node3D
var _upper: Node3D
var _lower: Node3D
var _fill: OmniLight3D
var _rim: OmniLight3D
var _cam_origin := Vector3.ZERO
var _cam_pos := Vector3.ZERO
var _cam_ready := false
var _demo := "wait"
var _demo_t := 0.0
var _hole_x := 0.0
var _upper_y := 0.0
var _lower_y := 0.0
var _ledge_min := -4.0
var _ledge_max := 4.0


func _ready() -> void:
	var thickness := BODY_HEIGHT * 0.5
	var cell := APPLE_WIDTH
	var half := cell * float(COLUMNS) * 0.5
	_upper_y = 0.0
	_lower_y = -floor_gap
	_upper = _build_terrace("Upper", Vector3(0.0, _upper_y, 0.0), cell, TERRACE_Z, thickness, COLUMNS,
			Color(0.62, 0.42, 0.30), Color(0.54, 0.38, 0.28))
	_lower = _build_terrace("Lower", Vector3(0.0, _lower_y, 0.0), cell, TERRACE_Z, thickness, COLUMNS,
			Color(0.50, 0.36, 0.26), Color(0.44, 0.32, 0.24))
	_cut_ladder_hole(_upper, cell, thickness)
	_install_ladder(thickness)
	var margin := 0.70
	_ledge_min = -half + margin
	_ledge_max = half - margin
	_apple.name = "AppleA"
	_apple.splat_on_land = false
	_apple.pace = true
	_apple.ledge_top_y = _lower_y
	_apple.configure_ledge(_ledge_min, _ledge_max, WALK_Z, apple_start_x, 1.0)
	_fill = OmniLight3D.new()
	_fill.name = "FaceFill"
	_fill.light_color = Color(1.0, 0.96, 0.90)
	_fill.light_energy = 1.35
	_fill.omni_range = 11.0
	_fill.shadow_enabled = false
	add_child(_fill)
	_rim = OmniLight3D.new()
	_rim.name = "Rim"
	_rim.light_color = Color(0.85, 0.90, 1.0)
	_rim.light_energy = 0.55
	_rim.omni_range = 10.0
	add_child(_rim)
	if _sun:
		_sun.light_energy = 1.25
		_sun.light_color = Color(1.0, 0.97, 0.92)
		_sun.shadow_enabled = true
	if _cam:
		_cam.current = true
		_cam.fov = 40.0
	_frame_ladder(1.0)


func _process(delta: float) -> void:
	_step_demo(delta)
	if not follow_camera or _cam == null:
		return
	_frame_ladder(delta)


func _cut_ladder_hole(ledge: Node3D, cell: float, thickness: float) -> void:
	var bricks: Array = ledge.get_meta("bricks", [])
	var idx := clampi(hole_brick, 0, bricks.size() - 1)
	var brick: MeshInstance3D = bricks[idx]
	brick.visible = false
	_hole_x = ledge.global_position.x + brick.position.x
	var brick_len := cell - GROUT
	var comb := CSGCombiner3D.new()
	comb.name = "LadderHole"
	comb.position = brick.position
	ledge.add_child(comb)
	var box := CSGBox3D.new()
	box.name = "Brick"
	box.size = Vector3(brick_len, thickness, TERRACE_Z)
	var brick_mat := StandardMaterial3D.new()
	brick_mat.albedo_color = Color(0.58, 0.40, 0.28)
	brick_mat.roughness = 0.84
	box.material = brick_mat
	comb.add_child(box)
	var dirt := StandardMaterial3D.new()
	dirt.albedo_color = Color(0.30, 0.18, 0.12)
	dirt.roughness = 0.92
	var cut := CSGCylinder3D.new()
	cut.name = "Cut"
	cut.operation = CSGShape3D.OPERATION_SUBTRACTION
	cut.radius = HOLE_RADIUS
	cut.sides = 18
	cut.smooth_faces = true
	cut.height = thickness + 0.55
	cut.position = Vector3(0.0, 0.0, HOLE_Z)
	cut.material = dirt
	comb.add_child(cut)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	for i in 8:
		var p := MeshInstance3D.new()
		p.name = "HoleRim_%d" % i
		var sph := SphereMesh.new()
		var rs := 0.03 + rng.randf() * 0.03
		sph.radius = rs
		sph.height = rs * 1.6
		p.mesh = sph
		p.material_override = dirt
		var ang := TAU * float(i) / 8.0 + rng.randf() * 0.2
		p.position = brick.position + Vector3(cos(ang) * (HOLE_RADIUS + 0.05), thickness * 0.5 + 0.015,
				HOLE_Z + sin(ang) * (HOLE_RADIUS + 0.05))
		ledge.add_child(p)
	print("LADDER HOLE brick=", idx, " x=", snappedf(_hole_x, 0.02), " z=", HOLE_Z, " r=", HOLE_RADIUS)


func _install_ladder(thickness: float) -> void:
	_ladder = LadderScript.new()
	_ladder.name = "Ladder"
	add_child(_ladder)
	var bottom := _lower_y - thickness * 0.18
	var top := _upper_y + ladder_overshoot
	_ladder.setup(_hole_x, HOLE_Z, bottom, top)


func _step_demo(delta: float) -> void:
	if _apple == null or _ladder == null:
		return
	_demo_t += delta
	if _demo == "wait":
		if _demo_t >= 0.45:
			_demo = "walk_lower"
			_demo_t = 0.0
			_apple.set_walk_script([
				{"act": "walk", "tag": "to_ladder", "sign": 1.0, "speed": 1.12, "to": _hole_x},
			])
	elif _demo == "walk_lower":
		if absf(_apple.global_position.x - _hole_x) < 0.16:
			_demo = "climb_up"
			_demo_t = 0.0
			_apple.clear_walk_script()
			_apple.begin_climb(_ladder.grab_point(), _upper_y, WALK_Z)
	elif _demo == "climb_up":
		if not _apple.is_climbing():
			_demo = "walk_upper"
			_demo_t = 0.0
			_apple.set_walk_script([
				{"act": "walk", "tag": "beside_hole", "sign": 1.0, "speed": 0.92, "to": _hole_x + 0.22},
				{"act": "pause", "tag": "see_hole", "dur": 0.90},
				{"act": "walk", "tag": "past_hole", "sign": 1.0, "speed": 1.05, "to": _hole_x + 1.85},
				{"act": "turn", "sign": -1.0},
				{"act": "walk", "tag": "back_past", "sign": -1.0, "speed": 1.05, "to": _hole_x},
			])
	elif _demo == "walk_upper":
		if _apple.global_position.x <= _hole_x + 0.16 and _apple.script_index() >= 4:
			_demo = "climb_down"
			_demo_t = 0.0
			_apple.clear_walk_script()
			_apple.begin_climb(_ladder.grab_point(), _lower_y, WALK_Z)
		elif _demo_t >= 8.5:
			_demo = "climb_down"
			_demo_t = 0.0
			_apple.clear_walk_script()
			_apple.begin_climb(_ladder.grab_point(), _lower_y, WALK_Z)
	elif _demo == "climb_down":
		if not _apple.is_climbing():
			_demo = "walk_home"
			_demo_t = 0.0
			_apple.set_walk_script([
				{"act": "walk", "tag": "home", "sign": -1.0, "speed": 1.05, "to": apple_start_x},
			])
	elif _demo == "walk_home":
		if _apple.global_position.x <= apple_start_x + 0.12 or _demo_t >= 5.0:
			_demo = "wait"
			_demo_t = 0.0
			_apple.clear_walk_script()
			_apple.configure_ledge(_ledge_min, _ledge_max, WALK_Z, apple_start_x, 1.0)


func _frame_ladder(delta: float = 1.0) -> void:
	var origin := Vector3(_hole_x, 0.5 * (_upper_y + _lower_y), 0.0)
	var dist := cam_distance
	var height := cam_height
	var look_y := cam_look_y
	if _apple:
		var ap: Vector3 = _apple.follow_point()
		if _apple.is_climbing() or str(_apple.climb_phase()) != "":
			origin = ap
			dist = 5.35
			height = 1.55
			look_y = 0.10
		elif _demo.begins_with("walk"):
			origin = ap.lerp(Vector3(_hole_x, ap.y, 0.0), 0.22)
			dist = 5.90
			height = 2.35
			look_y = 0.05
	var k := 1.0
	if cam_smooth > 0.0 and delta > 0.0 and delta < 1.0:
		k = 1.0 - exp(-cam_smooth * delta)
	if not _cam_ready:
		_cam_origin = origin
		_cam_ready = true
		k = 1.0
	_cam_origin = _cam_origin.lerp(origin, k)
	var look := _cam_origin + Vector3(0.0, look_y, 0.0)
	var desired := Vector3(_cam_origin.x, _cam_origin.y + height, -dist)
	if not _cam_pos.length_squared() > 0.0:
		_cam_pos = desired
	_cam_pos = _cam_pos.lerp(desired, k)
	_cam.global_position = _cam_pos
	_cam.look_at(look, Vector3.UP)
	if _sun:
		_sun.look_at_from_position(look + Vector3(1.6, 3.2, -3.6), look, Vector3.UP)
	if _fill:
		_fill.global_position = look + Vector3(0.0, 1.0, -2.6)
	if _rim:
		_rim.global_position = look + Vector3(-1.6, 1.8, 2.2)


func _build_terrace(tname: String, origin: Vector3, cell: float, width: float, thickness: float, columns: int, warm: Color, cool: Color) -> Node3D:
	var root := Node3D.new()
	root.name = tname
	root.position = origin
	add_child(root)
	var brick_len := cell - GROUT
	var half_span := cell * float(columns) * 0.5
	var bricks: Array = []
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
		bricks.append(mesh_i)
	root.set_meta("bricks", bricks)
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
	return root
