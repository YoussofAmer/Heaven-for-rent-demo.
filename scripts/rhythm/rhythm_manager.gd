class_name RhythmManager
extends Node
## The rules of the rhythm game: when notes spawn, what counts as a hit, and which
## beatmap is active. It draws nothing; RhythmBox listens to its signals.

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
const PERFECT_WINDOW := 0.05
const GOOD_WINDOW := 0.11
const GOOD_SCORE := 0.6

@export var clock: SongClock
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
var _score := 0.0
var _max_score := 0.0


func _ready() -> void:
	clock.player.finished.connect(_on_music_finished)


func _process(_delta: float) -> void:
	if state != State.PLAYING:
		return
	var now := clock.update()
	if is_breathing() and now >= _breath_end:
		_breath_end = -1.0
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
	clock.start(song.stream)
	state = State.PLAYING
	song_started.emit()


## Swaps to the slow map for BREATH_DURATION seconds of song time, then back to the fast one.
## Does nothing if a breath is already under way.
func take_a_breath() -> void:
	if state != State.PLAYING or is_breathing():
		return
	var now := clock.update()
	_breath_end = now + BREATH_DURATION
	# The return is decided here too, by note time. That makes the swap back exact, and lets
	# the first fast notes scroll in early instead of popping up when the breath ends.
	_queue = _notes_between(_song.slow_map, now + SWAP_GRACE, _breath_end)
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


func _on_music_finished() -> void:
	if state != State.PLAYING:
		return
	for note in _active:
		_miss(note)
	_active.clear()
	state = State.IDLE
	if is_breathing():
		_breath_end = -1.0
		map_changed.emit(false)
	song_finished.emit(get_accuracy() >= success_accuracy)
