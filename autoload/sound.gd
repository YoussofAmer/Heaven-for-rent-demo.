extends Node
## Plays looping, crossfaded music and one-shot sound effects.

const FADE_TIME := 1.0

var current_music := ""

var _music: AudioStreamPlayer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Pass "" to stop the music.
func play_music(id: String) -> void:
	if id == current_music:
		return
	current_music = id
	if _music:
		var old := _music
		_music = null
		var fade_out := old.create_tween()
		fade_out.tween_property(old, "volume_linear", 0.0, FADE_TIME)
		fade_out.tween_callback(old.queue_free)
	var path := VNAssets.music(id) if id else ""
	if path:
		_music = _create_player(path, &"Music")
		_music.finished.connect(_music.play)
		_music.volume_linear = 0.0
		_music.create_tween().tween_property(_music, "volume_linear", 1.0, FADE_TIME)


func play_sfx(id: String) -> void:
	var path := VNAssets.sfx(id)
	if path:
		var player := _create_player(path, &"SFX")
		player.finished.connect(player.queue_free)


func _create_player(path: String, bus: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.stream = load(path)
	player.bus = bus
	add_child(player)
	player.play()
	return player
