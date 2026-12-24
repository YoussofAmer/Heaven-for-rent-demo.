extends Menu
## Edits GameState.settings. Changes apply at once and are saved on close.


func _ready() -> void:
	super()
	_bind_slider(%TextSpeed, "text_speed")
	_bind_slider(%AutoDelay, "auto_delay")
	_bind_slider(%MusicVolume, "music_volume")
	_bind_slider(%SfxVolume, "sfx_volume")
	_bind_toggle(%SkipUnseen, "skip_unseen")
	_bind_toggle(%Fullscreen, "fullscreen")
	_bind_toggle(%VSync, "vsync")


func _exit_tree() -> void:
	super()
	GameState.save_persistent()


func _bind_slider(slider: HSlider, key: String) -> void:
	slider.value = GameState.settings[key]
	slider.value_changed.connect(_change.bind(key))


func _bind_toggle(toggle: CheckButton, key: String) -> void:
	toggle.button_pressed = GameState.settings[key]
	toggle.toggled.connect(_change.bind(key))


func _change(value: Variant, key: String) -> void:
	GameState.settings[key] = value
	GameState.apply_settings()
