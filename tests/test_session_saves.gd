extends "res://tests/test_duel_integration.gd"

## godot --headless --fixed-fps 60 --script res://tests/test_session_saves.gd
const SLOT := 2
const BROKEN := 1
var disk: EBSaveManager

func _run() -> void:
	# Keep the temporary directory alive across both scene lifetimes.
	var tmp := DirAccess.create_temp("endlessblade_session")
	_expect(tmp != null and not tmp.get_current_dir().is_empty(), "Create an isolated save root")
	if failed == 0:
		disk = EBSaveManager.new(tmp.get_current_dir())
		_test_recovery()
	if failed == 0:
		await physics_frame
		_test_rollbacks()
		_test_victory_retry()
		_test_loss()
		await _test_switch_and_restart()
	if is_instance_valid(game):
		game.free()
	await process_frame
	print("Session saves: %d checks, %d failed" % [checks, failed])
	quit(0 if failed == 0 else 1)

func _boot() -> void:
	game = Main.new()
	game.save_manager = EBSaveManager.new(disk.save_dir) # Inject before _ready, including preferred_slot().
	game.remember_character = true
	game._settings.muted = true
	root.add_child(game)
	game.set_physics_process(false)

func _test_recovery() -> void:
	var p := EBProgression.new()
	p.gold = 5000
	p.current_hp = 37
	p.preferences.large_dodge = true
	_expect(p.buy_item("wpn_rusted_blade") and disk.save_slot(SLOT, p), "Seed an injured character")
	var backup := p.to_dict()
	p.gold += 100
	_expect(disk.save_slot(SLOT, p) and disk.remember_slot(BROKEN), "Rotate the primary and select a different slot")
	for slot in [SLOT, BROKEN]:
		var file := FileAccess.open(disk.slot_path(slot), FileAccess.WRITE)
		_expect(file != null and file.store_string("{"), "Truncate slot %d" % slot)
		if file:
			file.close()
	_boot()
	var menu := game.hud.armory_menu
	menu.closed.emit()
	_expect(game._active_slot == BROKEN and not game._slot_error.is_empty() and menu.visible
		and menu._active_tab == "options" and not game._can_explore(), "A broken preferred slot cannot start a blank run")
	menu.save_slot_changed.emit(SLOT)
	_expect(game._active_slot == SLOT and disk.preferred_slot() == SLOT and game.save_manager.recovered_backup
		and game.progression.to_dict() == backup and game._settings.large_dodge, "Switch out of recovery using the intact backup")
	var live := game.progression
	menu.save_slot_changed.emit(BROKEN)
	_expect(game.progression == live and game._active_slot == SLOT and disk.preferred_slot() == SLOT
		and FileAccess.get_file_as_string(disk.slot_path(BROKEN)) == "{", "Reject a broken target without changing character or preference")
	menu.closed.emit()
	_expect(game._can_explore(), "The recovered character can explore")

func _interact(id: String) -> EBInteractable:
	for point in game.castle.interactables:
		if point.interact_id == id:
			game.player.global_position = point.global_position
			if point.kind == EBInteractable.Kind.ENEMY:
				game.player.global_position += Vector3.BACK * 2.0
			game.hud.interact_tapped.emit(id)
			return point
	_expect(false, "Missing interaction: " + id)
	return null

func _rejected(before: Dictionary, action: String) -> void:
	# A stale notice or an ineligible action must not pass as a rollback.
	_expect(game.hud._notice.visible and "保存失败" in game.hud._notice_text.text
		and game.progression.to_dict() == before and disk.load_slot(SLOT).to_dict() == before, action + ": roll back the entire profile")
	game.hud._notice.hide()

func _test_rollbacks() -> void:
	_expect(DirAccess.make_dir_absolute(disk.slot_path(SLOT) + ".tmp") == OK, "Block atomic writes even as root")
	var before := game.progression.to_dict()
	var weapon := game.player_rig._weapon_key
	game.hud.menu_toggled.emit()
	var menu := game.hud.armory_menu
	game.hud._notice.hide()
	menu.equip_requested.emit("wpn_rusted_blade")
	_rejected(before, "Equip")
	menu.sell_requested.emit("wpn_rusted_blade")
	_rejected(before, "Sell")
	menu.use_potion_requested.emit()
	_rejected(before, "Drink")
	menu.buy_requested.emit("wpn_steel_edge", true)
	_rejected(before, "Buy and equip")
	_expect(game.player_rig._weapon_key == weapon, "Rejected equipment never reaches the live rig")
	menu.closed.emit()
	for id in ["gold_entry_1", "pot_entry_1", "chest_entry_tree", "portal_well"]:
		var point := _interact(id)
		_rejected(before, id)
		_expect(point != null and not point.consumed and (not point.visual_node or point.visual_node.visible)
			and game.player.global_position.is_equal_approx(point.global_position), id + ": no consumption or teleport")

func _test_victory_retry() -> void:
	var before := game.progression.to_dict()
	var backup := FileAccess.get_file_as_bytes(disk.slot_path(SLOT) + ".bak")
	var gate := game.castle.gates.gate_entry.get_child(0) as CollisionShape3D
	guard = _interact("enc_entry_guard")
	_expect(game._in_combat and not gate.disabled, "Fight the guard behind a closed gate")
	if not game._in_combat:
		return
	game.combat.enemy.drop_item = "wpn_steel_edge" # Exercise a guaranteed drop independent of RNG.
	_start_execution()
	var once := disk.load_slot(SLOT)
	once.apply_battle_rewards(game.combat.compute_battle_rewards(), guard.interact_id)
	game._step_combat(game._execution_left)
	var hud := game.hud
	_expect(hud._save_panel.visible and not hud._victory_panel.visible, "Offer a retry instead of an unpaid receipt")
	hud.retry_save_requested.emit()
	_expect(hud._save_panel.visible and game._in_execution and not guard.consumed and guard.visual_node.visible
		and not gate.disabled and game.progression.to_dict() == before and disk.load_slot(SLOT).to_dict() == before,
		"Repeated failure leaves the encounter, gate, journal and loot uncommitted")
	_expect(DirAccess.remove_absolute(disk.slot_path(SLOT) + ".tmp") == OK, "Restore writes")
	hud.retry_save_requested.emit()
	hud.retry_save_requested.emit() # A late second tap must be harmless.
	var p := game.progression
	_expect(guard.consumed and gate.disabled and hud._victory_panel.visible and not hud._save_panel.visible
		and p.castle_state.defeated_rooms == ["enc_entry_guard", "gate_entry"], "Commit the guard and its gate once")
	_expect(p.gold == once.gold and p.char_xp == once.char_xp and p.item_xp == once.item_xp and p.potions == once.potions
		and p.owned_items.count("wpn_steel_edge") == 1 and p.journal.get("wins") == 1
		and p.journal.get("damage_dealt") == game.combat.stats.damage_dealt, "Exactly one reward and one battle in the journal")
	_expect(disk.load_slot(SLOT).to_dict() == p.to_dict() and not disk.recovered_backup
		and FileAccess.get_file_as_bytes(disk.slot_path(SLOT) + ".bak") == backup, "Repair once without rotating away the good backup")
	hud._victory_panel.hide()
	var chest := _interact("chest_entry_tree")
	_expect(chest != null and chest.consumed and disk.load_slot(SLOT).journal.get("chests") == 1, "Retry the chest after restoring writes")

func _fall(id: String) -> void:
	_interact(id)
	var c := game.combat
	_expect(game._in_combat and c.player_hp < c.player_max_hp, "Start with a persisted wound: " + id)
	c._apply_damage_to_player(c.player_hp, EBTypes.Element.NONE, "direct_hit")
	game._step_combat(1.0 / 60.0)
	_expect(game._in_execution and c.phase == EBTypes.CombatPhase.DEFEAT, "Lethal hit starts the fall")

func _test_loss() -> void:
	_fall("enc_courtyard")
	var saved := disk.load_slot(SLOT)
	_expect(saved.current_hp == saved.get_max_hp() and saved.journal.get("losses") == 1
		and saved.journal.get("wins") == 1 and saved.journal.get("streak") == 0, "Heal and end the streak before the fall finishes")
	game._step_combat(2.5)
	_expect(game._can_explore() and game.progression.to_dict() == saved.to_dict() and disk.load_slot(SLOT).to_dict() == saved.to_dict()
		and game.castle.enemy_rigs.enc_courtyard.visible, "Finishing the fall neither repeats the loss nor removes the enemy")

func _test_switch_and_restart() -> void:
	var first := game.progression.to_dict()
	var other := EBProgression.new()
	other.current_hp = 9
	_expect(disk.save_slot(0, other), "Seed a second wounded character")
	game.hud.menu_toggled.emit()
	var menu := game.hud.armory_menu
	var run := menu.trial_run
	_expect(run.upgrade(EBTypes.EquipSlot.WEAPON), "Prepare this character's local trial")
	menu.save_slot_changed.emit(0)
	_expect(game._active_slot == 0 and game.progression.to_dict() == other.to_dict() and game.castle.enemy_rigs.enc_entry_guard.visible
		and menu.trial_run != run and not menu.trial_run.prepared, "Switching characters isolates journal, castle and trial")
	menu.closed.emit()
	await physics_frame
	_fall("enc_entry_guard")
	game.free() # Exit during the fall, without advancing to settlement.
	_boot()
	var p := game.progression
	_expect(game._active_slot == 0 and p.current_hp == p.get_max_hp() and p.journal.get("losses") == 1
		and p.journal.get("wins") == 0 and p.journal.get("damage_taken") == 9, "Cold restart restores only this character's defeat")
	game.hud.menu_toggled.emit()
	menu = game.hud.armory_menu
	menu.save_slot_changed.emit(SLOT)
	_expect(game.progression.to_dict() == first and not game.castle.enemy_rigs.enc_entry_guard.visible,
		"Returning restores the first journal, rewards and defeated guard")
	menu.reset_character_requested.emit()
	_expect(not disk.has_slot(SLOT) and game.progression.to_dict() == EBProgression.new().to_dict()
		and game._can_explore() and game.castle.enemy_rigs.enc_entry_guard.visible and disk.load_slot(0).to_dict() == p.to_dict(),
		"Reset removes both generations and rebuilds only the selected character")
