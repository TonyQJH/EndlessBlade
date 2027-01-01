extends SceneTree

## godot --headless --path . --script res://tests/test_save_recovery.gd
var checks := 0
var failed := 0

func _initialize() -> void:
	var tmp := DirAccess.create_temp("endlessblade_recovery")
	_expect(tmp != null, "Create isolated save root")
	if tmp != null:
		var saves := EBSaveManager.new(tmp.get_current_dir().path_join("saves"))
		_test_choice(saves)
		_test_recovery(saves)
		_test_read_only(saves)
	print("Save recovery: %d checks, %d failed" % [checks, failed])
	quit(0 if failed == 0 else 1)

func _expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		push_error(message)

func _put(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null or not file.store_string(text):
		_expect(false, "Write fixture: " + path)
		return
	file.close()

func _test_choice(sm: EBSaveManager) -> void:
	_expect(sm.preferred_slot() == 0 and not sm.has_slot(0), "First launch before saves exist")
	_expect(sm.load_slot(0) != null and sm.last_load_error.is_empty() and not sm.recovered_backup, "Blank slot is normal")
	_expect(sm.remember_slot(2) and EBSaveManager.new(sm.save_dir).preferred_slot() == 2, "Selection survives restart")
	_expect(not sm.remember_slot(-1) and not sm.remember_slot(3) and sm.preferred_slot() == 2, "Invalid selection cannot alias a slot")
	var path := sm.save_dir.path_join("preferred_slot.txt")
	_expect(DirAccess.make_dir_absolute(path + ".tmp") == OK and not sm.remember_slot(1)
		and sm.preferred_slot() == 2, "Blocked preference write preserves the last choice")
	_expect(DirAccess.remove_absolute(path + ".tmp") == OK and sm.remember_slot(1) and sm.preferred_slot() == 1, "Retry choice")
	_put(path, "9")
	_expect(sm.preferred_slot() == 0 and sm.remember_slot(2), "Invalid choice falls back to zero")

func _test_recovery(sm: EBSaveManager) -> void:
	var path := sm.slot_path(0)
	var bak := path + ".bak"
	var legacy := '{"slot_name":"旧档","gold":800,"castle_state":{"current_room":"elevator_room"}}'
	_put(path, legacy)
	var p := sm.load_slot(0)
	_expect(p.slot_name == "旧档" and p.gold == 800 and p.castle_state.current_room == "elevator_room"
		and p.level == 1 and sm.last_load_error.is_empty(), "Unversioned partial save retains progress and defaults")
	p.gold = 801
	_expect(sm.save_slot(0, p) and FileAccess.get_file_as_string(bak) == legacy, "Keep the exact previous file")
	_expect(sm.save_slot(1, p), "Save a second character independently")
	_put(bak, "[]")
	_expect(sm.load_slot(0).gold == 801 and not sm.recovered_backup, "Valid primary beats a bad backup")
	var previous := FileAccess.get_file_as_string(path)
	p.gold = 802
	_expect(sm.save_slot(0, p) and FileAccess.get_file_as_string(bak) == previous, "Rotate only a valid primary")
	var truncated := FileAccess.get_file_as_string(path).left(16)
	_put(path, truncated)
	var recovered := sm.load_slot(0)
	_expect(recovered.gold == 801 and sm.recovered_backup and sm.last_load_error.is_empty(), "Recover a truncated primary")
	_expect(FileAccess.get_file_as_string(path) == truncated, "Loading never rewrites disk")
	recovered.gold = 803
	_expect(sm.save_slot(0, recovered) and FileAccess.get_file_as_string(bak) == previous, "Repair preserves the only good backup")
	_expect(sm.load_slot(0).gold == 803 and not sm.recovered_backup, "Next load uses the repaired primary")

	# Directory collisions fail deterministically even if the test runs as root.
	for suffix in [".tmp", ".bak.tmp"]:
		var blocked := path + str(suffix)
		var before := FileAccess.get_file_as_string(path)
		var old_backup := FileAccess.get_file_as_string(bak)
		recovered.gold += 1
		_expect(DirAccess.make_dir_absolute(blocked) == OK and not sm.save_slot(0, recovered), "Reject blocked write: " + blocked)
		_expect(DirAccess.remove_absolute(blocked) == OK and not FileAccess.file_exists(path + ".tmp")
			and FileAccess.get_file_as_string(path) == before and FileAccess.get_file_as_string(bak) == old_backup,
			"Failed write leaves both generations intact and removes staging data")
		_expect(sm.save_slot(0, recovered) and sm.load_slot(0).gold == recovered.gold
			and FileAccess.get_file_as_string(bak) == before, "Retry commits both generations")

	_expect(DirAccess.remove_absolute(path) == OK and sm.has_slot(0) and sm.load_slot(0).gold == 804
		and sm.recovered_backup, "Backup alone still occupies the slot")
	_put(path + ".tmp", legacy)
	_put(bak + ".tmp", legacy)
	_expect(sm.delete_slot(0) and not sm.has_slot(0) and not FileAccess.file_exists(bak)
		and not FileAccess.file_exists(path + ".tmp") and not FileAccess.file_exists(bak + ".tmp"), "Delete orphaned copies and staging files")
	var fresh := EBSaveManager.new(sm.save_dir)
	_expect(fresh.load_slot(0).slot_name != "旧档" and fresh.last_load_error.is_empty() and not fresh.recovered_backup, "Deleted slot cannot revive")
	_expect(fresh.load_slot(1).gold == 801 and fresh.preferred_slot() == 2, "Other slots and selection are unchanged")

func _test_read_only(sm: EBSaveManager) -> void:
	var path := sm.slot_path(2)
	var bak := path + ".bak"
	for bad in ["", "{", "[]", "{}", '{"gold":[]}']:
		_put(path, bad)
		var p := sm.load_slot(2)
		_expect(p != null and sm.last_load_error.contains("损坏") and not sm.recovered_backup, "Reject malformed save: " + bad)
		_expect(not EBSaveManager.new(sm.save_dir).save_slot(2, p) and FileAccess.get_file_as_string(path) == bad,
			"Even an autosave before loading cannot replace corrupt data")
	var future := '{"schema":99,"gold":500}'
	_put(path, future)
	_put(bak, '{"gold":100}')
	sm.load_slot(2)
	_expect(sm.last_load_error.contains("版本") and not sm.recovered_backup and not sm.save_slot(2, EBProgression.new())
		and FileAccess.get_file_as_string(path) == future, "An older backup cannot downgrade a newer primary")
	_put(bak, "{")
	_expect(sm.load_slot(2) != null and sm.last_load_error.contains("版本") and not sm.recovered_backup, "Report unsupported version")
	_expect(sm.load_slot(1).gold == 801 and sm.last_load_error.is_empty(), "A healthy slot clears the previous error")
	_expect(not sm.save_slot(2, EBProgression.new()) and FileAccess.get_file_as_string(path) == future
		and FileAccess.get_file_as_string(bak) == "{", "Changing slots cannot unlock a broken pair")
	_expect(DirAccess.remove_absolute(path) == OK and sm.load_slot(2) != null and sm.last_load_error.contains("损坏")
		and not sm.save_slot(2, EBProgression.new()), "A bad orphan backup is not a blank slot")
	_expect(sm.delete_slot(2) and DirAccess.make_dir_absolute(path) == OK, "Simulate an unopenable slot")
	_expect(sm.load_slot(2) != null and sm.last_load_error.contains("无法打开") and not sm.save_slot(2, EBProgression.new()),
		"An I/O error is distinct from missing or invalid JSON")
	_expect(DirAccess.remove_absolute(path) == OK and sm.save_slot(2, EBProgression.new())
		and sm.load_slot(2) != null and sm.last_load_error.is_empty(), "Retry after restoring access")
	_expect(sm.save_slot(2, EBProgression.new()) and FileAccess.file_exists(bak) and sm.delete_slot(2)
		and not sm.has_slot(2) and sm.delete_slot(2), "Delete both generations idempotently")
	_expect(sm.load_slot(-1) != null and not sm.last_load_error.is_empty() and not sm.save_slot(3, EBProgression.new())
		and not sm.delete_slot(-1), "Invalid requests never redirect to a real slot")
	_expect(sm.load_slot(2) != null and sm.last_load_error.is_empty() and not sm.recovered_backup, "A blank slot resets load status")
