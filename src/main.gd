extends Node3D

## EndlessBlade Main Scene Controller — connects:
##  - HD Connected Dark Citadel (EBCastleMap + Poly Haven CC0 PBR)
##  - Skinned characters and fitted equipment (EBSkinnedRig)
##  - Android-First Multi-Touch + Desktop Input (EBInputRouter)
##  - Seamless Camera Transitions + 2/3 & 1/3 HP Cutscenes + 0 HP Death Execution (EBCameraDirector)
##  - Duel engine, recorded and synthesized sound, and HUD (EBGameHud)

const SpellVfx := preload("res://src/combat/spell_vfx.gd")
const Contact := preload("res://src/combat/blade_contact.gd")
const Finish := preload("res://src/combat/finish_beat.gd")
const Role := Finish.Role
const PracticeDuel := preload("res://src/core/practice_duel.gd")
const TrialRun := preload("res://src/core/trial_run.gd")
const TrialGround := preload("res://src/world/trial_ground.gd")
const Chronicle := preload("res://src/core/chronicle.gd")
const Affinity := preload("res://src/ui/element_readout.gd")
const El := EBTypes.Element
const VoiceBeat := EBSfxSynth.DuelVoice.Beat
const Combo := EBTypes.ComboKind
const Zone := EBTypes.HitZone
const Motion := EBEnemyCatalog.Motion
const STEEL := Color("#99dfff")
const GOLD := Color("#ffca69")
const PARRY_CONTACT := 0.07
const Campaign := preload("res://src/world/campaign.gd")
const Court := preload("res://src/world/court_shift.gd")

@export var start_at_title := false
var campaign: Campaign
var _court: Court
var _relay := false
var _ignore_interact := false
var progression: EBProgression = EBProgression.new()
var save_manager: EBSaveManager
var remember_character := false # In-memory fixtures never read platform preferences.
var _slot_error := ""
var _checkpoint_retry := 0.0
var _defeat_saved := false
var _earned := PackedStringArray()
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
var _finishing_blow := ""
var _finish: Finish
var _duel_role: Role
var _arrival_beat := -1
var _arrival_time := 0.0
var _closing_time := 0.0
var _interlude_length := 0.0
var _interlude_beat := 0
var _pending_cut := {}
var _buffered_cut := {}
var _scratch_in_flight := false
var _defense_waiting := false
var _ending_cut := {}
var _pressed_spot := 0
var _slam_pending := false
var _pending_rewards: Dictionary = {}
var _active_encounter: EBInteractable = null
var _active_enemy_rig: EBSkinnedRig = null
var _hit_stop_timer: float = 0.0
var _impact_delay := 0.0
var _hold_span := 0.0
var _hold_age := 0.0
var _pressure_target: EBSkinnedRig
var _pressure_axis := Vector2.ZERO
var _pressure_power := 0.0
var _impact_frozen := false
var _god_king_stage2_zoom: bool = false
var _active_slot: int = 0
var _settings := EBProgression.SETTINGS.duplicate()
var _session_defaults: Dictionary
var _regular_combat: EBCombatEngine
var _trial: TrialRun
var _trial_ground: TrialGround
var _return_position: Vector3
var _return_rotation: float
var _regular_speed := 1.0
var _closing := false

func _ready() -> void:
	_session_defaults = _settings.duplicate()
	if not save_manager:
		save_manager = EBSaveManager.new()
		remember_character = true
	if remember_character:
		_active_slot = save_manager.preferred_slot()
	if save_manager.has_slot(_active_slot):
		progression = save_manager.load_slot(_active_slot)
		_slot_error = save_manager.last_load_error

	sfx = EBSfxSynth.new()
	add_child(sfx)

	vfx = EBHitVfx.new()
	add_child(vfx)
	spell_fx = SpellVfx.new()
	spell_fx.impact.connect(_on_spell_impact)
	add_child(spell_fx)

	# Bones (0), combat camera (1), then projected reticles and contacts.
	process_priority = 2
	player_trail = EBBladeTrail.new()
	add_child(player_trail)

	enemy_trail = EBBladeTrail.new()
	add_child(enemy_trail)

	castle = EBCastleMap.new()
	add_child(castle)
	castle.build_castle(progression)

	player = EBPlayerController.new()
	player.position = castle.checkpoint_position(str(progression.castle_state.current_room))
	add_child(player)

	player_rig = EBSkinnedRig.new()
	player_rig.apply_player_loadout(progression.equipped)
	player_rig.landed.connect(_on_player_landed)
	player_rig.stepped.connect(_on_attack_step)
	player_rig.foot_planted.connect(_on_foot_planted)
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
	input_router.combat_press.connect(_on_combat_press)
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
	hud.faceoff_skipped.connect(_skip_faceoff)
	hud.reward_gear_requested.connect(_on_reward_gear)
	hud.mastery_preview_requested.connect(_on_mastery_preview)
	hud.stats_requested.connect(_on_stats_requested)
	hud.interact_tapped.connect(_on_interact_by_id)
	hud.scout_tapped.connect(_on_scout_tapped)
	hud.inspect_opponent_requested.connect(_on_inspect_opponent)
	hud.scout_gear_requested.connect(_on_scout_gear)
	hud.retry_save_requested.connect(_on_save_result.bind(true))
	hud.discard_result_requested.connect(_on_save_result.bind(false))
	hud.menu_toggled.connect(_on_menu_toggled)
	hud.overlay_changed.connect(_on_overlay_changed)
	hud.combat_resume_pressed.connect(_on_combat_resume)
	hud.restart_battle_pressed.connect(_on_restart_battle)
	hud.retreat_battle_pressed.connect(_on_retreat_battle)
	hud.combat_setting_toggled.connect(_on_combat_setting_toggled)
	hud.god_king_choice.connect(_on_god_king_choice)
	hud.rune_stroke_completed.connect(_on_rune_stroke_finished)

	# All changes to a character go through the controller, never the preview.
	hud.armory_menu.encounter_source = castle.encounter_snapshot
	hud.armory_menu.closed.connect(_on_armory_closed)
	hud.armory_menu.demo_strike.connect(func(kind: int):
		sfx.play_attack(kind, hud.armory_menu._codex.selected.get("weight", 0.0)))
	hud.armory_menu.practice_requested.connect(_on_practice_requested)
	hud.armory_menu.trial_requested.connect(_on_trial_requested)
	sfx.bind_ui(hud)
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
	_court = Court.new(self)
	campaign = Campaign.new()
	add_child(campaign)
	campaign.setup(self)
	if start_at_title:
		campaign.show_title()
		if OS.is_debug_build() and OS.get_cmdline_user_args().has("--verify-title"):
			_verify_title()
	elif not _slot_error.is_empty():
		hud.armory_menu.open_menu(progression, _settings, "options")
		_warn_locked_slot()
	elif save_manager.recovered_backup:
		hud.notify_player("存档 %d 已从上次有效备份恢复" % (_active_slot + 1))

## The exported build probe exercises the same close notification as a
## player. --quit-after alone bypasses it and can strand an MP3 playback
## on the mixer thread. Do not advance, select or write a character here.
func _verify_title() -> void:
	for i in 8:
		await get_tree().process_frame
	if campaign.title and campaign.title.visible and campaign.busy() and not player.exploration_enabled \
			and input_router.mode == EBInputRouter.Mode.MENU and get_viewport().get_camera_3d():
		print("EndlessBlade title ready")
	else:
		push_error("Expected an active title, its camera and exclusive menu input")
	get_window().propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)

func _restore_preferences() -> void:
	_settings = _session_defaults.duplicate()
	_settings.merge(progression.preferences, true)
	_settings["slot_idx"] = _active_slot
	hud.set_large_dodge(_settings.large_dodge)
	cam_director.shake_enabled = _settings.camera_shake
	cam_director.cinematic_camera = _settings.cinematic_camera
	vfx.blood_enabled = _settings.blood
	sfx.muted = _settings.muted
	sfx.set_levels(_settings.music, _settings.effects, _settings.voice)
	sfx.play_bgm("explore")

func _restore_checkpoint() -> void:
	_stop_movement()
	input_router.set_mode(EBInputRouter.Mode.MENU if hud.is_any_overlay_open() else EBInputRouter.Mode.EXPLORE)
	player.global_position = castle.checkpoint_position(str(progression.castle_state.current_room))
	player_rig.rotation.y = PI
	cam_director.attach_player(player)

func _track_checkpoint(dt := 0.0) -> void:
	if not player.global_position.is_finite() or player.global_position.y < -8.0:
		_restore_checkpoint()
		return
	if player.is_on_floor():
		_checkpoint_retry = maxf(0.0, _checkpoint_retry - dt)
		var room := castle.room_at(player.global_position)
		if not room.is_empty() and room != progression.castle_state.current_room and _checkpoint_retry == 0.0:
			var previous: String = progression.castle_state.current_room
			progression.castle_state.current_room = room
			if not save_manager.save_slot(_active_slot, progression):
				progression.castle_state.current_room = previous
				_checkpoint_retry = 5.0
				hud.notify_player("检查点保存失败，稍后重试", true)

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
	if _combat_paused or hud.is_any_overlay_open() or campaign.busy():
		return
	if _hit_stop_timer > 0.0 and _impact_delay <= 0.0:
		# Press edges, like releases, last only one physics tick. A fresh
		# defense cancels the queued counter even while the actors are held.
		_defense_keys()
		if not _impact_frozen:
			# A second physics tick arrived before the next visual frame.
			_present_blades(0.0)
		_hit_stop_timer -= dt
		return
	_freeze_impact(false)
	if _defense_waiting and _hit_stop_timer <= 0.0:
		_defense_waiting = false
		if combat.dodge_side != EBTypes.DodgeSide.NONE:
			_pose_dodge(combat.dodge_side)
		elif combat.is_blocking:
			player_rig.play_pose("block", 0.55)
	if _hit_stop_timer <= 0 and not _buffered_cut.is_empty() and not combat.rush_pending():
		var next := _buffered_cut
		_buffered_cut = {}
		if _can_fight() and combat.phase == EBTypes.CombatPhase.BREAK_WINDOW:
			_submit_swipe(next)
	_impact_delay = maxf(0.0, _impact_delay - dt)

	castle.step_torches(dt * combat.focus_rate(), player.global_position)

	if not _in_combat:
		player.step_movement(dt, input_router.move_vector, input_router.is_sprinting, cam_director.yaw)
		_track_checkpoint(dt)
		player_rig.set_locomotion(player.move_speed_ratio)
		hud.set_joystick_visual(input_router.joy_active, input_router.joy_origin, input_router.joy_current, input_router.is_sprinting)
		_update_explore_hud()

		if _ignore_interact:
			_ignore_interact = false
		elif Input.is_action_just_pressed("interact"):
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
			player_rig.contact_limit = lead
		_hit_stop_timer = maxf(_hit_stop_timer, seconds)

func _freeze_impact(frozen: bool) -> void:
	if frozen == _impact_frozen:
		return
	_impact_frozen = frozen
	if frozen:
		_hold_span = _hit_stop_timer
		_hold_age = 0.0
	else:
		cam_director.press_contact(0.0)
		if is_instance_valid(_pressure_target):
			_pressure_target.compress_contact(0.0, _pressure_power, _pressure_axis)
		_pressure_target = null
		_pressure_power = 0.0
		_hold_span = 0.0
		_hold_age = 0.0
	for node in [player_rig, _active_enemy_rig, player_trail, enemy_trail, cam_director, vfx, spell_fx]:
		if node != null:
			node.process_mode = Node.PROCESS_MODE_DISABLED if frozen else Node.PROCESS_MODE_INHERIT

func _press_blow(target: EBSkinnedRig, axis: Vector2, force: float, seconds: float) -> void:
	_pressure_target = target
	_pressure_axis = axis
	_pressure_power = force
	_hit_stop_timer = maxf(_hit_stop_timer, seconds)
	_freeze_impact(true)

func _hold_contact(dt: float) -> void:
	# Advance only the load on the body, the camera spring and the first
	# few centimetres of debris. Never advance the swing, timers or damage.
	var spent := minf(maxf(0.0, _hold_span - _hold_age), dt)
	_hold_age += spent
	var phase := _hold_age / maxf(0.001, _hold_span)
	cam_director.press_contact(phase)
	if is_instance_valid(_pressure_target):
		_pressure_target.compress_contact(phase, _pressure_power, _pressure_axis)
	if spent > 0.0:
		vfx.update_batch(spent * 0.33)

func _process(dt: float) -> void:
	if not _in_combat or _combat_paused:
		return
	if _impact_frozen:
		if _in_execution and is_finite(player_rig.contact_limit):
			# The held intersection has been submitted. Unlock both rigs
			# together; process_mode still keeps the actual pose frozen.
			_sample_blade(player_rig, player_trail, 0.0)
			player_rig.contact_limit = INF
			if _active_enemy_rig:
				_active_enemy_rig.contact_limit = INF
		_hold_contact(dt)
		return
	if _arrival_beat >= 0:
		_present_arrival()
	if _in_execution:
		if _finish and _active_enemy_rig and _execution_hit <= 0.0:
			_present_closing(dt)
		else:
			_sample_blade(player_rig, player_trail, dt)
		# One render of the exact intersection, even when two physics
		# ticks precede it. Neither body advances past it until submission.
		if _finish and _execution_hit <= 0.0:
			player_rig.contact_limit = INF
			if _active_enemy_rig:
				_active_enemy_rig.contact_limit = INF
		return
	_project_stab()
	if player_rig._pose == "idle" and combat.is_blocking and combat.player_shield_hp > 0:
		player_rig.play_pose("block", 0.55)
	if _slam_pending:
		_check_slam_landing()
	_present_blades(dt)

func _present_blades(dt: float) -> void:
	var hold := _impact_delay <= 0.0 and _hit_stop_timer > 0.0
	if _impact_delay <= 0.0 and not _pending_cut.is_empty():
		dt = maxf(dt, player_rig.reach_contact())
		if _active_enemy_rig:
			dt = maxf(dt, _active_enemy_rig.reach_contact())
	if dt > 0.0:
		_sample_blade(player_rig, player_trail, dt)
		_sample_blade(_active_enemy_rig, enemy_trail, dt * combat.focus_rate() * combat.enemy_rate())
	if _impact_delay <= 0.0:
		_land_pending_cut()
	if hold:
		# Don't let an extra high-refresh render advance recoil or camera
		# before physics starts spending the hold on the following tick.
		_freeze_impact(true)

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
		sfx.play("hammer_floor", -5.0, 0.025, 1.07 - 0.14 * foe.inertia)
		cam_director.add_shake(0.23 + 0.15 * foe.inertia, Vector2.DOWN)
		vfx.spawn_sparks(point, Color("#e5ad69"), 10, 4.0)
		vfx.update_batch()

func _edge_contact(hit: Dictionary) -> Vector3:
	return Contact.point(player_rig, _active_enemy_rig, hit.get("zone", Zone.TORSO))

func _edge_tint(combo: bool) -> Color:
	if combat.player_element != EBTypes.Element.NONE and combat.player_element_power > 0.0:
		return EBGameHud.Glyph.COLORS[combat.player_element]
	return GOLD if combo else STEEL

func _weapon_contact(point: Vector3, hit: Dictionary, direction: Vector2, strength: float, tint: Color) -> void:
	var zone: int = hit.get("zone", Zone.TORSO)
	var surface := Contact.surface(_active_enemy_rig, zone) if _active_enemy_rig else "plate"
	var technique := "stab" if hit.get("source") == "stab" else Contact.technique(player_rig._weapon_key)
	sfx.play_contact(strength, surface, technique, Contact.REGIONS[zone], false)
	var el: int = hit.get("element", El.NONE)
	var resisted: bool = hit.get("resisted", false)
	var drain_to := player_rig.spell_target() if el == El.DRAIN and hit.get("healed", 0) > 0 else Vector3.INF
	if el:
		tint = EBGameHud.Glyph.COLORS[el]
		sfx.play_edge(el, resisted)
	elif surface == "flesh" and vfx.blood_enabled:
		tint = Color("#ffd3ab")
	elif surface == "stone":
		tint = Color("#ffc780")
	var count := 20 if el or strength >= 0.76 else 15
	vfx.spawn_sparks(point, tint, count, 6.2 + 2.0 * strength, 0.0, direction, strength, el, resisted, drain_to, surface)
	vfx.update_batch()

func _incoming_contact(zone: int, kind: int) -> Vector3:
	return Contact.point(_active_enemy_rig, player_rig, zone, kind) if _active_enemy_rig else player_rig.hit_joint(zone)

func _enemy_element(hit: Dictionary) -> void:
	var el: int = hit.element
	var tint: Color = EBGameHud.Glyph.COLORS[el]
	var point := player_rig.shield_contact() if hit.blocked else _incoming_contact(hit.zone, hit.kind)
	var surface := "" if hit.blocked else Contact.surface(player_rig, hit.zone)
	var drain_to := _active_enemy_rig.spell_target() if hit.healed and _active_enemy_rig else Vector3.INF
	var axis := Vector2.from_angle(EBTypes.dir_to_angle(hit.dir))
	vfx.spawn_sparks(point, Color("#63ffde") if hit.resisted else tint, 20, 7.5, 0.0, axis, 0.80, el, hit.resisted, drain_to, surface)
	vfx.update_batch()
	# A leaking shield has its own dissonant cue; don't double its onset.
	if not hit.blocked or hit.resisted or hit.sustained:
		sfx.play_edge(el, hit.resisted)
	hud.show_hit_result(Affinity.received(hit), true, Color("#aff4e1") if hit.resisted else tint.lightened(0.28))

func _take_blow(hit: Dictionary, weight: float) -> void:
	var direction := Vector2.from_angle(EBTypes.dir_to_angle(hit.dir))
	var force := 0.47 + 0.53 * Motion.impact_force(combat.current_move, weight)
	var key := _active_enemy_rig._weapon_key if _active_enemy_rig else ""
	var surface := Contact.surface(player_rig, hit.zone)
	var point := _incoming_contact(hit.zone, hit.kind)
	sfx.play_contact(force, surface, Contact.technique(key, hit.kind), Contact.REGIONS[hit.zone], true)
	sfx.play("grunt_pain", -12.0)
	cam_director.strike_kick(force, direction)
	hud.feedback.incoming(direction, force)
	player_rig.receive_blow(hit.dir, force, false, direction, hit.zone)
	if hit.reason == "direct_hit" and _active_enemy_rig:
		_active_enemy_rig.bite(force)
	# Enchanted hits already emitted the one burst at this joint.
	if hit.element == El.NONE:
		vfx.spawn_sparks(point, Color("#ffba81"), 16, 4.7 + force * 2.2, 0.0, direction, force,
			El.NONE, false, Vector3.INF, surface)
		vfx.update_batch()
	if hit.hp > 0 and _pending_cut.is_empty() and _impact_delay <= 0.0:
		# The enemy's edge is already at the body. Don't schedule another
		# player swing or advance the victim past the first compressed pose.
		if _active_enemy_rig and enemy_trail.emitting:
			_sample_blade(_active_enemy_rig, enemy_trail, 0.0)
		_press_blow(player_rig, direction, force, 0.023 + 0.052 * force * force)
	Input.vibrate_handheld(roundi(26 + 49 * force))

func _land_parry(clean: bool) -> void:
	var point := player_rig.clash_contact()
	var broken := combat.phase == EBTypes.CombatPhase.BREAK_WINDOW and combat.break_kind == EBTypes.BreakKind.PARRY
	sfx.play_parry(clean)
	if broken:
		sfx.voice.reaction(VoiceBeat.HURT)
	cam_director.strike_kick(0.88 if clean else 0.53, Vector2.UP)
	vfx.spawn_sparks(point, STEEL if clean else Color("#ffd18b"), 20, 8.2, 0.0, Vector2.ZERO, 1.0 if clean else 0.67)
	vfx.update_batch()
	Input.vibrate_handheld(48 if clean else 31)
	var label := "精准招架" if clean else "招架"
	hud.show_callout(label + ("破防" if broken else ""), STEEL if clean else GOLD, 0.74 if broken else 0.52)

func _land_blocked() -> void:
	# Only the neutral defender raises a guard. A badly timed swipe must
	# never cancel a real incoming attack or pose over a hit on the player.
	if player_rig._pose != "swing":
		return
	if _active_enemy_rig._pose == "intercept":
		var point := _active_enemy_rig.intercept_point()
		_active_enemy_rig.turn_aside(player_rig._pose_dir)
		player_rig.play_pose("rebound", 0.19, player_rig._pose_dir)
		vfx.spawn_sparks(point, Color("#c2d6e8"), 10, 4.8, 0.0, Vector2.ZERO, 0.31)
		vfx.update_batch()
	sfx.play("armor_hit", -7.5, 0.025, 1.03 - 0.14 * player_rig.inertia)
	hud.show_hit_result("被格挡")

func _land_pending_cut() -> void:
	if _pending_cut.is_empty():
		return
	var hit := _pending_cut
	_pending_cut = {}
	_scratch_in_flight = false
	if not _active_enemy_rig or not _duel_active():
		return
	# Damage resolves at input time. Sound, recoil, sparks and camera belong
	# to the arriving edge, not the first frame of the backswing.
	if hit.source == "parry":
		_land_parry(hit.clean)
		return
	if hit.source == "blocked":
		_land_blocked()
		return
	hud.update_combat_status(combat, progression)
	if hit.quality == EBTypes.HitQuality.SCRATCH:
		if player_rig._pose == "swing":
			sfx.play("graze", -11.0, 0.035)
			vfx.spawn_sparks(_edge_contact(hit), Color("#dfcdad"), 6, 3.4, 0.0, hit.direction)
			vfx.update_batch()
			_active_enemy_rig.jolt(hit.zone, 0.14)
		hud.show_hit_result("擦伤  −%d" % hit.damage)
		return
	if hit.source == "stab":
		player_rig.bite(0.81)
		cam_director.strike_kick(0.81, Vector2.UP)
		_weapon_contact(hit.point, hit, Vector2.UP, 0.72, Color("#8deaff"))
		Input.vibrate_handheld(32)
		hud.show_hit_result("突刺  −%d" % hit.damage if not hit.element else Affinity.counter_result(hit))
		if hit.element:
			hud.feedback.hit(cam_director.camera.unproject_position(hit.point),
				cam_director.camera.unproject_position(player_rig.spell_target()), hit.damage, 0.8)
		if combat.phase == EBTypes.CombatPhase.BREAK_WINDOW:
			_active_enemy_rig.begin_stagger(combat.break_kind, combat.phase_timer)
			_active_enemy_rig.jolt(hit.zone, 0.94)
			sfx.voice.reaction(VoiceBeat.HURT)
			hud.show_callout("突刺破防", Color(1.0, 0.88, 0.36), 0.8)
		return
	var combo: bool = hit.combo != Combo.NONE
	var weight := player_rig.inertia
	var strength := 0.46 + 0.25 * weight
	if combo:
		strength = 0.76 + 0.12 * (int(hit.combo) - Combo.HUGE)
	# Capture the contact before compressing the opponent. The flash, audio
	# onset, HP, camera and first recoil pose are all visible in the hold.
	var point := _edge_contact(hit)
	var direction: Vector2 = hit.direction
	var tint := _edge_tint(combo)
	if combat.phase in [EBTypes.CombatPhase.BREAK_WINDOW, EBTypes.CombatPhase.NEUTRAL]:
		_active_enemy_rig.receive_blow(hit.dir, strength, false, direction, hit.zone)
		strength = minf(1.0, strength + 0.10 * _active_enemy_rig._pressure)
		if combo or _active_enemy_rig._pressure < 0.25:
			sfx.voice.reaction(VoiceBeat.HURT)
	player_rig.bite(strength)
	cam_director.strike_kick(strength, direction)
	_weapon_contact(point, hit, direction, strength, tint)
	if _hit_stop_timer > 0.0:
		_press_blow(_active_enemy_rig, direction, strength, _hit_stop_timer)
	if hit.element:
		hud.show_hit_result(Affinity.counter_result(hit), false, tint.lightened(0.32))
	var camera := cam_director.camera
	hud.feedback.hit(camera.unproject_position(point),
		camera.unproject_position(player_rig.spell_target()), hit.damage, strength)
	Input.vibrate_handheld(roundi(12.0 + 46.0 * strength * strength))
	if combo:
		var combo_tint := Color("#ff7048") if hit.combo == Combo.ULTRA else (Color("#ffae42") if hit.combo == Combo.MEGA else Color("#ffd859"))
		if hit.combo == Combo.ULTRA:
			vfx.spawn_sparks(point, combo_tint, 18, 7.6, 0.04, direction, 0.92)
		hud.show_callout(hit.label, combo_tint, 0.72 if hit.combo == Combo.ULTRA else 0.68)

func _sample_blade(rig: EBSkinnedRig, trail: EBBladeTrail, dt: float) -> void:
	if rig and rig == _active_enemy_rig and rig._pose == "windup" and combat.phase == EBTypes.CombatPhase.ENEMY_WINDUP:
		var el: int = combat.current_move.get("element", El.NONE)
		if el:
			var blade := rig.get_blade_world_segment()
			trail.prime(blade[0], blade[1], el, rig._pose_time / rig._pose_duration)
			return
	if trail.emitting:
		if rig == null or rig._pose not in ["swing", "jump_finisher", "parry", "thrust", "smash"]:
			trail.emitting = false
			if rig != _active_enemy_rig or not combat.rush_dodges:
				trail.clear_trail()
		elif rig._pose_time >= rig.trail_end():
			trail.emitting = false
		else:
			var segment := rig.get_blade_world_segment()
			var cutting := rig != player_rig or rig._pose == "parry" or rig._pose_time >= rig._pose_duration * 0.15
			trail.push_segment(segment[0], segment[1], cutting)
	trail.update_ribbon(dt)

func _can_explore() -> bool:
	return _slot_error.is_empty() and not _in_combat and not campaign.busy() \
		and player.exploration_enabled and not hud.is_any_overlay_open()

func _can_use_armory(allow_read_only := false) -> bool:
	return not _in_combat and not campaign.busy() and hud.armory_menu.visible and not hud.is_dialog_open() \
		and (allow_read_only or hud.armory_menu._active_tab not in ["codex", "journal", "guide", "trial", "journey"])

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
	if locked.is_empty():
		match progression.castle_state.current_room:
			"entry_gate":
				if progression.is_negative_bloodline():
					locked = "城门    ·    负轮回，击败不死之王才能深入"
				elif progression.names_restored:
					locked = "城门    ·    重生密室已毁，高塔灯火不再亮起。"
				elif progression.has_endless_blade():
					locked = "血脉指引    ·    携永劫之刃从升降厅左侧下行，插入白色方尖碑"
				elif progression.god_king_kills > 0:
					locked = "星图指引    ·    攻下钟楼与西渠收集铭铁，或购得永劫之刃前往地底祭坛"
				elif progression.bloodline > 1:
					locked = "第 %d 代血脉    ·    二十年又过。沿长桥正路或枯井暗道再闯黄金王座" % progression.bloodline
				else:
					locked = "城门吊桥    ·    正门通往列柱庭院，左侧牢井通往地牢"
			"courtyard": locked = "列柱雕像庭院    ·    前方三拱长桥，东侧可上阳台与钟楼"
			"long_bridge": locked = "绝壁长桥    ·    穿过中门巨楼即可踏上中央石梯"
			"dungeon_cells": locked = "井底地牢    ·    深处有升梯，西墙缺口通往西渠"
			"cistern": locked = "西渠    ·    北侧升梯直达圆形中庭，南侧旧矿道可返回城门"
			"bell_walk", "bell_stairs": locked = "东廊    ·    穿过钟楼高台，沿石墙绕到王座石梯"
			"elevator_room": locked = "圆形中庭    ·    中央升梯直上云巅王座，左侧下行至白色方尖碑"
			"altar_room": locked = "封印祭坛    ·    前方拱门通往无名者前庭与三间魂匣封室"
			"choir": locked = "无名者前庭    ·    左起为灰烬、惊雷、长夜与重生密室"
			"throne_room":
				locked = "云巅王座殿    ·    身后升梯可返回圆形中庭"
				if _vigil_available() and "enc_dark_knight" in progression.castle_state.defeated_rooms:
					locked = "黄金内殿    ·    暗黑骑士已退。踏上阶梯，直面不死之王"
	hud.update_guides(guides, kinds, locked)
	if nearest != null:
		hud.update_interact_prompt(nearest, camera.unproject_position(nearest.marker_world_pos()), true, nearest_enemy != null)
	else:
		hud.update_interact_prompt(null, Vector2.ZERO, false, nearest_enemy != null)

func _defense_keys() -> void:
	if Input.is_action_just_pressed("dodge_left"):
		_on_dodge_pressed(EBTypes.DodgeSide.LEFT)
	elif Input.is_action_just_pressed("dodge_right"):
		_on_dodge_pressed(EBTypes.DodgeSide.RIGHT)
	if Input.is_action_just_pressed("shield_block"):
		_on_shield_hold(true)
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
		# The original gesture must reach its contact frame, even when
		# fast-forward was already held as the letterbox appeared.
		var fast := _finish and player_rig._pose == "withdraw" and hud.fast_forward_held()
		var speed := 3.5 if fast else 1.0
		if _finish:
			if player_rig._pose == "withdraw":
				player_rig.cutscene_speed = speed
			if _active_enemy_rig:
				_active_enemy_rig.cutscene_speed = speed
			cam_director.cutscene_speed = speed
			if fast:
				sfx.voice.stop()
		_execution_left -= dt * speed
		if _execution_hit > 0:
			_execution_hit -= dt
			if _execution_hit <= 0:
				_land_finisher()
		if _finish and _execution_hit <= 0.0 and _execution_left > 0.0:
			# Complete the real stroke first. The paired choreography is
			# presentation only; the combat engine is already in VICTORY.
			if player_rig._pose == "idle" and _execution_left > 0.15:
				player_rig.withdraw(_finish, _execution_left)
		if _execution_left <= 0.0:
			if combat.phase == EBTypes.CombatPhase.DEFEAT:
				_finish_duel_defeat()
			else:
				_finish_duel_victory(_pending_rewards)
		return

	_defense_keys()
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
		_active_enemy_rig.cutscene_speed = rate * combat.enemy_rate()
		# Sample the actual raised plate until the decision. A late release
		# frees the swing; releasing after contact cannot undo its recoil.
		if combat.phase == EBTypes.CombatPhase.ENEMY_ACTIVE and not combat.move_resolved:
			var guarding: bool = combat.is_blocking and combat.current_move.blockable and not combat.dodging_current_move()
			_active_enemy_rig.guard_target = player_rig.shield_contact() if guarding else Vector3.INF
		if player_rig._pose == "swing" and _active_enemy_rig._pose == "intercept":
			player_rig.guard_target = _active_enemy_rig.intercept_point()
		elif _pending_cut.get("source") == "slash" and _pending_cut.quality == EBTypes.HitQuality.FULL \
				and player_rig._pose in ["swing", "jump_finisher"] \
				and player_rig._pose_time < player_rig.contact_limit * 0.66 and _impact_delay > 0.0:
			# Track the chosen joint through the step, not during the final
			# extension. The wrist may already be at contact on a long frame.
			player_rig.aim_counter(_active_enemy_rig.hit_joint(_pending_cut.zone), _pending_cut.zone)
	player_rig.extend_dodge(combat.hold_dodge_extend(dt))
	combat.step(dt + (rate - 1.0) * minf(dt, combat.phase_timer / rate))
	if _arrival_beat >= 0 and (combat.phase != EBTypes.CombatPhase.NEUTRAL or not player_rig.entrance):
		_end_arrival()
	cam_director.duel_stage = combat.enemy_stage
	cam_director.break_focus = combat.phase == EBTypes.CombatPhase.BREAK_WINDOW
	player_rig.opening_kind = combat.break_kind if cam_director.break_focus else EBTypes.BreakKind.NONE
	player_rig.incoming_draw = 0.0
	if combat.phase == EBTypes.CombatPhase.ENEMY_WINDUP:
		player_rig.incoming_draw = 1.0 - combat.phase_timer / maxf(0.01, combat.current_move.windup)
		if player_rig._pose == "idle":
			player_rig.incoming_kind = combat.current_move.kind
	cam_director.airborne_focus = player_rig.airborne_focus()
	_process_combat_events()
	# Only the missed edge, stagger and airborne debris share the slowed
	# clock. Hands, next cut, actual hit reactions and input stay responsive.
	var focus := combat.focus_rate()
	if _active_enemy_rig and _active_enemy_rig._pose == "staggered":
		_active_enemy_rig.cutscene_speed = focus * combat.enemy_rate()
	elif _active_enemy_rig and not _in_execution:
		_active_enemy_rig.cutscene_speed = rate * combat.enemy_rate()
	vfx.motion_rate = lerpf(1.0, focus, 0.55)
	cam_director.rush_focus = (1.0 - focus) / (1.0 - EBCombatEngine.RUSH_RATE)
	sfx.rush_focus = cam_director.rush_focus
	hud.feedback.focus(cam_director.rush_focus)
	if combat.phase == EBTypes.CombatPhase.PHASE_TRANSITION and _interlude_length > 0:
		if _interlude_beat == -1 and combat.phase_timer <= _interlude_length:
			_start_regroup()
		var progress := 1.0 - combat.phase_timer / _interlude_length
		if _court.pending:
			_court.advance(progress)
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
	var joint := -1
	if _interlude_beat == -1 and _active_enemy_rig:
		var direction := player_rig.stroke_direction()
		joint = _ending_cut.get("zone", Zone.TORSO)
		_weapon_contact(_edge_contact(_ending_cut), _ending_cut, direction, 0.78, Color("#ffda87"))
		_ending_cut = {}
	else:
		sfx.play("impact", -7.0)
	_interlude_beat = 0
	sfx.voice.begin_scene(combat.enemy_stage, _interlude_length)
	cam_director.add_shake(0.55)
	var style := combat.active_cutscene_style
	player_rig.begin_interlude(style, _interlude_length)
	if _active_enemy_rig:
		_active_enemy_rig.begin_interlude("rally" if style == "god_king_arena" else style, _interlude_length)
		if joint >= 0:
			_active_enemy_rig.jolt(joint, 0.78)

func _direct_exchange(elapsed: float, fast: bool) -> void:
	var voice := sfx.voice
	voice.advance(elapsed, fast)
	cam_director.dialogue_focus = voice.focus
	player_rig.speech_accent = voice.accent if voice.answering else 0.0
	if _active_enemy_rig:
		_active_enemy_rig.speech_accent = 0.0 if voice.answering else voice.accent
	if _settings.subtitles:
		hud.set_dialogue(progression.slot_name if voice.answering else combat.enemy.name_zh, voice.caption)

func _on_interact_by_id(interact_id: String) -> void:
	for it in castle.interactables:
		if it.interact_id == interact_id:
			_on_interact(it)
			return

func _on_interact(it: EBInteractable) -> void:
	if not _can_explore() or not it.is_in_range(player.global_position):
		return
	var previous := progression.to_dict()
	match it.kind:
		EBInteractable.Kind.GOLD_BAG:
			var loot := progression.apply_loot(it.payload.gold, "")
			(progression.castle_state["picked_loot"] as Array).append(it.interact_id)
			if not _commit(previous):
				return
			campaign.collect(it)
			it.mark_consumed()
			hud.show_callout("+%d G" % loot.gold_gained, Color(1.0, 0.86, 0.36), 1.0)
		EBInteractable.Kind.POTION:
			progression.potions += int(it.payload.get("potions", 1))
			(progression.castle_state["picked_loot"] as Array).append(it.interact_id)
			if not _commit(previous):
				return
			campaign.collect(it)
			it.mark_consumed()
			hud.show_callout("生命药水 +1", Color(0.95, 0.42, 0.48), 1.0)
		EBInteractable.Kind.CHEST:
			var loot := progression.apply_loot(it.payload.gold, it.interact_id)
			(progression.castle_state["opened_chests"] as Array).append(it.interact_id)
			if not _commit(previous):
				return
			campaign.collect(it)
			it.mark_consumed()
			hud.show_callout("宝箱  " + hud.loot_text(loot), Color(1.0, 0.86, 0.36), 2.0)
		EBInteractable.Kind.PORTAL:
			progression.castle_state["current_room"] = String(it.payload["room"])
			if not _commit(previous):
				return
			campaign.travel(it)
			return
		EBInteractable.Kind.ALTAR:
			hud.show_altar(progression)
			return
		EBInteractable.Kind.ENEMY:
			_begin_duel(it)
			if _in_combat and _vigil_available():
				if it.interact_id == "enc_god_king":
					campaign.play_duel_scene("king_rise")
				elif it.interact_id == "enc_deep_zero_mech":
					campaign.play_duel_scene("mech_drop")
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
	_arrival_beat = -1
	hud.end_faceoff()
	player_rig.contact_limit = INF
	if _active_enemy_rig:
		_active_enemy_rig.contact_limit = INF
		_active_enemy_rig.cutscene_speed = 1.0
	cam_director.clear_contact()
	vfx.motion_rate = 1.0
	sfx.rush_focus = 0.0
	hud.feedback.clear()
	sfx.voice.clear_scene()
	cam_director.dialogue_focus = 0.0
	cam_director.airborne_focus = 0.0
	_pending_cut.clear()
	_buffered_cut.clear()
	_scratch_in_flight = false
	_defense_waiting = false
	_pressed_spot = 0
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
	input_router.duel = combat if in_duel else null
	_in_execution = false
	_execution_left = 0.0
	_execution_hit = 0.0
	_finishing_blow = ""
	_finish = null
	_defeat_saved = false
	_ending_cut = {}
	_pending_rewards = {}
	vfx.clear_effects()
	spell_fx.clear_effects()
	_cast_stroke.clear()
	_god_king_stage2_zoom = false
	cam_director.duel_stage = 1
	_clear_duel_controls(EBInputRouter.Mode.COMBAT if in_duel else EBInputRouter.Mode.EXPLORE)
	player.exploration_enabled = not in_duel
	_stop_movement()
	for point in castle.interactables:
		if point.kind == EBInteractable.Kind.ENEMY:
			point.visual_node.visible = not point.consumed and (not in_duel or point == _active_encounter)
	player_rig.duel_opponent_height = _active_enemy_rig.rig_height if in_duel and _active_enemy_rig else 0.0
	player_rig.opening_kind = EBTypes.BreakKind.NONE
	player_rig.incoming_draw = 0.0
	if not in_duel:
		_duel_role = null
		player_rig.duel_spacing = 0.0
	player_rig.play_pose("idle")
	if _active_enemy_rig != null:
		if in_duel:
			_active_enemy_rig.set_process(true)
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
	castle.refresh_vitality()
	_active_encounter = enc
	_active_enemy_rig = castle.enemy_rigs.get(enc.interact_id, null)
	combat.start_battle(progression.get_effective_stats(), enc.payload.enemy_def)
	_stage_duel(enc.global_position)

func _stage_duel(e_pos: Vector3) -> void:
	campaign.journey.clear()
	combat.parry_assist = _settings.parry_assist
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
	_ready_pair()
	var reach := _active_enemy_rig._weapon_length if _active_enemy_rig else 1.1
	cam_director.enter_duel(player.global_position, e_pos, enemy_h, reach, enemy_def)
	if _active_enemy_rig:
		cam_director.frame_fighters(combat, player_rig, _active_enemy_rig)
	cam_director.duel_stage = combat.enemy_stage
	hud.update_combat_status(combat, progression)
	# The name stays in the health strip; clear the central introduction
	# before the opponent starts the first windup.
	hud.show_callout("%s  Lv.%d" % [enemy_def["name_zh"], enemy_def["level"]], Color(1.0, 0.86, 0.45), 0.60)
	sfx.play_bgm("boss" if bool(enemy_def.get("is_boss", false)) else "battle")

func _ready_pair() -> void:
	_duel_role = Role.new(combat.enemy)
	combat.stage_arrival(_duel_role.duration + Role.SETTLE, _relay)
	player_rig.begin_arrival(_duel_role)
	if _active_enemy_rig:
		vfx.frame_duel(player.global_position, _active_enemy_rig.global_position)
		_active_enemy_rig.begin_arrival(_duel_role)
		_arrival_beat = 0
		_arrival_time = 0.0
		if cam_director.cinematic_camera:
			hud.begin_faceoff(combat.enemy)
			if _relay:
				hud._cutscene_caption.text = "机房深处    ·    第二战，伤势与盾防延续"
			elif _active_encounter and not progression.is_negative_bloodline():
				var line := campaign.faceoff(_active_encounter.interact_id, progression)
				if not line.is_empty():
					hud._cutscene_caption.text = line

func _skip_faceoff() -> void:
	if _arrival_beat >= 0 and _can_fight():
		_end_arrival()

func _end_arrival() -> void:
	if combat.phase == EBTypes.CombatPhase.NEUTRAL:
		combat._skip_arrival()
	if player_rig.entrance:
		player_rig.play_pose("idle")
	if _active_enemy_rig and _active_enemy_rig.entrance:
		_active_enemy_rig.play_pose("idle")
	sfx.voice.end_challenge()
	hud.end_faceoff()
	_arrival_beat = -1

func _present_arrival() -> void:
	var foe := _active_enemy_rig
	if not foe or not foe.entrance or not player_rig.entrance or combat.phase != EBTypes.CombatPhase.NEUTRAL:
		_end_arrival()
		return
	var t := foe._pose_time / _duel_role.duration
	var before := _arrival_time
	_arrival_time = t
	if hud.in_faceoff:
		hud.faceoff_progress(t)
	if before < 0.065 and t >= 0.065:
		sfx.voice.inhale()
	if before < 0.10 and t >= 0.10:
		sfx.play("step", -14.0, 0.02, 1.04 - 0.22 * foe.inertia)
	for late in [false, true]:
		var sign_id := _duel_role.taunt if late else _duel_role.greeting
		var prev := EBSkinnedRig.Arrival.sign_time(before, late)
		var u := EBSkinnedRig.Arrival.sign_time(t, late)
		if sign_id in [Role.Sign.CHEST, Role.Sign.DRUM]:
			if (prev < 0.27 and u >= 0.27) or (prev < 0.67 and u >= 0.67):
				sfx.play("impact" if _duel_role.giant() else "shield_block", -10, 0.025, 0.87)
				cam_director.add_shake(0.12, Vector2.DOWN)
		elif prev < 0.50 and u >= 0.50:
			if sign_id in [Role.Sign.QUAKE, Role.Sign.SCRAPE]:
				_floor_impact(foe)
			elif sign_id in [Role.Sign.TWIRL, Role.Sign.THROAT, Role.Sign.FLINCH, Role.Sign.PROD]:
				sfx.play("slash", -12.0, 0.025, 1.07)
			elif sign_id in [Role.Sign.WAKE, Role.Sign.LOCK, Role.Sign.VEIL, Role.Sign.BAR]:
				sfx.play("settle", -14.0, 0.03, 0.81)
	if _arrival_beat == 0 and t >= Role.PLANT:
		_arrival_beat = 1
		sfx.play("heavy_land" if _duel_role.giant() else "step_alt", -9.0, 0.02, 1.03 - 0.28 * foe.inertia)
		if _duel_role.giant():
			_scuff(foe, "LeftFoot", 0.45)
			cam_director.add_shake(0.26, Vector2.DOWN)
	if _arrival_beat == 1 and t >= Role.CHALLENGE:
		_arrival_beat = 2
		sfx.play_challenge(_duel_role)
		if _duel_role.opening == Role.Call.KNOCK:
			var edge := foe.get_blade_world_segment()
			var rim := Geometry3D.get_closest_point_to_segment(foe.shield_contact(0.18), edge[0], edge[1])
			vfx.spawn_sparks(rim, GOLD, 7, 3.1, 0.0, Vector2.DOWN, 0.36)
			vfx.update_batch()
		elif _duel_role.opening == Role.Call.PLANT:
			_scuff(foe, "RightFoot", 0.31)
		if _duel_role.giant():
			cam_director.add_shake(0.22, Vector2.UP)
	var at := 0.319 if _duel_role.giant() else 0.35
	if before < at and t >= at:
		sfx.voice.challenge()
	foe.speech_accent = sfx.voice.expression((t - at) * _duel_role.duration) if t >= at else \
		0.45 * sfx.voice.expression((t - 0.065) * _duel_role.duration, "inhale")
	if hud.in_faceoff and _settings.subtitles:
		hud.set_dialogue(combat.enemy.name_zh, sfx.voice.taunt if t >= at and t < 0.72 else "")
	if _arrival_beat == 2 and t >= Role.ANSWER:
		_arrival_beat = 3
		sfx.play("step", -13.0, 0.02, 0.94)
	if t >= 0.946:
		hud.end_faceoff()

func _scuff(foe: EBSkinnedRig, joint: String, force: float) -> void:
	var foot := foe._bone_local_xform(joint).origin
	foot.y = 0.02
	vfx.scuff(foe.to_global(foot), force)

func _on_foot_planted(_left: bool) -> void:
	if campaign and _can_explore() and player.is_on_floor() and player.move_speed_ratio > 0.06:
		sfx.play_step()

func _on_attack_step(weight: float) -> void:
	if _in_combat and not _combat_paused:
		sfx.play("step", -16.0 + 3.0 * weight, 0.02, 1.06 - 0.24 * weight)

func _on_player_landed(combo: int) -> void:
	if not _in_combat or _combat_paused:
		return
	var heavy := combo == EBTypes.ComboKind.ULTRA
	sfx.play("step_alt" if heavy else "step", -7.0 if heavy else -11.0, 0.02, 0.78 if heavy else 0.93)

func _on_practice_requested(options: Dictionary) -> void:
	var menu := hud.armory_menu
	if not OS.is_debug_build() or not _can_use_armory(true) or menu._active_tab != "codex":
		return
	var book := menu._codex
	if not book or not book.setup_panel or not book.setup_panel.is_visible_in_tree():
		return
	var session := PracticeDuel.new()
	session.configure(progression, book.selected, options)
	_enter_isolated(session, session.kit)
	_set_practice_speed(options.slow)
	hud.update_combat_status(combat, progression)

func _on_trial_requested() -> void:
	var menu := hud.armory_menu
	if not _can_use_armory(true) or menu._active_tab != "trial" or not menu._trial_page.is_visible_in_tree():
		return
	var duel := menu.trial_run.begin_duel()
	if not duel:
		return
	_trial = menu.trial_run
	hud.trial_round = _trial.round_number
	_enter_isolated(duel, _trial.kit)

func _enter_isolated(session: EBCombatEngine, kit: Dictionary) -> void:
	var site: Vector3 = castle.enemy_rigs.enc_entry_guard.global_position
	if _trial:
		_trial_ground = TrialGround.new()
		add_child(_trial_ground)
		_trial_ground.build(_trial.wins, _trial.stoked)
		site = TrialGround.CENTER + Vector3.FORWARD
	_regular_combat = combat
	_regular_speed = Engine.time_scale
	_return_position = player.global_position
	_return_rotation = player_rig.rotation.y
	hud.armory_menu.hide()
	combat = session
	player_rig.apply_player_loadout(kit)
	# Borrow only the floor position. No castle actor or reward hooks.
	_active_encounter = null
	_active_enemy_rig = EBSkinnedRig.new()
	_active_enemy_rig.apply_enemy_style(session.enemy)
	add_child(_active_enemy_rig)
	_active_enemy_rig.global_position = site
	player.global_position = site + Vector3.BACK * 2.70
	_stage_duel(site)
	# The arena may be several rooms away from the last exploration view.
	cam_director.snap_duel_entry()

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
	_pressed_spot = 0
	if not _can_fight() or combat.phase == EBTypes.CombatPhase.CLASH_QTE:
		return
	var sw := combat.classify_swipe(start_pos, end_pos)
	if not bool(sw["valid"]):
		return
	if _scratch_in_flight and combat.phase != EBTypes.CombatPhase.BREAK_WINDOW and not combat.can_parry(sw.angle):
		return
	if _active_enemy_rig:
		# Remember what the finger crossed, including a buffered return.
		# A recoiling fighter must not select a different joint on dequeue.
		sw.zone = Contact.swipe_zone(_active_enemy_rig, cam_director.camera, start_pos, end_pos)
	var evaded := combat.rush_pending()
	if _hit_stop_timer > 0.0 or _impact_frozen or evaded:
		# A mid-chain parry hasn't earned a counter. A frantic second swipe
		# mustn't replace the bind and its sound with a scratch hit.
		if combat.phase != EBTypes.CombatPhase.BREAK_WINDOW and not evaded:
			return
		# One follow-up can survive recoil. Never restart the current blade
		# before contact or burst through several damage events on unfreeze.
		_buffered_cut = sw
	else:
		_submit_swipe(sw)
	hud.feedback.stroke(start_pos, end_pos, _edge_tint(false))
	input_router.allow_counter_turns(evaded or combat.phase == EBTypes.CombatPhase.BREAK_WINDOW)

func _parry_contact() -> float:
	return EBSkinnedRig.SWEEP_BIND if combat.current_move.get("kind") == EBTypes.AttackKind.TITAN_SMASH else PARRY_CONTACT

func _submit_swipe(sw: Dictionary) -> void:
	var dir: int = int(sw["dir"])
	# A completed combo clears its history. Read the previous stroke first
	# so the last attack can still circle, reverse or switch planes.
	var previous := EBTypes.Dir8.NONE
	if combat.phase == EBTypes.CombatPhase.BREAK_WINDOW and not combat.combo_tracker.history.is_empty():
		previous = combat.combo_tracker.history.back()
	var zone: int = sw.get("zone", Zone.TORSO)
	var res: Dictionary = combat.submit_slash(dir, float(sw["angle"]), zone)
	input_router.cancel_shield_gesture()
	_scratch_in_flight = res.hit == EBTypes.HitQuality.SCRATCH
	var combo_kind: int = int(res.get("combo", Combo.NONE))
	if bool(res.get("parry", false)):
		if res.get("clash", false):
			# Retire the initiating drag immediately. A different finger may
			# tap anywhere, and the original release is not a free QTE tap.
			input_router.cancel_contacts()
		player_trail.begin_swing(STEEL, 0.92)
		player_rig.play_pose("parry", 0.34, dir)
		_schedule_impact(0.08 if res.clean and not res.get("clash", false) else 0.062, _parry_contact())
		return
	var combo := combo_kind != Combo.NONE
	var travel := player_rig.contact_delay(combo)
	var enchanted: bool = res.hit == EBTypes.HitQuality.FULL and combat.player_element_power > 0
	player_trail.begin_swing(_edge_tint(combo) if enchanted else STEEL, 1.26 if combo else 0.93)
	player_rig.begin_cut(dir, combo_kind, sw.angle, combat.player_element if enchanted else El.NONE, previous)
	if _active_enemy_rig and res.get("damage", 0) > 0:
		player_rig.aim_counter(_active_enemy_rig.hit_joint(zone), zone)
	if res.hit == EBTypes.HitQuality.FULL:
		# Reserve the beat during input, before another swipe can arrive
		# in this same physics tick. The event carries the actual hit data.
		# Keep the quick sword's established counter rhythm. Give the
		# slowest heads an extra beat to load before releasing the edge.
		var hold := 0.042 if not combo else 0.062 + 0.016 * (combo_kind - Combo.HUGE)
		var mass := player_rig.inertia
		_schedule_impact(hold + 0.021 * mass + 0.010 * smoothstep(0.40, 0.95, mass), travel)
	elif res.hit != EBTypes.HitQuality.MISSED and _hit_stop_timer <= 0.0:
		# A scrape or deflection has travel but no freeze or extra opening.
		_impact_delay = travel
		if res.hit == EBTypes.HitQuality.BLOCKED and _active_enemy_rig and \
				combat.phase == EBTypes.CombatPhase.NEUTRAL and combat.phase_timer > travel:
			_active_enemy_rig.play_pose("intercept", travel + 0.10, dir)
			player_rig.contact_limit = travel
	sfx.play_swing(travel, combo or player_rig.inertia > 0.72)
	if combo:
		sfx.play("grunt_attack", -13.0)

func _on_combat_press(pos: Vector2) -> void:
	# Test the joint the player saw at touch-down. Never make a finger
	# chase a recoiling shoulder during the few frames before lift.
	_pressed_spot = combat.stab_spot() if _can_fight() and hud.stab_contains(pos) else 0

func _on_combat_tap(_pos: Vector2) -> void:
	if _arrival_beat >= 0:
		_skip_faceoff()
	elif combat.phase == EBTypes.CombatPhase.CLASH_QTE:
		_on_clash_tapped()
	elif _pressed_spot != 0 and _pressed_spot == combat.stab_spot():
		_on_stab_tapped()
	_pressed_spot = 0

func _on_clash_tapped() -> void:
	if _can_fight() and combat.phase == EBTypes.CombatPhase.CLASH_QTE:
		combat.tap_clash()

func _on_dodge_pressed(side: int) -> void:
	if _can_fight(true) and combat.press_dodge(side):
		_buffered_cut.clear()
		input_router.allow_counter_turns(false)
		input_router.cancel_shield_gesture()
		_close_finished_rune()
		_defense_waiting = _hit_stop_timer > 0.0 or _impact_frozen
		if not _defense_waiting:
			_pose_dodge(side)

func _pose_dodge(side: int) -> void:
	var incoming := combat.phase in [EBTypes.CombatPhase.ENEMY_WINDUP, EBTypes.CombatPhase.ENEMY_ACTIVE]
	player_rig.begin_evade(side, combat.dodge_timer, combat.current_move if incoming else {})
	sfx.play("dodge")

func _on_dodge_released(side: int) -> void:
	if _duel_active() and side == combat.dodge_side:
		combat.release_dodge()

func _on_shield_hold(active: bool) -> void:
	if not _can_fight(true) or combat.phase == EBTypes.CombatPhase.CLASH_QTE:
		return
	if active:
		_buffered_cut.clear()
		input_router.allow_counter_turns(false)
	combat.set_block(active)
	_close_finished_rune()
	if combat.is_blocking:
		_defense_waiting = _hit_stop_timer > 0.0 or _impact_frozen
		if not _defense_waiting:
			player_rig.play_pose("block", 0.55)
	elif player_rig._pose == "block":
		# Drop guard immediately, but let recoil from a resolved hit finish.
		# A new slash or dodge can still replace it on the very next input.
		player_rig.play_pose("idle", 0.20)

func _on_super_clicked() -> void:
	if _can_fight(true) and combat.super_spent():
		hud.show_hit_result("本场必杀已用")
		return
	if _can_fight(true) and combat.activate_super():
		_buffered_cut.clear()
		input_router.allow_counter_turns(false)
		input_router.cancel_shield_gesture()
		_close_finished_rune()
		player_rig.play_pose("super_cast", 0.50)
		sfx.play("shield_rush", -7.0, 0.02, 1.08)
		sfx.play("super")
		cam_director.add_shake(0.65)
		if _active_enemy_rig != null:
			# Peak as the arm straightens. The stun and the player's next
			# input are both effective immediately.
			vfx.spawn_super_flash(player_rig.burst_target(), 0.07)

func _on_magic_clicked() -> void:
	if _can_fight() and combat.begin_magic_draw():
		_buffered_cut.clear()
		_release_defenses()
		input_router.set_mode(EBInputRouter.Mode.RUNE_DRAW)
		player_rig.play_pose("channel")
		if _active_enemy_rig:
			_active_enemy_rig.cutscene_speed = combat.enemy_rate()
		spell_fx.channel(player_rig)
		sfx.play("rune_gather", -11.0, 0.025)
		hud.open_rune_pad(combat.player_spells)

func _end_channel() -> void:
	spell_fx.cancel_channel()
	if _active_enemy_rig:
		_active_enemy_rig.cutscene_speed = combat.enemy_rate()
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
		player_rig.edge_element = combat.player_element if combat.player_element_power > 0 else El.NONE
		_active_enemy_rig.hold_opening()
		_schedule_impact(0.055, EBSkinnedRig.STAB_CONTACT)
		_project_stab()

func _project_stab() -> void:
	cam_director.stab_focus = combat.phase == EBTypes.CombatPhase.BREAK_WINDOW and (
		combat.stab_targets_left > 0 or _pending_cut.get("source") == "stab")
	var spot := combat.stab_spot()
	# Never show a blue button that cannot accept a tap. A second shoulder
	# becomes actionable only once the previous bind or thrust has released.
	if not spot or not _active_enemy_rig or _impact_frozen or _hit_stop_timer > 0.0:
		_pressed_spot = 0
		hud.hide_stab()
		return
	var target := _active_enemy_rig.stab_target(spot)
	var camera := cam_director.camera
	if not camera.is_position_in_frustum(target):
		_pressed_spot = 0
		hud.hide_stab()
		return
	if not hud.stab_visible():
		sfx.play("opening", -14.0, 0.0)
	hud.track_stab(camera.unproject_position(target), combat.opening_ratio())

func _on_scout_tapped() -> void:
	if not _can_explore():
		return
	castle.refresh_vitality()
	var e := _find_nearest_enemy_scout()
	if e != null:
		hud.show_scout_info(e.payload["enemy_def"], progression)

func _on_scout_gear(id: String) -> void:
	if _in_combat or not hud._scout_panel.visible or id.is_empty() or id != hud.scout_item:
		return
	hud._scout_panel.hide()
	hud.armory_menu.open_menu(progression, _settings)
	hud.armory_menu.preview_alternative(id, hud.scout_target)

func _on_inspect_opponent(id: String) -> void:
	if _in_combat or not hud._scout_panel.visible or id != hud._scout_id:
		return
	hud._scout_panel.hide()
	hud.armory_menu.open_menu(progression, _settings, "codex", id)

func _vigil_available() -> bool:
	return not progression.is_negative_bloodline() and not progression.names_restored

func _on_god_king_choice(join_him: bool) -> void:
	if not _in_combat or _combat_paused or _in_execution or combat.phase != EBTypes.CombatPhase.GOD_KING_CHOICE:
		return
	if join_him and not _regular_combat:
		# A vigil is not a kill. Commit the wound and promise before
		# releasing the modal; a failed save must leave both choices open.
		var previous := progression.to_dict()
		if _vigil_available():
			progression.pledged = true
			progression.king_met = true
		progression.current_hp = mini(combat.player_hp, progression.current_hp)
		if not _commit_battle(previous):
			hud.notify_player("誓约保存失败，请重试或继续决斗", true)
			sfx.play_ui("deny")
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
	var finisher := ""
	var clash_sounded := false
	for ev in combat.pop_events():
		var e_pos: Vector3 = _active_enemy_rig.global_position if _active_enemy_rig != null else player.global_position
		var e_h: float = _active_enemy_rig.rig_height if _active_enemy_rig != null else 2.1
		var mid_pos: Vector3 = player.global_position.lerp(e_pos, 0.55) + Vector3(0, 1.35, 0)
		var weight := float(combat.enemy.get("weight", 0.0))
		if _active_enemy_rig and is_finite(_active_enemy_rig.contact_limit) and ev.type in [
				"dodge_success", "block_success", "shield_broken", "shield_pierced", "enemy_element", "player_damaged"] \
				and ev.get("reason") != "dot" and not _active_enemy_rig.binding_blades():
			_active_enemy_rig.reach_contact()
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
					var next := combat.chain_index + 1
					_active_enemy_rig.begin_strike(m, combat.current_chain[next] if next < combat.current_chain.size() else {})
					_active_enemy_rig.aim_attack(Motion.attack_zone(m))
					_active_enemy_rig.contact_limit = _active_enemy_rig._impact_time()
					if _active_enemy_rig._pose in ["swing", "smash", "thrust"]:
						var el: int = m.get("element", combat.enemy.get("element", El.NONE))
						var ink: Color = EBGameHud.Glyph.COLORS[el] if el else Color("#ffad70")
						enemy_trail.begin_swing(ink, (0.95 if el else 0.71) + 0.13 * weight)
					sfx.play_attack(m.kind, weight, m.active * EBCombatEngine.IMPACT_FRACTION)
					if m.get("beat") == EBEnemyCatalog.Motion.Beat.FINISH or m.kind == EBTypes.AttackKind.KICK:
						sfx.voice.reaction(VoiceBeat.ATTACK)
			"parry_success":
				if not ev.starts_clash:
					_pending_cut = {"source": "parry", "clean": ev.clean}
					if _active_enemy_rig:
						var bind := _parry_contact()
						_active_enemy_rig.play_pose("deflected", 0.33 if bind > PARRY_CONTACT else 0.20, ev.dir)
						_active_enemy_rig.contact_limit = bind
				else:
					cam_director.add_shake(0.58)
					vfx.spawn_sparks(player_rig.clash_contact(), GOLD, 20, 8.2, 0.05, Vector2.ZERO, 0.86)
					Input.vibrate_handheld(38)
					hud.show_callout("招架", GOLD, 0.55)
			"dodge_success":
				var label := "闪避" if ev.consecutive == 1 else "%d 连闪" % ev.consecutive
				hud.show_callout(label, Color(0.55, 0.92, 1.0), 0.48)
				if ev.kind == EBTypes.AttackKind.TITAN_SMASH and _active_enemy_rig:
					# Stay low until the sweep has passed. Only a descending
					# head reaches the floor. Neither adds invulnerability.
					_slam_pending = ev.dir == EBTypes.Dir8.DOWN
					var landing := EBSkinnedRig.SLAM_LANDING if _slam_pending else 2.02
					var travel := _active_enemy_rig._impact_time() * (landing - 1.0)
					player_rig.extend_dodge(maxf(0.0, travel + 0.14 - combat.dodge_timer))
					if _slam_pending:
						cam_director.follow_missed_smash()
			"block_success":
				var force := EBEnemyCatalog.Motion.impact_force(combat.current_move, weight)
				var axis := Vector2.from_angle(EBTypes.dir_to_angle(ev.dir))
				sfx.play_guard(force, player_rig.plate_size(), player_rig._shield_key == "round_wood_iron_bound_shield")
				player_rig.receive_blow(ev.dir, force, true)
				# The following enemy_element event owns this same shield
				# impact. Stacking a white burst washes out its colour.
				if ev.get("element", El.NONE) == El.NONE:
					vfx.spawn_sparks(player_rig.shield_contact(), Color("#e7eeff"), 16, 6.4, 0, axis, 0.53 + 0.25 * force)
				cam_director.strike_kick(0.35 + 0.33 * force, axis)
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
					# This block still absorbed the blow. A pierced shield
					# instead gets the normal direct-hit reaction below.
					player_rig.play_pose("guard_break", 0.43, ev.dir)
					cam_director.add_shake(0.78)
				vfx.spawn_sparks(player_rig.shield_contact(), Color(1.0, 0.25, 0.18), 20, 6.8, 0, Vector2.ZERO, 0.83)
				hud.show_callout("盾牌破碎" if broken else "防御被击穿", Color(1.0, 0.40, 0.31), 1.0)
			"shield_cracked_refuse":
				hud.show_hit_result("盾已破，无法格挡")
			"overextended":
				if _active_enemy_rig:
					_active_enemy_rig.begin_stagger(EBTypes.BreakKind.DODGE, ev.duration)
			"break_ended":
				input_router.allow_counter_turns(false)
			"enemy_broken":
				if ev.break_kind in [EBTypes.BreakKind.DODGE, EBTypes.BreakKind.BLOCK, EBTypes.BreakKind.PARRY]:
					cam_director.open_counter()
				if ev.break_kind == EBTypes.BreakKind.PARRY and _pending_cut.get("source") == "parry":
					# The impact cues and vocal belong to the actual bind.
					continue
				if ev.break_kind == EBTypes.BreakKind.STAB and _pending_cut.get("source") == "stab":
					# Preserve the tapped joint until the thrust arrives.
					continue
				if ev.break_kind == EBTypes.BreakKind.SHOCK:
					# Let the spell land first. The vulnerable pose takes over
					# after recoil, without replacing the damage callout.
					continue
				if _active_enemy_rig:
					_active_enemy_rig.begin_stagger(ev.break_kind, float(ev.duration))
				if ev.get("rush", 0):
					sfx.play_dodge_break(ev.rush)
					hud.show_callout("%d 连闪  ·  破防" % ev.rush, STEEL, 0.91)
					continue
				sfx.voice.reaction(VoiceBeat.HURT)
				var lbl := "破防"
				match int(ev["break_kind"]):
					EBTypes.BreakKind.PARRY: lbl = "招架破防"
					EBTypes.BreakKind.DODGE: lbl = "闪避破防"
					EBTypes.BreakKind.BLOCK: lbl = "格挡破防"
					EBTypes.BreakKind.CLASH: lbl = "拼刀破防"
					EBTypes.BreakKind.SUPER: lbl = "必杀眩晕"
					EBTypes.BreakKind.STAB: lbl = "突刺破防"
				hud.show_callout(lbl, Color(1.0, 0.88, 0.36), 0.8)
			"clash_started":
				_pending_cut = {}
				cam_director.set_clash_zoom(true)
				cam_director.add_shake(0.32)
				Input.vibrate_handheld(28)
				player_rig.play_pose("clash", EBCombatEngine.CLASH_DURATION)
				if _active_enemy_rig != null:
					_active_enemy_rig.play_pose("clash", EBCombatEngine.CLASH_DURATION)
				sfx.play("clash")
				hud.show_callout("连点拼刀！", GOLD, 0.85)
				clash_sounded = true
			"clash_tap":
				var fraction := float(ev.taps) / float(ev.needed)
				player_rig.push_bind(fraction)
				if _active_enemy_rig:
					_active_enemy_rig.push_bind(fraction)
				cam_director.add_shake(0.14)
				Input.vibrate_handheld(16)
				if not clash_sounded:
					sfx.play("clash_tap", -6.0, 0.07)
					vfx.spawn_sparks(player_rig.clash_contact(), GOLD, 12, 6.0, 0.0, Vector2.ZERO, 0.36)
					clash_sounded = true
			"clash_won":
				if player_rig._pose == "clash":
					player_rig.play_pose("push_off", 0.29)
				cam_director.add_shake(0.58)
				Input.vibrate_handheld(42)
				if not clash_sounded:
					sfx.play_parry(true)
					vfx.spawn_sparks(player_rig.clash_contact(), GOLD, 20, 8.2, 0.05, Vector2.ZERO, 0.88)
					clash_sounded = true
			"player_strike":
				var q: int = int(ev["quality"])
				# The finisher owns the single contact on a lethal blow.
				if ev.enemy_hp <= 0:
					_ending_cut = ev
					continue
				if combat.phase in [EBTypes.CombatPhase.PHASE_TRANSITION, EBTypes.CombatPhase.GOD_KING_CHOICE]:
					_ending_cut = ev
					continue
				if ev.source == "stab":
					sfx.play("stab")
					ev.point = _active_enemy_rig.stab_target(ev.weak_point) if _active_enemy_rig else mid_pos
					_pending_cut = ev
				elif q in [EBTypes.HitQuality.FULL, EBTypes.HitQuality.SCRATCH]:
					ev.direction = player_rig.stroke_direction()
					_pending_cut = ev
			"player_hit_blocked":
				_pending_cut = {"source": "blocked"}
			"player_hit_missed":
				hud.show_hit_result("落空")
			"enemy_element":
				_enemy_element(ev)
			"player_damaged":
				if ev.reason == "dot":
					if ev.hp > 0:
						vfx.spawn_sparks(player_rig.spell_target(), EBGameHud.Glyph.COLORS[ev.element],
							6, 2.4, 0.0, Vector2.ZERO, 0.0, ev.element)
					continue
				if ev.reason == "elemental_bleed":
					# Successful block: keep its recoil instead of replacing it
					# with a full hit reaction, even when some damage got through.
					sfx.play("guard_bleed", -6.0)
					Input.vibrate_handheld(20)
					continue
				_take_blow(ev, weight)
			"magic_draw_interrupted":
				_close_finished_rune()
				hud.show_callout("施法被打断！", Color(1.0, 0.38, 0.32), 1.0)
			"enemy_damaged":
				if ev.source == "dot":
					spell_fx.damage_tick(_active_enemy_rig, ev.element)
			"spell_cast":
				_show_spell(ev)
			"god_king_refused":
				# A long step may already include the end of the refusal.
				if combat.phase != EBTypes.CombatPhase.PHASE_TRANSITION:
					continue
				_interlude_length = combat.phase_timer
				_interlude_beat = 0
				player_rig.begin_interlude("rally", combat.phase_timer)
				if _active_enemy_rig:
					_active_enemy_rig.begin_interlude("rally", combat.phase_timer)
				cam_director.enter_mid_battle_cutscene(e_pos, e_h, "rally", combat.phase_timer)
				hud.set_cutscene_active(true, "凡人的血誓，今日终结你的不朽！" if _vigil_available() else "拔剑吧。")
				sfx.voice.story_line("defy")
				sfx.play("equip", -6.0)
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
					if _active_encounter and combat.enemy.get("is_god_king", false):
						_court.begin()
				var talking: bool = sfx.voice.has_dialogue(stage_n) and _settings.subtitles
				hud.set_cutscene_active(true, "" if talking else "%s    ·    阶段 %d" % [combat.enemy.name_zh, stage_n])
			"cutscene_ended":
				_court.advance(1.0)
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
				if campaign.film and campaign._duel_scene:
					campaign.skip()
				_clear_duel_controls(EBInputRouter.Mode.MENU)
				if _active_enemy_rig != null:
					_active_enemy_rig.play_pose("phase_kneel", 99.0)
				cam_director.enter_mid_battle_cutscene(e_pos, e_h, "kneel")
				sfx.voice.story_line("offer")
				hud.show_god_king_choice(progression.pledged, _vigil_available())
			"god_king_joined":
				_end_combat_to_explore()
				if _vigil_available():
					campaign.play("pledge")
				return
			"battle_victory":
				# Damage can end the fight before its spell/strike event is
				# emitted. Consume that feedback first; death owns the last pose.
				victory = ev["rewards"]
				finisher = ev.source
			"battle_defeat":
				_begin_defeat()
				return

	if not victory.is_empty():
		_begin_execution_and_victory(victory, finisher)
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
		var vulnerable := combat.phase == EBTypes.CombatPhase.BREAK_WINDOW
		if combat.phase == EBTypes.CombatPhase.ENEMY_RECOVERY and _active_enemy_rig._pose == "staggered":
			# A missed rush coasts through its own recovery. The next move
			# replaces this pose even if the player ignores the circle.
			return
		if not vulnerable and _active_enemy_rig._pose == "staggered":
			_active_enemy_rig.play_pose("idle")
		elif vulnerable and _active_enemy_rig._pose == "idle":
			var span: float = EBCombatEngine.BREAK_DURATIONS.get(combat.break_kind, 0.0)
			_active_enemy_rig.begin_stagger(combat.break_kind, combat.phase_timer, maxf(0.0, span - combat.phase_timer))

func _begin_execution_and_victory(rewards: Dictionary, source: String) -> void:
	if not _duel_active():
		return
	_in_execution = true
	var weight := float(combat.enemy.get("weight", 0.0))
	_pending_rewards = rewards
	_clear_duel_controls(EBInputRouter.Mode.MENU)
	var e_pos: Vector3 = _active_enemy_rig.global_position if _active_enemy_rig != null else player.global_position
	var e_h: float = _active_enemy_rig.rig_height if _active_enemy_rig != null else 2.1
	hud.set_cutscene_active(true, "终结一击" if source in ["slash", "stab"] else "战斗胜利")
	_closing_time = 0.0
	_finishing_blow = source
	# Keep the player's actual killing stroke: angle, reach, combo and
	# target. A spell kill should never manufacture another sword attack.
	var direction := Vector2.ZERO
	if source == "slash" and player_rig._pose in ["swing", "jump_finisher"]:
		direction = player_rig.stroke_direction()
		player_trail.emitting = true
		player_rig.cutscene_speed = 0.52 - weight * 0.12
		player_rig.contact_limit = player_rig.contact_delay(player_rig._pose == "jump_finisher")
	elif source == "stab" and player_rig._pose == "exec_stab":
		sfx.play("stab")
		player_rig.cutscene_speed = 0.52
		player_rig.contact_limit = EBSkinnedRig.STAB_CONTACT
	elif source == "spell":
		player_rig.play_pose("cast", 0.54)
	else:
		# Poison can finish the duel during a block, a dodge or a cast.
		# The lethal tick already emitted its last pulse.
		player_rig.play_pose("idle")
		source = "" # No physical stroke to replay, even for a scripted victory.
	_execution_hit = SpellVfx.CONTACT
	if is_finite(player_rig.contact_limit):
		_execution_hit = maxf(0.01, (player_rig.contact_limit - player_rig._pose_time) / player_rig.cutscene_speed)
	_finish = Finish.new(source, direction, player_rig.inertia, player_rig._combo_kind, weight, _execution_hit, _duel_role)
	if _active_enemy_rig and _active_enemy_rig._pose in ["stepback", "charge"]:
		_finish.retreat = maxf(0.0, -_active_enemy_rig._cur_pivot_offset.z)
	_execution_left = _finish.duration
	cam_director.enter_execution_camera(e_pos, e_h, _finish)
	if _active_enemy_rig != null:
		_active_enemy_rig.fall_after_hit(_finish)

func _begin_defeat() -> void:
	_in_execution = true
	_clear_duel_controls(EBInputRouter.Mode.MENU)
	_execution_left = 1.26 + 0.29 * float(combat.enemy.get("weight", 0.0))
	_execution_hit = _execution_left * 0.61
	hud.set_cutscene_active(true, "战败", false)
	cam_director.enter_defeat_camera(_execution_left)
	player_rig.play_pose("collapse", _execution_left, combat.current_move.get("dir", EBTypes.Dir8.DOWN))
	if _active_enemy_rig and _active_enemy_rig._pose == "clash":
		_active_enemy_rig.play_pose("idle")
	# A lethal hit is final even if the window closes during the fall.
	if not _regular_combat:
		_defeat_saved = _save_defeat()

func _land_finisher() -> void:
	if combat.phase == EBTypes.CombatPhase.DEFEAT:
		sfx.play("heavy_land", -8.0)
		sfx.play("settle", -13.0)
		cam_director.add_shake(0.33, Vector2.DOWN)
		return
	player_rig.reach_contact(true)
	if _active_enemy_rig:
		_active_enemy_rig.reach_contact(true)
	if _finish.style == Finish.Style.CAST:
		sfx.play("spell_impact", -6.0)
		cam_director.add_shake(_finish.force)
	elif _finish.style != Finish.Style.FADE:
		var target := _edge_contact(_ending_cut) if _active_enemy_rig else player.global_position + Vector3.UP
		if _finish.style == Finish.Style.THRUST:
			target = player_rig.to_global(player_rig._stab_point)
		cam_director.strike_kick(_finish.force, _finish.axis)
		_weapon_contact(target, _ending_cut, _finish.axis, _finish.force, GOLD)
		player_rig.bite(_finish.force)
		# Let the low reflection hang under the victim's fall. No second
		# sword transient, and no physical contact on a spell or poison kill.
		sfx.play("finish", -11.0, 0.02, 1.06 - 0.22 * _finish.mass)
		if _active_enemy_rig:
			_active_enemy_rig.jolt(_ending_cut.get("zone", Zone.TORSO), _finish.force)
			if _execution_left > 0.0:
				_press_blow(_active_enemy_rig, _finish.axis, _finish.force, 0.064 + 0.032 * _finish.force)
		Input.vibrate_handheld(roundi(42 + 26 * _finish.force))
	sfx.voice.reaction(VoiceBeat.HURT)

func _present_closing(dt: float) -> void:
	var foe := _active_enemy_rig
	var t := _finish.phase(foe._pose_time)
	var before := _closing_time
	_closing_time = t
	var at := _duel_role.answer_hit
	var time := _finish.answer_time(t)
	var fast := cam_director.cutscene_speed > 1.0
	var strain := (t - _duel_role.accent) * _duel_role.closing
	foe.speech_accent = sfx.voice.expression(time, "fall") if time >= 0 else sfx.voice.expression(strain, "resist")
	var sweeping := _finish.physical() and _duel_role.reply not in [Role.Reply.BARGE, Role.Reply.POINT]
	if player_rig._pose != "withdraw":
		_sample_blade(player_rig, player_trail, dt)
	else:
		if sweeping and time >= -0.22 and time <= 0.23:
			if not player_trail.emitting:
				player_trail.begin_swing(GOLD, 1.0)
			var blade := player_rig.get_blade_world_segment()
			player_trail.push_segment(blade[0], blade[1], true)
		else:
			player_trail.emitting = false
		player_trail.update_ribbon(dt)
	if fast:
		return
	if before < _duel_role.accent and t >= _duel_role.accent:
		sfx.play_last_support(_duel_role)
		sfx.voice.reaction(VoiceBeat.RESIST)
		if _duel_role.kneels():
			_scuff(foe, "LeftLeg" if _duel_role.lean > 0 else "RightLeg", 0.28 + 0.29 * _finish.mass)
		if _duel_role.giant():
			cam_director.add_shake(0.16, Vector2.DOWN)
	if _finish.physical() and _finish.answer_time(before) < -0.22 and time >= -0.22:
		sfx.play("heavy_slash" if sweeping else ("shield_rush" if _duel_role.reply == Role.Reply.BARGE else "stab"), -9.0)
	if before < at and t >= at:
		if _finish.physical():
			_land_answer()
		sfx.voice.reaction(VoiceBeat.FALL)
	for left: bool in foe.loose_gear:
		var prop := foe.loose_gear[left]
		var landing := prop._flight - EBSkinnedRig.GearFall.since_release(_finish, t, left)
		if landing <= 0 and landing + (t - before) * _duel_role.closing > 0:
			sfx.play("shield_block" if prop._shield else "settle", -11.0, 0.02, 1.08 - 0.32 * foe.inertia)
	if before < _finish.floor_beat() and t >= _finish.floor_beat():
		sfx.play("heavy_land", -10.5 + 4.0 * _finish.mass, 0.02, 1.12 - 0.33 * _finish.mass)
		_scuff(foe, "Spine02", 0.41 + 0.59 * _finish.mass)
		cam_director.add_shake(0.085 + 0.24 * _finish.mass, Vector2.DOWN)
	if before < 0.94 and t >= 0.94 and not _regular_combat:
		sfx.play("victory", -8.0)

func _land_answer() -> void:
	# A visual contact during VICTORY. Never call submit_slash, award a
	# second kill, apply an enchantment or re-enter a playable break.
	var meet := _finish.target()
	var reply := _duel_role.reply
	var direction := Vector2(_duel_role.lean, 0.34)
	if reply == Role.Reply.BARGE:
		meet = player_rig.shield_contact(0.0)
		sfx.play_guard(0.85, player_rig.plate_size(), player_rig._shield_key == "round_wood_iron_bound_shield")
	else:
		var edge := player_rig.get_blade_world_segment()
		meet = Geometry3D.get_closest_point_to_segment(meet, edge[0], edge[1])
		if reply == Role.Reply.BIND:
			sfx.play_parry(true)
	if reply in [Role.Reply.HIGH, Role.Reply.PLUNGE]:
		direction = Vector2.DOWN
	elif reply in [Role.Reply.RISE, Role.Reply.HOOK]:
		direction = Vector2.UP
	if reply in [Role.Reply.BIND, Role.Reply.BARGE]:
		vfx.spawn_sparks(meet, STEEL if reply == Role.Reply.BIND else GOLD, 16, 7.2, 0.0, direction, 0.85)
		vfx.update_batch()
	else:
		var hit := {"zone": _finish.answer_zone(), "source": "stab" if reply == Role.Reply.POINT else "slash"}
		_weapon_contact(meet, hit, direction, 0.83, GOLD)
	var force := 0.72 + 0.19 * _finish.mass
	cam_director.strike_kick(force, direction)
	_press_blow(_active_enemy_rig, direction, force, 0.049 + 0.026 * _finish.mass)
	Input.vibrate_handheld(roundi(27 + 21 * force))

func _finish_duel_victory(rewards: Dictionary) -> void:
	if not _in_combat or not _in_execution or _combat_paused:
		return
	if _regular_combat:
		if _trial:
			_end_combat_to_explore()
		else:
			_practice_finished("试战胜利")
		return
	# The machine and the name-carver are a single encounter. No
	# interim receipt, save, recharge, reroll or heal at the hand-off.
	if combat.enemy.has("follow_up_enemy") and _active_encounter and not _relay:
		var next := EBEnemyCatalog.build_enemy(combat.enemy.follow_up_enemy, progression.bloodline,
			progression.god_king_kills, progression.level)
		next.gold_reward += rewards.base_gold
		next.xp_reward += rewards.base_xp
		_relay = true
		combat.transition_follow_up_enemy(next)
		_active_enemy_rig.play_pose("idle")
		_active_enemy_rig.apply_enemy_style(next)
		_stage_duel(_active_encounter.global_position)
		cam_director.snap_duel_entry()
		campaign.play_duel_scene("mech_eject")
		return
	var previous := progression.to_dict()
	progression.current_hp = combat.player_hp
	var was_all_seals := progression.all_deathless_defeated()
	rewards = progression.claim_seal(combat.enemy, rewards)
	var opened_fourth := not was_all_seals and progression.all_deathless_defeated()
	var released := _relay and bool(combat.enemy.get("is_true_final_boss", false))
	var site := _active_encounter.interact_id if _active_encounter else ""
	var first_reply := site == "enc_dark_knight" and _vigil_available() and not progression.gatekeeper_known
	if first_reply:
		progression.gatekeeper_known = true
	if opened_fourth:
		progression.vault_opened = true
	if released:
		progression.mech_seen = true
		progression.names_restored = true
	var receipt := progression.apply_battle_rewards(rewards, _active_encounter.interact_id if _active_encounter else "")
	var gate_id := ""
	if _active_encounter != null:
		(progression.castle_state["defeated_rooms"] as Array).append(_active_encounter.interact_id)
		gate_id = _active_encounter.payload.get("unlocks_gate", "")
		if not gate_id.is_empty():
			(progression.castle_state["defeated_rooms"] as Array).append(gate_id)

	var new_cycle: bool = combat.enemy.get("is_god_king", false)
	_earned = Chronicle.record(progression.journal, progression, combat.stats, true)
	if new_cycle:
		if not progression.is_negative_bloodline():
			progression.king_met = true
		progression.advance_bloodline(true)
	if not _commit_battle(previous):
		hud._save_panel.show()
		return
	if not gate_id.is_empty():
		castle.open_gate(gate_id, false)
		sfx.play("gate", -9.0, 0.02)
	if _active_encounter:
		_active_encounter.mark_consumed()
		castle.sync_locks()
	_end_combat_to_explore()
	if new_cycle:
		castle.build_castle(progression)
		_restore_checkpoint()
	else:
		castle.refresh_vitality()
	hud.show_victory_summary(rewards, receipt, progression, new_cycle, combat.stats)
	if released:
		hud._victory_title.text = "重生密室终结   ·   终章？"
		campaign.play("release")
	elif new_cycle and progression.is_negative_bloodline():
		hud._victory_title.text = "已至负十轮   ·   暗黑装备解锁" if progression.bloodline == EBProgression.MIN_BLOODLINE \
			else "不死之王退场   ·   第 %d 轮回" % progression.bloodline
	elif new_cycle:
		if not progression.names_restored:
			hud._victory_title.text = "弑王成功   ·   黄金王座的秘密"
			campaign.play("crown")
	elif combat.enemy.get("is_dark_knight", false):
		hud._victory_title.text = "王座内殿已开"
		if first_reply:
			hud._victory_title.text += "   ·   血脉终将迎战"
			campaign.play("gatekeeper")
	elif combat.enemy.has("deathless_key"):
		hud._victory_title.text = "魂匣解封   ·   " + combat.enemy.name_zh
		if opened_fourth:
			hud._victory_title.text = "三印尽破   ·   重生密室开启"
			campaign.play("vault_open")
	elif site in ["enc_bell_high", "enc_cistern"]:
		hud._victory_title.text = "获得远古铭铁   ·   " + ("东廊钟楼" if site == "enc_bell_high" else "西渠蓄水厅")
	_announce(_earned)

func _save_defeat() -> bool:
	var previous := progression.to_dict()
	_earned = Chronicle.record(progression.journal, progression, combat.stats, false)
	if combat.enemy.get("is_god_king", false) and not progression.is_negative_bloodline():
		progression.king_met = true
		progression.advance_bloodline(false)
	else:
		if _active_encounter and _active_encounter.interact_id == "enc_deep_zero_mech":
			progression.mech_seen = true
		progression.current_hp = progression.get_max_hp()
	return _commit_battle(previous)

func _commit_battle(previous: Dictionary) -> bool:
	if save_manager.save_slot(_active_slot, progression):
		return true
	progression.from_dict(previous)
	_earned.clear()
	return false

func _on_save_result(retry: bool) -> void:
	if not hud._save_panel.visible or not _in_execution or _regular_combat:
		return
	hud._save_panel.hide()
	if not retry:
		_end_combat_to_explore()
		hud.notify_player("已放弃本场结果，保留开战前的进度")
	elif combat.phase == EBTypes.CombatPhase.DEFEAT:
		_finish_duel_defeat()
	else:
		_finish_duel_victory(_pending_rewards)

func _finish_duel_defeat() -> void:
	if _regular_combat:
		if _trial:
			_end_combat_to_explore()
		else:
			_practice_finished("试战落败")
		return
	if not _defeat_saved and not _save_defeat():
		hud._save_panel.show()
		return
	_end_combat_to_explore()
	if combat.enemy.get("is_god_king", false):
		castle.build_castle(progression)
		_restore_checkpoint()
		if _vigil_available():
			campaign.play("return")
		else:
			var message := "负轮回仍在继续   ·   击败不死之王才能深入" if progression.is_negative_bloodline() \
				else "陨落于王座前 · 第 %d 轮回开启" % progression.bloodline
			hud.show_callout(message, Color(0.95, 0.45, 0.38), 3.5)
	else:
		hud.show_callout("战败退回 · 重整装备后再战", Color(0.95, 0.45, 0.38), 2.5)
	_announce(_earned)

func _restore_set() -> bool:
	var changed := _court.active or _relay
	_court.restore()
	if _relay:
		_relay = false
		_active_enemy_rig.play_pose("idle")
		_active_enemy_rig.apply_enemy_style(_active_encounter.payload.enemy_def)
	return changed

func _end_combat_to_explore() -> void:
	if campaign and campaign.film and campaign._duel_scene:
		campaign.skip()
	var relocated := _restore_set()
	_reset_duel_state(false)
	if _regular_combat:
		if _trial:
			if not _trial.settle(combat):
				_trial.forfeit(combat)
			hud.trial_round = 0
			_trial_ground.hide()
			_trial_ground.queue_free()
			_trial_ground = null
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
		if _trial:
			hud.armory_menu.refresh(progression, _settings)
			_trial = null
	_active_encounter = null
	_active_enemy_rig = null
	cam_director.return_to_explore()
	if relocated:
		cam_director.attach_player(player)
	hud.update_explore_status(progression)
	sfx.play_bgm("explore")

func _on_overlay_changed() -> void:
	if _in_combat or (campaign and campaign.busy()):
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
	hud.set_combat_pause_visible(paused, _settings, _loss_pending())
	if paused:
		_pressed_spot = 0
		_buffered_cut.clear()
		input_router.set_mode(EBInputRouter.Mode.MENU)

func _on_menu_toggled() -> void:
	if campaign.busy():
		campaign.skip()
	elif hud._altar.visible:
		hud._altar.hide()
	elif _combat_paused:
		_on_combat_resume()
	elif hud.is_dialog_open():
		return
	elif _in_combat:
		if combat.phase != EBTypes.CombatPhase.GOD_KING_CHOICE:
			_set_combat_paused(true)
	elif hud.armory_menu.visible:
		_on_armory_closed()
	else:
		sfx.play_ui("open")
		hud.armory_menu.open_menu(progression, _settings, "character")

func _on_armory_closed() -> void:
	if not _slot_error.is_empty():
		_warn_locked_slot()
		return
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
	if _in_combat and _combat_paused and not _loss_pending():
		_end_combat_to_explore()
		if not hud.armory_menu.visible:
			hud.show_callout("已撤退回城堡 · 可整备装备后再战", Color(0.75, 0.90, 1.0), 1.6)

func _on_combat_setting_toggled(key: String) -> void:
	if not _combat_paused or _trial:
		return
	if _regular_combat and key == "practice_speed":
		_set_practice_speed(hud.practice_rate == 1.0)
	elif not _regular_combat and key in ["muted", "invert_y"]:
		_apply_setting(key, not bool(_settings.get(key, false)))
	else:
		return
	hud.set_combat_pause_visible(_combat_paused, _settings, _loss_pending())

func _on_setting_changed(key: String, value: Variant) -> void:
	if _can_use_armory() and EBProgression.SETTINGS.has(key):
		var old := progression.preferences.duplicate()
		_apply_setting(key, value)
		if not save_manager.save_slot(_active_slot, progression):
			progression.preferences = old
			_restore_preferences()
			hud.armory_menu.refresh(progression, _settings)
			hud.notify_player("保存失败，已恢复原设置", true)

func _apply_setting(key: String, value: Variant) -> void:
	_settings[key] = clampi(int(value), 0, 100) if key in ["music", "effects", "voice"] else bool(value)
	progression.preferences[key] = _settings[key]
	if key == "large_dodge":
		hud.set_large_dodge(_settings.large_dodge)
	if key == "camera_shake":
		cam_director.shake_enabled = _settings.camera_shake
	if key == "cinematic_camera":
		cam_director.cinematic_camera = _settings.cinematic_camera
	if key == "blood":
		vfx.blood_enabled = _settings.blood
	if key in ["music", "effects", "voice"]:
		sfx.set_levels(_settings.music, _settings.effects, _settings.voice)
	if key == "muted":
		sfx.muted = _settings.muted
		if not sfx.muted:
			var boss := _in_combat and bool(combat.enemy.get("is_boss", false))
			sfx.play_bgm(("boss" if boss else "battle") if _in_combat else "explore")

func _loss_pending() -> bool:
	return _in_combat and ((_trial != null and _in_execution) or (not _regular_combat and combat.phase == EBTypes.CombatPhase.DEFEAT))

func _on_restart_battle() -> void:
	if _in_combat and _combat_paused and not _trial and not _loss_pending():
		var relocated := _restore_set()
		combat.restart_battle()
		if relocated:
			_stage_duel(_active_encounter.global_position)
			cam_director.snap_duel_entry()
			return
		_reset_duel_state(true)
		_ready_pair()
		cam_director.return_to_duel()
		cam_director.duel_stage = combat.enemy_stage
		cam_director.snap_duel_entry()
		hud.update_combat_status(combat, progression)
		hud.show_callout("已重开本场决斗", Color(0.75, 0.90, 1.0), 0.60)

func _on_equip_item(item_id: String) -> void:
	if not _can_use_armory():
		return # Strictly forbidden mid-battle!
	var previous := progression.to_dict()
	if progression.equip_item(item_id) and _commit(previous):
		player_rig.apply_player_loadout(progression.equipped)
		sfx.play_ui("equip")
		hud.armory_menu.refresh(progression, _settings)
		hud.update_explore_status(progression)
	else:
		sfx.play_ui("deny")

func _on_sell_item(item_id: String) -> void:
	if not _can_use_armory():
		return
	var previous := progression.to_dict()
	if progression.sell_item(item_id) and _commit(previous):
		sfx.play_ui("sell")
		hud.armory_menu.refresh(progression, _settings)
		hud.update_explore_status(progression)
	else:
		sfx.play_ui("deny")

func _on_buy_item(item_id: String, auto_equip: bool = true) -> void:
	if not _can_use_armory():
		return # Strictly forbidden mid-battle!
	var previous := progression.to_dict()
	if progression.buy_item(item_id):
		var equipped := auto_equip and progression.equip_item(item_id)
		if not _commit(previous):
			sfx.play_ui("deny")
			return
		if equipped:
			player_rig.apply_player_loadout(progression.equipped)
		sfx.play_ui("buy_equip" if equipped else "buy")
		hud.armory_menu.refresh(progression, _settings)
		hud.update_explore_status(progression)
	else:
		sfx.play_ui("deny")

func _on_use_potion() -> void:
	if not _can_use_armory():
		return
	var previous := progression.to_dict()
	if progression.use_health_potion(false) and _commit(previous):
		sfx.play("potion_drink")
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

func _announce(names: PackedStringArray) -> void:
	if not names.is_empty():
		var extra := "   等 %d 项" % names.size() if names.size() > 1 else ""
		hud.notify_player("新战绩   ·   " + names[0] + extra)

## Only emit success cues and touch the world after the save has committed.
func _commit(previous: Dictionary) -> bool:
	var names := Chronicle.record(progression.journal, progression)
	if save_manager.save_slot(_active_slot, progression):
		castle.refresh_vitality()
		_announce(names)
		return true
	progression.from_dict(previous)
	if hud.armory_menu.visible:
		hud.armory_menu.refresh(progression, _settings)
	hud.notify_player("保存失败，已撤销本次操作", true)
	return false

func _finish_stat_change(previous: Dictionary, refund: bool, mastered_id := "") -> void:
	var saved := _commit(previous)
	if saved:
		sfx.play_ui("mastery" if not mastered_id.is_empty() else "confirm")
		hud.armory_menu.refresh(progression, _settings)
	else:
		sfx.play_ui("deny")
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
	else:
		sfx.play_ui("deny")

func _on_restart_bl1() -> void:
	if not _can_use_armory():
		return
	var previous := progression.to_dict()
	progression.restart_bloodline_1()
	if not _commit(previous):
		return
	campaign.journey.clear()
	player_rig.apply_player_loadout(progression.equipped)
	castle.build_castle(progression)
	_restore_checkpoint()
	_on_armory_closed()
	hud.show_callout("已重开血脉轮回 1（保留等级、装备与金币）", Color(1.0, 0.86, 0.42), 2.5)

func _on_reset_character() -> void:
	if not _can_use_armory():
		return
	if not save_manager.delete_slot(_active_slot):
		hud.armory_menu.refresh(progression, _settings)
		hud.notify_player("重置失败，原角色未清空", true)
		return
	_slot_error = ""
	campaign.journey.clear()
	progression = EBProgression.new()
	_restore_preferences()
	player_rig.apply_player_loadout(progression.equipped)
	castle.build_castle(progression)
	_restore_checkpoint()
	_on_armory_closed()
	if start_at_title:
		campaign.show_title()
	else:
		hud.show_callout("已彻底重置角色存档", Color(1.0, 0.55, 0.42), 2.5)

func _warn_locked_slot() -> void:
	hud.notify_player("存档 %d：%s，请切换角色或修复原档" % [_active_slot + 1, _slot_error], true)

func _on_save_slot_changed(slot_idx: int) -> void:
	if not _can_use_armory() or slot_idx < 0 or slot_idx >= EBSaveManager.MAX_SLOTS or slot_idx == _active_slot:
		return
	var occupied := save_manager.has_slot(slot_idx)
	if start_at_title and not occupied:
		campaign.show_title()
		campaign.title._open_slot(slot_idx)
		return
	var next := save_manager.load_slot(slot_idx) if occupied else EBProgression.new()
	if occupied and not save_manager.last_load_error.is_empty():
		hud.notify_player("存档 %d：%s，未切换角色" % [slot_idx + 1, save_manager.last_load_error], true)
		return
	if remember_character and not save_manager.remember_slot(slot_idx):
		hud.notify_player("无法记录当前槽位，未切换角色", true)
		return
	_slot_error = ""
	_active_slot = slot_idx
	_checkpoint_retry = 0.0
	progression = next
	campaign.journey.clear()
	_restore_preferences()
	player_rig.apply_player_loadout(progression.equipped)
	castle.build_castle(progression)
	_restore_checkpoint()
	hud.armory_menu.refresh(progression, _settings)
	hud.update_explore_status(progression)
	if occupied and save_manager.recovered_backup:
		hud.notify_player("存档 %d 已从上次有效备份恢复" % (slot_idx + 1))
	else:
		hud.notify_player("已切换至存档 %d" % (slot_idx + 1))

func _find_nearest_in_range() -> EBInteractable:
	var best: EBInteractable = null
	var best_d: float = 999.0
	for it in castle.interactables:
		if cam_director.camera.is_position_in_frustum(it.marker_world_pos()) and it.is_in_range(player.global_position):
			var d: float = it.distance_to_player(player.global_position)
			if d < best_d:
				best_d = d
				best = it
	return best

func _find_nearest_enemy_scout() -> EBInteractable:
	var best: EBInteractable = null
	var best_d: float = 16.0
	for it in castle.interactables:
		if it.kind == EBInteractable.Kind.ENEMY and cam_director.camera.is_position_in_frustum(it.marker_world_pos()) \
				and it.is_in_guide_range(player.global_position):
			var d: float = it.distance_to_player(player.global_position)
			if d < best_d:
				best_d = d
				best = it
	return best
