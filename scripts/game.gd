extends Control
## Runs the story: reads commands one by one and drives the stage, text box and choices.

## Emitted every unpaused frame. The story waits on this rather than on SceneTree
## signals, so it stops while a menu is open and ends with the scene.
signal tick(delta: float)
signal choice_made(target: String)

const TITLE_SCENE := "res://scenes/title_screen.tscn"
const SAVE_MENU := preload("res://scenes/save_load_menu.tscn")
const SETTINGS_MENU := preload("res://scenes/settings_menu.tscn")
const HISTORY_MENU := preload("res://scenes/history_menu.tscn")
const SKIP_DELAY := 0.05
const HISTORY_LIMIT := 200

var story: StoryScript
var index := 0
var history: Array[Dictionary] = []

var _advance_requested := false
var _choosing := false
var _taking_order := false
## True until the line a save was made on has been shown again.
var _resuming := false

@onready var stage: Stage = $Stage
@onready var ui: Control = $UI
@onready var text_box: TextBox = $UI/TextBox
@onready var rhythm_game: RhythmGame = $RhythmGame
@onready var menus: CanvasLayer = $Menus
@onready var choices: VBoxContainer = $Choices
@onready var auto_button: Button = %Auto
@onready var skip_button: Button = %Skip


func _ready() -> void:
	%Log.pressed.connect(_open_history)
	%Save.pressed.connect(_open_save_menu.bind(true))
	%Load.pressed.connect(_open_save_menu.bind(false))
	%Settings.pressed.connect(func() -> void: menus.add_child(SETTINGS_MENU.instantiate()))
	%Menu.pressed.connect(_return_to_title)

	story = StoryScript.load_folder("res://story")
	for error in story.errors:
		push_error("Story error in " + error)

	GameState.variables = story.variables.duplicate(true)
	var save := GameState.take_pending_save()
	if save:
		_restore(save)
	else:
		index = story.labels.get("start", 0)
	text_box.hide()
	_run()


func _process(delta: float) -> void:
	tick.emit(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_open_save_menu(true)
	elif _taking_order:
		return
	elif event.is_action_pressed("vn_advance"):
		if ui.visible:
			_advance_requested = true
		else:
			ui.show()
	elif event.is_action_pressed("vn_hide_ui") and not _choosing:
		ui.visible = not ui.visible
	elif event.is_action_pressed("vn_history"):
		_open_history()
	else:
		return
	get_viewport().set_input_as_handled()


func _run() -> void:
	while index < story.commands.size():
		var command := story.commands[index]
		stage.instant = _is_skipping()
		match command.type:
			"say":
				await _say(command)
			"choice":
				var target := await _choose(command)
				if target:
					index = story.labels[target]
					continue
			"bg":
				await stage.set_background(command.id, command.time)
			"show":
				stage.show_character(command.id, command.expression, command.position)
			"hide":
				stage.hide_character(command.id)
			"music":
				Sound.play_music("" if command.id == "stop" else command.id)
			"sfx":
				Sound.play_sfx(command.id)
			"shake":
				await stage.shake()
			"wait":
				await _wait(command.time)
			"order":
				await _take_order(command.id)
			"set":
				_set_variable(command)
			"jump":
				index = story.labels.get(command.target, story.commands.size())
				continue
			"if":
				if StoryScript.evaluate(command.condition, GameState.variables):
					index = story.labels.get(command.target, story.commands.size())
					continue
			"end":
				break
		index += 1
	Sound.play_music("")
	get_tree().change_scene_to_file(TITLE_SCENE)


func _say(command: Dictionary) -> void:
	var text := _fill_in(command.text)
	var character := VNAssets.character(command.speaker) if command.speaker else null
	var speaker: String = character.display_name if character else command.speaker
	if command.shown_name:
		speaker = command.shown_name
	var color := character.name_color if character else Color.WHITE

	if command.expression and stage.is_on_stage(command.speaker):
		stage.show_character(command.speaker, command.expression)
	stage.highlight(command.speaker)
	text_box.show()
	text_box.show_line(speaker, color, text)
	if not _resuming:
		history.append({"speaker": speaker, "color": color, "text": text})
		if history.size() > HISTORY_LIMIT:
			history.pop_front()
	_resuming = false

	var seen := GameState.has_seen(command.text)
	if not seen and not GameState.settings.skip_unseen:
		skip_button.button_pressed = false

	_advance_requested = false
	while text_box.typing:
		text_box.type(await tick)
		if _take_advance() or _can_skip(seen):
			text_box.finish()

	var waited := 0.0
	var auto_time: float = GameState.settings.auto_delay + _strip_tags(text).length() * 0.03
	while not _take_advance():
		waited += await tick
		if _can_skip(seen) and waited >= SKIP_DELAY:
			break
		if auto_button.button_pressed and waited >= auto_time:
			break
	GameState.mark_seen(command.text)


## Returns the chosen label, or "" when no option is available.
func _choose(command: Dictionary) -> String:
	var available: Array[Dictionary] = []
	for option: Dictionary in command.options:
		if not option.condition or StoryScript.evaluate(option.condition, GameState.variables):
			available.append(option)
	if available.is_empty():
		push_warning("%s: no choice is available, continuing" % command.where)
		return ""

	# Keep the last line readable when a save is loaded straight into a choice.
	if _resuming and history:
		var last: Dictionary = history.back()
		text_box.show()
		text_box.show_line(last.speaker, last.color, last.text)
		text_box.finish()
	_resuming = false
	_choosing = true
	skip_button.button_pressed = false
	ui.show()
	autosave()

	for option in available:
		var button := Button.new()
		_set_choice_text(button, option.text)
		button.custom_minimum_size = Vector2(900, 80)
		button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		button.pressed.connect(func() -> void: choice_made.emit(option.target))
		choices.add_child(button)
	(choices.get_child(0) as Button).grab_focus()

	var target: String = await choice_made
	_choosing = false
	for button in choices.get_children():
		choices.remove_child(button)
		button.queue_free()
	return target


## Plays the rhythm game. The story reads the result from order_success and order_accuracy.
func _take_order(id: String) -> void:
	_taking_order = true
	skip_button.button_pressed = false
	ui.hide()
	Sound.play_music("")
	autosave()
	var song := RhythmSong.from_chart(load(VNAssets.song(id)))
	GameState.variables.order_success = await rhythm_game.play(song)
	GameState.variables.order_accuracy = roundi(rhythm_game.manager.get_accuracy() * 100.0)
	text_box.hide()
	ui.show()
	_taking_order = false


func _wait(time: float) -> void:
	_advance_requested = false
	while time > 0.0 and not _is_skipping() and not _take_advance():
		time -= await tick


func _set_variable(command: Dictionary) -> void:
	var value: Variant = StoryScript.evaluate(command.value, GameState.variables)
	match command.operator:
		"=":
			GameState.variables[command.name] = value
		"+=":
			GameState.variables[command.name] += value
		"-=":
			GameState.variables[command.name] -= value


## Buttons cannot colour part of their text, so a label on top shows any highlights.
func _set_choice_text(button: Button, text: String) -> void:
	if StoryScript.apply_highlights(text) == text:
		button.text = _fill_in(text)
		return
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.text = _fill_in(text)
	label.scroll_active = false
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	button.add_child(label)


## Colours *highlights* and replaces {variable} with its value.
func _fill_in(text: String) -> String:
	return StoryScript.apply_highlights(text).format(GameState.variables)


func _strip_tags(text: String) -> String:
	return RegEx.create_from_string("\\[.*?\\]").sub(text, "", true)


func _take_advance() -> bool:
	var requested := _advance_requested
	_advance_requested = false
	return requested


func _is_skipping() -> bool:
	return skip_button.button_pressed or Input.is_action_pressed("vn_skip")


func _can_skip(seen: bool) -> bool:
	return _is_skipping() and (seen or GameState.settings.skip_unseen)


func get_save_data() -> Dictionary:
	# Position is stored relative to a label, so editing one part of the
	# story does not shift saves made in another.
	var label := ""
	for candidate in story.labels:
		var position := story.labels[candidate]
		if position <= index and (not label or position > story.labels[label]):
			label = candidate
	return {
		"label": label,
		"offset": index - story.labels.get(label, 0),
		"variables": GameState.variables.duplicate(true),
		"stage": stage.get_state(),
		"music": Sound.current_music,
		"history": history.duplicate(true),
		"preview": _strip_tags(history.back().text) if history else "",
		# True when the current line is already in the history.
		"line_shown": story.commands[index].type in ["say", "choice"],
	}


func autosave() -> void:
	GameState.write_save(GameState.AUTOSAVE_SLOT, get_save_data())


func _restore(save: Dictionary) -> void:
	index = clampi(story.labels.get(save.label, 0) + save.offset, 0, story.commands.size() - 1)
	# Merging keeps defaults for variables added after the save was made.
	GameState.variables.merge(save.variables, true)
	history.assign(save.history)
	stage.restore(save.stage)
	Sound.play_music(save.music)
	_resuming = save.line_shown


func _open_save_menu(saving: bool) -> void:
	var menu := SAVE_MENU.instantiate()
	if saving:
		menu.save_data = get_save_data()
	menus.add_child(menu)


func _open_history() -> void:
	var menu := HISTORY_MENU.instantiate()
	menu.lines = history
	menus.add_child(menu)


func _return_to_title() -> void:
	autosave()
	Sound.play_music("")
	get_tree().change_scene_to_file(TITLE_SCENE)
