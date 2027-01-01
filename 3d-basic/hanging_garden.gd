class_name CrabbyGarden3D
extends Node3D

# Upper terrace with a shovel-dug round hole. Three scoops, then one apple
# walks in, sticks (too narrow), wriggles out as the hole fills, then a
# smash-through that restores instantly and splats on the lower terrace.
# That apple is done. Camera on the face side (-Z).

const COLUMNS := 10
const APPLE_WIDTH := 1.16
const BODY_HEIGHT := 0.56
const GROUT := 0.024

@export var follow_camera := true
@export var cam_distance := 3.35
@export var cam_height := 0.95
@export var cam_look_y := 0.18
@export var cam_smooth := 4.2
@export var hole_brick := 5
@export var floor_gap := 3.35
@export var floor_shift_cells := 5.0
@export var apple_start_x := -1.72

@onready var _apple: CrabbyApple3D = $CharacterBody3D
@onready var _cam: Camera3D = $Camera3D
@onready var _sun: DirectionalLight3D = $DirectionalLight3D

const TerraceHoleScript := preload("res://3d-basic/terrace_hole.gd")

var _hole: Node3D
var _fill: OmniLight3D
var _rim: OmniLight3D
var _cam_origin := Vector3.ZERO
var _cam_pos := Vector3.ZERO
var _cam_ready := false
var _demo := "wait"
var _demo_t := 0.0


func _ready() -> void:
	var thickness := BODY_HEIGHT * 0.5
	var width := APPLE_WIDTH
	var cell := APPLE_WIDTH
	var half := cell * float(COLUMNS) * 0.5
	var shift := cell * floor_shift_cells
	var ledge := _build_terrace("Ledge", Vector3.ZERO, cell, width, thickness, COLUMNS,
			Color(0.62, 0.42, 0.30), Color(0.54, 0.38, 0.28))
	_build_terrace("Floor", Vector3(shift, -floor_gap, 0.0), cell, width, thickness, COLUMNS,
			Color(0.50, 0.36, 0.26), Color(0.44, 0.32, 0.24))
	_install_hole(ledge, cell, width, thickness)
	var margin := 0.70
	var ledge_min := -half + margin
	var ledge_max := half - margin
	_apple.name = "AppleA"
	_apple.splat_on_land = false
	_apple.pace = true
	_apple.configure_ledge(ledge_min, ledge_max, 0.0, apple_start_x, 1.0)
	_fill = OmniLight3D.new()
	_fill.name = "FaceFill"
	_fill.light_color = Color(1.0, 0.96, 0.90)
	_fill.light_energy = 1.35
	_fill.omni_range = 9.0
	_fill.shadow_enabled = false
	add_child(_fill)
	_rim = OmniLight3D.new()
	_rim.name = "Rim"
	_rim.light_color = Color(0.85, 0.90, 1.0)
	_rim.light_energy = 0.55
	_rim.omni_range = 8.0
	add_child(_rim)
	if _sun:
		_sun.light_energy = 1.25
		_sun.light_color = Color(1.0, 0.97, 0.92)
		_sun.shadow_enabled = true
	if _cam:
		_cam.current = true
		_cam.fov = 38.0
	_frame_hole(1.0)


func _script_a(ledge_min: float, ledge_max: float) -> Array:
	# One readable loop. Sync at the lips so both charge together.
	var left := ledge_min + 0.18
	var right := ledge_max - 0.18
	return [
		{"act": "walk", "tag": "head_on", "sign": 1.0, "speed": 1.0, "until": "bump", "to": right},
		{"act": "turn", "sign": -1.0},
		{"act": "walk", "tag": "to_left", "sign": -1.0, "speed": 1.0, "to": left},
		{"act": "sync"},
		{"act": "turn", "sign": 1.0},
		{"act": "walk", "tag": "meet_again", "sign": 1.0, "speed": 1.0, "until": "bump", "to": right},
		{"act": "turn", "sign": -1.0},
		{"act": "walk", "tag": "set_stop", "sign": -1.0, "speed": 1.0, "to": -2.05},
		{"act": "stop", "tag": "stopped", "until": "bump", "dur": 16.0},
		{"act": "sync"},
		{"act": "walk", "sign": -1.0, "speed": 1.55, "to": left},
		{"act": "sync"},
		{"act": "turn", "sign": 1.0},
		{"act": "walk", "tag": "fast_fast", "sign": 1.0, "speed": 1.85, "until": "bump", "to": right},
		{"act": "turn", "sign": -1.0},
		{"act": "walk", "sign": -1.0, "speed": 1.55, "to": left},
		{"act": "sync"},
		{"act": "turn", "sign": 1.0},
		{"act": "walk", "tag": "fast_slow", "sign": 1.0, "speed": 0.42, "until": "bump", "to": right},
		{"act": "turn", "sign": -1.0},
		{"act": "sync"},
		{"act": "walk", "tag": "set_stop_fast", "sign": -1.0, "speed": 1.2, "to": -1.75},
		{"act": "stop", "tag": "stopped_fast", "until": "bump", "dur": 16.0},
		{"act": "sync"},
		{"act": "walk", "sign": -1.0, "speed": 1.0, "to": -3.35},
		{"act": "sync"},
		{"act": "turn", "sign": 1.0},
	]


func _script_b(ledge_min: float, ledge_max: float) -> Array:
	var left := ledge_min + 0.18
	var right := ledge_max - 0.18
	return [
		{"act": "walk", "tag": "head_on", "sign": -1.0, "speed": 1.0, "until": "bump", "to": left},
		{"act": "turn", "sign": 1.0},
		{"act": "walk", "tag": "to_right", "sign": 1.0, "speed": 1.0, "to": right},
		{"act": "sync"},
		{"act": "turn", "sign": -1.0},
		{"act": "walk", "tag": "meet_again", "sign": -1.0, "speed": 1.0, "until": "bump", "to": left},
		{"act": "turn", "sign": 1.0},
		{"act": "walk", "tag": "go_edge", "sign": 1.0, "speed": 1.0, "to": right},
		{"act": "turn", "sign": -1.0},
		{"act": "walk", "tag": "hit_stopped", "sign": -1.0, "speed": 1.0, "until": "bump", "to": left},
		{"act": "sync"},
		{"act": "turn", "sign": 1.0},
		{"act": "walk", "sign": 1.0, "speed": 1.55, "to": right},
		{"act": "sync"},
		{"act": "turn", "sign": -1.0},
		{"act": "walk", "tag": "fast_fast", "sign": -1.0, "speed": 1.85, "until": "bump", "to": left},
		{"act": "turn", "sign": 1.0},
		{"act": "walk", "sign": 1.0, "speed": 1.55, "to": right},
		{"act": "sync"},
		{"act": "turn", "sign": -1.0},
		{"act": "walk", "tag": "fast_slow", "sign": -1.0, "speed": 1.85, "until": "bump", "to": left},
		{"act": "turn", "sign": 1.0},
		{"act": "sync"},
		{"act": "walk", "sign": 1.0, "speed": 1.35, "to": right},
		{"act": "turn", "sign": -1.0},
		{"act": "walk", "tag": "fast_stop", "sign": -1.0, "speed": 1.9, "until": "bump", "to": left},
		{"act": "sync"},
		{"act": "turn", "sign": 1.0},
		{"act": "walk", "sign": 1.0, "speed": 1.0, "to": 3.35},
		{"act": "sync"},
		{"act": "turn", "sign": -1.0},
	]


func _tint_body(apple: CrabbyApple3D, color: Color) -> void:
	var body := apple.find_child("Body", true, false) as MeshInstance3D
	if body == null:
		return
	var src: Material = body.get_active_material(0)
	var mat: StandardMaterial3D
	if src is StandardMaterial3D:
		mat = (src as StandardMaterial3D).duplicate()
	else:
		mat = StandardMaterial3D.new()
	mat.albedo_color = color
	body.material_override = mat


func _process(delta: float) -> void:
	_step_demo(delta)
	if _hole:
		_hole._process(delta)
	if not follow_camera or _cam == null:
		return
	_frame_hole(delta)


func _install_hole(ledge: Node3D, cell: float, width: float, thickness: float) -> void:
	var bricks: Array = ledge.get_meta("bricks", [])
	var idx := clampi(hole_brick, 0, bricks.size() - 1)
	var brick: MeshInstance3D = bricks[idx]
	brick.visible = false
	_hole = TerraceHoleScript.new()
	_hole.name = "Hole"
	ledge.add_child(_hole)
	var warm := Color(0.62, 0.42, 0.30)
	var cool := Color(0.54, 0.38, 0.28)
	_hole.setup(brick.position, cell - GROUT, thickness, width,
			warm if idx % 2 == 0 else cool, cool)
	_hole.set_process(false)
	print("HOLE brick=", idx, " local=", brick.position)


func _hole_top() -> Vector3:
	if _hole == null:
		return Vector3.ZERO
	var p: Vector3 = _hole.global_position
	return Vector3(p.x, 0.0, p.z)


func _send_walk_to_hole() -> void:
	var hx := _hole_top().x
	_apple.pace = true
	_apple.set_walk_script([
		{"act": "walk", "tag": "to_hole", "sign": 1.0, "speed": 1.18, "to": hx},
	])


func _try_drop_in() -> bool:
	if _apple == null or _hole == null or not _hole.is_through():
		return false
	# Trip on the near rim, not after the body is already over the pit.
	if absf(_apple.global_position.x - _hole_top().x) > 0.50:
		return false
	_apple.fall_into_hole(_hole_top())
	return true


func _step_demo(delta: float) -> void:
	if _hole == null or _apple == null:
		return
	_demo_t += delta
	if _demo == "wait":
		if _demo_t >= 0.40:
			_demo = "dig1"
			_demo_t = 0.0
			_hole.begin_dig()
	elif _demo == "dig1":
		if not _hole.is_busy() and _hole.is_through():
			_demo = "open"
			_demo_t = 0.0
	elif _demo == "open":
		if _demo_t >= 0.35:
			_demo = "walk_in"
			_demo_t = 0.0
			_send_walk_to_hole()
	elif _demo == "walk_in":
		if _try_drop_in():
			_demo = "drop_in"
			_demo_t = 0.0
	elif _demo == "drop_in":
		if _apple.is_stuck():
			_demo = "stuck"
			_demo_t = 0.0
	elif _demo == "stuck":
		if _demo_t >= _apple.wriggle_s:
			_demo = "escape"
			_demo_t = 0.0
			_apple.begin_escape()
	elif _demo == "escape":
		if _apple.is_escaping():
			_hole.fill_from_rise(_apple.escape_u())
		else:
			_hole.fill_from_rise(1.0)
		if not _apple.is_escaping() and _hole.is_solid():
			_demo = "out"
			_demo_t = 0.0
			_apple.set_walk_script([
				{"act": "turn", "sign": -1.0},
				{"act": "walk", "tag": "clear", "sign": -1.0, "speed": 0.95, "to": apple_start_x},
			])
	elif _demo == "out":
		if _apple.global_position.x <= apple_start_x + 0.12 or _demo_t >= 4.4:
			_demo = "dig2"
			_demo_t = 0.0
			_apple.clear_walk_script()
			_hole.begin_dig()
	elif _demo == "dig2":
		if not _hole.is_busy() and _hole.is_through():
			_demo = "open2"
			_demo_t = 0.0
	elif _demo == "open2":
		if _demo_t >= 0.28:
			_demo = "walk_in2"
			_demo_t = 0.0
			_apple.set_walk_script([
				{"act": "turn", "sign": 1.0},
				{"act": "walk", "tag": "to_hole2", "sign": 1.0, "speed": 1.25, "to": _hole_top().x},
			])
	elif _demo == "walk_in2":
		if _try_drop_in():
			_demo = "drop_in2"
			_demo_t = 0.0
	elif _demo == "drop_in2":
		if _apple.is_stuck():
			_demo = "stuck2"
			_demo_t = 0.0
	elif _demo == "stuck2":
		if _demo_t >= 0.70:
			_demo = "smash"
			_demo_t = 0.0
			_apple.smash_through_hole(-floor_gap)
	elif _demo == "smash":
		if _apple.global_position.y < _hole.global_position.y - 0.22 and _hole.is_through() and not _hole.is_busy():
			_hole.begin_instant_fill(false)
		if _apple.is_splatting() or _apple.is_splatted() or _apple.is_chunked() or _apple.is_absorbing():
			_demo = "splat"
			_demo_t = 0.0
		elif not _apple.is_smashing_through() and not _apple.is_airborne() and not _hole.is_busy():
			_demo = "splat"
			_demo_t = 0.0
	elif _demo == "splat":
		# Fall-through apple is done: pancake, pile, absorb. Do not resurrect.
		pass


func _frame_hole(delta: float = 1.0) -> void:
	var hole_pt := Vector3.ZERO
	if _hole:
		hole_pt = _hole.follow_point()
	var origin := hole_pt
	var dist := cam_distance
	var height := cam_height
	var look_y := cam_look_y
	if _apple:
		var ap: Vector3 = _apple.follow_point()
		var mode := _apple.hole_mode()
		if mode == "drop_in" and ap.y > hole_pt.y - 0.18:
			origin = ap.lerp(hole_pt, 0.28)
			dist = 2.90
			height = 0.52
			look_y = 0.04
		elif mode == "stuck" or mode == "escape" or mode == "drop_in":
			origin = ap.lerp(hole_pt, 0.12)
			dist = 2.55
			height = 0.28
			look_y = -0.12
		elif mode == "smash" or _apple.is_airborne() or _apple.is_splatting() or _apple.is_splatted() or _apple.is_chunked() or ap.y < hole_pt.y - 0.55:
			origin = ap
			dist = 3.70
			height = 1.35
			look_y = -0.08
		elif _demo.begins_with("walk") or _demo == "out":
			origin = ap.lerp(hole_pt, 0.40)
			dist = 3.45
			height = 0.98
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
		_sun.look_at_from_position(look + Vector3(1.2, 2.4, -3.0), look, Vector3.UP)
	if _fill:
		_fill.global_position = look + Vector3(0.0, 0.8, -2.2)
	if _rim:
		_rim.global_position = look + Vector3(-1.4, 1.4, 2.0)


func _frame_pair(delta: float = 1.0) -> void:
	var a: Vector3 = _apple.follow_point()
	var b: Vector3 = a
	var origin := 0.5 * (a + b)
	var sep := absf(a.x - b.x)
	var k := 1.0
	if cam_smooth > 0.0 and delta > 0.0 and delta < 1.0:
		k = 1.0 - exp(-cam_smooth * delta)
	if not _cam_ready:
		_cam_origin = origin
		_cam_ready = true
		k = 1.0
	_cam_origin = _cam_origin.lerp(origin, k)
	var dist := cam_distance + clampf(sep * 0.22, 0.0, 2.6)
	var look := _cam_origin + Vector3(0.0, cam_look_y, 0.0)
	# Faces point -Z; stand on that side so we see the front of both apples.
	var desired := Vector3(_cam_origin.x, _cam_origin.y + cam_height, -dist)
	if not _cam_pos.length_squared() > 0.0:
		_cam_pos = desired
	_cam_pos = _cam_pos.lerp(desired, k)
	_cam.global_position = _cam_pos
	_cam.look_at(look, Vector3.UP)
	if _sun:
		_sun.look_at_from_position(look + Vector3(1.4, 2.6, -3.2), look, Vector3.UP)
	if _fill:
		_fill.global_position = look + Vector3(0.0, 0.9, -2.4)
	if _rim:
		_rim.global_position = look + Vector3(-1.6, 1.5, 2.2)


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
