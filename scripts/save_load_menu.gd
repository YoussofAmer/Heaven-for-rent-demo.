extends Menu
## Saves when [member save_data] is set before opening, otherwise loads.

const GAME_SCENE := "res://scenes/game.tscn"

var save_data: Dictionary = {}

var _confirming := -1


func _ready() -> void:
	super()
	%Heading.text = "Save" if save_data else "Load"
	_refresh()


func _refresh() -> void:
	for child in %Slots.get_children():
		%Slots.remove_child(child)
		child.queue_free()
	for slot in GameState.SLOT_COUNT + 1:
		var is_autosave := slot == GameState.AUTOSAVE_SLOT
		if is_autosave and save_data:
			continue
		var save := GameState.read_save(slot)
		var button := Button.new()
		var slot_name := "Autosave" if is_autosave else "Slot %d" % slot
		if slot == _confirming:
			button.text = "%s\nClick again to overwrite" % slot_name
		elif save:
			button.text = "%s  -  %s\n%s" % [slot_name, save.date, save.preview]
		else:
			button.text = "%s\nEmpty" % slot_name
		button.custom_minimum_size = Vector2(0, 100)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.disabled = save.is_empty() and save_data.is_empty()
		button.pressed.connect(_on_slot_pressed.bind(slot, not save.is_empty()))
		%Slots.add_child(button)


func _on_slot_pressed(slot: int, used: bool) -> void:
	if save_data.is_empty():
		GameState.load_slot(slot)
		get_tree().change_scene_to_file(GAME_SCENE)
		return
	if used and _confirming != slot:
		_confirming = slot
	else:
		_confirming = -1
		GameState.write_save(slot, save_data)
	_refresh()
