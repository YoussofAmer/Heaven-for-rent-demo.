extends Menu
## Lists the lines shown so far.

var lines: Array[Dictionary] = []


func _ready() -> void:
	super()
	var text: RichTextLabel = %Lines
	for line in lines:
		if line.speaker:
			text.append_text("[color=#%s]%s[/color]\n" % [line.color.to_html(false), line.speaker])
		text.append_text(line.text + "\n\n")
