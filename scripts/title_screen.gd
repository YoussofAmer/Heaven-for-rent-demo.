extends Control

const GAME_SCENE := "res://scenes/game.tscn"
const LOAD_MENU := preload("res://scenes/save_load_menu.tscn")
const SETTINGS_MENU := preload("res://scenes/settings_menu.tscn")


func _ready() -> void:
	%GameTitle.text = ProjectSettings.get_setting("application/config/name").capitalize()
	var latest := GameState.get_latest_slot()
	%Continue.disabled = latest == -1
	%LoadGame.disabled = latest == -1
	%NewGame.pressed.connect(_start)
	%Continue.pressed.connect(func() -> void:
		GameState.load_slot(latest)
		_start())
	%LoadGame.pressed.connect(func() -> void: add_child(LOAD_MENU.instantiate()))
	%Settings.pressed.connect(func() -> void: add_child(SETTINGS_MENU.instantiate()))
	%Quit.pressed.connect(get_tree().quit)
	%Quit.visible = not OS.has_feature("web")
	(%NewGame if latest == -1 else %Continue).grab_focus()


func _start() -> void:
	get_tree().change_scene_to_file(GAME_SCENE)
