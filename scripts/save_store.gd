extends RefCounted

# =====================================================================
#  Pawn's Promotion - save_store.gd
#  Reads and writes save files. main.gd decides WHAT is saved; this file
#  only handles WHERE it goes (user:// folder, one JSON file per slot).
# =====================================================================

const OLD_SAVE_PATH = "user://save.json"  # single save from before slots: becomes slot 1
const SETTINGS_PATH = "user://settings.json"


static func path(slot: int) -> String:
	return "user://save_%d.json" % slot


## The slot's saved data, or {} if it's empty or unreadable
static func read(slot: int) -> Dictionary:
	if not FileAccess.file_exists(path(slot)):
		return {}
	var file = FileAccess.open(path(slot), FileAccess.READ)
	if file == null:
		return {}
	var data = JSON.parse_string(file.get_as_text())
	return data if typeof(data) == TYPE_DICTIONARY else {}


## Returns false if the file couldn't be written
static func write(slot: int, data: Dictionary) -> bool:
	var file = FileAccess.open(path(slot), FileAccess.WRITE)
	if file == null:
		push_error("Could not write save file")
		return false
	file.store_string(JSON.stringify(data))
	return true


static func delete(slot: int) -> void:
	if FileAccess.file_exists(path(slot)):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path(slot)))


static func migrate_old_save() -> void:
	if FileAccess.file_exists(OLD_SAVE_PATH) and not FileAccess.file_exists(path(1)):
		DirAccess.rename_absolute(ProjectSettings.globalize_path(OLD_SAVE_PATH),
			ProjectSettings.globalize_path(path(1)))


## The slot played last time (1 if unknown)
static func load_last_slot(slot_count: int) -> int:
	if FileAccess.file_exists(SETTINGS_PATH):
		var file = FileAccess.open(SETTINGS_PATH, FileAccess.READ)
		if file != null:
			var data = JSON.parse_string(file.get_as_text())
			if typeof(data) == TYPE_DICTIONARY:
				return clampi(int(data.get("last_slot", 1)), 1, slot_count)
	return 1


static func remember_slot(slot: int) -> void:
	var file = FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"last_slot": slot}))
