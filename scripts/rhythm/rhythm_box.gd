class_name RhythmBox
extends PanelContainer
## Draws the rhythm game inside an Undertale-style box, from RhythmManager's signals.

const NOTE_SIZE := Vector2(110, 22)
const ACCENT_COLOR := Color("ffd34d")
## The bar behind a note that must be held.
const TRAIL_WIDTH := 70.0
const TRAIL_ALPHA := 0.45
const BREATH_BORDER := Color("7fd8ff")
const OPEN_TIME := 0.35
const RESULT_TIME := 1.8

@export var manager: RhythmManager

var _note_views: Dictionary[RhythmNote, ColorRect] = {}
var _judgement_tween: Tween

@onready var _notes: Control = %Notes
@onready var _zones: Array[HitZone] = [%HitZone1, %HitZone2, %HitZone3, %HitZone4]
@onready var _contents: Control = %Contents
@onready var _judgement: Label = %Judgement
@onready var _combo: Label = %Combo
@onready var _accuracy: Label = %Accuracy
@onready var _breath_button: Button = %BreathButton
@onready var _result: Label = %Result


func _ready() -> void:
	manager.note_spawned.connect(_on_note_spawned)
	manager.note_hit.connect(_on_note_hit)
	manager.note_missed.connect(_on_note_missed)
	manager.hold_ended.connect(_on_hold_ended)
	manager.button_pressed.connect(func(id: int) -> void: _zones[id - 1].show_press())
	manager.breath_taken.connect(_fade_border.bind(BREATH_BORDER))
	manager.map_changed.connect(_on_map_changed)
	_breath_button.pressed.connect(manager.take_a_breath)
	hide()


func _process(_delta: float) -> void:
	if manager.state != RhythmManager.State.PLAYING:
		return
	# Position comes straight from song time, so a slow frame never pushes notes off beat.
	for note in _note_views:
		_place_note(note)
	_combo.text = "Combo %d" % manager.combo
	_accuracy.text = "Brew %d%%" % roundi(manager.get_accuracy() * 100.0)
	_breath_button.disabled = manager.is_breathing()
	if manager.is_breath_waiting():
		_breath_button.text = "Breathe in..."
	elif manager.is_breathing():
		_breath_button.text = "Breathe... %d" % ceili(manager.get_breath_left())
	else:
		_breath_button.text = "[Space]\nTake a breath"


func open() -> void:
	_judgement.text = ""
	_combo.text = "Combo 0"
	_accuracy.text = "Brew 0%"
	_result.hide()
	_contents.modulate.a = 0.0
	show()
	pivot_offset = size / 2.0
	scale = Vector2(1.0, 0.02)
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "scale:y", 1.0, OPEN_TIME)
	tween.tween_property(_contents, "modulate:a", 1.0, 0.15)
	await tween.finished


## Shows the result, then folds the box away.
func close(success: bool) -> void:
	_clear_notes()
	_result.text = "ORDER UP!" if success else "SPILLED IT..."
	_result.modulate = ACCENT_COLOR if success else Color("ff5d5d")
	_contents.modulate.a = 0.15
	_result.show()
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_interval(RESULT_TIME)
	tween.tween_callback(_result.hide)
	tween.tween_property(self, "scale:y", 0.02, OPEN_TIME)
	await tween.finished
	hide()


func _place_note(note: RhythmNote) -> void:
	var zone := _zones[note.button_id - 1]
	var now := manager.clock.time
	# While held, the note waits in the hit zone and its trail runs down into it.
	var start := maxf(note.time_position, now) if manager.is_held(note) else note.time_position
	var target := zone.position + zone.size / 2.0
	var speed := target.y / manager.approach_time
	var view := _note_views[note]
	view.position = Vector2(target.x, target.y - (start - now) * speed) - NOTE_SIZE / 2.0
	if note.is_hold():
		var trail: ColorRect = view.get_child(0)
		var length := maxf(0.0, note.get_end_time() - start) * speed
		trail.size = Vector2(TRAIL_WIDTH, length)
		trail.position = Vector2((NOTE_SIZE.x - TRAIL_WIDTH) / 2.0, -length)


func _on_note_spawned(note: RhythmNote) -> void:
	var view := ColorRect.new()
	view.size = NOTE_SIZE
	view.color = HitZone.LANE_COLORS[note.button_id - 1]
	if note.type == RhythmNote.Type.ACCENT:
		view.color = ACCENT_COLOR
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if note.is_hold():
		var trail := ColorRect.new()
		trail.color = Color(view.color, TRAIL_ALPHA)
		trail.mouse_filter = Control.MOUSE_FILTER_IGNORE
		view.add_child(trail)
	_notes.add_child(view)
	_note_views[note] = view
	_place_note(note)


func _on_note_hit(note: RhythmNote, judgement: RhythmManager.Judgement) -> void:
	var is_perfect := judgement == RhythmManager.Judgement.PERFECT
	if note.is_hold():
		_zones[note.button_id - 1].set_held(true)
	else:
		_remove_note(note)
		_zones[note.button_id - 1].show_hit(is_perfect)
	_show_judgement("PERFECT" if is_perfect else "GOOD", ACCENT_COLOR if is_perfect else Color.WHITE)


func _on_note_missed(note: RhythmNote) -> void:
	_remove_note(note)
	_show_judgement("MISS", Color("ff5d5d"))


func _on_hold_ended(note: RhythmNote, completed: bool) -> void:
	_remove_note(note)
	_zones[note.button_id - 1].set_held(false)
	_show_judgement("HELD" if completed else "LET GO", ACCENT_COLOR if completed else Color("ff5d5d"))


func _on_map_changed(is_slow: bool) -> void:
	if not is_slow:
		_fade_border(0.2, Color.WHITE)


func _fade_border(time: float, color: Color) -> void:
	create_tween().tween_property(self, "self_modulate", color, time)


func _show_judgement(text: String, color: Color) -> void:
	_judgement.text = text
	_judgement.modulate = color
	if _judgement_tween:
		_judgement_tween.kill()
	_judgement_tween = create_tween()
	_judgement_tween.tween_property(_judgement, "modulate:a", 0.0, 0.5).set_delay(0.2)


func _remove_note(note: RhythmNote) -> void:
	_note_views[note].queue_free()
	_note_views.erase(note)


func _clear_notes() -> void:
	for view: ColorRect in _note_views.values():
		view.queue_free()
	_note_views.clear()
