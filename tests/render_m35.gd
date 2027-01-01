extends SceneTree

## GPU inspection using the real HUD, 3D previews and encounter rigs. This is
## a deterministic test profile, not a playthrough or a frame-rate benchmark.
## --script res://tests/render_m35.gd -- /tmp/eb-review [ui|rooms|duels|codex]
const Main := preload("res://src/main.gd")
const S := EBTypes.EquipSlot
const A := EBTypes.AttackKind
const DT := 1.0 / 60.0

class ScratchSaves:
	extends EBSaveManager
	func has_slot(_slot: int) -> bool: return false
	func save_slot(_slot: int, _prog: EBProgression) -> bool: return true
	func delete_slot(_slot: int) -> bool: return false

var game: Main
var menu: EBArmoryMenu
var output := "user://m35_review"
var failed := false
var captures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Use the native graphics driver for screenshot checks")
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		output = args[0]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output))
	game = Main.new()
	game.save_manager = ScratchSaves.new()
	game._settings.muted = true
	root.add_child(game)
	game.set_physics_process(false)
	game.combat._rng.seed = 381
	menu = game.hud.armory_menu
	for i in 8:
		await process_frame
	game._update_explore_hud()
	await _capture("entry")
	if args.has("rooms") or args.has("duels"):
		await _rooms(args.has("duels"))
	elif args.has("codex"):
		await _codex()
	else:
		await _menus()
		if not args.has("ui"):
			await _attacks()
			await _effects_and_receipt()
	game.free()
	await process_frame
	print("M3.5: %d native captures in %s" % [captures, output])
	quit(1 if failed else 0)

func _capture(label: String, frames := 4) -> void:
	if menu.visible:
		# Standardize hover, without moving the operating system's cursor.
		var motion := InputEventMouseMotion.new()
		motion.position = Vector2(2, 2)
		root.push_input(motion, true)
	for i in frames:
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image.save_png(output.path_join(label + ".png")) != OK:
		failed = true
	captures += 1
	if menu.visible and menu._gear_page and menu._gear_page.visible:
		var bounds := root.get_visible_rect().grow(1.0)
		for button in [menu._potion_btn, menu._store_equip, menu._owned_equip, menu._switch_inventory]:
			if button.is_visible_in_tree() and not bounds.encloses(button.get_global_rect()):
				push_error("%s: off-screen control %s: %s" % [label, button.text, button.get_global_rect()])
				failed = true

func _codex() -> void:
	game._on_scout_tapped()
	await _capture("scout")
	game.hud._scout_inspect.pressed.emit()
	await process_frame
	var book := menu._codex
	if not book:
		push_error("Scouting did not open the move viewer")
		failed = true
		return
	book.preview.set_process(false)
	for id in book.roster.buttons:
		book.select_enemy(id, true)
		await _capture(id + "_idle", 3)
		# Keep the paired-blade kick and the mech's own charge in the
		# review set even after adding a second or third exchange.
		if book.sequences.size() > 1 and id != "void_stalker":
			book.sequences[1].pressed.emit()
		var moves := book.moves
		var index := 0
		for i in moves.size():
			var signature: bool = moves[i].get("offhand", false) if id == "assassin" else moves[i].kind != A.SLASH
			if signature:
				index = i
				break
		book.strikes[index].pressed.emit()
		book.preview._process(moves[index].windup * 0.88)
		await _capture(id + "_tell", 3)
		if id in ["assassin", "executioner", "iron_warden", "rookbane", "plated_golem", "zero_mech"]:
			book.preview._process(moves[index].windup * 0.12 + moves[index].active * 0.55)
			await _capture(id + "_strike", 2)
			book.preview._process(moves[index].active * 0.45 + moves[index].recovery * 0.75)
			await _capture(id + "_recover", 2)
	book.select_enemy("assassin", true)
	book.stages[2].pressed.emit()
	book.stepback.button_pressed = true
	book.stepback.pressed.emit()
	book.half_speed.button_pressed = true
	book.play.pressed.emit()
	book.preview._process(book.moves[0].windup * 1.20)
	book.play.pressed.emit()
	await _capture("stepback_paused", 4)
	# Side-on, both ends of the charge must still land over the turntable.
	book.preview._turntable.rotation.y = PI * 0.5
	book.play.pressed.emit()
	book.preview._process(book.moves[0].windup * 0.80)
	await _capture("stepback_landing", 2)
	book.preview._process(book.moves[0].active * EBCombatEngine.IMPACT_FRACTION * 2.0)
	await _capture("stepback_contact", 2)
	menu.closed.emit()

static func gallery_profile(p: EBProgression) -> void:
	p.gold = 1000000
	p.level = 12
	p.char_xp = 2450
	p.skill_points = 3
	for id in ["wpn_steel_edge", "wpn_war_axe", "wpn_frostbite", "wpn_winged_lance", "wpn_ember", "wpn_storm_edge",
			"arm_plate", "shd_osseous", "hlm_warden", "rng_elements"]:
		p.buy_item(id)
		p.equip_item(id)
		p.item_xp[id] = roundi(p.required_mastery_xp(id) * 0.46)
	p.equip_item("wpn_ember")
	p.item_xp.wpn_steel_edge = p.required_mastery_xp("wpn_steel_edge")
	p.mastered_items.wpn_steel_edge = true
	p.current_hp = p.get_max_hp() - 240
	p.gold = 31740

func _menus() -> void:
	game.hud.menu_toggled.emit()
	await _capture("starter", 12)
	menu._tab_btns.store.pressed.emit()
	menu._filter_buttons[1].pressed.emit()
	await _capture("empty", 12)
	menu._filter_buttons[0].pressed.emit()
	menu.closed.emit()
	gallery_profile(game.progression)
	game.player_rig.apply_player_loadout(game.progression.equipped)
	game.hud.menu_toggled.emit()
	menu.inspect_owned("wpn_frostbite")
	await _capture("equipment", 12)
	menu._mode_buttons.current.pressed.emit()
	await _capture("current")
	menu._tab_btns.store.pressed.emit()
	await _inspect(S.WEAPON, "wpn_crusher_mace", "shop")
	menu._mode_buttons["try"].pressed.emit()
	await _capture("trial", 12)
	menu._full_view.pressed.emit()
	await _capture("panorama", 12)
	menu._full_view.pressed.emit()
	menu._format.pressed.emit()
	await _capture("shop_list", 12)
	menu._format.pressed.emit()
	menu._select_item("wpn_winged_lance", true, true)
	await _capture("reach", 12)
	menu._mode_buttons.item.pressed.emit()
	await _inspect(S.WEAPON, "wpn_endless_blade", "locked")
	await _inspect(S.SHIELD, "shd_dark_tempest", "shield")
	await _inspect(S.HELM, "hlm_archmage", "helm")
	await _inspect(S.ARMOR, "arm_helio", "armor")
	await _inspect(S.RING, "rng_thorne", "ring")
	for tab in ["stats", "options", "codex"]:
		menu._tab_btns[tab].pressed.emit()
		await _capture(tab, 12)
		if tab == "stats":
			for key in ["health", "attack", "magic"]:
				menu._stats.plus[key].pressed.emit()
			await _capture("allocation")
	menu.closed.emit()

func _inspect(slot: int, id: String, label: String) -> void:
	menu._store_tabs[slot].pressed.emit()
	menu._select_item(id, true, true)
	await _capture(label, 12)

func _enter(id: String) -> void:
	for it in game.castle.interactables:
		if id == it.interact_id:
			var approach := Vector3.LEFT if id.begins_with("enc_balcony") else Vector3.BACK
			game.player.global_position = it.global_position + approach * 2.6
			game._begin_duel(it)
			game.cam_director._process(1.0)
			game.hud._callout_lbl.hide()
			return

func _rooms(duels_only: bool) -> void:
	# This is a framing fixture, not a playthrough. Stage all twenty
	# opponents, including the four sealed rooms, on the same visit.
	game.castle.open_gate("gate_throne_inner", true)
	game.progression.castle_state.altar_unlocked = true
	for key in game.progression.deathless_killed:
		game.progression.deathless_killed[key] = true
	game.castle.sync_locks()
	for it in game.castle.interactables:
		if it.kind != EBInteractable.Kind.ENEMY:
			continue
		_enter(it.interact_id)
		if not game._in_combat:
			failed = true
			push_error("Could not enter " + it.interact_id)
			continue
		await _capture(it.interact_id + "_duel", 10)
		if duels_only:
			game._end_combat_to_explore()
			continue
		if it.interact_id == "enc_elevator_golem":
			game.combat.phase = EBTypes.CombatPhase.CLASH_QTE
			game.combat.phase_timer = EBCombatEngine.CLASH_DURATION
			game.combat.events.append({"type": "clash_started"})
			game._step_combat(DT)
			await _capture("warden_clash", 26)
			game._on_menu_toggled()
			game._on_restart_battle()
			game.cam_director._process(1.0)
		game.combat._damage_enemy(ceili(game.combat.enemy_max_hp * 0.35), EBTypes.Element.NONE, "slash")
		game._step_combat(DT)
		await _capture(it.interact_id + "_cut", 28)
		if game.hud._god_king_modal.visible:
			game._on_god_king_choice(false)
		game._step_combat(1.70)
		game.combat._damage_enemy(game.combat.enemy_hp, EBTypes.Element.NONE, "slash")
		game._step_combat(DT)
		await _capture(it.interact_id + "_end", 26)
		game._end_combat_to_explore()

func _attacks() -> void:
	for test in [["enc_entry_guard", A.SLASH], ["enc_entry_guard", A.BASH], ["enc_courtyard", A.KICK],
			["enc_balcony1", A.THRUST], ["enc_dungeon_1", A.TITAN_SMASH], ["enc_dungeon_1", A.STEPBACK_CHARGE]]:
		_enter(test[0])
		var attack: String = EBSkinnedRig.ATTACK_POSES[test[1]]
		var move := EBEnemyCatalog.make_move(EBTypes.Dir8.DOWN_RIGHT, test[1], 0.60, 0.24)
		game.combat.enemy.chains = [[move]]
		game._step_combat(game.combat.phase_timer)
		for frame in 44:
			await process_frame
			game._step_combat(DT)
			if frame == 28:
				await _capture(attack + "_windup", 1)
		await _capture(attack + "_impact", 1)
		game._end_combat_to_explore()

func _effects_and_receipt() -> void:
	_enter("enc_entry_guard")
	var duel := game.combat
	game._on_menu_toggled()
	await _capture("pause")
	game._on_combat_resume()
	game.hud.open_rune_pad(duel.player_spells)
	await _capture("runes")
	game.hud.close_rune_pad()
	duel.phase = EBTypes.CombatPhase.CLASH_QTE
	duel.phase_timer = EBCombatEngine.CLASH_DURATION
	duel.events.append({"type": "clash_started"})
	game._step_combat(DT)
	await _capture("clash", 24)
	for i in EBCombatEngine.CLASH_TAPS_NEEDED:
		duel.tap_clash()
	game._step_combat(EBCombatEngine.BLADE_RELEASE + DT)
	await _capture("stab", 18)
	for id in range(EBTypes.SpellId.FIRE, EBTypes.SpellId.DARK + 1):
		game.vfx.clear_effects()
		game.spell_fx.clear_effects()
		game.player_rig.play_pose("idle")
		game._active_enemy_rig.play_pose("idle")
		duel.restart_battle()
		duel.player_spells = [{"id": id, "level": 1}]
		duel.player_hp -= 120
		duel.player_shield_hp -= 4
		duel.cast_spell(id)
		game._step_combat(DT)
		# Retain the old frame-seven sample for comparisons, then the full bloom.
		await _capture("spell_%d_contact" % id, 7)
		await _capture("spell_%d" % id, 8)
	game.spell_fx.clear_effects()
	var prog := game.progression
	prog.item_xp.wpn_ember = prog.required_mastery_xp("wpn_ember") - 28
	prog.char_xp = prog.xp_for_next_level() - 60
	duel.enemy_hp = 1
	duel._enter_break(EBTypes.BreakKind.PARRY)
	game._on_combat_swipe(Vector2.ZERO, Vector2(200, 0))
	game._step_combat(DT)
	await _capture("execution", 32)
	game._step_combat(game._execution_left)
	await _capture("reward", 14)
	game.hud._victory_stats.pressed.emit()
	await _capture("after_reward")
	for key in ["health", "attack", "shield", "magic"]:
		menu._stats.plus[key].pressed.emit()
	await _capture("stat_preview")
