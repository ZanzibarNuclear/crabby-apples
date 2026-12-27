extends Node

# Play log for oddball bugs. On in debug builds, or when --play-log is passed.
# L toggles it during play. Writes event lines to user://play.log and keeps
# one previous file.

const LOG_PATH := "user://play.log"
const PREV_PATH := "user://play.prev.log"
const DEFAULT_MAX_BYTES := 2 * 1024 * 1024

var enabled := false
var max_bytes := DEFAULT_MAX_BYTES
var _rolling := false
var _file: FileAccess
var _started_msec := 0
var _next_id := 0
var _ids: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_started_msec = Time.get_ticks_msec()
	if OS.is_debug_build() or _launch_wants_log():
		set_enabled(true)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or not event.is_pressed():
		return
	if not event.is_action("play_log"):
		return
	set_enabled(not enabled)
	get_viewport().set_input_as_handled()

func set_enabled(on: bool) -> void:
	if on == enabled:
		return
	if on:
		enabled = true
		_open()
		event("log_on", {"path": ProjectSettings.globalize_path(LOG_PATH)})
		print("Play log on: ", ProjectSettings.globalize_path(LOG_PATH))
		snapshot_tree()
		return
	event("log_off")
	_close()
	enabled = false
	print("Play log off")

func event(kind: String, fields: Dictionary = {}) -> void:
	if not enabled:
		return
	_roll_if_needed()
	if _file == null:
		_open()
	if _file == null:
		return
	var parts: PackedStringArray = ["t=%.3f" % _elapsed(), "event=%s" % kind]
	for key in fields.keys():
		parts.append("%s=%s" % [str(key), _fmt(fields[key])])
	_file.store_line(" ".join(parts))
	_file.flush()

func apple_event(kind: String, apple: Node, extra: Dictionary = {}) -> void:
	if not enabled or apple == null:
		return
	var fields := apple_fields(apple)
	for key in extra.keys():
		fields[key] = extra[key]
	event(kind, fields)

func shoveler_event(kind: String, shoveler: Node, extra: Dictionary = {}) -> void:
	if not enabled or shoveler == null:
		return
	var fields := shoveler_fields(shoveler)
	for key in extra.keys():
		fields[key] = extra[key]
	event(kind, fields)

func board_event(kind: String, board: Node, cell: Vector2i, extra: Dictionary = {}) -> void:
	if not enabled:
		return
	var fields := {
		"cell": cell,
		"floor": board.floor_number(cell) if board != null and board.has_method("floor_number") else -1,
		"stage": _stage_name(board, cell),
	}
	for key in extra.keys():
		fields[key] = extra[key]
	event(kind, fields)

func round_event(kind: String, game: Node, extra: Dictionary = {}) -> void:
	if not enabled or game == null:
		return
	var fields := round_fields(game)
	for key in extra.keys():
		fields[key] = extra[key]
	event(kind, fields)
	if kind == "round_start" or kind == "snapshot":
		_log_actors(game)

func snapshot_tree() -> void:
	if not enabled:
		return
	var game := _current_game()
	if game == null:
		event("snapshot", {"game": "none"})
		return
	round_event("snapshot", game)

func apple_fields(apple: Node) -> Dictionary:
	var fields := {
		"apple": "%s#%d" % [_apple_kind(apple), _id_for(apple)],
		"pos": apple.global_position if apple is Node2D else Vector2.ZERO,
	}
	if apple is CrabbyApplePhysics2D:
		var body := apple as CrabbyApplePhysics2D
		fields["cell"] = body.feet_cell()
		fields["dir"] = body.direction
		fields["caught"] = body.caught
		fields["falling"] = body.falling
		fields["dying"] = body.dying
		fields["stunned"] = body.stunned
		fields["halted"] = body.halted
		fields["speed"] = body.speed
		fields["hole"] = body._hole
		fields["floor_row"] = body._floor_row
		fields["vel"] = body.linear_velocity
		return fields
	if apple is CrabbyBasic2D:
		var basic := apple as CrabbyBasic2D
		fields["cell"] = basic.cell_here()
		fields["dir"] = basic.direction
		fields["stuck"] = basic.is_stuck()
		fields["falling"] = basic.is_falling()
		fields["dying"] = basic.is_dying()
		fields["stunned"] = basic.motion.stunned if basic.motion != null else false
		fields["hole"] = basic.hole_cell()
		fields["floor"] = basic.motion.floor if basic.motion != null else -1
		return fields
	return fields

func shoveler_fields(shoveler: Node) -> Dictionary:
	var fields := {
		"pos": shoveler.global_position if shoveler is Node2D else Vector2.ZERO,
	}
	if shoveler is ShovelerPhysics2D:
		var body := shoveler as ShovelerPhysics2D
		fields["cell"] = body.board.feet_cell(body.feet_position()) if body.board != null else Vector2i(-1, -1)
		fields["dir"] = body.direction
		fields["falling"] = body.is_falling()
		fields["dead"] = body.is_dead()
		fields["speed"] = body.speed
		return fields
	if shoveler is ShovelerBasic2D:
		var basic := shoveler as ShovelerBasic2D
		fields["cell"] = basic.board.feet_cell(basic.get_feet_position()) if basic.board != null else Vector2i(-1, -1)
		fields["dir"] = basic.direction
		fields["falling"] = basic._falling
		fields["dead"] = basic.is_dead()
		fields["speed"] = basic.speed
		return fields
	return fields

func round_fields(game: Node) -> Dictionary:
	var round: CrabbyRound = game.get("round") as CrabbyRound
	var fields := {
		"variant": _variant_name(game),
		"level": int(game.get("level_number")) if game.get("level_number") != null else -1,
	}
	if round != null:
		fields["level"] = round.level_number
		fields["lives"] = round.lives
		fields["score"] = round.score
		fields["random"] = round.random_run
		fields["round_over"] = round.round_over
	var shoveler: Node = game.get("shoveler")
	if shoveler != null:
		var shovel := shoveler_fields(shoveler)
		fields["shoveler_cell"] = shovel.get("cell", Vector2i(-1, -1))
		fields["shoveler_pos"] = shovel.get("pos", Vector2.ZERO)
	return fields

func _log_actors(game: Node) -> void:
	if not game.has_method("live_apples"):
		return
	for apple in game.live_apples():
		apple_event("apple", apple)

func _current_game() -> Node:
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return null
	var scene := tree.current_scene
	if scene.get("round") != null:
		return scene
	if scene.get("current_level") != null:
		return scene.get("current_level") as Node
	return scene

func _launch_wants_log() -> bool:
	for arg in OS.get_cmdline_args():
		if arg == "--play-log":
			return true
	for arg in OS.get_cmdline_user_args():
		if arg == "--play-log":
			return true
	return false

func _open() -> void:
	_file = FileAccess.open(LOG_PATH, FileAccess.READ_WRITE)
	if _file == null:
		_file = FileAccess.open(LOG_PATH, FileAccess.WRITE)
	if _file == null:
		push_error("Play log could not open %s" % LOG_PATH)
		return
	_file.seek_end()

func _close() -> void:
	if _file != null:
		_file.flush()
		_file = null

func _roll_if_needed() -> void:
	if _rolling or _file == null:
		return
	if _file.get_length() < max_bytes:
		return
	_rolling = true
	_close()
	var dir := DirAccess.open("user://")
	if dir != null:
		if dir.file_exists("play.prev.log"):
			dir.remove("play.prev.log")
		if dir.file_exists("play.log"):
			dir.rename("play.log", "play.prev.log")
	_file = FileAccess.open(LOG_PATH, FileAccess.WRITE)
	if _file != null:
		event("log_roll", {"prev": PREV_PATH})
	_rolling = false

func _elapsed() -> float:
	return float(Time.get_ticks_msec() - _started_msec) / 1000.0

func _id_for(node: Node) -> int:
	var key := node.get_instance_id()
	if not _ids.has(key):
		_next_id += 1
		_ids[key] = _next_id
	return int(_ids[key])

func _apple_kind(apple: Node) -> String:
	if apple is GoldenApplePhysics2D or apple is GoldenCrabbyBasic2D:
		return "golden"
	if apple is GreenApplePhysics2D or apple is GreenCrabbyBasic2D:
		return "green"
	return "rotten"

func _variant_name(game: Node) -> String:
	if game.get("board") is CrabbyGameBoardBasic2D:
		return "basic"
	return "physics"

func _stage_name(board: Node, cell: Vector2i) -> String:
	if board == null:
		return "unknown"
	if board.has_method("is_hole") and board.is_hole(cell):
		return "hole"
	if board.has_method("is_partial_hole") and board.is_partial_hole(cell):
		if board.has_method("scoops_left"):
			var left: int = board.scoops_left(cell, true)
			if left == 1:
				return "partial-2"
			if left == 2:
				return "partial-1"
		return "partial"
	return "floor"

func _fmt(value: Variant) -> String:
	if value is Vector2:
		var point := value as Vector2
		return "(%.1f,%.1f)" % [point.x, point.y]
	if value is Vector2i:
		var cell := value as Vector2i
		return "(%d,%d)" % [cell.x, cell.y]
	if value is bool:
		return "true" if value else "false"
	if value is float:
		return "%.2f" % value
	return str(value)
