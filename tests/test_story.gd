extends Node
## Checks the story for mistakes, then checks playing, saving and loading. Run with:
##   godot --headless --path . res://tests/test_story.tscn
## Uses its own save folder, so real saves are not touched.

const GAME := preload("res://scenes/game.tscn")

var _failures := 0


func _ready() -> void:
	GameState.save_dir = "user://test_saves"
	GameState.settings.skip_unseen = true
	_test_parser()
	_test_story_files()
	await _test_save_and_load()
	for file in DirAccess.get_files_at(GameState.save_dir):
		DirAccess.remove_absolute(GameState.save_dir.path_join(file))
	DirAccess.remove_absolute(GameState.save_dir)
	print("FAILED: %d" % _failures if _failures else "All story tests passed.")
	get_tree().quit(1 if _failures else 0)


func _test_parser() -> void:
	var story := StoryScript.new()
	story.parse("@var a = 1\n=== start\nyou: Hi\n> Note: hi\n* A {if a > 0} -> start\n* B -> nowhere\n@oops x\n@set b = 1")
	story.validate()
	_check(story.commands[0].speaker == "you", "dialogue has a speaker")
	_check(story.commands[1].speaker == "" and story.commands[1].text == "Note: hi", "> forces narration")
	_check(story.commands[2].options.size() == 2, "choices are grouped")
	_check(story.commands[2].options[0].condition == "a > 0", "choice condition")
	_check(story.errors.size() == 3, "bad label, command and variable are reported")


func _test_story_files() -> void:
	var story := StoryScript.load_folder("res://story")
	for error in story.errors:
		_check(false, error)
	_check(story.labels.has("start"), "the story has a 'start' label")


## Plays to the first choice, saves, loads into a new game and compares the two.
func _test_save_and_load() -> void:
	var game := await _play_to_choice()
	if not game:
		return
	var before: Dictionary = game.get_save_data()
	GameState.write_save(1, before)
	game.free()
	GameState.load_slot(1)
	game = await _play_to_choice()
	if game:
		_check(game.get_save_data() == before, "loading restores the same state")
		game.free()


func _play_to_choice() -> Node:
	var game := GAME.instantiate()
	add_child(game)
	game.skip_button.button_pressed = true
	for frame in 5000:
		await get_tree().process_frame
		if game.choices.get_child_count() > 0:
			return game
	_check(false, "the story reaches a choice")
	return null


func _check(passed: bool, what: String) -> void:
	if not passed:
		_failures += 1
		printerr("FAIL: " + what)
