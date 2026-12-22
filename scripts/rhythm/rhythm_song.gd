class_name RhythmSong
extends Resource
## A track with its two beatmaps. Charts are written in beats (see songs/tired_mailman.gd)
## and converted to seconds here.

@export var stream: AudioStream
@export var fast_map: Array[RhythmNote] = []
@export var slow_map: Array[RhythmNote] = []


## Builds a song from a chart script in res://songs/.
static func from_chart(chart: Script) -> RhythmSong:
	var data := chart.get_script_constant_map()
	var song := RhythmSong.new()
	song.stream = load(data.MUSIC)
	song.fast_map = build_map(data.FAST_MAP, data.FAST_BPM, data.OFFSET)
	song.slow_map = build_map(data.SLOW_MAP, data.SLOW_BPM, data.OFFSET)
	return song


## Converts [beat, button] or [beat, button, type] rows into notes sorted by time.
static func build_map(rows: Array, bpm: float, offset := 0.0) -> Array[RhythmNote]:
	var notes: Array[RhythmNote] = []
	for row: Array in rows:
		var type: RhythmNote.Type = row[2] if row.size() > 2 else RhythmNote.Type.TAP
		notes.append(RhythmNote.new(offset + row[0] * 60.0 / bpm, row[1], type))
	notes.sort_custom(func(a: RhythmNote, b: RhythmNote) -> bool:
		return a.time_position < b.time_position)
	return notes


## Returns a description of each mistake in the song.
func get_errors() -> PackedStringArray:
	var errors: PackedStringArray = []
	if not stream:
		errors.append("the music is missing")
	for map: Array[RhythmNote] in [fast_map, slow_map]:
		var map_name := "FAST_MAP" if map == fast_map else "SLOW_MAP"
		if map.is_empty():
			errors.append(map_name + " is empty")
		for note in map:
			if note.button_id < 1 or note.button_id > 4:
				errors.append("%s has a note on button %d" % [map_name, note.button_id])
			if note.time_position < 0.0 or (stream and note.time_position > stream.get_length()):
				errors.append("%s has a note at %.2fs, outside the music" % [map_name, note.time_position])
	return errors
