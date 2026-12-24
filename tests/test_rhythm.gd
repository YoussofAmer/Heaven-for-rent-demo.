extends Node
## Plays a silent 20-second song with a perfect bot and checks timing, the breath and the
## result. It runs in real time. Run with:
##   godot --headless --path . res://tests/test_rhythm.tscn
## Add "--max-fps 30" to check that a low frame rate changes nothing.

const SONG_LENGTH := 20.0
## Falls between two notes, so the swap does not remove one that is due.
const BREATH_AT := 2.12

var _failures := 0
var _bot_enabled := true
var _hits: Array[RhythmNote] = []
var _misses := 0
## Song times at which the beatmap changed.
var _changes: Array[float] = []
var _drift_total := 0.0
var _drift_samples := 0
## The most the slow track was ever out of step with its notes, in seconds.
var _slow_error := 0.0
var _slow_samples := 0
var _breath_taken := false
## The lowest volume of the louder track, and samples with both audible, in each crossfade.
var _fade_low := [1.0, 1.0]
var _fade_samples := [0, 0]

@onready var _game: RhythmGame = preload("res://scenes/rhythm_game.tscn").instantiate()


func _ready() -> void:
	add_child(_game)
	_game.manager.note_hit.connect(
			func(note: RhythmNote, _judgement: RhythmManager.Judgement) -> void: _hits.append(note))
	_game.manager.note_missed.connect(func(_note: RhythmNote) -> void: _misses += 1)
	_game.manager.note_spawned.connect(_on_note_spawned)
	_game.manager.map_changed.connect(
			func(_is_slow: bool) -> void: _changes.append(_game.manager.clock.time))
	await _test_breath()
	_check(_fade_samples.min() > 5, "both tracks are heard in each crossfade (%s)" % [_fade_samples])
	_check(_fade_low.min() > 0.9, "the crossfades do not dip (%s)" % [_fade_low])
	await _test_breath_at_end()
	await _test_holds()
	await _test_hold_into_breath()
	await _test_failure()
	print("FAILED: %d" % _failures if _failures else "All rhythm tests passed.")
	get_tree().quit(1 if _failures else 0)


func _process(_delta: float) -> void:
	var manager := _game.manager
	if manager.state != RhythmManager.State.PLAYING:
		return
	var now := manager.clock.update()
	if now > 1.0 and manager.clock.player.playing:
		_drift_total += absf(manager.clock.get_audio_time() - now)
		_drift_samples += 1
	if _changes.size() == 1 and now > _changes[0] + 1.0 and now < _changes[0] + 13.5:
		_slow_error = maxf(_slow_error, absf(manager.clock.player.get_playback_position()
				- manager.slow_player.get_playback_position() - manager._slow_shift))
		_slow_samples += 1
		_check(manager.slow_player.volume_linear > 0.99 and manager.clock.player.volume_linear < 0.01,
				"only the slow track is heard during a breath")
	if manager.is_breathing() and manager.slow_player.playing:
		var fast_volume := manager.clock.player.volume_linear
		var slow_volume := manager.slow_player.volume_linear
		if fast_volume > 0.05 and slow_volume > 0.05:
			var fade := 0 if _changes.size() % 2 == 0 else 1
			_fade_samples[fade] += 1
			_fade_low[fade] = minf(_fade_low[fade], sqrt(fast_volume ** 2 + slow_volume ** 2))
	if not _bot_enabled:
		return
	if not _breath_taken and now >= BREATH_AT:
		_breath_taken = true
		var on_screen := manager._active.duplicate()
		manager.take_a_breath()
		manager.take_a_breath()  # The second call must be ignored.
		_check(on_screen and manager._active == on_screen, "a breath keeps the notes on screen")
	for note: RhythmNote in manager._active.duplicate():
		if note.time_position <= now:
			manager.press_button(note.button_id)


## Notes must scroll in from the top, even when the map changes.
func _on_note_spawned(note: RhythmNote) -> void:
	var manager := _game.manager
	if _breath_taken:
		var lead := note.time_position - manager.clock.time
		_check(lead > manager.approach_time - 0.1, "no note pops up part way down (%.2fs)" % lead)


func _test_breath() -> void:
	# Fast notes use button 1 and slow notes button 2, so hits show which map was active.
	var song := _make_song(SONG_LENGTH)
	var success := await _game.play(song)
	_check(success, "a perfect run succeeds")
	_check(_misses == 0, "a perfect run has no misses (%d)" % _misses)
	# An average, because single audio readings jitter.
	var drift := _drift_total / maxi(_drift_samples, 1)
	_check(_drift_samples > 0 and drift < 0.02, "the clock follows the audio (off by %.3fs)" % drift)
	_check(_slow_samples > 0 and _slow_error < 0.03,
			"the slow track matches its notes (off by %.3fs)" % _slow_error)
	_check(not _game.manager.slow_player.playing and _game.manager.clock.player.volume_linear > 0.99,
			"the fast track returns after a breath")
	_check(_changes.size() == 2, "the map changes twice (%d)" % _changes.size())
	if _changes.size() != 2:
		return
	# The manager keeps the times of the last breath. Fast beats are 0.25 seconds apart.
	var start := _game.manager._breath_start
	_check(is_equal_approx(start, snappedf(start, 0.25)), "the breath starts on a beat (%.3fs)" % start)
	# Headless audio moves in steps of up to 0.1 seconds, so the change can be that late.
	_check(absf(_changes[0] - start) < 0.12, "the map changes on time (%.3fs)" % _changes[0])
	var end := start + RhythmManager.BREATH_DURATION
	_check(absf(_changes[1] - end) < 0.12, "a breath lasts 15s (%.3fs)" % (_changes[1] - start))
	for note in _hits:
		var in_breath := note.time_position >= start and note.time_position < end
		_check(note.button_id == (2 if in_breath else 1), "right map at %.2fs" % note.time_position)
	var expected := song.fast_map.filter(func(note: RhythmNote) -> bool:
		return note.time_position < start or note.time_position >= end).size()
	var fast_hits := _hits.filter(func(note: RhythmNote) -> bool: return note.button_id == 1).size()
	_check(fast_hits == expected, "no fast notes are lost (%d of %d)" % [fast_hits, expected])
	print("breath %.3fs, average drift %.4fs, slow track off by %.4fs, %d hits" % [
			_changes[1] - start, drift, _slow_error, _hits.size()])


## The song ends during the breath, while more slow notes are still to come. The level must
## end with it.
func _test_breath_at_end() -> void:
	_changes.clear()
	_breath_taken = false
	_misses = 0
	var times: Array[int] = []
	var add_time := func(_success := true) -> void: times.append(Time.get_ticks_msec())
	_game.manager.song_started.connect(add_time)
	_game.manager.song_finished.connect(add_time)
	await _game.play(_make_song(6.0))
	_game.manager.song_started.disconnect(add_time)
	_game.manager.song_finished.disconnect(add_time)
	var length := (times[1] - times[0]) / 1000.0
	_check(_changes.size() == 2, "a breath was taken (%d)" % _changes.size())
	_check(absf(length - 6.0) < 0.4, "a breath does not make the level longer (%.2fs)" % length)
	_check(_misses == 0, "notes after the end of the song are not misses (%d)" % _misses)


## The first hold is kept down to its end. The second is let go half way.
func _test_holds() -> void:
	var manager := _game.manager
	var song := _make_song(5.0)
	const HOLD := RhythmNote.Type.HOLD
	song.fast_map = RhythmSong.build_map([[6, 1, HOLD, 4], [8, 3], [12, 2, HOLD, 4]], 240.0)
	_check(song.get_errors().is_empty(), "a chart with holds is valid (%s)" % song.get_errors())
	var bad := _make_song(4.0)
	bad.fast_map = RhythmSong.build_map([[2, 1, HOLD, 4], [4, 1]], 240.0)
	_check(bad.get_errors().size() == 1, "a note inside a hold on the same button is an error")
	_breath_taken = true
	_misses = 0
	var ended: Array[bool] = []
	var times: Array[float] = []
	var on_ended := func(_note: RhythmNote, completed: bool) -> void:
		ended.append(completed)
		times.append(manager.clock.time)
	manager.hold_ended.connect(on_ended)
	var let_go := func(note: RhythmNote, _judgement: RhythmManager.Judgement) -> void:
		if note.button_id == 2:
			await get_tree().create_timer(0.4).timeout
			manager.release_button(2)
	manager.note_hit.connect(let_go)
	await _game.play(song)
	manager.hold_ended.disconnect(on_ended)
	manager.note_hit.disconnect(let_go)
	_check(ended == [true, false], "a hold counts only when kept down (%s)" % [ended])
	_check(times.size() == 2 and absf(times[0] - 2.5) < 0.12, "a hold ends on time (%s)" % [times])
	_check(_misses == 0, "notes can be hit during a hold (%d missed)" % _misses)
	# Three presses and one of two holds, so 4 of 5 points if every press is perfect.
	var accuracy := manager.get_accuracy()
	_check(accuracy > 0.5 and accuracy < 0.81, "letting go costs accuracy (%.2f)" % accuracy)


## A hold already on screen must end before the slow notes arrive.
func _test_hold_into_breath() -> void:
	var manager := _game.manager
	var song := _make_song(6.0)
	song.fast_map = RhythmSong.build_map([[10, 1, RhythmNote.Type.HOLD, 10]], 240.0)
	_breath_taken = false
	var ends: Array[float] = []
	var on_ended := func(note: RhythmNote, completed: bool) -> void:
		ends.append(note.get_end_time() if completed else -1.0)
	manager.hold_ended.connect(on_ended)
	await _game.play(song)
	manager.hold_ended.disconnect(on_ended)
	_check(ends.size() == 1 and ends[0] > 2.5 and ends[0] < manager._breath_start,
			"a breath cuts a hold short (%s)" % [ends])
	_check(is_equal_approx(song.fast_map[0].duration, 2.5), "the song itself is not changed")


func _test_failure() -> void:
	_bot_enabled = false
	_breath_taken = false
	_check(not await _game.play(_make_song(3.0)), "missing every note fails the order")
	_check(not _game.get_node("Box").visible, "the box closes")


func _make_song(length: float) -> RhythmSong:
	var song := RhythmSong.new()
	var silence := AudioStreamWAV.new()
	silence.mix_rate = 22050
	var data := PackedByteArray()
	data.resize(int(length * 22050))
	silence.data = data
	song.fast_stream = silence
	song.slow_stream = silence
	var fast: Array = []
	var slow: Array = []
	for i in range(2, int(length * 4) - 2):
		fast.append([i, 1])
		if i % 4 == 2:
			slow.append([i / 2.0, 2])
	song.fast_bpm = 240.0
	song.slow_bpm = 120.0
	# Room before beat 0 for the slow track to fade in.
	song.slow_offset = 2.0
	song.fast_map = RhythmSong.build_map(fast, 240.0)
	song.slow_map = RhythmSong.build_map(slow, 120.0, 2.0).filter(
			func(note: RhythmNote) -> bool: return note.time_position < length)
	return song


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		printerr("FAIL: " + what)
