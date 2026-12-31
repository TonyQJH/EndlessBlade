extends "res://tests/test_duel_integration.gd"

## Exercise the actual debug entry, with no filesystem-backed saves.
const Book := preload("res://src/ui/enemy_codex.gd")
const Phase := EBTypes.CombatPhase
const Slot := EBTypes.EquipSlot
const Kind := EBTypes.AttackKind
var book: Book
var worst_point := 0.0
var worst_cut := 0.0
var worst_limb := 0.0

func _run() -> void:
	game = Main.new()
	game.save_manager = saves
	game._settings.muted = true
	root.add_child(game)
	game.set_physics_process(false)
	await physics_frame
	await process_frame
	var profile := game.progression.to_dict()
	var world := game.castle.encounter_snapshot()
	var original := game.combat
	var rng := original._rng.state
	var spot := game.player.global_position
	var speed := Engine.time_scale
	game.hud.armory_menu.open_menu(game.progression, game._settings, "codex", "assassin")
	await process_frame
	book = game.hud.armory_menu._codex
	if not book.practice:
		push_error("Expected a Godot debug build")
		game.free()
		quit(1)
		return
	_tap(book.practice)
	await process_frame
	await process_frame
	_expect(book.setup_panel.is_visible_in_tree() and not book.preview.is_visible_in_tree(), "Switch to practice setup")
	for size_px in [Vector2(1440, 1080), Vector2(2340, 1080), Vector2(1280, 720), Vector2(1920, 1080)]:
		game.hud.armory_menu.size = size_px
		await process_frame
		await process_frame
		var bounds := game.hud.armory_menu.get_global_rect().grow(1)
		var inside := bounds.encloses(book.launch.get_global_rect())
		for picker in book.setup_panel.gear.values():
			inside = inside and bounds.encloses(picker.get_global_rect())
		_expect(inside, "Five trial slots and launch fit at %s" % size_px)
	_pick(Slot.WEAPON, "wpn_poison_scythe")
	_pick(Slot.SHIELD, "shd_crusader")
	_pick(Slot.ARMOR, "arm_plate")
	_pick(Slot.HELM, "hlm_warden")
	_pick(Slot.RING, "rng_elements")
	book.setup_panel.level.value = 27
	book._select_stage(3)
	book.stepback.button_pressed = true
	book.half_speed.button_pressed = true
	await process_frame
	var preview_stats := book._stats.text
	_tap(book.launch)
	if not game._in_combat:
		push_error("Practice launch failed")
		game.free()
		quit(1)
		return
	var c := game.combat
	_expect(book._level.text == "Lv.27" and book.selected.level == 4
		and preview_stats == "生命  %d / %d      攻击  %d" % [c.enemy_hp, c.enemy_max_hp, c.enemy.attack],
		"Practice card matches the chosen level and wounded stage without editing the castle profile")
	_expect(c != original and c.enemy_stage == 3 and c.enemy.level == 27 and c.player_hp == c.player_max_hp
		and c.player_spells.size() == 3 and game.player_rig._weapon_key == "scythe"
		and game.player_rig._shield_key == "tower_shield" and game._active_encounter == null
		and Engine.time_scale == 0.5 * speed, "Draft gear, opponent level, stage and half-speed applied only to this duel")
	game._step_combat(c.phase_timer)
	var first := c.current_chain.duplicate(true)
	_expect(first.size() == 5 and c.current_move.kind == EBTypes.AttackKind.STEPBACK_CHARGE, "Selected opener starts with the optional charge")
	_tap(game.hud._btn_pause)
	await process_frame
	_tap(game.hud._cp_inv_btn)
	_expect(Engine.time_scale == speed and paused and not book.half_speed.button_pressed, "Return to normal speed while paused")
	_tap(game.hud._cp_restart)
	game._step_combat(c.phase_timer)
	_expect(not paused and c.current_chain == first and c.enemy_stage == 3, "Retry repeats the same opening and stage")
	_check_contact(c)
	c._damage_enemy(c.enemy_hp, EBTypes.Element.NONE, "slash")
	game._step_combat(0.01)
	game._step_combat(2.5)
	_expect(paused and game.hud.practice_result == "试战胜利" and not game.hud._victory_panel.visible, "Practice defeat of an enemy never opens the loot screen")
	await process_frame
	_tap(game.hud._cp_restart)
	c._apply_damage_to_player(c.player_hp, EBTypes.Element.NONE, "direct_hit")
	game._step_combat(0.01)
	_expect(paused and game.hud.practice_result == "试战落败", "Defeat is a retry, not a new bloodline")
	await process_frame
	_tap(game.hud._cp_retreat)
	await process_frame
	_expect(not paused and game.combat == original and book.setup_panel.is_visible_in_tree()
		and game.player.global_position == spot and game.player_rig._weapon_key == "wooden_training_sword",
		"Return to the same inspector and restore actual gear, position and engine")
	book.setup_panel._reset()
	_check_all()
	_check_threshold_stroke()
	_expect(game.progression.to_dict() == profile and world == game.castle.encounter_snapshot()
		and game.combat == original and original._rng.state == rng and Engine.time_scale == speed
		and saves.writes.is_empty() and saves.deletes.is_empty(), "No loot, unlock, world, RNG, slot or speed leak")
	game.hud.armory_menu.closed.emit()
	_expect(game._can_explore() and not game._in_combat, "Back to exploration")
	game.free()
	await process_frame
	print("Practice and motion: %d checks, %d failed" % [checks, failed])
	quit(0 if failed == 0 else 1)

func _pick(slot: int, id: String) -> void:
	var picker := book.setup_panel.gear[slot]
	for i in picker.item_count:
		if picker.get_item_metadata(i) == id:
			picker.select(i)
			picker.item_selected.emit(i)
			return
	_expect(false, "Missing trial item: " + id)

func _check_contact(c: EBCombatEngine) -> void:
	# Only part of the drain fits. The bar must withhold that actual gain,
	# not the weapon's uncapped elemental power.
	c.player_hp -= 4
	c.player_element = EBTypes.Element.DRAIN
	c.player_element_power = 12
	c._enter_break(EBTypes.BreakKind.PARRY)
	game._step_combat(0.01)
	var origin := root.get_visible_rect().get_center()
	var before := c.enemy_hp
	var hp_text := game.hud._p_hp_lbl.text
	var enemy_text := game.hud._e_hp_lbl.text
	var drag := InputEventScreenDrag.new()
	drag.index = 4
	_touch(4, origin, true)
	drag.position = origin + Vector2.RIGHT * 90
	root.push_input(drag, true)
	var after := c.enemy_hp
	_expect(after < before and game.player_rig._pose == "swing", "A decisive swipe starts before lift")
	drag.position += Vector2.RIGHT * 115
	root.push_input(drag, true)
	_touch(4, drag.position, false)
	_expect(c.enemy_hp == after and game._buffered_cut.is_empty(), "Finger lift cannot enqueue the committed drag again")
	game._on_combat_swipe(origin, origin + Vector2.UP * 90)
	_expect(c.enemy_hp == after and not game._buffered_cut.is_empty(), "Two swipes in one physics tick cannot stack damage")
	game._step_combat(0.01)
	_expect(c.enemy_hp == after and game.vfx._active_fx.is_empty() and not game._pending_cut.is_empty(),
		"One slash per contact, no sparks during anticipation")
	_expect(c.player_hp == c.player_max_hp and game.hud._e_hp_lbl.text == enemy_text
		and game.hud._p_hp_lbl.text == hp_text, "Damage and capped drain stay off both bars until contact")
	var lead := game._impact_delay
	_expect(lead > 0.12 and game.player_rig._pose_duration > 0.32, "Long scythe takes more time than a short sword")
	for frame in ceili(lead * 60):
		game._physics_process(1.0 / 60.0)
		game.player_rig.advance_pose(1.0 / 60.0)
		game._process(1.0 / 60.0)
	_expect(game._pending_cut.is_empty() and game.vfx._active_fx.size() == 1
		and game.vfx.multimesh.visible_instance_count > 0 and game._active_enemy_rig._pose == "hit_react",
		"Recoil and a visible spark burst at contact, before the freeze")
	_expect(game.hud._e_hp_lbl.text == "%d / %d" % [after, c.enemy_max_hp]
		and game.hud._p_hp_lbl.text == "%d / %d" % [c.player_max_hp, c.player_max_hp],
		"Both bars reflect the strike on the same frame as the sparks")
	game._on_combat_swipe(origin, origin + Vector2.DOWN * 120)
	game._on_combat_swipe(origin, origin + Vector2.LEFT * 120)
	_expect(c.enemy_hp == after and not game._buffered_cut.is_empty(), "No damage while a counter is in hit stop")
	for frame in 9:
		game._physics_process(1.0 / 60.0)
	_expect(c.enemy_hp == after - (before - after) and game._buffered_cut.is_empty()
		and game.player_rig._pose_dir == EBTypes.Dir8.LEFT, "Only the latest buffered follow-up fires after contact")

func _check_threshold_stroke() -> void:
	book.select_enemy("iron_guard")
	book.launch.pressed.emit()
	var c := game.combat
	c._enter_break(EBTypes.BreakKind.PARRY)
	c.enemy_hp = floori(c.enemy_max_hp * 2.0 / 3.0) + 1
	game._step_combat(0.001)
	game._on_combat_swipe(Vector2.ZERO, Vector2.RIGHT * 120)
	game._step_combat(0.001)
	_expect(c.phase == Phase.PHASE_TRANSITION and game.player_rig._pose == "swing"
		and game.player_trail.emitting and not game._can_fight(), "Threshold keeps the crossing cut but locks further attacks")
	for i in 8:
		game.player_rig.advance_pose(1.0 / 60)
		game._step_combat(1.0 / 60)
	_expect(game.player_rig._interlude == "guard" and game._active_enemy_rig._interlude == "retreat"
		and game.vfx._active_fx.size() == 1 and game._hit_stop_timer <= 0,
		"One contact hands off to both actors without an extra hit stop")
	game._step_combat(c.phase_timer + 0.03)
	_expect(c.phase == Phase.NEUTRAL and is_equal_approx(c.phase_timer, 0.52)
		and game.player_rig._pose == "idle" and game._can_fight(), "Insert borrows no time from the next exchange")
	game._on_menu_toggled()
	game.hud.retreat_battle_pressed.emit()

## Physical samples, not just timer checks. Thrust and hammer aim for one
## point. The cutting edge can cross anywhere on the near side of the body.
func _check_attacks(foe: EBSkinnedRig, enemy: Dictionary) -> void:
	var hero := game.player_rig
	var shoulder := hero.to_global(Vector3(0, hero.rig_height * 0.68, hero.rig_height * 0.12))
	var low := shoulder - Vector3.UP * 0.50
	var high := shoulder + Vector3.UP * 0.42
	for rate: int in [30, 60, 120]:
		var point := 0.0
		var cut := 0.0
		var limb := 0.0
		for chain in enemy.chains:
			for move: Dictionary in chain:
				if move.kind == Kind.STEPBACK_CHARGE:
					continue
				foe.begin_windup(move)
				foe.advance_pose(move.windup)
				foe.begin_strike(move)
				var remaining: float = move.active * EBCombatEngine.IMPACT_FRACTION
				while remaining > 0.000001:
					var dt := minf(1.0 / rate, remaining)
					foe.advance_pose(dt)
					remaining -= dt
				var edge := foe.get_blade_world_segment()
				match int(move.kind):
					Kind.TITAN_SMASH, Kind.THRUST:
						var nearest := Geometry3D.get_closest_point_to_segment(shoulder, edge[0], edge[1])
						point = maxf(point, shoulder.distance_to(nearest))
					Kind.SLASH:
						var pair := Geometry3D.get_closest_points_between_segments(low, high, edge[0], edge[1])
						cut = maxf(cut, pair[0].distance_to(pair[1]))
					Kind.KICK, Kind.BASH:
						var contact := foe.shield_contact(0.0) # Shield centre, or empty fist.
						if move.kind == Kind.KICK:
							contact = foe.to_global(foe._bone_local_xform("LeftFoot").origin)
						elif foe._is_dual_wield:
							contact = foe.to_global(foe._bone_local_xform("LeftForeArm").origin)
						limb = maxf(limb, contact.distance_to(Geometry3D.get_closest_point_to_segment(contact, low, high)))
		_expect(point < 0.05 and cut < 0.26 and limb < 0.32,
			"%s at %d Hz; shoulder %.3f, cut %.3f, limb %.3f m" % [enemy.id, rate, point, cut, limb])
		worst_point = maxf(worst_point, point)
		worst_cut = maxf(worst_cut, cut)
		worst_limb = maxf(worst_limb, limb)

func _check_all() -> void:
	var styles := {}
	var hits := {}
	for id in book.roster.buttons:
		book.select_enemy(id)
		book._select_stage(1)
		book.launch.pressed.emit()
		var c := game.combat
		var foe := game._active_enemy_rig
		var move: Dictionary = c.enemy.chains[0][0]
		hits[id] = move.windup + move.active * EBCombatEngine.IMPACT_FRACTION
		_expect(game._in_combat and c.enemy.id == id and foe._model_key == book.preview._rig._model_key
			and is_equal_approx(foe.inertia, c.enemy.weight) and foe._pose == "ready"
			and foe._pose_duration < c.phase_timer, id + ": ready pose fits inside the regular opening beat")
		_check_attacks(foe, c.enemy)
		game.cam_director._process(1.0)
		for stage in [2, 3]:
			c._damage_enemy(ceili(c.enemy_max_hp * 0.35), EBTypes.Element.NONE, "slash")
			game._step_combat(0.001)
			var style := c.active_cutscene_style
			styles[style] = true
			var ok: bool = c.phase == Phase.PHASE_TRANSITION and c.enemy_stage == stage and foe._interlude == style
			for frame in 36:
				var dt := float(c.enemy.regroup_time + (0.15 if stage == 3 else 0.0)) / 38
				game._step_combat(dt)
				foe.advance_pose(dt)
				game.player_rig.advance_pose(dt)
				game.cam_director._process(dt)
				ok = ok and game.cam_director.camera.is_position_in_frustum(foe.spell_target())
				if style == "fury_roar" and frame == floori(38 * EBSkinnedRig.Regroup.LANDING):
					var tip := foe.blade_tip.global_position
					var height := tip.y - foe.global_position.y
					_expect(absf(height) < 0.24 and game.cam_director.camera.is_position_in_frustum(tip)
						and game.vfx._active_fx.size() == 1 and c.stats.damage_taken == 0,
						"%s: one visible, harmless floor impact, tip %.3f m above ground" % [id, height])
			game._step_combat(c.phase_timer + 0.001)
			_expect(ok and c.phase == Phase.NEUTRAL and foe._pose == "idle" and game.player_rig._pose == "idle"
				and game.input_router.mode == EBInputRouter.Mode.COMBAT, id + ": " + style + " remains visible through return to play")
		game._on_menu_toggled()
		game.hud.retreat_battle_pressed.emit()
	_expect(styles.size() == 10, "Two original interludes for each of five fighting styles")
	_expect(hits.assassin < hits.iron_guard and hits.iron_guard < hits.iron_warden
		and hits.iron_warden < hits.iron_golem and hits.iron_golem > 2.0 * hits.assassin,
		"Short blade, sword, heavy shield and giant have distinct time to impact")
	print("First impact (s), paired / sword / pole / shield / giant: %.3f / %.3f / %.3f / %.3f / %.3f" %
		[hits.assassin, hits.iron_guard, hits.horned_guardian, hits.iron_warden, hits.iron_golem])
	print("Unguarded: point-strike error %.1f mm, lateral clearance: cuts %.2f m, limbs %.2f m" %
		[1000.0 * worst_point, worst_cut, worst_limb])
