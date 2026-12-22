class_name SongClock
extends Node
## Tells how far into the song the player is hearing, in seconds.
##
## The audio position alone only moves in steps, once per mixed chunk, which makes notes
## stutter. The system clock is smooth but can drift from the audio. This runs on the
## system clock and steers it toward the audio, so neither problem depends on frame rate.

## Beyond this many seconds apart, jump to the audio position instead of easing. Single
## audio readings can be tens of milliseconds off, so keep this well above that.
const SNAP_THRESHOLD := 0.1
## How quickly small differences are corrected, per second.
const CORRECTION_RATE := 4.0

@export var player: AudioStreamPlayer

var time := 0.0

var _last_ticks := 0
var _latency := 0.0


func _notification(what: int) -> void:
	# Time spent in a pause menu must not count.
	if what == NOTIFICATION_UNPAUSED:
		_last_ticks = Time.get_ticks_usec()


func start(stream: AudioStream) -> void:
	_latency = AudioServer.get_output_latency()
	player.stream = stream
	player.play()
	time = -_latency
	_last_ticks = Time.get_ticks_usec()


## Advances the clock and returns the current time. Safe to call many times per frame.
func update() -> float:
	var ticks := Time.get_ticks_usec()
	var elapsed := (ticks - _last_ticks) / 1_000_000.0
	_last_ticks = ticks
	time += elapsed
	if player.playing:
		var drift := get_audio_time() - time
		if absf(drift) > SNAP_THRESHOLD:
			time += drift
		else:
			time += drift * minf(1.0, elapsed * CORRECTION_RATE)
	return time


func get_audio_time() -> float:
	return player.get_playback_position() + AudioServer.get_time_since_last_mix() - _latency
