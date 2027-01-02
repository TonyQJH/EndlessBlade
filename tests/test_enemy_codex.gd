extends "res://tests/test_duel_integration.gd"

## godot --headless --path . --fixed-fps 60 --script res://tests/test_enemy_codex.gd
## Use the real menus and memory saves. The inspector owns the only clock
## advanced by the move sweep; the live world, combat RNG and save stay put.
const Book := preload("res://src/ui/enemy_codex.gd")
const Viewer := Book.Preview
const Trial := preload("res://src/core/trial_run.gd")
const REPORT := "res://docs/m35-opponents.txt"
var book: Book
var sequences_tested := 0
var attacks_tested := 0
var sounds: Array[int] = []
var records := PackedStringArray()

func _run() -> void:
	game = Main.new()
	game.save_manager = saves
	game._settings.muted = true
	root.add_child(game)
	await physics_frame
	await process_frame
	game.set_physics_process(false)
	game._update_explore_hud()
	var ledger := game.progression.to_dict()
	var rng := game.combat._rng.state
	var placed := game.castle.encounter_snapshot()
	var hud := game.hud
	var menu := hud.armory_menu
	_tap(hud._btn_scout)
	await process_frame
	_expect(hud._scout_panel.visible and hud._scout_id == "iron_guard", "On-site scouting selects the nearest enemy")
	_tap(hud._scout_inspect)
	await process_frame
	book = menu._codex
	if not book:
		push_error("Scout did not open a codex")
		quit(1)
		return
	_expect(not hud._scout_panel.visible and book.selected.id == "iron_guard" and not game.castle.visible
		and game.input_router.mode == EBInputRouter.Mode.MENU, "Scout hands input to one modal inspector")
	var live: EBSkinnedRig = game.castle.enemy_rigs.enc_entry_guard
	var viewer := book.preview
	_expect(viewer._rig != live and viewer._rig.get_world_3d() != live.get_world_3d()
		and not viewer._rig.is_processing(), "Independent viewport, no automatic second pose tick")
	viewer.set_process(false)
	menu.demo_strike.connect(func(kind: int): sounds.append(kind))
	await _touch_controls()
	await _layout()
	_expect(book.roster.buttons.size() == 42 and placed.size() == 20, "42 profiles including twenty actual castle entries")
	var icons := {}
	for id in book.roster.buttons:
		book.select_enemy(id)
		var portrait := Book.Art.portrait(id, 90.0)
		if portrait.texture is AtlasTexture:
			icons[portrait.texture.region] = true
		portrait.free()
		if placed.has(id):
			_expect(book.selected == placed[id].enemy and not placed[id].location.is_empty(),
				id + ": exact current encounter including resistances")
		_profile(id)
	_expect(icons.size() == 42, "One distinct baked portrait cell per profile")
	# Fourteen new base phrases, each available with and without the
	# stage 2/3 stepback: 37*5 authored attacks plus 14*2 prefixes.
	_expect(sequences_tested == 428 and attacks_tested == 1443,
		"Stage and optional stepback coverage: %d / %d" % [sequences_tested, attacks_tested])
	_tap(book.play)
	menu.buy_requested.emit("shd_iron_guard", true)
	menu.setting_changed.emit("music", 0)
	menu.reset_character_requested.emit()
	menu.save_slot_changed.emit(2)
	_tap(menu._tab_btns.store)
	_expect(viewer.phase == Viewer.Phase.IDLE and not viewer.is_processing()
		and viewer._viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "Switching away stops playback and drawing")
	menu.closed.emit()
	await process_frame
	_expect(not menu.visible and game.castle.visible and game.player.exploration_enabled
		and game.input_router.mode == EBInputRouter.Mode.EXPLORE, "Close returns movement to exploration")
	_expect(placed == game.castle.encounter_snapshot() and ledger == game.progression.to_dict()
		and game.combat._rng.state == rng and game.combat.events.is_empty() and not game._in_combat
		and saves.writes.is_empty() and saves.deletes.is_empty() and game._active_slot == 0,
		"Browsing is read-only, including stale taps from other tabs")
	# A non-first profile, then a rebuild from a different run.
	hud.show_scout_info(placed.iron_warden.enemy)
	await process_frame
	_tap(hud._scout_inspect)
	await process_frame
	await process_frame # The scroll container applies the new offset during layout.
	book = menu._codex
	var list_rect := book.roster.get_global_rect()
	var item_rect := book.roster.buttons.iron_warden.get_global_rect()
	_expect(book.selected.id == "iron_warden" and list_rect.encloses(item_rect),
		"Reveal the actual scout even below the fold: %s at %s inside %s" % [book.selected.id, item_rect, list_rect])
	game.progression.bloodline = 2
	game.progression.castle_state.defeated_rooms.append("enc_entry_guard")
	game.castle.build_castle(game.progression)
	menu.refresh(game.progression, {"slot_idx": 1})
	await process_frame
	book = menu._codex
	_expect(book.selected.level == 6 and book._placed.iron_guard.defeated and book._placed.the_god_king.locked
		and book._entries.the_god_king.resistances == [EBTypes.Element.SPECTRUM], "A rebuilt castle replaces all previous placement data")
	_tap(menu._tab_btns.codex)
	_expect(menu._codex == book, "Reselecting the current tab does not reload the actor")
	menu.closed.emit()
	_expect(not menu.visible and not book.preview.is_processing(), "Can exit directly from the read-only tab")
	game.free()
	var report := "黄金高塔 · 第 1 轮回，等级 1。城堡 / 试炼首轮站点 / 常规属性（附魔招数:基础招数） / 身体 / 主手 / 副手 / 头饰 / 基础连招数 / 三阶段招次（含后撤变体） / 动作→出招音源\n"
	report += "由 tests/test_enemy_codex.gd -- --record 生成。未布置表示本轮没有独立战点。六处守卫按轮回轮换，刻名人在机房连战第二场登场。\n"
	report += "\n".join(records) + "\n"
	if failed == 0 and OS.get_cmdline_user_args().has("--record"):
		var file := FileAccess.open(REPORT, FileAccess.WRITE)
		if file:
			file.store_string(report)
			file.close()
	_expect(FileAccess.get_file_as_string(REPORT).replace("\r\n", "\n") == report,
		"Review encounter, element or equipment changes and regenerate the roster with -- --record")
	print("对手图鉴：%d 档案，%d 组连招，%d 次出招，%d 项检查，%d 失败" % [
		records.size(), sequences_tested, attacks_tested, checks, failed])
	quit(0 if failed == 0 else 1)

func _drag(index: int, pos: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = pos
	root.push_input(event, true)

func _touch_controls() -> void:
	var viewer := book.preview
	var origin := viewer.get_global_rect().get_center()
	var offset := Vector2.RIGHT * viewer.get_global_rect().size.x * 0.25
	var angle := viewer._turntable.rotation.y
	_touch(5, origin, true)
	_touch(8, origin, true)
	_drag(8, origin - offset)
	_touch(8, origin - offset, false)
	_expect(is_equal_approx(viewer._turntable.rotation.y, angle), "A second finger cannot take the turntable")
	_drag(5, origin + offset)
	_touch(5, origin + offset, false)
	_expect(is_equal_approx(viewer._turntable.rotation.y, angle + PI / 2) and viewer._touch_id == -1,
		"Dragging a quarter of the stage turns the model 90 degrees")
	_tap(book.reset)
	_expect(viewer._auto_spin and is_equal_approx(viewer._home, viewer._turntable.rotation.y),
		"Reset returns to the home angle rather than the prior auto-rotation offset")
	_tap(book.sequences[1])
	await process_frame
	_tap(book.half_speed)
	_tap(book.strikes[1])
	var move: Dictionary = book.moves[1]
	viewer._process(move.windup)
	_expect(viewer.move_index == 1 and viewer.slow and viewer.phase == Viewer.Phase.WINDUP
		and is_equal_approx(viewer._remaining, move.windup * 0.5), "Half-speed single shield bash")
	_tap(book.play)
	var held := viewer._rig._pose_time
	viewer._process(3.0)
	_expect(viewer.paused and viewer._rig._pose_time == held and sounds.is_empty(), "Pause freezes the entire pose clock")
	_tap(book.play)
	game.sfx.muted = false
	var cursor := game.sfx._next_player
	viewer._process(4.0)
	_expect(viewer.phase == Viewer.Phase.IDLE and sounds == [EBTypes.AttackKind.BASH]
		and _issued_cues(cursor, ["shield_rush"]), "One strike and one matching sound even on a long frame")
	game.sfx.muted = true
	sounds.clear()
	_tap(book.half_speed)
	_tap(book.play)
	viewer._process(10.0)
	_expect(sounds == [EBTypes.AttackKind.SLASH, EBTypes.AttackKind.BASH, EBTypes.AttackKind.SLASH]
		and viewer.phase == Viewer.Phase.IDLE, "Whole chain preserves the order of cues")
	_tap(book.filters[2])
	await process_frame
	_expect(_visible_rows() == 22 and not book._placed.has(book.selected.id), "Filter out all castle enemies")
	# Put the roster at a deterministic scroll offset after a filter change.
	_tap(book.filters[0])
	await process_frame
	await process_frame
	book.roster.scroll_vertical = 0
	var current: String = book.selected.id
	var row := book.roster.get_global_rect().get_center()
	_touch(3, row, true)
	_drag(3, row + Vector2.UP * 225)
	_touch(3, row + Vector2.UP * 225, false)
	_expect(book.roster.scroll_vertical > 100 and book.selected.id == current, "A scroll never selects a passing portrait")
	_tap(book.filters[1])
	await process_frame
	_tap(book.roster.buttons.assassin)
	_expect(_visible_rows() == 20 and book.selected.id == "assassin", "A row tap selects the dual-wield actor")
	_tap(book.stages[2])
	await process_frame
	_tap(book.stepback)
	_expect(book.moves.size() == 5 and book.moves[0].blockable and not book.moves[0].parryable,
		"Optional late-stage charge can be blocked")
	_tap(book.play)
	viewer._process(0.2)
	_tap(book.stages[0])
	_expect(viewer.phase == Viewer.Phase.IDLE and not book.stepback.visible and book.moves.size() == 4,
		"Changing scenario aborts the current move and clears the optional charge")
	var rising: Dictionary = book.moves.back()
	book.strikes.back().pressed.emit()
	viewer._process(rising.windup + rising.active * 0.5)
	_expect(not viewer._opening.visible and viewer.phase == Viewer.Phase.STRIKE,
		"Codex does not teach a preemptive stab before the blade passes")
	viewer._process(rising.active * 0.5 + rising.recovery + EBEnemyCatalog.Motion.RECOIL + 0.05)
	_expect(viewer.phase == Viewer.Phase.OPENING and viewer._opening.visible and viewer._rig._pose == "staggered",
		"Only the dodged single-move lesson shows the follow-through target")
	viewer.stop()
	_expect(not viewer._opening.visible, "Reset removes the simulated opportunity")
	_tap(book.filters[0])
	await process_frame
	book.select_enemy("zero_mech")
	await process_frame
	_tap(book.sequences[1])
	_tap(book.stages[2])
	_expect(not book.stepback.visible and book.moves.size() == 1 and not book.moves[0].blockable
		and "只能闪避" in book.strikes[0].accessibility_name, "Innate charge is not the blockable stage prefix")

func _visible_rows() -> int:
	return book.roster.buttons.values().filter(func(row: Button): return row.visible).size()

func _layout() -> void:
	var menu := game.hud.armory_menu
	for area: Vector2 in [Vector2(1440, 1080), Vector2(2340, 1080), Vector2(1280, 720), Vector2(1920, 1080)]:
		menu.size = area
		for id in ["assassin", "archarin", "ealoseum"]:
			book.select_enemy(id)
			book.stages[2].pressed.emit()
			book.stepback.set_pressed_no_signal(true)
			book.stepback.pressed.emit()
			await process_frame
			await process_frame
			var outside := PackedStringArray()
			var bounds := menu.get_global_rect().grow(1)
			for control: Control in book.find_children("*", "Control", true, false):
				if control.is_visible_in_tree() and not book.roster.is_ancestor_of(control) \
						and not bounds.encloses(control.get_global_rect()):
					outside.append("%s: %s" % [control.name, control.get_global_rect()])
			_expect(outside.is_empty(), "%s: outside %s: %s" % [id, area, outside])

func _profile(id: String) -> void:
	var enemy := book.selected
	var rig := book.preview._rig
	var style := EBAssetRegistry.enemy_visual_profile(id, enemy.archetype)
	_expect(id == enemy.id and rig._model_key == style.model and rig._weapon_key == style.weapon
		and rig._shield_key == style.shield and rig._helm_key == style.get("helmet", "")
		and (rig.find_child("HelmCrest", true, false) != null) == style.has("crest"),
		id + ": mounted body, weapon, shield and headgear")
	var previous := attacks_tested
	var cues := {}
	for stage in range(1, 4):
		book.stages[stage - 1].pressed.emit()
		for i in enemy.chains.size():
			book._select_chain(i)
			var variants := 2 if book.stepback.visible else 1
			for choice in variants:
				book.stepback.set_pressed_no_signal(choice == 1)
				book.stepback.pressed.emit()
				var ok := _sequence(stage, i, choice, cues)
				_expect(ok, "%s: stage %d chain %d prefix %d" % [id, stage, i, choice])
	var place: String = book._placed[id].location if book._placed.has(id) else "未布置"
	var station := Trial.WATCH.find(id) + 1
	var enchanted := 0
	var base_count := 0
	for combo: Array in enemy.chains:
		base_count += combo.size()
		for move: Dictionary in combo:
			enchanted += int(move.element != EBTypes.Element.NONE)
	var edge := "%s（%d:%d）" % [EBTypes.element_name_zh(enemy.element), enchanted, base_count]
	var offhand: String = style.weapon if rig._is_dual_wield else style.shield
	if rig.archetype == EBTypes.EnemyArchetype.POLEARM:
		offhand = "同握长柄"
	var ornaments := PackedStringArray()
	for key in ["helmet", "crest"]:
		if style.has(key):
			ornaments.append(style[key])
	records.append("%s %s · %s / %s / %s / %s / %s / %s / %s / %d / %d / %s" % [
		enemy.name_zh, id, place, str(station) if station else "—", edge, style.model, style.weapon, offhand if offhand else "—",
		"+".join(ornaments) if not ornaments.is_empty() else "—",
		enemy.chains.size(), attacks_tested - previous, ", ".join(cues.keys())])

func _sequence(stage: int, index: int, prefix: int, cues: Dictionary) -> bool:
	var viewer := book.preview
	var rig := viewer._rig
	var base: Array = book.selected.chains[index]
	var ok := book.moves.size() == base.size() + prefix
	viewer._turntable.rotation.y = [0.22, PI / 2.0, PI][stage - 1] + prefix * 0.42
	sounds.clear()
	book.play.pressed.emit()
	for i in book.moves.size():
		var move: Dictionary = book.moves[i]
		var standing := {}
		if move.kind == EBTypes.AttackKind.STEPBACK_CHARGE:
			for bone in ["LeftFoot", "RightFoot"]:
				standing[bone] = rig._bone_local_xform(bone).origin.y
		if i >= prefix:
			var raw: Dictionary = base[i - prefix]
			var speed: float = [1.0, 0.92, 0.85][stage - 1]
			ok = ok and is_equal_approx(move.windup, maxf(0.28, raw.windup * speed)) and move.kind == raw.kind
		viewer._process(move.windup * 0.90)
		var socket := rig.socket_shield_l if move.get("offhand", false) else rig.socket_weapon_r
		ok = ok and viewer.phase == Viewer.Phase.WINDUP and viewer.move_index == i and book.strikes[i].button_pressed \
			and rig._telegraph_light.visible and rig._telegraph_light.light_color == EBSkinnedRig.tell_color(move) \
			and rig.blade_tip.get_parent() == socket and rig.blade_base.get_parent() == socket \
			and viewer._cam.is_position_in_frustum(rig.blade_tip.global_position)
		viewer._process(move.windup * 0.10)
		if not standing.is_empty():
			ok = ok and rig._cur_pivot_offset.z < 0 and _planted(standing)
		viewer._process(move.active * EBCombatEngine.IMPACT_FRACTION)
		if not standing.is_empty():
			ok = ok and rig._cur_pivot_offset.z > 0 and _planted(standing)
		var cue: String = EBSfxSynth.ATTACK_SFX[move.kind]
		cues[("左手" if move.get("offhand", false) else "") + EBSkinnedRig.ATTACK_POSES[move.kind] + "→" + cue] = true
		ok = ok and viewer.phase == Viewer.Phase.STRIKE and rig._pose == EBSkinnedRig.ATTACK_POSES[move.kind] \
			and rig._pose_dir == move.dir and sounds.size() == i + 1 and sounds[i] == move.kind \
			and game.sfx._streams[cue].get_length() > 0 and viewer._cam.is_position_in_frustum(rig.blade_tip.global_position)
		viewer._process(move.active * (1.0 - EBCombatEngine.IMPACT_FRACTION) + move.recovery * 0.5)
		ok = ok and viewer.phase == Viewer.Phase.RECOVERY
		viewer._process(move.recovery * 0.5)
		attacks_tested += 1
	sequences_tested += 1
	return ok and viewer.phase == Viewer.Phase.IDLE and rig._pose == "idle"

func _planted(standing: Dictionary) -> bool:
	var rig := book.preview._rig
	var plinth := book.preview._plinth
	for bone in standing:
		var joint := rig._bone_local_xform(bone).origin
		var foot := plinth.to_local(rig.to_global(joint))
		var lift := absf(joint.y - standing[bone])
		if lift > 0.02 or Vector2(foot.x, foot.z).length() > (plinth.mesh as CylinderMesh).top_radius:
			push_error("%s: %s at %s, %.1f mm from standing height" % [book.selected.id, bone, foot, lift * 1000])
			return false
	return true
