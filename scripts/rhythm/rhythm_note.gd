class_name RhythmNote
extends Resource
## One note in a beatmap.

enum Type {
	TAP,
	ACCENT,  ## Drawn in gold and worth double.
	HOLD,  ## Keep the button down until the end. Half its worth is for the press, half for the hold.
}

## Seconds from the start of the audio file.
@export var time_position := 0.0
## Which of the four buttons to press, 1 to 4.
@export_range(1, 4) var button_id := 1
@export var type := Type.TAP
## Seconds to keep the button down. Only for HOLD.
@export var duration := 0.0


func _init(time := 0.0, button := 1, note_type := Type.TAP, hold_time := 0.0) -> void:
	time_position = time
	button_id = button
	type = note_type
	duration = hold_time


func is_hold() -> bool:
	return type == Type.HOLD


func get_end_time() -> float:
	return time_position + duration


## A copy that starts this many seconds later.
func copy(shift := 0.0) -> RhythmNote:
	return RhythmNote.new(time_position + shift, button_id, type, duration)


## Shortens a hold so that it ends by this time.
func trim(end: float) -> void:
	duration = clampf(end - time_position, 0.0, duration)
