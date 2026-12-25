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
	_test_shown_name()
	_test_highlights()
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


func _test_shown_name() -> void:
	var story := StoryScript.new()
	story.parse("reaper (Customer) [sad]: Hi\nreaper (Customer): Hi\nreaper [sad]: Hi")
	var hidden := story.commands[0]
	_check(hidden.speaker == "reaper" and hidden.shown_name == "Customer"
			and hidden.expression == "sad" and hidden.text == "Hi", "a speaker can have another name")
	_check(story.commands[1].shown_name == "Customer" and story.commands[1].expression == "",
			"another name works without an expression")
	_check(story.commands[2].shown_name == "" and story.commands[2].expression == "sad",
			"the other name is optional")


func _test_highlights() -> void:
	var red := "[color=#%s]" % StoryScript.HIGHLIGHT_COLOR
	_check(StoryScript.apply_highlights("The *old key* and *map*.")
			== "The %sold key[/color] and %smap[/color]." % [red, red], "*text* is highlighted")
	_check(StoryScript.apply_highlights("2 * 3 * 4") == "2 * 3 * 4", "spaced asterisks are kept")
	var story := StoryScript.new()
	story.parse("=== start\n*Run!* he said.\n*Everything is lost.*\nyou: A *key*?\n* Take the *key* -> start\n*Leave -> start")
	_check(story.errors.is_empty(), "highlights are not mistaken for choices")
	_check(story.commands[0].type == "say" and story.commands[1].type == "say",
			"a line can start with a highlight")
	_check(story.commands[2].speaker == "you", "dialogue can have a highlight")
	_check(story.commands[3].options.size() == 2 and story.commands[3].options[0].text == "Take the *key*",
			"a choice can have a highlight")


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
