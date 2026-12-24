class_name HitZone
extends Panel
## The target at the bottom of a lane. Lights up when pressed and pops when a note is hit.

const LANE_COLORS: Array[Color] = [
	Color("ff5d8f"), Color("4fd6e8"), Color("8be36b"), Color("b58cff"),
]
const IDLE_COLOR := Color(0.45, 0.45, 0.5)
## How bright the zone stays while a note is held.
const HELD_BRIGHTNESS := 0.55

@export_range(1, 4) var button_id := 1

var _tween: Tween
var _held := false

@onready var _flash: ColorRect = $Flash
@onready var _key: Label = $Key


func _ready() -> void:
	_key.text = _get_key_name()
	self_modulate = IDLE_COLOR
	_flash.color = LANE_COLORS[button_id - 1]
	_flash.modulate.a = 0.0


func show_press() -> void:
	_pop(0.35, 1.0)


func show_hit(is_perfect: bool) -> void:
	_pop(1.0, 1.3 if is_perfect else 1.15)


## Keeps the zone lit until called with false.
func set_held(held: bool) -> void:
	if held != _held:
		_held = held
		_pop(1.0 if held else HELD_BRIGHTNESS, 1.15 if held else 1.0)


func _pop(brightness: float, size_factor: float) -> void:
	if _tween:
		_tween.kill()
	pivot_offset = size / 2.0
	scale = Vector2.ONE * size_factor
	self_modulate = Color.WHITE
	_flash.modulate.a = brightness
	_tween = create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_tween.tween_property(self, "scale", Vector2.ONE, 0.18)
	_tween.tween_property(self, "self_modulate", Color.WHITE if _held else IDLE_COLOR, 0.25)
	_tween.tween_property(_flash, "modulate:a", HELD_BRIGHTNESS if _held else 0.0, 0.25)


## The first key bound to this button, so the label follows changes to the Input Map.
func _get_key_name() -> String:
	for event in InputMap.action_get_events(RhythmManager.ACTIONS[button_id - 1]):
		if event is InputEventKey:
			return OS.get_keycode_string(event.physical_keycode)
	return str(button_id)
