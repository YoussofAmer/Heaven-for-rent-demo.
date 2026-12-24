class_name RhythmSong
extends Resource
## A fast and a slow track, each with its own beatmap. Charts are written in beats (see songs/tired_reaper.gd)
## and converted to seconds here.

@export var fast_stream: AudioStream
@export var slow_stream: AudioStream
## Used to change tracks on a beat. Offsets are the seconds of audio before beat 0.
@export var fast_bpm := 120.0
@export var fast_offset := 0.0
@export var slow_bpm := 120.0
@export var slow_offset := 0.0
@export var fast_map: Array[RhythmNote] = []
## Times count from the start of the slow track.
@export var slow_map: Array[RhythmNote] = []


## Builds a song from a chart script in res://songs/.
static func from_chart(chart: Script) -> RhythmSong:
	var data := chart.get_script_constant_map()
	var song := RhythmSong.new()
	song.fast_stream = load(data.FAST_MUSIC)
	song.slow_stream = load(data.SLOW_MUSIC)
	song.fast_bpm = data.FAST_BPM
	song.fast_offset = data.FAST_OFFSET
	song.slow_bpm = data.SLOW_BPM
	song.slow_offset = data.SLOW_OFFSET
	song.fast_map = build_map(data.FAST_MAP, data.FAST_BPM, data.FAST_OFFSET)
	song.slow_map = build_map(data.SLOW_MAP, data.SLOW_BPM, data.SLOW_OFFSET)
	return song


## Converts [beat, button], [beat, button, type] or [beat, button, HOLD, beats to hold] rows
## into notes sorted by time.
static func build_map(rows: Array, bpm: float, offset := 0.0) -> Array[RhythmNote]:
	var notes: Array[RhythmNote] = []
	for row: Array in rows:
		var type: RhythmNote.Type = row[2] if row.size() > 2 else RhythmNote.Type.TAP
		var duration: float = row[3] * 60.0 / bpm if row.size() > 3 else 0.0
		notes.append(RhythmNote.new(offset + row[0] * 60.0 / bpm, row[1], type, duration))
	notes.sort_custom(func(a: RhythmNote, b: RhythmNote) -> bool:
		return a.time_position < b.time_position)
	return notes


## Returns a description of each mistake in the song.
func get_errors() -> PackedStringArray:
	var errors: PackedStringArray = []
	errors.append_array(_get_map_errors("FAST", fast_map, fast_stream))
	errors.append_array(_get_map_errors("SLOW", slow_map, slow_stream))
	return errors


static func _get_map_errors(
		speed: String, map: Array[RhythmNote], stream: AudioStream) -> PackedStringArray:
	var errors: PackedStringArray = []
	var map_name := speed + "_MAP"
	if not stream:
		errors.append(speed + "_MUSIC is missing")
	if map.is_empty():
		errors.append(map_name + " is empty")
	for note in map:
		if note.button_id < 1 or note.button_id > 4:
			errors.append("%s has a note on button %d" % [map_name, note.button_id])
		if note.is_hold() != (note.duration > 0.0):
			errors.append("%s has a note at %.2fs that needs both HOLD and a length" % [map_name, note.time_position])
		for other in map:
			if (other != note and other.button_id == note.button_id
					and other.time_position >= note.time_position
					and other.time_position <= note.get_end_time()):
				errors.append("%s has overlapping notes on button %d at %.2fs" % [
						map_name, note.button_id, other.time_position])
		if note.time_position < 0.0 or (stream and note.get_end_time() > stream.get_length()):
			errors.append("%s has a note at %.2fs, outside the music" % [map_name, note.time_position])
	return errors
