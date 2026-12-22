class_name Stage
extends Control
## Draws the background and character portraits.

## Horizontal position of each slot, as a fraction of the screen width.
const POSITIONS: Dictionary[String, float] = {
	"far_left": 0.12, "left": 0.27, "center": 0.5, "right": 0.73, "far_right": 0.88,
}
const PORTRAIT_WIDTH := 900.0
const DIMMED := Color(0.6, 0.6, 0.68)
const FADE_TIME := 0.3

## Turned on while skipping, so transitions finish at once.
var instant := false

var _background_id := "black"
## Character id -> {"expression", "position"}.
var _cast: Dictionary[String, Dictionary] = {}
var _sprites: Dictionary[String, TextureRect] = {}

@onready var _back: TextureRect = $Back
@onready var _front: TextureRect = $Front
@onready var _characters: Control = $Characters


func set_background(id: String, time: float) -> void:
	_background_id = id
	_front.texture = _load_texture(VNAssets.background(id))
	if not instant and time > 0.0:
		var tween := create_tween().set_parallel()
		_front.modulate.a = 0.0
		tween.tween_property(_front, "modulate:a", 1.0, time)
		tween.tween_property(_back, "modulate:a", 0.0, time).set_delay(time * 0.5)
		await tween.finished
	_back.texture = _front.texture
	_back.modulate.a = 1.0
	_front.texture = null


func show_character(id: String, expression: String, slot := "") -> void:
	var is_new := not _cast.has(id)
	if is_new:
		_cast[id] = {"expression": expression, "position": "center"}
		_sprites[id] = _create_sprite()
	var entry := _cast[id]
	entry.expression = expression
	if slot:
		entry.position = slot

	var sprite := _sprites[id]
	sprite.texture = _load_texture(VNAssets.portrait(id, expression))
	var x := POSITIONS[entry.position]
	if instant or is_new:
		sprite.anchor_left = x
		sprite.anchor_right = x
	else:
		var move := sprite.create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
		move.tween_property(sprite, "anchor_left", x, FADE_TIME)
		move.tween_property(sprite, "anchor_right", x, FADE_TIME)
	if is_new and not instant:
		sprite.modulate.a = 0.0
		sprite.create_tween().tween_property(sprite, "modulate:a", 1.0, FADE_TIME)


func hide_character(id: String) -> void:
	if not _cast.has(id):
		return
	var sprite := _sprites[id]
	_cast.erase(id)
	_sprites.erase(id)
	if instant:
		sprite.queue_free()
		return
	var tween := sprite.create_tween()
	tween.tween_property(sprite, "modulate:a", 0.0, FADE_TIME)
	tween.tween_callback(sprite.queue_free)


## Dims everyone except the speaker. Narration and off-screen speakers dim nobody.
func highlight(speaker: String) -> void:
	for id in _sprites:
		var lit := id == speaker or not _sprites.has(speaker)
		var sprite := _sprites[id]
		sprite.create_tween().tween_property(
				sprite, "self_modulate", Color.WHITE if lit else DIMMED, 0.15)
		if id == speaker:
			sprite.move_to_front()


func is_on_stage(id: String) -> bool:
	return _cast.has(id)


func shake() -> void:
	if instant:
		return
	var tween := create_tween()
	for strength: float in [20.0, 16.0, 12.0, 8.0, 4.0]:
		var direction := Vector2.from_angle(randf() * TAU)
		tween.tween_property(self, "position", direction * strength, 0.05)
	tween.tween_property(self, "position", Vector2.ZERO, 0.05)
	await tween.finished


func get_state() -> Dictionary:
	return {"background": _background_id, "cast": _cast.duplicate(true)}


func restore(state: Dictionary) -> void:
	instant = true
	set_background(state.background, 0.0)
	for id: String in state.cast:
		show_character(id, state.cast[id].expression, state.cast[id].position)
	instant = false


func _create_sprite() -> TextureRect:
	var sprite := TextureRect.new()
	sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sprite.anchor_top = 0.08
	sprite.anchor_bottom = 1.0
	sprite.offset_left = -PORTRAIT_WIDTH / 2.0
	sprite.offset_right = PORTRAIT_WIDTH / 2.0
	_characters.add_child(sprite)
	return sprite


func _load_texture(path: String) -> Texture2D:
	return load(path) if path else null
