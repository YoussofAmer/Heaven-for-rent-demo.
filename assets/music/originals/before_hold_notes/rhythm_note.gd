class_name RhythmNote
extends Resource
## One note in a beatmap.

enum Type {
	TAP,
	ACCENT,  ## Drawn in gold and worth double.
}

## Seconds from the start of the audio file.
@export var time_position := 0.0
## Which of the four buttons to press, 1 to 4.
@export_range(1, 4) var button_id := 1
@export var type := Type.TAP


func _init(time := 0.0, button := 1, note_type := Type.TAP) -> void:
	time_position = time
	button_id = button
	type = note_type
