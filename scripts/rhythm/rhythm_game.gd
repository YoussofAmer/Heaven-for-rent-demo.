class_name RhythmGame
extends CanvasLayer
## Runs one customer order from start to finish: open the box, play the song, close the box.

@onready var manager: RhythmManager = $RhythmManager
@onready var _box: RhythmBox = $Box


## Call with await. Returns true when the order was a success.
func play(song: RhythmSong) -> bool:
	await _box.open()
	manager.start(song)
	var success: bool = await manager.song_finished
	await _box.close(success)
	return success
