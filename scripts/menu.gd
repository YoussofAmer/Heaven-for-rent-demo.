class_name Menu
extends Control
## Base for overlay menus. Pauses the game while open; Close or Esc dismisses it.


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	%Close.pressed.connect(queue_free)
	%Close.grab_focus()


func _exit_tree() -> void:
	get_tree().paused = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		queue_free()
