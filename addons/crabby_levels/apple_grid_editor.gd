@tool
class_name AppleGridEditor
extends EditorProperty

var _grid: GridContainer
var _building := false

func _init() -> void:
	var column := VBoxContainer.new()
	add_child(column)
	set_bottom_editor(column)

	_grid = GridContainer.new()
	_grid.columns = 5
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(_grid)

	var add_button := Button.new()
	add_button.text = "Add apple"
	add_button.pressed.connect(_add_apple)
	column.add_child(add_button)

func _update_property() -> void:
	_building = true
	for child in _grid.get_children():
		child.queue_free()
	_add_header("Kind")
	_add_header("Floor")
	_add_header("Column")
	_add_header("Facing")
	_add_header("")

	var apples: Array = get_edited_object().apples
	for index in apples.size():
		var apple: AppleSpawnBasic2D = apples[index]
		if apple == null:
			continue
		_add_kind(index, apple)
		_add_floor(index, apple)
		_add_column(index, apple)
		_add_facing(index, apple)
		_add_remove(index)
	_building = false

func _add_header(text: String) -> void:
	var label := Label.new()
	label.text = text
	_grid.add_child(label)

func _add_kind(index: int, apple: AppleSpawnBasic2D) -> void:
	var menu := OptionButton.new()
	menu.add_item("rotten", AppleSpawnBasic2D.Kind.ROTTEN)
	menu.add_item("golden", AppleSpawnBasic2D.Kind.GOLDEN)
	menu.add_item("green", AppleSpawnBasic2D.Kind.GREEN)
	menu.select(apple.kind)
	menu.item_selected.connect(func(which: int) -> void:
		_edit(index, func(spawn: AppleSpawnBasic2D) -> void:
			spawn.kind = which as AppleSpawnBasic2D.Kind
		)
	)
	_grid.add_child(menu)

func _add_floor(index: int, apple: AppleSpawnBasic2D) -> void:
	var spin := _spin(0, 5, apple.floor_number)
	spin.value_changed.connect(func(value: float) -> void:
		_edit(index, func(spawn: AppleSpawnBasic2D) -> void:
			spawn.floor_number = int(value)
		)
	)
	_grid.add_child(spin)

func _add_column(index: int, apple: AppleSpawnBasic2D) -> void:
	var spin := _spin(0, 9, apple.column)
	spin.value_changed.connect(func(value: float) -> void:
		_edit(index, func(spawn: AppleSpawnBasic2D) -> void:
			spawn.column = int(value)
		)
	)
	_grid.add_child(spin)

func _add_facing(index: int, apple: AppleSpawnBasic2D) -> void:
	var menu := OptionButton.new()
	menu.add_item("left", AppleSpawnBasic2D.Facing.LEFT)
	menu.add_item("right", AppleSpawnBasic2D.Facing.RIGHT)
	menu.select(apple.facing)
	menu.item_selected.connect(func(which: int) -> void:
		_edit(index, func(spawn: AppleSpawnBasic2D) -> void:
			spawn.facing = which as AppleSpawnBasic2D.Facing
		)
	)
	_grid.add_child(menu)

func _add_remove(index: int) -> void:
	var button := Button.new()
	button.text = "Remove"
	button.pressed.connect(func() -> void:
		if _building:
			return
		var next: Array[AppleSpawnBasic2D] = []
		var apples: Array = get_edited_object().apples
		for apple_index in apples.size():
			if apple_index == index or apples[apple_index] == null:
				continue
			next.append(apples[apple_index])
		emit_changed(get_edited_property(), next)
	)
	_grid.add_child(button)

func _spin(lowest: int, highest: int, value: int) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = lowest
	spin.max_value = highest
	spin.step = 1
	spin.value = value
	spin.rounded = true
	return spin

func _edit(index: int, change: Callable) -> void:
	if _building:
		return
	var apples: Array = get_edited_object().apples
	if index < 0 or index >= apples.size() or apples[index] == null:
		return
	change.call(apples[index])
	emit_changed(get_edited_property(), apples)

func _add_apple() -> void:
	if _building:
		return
	var next: Array[AppleSpawnBasic2D] = []
	for apple in get_edited_object().apples:
		if apple != null:
			next.append(apple)
	next.append(AppleSpawnBasic2D.new())
	emit_changed(get_edited_property(), next)
