class_name EBSaveManager
extends RefCounted

## Multi-slot atomic JSON persistence (3 character slots) with customizable save root for tests.

const MAX_SLOTS: int = 3
var save_dir: String = "user://saves"

func _init(custom_dir: String = "") -> void:
	if not custom_dir.is_empty():
		save_dir = custom_dir

func slot_path(slot_index: int) -> String:
	# Never redirect an invalid request to a different character.
	if slot_index < 0 or slot_index >= MAX_SLOTS:
		return ""
	return "%s/slot_%d.json" % [save_dir, slot_index]

func save_slot(slot_index: int, prog: EBProgression) -> bool:
	var path: String = slot_path(slot_index)
	if path.is_empty() or DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(save_dir)) != OK:
		return false
	var tmp: String = path + ".tmp"
	var f: FileAccess = FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(prog.to_dict(), "  "))
	f.flush()
	f.close()
	var abs_tmp: String = ProjectSettings.globalize_path(tmp)
	var abs_dst: String = ProjectSettings.globalize_path(path)
	return DirAccess.rename_absolute(abs_tmp, abs_dst) == OK

func load_slot(slot_index: int) -> EBProgression:
	var prog: EBProgression = EBProgression.new()
	var path: String = slot_path(slot_index)
	if path.is_empty() or not FileAccess.file_exists(path):
		return prog
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return prog
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		prog.from_dict(parsed)
	return prog

func has_slot(slot_index: int) -> bool:
	var path := slot_path(slot_index)
	return not path.is_empty() and FileAccess.file_exists(path)

func delete_slot(slot_index: int) -> bool:
	var path: String = slot_path(slot_index)
	if path.is_empty():
		return false
	if not FileAccess.file_exists(path):
		return true
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK
