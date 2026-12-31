extends Node3D

## EndlessBlade Main Scene Controller — connects:
##  - HD Connected Dark Citadel (EBCastleMap + Poly Haven CC0 PBR)
##  - Skinned characters and fitted equipment (EBSkinnedRig)
##  - Android-First Multi-Touch + Desktop Input (EBInputRouter)
##  - Seamless Camera Transitions + 2/3 & 1/3 HP Cutscenes + 0 HP Death Execution (EBCameraDirector)
##  - Duel engine, recorded and synthesized sound, and HUD (EBGameHud)

const SpellVfx := preload("res://src/combat/spell_vfx.gd")
const PracticeDuel := preload("res://src/core/practice_duel.gd")
const VoiceBeat := EBSfxSynth.DuelVoice.Beat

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
var spell_fx: SpellVfx
var _cast_stroke := PackedVector2Array()
var player_trail: EBBladeTrail
var enemy_trail: EBBladeTrail

var _in_combat: bool = false
var _combat_paused: bool = false
var _in_execution: bool = false
var _execution_left: float = 0.0
var _execution_hit := 0.0
var _interlude_length := 0.0
var _interlude_beat := 0
var _pending_cut := {}
var _buffered_cut := {}
var _slam_pending := false
var _pending_rewards: Dictionary = {}
var _active_encounter: EBInteractable = null
var _active_enemy_rig: EBSkinnedRig = null
var _hit_stop_timer: float = 0.0
var _impact_delay := 0.0
var _impact_frozen := false
var _step_sound_timer: float = 0.0
var _god_king_stage2_zoom: bool = false
var _active_slot: int = 0
var _settings := EBProgression.SETTINGS.duplicate()
var _session_defaults: Dictionary
var _regular_combat: EBCombatEngine
var _return_position: Vector3
var _return_rotation: float
var _regular_speed := 1.0
var _closing := false

func _ready() -> void:
	_session_defaults = _settings.duplicate()
	if save_manager.has_slot(_active_slot):
		progression = save_manager.load_slot(_active_slot)

	sfx = EBSfxSynth.new()
	add_child(sfx)

	vfx = EBHitVfx.new()
	add_child(vfx)
	spell_fx = SpellVfx.new()
	spell_fx.impact.connect(_on_spell_impact)
	add_child(spell_fx)

	# Visual frame order: animate rigs (0), sample sockets (1), draw ribbons and spells (2).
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
	player.position = castle.checkpoint_position(str(progression.castle_state.current_room))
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
	hud.reward_gear_requested.connect(_on_reward_gear)
	hud.mastery_preview_requested.connect(_on_mastery_preview)
	hud.stats_requested.connect(_on_stats_requested)
	hud.interact_tapped.connect(_on_interact_by_id)
	hud.scout_tapped.connect(_on_scout_tapped)
	hud.inspect_opponent_requested.connect(_on_inspect_opponent)
	hud.menu_toggled.connect(_on_menu_toggled)
	hud.overlay_changed.connect(_on_overlay_changed)
	hud.combat_resume_pressed.connect(_on_combat_resume)
	hud.restart_battle_pressed.connect(_on_restart_battle)
	hud.retreat_battle_pressed.connect(_on_retreat_battle)
	hud.combat_setting_toggled.connect(_on_combat_setting_toggled)
	hud.god_king_choice.connect(_on_god_king_choice)
	hud.rune_stroke_completed.connect(_on_rune_stroke_finished)

	# Wire Non-Combat 5-Page Armory & Character Suite signals (strictly unreachable during combat!)
	hud.armory_menu.encounter_source = castle.encounter_snapshot
	hud.armory_menu.closed.connect(_on_armory_closed)
	hud.armory_menu.demo_strike.connect(func(kind: int):
		sfx.play_attack(kind, hud.armory_menu._codex.selected.get("weight", 0.0)))
	hud.armory_menu.practice_requested.connect(_on_practice_requested)
	hud.armory_menu.selection_pressed.connect(sfx.play.bind("ui_click", -13.0, 0.02))
	hud.armory_menu.equip_requested.connect(_on_equip_item)
	hud.armory_menu.sell_requested.connect(_on_sell_item)
	hud.armory_menu.buy_requested.connect(_on_buy_item)
	hud.armory_menu.master_now_requested.connect(_on_master_now)
	hud.armory_menu.use_potion_requested.connect(_on_use_potion)
	hud.armory_menu.stat_upgrade_requested.connect(_on_stat_upgrade)
	hud.armory_menu.stat_allocation_requested.connect(_on_stat_allocation)
	hud.armory_menu.restat_requested.connect(_on_restat)
	hud.armory_menu.restart_bl1_requested.connect(_on_restart_bl1)
	hud.armory_menu.reset_character_requested.connect(_on_reset_character)
	hud.armory_menu.save_slot_changed.connect(_on_save_slot_changed)
	hud.armory_menu.setting_changed.connect(_on_setting_changed)

	hud.set_mode_combat(false)
	hud.update_explore_status(progression)
	_restore_preferences()

func _restore_preferences() -> void:
	_settings = _session_defaults.duplicate()
	_settings.merge(progression.preferences, true)
	_settings["slot_idx"] = _active_slot
	hud.set_large_dodge(_settings.large_dodge)
	sfx.muted = _settings.muted
	sfx.set_levels(_settings.music, _settings.effects, _settings.voice)
	sfx.play_bgm("explore")

func _restore_checkpoint() -> void:
	_stop_movement()
	input_router.set_mode(EBInputRouter.Mode.MENU if hud.is_any_overlay_open() else EBInputRouter.Mode.EXPLORE)
	player.global_position = castle.checkpoint_position(str(progression.castle_state.current_room))
	player_rig.rotation.y = PI
	cam_director.attach_player(player)

func _track_checkpoint() -> void:
	if not player.global_position.is_finite() or player.global_position.y < -8.0:
		_restore_checkpoint()
		return
	if player.is_on_floor():
		var room := castle.room_at(player.global_position)
		if not room.is_empty() and room != progression.castle_state.current_room:
			progression.castle_state.current_room = room
			save_manager.save_slot(_active_slot, progression)

func _exit_tree() -> void:
	if _regular_combat:
		Engine.time_scale = _regular_speed
	if _combat_paused:
		get_tree().paused = false

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready() and get_tree().current_scene == self:
		# Godot removes stopped playbacks on a subsequent audio mix. Give
		# the music and voice players that mix even from a paused cutscene.
		if _closing:
			return
		_closing = true
		var tree := get_tree()
		tree.auto_accept_quit = false
		set_physics_process(false)
		await sfx.drain_for_close()
		tree.quit()
		return
	if what != NOTIFICATION_APPLICATION_PAUSED and not (what == NOTIFICATION_APPLICATION_FOCUS_OUT and OS.has_feature("mobile")):
		return
	if not is_node_ready():
		return
	# A task switch may swallow every pointer-up. Focus loss and suspension
	# can arrive together; neither event should ever toggle a pause back off.
	if not _in_combat:
		_stop_movement()
		hud._cancel_presses()
	elif not _combat_paused and not hud.is_dialog_open():
		_set_combat_paused(true)

func _physics_process(dt: float) -> void:
	if _combat_paused or hud.is_any_overlay_open():
		return
	if _hit_stop_timer > 0.0 and _impact_delay <= 0.0:
		# Keyboard release edges last for only one physics tick. A frozen
		# impact must not leave a dodge or shield held after the key is up.
		_release_combat_keys()
		_land_pending_cut()
		_freeze_impact(true)
		_hit_stop_timer -= dt
		return
	_freeze_impact(false)
	if _hit_stop_timer <= 0 and not _buffered_cut.is_empty():
		var next := _buffered_cut
		_buffered_cut = {}
		if _can_fight() and combat.phase == EBTypes.CombatPhase.BREAK_WINDOW:
			_submit_swipe(next)
	_impact_delay = maxf(0.0, _impact_delay - dt)

	castle.step_torches(dt, player.global_position)

	if not _in_combat:
		player.step_movement(dt, input_router.move_vector, input_router.is_sprinting, cam_director.yaw)
		_track_checkpoint()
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

func _schedule_impact(seconds: float, lead: float) -> void:
	# Bring the blade to contact before holding the frame, not after the
	# immediately submitted input when the sword is still at rest.
	if combat.phase not in [EBTypes.CombatPhase.PHASE_TRANSITION, EBTypes.CombatPhase.GOD_KING_CHOICE,
			EBTypes.CombatPhase.VICTORY, EBTypes.CombatPhase.DEFEAT]:
		if _hit_stop_timer <= 0.0:
			_impact_delay = lead
		_hit_stop_timer = maxf(_hit_stop_timer, seconds)

func _freeze_impact(frozen: bool) -> void:
	if frozen == _impact_frozen:
		return
	_impact_frozen = frozen
	for node in [player_rig, _active_enemy_rig, player_trail, enemy_trail, cam_director, vfx, spell_fx]:
		if node != null:
			node.process_mode = Node.PROCESS_MODE_DISABLED if frozen else Node.PROCESS_MODE_INHERIT

func _process(_dt: float) -> void:
	if not _in_combat or _combat_paused or _in_execution or _impact_frozen:
		return
	_project_stab()
	if player_rig._pose == "idle" and combat.is_blocking and combat.player_shield_hp > 0:
		player_rig.play_pose("block", 0.55)
	_sample_blade(player_rig, player_trail)
	_sample_blade(_active_enemy_rig, enemy_trail)
	if _slam_pending:
		_check_slam_landing()
	if _impact_delay <= 0.0:
		_land_pending_cut()

func _check_slam_landing() -> void:
	var foe := _active_enemy_rig
	if not foe or foe._pose != "smash":
		_slam_pending = false
		return
	if foe._pose_time < foe._impact_time() * EBSkinnedRig.SLAM_LANDING:
		return
	_slam_pending = false
	# A dodge is judged at body height. Sound the floor a beat later,
	# when the actual hammer has cleared the vacated space.
	_floor_impact(foe)

func _floor_impact(foe: EBSkinnedRig) -> void:
	var point := foe.blade_tip.global_position
	if point.y - foe.global_position.y < 0.52:
		point.y = foe.global_position.y + 0.05
		sfx.play("heavy_land", -5.0)
		cam_director.add_shake(0.23 + 0.15 * foe.inertia, Vector2.DOWN)
		vfx.spawn_sparks(point, Color("#e5ad69"), 10, 4.0)
		vfx.update_batch()

func _edge_contact() -> Vector3:
	var edge := player_rig.get_blade_world_segment()
	var chest := _active_enemy_rig.spell_target()
	var spot := Geometry3D.get_closest_point_to_segment(chest, edge[0], edge[1])
	return chest + (spot - chest).limit_length(_active_enemy_rig.rig_height * 0.21)

func _land_pending_cut() -> void:
	if _pending_cut.is_empty():
		return
	var hit := _pending_cut
	_pending_cut = {}
	if not _active_enemy_rig or not _duel_active():
		return
	# Damage resolves at input time. Sound, recoil, sparks and camera belong
	# to the arriving edge, not the first frame of the backswing.
	hud.update_combat_health(combat)
	if hit.source == "stab":
		sfx.play("hit_heavy")
		cam_director.add_shake(0.58)
		vfx.spawn_sparks(hit.point, Color("#8deaff"), 14, 6.5, 0.0, Vector2.UP)
		vfx.update_batch()
		hud.show_hit_result("突刺  −%d" % hit.damage)
		if combat.phase == EBTypes.CombatPhase.BREAK_WINDOW:
			_active_enemy_rig.begin_stagger(combat.break_kind, combat.phase_timer)
			sfx.voice.reaction(VoiceBeat.HURT)
			hud.show_callout("突刺破防", Color(1.0, 0.88, 0.36), 0.8)
		elif combat.phase == EBTypes.CombatPhase.STAB_QTE:
			_active_enemy_rig.receive_blow(EBTypes.Dir8.UP, 0.82)
		return
	var combo: bool = hit.combo != EBTypes.ComboKind.NONE
	var weight := player_rig.inertia
	var direction := Vector2.from_angle(EBTypes.dir_to_angle(hit.dir))
	var strength := 1.0 if combo else (0.34 + weight * 0.54)
	sfx.play("hit_heavy" if combo or weight > 0.72 else "hit_light", -3.0, 0.04, 1.06 - weight * 0.22)
	cam_director.add_shake(0.24 + 0.38 * strength, direction)
	vfx.spawn_sparks(_edge_contact(), Color("#ffc74d") if combo else Color("#f2ebd9"), 20 if combo else 10,
		5.4 + 2.3 * strength, 0.0, direction)
	vfx.update_batch()
	if combat.phase == EBTypes.CombatPhase.BREAK_WINDOW:
		_active_enemy_rig.receive_blow(hit.dir, strength)
	if combo:
		hud.show_callout("%s   −%d" % [hit.label, hit.damage], Color(1.0, 0.84, 0.28), 0.86)

func _play_swing(rig: EBCharacterRig, trail: EBBladeTrail, pose: String, duration: float, dir: int) -> void:
	# Even two consecutive swings in the same direction need separate ribbons.
	trail.clear_trail()
	trail.emitting = true
	rig.play_pose(pose, duration, dir)

func _sample_blade(rig: EBCharacterRig, trail: EBBladeTrail) -> void:
	if not trail.emitting:
		return
	if rig == null or rig._pose not in ["swing", "jump_finisher", "parry", "thrust", "smash"]:
		trail.emitting = false
		trail.clear_trail()
	elif rig._pose_time >= rig._pose_duration * (0.74 if rig == player_rig else 0.65):
		trail.emitting = false
	else:
		var segment := rig.get_blade_world_segment()
		trail.push_segment(segment[0], segment[1])

func _can_explore() -> bool:
	return not _in_combat and player.exploration_enabled and not hud.is_any_overlay_open()

func _can_use_armory(allow_codex := false) -> bool:
	return not _in_combat and hud.armory_menu.visible and not hud.is_dialog_open() \
		and (allow_codex or hud.armory_menu._active_tab != "codex")

func _duel_active() -> bool:
	return _in_combat and not _combat_paused and not _in_execution and not hud.is_any_overlay_open()

func _can_fight(may_interrupt_rune: bool = false) -> bool:
	return _duel_active() and (may_interrupt_rune or not combat.magic_drawing) and combat.phase not in [
		EBTypes.CombatPhase.GOD_KING_CHOICE, EBTypes.CombatPhase.PHASE_TRANSITION,
		EBTypes.CombatPhase.VICTORY, EBTypes.CombatPhase.DEFEAT,
	]

func _update_explore_hud() -> void:
	var nearest := _find_nearest_in_range()
	var nearest_enemy := _find_nearest_enemy_scout()
	var camera := cam_director.camera
	var guides := PackedVector2Array()
	var kinds := PackedInt32Array()
	var locked := ""
	for it in castle.interactables:
		if it == nearest or it.consumed or not camera.is_position_in_frustum(it.marker_world_pos()):
			continue
		if it.locked:
			if nearest == null and locked.is_empty():
				locked = it.nearby_lock(player.global_position)
		elif it.is_in_guide_range(player.global_position):
			guides.append(camera.unproject_position(it.marker_world_pos()))
			kinds.append(it.kind)
	hud.update_guides(guides, kinds, locked)
	if nearest != null and camera.is_position_in_frustum(nearest.marker_world_pos()):
		hud.update_interact_prompt(nearest, camera.unproject_position(nearest.marker_world_pos()), true, nearest_enemy != null)
	else:
		hud.update_interact_prompt(null, Vector2.ZERO, false, nearest_enemy != null)

func _release_combat_keys() -> void:
	if Input.is_action_just_released("dodge_left"):
		_on_dodge_released(EBTypes.DodgeSide.LEFT)
	if Input.is_action_just_released("dodge_right"):
		_on_dodge_released(EBTypes.DodgeSide.RIGHT)
	if Input.is_action_just_released("shield_block"):
		_on_shield_hold(false)

func _step_combat(dt: float) -> void:
	if not _in_combat or _combat_paused or hud.is_any_overlay_open():
		return
	if _in_execution:
		_execution_left -= dt
		if _execution_hit > 0:
			_execution_hit -= dt
			if _execution_hit <= 0:
				var target := _active_enemy_rig.spell_target() if _active_enemy_rig else player.global_position + Vector3.UP
				vfx.spawn_sparks(target, Color(1.0, 0.85, 0.36), 20, 9.0)
				cam_director.add_shake(0.65, Vector2.DOWN)
				sfx.play("hit_heavy")
				sfx.voice.reaction(VoiceBeat.FALL)
				if not _regular_combat:
					sfx.play("victory", -8.0)
		if _execution_left <= 0.0:
			_finish_duel_victory(_pending_rewards)
		return

	if Input.is_action_just_pressed("dodge_left"):
		_on_dodge_pressed(EBTypes.DodgeSide.LEFT)
	elif Input.is_action_just_pressed("dodge_right"):
		_on_dodge_pressed(EBTypes.DodgeSide.RIGHT)
	if Input.is_action_just_pressed("shield_block"):
		_on_shield_hold(true)
	_release_combat_keys()
	if Input.is_action_just_pressed("super_attack"):
		_on_super_clicked()
	if Input.is_action_just_pressed("cast_magic"):
		_on_magic_clicked()

	# Only the portion still inside the cut-in may advance at 3.5x.
	var accelerating := combat.phase == EBTypes.CombatPhase.PHASE_TRANSITION and hud.fast_forward_held()
	var rate := 3.5 if accelerating else 1.0
	cam_director.cutscene_speed = rate
	player_rig.cutscene_speed = rate
	if _active_enemy_rig:
		_active_enemy_rig.cutscene_speed = rate
		# Sample the actual raised plate until the decision. A late release
		# frees the swing; releasing after contact cannot undo its recoil.
		if combat.phase == EBTypes.CombatPhase.ENEMY_ACTIVE and not combat.move_resolved:
			var guarding: bool = combat.is_blocking and combat.current_move.blockable and not combat.dodging_current_move()
			_active_enemy_rig.guard_target = player_rig.shield_contact() if guarding else Vector3.INF
	player_rig.extend_dodge(combat.hold_dodge_extend(dt))
	combat.step(dt + (rate - 1.0) * minf(dt, combat.phase_timer / rate))
	cam_director.duel_stage = combat.enemy_stage
	cam_director.break_focus = combat.phase == EBTypes.CombatPhase.BREAK_WINDOW
	_process_combat_events()
	if combat.phase == EBTypes.CombatPhase.PHASE_TRANSITION and _interlude_length > 0:
		if _interlude_beat == -1 and combat.phase_timer <= _interlude_length:
			_start_regroup()
		var progress := 1.0 - combat.phase_timer / _interlude_length
		if _interlude_beat >= 0:
			_direct_exchange(_interlude_length - combat.phase_timer, accelerating)
		if _interlude_beat == 0 and progress >= 0.33:
			_interlude_beat = 1
			sfx.play_phase(combat.active_cutscene_style)
		if _interlude_beat == 1 and progress >= EBSkinnedRig.Regroup.LANDING:
			_interlude_beat = 2
			if combat.active_cutscene_style == "fury_roar" and _active_enemy_rig:
				_floor_impact(_active_enemy_rig)
			elif combat.active_cutscene_style in ["wall", "plant"]:
				sfx.play("heavy_land", -8.0)
				cam_director.add_shake(0.29, Vector2.DOWN)
	if _in_combat:
		hud.update_combat_status(combat, progression, _pending_cut)
		_project_stab()

func _start_regroup() -> void:
	if _interlude_beat == -1 and _active_enemy_rig:
		var direction := Vector2.from_angle(EBTypes.dir_to_angle(player_rig._pose_dir))
		vfx.spawn_sparks(_edge_contact(), Color("#ffda87"), 18, 7.5, 0.0, direction)
	_interlude_beat = 0
	sfx.play("impact", -7.0)
	sfx.voice.begin_scene(combat.enemy_stage, _interlude_length)
	cam_director.add_shake(0.55)
	player_rig.begin_interlude("guard", _interlude_length)
	if _active_enemy_rig:
		var style := combat.active_cutscene_style
		_active_enemy_rig.begin_interlude("rally" if style == "god_king_arena" else style, _interlude_length)

func _direct_exchange(elapsed: float, fast: bool) -> void:
	var voice := sfx.voice
	voice.advance(elapsed, fast)
	cam_director.dialogue_focus = voice.focus
	player_rig.speech_accent = voice.accent if voice.answering else 0.0
	if _active_enemy_rig:
		_active_enemy_rig.speech_accent = 0.0 if voice.answering else voice.accent
	if _settings.subtitles:
		hud.set_dialogue("旅人" if voice.answering else combat.enemy.name_zh, voice.caption)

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
			var loot := progression.apply_loot(it.payload.gold, "")
			(progression.castle_state["picked_loot"] as Array).append(it.interact_id)
			it.mark_consumed()
			sfx.play("coin")
			hud.show_callout("+%d G" % loot.gold_gained, Color(1.0, 0.86, 0.36), 1.0)
			save_manager.save_slot(_active_slot, progression)
		EBInteractable.Kind.POTION:
			progression.potions += int(it.payload.get("potions", 1))
			(progression.castle_state["picked_loot"] as Array).append(it.interact_id)
			it.mark_consumed()
			sfx.play("potion_pickup", -4.0)
			hud.show_callout("生命药水 +1", Color(0.95, 0.42, 0.48), 1.0)
			save_manager.save_slot(_active_slot, progression)
		EBInteractable.Kind.CHEST:
			var loot := progression.apply_loot(it.payload.gold, it.interact_id)
			(progression.castle_state["opened_chests"] as Array).append(it.interact_id)
			it.mark_consumed()
			sfx.play("chest_open", -5.0)
			sfx.play("coin", -8.0)
			vfx.spawn_sparks(it.global_position + Vector3(0, 0.7, 0), Color(1.0, 0.85, 0.30), 18, 4.5)
			hud.show_callout("宝箱  " + hud.loot_text(loot), Color(1.0, 0.86, 0.36), 2.0)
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
			hud.show_callout("祭坛仍被封印，深层地牢尚未开放", Color(0.92, 0.72, 0.42), 1.8)
		EBInteractable.Kind.ENEMY:
			_begin_duel(it)
			return
	hud.update_explore_status(progression)

func _stop_movement() -> void:
	input_router.cancel_contacts()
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
	_freeze_impact(false)
	sfx.voice.clear_scene()
	cam_director.dialogue_focus = 0.0
	_pending_cut.clear()
	_buffered_cut.clear()
	_slam_pending = false
	_interlude_length = 0.0
	_interlude_beat = 0
	_impact_delay = 0.0
	_hit_stop_timer = 0.0
	cam_director.stab_focus = false
	cam_director.cutscene_speed = 1.0
	player_rig.cutscene_speed = 1.0
	input_router.set_mode(next_mode)
	_release_defenses()
	combat.cancel_magic_draw()
	_end_channel()
	hud.close_rune_pad()
	if player_rig._pose == "clash":
		player_rig.play_pose("idle")
	for trail in [player_trail, enemy_trail]:
		trail.emitting = false
		trail.clear_trail()

func _reset_duel_state(in_duel: bool) -> void:
	if _combat_paused:
		_set_combat_paused(false)
	# A retry or retreat must also clear the music duck and any old swish.
	# Normal settlement may still be ringing the victory horn or gate.
	if in_duel or _regular_combat or combat.phase not in [EBTypes.CombatPhase.VICTORY, EBTypes.CombatPhase.DEFEAT]:
		sfx.reset_duel()
	_in_combat = in_duel
	_in_execution = false
	_execution_left = 0.0
	_execution_hit = 0.0
	_pending_rewards = {}
	vfx.clear_effects()
	spell_fx.clear_effects()
	_cast_stroke.clear()
	_step_sound_timer = 0.0
	_god_king_stage2_zoom = false
	cam_director.duel_stage = 1
	_clear_duel_controls(EBInputRouter.Mode.COMBAT if in_duel else EBInputRouter.Mode.EXPLORE)
	player.exploration_enabled = not in_duel
	_stop_movement()
	for point in castle.interactables:
		if point.kind == EBInteractable.Kind.ENEMY:
			point.visual_node.visible = not point.consumed and (not in_duel or point == _active_encounter)
	player_rig.duel_opponent_height = _active_enemy_rig.rig_height if in_duel and _active_enemy_rig else 0.0
	if not in_duel:
		player_rig.duel_spacing = 0.0
	player_rig.play_pose("idle")
	if _active_enemy_rig != null:
		_active_enemy_rig.guard_target = Vector3.INF
		_active_enemy_rig.duel_opponent_height = player_rig.rig_height if in_duel else 0.0
		if not in_duel:
			_active_enemy_rig.duel_spacing = 0.0
		_active_enemy_rig.cutscene_speed = 1.0
		_active_enemy_rig.play_pose("idle")
		_active_enemy_rig.set_locomotion(0.0)
	hud.set_mode_combat(in_duel)

func _begin_duel(enc: EBInteractable) -> void:
	if not _can_explore() or enc.consumed or enc.locked or enc.kind != EBInteractable.Kind.ENEMY:
		return
	_active_encounter = enc
	_active_enemy_rig = castle.enemy_rigs.get(enc.interact_id, null)
	combat.start_battle(progression.get_effective_stats(), enc.payload.enemy_def)
	_stage_duel(enc.global_position)

func _stage_duel(e_pos: Vector3) -> void:
	_reset_duel_state(true)
	var enemy_def := combat.enemy
	sfx.voice.assign(enemy_def, _active_enemy_rig._model_key if _active_enemy_rig else "")
	var enemy_h: float = _active_enemy_rig.rig_height if _active_enemy_rig != null else 2.2
	var spacing := EBCameraDirector.measure_spacing(player_rig, _active_enemy_rig)
	player_rig.duel_spacing = spacing
	player.global_position = cam_director.duel_position(player.global_position, e_pos, enemy_h, spacing, enemy_def)
	var duel_dir := e_pos.direction_to(player.global_position)
	player_rig.rotation.y = atan2(-duel_dir.x, -duel_dir.z)
	if _active_enemy_rig != null:
		_active_enemy_rig.duel_spacing = spacing
		_active_enemy_rig.rotation.y = atan2(duel_dir.x, duel_dir.z)
		_active_enemy_rig.play_pose("ready", combat.phase_timer * 0.94)

	var reach := _active_enemy_rig._weapon_length if _active_enemy_rig else 1.1
	cam_director.enter_duel(player.global_position, e_pos, enemy_h, reach, enemy_def)
	cam_director.duel_stage = combat.enemy_stage
	hud.update_combat_status(combat, progression)
	# The name stays in the health strip; clear the central introduction
	# before the opponent starts the first windup.
	hud.show_callout("%s  Lv.%d" % [enemy_def["name_zh"], enemy_def["level"]], Color(1.0, 0.86, 0.45), combat.phase_timer * 0.8)
	sfx.play_bgm("boss" if bool(enemy_def.get("is_boss", false)) else "battle")

func _on_practice_requested(options: Dictionary) -> void:
	var menu := hud.armory_menu
	if not OS.is_debug_build() or not _can_use_armory(true) or menu._active_tab != "codex":
		return
	var book := menu._codex
	if not book or not book.setup_panel or not book.setup_panel.is_visible_in_tree():
		return
	var marker: EBSkinnedRig = castle.enemy_rigs.get("enc_entry_guard")
	if not marker:
		return
	var session := PracticeDuel.new()
	session.configure(progression, book.selected, options)
	_regular_combat = combat
	_regular_speed = Engine.time_scale
	_return_position = player.global_position
	_return_rotation = player_rig.rotation.y
	menu.hide()
	combat = session
	_set_practice_speed(options.slow)
	player_rig.apply_player_loadout(session.kit)
	# Borrow only the floor position. No castle actor or reward hooks.
	_active_encounter = null
	_active_enemy_rig = EBSkinnedRig.new()
	_active_enemy_rig.apply_enemy_style(session.enemy)
	add_child(_active_enemy_rig)
	_active_enemy_rig.global_position = marker.global_position
	player.global_position = marker.global_position + Vector3.BACK * 2.70
	_stage_duel(marker.global_position)

func _set_practice_speed(slow: bool) -> void:
	hud.practice_rate = 0.5 if slow else 1.0
	Engine.time_scale = _regular_speed * hud.practice_rate
	hud.armory_menu._codex.half_speed.button_pressed = slow

func _practice_finished(message: String) -> void:
	_in_execution = false
	_pending_rewards.clear()
	hud.set_cutscene_active(false)
	hud.practice_result = message
	_set_combat_paused(true)

func _on_combat_swipe(start_pos: Vector2, end_pos: Vector2) -> void:
	if not _can_fight() or combat.phase in [EBTypes.CombatPhase.CLASH_QTE, EBTypes.CombatPhase.STAB_QTE]:
		return
	var sw: Dictionary = EBGestureDetector.classify_swipe(start_pos, end_pos)
	if not bool(sw["valid"]):
		return
	if combat.phase == EBTypes.CombatPhase.BREAK_WINDOW and (_hit_stop_timer > 0 or _impact_frozen):
		# One follow-up can survive recoil. Never restart the current blade
		# before contact or burst through several damage events on unfreeze.
		_buffered_cut = sw
		return
	_submit_swipe(sw)

func _submit_swipe(sw: Dictionary) -> void:
	var dir: int = int(sw["dir"])
	var res: Dictionary = combat.submit_slash(dir, float(sw["angle"]))
	input_router.cancel_shield_gesture()
	var combo_kind: int = int(res.get("combo", EBTypes.ComboKind.NONE))
	if bool(res.get("parry", false)):
		_play_swing(player_rig, player_trail, "parry", 0.34, dir)
		_schedule_impact(0.062, 0.07)
		return
	var combo := combo_kind != EBTypes.ComboKind.NONE
	_play_swing(player_rig, player_trail, "jump_finisher" if combo else "swing", player_rig.swing_duration(combo), dir)
	if _active_enemy_rig and res.get("damage", 0) > 0:
		var chest := player_rig.to_local(_active_enemy_rig.spell_target())
		player_rig.counter_height = clampf(chest.y, 1.02, 1.84)
	if res.hit == EBTypes.HitQuality.FULL:
		# Reserve the beat during input, before another swipe can arrive
		# in this same physics tick. The event carries the actual hit data.
		_schedule_impact((0.062 if combo else 0.042) + 0.021 * player_rig.inertia, player_rig.contact_delay(combo))
	if combo:
		sfx.play("heavy_slash")
		sfx.play("grunt_attack", -8.0)
	else:
		sfx.play("heavy_slash" if player_rig.inertia > 0.72 else "slash", -3.0, 0.035, 1.05 - player_rig.inertia * 0.18)

func _on_combat_tap(pos: Vector2) -> void:
	if combat.phase == EBTypes.CombatPhase.CLASH_QTE:
		_on_clash_tapped()
	elif hud.stab_contains(pos):
		_on_stab_tapped()

func _on_clash_tapped() -> void:
	if _can_fight() and combat.phase == EBTypes.CombatPhase.CLASH_QTE:
		combat.tap_clash()

func _on_dodge_pressed(side: int) -> void:
	if _can_fight(true) and combat.press_dodge(side):
		_buffered_cut.clear()
		input_router.cancel_shield_gesture()
		_close_finished_rune()
		player_rig.play_pose("dodge_l" if side == EBTypes.DodgeSide.LEFT else "dodge_r", combat.dodge_timer)
		sfx.play("dodge")

func _on_dodge_released(side: int) -> void:
	if _duel_active() and side == combat.dodge_side:
		combat.release_dodge()

func _on_shield_hold(active: bool) -> void:
	if not _can_fight(true) or combat.phase == EBTypes.CombatPhase.CLASH_QTE:
		return
	if active:
		_buffered_cut.clear()
	combat.set_block(active)
	_close_finished_rune()
	if combat.is_blocking:
		player_rig.play_pose("block", 0.55)
	elif player_rig._pose == "block":
		# Drop guard immediately, but let recoil from a resolved hit finish.
		# A new slash or dodge can still replace it on the very next input.
		player_rig.play_pose("idle", 0.20)

func _on_super_clicked() -> void:
	if _can_fight(true) and combat.activate_super():
		_buffered_cut.clear()
		_close_finished_rune()
		player_rig.play_pose("super_cast", 0.50)
		sfx.play("super")
		cam_director.add_shake(0.65)
		if _active_enemy_rig != null:
			vfx.spawn_super_flash(_active_enemy_rig.spell_target())

func _on_magic_clicked() -> void:
	if _can_fight() and combat.begin_magic_draw():
		_buffered_cut.clear()
		_release_defenses()
		input_router.set_mode(EBInputRouter.Mode.RUNE_DRAW)
		player_rig.play_pose("channel")
		spell_fx.channel(player_rig)
		sfx.play("rune_gather", -11.0, 0.025)
		hud.open_rune_pad(combat.player_spells)

func _end_channel() -> void:
	spell_fx.cancel_channel()
	if player_rig._pose == "channel":
		player_rig.play_pose("idle")

func _close_finished_rune() -> void:
	# The engine also cancels drawing on a successful dodge, block or super.
	if input_router.mode == EBInputRouter.Mode.RUNE_DRAW and not combat.magic_drawing:
		_end_channel()
		hud.close_rune_pad()
		input_router.set_mode(EBInputRouter.Mode.COMBAT)

func _on_rune_stroke_finished(points: PackedVector2Array) -> void:
	if not _duel_active() or not combat.magic_drawing:
		return
	var res: Dictionary = combat.submit_magic_stroke(points, rune_recognizer)
	if res.cast:
		_cast_stroke = points
	else:
		combat.cancel_magic_draw()
		hud.show_callout("符文未识别，再画一次！", Color(0.95, 0.65, 0.58), 0.9)
	_close_finished_rune()

func _show_spell(ev: Dictionary) -> void:
	var id: int = ev.spell
	var heal := id == EBTypes.SpellId.HEAL
	var repair := id == EBTypes.SpellId.SHIELD
	var resisted: bool = ev.get("resisted", false)
	sfx.play_spell(id, resisted)
	spell_fx.cast(player_rig, _active_enemy_rig, ev, _cast_stroke)
	_cast_stroke = PackedVector2Array()
	# An input, transition or execution in the same tick owns its pose.
	if combat.phase in [EBTypes.CombatPhase.VICTORY, EBTypes.CombatPhase.GOD_KING_CHOICE, EBTypes.CombatPhase.PHASE_TRANSITION]:
		return
	if player_rig._pose == "idle" and not combat.is_blocking:
		player_rig.play_pose("mend" if heal else ("reforge" if repair else "cast"), 0.56 if repair else 0.40)
	if _active_enemy_rig:
		var attacking := _active_enemy_rig._pose in ["windup", "stepback", "swing", "thrust", "smash", "kick", "bash", "charge"]
		if heal or repair:
			# Defensive casts interrupt too, but do not suggest the enemy took damage.
			if attacking:
				_active_enemy_rig.play_pose("idle")
		elif attacking or _active_enemy_rig._pose == "idle":
			_active_enemy_rig.play_pose("hit_react", 0.23 if resisted else 0.32)
	var amount := "−%d" % int(ev.get("damage", 0))
	if heal or repair:
		amount = "+%d" % int(ev.healed if heal else ev.shield_restored)
	elif resisted:
		amount += "  抵抗"
	elif id == EBTypes.SpellId.DARK and ev.get("healed", 0) > 0:
		amount += "   吸血 +%d" % ev.healed
	var tint: Color = SpellVfx.HUES[id]
	hud.show_callout("%s  %s" % [EBTypes.spell_name_zh(id), amount], tint.linear_to_srgb().lightened(0.45), 0.70)

func _on_spell_impact() -> void:
	# Presentation only. A finisher or stage change has its own sound and camera.
	if _duel_active() and combat.phase in [EBTypes.CombatPhase.NEUTRAL, EBTypes.CombatPhase.ENEMY_RECOVERY, EBTypes.CombatPhase.BREAK_WINDOW]:
		sfx.play("spell_impact", -9.0)
		cam_director.add_shake(0.34)

func _on_stab_tapped() -> void:
	if not _can_fight() or not hud.stab_visible() or not _active_enemy_rig:
		return
	var spot := combat.stab_spot()
	if not spot or _impact_frozen or _hit_stop_timer > 0.0:
		return
	var dmg: int = combat.tap_stab()
	if dmg > 0:
		input_router.cancel_shield_gesture()
		_buffered_cut.clear()
		player_rig.stab_at(_active_enemy_rig.stab_target(spot))
		_active_enemy_rig.hold_opening()
		_schedule_impact(0.055, EBSkinnedRig.STAB_CONTACT)
		_project_stab()

func _project_stab() -> void:
	cam_director.stab_focus = combat.phase == EBTypes.CombatPhase.STAB_QTE and _active_enemy_rig != null
	var spot := combat.stab_spot()
	# Never show a blue button that cannot accept a tap. A second shoulder
	# becomes actionable only once the previous bind or thrust has released.
	if not spot or not _active_enemy_rig or _impact_frozen or _hit_stop_timer > 0.0:
		hud.hide_stab()
		return
	var target := _active_enemy_rig.stab_target(spot)
	var camera := cam_director.camera
	if not camera.is_position_in_frustum(target):
		hud.hide_stab()
		return
	var optional := not cam_director.stab_focus
	if optional and not hud.stab_visible():
		sfx.play("opening", -14.0, 0.0)
	var ratio := combat.opening_ratio() if optional else combat.phase_timer / EBCombatEngine.STAB_DURATION
	hud.track_stab(camera.unproject_position(target), ratio, optional)

func _on_scout_tapped() -> void:
	if not _can_explore():
		return
	var e := _find_nearest_enemy_scout()
	if e != null:
		hud.show_scout_info(e.payload["enemy_def"])

func _on_inspect_opponent(id: String) -> void:
	if _in_combat or not hud._scout_panel.visible or id != hud._scout_id:
		return
	hud._scout_panel.hide()
	hud.armory_menu.open_menu(progression, _settings, "codex", id)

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
	var victory := {}
	var clash_sounded := false
	for ev in combat.pop_events():
		var e_pos: Vector3 = _active_enemy_rig.global_position if _active_enemy_rig != null else player.global_position
		var e_h: float = _active_enemy_rig.rig_height if _active_enemy_rig != null else 2.1
		var mid_pos: Vector3 = player.global_position.lerp(e_pos, 0.55) + Vector3(0, 1.35, 0)
		var weight := float(combat.enemy.get("weight", 0.0))
		match String(ev["type"]):
			"enemy_windup":
				spell_fx.yield_to_windup()
				if _active_enemy_rig != null:
					_active_enemy_rig.begin_windup(ev)
			"stepback_started":
				hud.show_callout("敌人后撤", Color(1.0, 0.74, 0.42), 0.6)
			"enemy_strike_active":
				if _active_enemy_rig != null:
					var m: Dictionary = ev["move"]
					_active_enemy_rig.begin_strike(m)
					enemy_trail.clear_trail()
					enemy_trail.emitting = _active_enemy_rig._pose in ["swing", "smash", "thrust"]
					sfx.play_attack(m.kind, weight)
					if m.get("beat") == EBEnemyCatalog.Motion.Beat.FINISH and m.kind != EBTypes.AttackKind.KICK:
						sfx.voice.reaction(VoiceBeat.ATTACK)
			"parry_success":
				if not ev.starts_clash:
					sfx.play("parry")
					if _active_enemy_rig:
						_active_enemy_rig.play_pose("deflected", 0.20, ev.dir)
				cam_director.add_shake(0.58)
				vfx.spawn_sparks(player_rig.clash_contact(), Color(1.0, 0.90, 0.45), 20, 8.2, 0.05)
				Input.vibrate_handheld(38)
				hud.show_callout("招架", Color(1.0, 0.92, 0.45), 0.55)
			"dodge_success":
				hud.show_callout("闪避", Color(0.55, 0.92, 1.0), 0.48)
				_slam_pending = ev.kind == EBTypes.AttackKind.TITAN_SMASH and _active_enemy_rig != null
				if _slam_pending:
					# Keep the silhouette clear until the head hits stone. The
					# logical evade is unchanged; new input can interrupt recovery.
					var drop := _active_enemy_rig._impact_time() * (EBSkinnedRig.SLAM_LANDING - 1.0)
					player_rig.extend_dodge(maxf(0.0, drop + 0.14 - combat.dodge_timer))
					cam_director.follow_missed_smash()
			"block_success":
				sfx.play("shield_block", -5.0, 0.035, 1.02 - 0.19 * weight)
				sfx.play("impact", -9.0 + 3.0 * weight)
				player_rig.receive_blow(ev.dir, weight, true)
				vfx.spawn_sparks(player_rig.shield_contact(), Color(0.85, 0.88, 1.0), 14, 5.2)
				cam_director.add_shake(0.28 + 0.22 * weight, Vector2.DOWN)
			"shield_broken", "shield_pierced":
				var broken: bool = ev.type == "shield_broken" or ev.shield_hp == 0
				if broken:
					_on_shield_hold(false)
					sfx.play("shield_crack")
				else:
					# The direct hit has its own impact. Don't signal a broken
					# shield or stack two full camera kicks on a surviving guard.
					sfx.play("impact", -7.0)
				if ev.type == "shield_broken":
					cam_director.add_shake(0.78)
				vfx.spawn_sparks(player_rig.shield_contact(), Color(1.0, 0.25, 0.18), 20, 6.8)
				hud.show_callout("盾牌破碎" if broken else "防御被击穿", Color(1.0, 0.40, 0.31), 1.0)
			"shield_cracked_refuse":
				hud.show_hit_result("盾已破，无法格挡")
			"enemy_broken":
				if ev.break_kind == EBTypes.BreakKind.STAB and _pending_cut.get("source") == "stab":
					# The tapped knee or flank is still under the advancing tip.
					# A timed-out QTE has no such strike, and staggers normally.
					continue
				if ev.break_kind == EBTypes.BreakKind.SHOCK:
					# Let the spell land first. The vulnerable pose takes over
					# after recoil, without replacing the damage callout.
					continue
				if _active_enemy_rig and not (ev.break_kind == EBTypes.BreakKind.PARRY and _active_enemy_rig._pose == "deflected"):
					_active_enemy_rig.begin_stagger(ev.break_kind, float(ev.duration))
				sfx.voice.reaction(VoiceBeat.HURT)
				var lbl := "破防"
				match int(ev["break_kind"]):
					EBTypes.BreakKind.PARRY: lbl = "招架破防"
					EBTypes.BreakKind.DODGE: lbl = "闪避破防"
					EBTypes.BreakKind.BLOCK: lbl = "格挡破防"
					EBTypes.BreakKind.SUPER: lbl = "必杀眩晕"
					EBTypes.BreakKind.STAB: lbl = "突刺破防"
				hud.show_callout(lbl, Color(1.0, 0.88, 0.36), 0.8)
			"clash_started":
				cam_director.set_clash_zoom(true)
				player_rig.play_pose("clash", 2.6)
				if _active_enemy_rig != null:
					_active_enemy_rig.play_pose("clash", 2.6)
				sfx.play("clash")
				clash_sounded = true
			"clash_tap":
				if not clash_sounded:
					sfx.play("clash_tap", -6.0, 0.07)
					vfx.spawn_sparks(player_rig.clash_contact(), Color(1.0, 0.84, 0.36), 12, 6.0)
					clash_sounded = true
			"clash_won":
				hud.show_callout("拼刀成功", Color(1.0, 0.88, 0.38), 0.6)
			"stab_started":
				if _active_enemy_rig and _active_enemy_rig._pose != "deflected":
					_active_enemy_rig.begin_stagger(EBTypes.BreakKind.PARRY, EBCombatEngine.STAB_DURATION)
				hud.show_callout("点击破绽", Color("#8deaff"), 0.68)
			"player_strike":
				var q: int = int(ev["quality"])
				# Execution supplies its own stab and heavy hit on a lethal blow.
				if ev.enemy_hp <= 0:
					continue
				if ev.source == "stab":
					sfx.play("stab")
					if combat.phase not in [EBTypes.CombatPhase.PHASE_TRANSITION, EBTypes.CombatPhase.GOD_KING_CHOICE]:
						ev.point = _active_enemy_rig.stab_target(ev.weak_point) if _active_enemy_rig else mid_pos
						_pending_cut = ev
				elif q == EBTypes.HitQuality.FULL:
					if combat.phase in [EBTypes.CombatPhase.PHASE_TRANSITION, EBTypes.CombatPhase.GOD_KING_CHOICE]:
						continue
					_pending_cut = ev
				elif q == EBTypes.HitQuality.SCRATCH:
					sfx.play("armor_hit", -12.0)
					hud.show_hit_result("擦伤  −%d" % ev.damage)
			"player_hit_blocked":
				sfx.play("armor_hit", -5.0)
				hud.show_hit_result("被格挡")
			"player_hit_missed":
				hud.show_hit_result("落空")
			"player_damaged":
				if ev.reason == "elemental_bleed":
					# Successful block: keep its recoil instead of replacing it
					# with a full hit reaction, even when some damage got through.
					sfx.play("guard_bleed", -6.0)
					hud.show_hit_result("%s穿盾  −%d" % [EBTypes.element_name_zh(ev.element), ev.damage])
					Input.vibrate_handheld(20)
					continue
				sfx.play("hit_heavy", -3.0, 0.04, 1.0 - 0.18 * weight)
				sfx.play("grunt_pain", -9.0)
				var direction := Vector2.from_angle(EBTypes.dir_to_angle(ev.dir))
				cam_director.add_shake(0.42 + 0.28 * weight, direction)
				player_rig.receive_blow(ev.dir, 0.35 + 0.65 * weight)
				if ev.reason == "direct_hit":
					var armor := player_rig.to_global(Vector3(0.0, 1.38, 0.22))
					vfx.spawn_sparks(armor, Color("#ffb372"), 8, 4.2 + weight * 2.2, 0.0, direction)
				Input.vibrate_handheld(roundi(38 + 34 * weight))
			"magic_draw_interrupted":
				_close_finished_rune()
				hud.show_callout("施法被打断！", Color(1.0, 0.38, 0.32), 1.0)
			"enemy_damaged":
				if ev.source == "dot" and ev.hp > 0:
					spell_fx.damage_tick(_active_enemy_rig, ev.element)
			"spell_cast":
				_show_spell(ev)
			"mid_battle_cutscene":
				_clear_duel_controls(EBInputRouter.Mode.MENU)
				var stage_n: int = int(ev.get("stage", 2))
				var style: String = str(ev.get("style", "retreat"))
				var dur: float = float(ev.get("duration", 1.5))
				_interlude_length = dur
				cam_director.enter_mid_battle_cutscene(e_pos, e_h, style, dur)
				# Do not erase the stroke that crossed the HP threshold.
				# Pay its remaining travel out of the insert, never out of
				# the next reaction window. Spells have their own contact.
				var travel := EBSkinnedRig.STAB_CONTACT if player_rig._pose == "exec_stab" else player_rig.contact_delay(player_rig._pose == "jump_finisher")
				var lead := travel - player_rig._pose_time
				if player_rig._pose in ["swing", "jump_finisher", "exec_stab"] and lead > 0:
					_interlude_length -= lead
					_interlude_beat = -1
					player_trail.emitting = true
				else:
					_start_regroup()
				if style == "god_king_arena":
					_god_king_stage2_zoom = false
				var talking: bool = sfx.voice.has_dialogue(stage_n) and _settings.subtitles
				hud.set_cutscene_active(true, "" if talking else "%s    ·    阶段 %d" % [combat.enemy.name_zh, stage_n])
			"cutscene_ended":
				sfx.voice.clear_scene()
				_interlude_length = 0.0
				player_rig.cutscene_speed = 1.0
				cam_director.cutscene_speed = 1.0
				player_rig.play_pose("idle")
				input_router.set_mode(EBInputRouter.Mode.COMBAT)
				hud.set_cutscene_active(false)
				if _active_enemy_rig != null:
					_active_enemy_rig.cutscene_speed = 1.0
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
				cam_director.enter_mid_battle_cutscene(e_pos, e_h, "kneel")
				hud.show_god_king_choice()
			"god_king_joined":
				_end_combat_to_explore()
				hud.show_callout("暗黑结局：臣服不死之王", Color(0.86, 0.72, 0.42), 3.0)
				return
			"battle_victory":
				# Damage can end the fight before its spell/strike event is
				# emitted. Consume that feedback first; death owns the last pose.
				victory = ev["rewards"]
			"battle_defeat":
				_finish_duel_defeat()
				return

	if not victory.is_empty():
		_begin_execution_and_victory(victory)
		return
	# Clash loss has no dedicated end event, and a hit can supersede either pose.
	if combat.phase != EBTypes.CombatPhase.CLASH_QTE:
		if cam_director.mode == EBCameraDirector.CamMode.CLASH_ZOOM:
			cam_director.set_duel_zoomed(_god_king_stage2_zoom)
		if player_rig._pose == "clash":
			player_rig.play_pose("idle")
		if _active_enemy_rig != null and _active_enemy_rig._pose == "clash":
			_active_enemy_rig.play_pose("idle")
	if _active_enemy_rig:
		var vulnerable := combat.phase in [EBTypes.CombatPhase.BREAK_WINDOW, EBTypes.CombatPhase.STAB_QTE]
		if not vulnerable and _active_enemy_rig._pose == "staggered":
			_active_enemy_rig.play_pose("idle")
		elif vulnerable and _active_enemy_rig._pose == "idle":
			_active_enemy_rig.begin_stagger(combat.break_kind, combat.phase_timer)

func _begin_execution_and_victory(rewards: Dictionary) -> void:
	if not _duel_active():
		return
	_in_execution = true
	var weight := float(combat.enemy.get("weight", 0.0))
	_execution_left = 1.55 + weight * 0.52
	_execution_hit = 0.30 + 0.08 * weight
	_pending_rewards = rewards
	_clear_duel_controls(EBInputRouter.Mode.MENU)
	var e_pos: Vector3 = _active_enemy_rig.global_position if _active_enemy_rig != null else player.global_position
	var e_h: float = _active_enemy_rig.rig_height if _active_enemy_rig != null else 2.1
	hud.set_cutscene_active(true, "终结一击", false)
	cam_director.enter_execution_camera(e_pos, e_h, _execution_left)
	player_rig.play_pose("exec_stab", 1.15 + 0.26 * weight)
	if _active_enemy_rig != null:
		_active_enemy_rig.play_pose("death", _execution_left - 0.14)
	sfx.play("stab")

func _finish_duel_victory(rewards: Dictionary) -> void:
	if not _in_combat or not _in_execution or _combat_paused:
		return
	if _regular_combat:
		_practice_finished("试战胜利")
		return
	_in_execution = false
	progression.current_hp = combat.player_hp
	var receipt := progression.apply_battle_rewards(rewards, _active_encounter.interact_id if _active_encounter else "")
	var enemy_id: String = String(combat.enemy.get("id", ""))

	if _active_encounter != null:
		(progression.castle_state["defeated_rooms"] as Array).append(_active_encounter.interact_id)
		var gate_id: String = String(_active_encounter.payload.get("unlocks_gate", ""))
		if not gate_id.is_empty():
			(progression.castle_state["defeated_rooms"] as Array).append(gate_id)
			castle.open_gate(gate_id, false)
			sfx.play("gate", -9.0, 0.02)
		_active_encounter.mark_consumed()
		castle.sync_locks()

	var new_cycle := enemy_id == "the_god_king"
	if new_cycle:
		progression.advance_bloodline(true)
	save_manager.save_slot(_active_slot, progression)
	_end_combat_to_explore()
	if new_cycle:
		castle.build_castle(progression)
		_restore_checkpoint()
	hud.show_victory_summary(rewards, receipt, progression, new_cycle)

func _finish_duel_defeat() -> void:
	if _regular_combat:
		_practice_finished("试战落败")
		return
	var enemy_id: String = String(combat.enemy.get("id", ""))
	if enemy_id == "the_god_king":
		progression.advance_bloodline(false)
		save_manager.save_slot(_active_slot, progression)
		_end_combat_to_explore()
		castle.build_castle(progression)
		_restore_checkpoint()
		hud.show_callout("陨落于王座前 · 第 %d 轮回开启" % progression.bloodline, Color(0.95, 0.45, 0.38), 3.5)
	else:
		progression.current_hp = progression.get_max_hp()
		_end_combat_to_explore()
		hud.show_callout("战败退回 · 重整装备后再战", Color(0.95, 0.45, 0.38), 2.5)

func _end_combat_to_explore() -> void:
	_reset_duel_state(false)
	if _regular_combat:
		Engine.time_scale = _regular_speed
		hud.practice_rate = 0.0
		_active_enemy_rig.hide()
		_active_enemy_rig.queue_free()
		player.global_position = _return_position
		player_rig.rotation.y = _return_rotation
		player_rig.apply_player_loadout(progression.equipped)
		combat = _regular_combat
		_regular_combat = null
		hud.armory_menu.show()
	_active_encounter = null
	_active_enemy_rig = null
	cam_director.return_to_explore()
	hud.update_explore_status(progression)
	sfx.play_bgm("explore")

func _on_overlay_changed() -> void:
	if _in_combat:
		return
	# The workbench owns its own 3D worlds. Don't skin and render the
	# castle and all of its opponents behind an opaque full-screen menu.
	castle.visible = not hud.armory_menu.visible
	player.visible = not hud.armory_menu.visible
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
		_buffered_cut.clear()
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
	if _can_use_armory(true):
		hud.armory_menu.visible = false
		hud.update_explore_status(progression)

func _on_reward_gear(item_id: String) -> void:
	if _in_combat or not hud._victory_panel.visible:
		return
	hud._victory_panel.hide()
	hud.armory_menu.open_menu(progression, _settings)
	hud.armory_menu.inspect_owned(item_id)

func _on_mastery_preview() -> void:
	if _in_combat or not hud._victory_panel.visible:
		return
	var id := progression.mastery_alternative()
	if id.is_empty():
		return
	hud._victory_panel.hide()
	hud.armory_menu.open_menu(progression, _settings)
	hud.armory_menu.preview_alternative(id)

func _on_stats_requested() -> void:
	if _in_combat or progression.skill_points <= 0 or not (hud._victory_panel.visible or _can_explore()):
		return
	hud._victory_panel.hide()
	hud.armory_menu.open_menu(progression, _settings, "stats")

func _on_combat_resume() -> void:
	if not _in_combat or not _combat_paused:
		return
	if not hud.practice_result.is_empty():
		_end_combat_to_explore()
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
		if not hud.armory_menu.visible:
			hud.show_callout("已撤退回城堡 · 可整备装备后再战", Color(0.75, 0.90, 1.0), 1.6)

func _on_combat_setting_toggled(key: String) -> void:
	if not _combat_paused:
		return
	if _regular_combat and key == "practice_speed":
		_set_practice_speed(hud.practice_rate == 1.0)
	elif not _regular_combat and key in ["muted", "invert_y"]:
		_apply_setting(key, not bool(_settings.get(key, false)))
	else:
		return
	hud.set_combat_pause_visible(_combat_paused, _settings)

func _on_setting_changed(key: String, value: Variant) -> void:
	if _can_use_armory() and EBProgression.SETTINGS.has(key):
		_apply_setting(key, value)
		save_manager.save_slot(_active_slot, progression)

func _apply_setting(key: String, value: Variant) -> void:
	_settings[key] = clampi(int(value), 0, 100) if key in ["music", "effects", "voice"] else bool(value)
	progression.preferences[key] = _settings[key]
	if key == "large_dodge":
		hud.set_large_dodge(_settings.large_dodge)
	if key in ["music", "effects", "voice"]:
		sfx.set_levels(_settings.music, _settings.effects, _settings.voice)
	if key == "muted":
		sfx.muted = _settings.muted
		if not sfx.muted:
			var boss := _in_combat and bool(combat.enemy.get("is_boss", false))
			sfx.play_bgm(("boss" if boss else "battle") if _in_combat else "explore")

func _on_restart_battle() -> void:
	if _in_combat and _combat_paused:
		_reset_duel_state(true)
		combat.restart_battle()
		if _active_enemy_rig:
			_active_enemy_rig.play_pose("ready", combat.phase_timer * 0.94)
		cam_director.return_to_duel()
		cam_director.duel_stage = combat.enemy_stage
		hud.update_combat_status(combat, progression)
		hud.show_callout("已重开本场决斗", Color(0.75, 0.90, 1.0), combat.phase_timer * 0.8)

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
	_on_stat_allocation({stat_key: 1})

func _on_stat_allocation(points: Dictionary) -> void:
	if not _can_use_armory() or hud.armory_menu._active_tab != "stats":
		return
	var previous := progression.to_dict()
	if progression.allocate_stats(points):
		_finish_stat_change(previous, false)

func _on_restat() -> void:
	if not _can_use_armory() or hud.armory_menu._active_tab != "stats":
		return
	var previous := progression.to_dict()
	if progression.redistribute_stats():
		_finish_stat_change(previous, true)

func _finish_stat_change(previous: Dictionary, refund: bool, mastered_id := "") -> void:
	var saved := save_manager.save_slot(_active_slot, progression)
	if saved:
		sfx.play("victory" if not mastered_id.is_empty() else ("spell" if refund else "coin"))
	else:
		progression.from_dict(previous)
	hud.armory_menu.refresh(progression, _settings)
	hud.update_explore_status(progression)
	var count := absi(progression.skill_points - int(previous.skill_points))
	if mastered_id.is_empty():
		hud.armory_menu.show_stat_result(saved, refund, count)
	else:
		hud.armory_menu.show_mastery_result(mastered_id, saved, count)

func _on_master_now(item_id: String) -> void:
	if not _can_use_armory() or hud.armory_menu._active_tab != "character":
		return
	var previous := progression.to_dict()
	if progression.instant_master_item(item_id):
		_finish_stat_change(previous, false, item_id)

func _on_restart_bl1() -> void:
	if not _can_use_armory():
		return
	progression.restart_bloodline_1()
	save_manager.save_slot(_active_slot, progression)
	player_rig.apply_player_loadout(progression.equipped)
	castle.build_castle(progression)
	_restore_checkpoint()
	_on_armory_closed()
	hud.show_callout("已重开血脉轮回 1（保留等级、装备与金币）", Color(1.0, 0.86, 0.42), 2.5)

func _on_reset_character() -> void:
	if not _can_use_armory():
		return
	save_manager.delete_slot(_active_slot)
	progression = EBProgression.new()
	save_manager.save_slot(_active_slot, progression)
	_restore_preferences()
	player_rig.apply_player_loadout(progression.equipped)
	castle.build_castle(progression)
	_restore_checkpoint()
	_on_armory_closed()
	hud.show_callout("已彻底重置角色存档", Color(1.0, 0.55, 0.42), 2.5)

func _on_save_slot_changed(slot_idx: int) -> void:
	if not _can_use_armory() or slot_idx < 0 or slot_idx >= EBSaveManager.MAX_SLOTS or slot_idx == _active_slot:
		return
	_active_slot = slot_idx
	progression = save_manager.load_slot(_active_slot) if save_manager.has_slot(_active_slot) else EBProgression.new()
	_restore_preferences()
	player_rig.apply_player_loadout(progression.equipped)
	castle.build_castle(progression)
	_restore_checkpoint()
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
		if it.kind == EBInteractable.Kind.ENEMY and it.is_in_guide_range(player.global_position):
			var d: float = it.distance_to_player(player.global_position)
			if d < best_d:
				best_d = d
				best = it
	return best
