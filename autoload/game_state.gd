extends Node
## Story variables, save slots, settings and which lines have been read.

const SLOT_COUNT := 6
const AUTOSAVE_SLOT := 0

var save_dir := "user://saves"
var variables: Dictionary = {}
var settings: Dictionary = {
	"text_speed": 45.0,  # Characters per second.
	"auto_delay": 1.0,  # Seconds, plus a little per character.
	"music_volume": 0.7,
	"sfx_volume": 0.8,
	"skip_unseen": false,
	"fullscreen": false,
	"vsync": false,  # Off, because it can lower the frame rate in a window. See README.md.
}

var _seen: Dictionary = {}
var _pending_save: Dictionary = {}


func _ready() -> void:
	var stored := _read(_persistent_path())
	settings.merge(stored.get("settings", {}), true)
	_seen = stored.get("seen", {})
	apply_settings()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_persistent()


func apply_settings() -> void:
	for bus: String in ["Music", "SFX"]:
		var volume: float = settings[bus.to_lower() + "_volume"]
		AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(bus), volume)
	var window := get_window()
	var is_fullscreen := window.mode == Window.MODE_FULLSCREEN
	if settings.fullscreen != is_fullscreen:
		window.mode = Window.MODE_FULLSCREEN if settings.fullscreen else Window.MODE_WINDOWED
	var vsync := DisplayServer.VSYNC_ENABLED if settings.vsync else DisplayServer.VSYNC_DISABLED
	if DisplayServer.window_get_vsync_mode() != vsync:
		DisplayServer.window_set_vsync_mode(vsync)


func has_seen(text: String) -> bool:
	return _seen.has(text.hash())


func mark_seen(text: String) -> void:
	_seen[text.hash()] = true


func save_persistent() -> void:
	_write(_persistent_path(), {"settings": settings, "seen": _seen})


func write_save(slot: int, data: Dictionary) -> void:
	data = data.duplicate()
	data.date = Time.get_datetime_string_from_system(false, true).left(16)
	data.time = Time.get_unix_time_from_system()
	_write(_slot_path(slot), data)
	save_persistent()


## Returns an empty dictionary when the slot is empty.
func read_save(slot: int) -> Dictionary:
	return _read(_slot_path(slot))


func get_latest_slot() -> int:
	var latest := -1
	var latest_time := 0.0
	for slot in SLOT_COUNT + 1:
		var time: float = read_save(slot).get("time", 0.0)
		if time > latest_time:
			latest = slot
			latest_time = time
	return latest


## Queues a save. The game scene picks it up when it opens.
func load_slot(slot: int) -> void:
	_pending_save = read_save(slot)


func take_pending_save() -> Dictionary:
	var save := _pending_save
	_pending_save = {}
	return save


func _slot_path(slot: int) -> String:
	return save_dir.path_join("slot_%d.save" % slot)


func _persistent_path() -> String:
	return save_dir.path_join("persistent.save")


func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	var data: Variant = file.get_var() if file else null
	return data if data is Dictionary else {}


func _write(path: String, data: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(save_dir)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_var(data)
	else:
		push_error("Could not write %s: %s" % [path, error_string(FileAccess.get_open_error())])
