class_name TextBox
extends PanelContainer
## Shows one line of dialogue with a typewriter effect.

var typing := false

var _progress := 0.0

@onready var _name: Label = %SpeakerName
@onready var _text: RichTextLabel = %DialogueText
@onready var _indicator: Label = %ContinueIndicator


func show_line(speaker: String, color: Color, text: String) -> void:
	# A space keeps the name's height reserved, so the text does not jump.
	_name.text = speaker if speaker else " "
	_name.modulate = color
	_text.text = text
	_text.visible_characters = 0
	_indicator.modulate.a = 0.0
	_progress = 0.0
	typing = true


func type(delta: float) -> void:
	_progress += delta * float(GameState.settings.text_speed)
	_text.visible_characters = int(_progress)
	if _text.visible_characters >= _text.get_total_character_count():
		finish()


func finish() -> void:
	_text.visible_characters = -1
	_indicator.modulate.a = 1.0
	typing = false
