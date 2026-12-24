class_name RhythmManager
extends Node
## The rules of the rhythm game: when notes spawn, what counts as a hit, and which
## track and beatmap are active. It draws nothing; RhythmBox listens to its signals.

signal song_started
signal note_spawned(note: RhythmNote)
signal note_hit(note: RhythmNote, judgement: Judgement)
signal note_missed(note: RhythmNote)
## A held note is over. It is completed unless the button was let go too early.
signal hold_ended(note: RhythmNote, completed: bool)
signal button_pressed(button_id: int)
## The player took a breath. The slow track starts in this many seconds.
signal breath_taken(delay: float)
signal map_changed(is_slow: bool)
## The music ended. This is the "Game Over / Success" signal.
signal song_finished(success: bool)

enum State { IDLE, PLAYING }
enum Judgement { GOOD, PERFECT }
## WAITING is from the button press to the beat where the slow track starts. RETURNING is
## the end of the slow part, while the fast track fades back in.
enum Breath { NONE, WAITING, SLOW, RETURNING }

const ACTIONS: Array[StringName] = [&"rhythm_1", &"rhythm_2", &"rhythm_3", &"rhythm_4"]
const BREATH_ACTION := &"rhythm_breath"
const BREATH_DURATION := 15.0
## Seconds to crossfade back to the fast track, ending on the beat where the breath ends.
## The fade into a breath instead lasts from the button press to the beat it starts on.
const RETURN_FADE := 1.2
## The shortest crossfade, for when there is no time for a longer one.
const MIN_FADE := 0.3
## Where two maps join, notes on the same button are at least this far apart.
const MIN_REPEAT_TIME := 0.2
const PERFECT_WINDOW := 0.05
const GOOD_WINDOW := 0.11
const GOOD_SCORE := 0.6
## A hold still counts when let go this many seconds before its end. Letting go late is fine.
const HOLD_GRACE := 0.15
## Score for keeping a hold down, on top of the score for pressing it.
const HOLD_WORTH := 1.0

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
## Notes being held down, by button.
var _held: Dictionary[int, RhythmNote] = {}
var _breath := Breath.NONE
## Clock times, both on a beat of the fast track.
var _breath_start := 0.0
var _breath_end := 0.0
## Where the next breath picks up the slow track.
var _slow_position := 0.0
## Add this to a time in the slow track to get the time on the clock.
var _slow_shift := 0.0
## The volume fade running on each player.
var _fades: Dictionary[AudioStreamPlayer, Tween] = {}
var _score := 0.0
var _max_score := 0.0


func _ready() -> void:
	clock.player.finished.connect(_on_music_finished)


func _notification(what: int) -> void:
	# Buttons let go in a pause menu or another window send no event here.
	if what == NOTIFICATION_UNPAUSED:
		for button: int in _held.keys():
			if not Input.is_action_pressed(ACTIONS[button - 1]):
				release_button(button)
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		for button: int in _held.keys():
			release_button(button)


func _process(_delta: float) -> void:
	if state != State.PLAYING:
		return
	var now := clock.update()
	_update_breath()
	while _next < _queue.size() and _queue[_next].time_position <= now + approach_time:
		# A copy, because a breath can shorten a hold.
		var note := _queue[_next].copy()
		_active.append(note)
		note_spawned.emit(note)
		_next += 1
	while _active and _active[0].time_position < now - GOOD_WINDOW:
		_miss(_active.pop_front())
	for note: RhythmNote in _held.values():
		if now >= note.get_end_time():
			_end_hold(note, true)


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
		# Two keys can share a button, so check that none is still down.
		elif event.is_action_released(ACTIONS[i]) and not Input.is_action_pressed(ACTIONS[i]):
			release_button(i + 1)


func start(song: RhythmSong) -> void:
	_song = song
	_queue = song.fast_map.duplicate()
	_next = 0
	_active.clear()
	_held.clear()
	_breath = Breath.NONE
	_score = 0.0
	_max_score = 0.0
	combo = 0
	_stop_fades()
	slow_player.stop()
	slow_player.stream = song.slow_stream
	_slow_position = song.slow_offset
	clock.player.volume_linear = 1.0
	clock.start(song.fast_stream)
	state = State.PLAYING
	song_started.emit()


## Swaps to the slow track and map for about BREATH_DURATION seconds, then back to the fast
## ones. The tracks fade into each other, and both map swaps land on a beat. The first waits until the notes already on screen have
## been played, so the slow ones scroll in right behind them. The fast track keeps running
## silently, so the clock never stops and a breath skips that part of it.
## Holds never cross a swap; they are cut short just before it.
## Does nothing if a breath is already under way or the song is about to end.
func take_a_breath() -> void:
	if state != State.PLAYING or is_breathing():
		return
	var now := clock.update()
	var beat := 60.0 / _song.fast_bpm
	var start := (ceilf((now + approach_time - _song.fast_offset) / beat) * beat
			+ _song.fast_offset)
	# Slow notes due after the fast track ends could never be hit, so leave them out.
	var last_hit_time := _song.fast_stream.get_length() - GOOD_WINDOW
	if start >= last_hit_time:
		return
	_breath = Breath.WAITING
	_breath_start = start
	_breath_end = start + roundf(BREATH_DURATION / beat) * beat
	_choose_slow_position()
	_slow_shift = _breath_start - _slow_position

	var upcoming: Array[RhythmNote] = []
	for note in _queue.slice(_next):
		if note.time_position < _breath_start:
			upcoming.append(note.copy())
	for note: RhythmNote in _active + _held.values() + upcoming:
		note.trim(_breath_start - MIN_REPEAT_TIME)
	var slow_notes := _get_slow_notes(_breath_start, minf(_breath_end, last_hit_time))
	upcoming = _join_maps(upcoming, slow_notes)
	_queue.assign(_join_maps(upcoming, _notes_between(_song.fast_map, _breath_end, INF)))
	_next = 0
	breath_taken.emit(_breath_start - now)


func press_button(button_id: int) -> void:
	button_pressed.emit(button_id)
	var now := clock.update()
	for note in _active:
		if note.button_id == button_id and absf(note.time_position - now) <= GOOD_WINDOW:
			_hit(note, absf(note.time_position - now))
			return


func release_button(button_id: int) -> void:
	if button_id in _held:
		var note := _held[button_id]
		_end_hold(note, clock.update() >= note.get_end_time() - HOLD_GRACE)


func is_held(note: RhythmNote) -> bool:
	return _held.get(note.button_id) == note


func is_breathing() -> bool:
	return _breath != Breath.NONE


## True after a breath is taken, until the slow track starts.
func is_breath_waiting() -> bool:
	return _breath == Breath.WAITING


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
	if note.is_hold():
		_held[note.button_id] = note
	note_hit.emit(note, judgement)


func _end_hold(note: RhythmNote, completed: bool) -> void:
	_held.erase(note.button_id)
	_max_score += HOLD_WORTH
	if completed:
		_score += HOLD_WORTH
		combo += 1
	else:
		combo = 0
	hold_ended.emit(note, completed)


func _miss(note: RhythmNote) -> void:
	_max_score += _get_worth(note) + (HOLD_WORTH if note.is_hold() else 0.0)
	combo = 0
	note_missed.emit(note)


func _get_worth(note: RhythmNote) -> float:
	return 2.0 if note.type == RhythmNote.Type.ACCENT else 1.0


func _notes_between(map: Array[RhythmNote], from: float, to: float) -> Array[RhythmNote]:
	return map.filter(func(note: RhythmNote) -> bool:
		return note.time_position >= from and note.time_position < to)


## Puts one map after another. The first note after the join moves to a free button if its
## own was needed just before.
func _join_maps(before: Array[RhythmNote], after: Array[RhythmNote]) -> Array[RhythmNote]:
	if after:
		var first := after[0]
		var close_buttons: Array[int] = []
		for note: RhythmNote in _active + _held.values() + before + after.slice(1):
			var gap := maxf(note.time_position - first.get_end_time(),
					first.time_position - note.get_end_time())
			if gap < MIN_REPEAT_TIME:
				close_buttons.append(note.button_id)
		for offset in 4:
			var button := (first.button_id - 1 + offset) % 4 + 1
			if button not in close_buttons:
				after[0] = first.copy()
				after[0].button_id = button
				break
	return before + after


## The slow notes heard between two clock times, moved from slow track time to clock time.
func _get_slow_notes(from: float, to: float) -> Array[RhythmNote]:
	var notes: Array[RhythmNote] = []
	for note in _notes_between(_song.slow_map, from - _slow_shift, to - _slow_shift):
		var moved := note.copy(_slow_shift)
		moved.trim(to - MIN_REPEAT_TIME)
		notes.append(moved)
	return notes


## Each breath continues the slow track from the beat nearest to where the last one stopped,
## or restarts it when too little is left.
func _choose_slow_position() -> void:
	var beat := 60.0 / _song.slow_bpm
	_slow_position = (roundf((_slow_position - _song.slow_offset) / beat) * beat
			+ _song.slow_offset)
	if _slow_position + _breath_end - _breath_start > _song.slow_stream.get_length():
		_slow_position = _song.slow_offset


## Moves a breath through its stages. This compares with the playback position, not the
## clock, because that is the audio about to be mixed and the clock is what is heard now.
func _update_breath() -> void:
	var position := clock.player.get_playback_position()
	if _breath == Breath.WAITING:
		# The slow track plays ahead of its first beat here, if it has that much lead-in.
		if not slow_player.playing and position >= _slow_shift:
			slow_player.volume_linear = 0.0
			slow_player.play(position - _slow_shift)
			_crossfade(clock.player, slow_player, maxf(_breath_start - position, MIN_FADE))
		if position >= _breath_start:
			_breath = Breath.SLOW
			map_changed.emit(true)
	elif _breath == Breath.SLOW and position >= _breath_end - RETURN_FADE:
		_breath = Breath.RETURNING
		_crossfade(slow_player, clock.player, _breath_end - position)
	elif _breath == Breath.RETURNING and position >= _breath_end:
		_end_breath()


func _end_breath() -> void:
	_slow_position = _breath_end - _slow_shift
	_breath = Breath.NONE
	_stop_fades()
	slow_player.stop()
	clock.player.volume_linear = 1.0
	map_changed.emit(false)


## Fades one track into the other. The sine curves keep the loudness even half way through,
## where two straight fades would dip.
func _crossfade(from: AudioStreamPlayer, to: AudioStreamPlayer, duration: float) -> void:
	_stop_fades()
	_fade(from, 0.0, duration, Tween.EASE_IN)
	_fade(to, 1.0, duration, Tween.EASE_OUT)


func _fade(
		player: AudioStreamPlayer, volume: float, duration: float, easing: Tween.EaseType) -> void:
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(easing)
	tween.tween_property(player, "volume_linear", volume, duration)
	_fades[player] = tween


func _stop_fades() -> void:
	for tween: Tween in _fades.values():
		tween.kill()
	_fades.clear()


func _on_music_finished() -> void:
	if state != State.PLAYING:
		return
	for note in _active:
		_miss(note)
	_active.clear()
	for note: RhythmNote in _held.values():
		_end_hold(note, true)
	state = State.IDLE
	if is_breathing():
		_end_breath()
	song_finished.emit(get_accuracy() >= success_accuracy)
