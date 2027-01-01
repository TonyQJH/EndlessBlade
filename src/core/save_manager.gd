class_name EBSaveManager
extends RefCounted

## Multi-slot atomic JSON persistence (3 character slots) with customizable save root for tests.

const MAX_SLOTS: int = 3
const _CHOICE := "preferred_slot.txt"
const _UNREADABLE := "无法打开或读取存档"
const _CORRUPT := "存档 JSON 已损坏或格式无效"
const _UNSUPPORTED := "不支持此存档版本"

var save_dir: String = "user://saves"
var last_load_error: String = ""
var recovered_backup := false

func _init(custom_dir: String = "") -> void:
	if not custom_dir.is_empty():
		save_dir = custom_dir

func slot_path(slot_index: int) -> String:
	# Never redirect an invalid request to a different character.
	if slot_index < 0 or slot_index >= MAX_SLOTS:
		return ""
	return save_dir.path_join("slot_%d.json" % slot_index)

func preferred_slot() -> int:
	var file := FileAccess.open(save_dir.path_join(_CHOICE), FileAccess.READ)
	if file == null or file.get_length() != 1:
		return 0
	var text := file.get_as_text()
	file.close()
	var index := text.to_int() if text.is_valid_int() else 0
	return index if not slot_path(index).is_empty() else 0

func remember_slot(index: int) -> bool:
	return not slot_path(index).is_empty() and _write_atomic(save_dir.path_join(_CHOICE), str(index).to_utf8_buffer())

func save_slot(slot_index: int, prog: EBProgression) -> bool:
	var path := slot_path(slot_index)
	var data := prog.to_dict()
	# Recheck disk even for autosaves without a preceding load, or after a repair.
	var current := _resolve(path, data)
	if current.has("error"):
		return false
	return _write_atomic(path, JSON.stringify(data, "  ").to_utf8_buffer(), current.get("primary", PackedByteArray()))

func load_slot(slot_index: int) -> EBProgression:
	var prog := EBProgression.new()
	var current := _resolve(slot_path(slot_index), prog.to_dict())
	last_load_error = current.get("error", "")
	recovered_backup = current.get("recovered", false)
	if current.has("data"):
		prog.from_dict(current.data)
	return prog

func has_slot(slot_index: int) -> bool:
	var path := slot_path(slot_index)
	return not path.is_empty() and (_exists(path) or _exists(path + ".bak"))

func delete_slot(slot_index: int) -> bool:
	var path := slot_path(slot_index)
	if path.is_empty():
		return false
	# Never remove the primary while a backup could still resurrect the slot.
	for suffix in [".tmp", ".bak.tmp", ".bak", ""]:
		var target := ProjectSettings.globalize_path(path + suffix)
		if DirAccess.dir_exists_absolute(target):
			return false
		if FileAccess.file_exists(target) and DirAccess.remove_absolute(target) != OK:
			return false
	return true

func _exists(path: String) -> bool:
	return FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path))

func _resolve(path: String, fields: Dictionary) -> Dictionary:
	if path.is_empty():
		return {"error": "存档槽位无效"}
	var primary := _read(path, fields)
	if primary.has("data"):
		return {"data": primary.data, "primary": primary.bytes}
	# Neither a newer schema nor a temporarily inaccessible primary is
	# evidence of corruption. Never downgrade it from an older backup.
	if primary.has("error") and primary.error != _CORRUPT:
		return primary
	var backup := _read(path + ".bak", fields)
	if backup.has("data"):
		# Do not rotate a bad primary over the only good copy.
		return {"data": backup.data, "recovered": true}
	return backup if primary.is_empty() else primary

# Only a genuinely missing file returns {}. A broken copy is not a new slot.
func _read(path: String, fields: Dictionary) -> Dictionary:
	if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)):
		return {"error": _UNREADABLE}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {} if FileAccess.get_open_error() == ERR_FILE_NOT_FOUND else {"error": _UNREADABLE}
	var length := file.get_length()
	var bytes := file.get_buffer(length)
	var ok := file.get_error() == OK and bytes.size() == length
	file.close()
	if not ok:
		return {"error": _UNREADABLE}
	var json := JSON.new()
	if json.parse(bytes.get_string_from_utf8()) != OK or not json.data is Dictionary:
		return {"error": _CORRUPT}
	var data: Dictionary = json.data
	var version: Variant = data.get("schema", 1)
	if not (version is int or version is float) or version != fields.schema:
		return {"error": _UNSUPPORTED}
	# Older partial saves may omit keys. JSON numbers decode as floats.
	var recognized := false
	for key in data:
		if key == "schema" or not fields.has(key):
			continue
		recognized = true
		if typeof(data[key]) != typeof(fields[key]) and not (fields[key] is int and data[key] is float):
			return {"error": _CORRUPT}
	if not recognized:
		return {"error": _CORRUPT}
	return {"data": data, "bytes": bytes}

func _write_atomic(path: String, bytes: PackedByteArray, previous := PackedByteArray()) -> bool:
	var dst := ProjectSettings.globalize_path(path)
	if DirAccess.make_dir_recursive_absolute(dst.get_base_dir()) != OK:
		return false
	var tmp := dst + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return false
	var ok := file.store_buffer(bytes) and file.get_error() == OK
	file.flush()
	ok = ok and file.get_error() == OK
	file.close()
	ok = ok and FileAccess.get_file_as_bytes(tmp) == bytes
	if ok and not previous.is_empty():
		ok = _write_atomic(dst + ".bak", previous)
	if ok and DirAccess.rename_absolute(tmp, dst) == OK:
		return true
	DirAccess.remove_absolute(tmp)
	return false
