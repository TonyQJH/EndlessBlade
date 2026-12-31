extends Node3D

## EndlessBlade Main Scene Controller — connects:
##  - HD Connected Dark Citadel (EBCastleMap + Poly Haven CC0 PBR)
##  - Skinned characters and fitted equipment (EBSkinnedRig)
##  - Android-First Multi-Touch + Desktop Input (EBInputRouter)
##  - Seamless Camera Transitions + 2/3 & 1/3 HP Cutscenes + 0 HP Death Execution (EBCameraDirector)
##  - Duel engine, recorded and synthesized sound, and HUD (EBGameHud)

var progression: EBProgression = EBProgression.new()
var save_manager: EBSaveManager = EBSaveManager.new()
var combat: EBCombatEngine = EBCombatEngine.new()
var rune_recognizer: EBRuneRecognizer = EBRuneRecognizer.new()

var castle: EBCastleMap
var player: EBPlayerController
var player_rig: EBSkinnedRig
var cam_director: EBCameraDirector
var input_router: EBInputRouter
var hud: EBGameHud
var sfx: EBSfxSynth
var vfx: EBHitVfx
var player_trail: EBBladeTrail
var enemy_trail: EBBladeTrail

var _in_combat: bool = false
var _combat_paused: bool = false
var _in_execution: bool = false
var _execution_left: float = 0.0
var _pending_rewards: Dictionary = {}
var _active_encounter: EBInteractable = null
var _active_enemy_rig: EBSkinnedRig = null
var _hit_stop_timer: float = 0.0
var _step_sound_timer: float = 0.0
var _god_king_stage2_zoom: bool = false
var _active_slot: int = 0
var _settings: Dictionary = {
	"muted": false,
	"invert_y": false,
	"large_dodge": false,
	"slot_idx": 0,
}

func _ready() -> void:
	_settings["slot_idx"] = _active_slot
	if save_manager.has_slot(_active_slot):
		progression = save_manager.load_slot(_active_slot)

	sfx = EBSfxSynth.new()
	sfx.muted = bool(_settings["muted"])
	add_child(sfx)

	vfx = EBHitVfx.new()
	add_child(vfx)

	# Visual frame order: animate rigs (0), sample sockets (1), draw ribbons (2).
	process_priority = 1
	player_trail = EBBladeTrail.new()
	player_trail.process_priority = 2
	add_child(player_trail)

	enemy_trail = EBBladeTrail.new()
	enemy_trail.process_priority = 2
	enemy_trail.trail_color = Color(1.0, 0.35, 0.25, 0.90)
	add_child(enemy_trail)

	castle = EBCastleMap.new()
	add_child(castle)
	castle.build_castle(progression)

	player = EBPlayerController.new()
	player.position = Vector3(0.0, 0.1, 1.8)
	add_child(player)

	player_rig = EBSkinnedRig.new()
	player_rig.apply_player_loadout(progression.equipped)
	player_rig.rotation.y = PI
	player.add_child(player_rig)
	player.rig = player_rig

	cam_director = EBCameraDirector.new()
	add_child(cam_director)
	cam_director.attach_player(player)

	input_router = EBInputRouter.new()
	input_router.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(input_router)
	input_router.pause_requested.connect(_on_menu_toggled)
	input_router.explore_look.connect(func(d: Vector2) -> void: cam_director.apply_look_delta(d, bool(_settings.get("invert_y", false))))
	input_router.combat_swipe.connect(_on_combat_swipe)
	input_router.combat_tap.connect(_on_combat_tap)
	input_router.shield_hold_changed.connect(_on_shield_hold)

	hud = EBGameHud.new()
	add_child(hud)
	hud.dodge_left_down.connect(_on_dodge_pressed.bind(EBTypes.DodgeSide.LEFT))
	hud.dodge_left_up.connect(_on_dodge_released.bind(EBTypes.DodgeSide.LEFT))
	hud.dodge_right_down.connect(_on_dodge_pressed.bind(EBTypes.DodgeSide.RIGHT))
	hud.dodge_right_up.connect(_on_dodge_released.bind(EBTypes.DodgeSide.RIGHT))
	hud.shield_pointer.connect(input_router.handle_shield_input)
	hud.super_pressed.connect(_on_super_clicked)
	hud.magic_pressed.connect(_on_magic_clicked)
	hud.clash_tapped.connect(_on_clash_tapped)
	hud.stab_tapped.connect(_on_stab_tapped)
	hud.fast_forward_pressed.connect(_on_fast_forward)
	hud.interact_tapped.connect(_on_interact_by_id)
	hud.scout_tapped.connect(_on_scout_tapped)
	hud.menu_toggled.connect(_on_menu_toggled)
	hud.overlay_changed.connect(_on_overlay_changed)
	hud.combat_resume_pressed.connect(_on_combat_resume)
	hud.restart_battle_pressed.connect(_on_restart_battle)
	hud.retreat_battle_pressed.connect(_on_retreat_battle)
	hud.combat_setting_toggled.connect(_on_combat_setting_toggled)
	hud.god_king_choice.connect(_on_god_king_choice)
	hud.rune_stroke_completed.connect(_on_rune_stroke_finished)

	# Wire Non-Combat 5-Page Armory & Character Suite signals (strictly unreachable during combat!)
	hud.armory_menu.closed.connect(_on_armory_closed)
	hud.armory_menu.selection_pressed.connect(sfx.play.bind("ui_click", -13.0, 0.02))
	hud.armory_menu.equip_requested.connect(_on_equip_item)
	hud.armory_menu.sell_requested.connect(_on_sell_item)
	hud.armory_menu.buy_requested.connect(_on_buy_item)
	hud.armory_menu.master_now_requested.connect(_on_master_now)
	hud.armory_menu.use_potion_requested.connect(_on_use_potion)
	hud.armory_menu.stat_upgrade_requested.connect(_on_stat_upgrade)
	hud.armory_menu.restat_requested.connect(_on_restat)
	hud.armory_menu.restart_bl1_requested.connect(_on_restart_bl1)
	hud.armory_menu.reset_character_requested.connect(_on_reset_character)
	hud.armory_menu.save_slot_changed.connect(_on_save_slot_changed)
	hud.armory_menu.setting_changed.connect(_on_setting_changed)

	hud.set_mode_combat(false)
	hud.update_explore_status(progression)
	sfx.play_bgm("explore")

func _exit_tree() -> void:
	if _combat_paused:
		get_tree().paused = false

func _physics_process(dt: float) -> void:
	if _combat_paused or hud.is_any_overlay_open():
		return
	if _hit_stop_timer > 0.0:
		_hit_stop_timer -= dt
		return

	castle.step_torches(dt, player.global_position)

	if not _in_combat:
		player.step_movement(dt, input_router.move_vector, input_router.is_sprinting, cam_director.yaw)
		player_rig.set_locomotion(player.move_speed_ratio)
		hud.set_joystick_visual(input_router.joy_active, input_router.joy_origin, input_router.joy_current, input_router.is_sprinting)
		if player.move_speed_ratio > 0.15 and player.is_on_floor():
			_step_sound_timer -= dt
			if _step_sound_timer <= 0.0:
				sfx.play_step()
				_step_sound_timer = 0.28 if input_router.is_sprinting else 0.42
		_update_explore_hud()

		if Input.is_action_just_pressed("interact"):
			var nearest := _find_nearest_in_range()
			if nearest != null:
				_on_interact(nearest)
	else:
		_step_combat(dt)

func _process(_dt: float) -> void:
	if not _in_combat or _combat_paused or _in_execution:
		return
	if player_rig._pose == "idle" and combat.is_blocking and combat.player_shield_hp > 0:
		player_rig.play_pose("block", 0.55)
	_sample_blade(player_rig, player_trail)
	_sample_blade(_active_enemy_rig, enemy_trail)

func _play_swing(rig: EBCharacterRig, trail: EBBladeTrail, pose: String, duration: float, dir: int) -> void:
	# Even two consecutive swings in the same direction need separate ribbons.
	trail.clear_trail()
	trail.emitting = true
	rig.play_pose(pose, duration, dir)

func _sample_blade(rig: EBCharacterRig, trail: EBBladeTrail) -> void:
	if not trail.emitting:
		return
	if rig == null or rig._pose not in ["swing", "jump_finisher", "parry"]:
		trail.emitting = false
		trail.clear_trail()
	elif rig._pose_time >= 0.24:
		trail.emitting = false
	else:
		var segment := rig.get_blade_world_segment()
		trail.push_segment(segment[0], segment[1])

func _can_explore() -> bool:
	return not _in_combat and player.exploration_enabled and not hud.is_any_overlay_open()

func _can_use_armory() -> bool:
	return not _in_combat and hud.armory_menu.visible and not hud.is_dialog_open()

func _duel_active() -> bool:
	return _in_combat and not _combat_paused and not _in_execution and not hud.is_any_overlay_open()

func _can_fight(may_interrupt_rune: bool = false) -> bool:
	return _duel_active() and (may_interrupt_rune or not combat.magic_drawing) and combat.phase not in [
		EBTypes.CombatPhase.GOD_KING_CHOICE, EBTypes.CombatPhase.PHASE_TRANSITION,
		EBTypes.CombatPhase.VICTORY, EBTypes.CombatPhase.DEFEAT,
	]

func _update_explore_hud() -> void:
	hud.update_explore_status(progression)
	var nearest := _find_nearest_in_range()
	var nearest_enemy := _find_nearest_enemy_scout()
	if nearest != null and cam_director.camera != null:
		var world_pt := nearest.global_position + nearest.marker_offset
		var behind := cam_director.camera.is_position_behind(world_pt)
		var screen_pt := cam_director.camera.unproject_position(world_pt) if not behind else Vector2(-999, -999)
		hud.update_interact_prompt(nearest, screen_pt, not behind, nearest_enemy != null)
	else:
		hud.update_interact_prompt(null, Vector2.ZERO, false, nearest_enemy != null)

func _step_combat(dt: float) -> void:
	if not _in_combat or _combat_paused or hud.is_any_overlay_open():
		return
	if _in_execution:
		_execution_left -= dt
		if _execution_left <= 0.0:
			_finish_duel_victory(_pending_rewards)
		return

	if Input.is_action_just_pressed("dodge_left"):
		_on_dodge_pressed(EBTypes.DodgeSide.LEFT)
	elif Input.is_action_just_pressed("dodge_right"):
		_on_dodge_pressed(EBTypes.DodgeSide.RIGHT)
	if Input.is_action_just_released("dodge_left"):
		_on_dodge_released(EBTypes.DodgeSide.LEFT)
	if Input.is_action_just_released("dodge_right"):
		_on_dodge_released(EBTypes.DodgeSide.RIGHT)
	if Input.is_action_just_pressed("shield_block"):
		_on_shield_hold(true)
	elif Input.is_action_just_released("shield_block"):
		_on_shield_hold(false)
	if Input.is_action_just_pressed("super_attack"):
		_on_super_clicked()
	if Input.is_action_just_pressed("cast_magic"):
		_on_magic_clicked()

	player_rig.extend_dodge(combat.hold_dodge_extend(dt))
	combat.step(dt)
	_process_combat_events()
	if _in_combat:
		hud.update_combat_status(combat, progression)

func _on_interact_by_id(interact_id: String) -> void:
	for it in castle.interactables:
		if it.interact_id == interact_id:
			_on_interact(it)
			return

func _on_interact(it: EBInteractable) -> void:
	if not _can_explore() or not it.is_in_range(player.global_position):
		return
	match it.kind:
		EBInteractable.Kind.GOLD_BAG:
			var g: int = int(round(float(it.payload["gold"]) * (1.0 + float(progression.get_bonus_tier(EBTypes.BonusType.GOLD)) * 0.25)))
			progression.gold += g
			(progression.castle_state["picked_loot"] as Array).append(it.interact_id)
			it.mark_consumed()
			sfx.play("coin")
			hud.show_callout("+%d G" % g, Color(1.0, 0.86, 0.36), 1.0)
			save_manager.save_slot(_active_slot, progression)
		EBInteractable.Kind.POTION:
			progression.potions += int(it.payload.get("potions", 1))
			(progression.castle_state["picked_loot"] as Array).append(it.interact_id)
			it.mark_consumed()
			sfx.play("potion_pickup", -4.0)
			hud.show_callout("生命药水 +1", Color(0.95, 0.42, 0.48), 1.0)
			save_manager.save_slot(_active_slot, progression)
		EBInteractable.Kind.CHEST:
			var g: int = int(round(float(it.payload["gold"]) * (1.0 + float(progression.get_bonus_tier(EBTypes.BonusType.GOLD)) * 0.25)))
			progression.gold += g
			(progression.castle_state["opened_chests"] as Array).append(it.interact_id)
			it.mark_consumed()
			sfx.play("chest_open", -5.0)
			sfx.play("coin", -8.0)
			vfx.spawn_sparks(it.global_position + Vector3(0, 0.7, 0), Color(1.0, 0.85, 0.30), 18, 4.5)
			hud.show_callout("宝箱 +%d G" % g, Color(1.0, 0.86, 0.36), 1.2)
			save_manager.save_slot(_active_slot, progression)
		EBInteractable.Kind.PORTAL:
			var dest: Vector3 = it.payload["dest"]
			_stop_movement()
			player.global_position = dest
			progression.castle_state["current_room"] = String(it.payload["room"])
			sfx.play("dodge")
			hud.show_callout(it.label_zh, Color(0.75, 0.92, 1.0), 1.2)
			save_manager.save_slot(_active_slot, progression)
		EBInteractable.Kind.ALTAR:
			if progression.has_endless_blade():
				progression.castle_state["altar_unlocked"] = true
				sfx.play("spell")
				vfx.spawn_spell_burst(it.global_position + Vector3(0, 1.5, 0), EBTypes.SpellId.LIGHT)
				hud.show_callout("永劫之刃解封 · 地牢神王苏醒！", Color(0.65, 0.92, 1.0), 2.0)
				save_manager.save_slot(_active_slot, progression)
			else:
				hud.show_callout("需持有「永劫之刃」方可解封祭坛", Color(0.92, 0.72, 0.42), 1.6)
		EBInteractable.Kind.ENEMY:
			_begin_duel(it)

func _stop_movement() -> void:
	player.velocity = Vector3.ZERO
	player.move_speed_ratio = 0.0
	player_rig.set_locomotion(0.0)
	hud.set_joystick_visual(false, Vector2.ZERO, Vector2.ZERO, false)

func _release_defenses() -> void:
	combat.release_dodge()
	combat.set_block(false)
	if player_rig._pose in ["block", "block_hit"]:
		player_rig.play_pose("idle")

func _clear_duel_controls(next_mode: int) -> void:
	input_router.set_mode(next_mode)
	_release_defenses()
	combat.cancel_magic_draw()
	hud.close_rune_pad()
	if player_rig._pose == "clash":
		player_rig.play_pose("idle")
	for trail in [player_trail, enemy_trail]:
		trail.emitting = false
		trail.clear_trail()

func _reset_duel_state(in_duel: bool) -> void:
	if _combat_paused:
		_set_combat_paused(false)
	_in_combat = in_duel
	_in_execution = false
	_execution_left = 0.0
	_pending_rewards = {}
	_hit_stop_timer = 0.0
	_step_sound_timer = 0.0
	_god_king_stage2_zoom = false
	_clear_duel_controls(EBInputRouter.Mode.COMBAT if in_duel else EBInputRouter.Mode.EXPLORE)
	player.exploration_enabled = not in_duel
	_stop_movement()
	player_rig.duel_opponent_height = _active_enemy_rig.rig_height if in_duel and _active_enemy_rig else 0.0
	player_rig.play_pose("idle")
	if _active_enemy_rig != null:
		_active_enemy_rig.play_pose("idle")
		_active_enemy_rig.set_locomotion(0.0)
	hud.set_mode_combat(in_duel)

func _begin_duel(enc: EBInteractable) -> void:
	if not _can_explore() or enc.consumed or enc.locked or enc.kind != EBInteractable.Kind.ENEMY:
		return
	_active_encounter = enc
	_active_enemy_rig = castle.enemy_rigs.get(enc.interact_id, null)
	_reset_duel_state(true)

	var e_pos: Vector3 = enc.global_position
	var enemy_h: float = _active_enemy_rig.rig_height if _active_enemy_rig != null else 2.2
	player.global_position = cam_director.duel_position(player.global_position, e_pos, enemy_h)
	var duel_dir := e_pos.direction_to(player.global_position)
	player_rig.rotation.y = atan2(-duel_dir.x, -duel_dir.z)
	if _active_enemy_rig != null:
		_active_enemy_rig.rotation.y = atan2(duel_dir.x, duel_dir.z)

	var enemy_def: Dictionary = enc.payload["enemy_def"]
	var eff: Dictionary = progression.get_effective_stats()
	combat.start_battle(eff, enemy_def)

	var reach := _active_enemy_rig._weapon_length if _active_enemy_rig else 1.1
	cam_director.enter_duel(player.global_position, e_pos, enemy_h, reach)
	hud.update_combat_status(combat, progression)
	hud.show_callout("%s  Lv.%d" % [enemy_def["name_zh"], enemy_def["level"]], Color(1.0, 0.86, 0.45), 1.4)
	sfx.play_bgm("boss" if bool(enemy_def.get("is_boss", false)) else "battle")

func _on_combat_swipe(start_pos: Vector2, end_pos: Vector2) -> void:
	if not _can_fight() or combat.phase in [EBTypes.CombatPhase.CLASH_QTE, EBTypes.CombatPhase.STAB_QTE]:
		return
	var sw: Dictionary = EBGestureDetector.classify_swipe(start_pos, end_pos)
	if not bool(sw["valid"]):
		return
	var dir: int = int(sw["dir"])
	var res: Dictionary = combat.submit_slash(dir, float(sw["angle"]))
	var combo_kind: int = int(res.get("combo", EBTypes.ComboKind.NONE))
	if bool(res.get("parry", false)):
		_play_swing(player_rig, player_trail, "parry", 0.34, dir)
	elif combo_kind != EBTypes.ComboKind.NONE:
		_play_swing(player_rig, player_trail, "jump_finisher", 0.46, dir)
		sfx.play("heavy_slash")
		sfx.play("grunt_attack", -8.0)
	else:
		_play_swing(player_rig, player_trail, "swing", 0.28, dir)
		sfx.play("slash")

func _on_combat_tap(_pos: Vector2) -> void:
	if combat.phase == EBTypes.CombatPhase.CLASH_QTE:
		_on_clash_tapped()
	elif combat.phase == EBTypes.CombatPhase.STAB_QTE:
		_on_stab_tapped()

func _on_clash_tapped() -> void:
	if _can_fight() and combat.phase == EBTypes.CombatPhase.CLASH_QTE:
		combat.tap_clash()

func _on_dodge_pressed(side: int) -> void:
	if _can_fight(true) and combat.press_dodge(side):
		_close_finished_rune()
		player_rig.play_pose("dodge_l" if side == EBTypes.DodgeSide.LEFT else "dodge_r", combat.dodge_timer)
		sfx.play("dodge")

func _on_dodge_released(side: int) -> void:
	if _duel_active() and side == combat.dodge_side:
		combat.release_dodge()

func _on_shield_hold(active: bool) -> void:
	if not _can_fight(true) or combat.phase == EBTypes.CombatPhase.CLASH_QTE:
		return
	combat.set_block(active)
	_close_finished_rune()
	if combat.is_blocking:
		player_rig.play_pose("block", 0.55)
	elif player_rig._pose in ["block", "block_hit"]:
		player_rig.play_pose("idle", 0.20)

func _on_super_clicked() -> void:
	if _can_fight(true) and combat.activate_super():
		_close_finished_rune()
		player_rig.play_pose("super_cast", 0.50)
		sfx.play("super")
		cam_director.add_shake(0.65)
		if _active_enemy_rig != null:
			vfx.spawn_spell_burst(_active_enemy_rig.global_position + Vector3(0, 1.4, 0), EBTypes.SpellId.LIGHT)

func _on_magic_clicked() -> void:
	if _can_fight() and combat.begin_magic_draw():
		_release_defenses()
		input_router.set_mode(EBInputRouter.Mode.RUNE_DRAW)
		hud.open_rune_pad(combat.player_spells)

func _close_finished_rune() -> void:
	# The engine also cancels drawing on a successful dodge, block or super.
	if input_router.mode == EBInputRouter.Mode.RUNE_DRAW and not combat.magic_drawing:
		hud.close_rune_pad()
		input_router.set_mode(EBInputRouter.Mode.COMBAT)

func _on_rune_stroke_finished(points: PackedVector2Array) -> void:
	if not _duel_active() or not combat.magic_drawing:
		return
	var res: Dictionary = combat.submit_magic_stroke(points, rune_recognizer)
	if not bool(res.get("cast", false)):
		combat.cancel_magic_draw()
		hud.show_callout("符文未识别，再画一次！", Color(0.95, 0.65, 0.58), 0.9)
	_close_finished_rune()

func _on_stab_tapped() -> void:
	if not _can_fight() or combat.phase != EBTypes.CombatPhase.STAB_QTE:
		return
	var dmg: int = combat.tap_stab()
	if dmg > 0:
		player_rig.play_pose("exec_stab", 0.34, EBTypes.Dir8.UP)
		sfx.play("stab")
		sfx.play("hit_heavy")
		cam_director.add_shake(0.58)
		_hit_stop_timer = 0.055

func _on_fast_forward() -> void:
	if _duel_active() and combat.phase == EBTypes.CombatPhase.PHASE_TRANSITION:
		combat.fast_forward_cutscene(0.45)

func _on_scout_tapped() -> void:
	if not _can_explore():
		return
	var e := _find_nearest_enemy_scout()
	if e != null:
		hud.show_scout_info(e.payload["enemy_def"])

func _on_god_king_choice(join_him: bool) -> void:
	if not _in_combat or _combat_paused or _in_execution or combat.phase != EBTypes.CombatPhase.GOD_KING_CHOICE:
		return
	hud.hide_god_king_choice()
	combat.choose_god_king_offer(join_him)
	if not join_him:
		_god_king_stage2_zoom = true
		cam_director.set_duel_zoomed(true)

func _process_combat_events() -> void:
	if not _duel_active():
		return
	for ev in combat.pop_events():
		var e_pos: Vector3 = _active_enemy_rig.global_position if _active_enemy_rig != null else player.global_position
		var e_h: float = _active_enemy_rig.rig_height if _active_enemy_rig != null else 2.1
		var mid_pos: Vector3 = player.global_position.lerp(e_pos, 0.55) + Vector3(0, 1.35, 0)
		match String(ev["type"]):
			"enemy_windup":
				if _active_enemy_rig != null:
					var parryable: bool = bool(ev["parryable"])
					var tele_col := Color(0.85, 0.96, 1.0) if parryable else Color(1.0, 0.16, 0.16)
					var pose := "stepback" if int(ev["kind"]) == EBTypes.AttackKind.STEPBACK_CHARGE else "windup"
					_active_enemy_rig.play_pose(pose, float(ev["windup"]), int(ev["dir"]), tele_col)
			"stepback_started":
				hud.show_callout("后撤狂暴连段！准备闪避或突刺！", Color(1.0, 0.62, 0.34), 1.1)
			"enemy_strike_active":
				if _active_enemy_rig != null:
					var m: Dictionary = ev["move"]
					_play_swing(_active_enemy_rig, enemy_trail, "swing", float(m["active"]) + 0.15, int(m["dir"]))
					sfx.play("heavy_slash" if int(m.get("kind", 0)) == EBTypes.AttackKind.TITAN_SMASH else "slash")
			"parry_success":
				sfx.play("parry")
				_hit_stop_timer = 0.062
				cam_director.add_shake(0.58)
				vfx.spawn_sparks(mid_pos, Color(1.0, 0.90, 0.45), 28, 8.2)
				Input.vibrate_handheld(38)
				hud.show_callout("PARRY!!", Color(1.0, 0.92, 0.45), 0.9)
			"dodge_success":
				hud.show_callout("DODGE!", Color(0.55, 0.92, 1.0), 0.72)
			"block_success":
				sfx.play("shield_block", -5.0)
				sfx.play("impact", -9.0)
				player_rig.play_pose("block_hit", 0.24)
				vfx.spawn_sparks(mid_pos, Color(0.85, 0.88, 1.0), 14, 5.2)
				cam_director.add_shake(0.32)
			"shield_broken", "shield_pierced":
				if combat.player_shield_hp <= 0:
					_on_shield_hold(false)
				sfx.play("shield_crack")
				cam_director.add_shake(0.78)
				vfx.spawn_sparks(mid_pos, Color(1.0, 0.25, 0.18), 24, 6.8)
				hud.show_callout("破盾！", Color(1.0, 0.30, 0.24), 1.2)
			"enemy_broken":
				if _active_enemy_rig != null:
					_active_enemy_rig.play_pose("staggered", float(ev["duration"]))
				var lbl := "BREAK!!"
				match int(ev["break_kind"]):
					EBTypes.BreakKind.PARRY: lbl = "PARRY BREAK!!"
					EBTypes.BreakKind.DODGE: lbl = "DODGE BREAK!!"
					EBTypes.BreakKind.BLOCK: lbl = "BLOCK BREAK!"
					EBTypes.BreakKind.SUPER: lbl = "SUPER STUN!!"
					EBTypes.BreakKind.STAB: lbl = "STAB BREAK!!"
				hud.show_callout(lbl, Color(1.0, 0.88, 0.36), 1.35)
			"clash_started":
				cam_director.set_clash_zoom(true)
				player_rig.play_pose("clash", 2.6)
				if _active_enemy_rig != null:
					_active_enemy_rig.play_pose("clash", 2.6)
				sfx.play("clash")
			"clash_tap":
				sfx.play("parry", -2.0, 0.14)
				vfx.spawn_sparks(mid_pos, Color(1.0, 0.84, 0.36), 12, 6.0)
			"clash_won":
				hud.show_callout("CLASH WIN!!", Color(1.0, 0.88, 0.38), 1.0)
			"player_strike":
				var q: int = int(ev["quality"])
				var lbl_s: String = String(ev["label"])
				if q == EBTypes.HitQuality.FULL:
					var is_combo: bool = int(ev["combo"]) != EBTypes.ComboKind.NONE
					sfx.play("hit_heavy" if is_combo else "hit_light")
					_hit_stop_timer = 0.062 if is_combo else 0.038
					cam_director.add_shake(0.65 if is_combo else 0.30)
					vfx.spawn_sparks(mid_pos, Color(1.0, 0.78, 0.30) if is_combo else Color(0.95, 0.92, 0.85), 20 if is_combo else 10)
					if _active_enemy_rig != null and combat.phase not in [EBTypes.CombatPhase.PHASE_TRANSITION, EBTypes.CombatPhase.GOD_KING_CHOICE]:
						_active_enemy_rig.play_pose("hit_react", 0.25)
					if not lbl_s.is_empty():
						hud.show_callout("%s  -%d" % [lbl_s, int(ev["damage"])], Color(1.0, 0.84, 0.28), 1.1)
			"player_hit_blocked":
				sfx.play("armor_hit", -5.0)
			"player_damaged":
				sfx.play("hit_heavy")
				sfx.play("grunt_pain", -9.0)
				cam_director.add_shake(0.55)
				player_rig.play_pose("hit_react", 0.26)
				Input.vibrate_handheld(55)
			"magic_draw_interrupted":
				_close_finished_rune()
				hud.show_callout("施法被打断！", Color(1.0, 0.38, 0.32), 1.0)
			"spell_cast":
				var sp_id: int = int(ev["spell"])
				sfx.play_spell(sp_id)
				var target_pos: Vector3 = player.global_position + Vector3(0, 1.2, 0) if (sp_id == EBTypes.SpellId.HEAL or sp_id == EBTypes.SpellId.SHIELD) else (e_pos + Vector3(0, 1.4, 0))
				vfx.spawn_spell_burst(target_pos, sp_id)
				hud.show_callout("✦ %s魔法" % EBTypes.spell_name_zh(sp_id), Color(0.62, 0.92, 1.0), 1.1)
			"mid_battle_cutscene":
				_clear_duel_controls(EBInputRouter.Mode.MENU)
				# Authentic IB1 2/3 HP & 1/3 HP Mid-Battle Cinematic Cut-In!
				var stage_n: int = int(ev.get("stage", 2))
				var style: String = str(ev.get("style", "retreat"))
				var dur: float = float(ev.get("duration", 1.5))
				if _active_enemy_rig and _active_enemy_rig._model_key in ["wraith", "skeleton_warrior"]:
					sfx.play("demon_howl", -5.0)
				elif style == "roar" or style == "fury_roar":
					sfx.play("demon_roar", -2.0)
				else:
					sfx.play("phase_horn", -4.0)
				cam_director.enter_mid_battle_cutscene(e_pos, e_h)
				cam_director.add_shake(0.55)
				if _active_enemy_rig != null:
					var anim := "phase_roar" if (style == "roar" or style == "fury_roar") else "phase_retreat"
					_active_enemy_rig.play_pose(anim, dur)
				var cap := "阶段 %d · 敌人后撤重整攻势！" % stage_n if stage_n == 2 else "最终阶段 · 狂暴连段开启！"
				if style == "god_king_arena":
					_god_king_stage2_zoom = false
					cap = "不死之王震飞挑战者 · 王座外场最终决战！"
				hud.set_cutscene_active(true, cap)
			"cutscene_ended":
				input_router.set_mode(EBInputRouter.Mode.COMBAT)
				hud.set_cutscene_active(false)
				if _active_enemy_rig != null:
					_active_enemy_rig.play_pose("idle")
				if _god_king_stage2_zoom:
					cam_director.set_duel_zoomed(true)
				else:
					cam_director.return_to_duel()
			"god_king_offer":
				if combat.phase != EBTypes.CombatPhase.GOD_KING_CHOICE:
					continue
				_clear_duel_controls(EBInputRouter.Mode.MENU)
				if _active_enemy_rig != null:
					_active_enemy_rig.play_pose("phase_kneel", 99.0)
				cam_director.enter_mid_battle_cutscene(e_pos, e_h)
				hud.show_god_king_choice()
			"god_king_joined":
				_end_combat_to_explore()
				hud.show_callout("暗黑结局：臣服不死之王", Color(0.86, 0.72, 0.42), 3.0)
				return
			"battle_victory":
				_begin_execution_and_victory(ev["rewards"])
				return
			"battle_defeat":
				_finish_duel_defeat()
				return

	# Clash loss has no dedicated end event, and a hit can supersede either pose.
	if combat.phase != EBTypes.CombatPhase.CLASH_QTE:
		if cam_director.mode == EBCameraDirector.CamMode.CLASH_ZOOM:
			cam_director.set_duel_zoomed(_god_king_stage2_zoom)
		if player_rig._pose == "clash":
			player_rig.play_pose("idle")
		if _active_enemy_rig != null and _active_enemy_rig._pose == "clash":
			_active_enemy_rig.play_pose("idle")
	if combat.phase != EBTypes.CombatPhase.BREAK_WINDOW and _active_enemy_rig != null and _active_enemy_rig._pose == "staggered":
		_active_enemy_rig.play_pose("idle")

func _begin_execution_and_victory(rewards: Dictionary) -> void:
	if not _duel_active():
		return
	_in_execution = true
	_execution_left = 1.55
	_pending_rewards = rewards
	_clear_duel_controls(EBInputRouter.Mode.MENU)
	var e_pos: Vector3 = _active_enemy_rig.global_position if _active_enemy_rig != null else player.global_position
	var e_h: float = _active_enemy_rig.rig_height if _active_enemy_rig != null else 2.1
	hud.set_cutscene_active(true, "终结处决 · FINISHING BLOW!!", false)
	cam_director.enter_execution_camera(e_pos, e_h)
	player_rig.play_pose("exec_stab", 1.15)
	if _active_enemy_rig != null:
		_active_enemy_rig.play_pose("death", 1.35)
	sfx.play("stab")
	sfx.play("hit_heavy")
	vfx.spawn_sparks(e_pos + Vector3(0, 1.3, 0), Color(1.0, 0.85, 0.36), 36, 9.0)
	cam_director.add_shake(0.85)
	sfx.play("victory")

func _finish_duel_victory(rewards: Dictionary) -> void:
	if not _in_combat or not _in_execution or _combat_paused:
		return
	_in_execution = false
	progression.current_hp = combat.player_hp
	progression.apply_battle_rewards(rewards)
	var enemy_id: String = String(combat.enemy.get("id", ""))

	if _active_encounter != null:
		(progression.castle_state["defeated_rooms"] as Array).append(_active_encounter.interact_id)
		var gate_id: String = String(_active_encounter.payload.get("unlocks_gate", ""))
		if not gate_id.is_empty():
			(progression.castle_state["defeated_rooms"] as Array).append(gate_id)
			castle.open_gate(gate_id, false)
			sfx.play("gate", -9.0, 0.02)
		_active_encounter.mark_consumed()

	if enemy_id == "the_god_king":
		progression.advance_bloodline(true)
		save_manager.save_slot(_active_slot, progression)
		_end_combat_to_explore()
		castle.build_castle(progression)
		player.global_position = Vector3(0, 0.1, 1.8)
		hud.show_callout("斩杀不死之王！开启第 %d 轮回！" % progression.bloodline, Color(1.0, 0.88, 0.38), 3.5)
	else:
		save_manager.save_slot(_active_slot, progression)
		_end_combat_to_explore()
		hud.show_victory_summary(rewards, progression)

func _finish_duel_defeat() -> void:
	var enemy_id: String = String(combat.enemy.get("id", ""))
	if enemy_id == "the_god_king":
		progression.advance_bloodline(false)
		save_manager.save_slot(_active_slot, progression)
		_end_combat_to_explore()
		castle.build_castle(progression)
		player.global_position = Vector3(0, 0.1, 1.8)
		hud.show_callout("陨落于王座前 · 第 %d 轮回开启" % progression.bloodline, Color(0.95, 0.45, 0.38), 3.5)
	else:
		progression.current_hp = progression.get_max_hp()
		_end_combat_to_explore()
		hud.show_callout("战败退回 · 重整装备后再战", Color(0.95, 0.45, 0.38), 2.5)

func _end_combat_to_explore() -> void:
	_reset_duel_state(false)
	_active_encounter = null
	_active_enemy_rig = null
	cam_director.return_to_explore()
	hud.update_explore_status(progression)
	sfx.play_bgm("explore")

func _on_overlay_changed() -> void:
	if _in_combat:
		return
	player.exploration_enabled = not hud.is_any_overlay_open()
	input_router.set_mode(EBInputRouter.Mode.EXPLORE if player.exploration_enabled else EBInputRouter.Mode.MENU)
	if not player.exploration_enabled:
		_stop_movement()
		hud.update_interact_prompt(null, Vector2.ZERO, false, false)

func _set_combat_paused(paused: bool) -> void:
	_combat_paused = paused
	get_tree().paused = paused
	hud.set_combat_pause_visible(paused, _settings)
	if paused:
		input_router.set_mode(EBInputRouter.Mode.MENU)

func _on_menu_toggled() -> void:
	if _combat_paused:
		_on_combat_resume()
	elif hud.is_dialog_open():
		return
	elif _in_combat:
		if combat.phase != EBTypes.CombatPhase.GOD_KING_CHOICE:
			_set_combat_paused(true)
	elif hud.armory_menu.visible:
		_on_armory_closed()
	else:
		hud.armory_menu.open_menu(progression, _settings, "character")

func _on_armory_closed() -> void:
	if _can_use_armory():
		hud.armory_menu.visible = false
		hud.update_explore_status(progression)

func _on_combat_resume() -> void:
	if not _in_combat or not _combat_paused:
		return
	_set_combat_paused(false)
	# Contacts may have ended over the pause dialog. Never resume a held input.
	_release_defenses()
	if combat.magic_drawing:
		input_router.set_mode(EBInputRouter.Mode.RUNE_DRAW)
		hud.open_rune_pad(combat.player_spells)
	elif not _in_execution and combat.phase != EBTypes.CombatPhase.PHASE_TRANSITION:
		input_router.set_mode(EBInputRouter.Mode.COMBAT)

func _on_retreat_battle() -> void:
	if _in_combat and _combat_paused:
		_end_combat_to_explore()
		hud.show_callout("已撤退回城堡 · 可整备装备后再战", Color(0.75, 0.90, 1.0), 1.6)

func _on_combat_setting_toggled(key: String) -> void:
	if not _combat_paused or key not in ["muted", "invert_y"]:
		return
	_apply_setting(key, not bool(_settings.get(key, false)))
	hud.set_combat_pause_visible(_combat_paused, _settings)

func _on_setting_changed(key: String, value: Variant) -> void:
	if _can_use_armory() and key in ["muted", "invert_y", "large_dodge"]:
		_apply_setting(key, value)

func _apply_setting(key: String, value: Variant) -> void:
	_settings[key] = value
	if key == "muted":
		sfx.muted = bool(value)
		if not sfx.muted:
			var boss := _in_combat and bool(combat.enemy.get("is_boss", false))
			sfx.play_bgm(("boss" if boss else "battle") if _in_combat else "explore")

func _on_restart_battle() -> void:
	if _in_combat and _combat_paused:
		_reset_duel_state(true)
		combat.restart_battle()
		cam_director.return_to_duel()
		hud.update_combat_status(combat, progression)
		hud.show_callout("已重开本场决斗", Color(0.75, 0.90, 1.0), 1.0)

func _on_equip_item(item_id: String) -> void:
	if not _can_use_armory():
		return # Strictly forbidden mid-battle!
	if progression.equip_item(item_id):
		player_rig.apply_player_loadout(progression.equipped)
		sfx.play("equip", -5.0)
		save_manager.save_slot(_active_slot, progression)
		hud.armory_menu.refresh(progression, _settings)
		hud.update_explore_status(progression)

func _on_sell_item(item_id: String) -> void:
	if not _can_use_armory():
		return
	if progression.sell_item(item_id):
		sfx.play("coin")
		save_manager.save_slot(_active_slot, progression)
		hud.armory_menu.refresh(progression, _settings)
		hud.update_explore_status(progression)

func _on_buy_item(item_id: String, auto_equip: bool = true) -> void:
	if not _can_use_armory():
		return # Strictly forbidden mid-battle!
	if progression.buy_item(item_id):
		if auto_equip and not progression.is_negative_bloodline():
			progression.equip_item(item_id)
			player_rig.apply_player_loadout(progression.equipped)
			sfx.play("equip", -7.0)
		sfx.play("coin")
		save_manager.save_slot(_active_slot, progression)
		hud.armory_menu.refresh(progression, _settings)
		hud.update_explore_status(progression)

func _on_use_potion() -> void:
	if not _can_use_armory():
		return
	if progression.use_health_potion(false):
		sfx.play("potion_drink")
		save_manager.save_slot(_active_slot, progression)
		hud.armory_menu.refresh(progression, _settings)
		hud.update_explore_status(progression)

func _on_stat_upgrade(stat_key: String) -> void:
	if not _can_use_armory():
		return
	if progression.allocate_stat(stat_key):
		sfx.play("coin")
		save_manager.save_slot(_active_slot, progression)
		hud.armory_menu.refresh(progression, _settings)
		hud.update_explore_status(progression)

func _on_restat() -> void:
	if not _can_use_armory():
		return
	if progression.redistribute_stats():
		sfx.play("spell")
		save_manager.save_slot(_active_slot, progression)
		hud.armory_menu.refresh(progression, _settings)
		hud.update_explore_status(progression)

func _on_master_now(item_id: String) -> void:
	if not _can_use_armory():
		return
	if progression.instant_master_item(item_id):
		sfx.play("victory")
		save_manager.save_slot(_active_slot, progression)
		hud.armory_menu.refresh(progression, _settings)
		hud.update_explore_status(progression)

func _on_restart_bl1() -> void:
	if not _can_use_armory():
		return
	progression.restart_bloodline_1()
	save_manager.save_slot(_active_slot, progression)
	player_rig.apply_player_loadout(progression.equipped)
	castle.build_castle(progression)
	player.global_position = Vector3(0, 0.1, 1.8)
	_on_armory_closed()
	hud.show_callout("已重开血脉轮回 1（保留等级、装备与金币）", Color(1.0, 0.86, 0.42), 2.5)

func _on_reset_character() -> void:
	if not _can_use_armory():
		return
	save_manager.delete_slot(_active_slot)
	progression = EBProgression.new()
	save_manager.save_slot(_active_slot, progression)
	player_rig.apply_player_loadout(progression.equipped)
	castle.build_castle(progression)
	player.global_position = Vector3(0, 0.1, 1.8)
	_on_armory_closed()
	hud.show_callout("已彻底重置角色存档", Color(1.0, 0.55, 0.42), 2.5)

func _on_save_slot_changed(slot_idx: int) -> void:
	if not _can_use_armory() or slot_idx < 0 or slot_idx >= EBSaveManager.MAX_SLOTS or slot_idx == _active_slot:
		return
	_active_slot = slot_idx
	_settings["slot_idx"] = _active_slot
	progression = save_manager.load_slot(_active_slot) if save_manager.has_slot(_active_slot) else EBProgression.new()
	player_rig.apply_player_loadout(progression.equipped)
	castle.build_castle(progression)
	player.global_position = Vector3(0, 0.1, 1.8)
	hud.armory_menu.refresh(progression, _settings)
	hud.update_explore_status(progression)

func _find_nearest_in_range() -> EBInteractable:
	var best: EBInteractable = null
	var best_d: float = 999.0
	for it in castle.interactables:
		if it.is_in_range(player.global_position):
			var d: float = it.distance_to_player(player.global_position)
			if d < best_d:
				best_d = d
				best = it
	return best

func _find_nearest_enemy_scout() -> EBInteractable:
	var best: EBInteractable = null
	var best_d: float = 16.0
	for it in castle.interactables:
		if not it.consumed and it.kind == EBInteractable.Kind.ENEMY:
			var d: float = it.distance_to_player(player.global_position)
			if d < best_d:
				best_d = d
				best = it
	return best
