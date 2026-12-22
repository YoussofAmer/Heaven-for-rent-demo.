class_name RhythmManager
extends Node
## The rules of the rhythm game: when notes spawn, what counts as a hit, and which
## track and beatmap are active. It draws nothing; RhythmBox listens to its signals.

signal song_started
signal note_spawned(note: RhythmNote)
signal note_hit(note: RhythmNote, judgement: Judgement)
signal note_missed(note: RhythmNote)
## Upcoming notes were withdrawn by a beatmap swap. They do not count as misses.
signal notes_cleared
signal button_pressed(button_id: int)
signal map_changed(is_slow: bool)
## The music ended. This is the "Game Over / Success" signal.
signal song_finished(success: bool)

enum State { IDLE, PLAYING }
enum Judgement { GOOD, PERFECT }

const ACTIONS: Array[StringName] = [&"rhythm_1", &"rhythm_2", &"rhythm_3", &"rhythm_4"]
const BREATH_ACTION := &"rhythm_breath"
const BREATH_DURATION := 15.0
## Notes closer than this when a breath starts are left out, so none appear on top of the zones.
const SWAP_GRACE := 0.4
## Seconds to crossfade between the two tracks.
const MUSIC_FADE := 0.15
const PERFECT_WINDOW := 0.05
const GOOD_WINDOW := 0.11
const GOOD_SCORE := 0.6

@export var clock: SongClock
## Plays the slow track during a breath. The fast one is on the clock's player.
@export var slow_player: AudioStreamPlayer
## Seconds a note is visible before it reaches its hit zone.
@export var approach_time := 1.2
## Accuracy needed for the order to succeed.
@export_range(0.0, 1.0) var success_accuracy := 0.6

var state := State.IDLE
var combo := 0

var _song: RhythmSong
var _queue: Array[RhythmNote] = []
var _next := 0
## Notes on screen, earliest first.
var _active: Array[RhythmNote] = []
var _breath_end := -1.0
## Where the next breath picks up the slow track.
var _slow_position := 0.0
## Add this to a time in the slow track to get the time on the clock.
var _slow_shift := 0.0
var _fade: Tween
var _score := 0.0
var _max_score := 0.0


func _ready() -> void:
	clock.player.finished.connect(_on_music_finished)


func _process(_delta: float) -> void:
	if state != State.PLAYING:
		return
	var now := clock.update()
	if is_breathing() and now >= _breath_end:
		_slow_position = _breath_end - _slow_shift
		_breath_end = -1.0
		_fade_music(false)
		map_changed.emit(false)
	while _next < _queue.size() and _queue[_next].time_position <= now + approach_time:
		_active.append(_queue[_next])
		note_spawned.emit(_queue[_next])
		_next += 1
	while _active and _active[0].time_position < now - GOOD_WINDOW:
		_miss(_active.pop_front())


func _unhandled_input(event: InputEvent) -> void:
	if state != State.PLAYING:
		return
	if event.is_action_pressed(BREATH_ACTION):
		take_a_breath()
		get_viewport().set_input_as_handled()
		return
	for i in ACTIONS.size():
		if event.is_action_pressed(ACTIONS[i]):
			press_button(i + 1)
			get_viewport().set_input_as_handled()


func start(song: RhythmSong) -> void:
	_song = song
	_queue = song.fast_map.duplicate()
	_next = 0
	_active.clear()
	_breath_end = -1.0
	_score = 0.0
	_max_score = 0.0
	combo = 0
	if _fade:
		_fade.kill()
	slow_player.stop()
	slow_player.stream = song.slow_stream
	_slow_position = 0.0
	clock.player.volume_linear = 1.0
	clock.start(song.fast_stream)
	state = State.PLAYING
	song_started.emit()


## Swaps to the slow track and map for BREATH_DURATION seconds, then back to the fast ones.
## The fast track keeps running silently, so the clock never stops and a breath skips
## BREATH_DURATION seconds of it.
## Does nothing if a breath is already under way.
func take_a_breath() -> void:
	if state != State.PLAYING or is_breathing():
		return
	var now := clock.update()
	_breath_end = now + BREATH_DURATION
	_start_slow_music()
	# The return is decided here too, by note time. That makes the swap back exact, and lets
	# the first fast notes scroll in early instead of popping up when the breath ends.
	# Slow notes due after the fast track ends could never be hit, so leave them out.
	var last_hit_time := _song.fast_stream.get_length() - GOOD_WINDOW
	_queue = _get_slow_notes(now + SWAP_GRACE, minf(_breath_end, last_hit_time))
	_queue.append_array(_notes_between(_song.fast_map, _breath_end, INF))
	_next = 0
	_active.clear()
	notes_cleared.emit()
	map_changed.emit(true)


func press_button(button_id: int) -> void:
	button_pressed.emit(button_id)
	var now := clock.update()
	for note in _active:
		if note.button_id == button_id and absf(note.time_position - now) <= GOOD_WINDOW:
			_hit(note, absf(note.time_position - now))
			return


func is_breathing() -> bool:
	return _breath_end >= 0.0


func get_breath_left() -> float:
	return maxf(0.0, _breath_end - clock.time) if is_breathing() else 0.0


## From 0 to 1, counting the notes judged so far.
func get_accuracy() -> float:
	return _score / _max_score if _max_score > 0.0 else 0.0


func _hit(note: RhythmNote, error: float) -> void:
	var judgement := Judgement.PERFECT if error <= PERFECT_WINDOW else Judgement.GOOD
	_active.erase(note)
	_max_score += _get_worth(note)
	_score += _get_worth(note) * (1.0 if judgement == Judgement.PERFECT else GOOD_SCORE)
	combo += 1
	note_hit.emit(note, judgement)


func _miss(note: RhythmNote) -> void:
	_max_score += _get_worth(note)
	combo = 0
	note_missed.emit(note)


func _get_worth(note: RhythmNote) -> float:
	return 2.0 if note.type == RhythmNote.Type.ACCENT else 1.0


func _notes_between(map: Array[RhythmNote], from: float, to: float) -> Array[RhythmNote]:
	return map.filter(func(note: RhythmNote) -> bool:
		return note.time_position >= from and note.time_position < to)


## The slow notes heard between two clock times, moved from slow track time to clock time.
func _get_slow_notes(from: float, to: float) -> Array[RhythmNote]:
	var notes: Array[RhythmNote] = []
	for note in _notes_between(_song.slow_map, from - _slow_shift, to - _slow_shift):
		notes.append(RhythmNote.new(note.time_position + _slow_shift, note.button_id, note.type))
	return notes


## Each breath continues the slow track, or restarts it when too little is left.
func _start_slow_music() -> void:
	if _slow_position + BREATH_DURATION > _song.slow_stream.get_length():
		_slow_position = 0.0
	slow_player.volume_linear = 0.0
	slow_player.play(_slow_position)
	# Both tracks continue from these positions in the next audio mix, so this is exact.
	_slow_shift = clock.player.get_playback_position() - _slow_position
	_fade_music(true)


func _fade_music(to_slow: bool) -> void:
	if _fade:
		_fade.kill()
	_fade = create_tween().set_parallel()
	_fade.tween_property(clock.player, "volume_linear", 0.0 if to_slow else 1.0, MUSIC_FADE)
	_fade.tween_property(slow_player, "volume_linear", 1.0 if to_slow else 0.0, MUSIC_FADE)
	if not to_slow:
		_fade.chain().tween_callback(slow_player.stop)


func _on_music_finished() -> void:
	if state != State.PLAYING:
		return
	for note in _active:
		_miss(note)
	_active.clear()
	state = State.IDLE
	if is_breathing():
		_breath_end = -1.0
		_fade_music(false)
		map_changed.emit(false)
	song_finished.emit(get_accuracy() >= success_accuracy)
