class_name StoryScript
extends RefCounted
## Parses story text files into a flat list of commands. See README.md for the syntax.

## The colour of *highlighted* text.
const HIGHLIGHT_COLOR := "ff4040"

var commands: Array[Dictionary] = []
var labels: Dictionary[String, int] = {}
## Starting values, declared with "@var name = value". The order_ ones are set by "@order".
var variables: Dictionary = {"order_success": false, "order_accuracy": 0}
var errors: PackedStringArray = []

## Text between two asterisks that touch it, so "* choice" and "2 * 3" are not highlights.
static var _highlight := RegEx.create_from_string("\\*([^\\s*](?:[^*]*[^\\s*])?)\\*")

## speaker (shown name) [expression]: text
var _dialogue := RegEx.create_from_string("^(\\w+)(?:\\s*\\(([^()]+)\\))?(?:\\s*\\[(\\w+)\\])?:\\s+(.+)$")
var _choice := RegEx.create_from_string("^\\*\\s*(.+?)(?:\\s*\\{if\\s+(.+?)\\})?\\s*->\\s*(\\w+)$")
var _condition := RegEx.create_from_string("^(.+?)\\s*->\\s*(\\w+)$")
var _assignment := RegEx.create_from_string("^(\\w+)\\s*(=|\\+=|-=)\\s*(.+)$")


## Loads every .txt file in [param folder]. Labels are shared between files.
static func load_folder(folder: String) -> StoryScript:
	var story := StoryScript.new()
	for file in DirAccess.get_files_at(folder):
		if file.get_extension() == "txt":
			story.parse(FileAccess.get_file_as_string(folder.path_join(file)), file)
	story.validate()
	return story


## Evaluates an expression such as "trust >= 2 and has_key".
static func evaluate(text: String, values: Dictionary) -> Variant:
	var expression := Expression.new()
	if expression.parse(text, PackedStringArray(values.keys())) != OK:
		push_error("Bad expression '%s': %s" % [text, expression.get_error_text()])
		return null
	var result: Variant = expression.execute(values.values(), null, false)
	if expression.has_execute_failed():
		push_error("Bad expression '%s': %s" % [text, expression.get_error_text()])
		return null
	return result


## Turns *text* into coloured BBCode.
static func apply_highlights(text: String) -> String:
	return _highlight.sub(text, "[color=#%s]$1[/color]" % HIGHLIGHT_COLOR, true)


func parse(source: String, file := "story") -> void:
	var line_number := 0
	for raw_line in source.split("\n"):
		line_number += 1
		var line := raw_line.strip_edges()
		if line.is_empty() or line.begins_with("#"):
			continue
		var where := "%s:%d" % [file, line_number]
		if line.begins_with("==="):
			_parse_label(line.trim_prefix("===").strip_edges(), where)
		elif line.begins_with("@"):
			_parse_command(line.substr(1), where)
		elif line.begins_with("*") and not _starts_with_highlight(line):
			_parse_choice(line, where)
		else:
			_parse_text(line, where)
	# Never fall through from the end of one file into the next.
	_add({"type": "end"}, file)


## Checks jump targets, expressions, characters and assets. Problems go in [member errors].
func validate() -> void:
	for command in commands:
		var where: String = command.where
		match command.type:
			"say":
				if command.speaker and not VNAssets.character(command.speaker):
					_error(where, "unknown character '%s'" % command.speaker)
				if command.expression:
					_check_portrait(command.speaker, command.expression, where)
			"show":
				_check_portrait(command.id, command.expression, where)
			"bg":
				if command.id != "black" and not VNAssets.background(command.id):
					_error(where, "missing background '%s'" % command.id)
			"music":
				if command.id != "stop" and not VNAssets.music(command.id):
					_error(where, "missing music '%s'" % command.id)
			"sfx":
				if not VNAssets.sfx(command.id):
					_error(where, "missing sound '%s'" % command.id)
			"order":
				_check_song(command.id, where)
			"jump":
				_check_target(command.target, where)
			"if":
				_check_target(command.target, where)
				_check_expression(command.condition, where)
			"set":
				if not variables.has(command.name):
					_error(where, "variable '%s' needs an @var line" % command.name)
				_check_expression(command.value, where)
			"choice":
				for option: Dictionary in command.options:
					_check_target(option.target, where)
					if option.condition:
						_check_expression(option.condition, where)


func _starts_with_highlight(line: String) -> bool:
	var found := _highlight.search(line)
	return found != null and found.get_start() == 0


func _parse_label(label: String, where: String) -> void:
	if not label.is_valid_identifier():
		_error(where, "label '%s' must be one word" % label)
	elif labels.has(label):
		_error(where, "label '%s' is already used" % label)
	else:
		labels[label] = commands.size()


func _parse_text(line: String, where: String) -> void:
	# A leading ">" forces narration, for lines that would look like "name: text".
	var found := null if line.begins_with(">") else _dialogue.search(line)
	_add({
		"type": "say",
		"speaker": found.get_string(1) if found else "",
		"shown_name": found.get_string(2) if found else "",
		"expression": found.get_string(3) if found else "",
		"text": found.get_string(4) if found else line.trim_prefix(">").strip_edges(),
	}, where)


func _parse_choice(line: String, where: String) -> void:
	var found := _choice.search(line)
	if not found:
		_error(where, "expected '* text -> label'")
		return
	var option := {
		"text": found.get_string(1),
		"condition": found.get_string(2),
		"target": found.get_string(3),
	}
	# Consecutive "*" lines form one menu, unless a label separates them.
	var previous: Dictionary = commands.back() if commands else {}
	if previous.get("type") == "choice" and not labels.values().has(commands.size()):
		previous.options.append(option)
	else:
		_add({"type": "choice", "options": [option]}, where)


func _parse_command(line: String, where: String) -> void:
	var command := line.get_slice(" ", 0)
	var rest := line.trim_prefix(command).strip_edges()
	var args := rest.split(" ", false)
	if args.is_empty() and command not in ["shake", "end"]:
		_error(where, "@%s needs more information" % command)
		return
	match command:
		"bg":
			_add({"type": "bg", "id": args[0],
					"time": args[1].to_float() if args.size() > 1 else 0.6}, where)
		"show":
			var position := args[2] if args.size() > 2 else ""
			if position and not Stage.POSITIONS.has(position):
				_error(where, "unknown position '%s'" % position)
				return
			_add({"type": "show", "id": args[0], "position": position,
					"expression": args[1] if args.size() > 1 else "neutral"}, where)
		"hide", "music", "sfx", "order":
			_add({"type": command, "id": args[0]}, where)
		"wait":
			_add({"type": "wait", "time": args[0].to_float()}, where)
		"jump":
			_add({"type": "jump", "target": args[0]}, where)
		"shake", "end":
			_add({"type": command}, where)
		"if":
			var found := _condition.search(rest)
			if found:
				_add({"type": "if", "condition": found.get_string(1),
						"target": found.get_string(2)}, where)
			else:
				_error(where, "expected '@if condition -> label'")
		"var", "set":
			var found := _assignment.search(rest)
			if not found or (command == "var" and found.get_string(2) != "="):
				_error(where, "expected '@%s name = value'" % command)
			elif command == "var":
				variables[found.get_string(1)] = evaluate(found.get_string(3), {})
			else:
				_add({"type": "set", "name": found.get_string(1),
						"operator": found.get_string(2), "value": found.get_string(3)}, where)
		_:
			_error(where, "unknown command '@%s'" % command)


func _add(command: Dictionary, where: String) -> void:
	command.where = where
	commands.append(command)


func _error(where: String, message: String) -> void:
	errors.append("%s: %s" % [where, message])


func _check_target(target: String, where: String) -> void:
	if not labels.has(target):
		_error(where, "no label named '%s'" % target)


func _check_portrait(id: String, expression: String, where: String) -> void:
	if not VNAssets.portrait(id, expression):
		_error(where, "missing portrait '%s/%s'" % [id, expression])


func _check_song(id: String, where: String) -> void:
	var path := VNAssets.song(id)
	if not path:
		_error(where, "missing song '%s'" % id)
		return
	for error in RhythmSong.from_chart(load(path)).get_errors():
		_error(path, error)


func _check_expression(text: String, where: String) -> void:
	var expression := Expression.new()
	if expression.parse(text, PackedStringArray(variables.keys())) != OK:
		_error(where, "bad expression '%s'" % text)
		return
	expression.execute(variables.values(), null, false)
	if expression.has_execute_failed():
		_error(where, "bad expression '%s' (is every variable declared with @var?)" % text)
