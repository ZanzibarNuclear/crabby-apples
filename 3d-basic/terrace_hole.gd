class_name TerraceHole3D
extends Node3D

# Shovel-dug round hole in one brick. Three scoops, each about a third of
# the floor thickness. A bit too narrow for an apple. Fill is either three
# gradual stages (wriggle-out stand-in) or an instant snap (knock-through).

const SCOOPS := 3

@export var hole_radius := 0.40
@export var scoop_s := 0.58
@export var gradual_stage_s := 0.52

var brick_len := 1.14
var thickness := 0.28
var brick_width := 1.16
var scoops_open := 0
var last_restore := ""

var _cut: CSGCylinder3D
var _plug: MeshInstance3D
var _stand_in: MeshInstance3D
var _shovel: Node3D
var _brick_mat: StandardMaterial3D
var _dirt_mat: StandardMaterial3D
var _rim: Array = []
var _spoil: Array = []
var _mode := ""
var _mode_t := 0.0
var _shovel_t := 0.0
var _dirt_bits: Array = []


func setup(local_pos: Vector3, len: float, thick: float, width: float, warm: Color, cool: Color) -> void:
	position = local_pos
	brick_len = len
	thickness = thick
	brick_width = width
	_brick_mat = StandardMaterial3D.new()
	_brick_mat.albedo_color = warm.lerp(cool, 0.35)
	_brick_mat.roughness = 0.84
	_dirt_mat = StandardMaterial3D.new()
	_dirt_mat.albedo_color = Color(0.38, 0.24, 0.16)
	_dirt_mat.roughness = 0.92
	_build_brick()
	_build_rim()
	_build_shovel()
	_apply_visual()
	print("HOLE ready r=", hole_radius, " thick=", snappedf(thickness, 0.001),
			" scoop=", snappedf(thickness / float(SCOOPS), 0.003))


func follow_point() -> Vector3:
	return global_position + Vector3(0.0, thickness * 0.5, 0.0)


func is_busy() -> bool:
	return _mode != ""


func is_solid() -> bool:
	return scoops_open <= 0 and _mode == ""


func is_through() -> bool:
	return scoops_open >= SCOOPS and _mode == ""


func begin_dig() -> void:
	if is_busy():
		return
	_mode = "dig"
	_mode_t = 0.0
	_shovel_t = 0.0
	print("HOLE dig start scoops=", scoops_open)


func begin_gradual_fill(with_stand_in: bool = false) -> void:
	if is_busy() or scoops_open <= 0:
		return
	_mode = "gradual"
	_mode_t = 0.0
	last_restore = "gradual"
	if _stand_in:
		_stand_in.visible = with_stand_in
	print("HOLE gradual fill start scoops=", scoops_open, " stand_in=", with_stand_in)


func fill_from_rise(u: float) -> void:
	# u 0 = still through; u 1 = solid. Dirt fills from the bottom as the apple climbs.
	u = clampf(u, 0.0, 1.0)
	var filled := mini(SCOOPS, int(floor(u * float(SCOOPS) + 0.001)))
	if u >= 0.995:
		filled = SCOOPS
	var want := SCOOPS - filled
	if want > scoops_open:
		return
	if want == scoops_open:
		if want == 0:
			_mode = ""
		return
	scoops_open = want
	last_restore = "gradual"
	_apply_visual()
	print("HOLE fill from rise u=", snappedf(u, 0.02), " scoops=", scoops_open)
	if scoops_open <= 0:
		_mode = ""
		_mode_t = 0.0
		if _stand_in:
			_stand_in.visible = false
		print("HOLE restored gradual")


func begin_instant_fill(with_stand_in: bool = false) -> void:
	if is_busy() or scoops_open <= 0:
		return
	_mode = "instant"
	_mode_t = 0.0
	last_restore = "instant"
	if _stand_in:
		_stand_in.visible = with_stand_in
	print("HOLE instant fill (knock-through) stand_in=", with_stand_in)


func _process(delta: float) -> void:
	_step_dirt(delta)
	if _mode == "dig":
		_step_dig(delta)
	elif _mode == "gradual":
		_step_gradual(delta)
	elif _mode == "instant":
		_step_instant(delta)
	_pose_shovel(delta)
	_pose_stand_in(delta)


func _step_dig(delta: float) -> void:
	_mode_t += delta
	var beat := scoop_s
	var n := mini(int(_mode_t / beat), SCOOPS)
	while scoops_open < n:
		_scoop_once()
	if scoops_open >= SCOOPS and _mode_t >= beat * float(SCOOPS) + 0.12:
		_mode = ""
		_mode_t = 0.0
		print("HOLE open through")


func _scoop_once() -> void:
	scoops_open = mini(scoops_open + 1, SCOOPS)
	_apply_visual()
	_toss_dirt()
	print("HOLE scoop=", scoops_open, " depth=", snappedf(_cut_depth(), 0.003))


func _step_gradual(delta: float) -> void:
	_mode_t += delta
	var stage_t := gradual_stage_s
	var filled := mini(int(_mode_t / stage_t), SCOOPS)
	var want := SCOOPS - filled
	if want < scoops_open:
		scoops_open = want
		_apply_visual()
		print("HOLE fill stage scoops=", scoops_open)
	if _mode_t >= stage_t * float(SCOOPS) + 0.08:
		scoops_open = 0
		_apply_visual()
		if _stand_in:
			_stand_in.visible = false
		_mode = ""
		_mode_t = 0.0
		print("HOLE restored gradual")


func _step_instant(delta: float) -> void:
	_mode_t += delta
	if _stand_in and _stand_in.visible and _mode_t < 0.22:
		_stand_in.position = Vector3(0.0, thickness * 0.22 - _mode_t * 2.6, 0.0)
		return
	if _mode_t < 0.08:
		return
	scoops_open = 0
	_apply_visual()
	if _stand_in:
		_stand_in.visible = false
	_toss_dirt()
	_mode = ""
	_mode_t = 0.0
	print("HOLE restored instant")


func _cut_depth() -> float:
	if scoops_open <= 0:
		return 0.0
	var step := thickness / float(SCOOPS)
	var d := step * float(scoops_open)
	if scoops_open >= SCOOPS:
		d = thickness + 0.10
	return d


func _apply_visual() -> void:
	if _cut == null:
		return
	var d := _cut_depth()
	_cut.visible = d > 0.001
	if d > 0.001:
		_cut.height = maxf(d, 0.04)
		_cut.position.y = thickness * 0.5 - d * 0.5 + 0.01
	if _plug:
		var through := scoops_open >= SCOOPS
		_plug.visible = scoops_open > 0 and not through
		if _plug.visible:
			var floor_y := thickness * 0.5 - d + 0.01
			_plug.scale = Vector3(hole_radius * 1.96, 0.02, hole_radius * 1.96)
			_plug.position.y = floor_y
	for i in _rim.size():
		var n: Node3D = _rim[i]
		n.position.y = thickness * 0.5 + 0.012 + (0.01 if scoops_open > 0 else 0.0)
	_show_spoil(scoops_open)
	if _shovel:
		_shovel.visible = _mode == "dig" or (_mode == "" and scoops_open > 0 and scoops_open < SCOOPS)


func _build_brick() -> void:
	var comb := CSGCombiner3D.new()
	comb.name = "HoledBrick"
	add_child(comb)
	var box := CSGBox3D.new()
	box.name = "Brick"
	box.size = Vector3(brick_len, thickness, brick_width)
	box.material = _brick_mat
	comb.add_child(box)
	_cut = CSGCylinder3D.new()
	_cut.name = "Cut"
	_cut.operation = CSGShape3D.OPERATION_SUBTRACTION
	_cut.radius = hole_radius
	_cut.sides = 18
	_cut.smooth_faces = true
	_cut.height = 0.05
	_cut.material = _dirt_mat
	comb.add_child(_cut)
	_plug = MeshInstance3D.new()
	_plug.name = "DirtPlug"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.5
	cyl.height = 1.0
	cyl.radial_segments = 14
	_plug.mesh = cyl
	_plug.material_override = _dirt_mat
	_plug.visible = false
	add_child(_plug)
	_stand_in = MeshInstance3D.new()
	_stand_in.name = "WriggleStandIn"
	var sm := SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.28
	sm.radial_segments = 12
	sm.rings = 8
	_stand_in.mesh = sm
	var apple := StandardMaterial3D.new()
	apple.albedo_color = Color(0.62, 0.08, 0.07)
	apple.roughness = 0.45
	_stand_in.material_override = apple
	_stand_in.visible = false
	add_child(_stand_in)


func _build_rim() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 17
	for i in 9:
		var p := MeshInstance3D.new()
		p.name = "Rim_%d" % i
		var sph := SphereMesh.new()
		var rs := 0.028 + rng.randf() * 0.034
		sph.radius = rs
		sph.height = rs * (1.35 + rng.randf() * 0.55)
		sph.radial_segments = 8
		sph.rings = 4
		p.mesh = sph
		p.material_override = _dirt_mat
		var ang := TAU * float(i) / 9.0 + rng.randf() * 0.18
		var rad := hole_radius + 0.02 + rng.randf() * 0.05
		p.position = Vector3(cos(ang) * rad, thickness * 0.5 + 0.012, sin(ang) * rad)
		p.rotation = Vector3(rng.randf() * 0.8, ang, rng.randf() * 0.6)
		add_child(p)
		_rim.append(p)
	for i in 3:
		var pile := MeshInstance3D.new()
		pile.name = "Spoil_%d" % i
		var sph := SphereMesh.new()
		sph.radius = 0.055 + float(i) * 0.012
		sph.height = 0.07 + float(i) * 0.02
		pile.mesh = sph
		pile.material_override = _dirt_mat
		pile.position = Vector3(0.22 + float(i) * 0.08, thickness * 0.5 + 0.02, -0.38 - float(i) * 0.04)
		pile.visible = false
		add_child(pile)
		_spoil.append(pile)


func _show_spoil(scoops: int) -> void:
	for i in _spoil.size():
		var n: Node3D = _spoil[i]
		n.visible = i < scoops


func _build_shovel() -> void:
	_shovel = Node3D.new()
	_shovel.name = "Shovel"
	add_child(_shovel)
	_shovel.position = Vector3(0.18, thickness * 0.55, -0.62)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.42, 0.26, 0.14)
	wood.roughness = 0.78
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.62, 0.64, 0.68)
	steel.metallic = 0.55
	steel.roughness = 0.35
	var handle := MeshInstance3D.new()
	var rod := CylinderMesh.new()
	rod.top_radius = 0.018
	rod.bottom_radius = 0.022
	rod.height = 0.72
	handle.mesh = rod
	handle.material_override = wood
	handle.position = Vector3(0.0, 0.28, 0.0)
	_shovel.add_child(handle)
	var blade := MeshInstance3D.new()
	var pad := BoxMesh.new()
	pad.size = Vector3(0.16, 0.012, 0.22)
	blade.mesh = pad
	blade.material_override = steel
	blade.position = Vector3(0.0, -0.10, 0.08)
	blade.rotation_degrees = Vector3(18.0, 0.0, 0.0)
	_shovel.add_child(blade)
	_shovel.visible = false


func _pose_shovel(delta: float) -> void:
	if _shovel == null:
		return
	if _mode == "dig":
		_shovel_t += delta
		var u := fposmod(_shovel_t / maxf(scoop_s, 0.05), 1.0)
		var swing := sin(u * PI)
		_shovel.rotation_degrees = Vector3(28.0 - swing * 52.0, 18.0, -8.0)
		_shovel.visible = true
	else:
		_shovel.rotation_degrees = Vector3(-12.0, 18.0, -8.0)
		_shovel.visible = _mode == "dig"


func _pose_stand_in(delta: float) -> void:
	if _stand_in == null or not _stand_in.visible:
		return
	if _mode == "gradual":
		var u := clampf(_mode_t / maxf(gradual_stage_s * float(SCOOPS), 0.05), 0.0, 1.0)
		var y := lerpf(-thickness * 0.15, thickness * 0.55 + 0.12, u)
		var wob := sin(_mode_t * 11.0) * 0.03
		_stand_in.position = Vector3(wob, y, -wob * 0.4)
		_stand_in.rotation.y += delta * 2.4
	elif _mode == "instant":
		pass
	else:
		_stand_in.visible = false


func _toss_dirt() -> void:
	for i in 4:
		var bit := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.018 + float(i) * 0.006
		sph.height = sph.radius * 2.0
		bit.mesh = sph
		bit.material_override = _dirt_mat
		add_child(bit)
		bit.position = Vector3(0.04 * float(i - 1), thickness * 0.5 + 0.04, -0.06)
		_dirt_bits.append({
			"node": bit,
			"vel": Vector3(-0.15 + 0.12 * float(i), 1.1 + 0.2 * float(i), -0.55 - 0.08 * float(i)),
			"life": 0.55,
		})


func _step_dirt(delta: float) -> void:
	var keep: Array = []
	for d in _dirt_bits:
		var n: Node3D = d["node"]
		if n == null or not is_instance_valid(n):
			continue
		var vel: Vector3 = d["vel"]
		vel.y -= 9.0 * delta
		d["vel"] = vel
		n.position += vel * delta
		d["life"] = float(d["life"]) - delta
		if float(d["life"]) <= 0.0:
			n.queue_free()
		else:
			keep.append(d)
	_dirt_bits = keep
