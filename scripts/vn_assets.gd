class_name VNAssets
extends RefCounted
## Finds assets by name, so story scripts can say "@bg office" instead of a full path.

const IMAGE_TYPES: PackedStringArray = ["png", "webp", "jpg", "svg"]
## A .tres is an AnimatedTexture, and wins over a still image of the same name.
const BACKGROUND_TYPES: PackedStringArray = ["tres", "png", "webp", "jpg", "svg"]
const AUDIO_TYPES: PackedStringArray = ["ogg", "mp3", "wav"]


static func background(id: String) -> String:
	return _find("res://assets/backgrounds/" + id, BACKGROUND_TYPES)


static func portrait(character: String, expression: String) -> String:
	return _find("res://assets/characters/%s/%s" % [character, expression], IMAGE_TYPES)


static func music(id: String) -> String:
	return _find("res://assets/music/" + id, AUDIO_TYPES)


static func sfx(id: String) -> String:
	return _find("res://assets/sfx/" + id, AUDIO_TYPES)


## A rhythm game chart, used by "@order".
static func song(id: String) -> String:
	return _find("res://songs/" + id, ["gd"])


## Returns the character's resource, or null if there is none.
static func character(id: String) -> CharacterData:
	var path := "res://characters/%s.tres" % id
	return load(path) as CharacterData if ResourceLoader.exists(path) else null


static func _find(base: String, extensions: PackedStringArray) -> String:
	for extension in extensions:
		var path := base + "." + extension
		if ResourceLoader.exists(path):
			return path
	return ""
