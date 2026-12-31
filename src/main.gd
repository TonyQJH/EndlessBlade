extends Node3D

## EndlessBlade Main Scene Controller — connects:
##  - HD Connected Dark Citadel (EBCastleMap)
##  - Third-Person Free-Walking Knight (EBPlayerController + EBProceduralRig)
##  - Android-First Multi-Touch + Desktop Input (EBInputRouter)
##  - Seamless Camera Transitions (EBCameraDirector)
##  - 1:1 Infinity Blade I Combat Engine + VFX + Procedural SFX + Landscape HUD

var progression: EBProgression = EBProgression.new()
var save_manager: EBSaveManager = EBSaveManager.new()
var combat: EBCombatEngine = EBCombatEngine.new()
var rune_recognizer: EBRuneRecognizer = EBRuneRecognizer.new()

var castle: EBCastleMap
var player: EBPlayerController
var player_rig: EBProceduralRig
var cam_director: EBCameraDirector
var input_router: EBInputRouter
var hud: EBGameHud
var sfx: EBSfxSynth
var vfx: EBHitVfx
var player_trail: EBBladeTrail
var enemy_trail: EBBladeTrail

var _in_combat: bool = false
var _active_encounter: EBInteractable = null
var _active_enemy_rig: EBProceduralRig = null
var _hit_stop_timer: float = 0.0
var _step_sound_timer: float = 0.0

func _ready() -> void:
	if save_manager.has_slot(0):
		progression = save_manager.load_slot(0)

	sfx = EBSfxSynth.new()
	add_child(sfx)

	vfx = EBHitVfx.new()
	add_child(vfx)

	player_trail = EBBladeTrail.new()
	add_child(player_trail)

	enemy_trail = EBBladeTrail.new()
	enemy_trail.trail_color = Color(1.0, 0.35, 0.25, 0.90)
	add_child(enemy_trail)

	castle = EBCastleMap.new()
	add_child(castle)
	castle.build_castle(progression)

	player = EBPlayerController.new()
	player.position = Vector3(0.0, 0.1, 1.8)
	add_child(player)

	player_rig = EBProceduralRig.new()
	player_rig.build(EBTypes.EnemyArchetype.SWORD_SHIELD, "#566378", "#69d2ff", true)
	player_rig.apply_player_loadout(progression.equipped)
	player_rig.rotation.y = PI
	player.add_child(player_rig)
	player.rig = player_rig

	cam_director = EBCameraDirector.new()
	add_child(cam_director)
	cam_director.attach_player(player)

	input_router = EBInputRouter.new()
	add_child(input_router)
	input_router.explore_look.connect(func(d: Vector2) -> void: cam_director.apply_look_delta(d))
	input_router.combat_swipe.connect(_on_combat_swipe)
	input_router.combat_swipe_preview.connect(func(pts: PackedVector2Array) -> void: hud.set_swipe_preview(pts))
	input_router.combat_tap.connect(_on_combat_tap)
	input_router.shield_slid_off.connect(func() -> void: combat.set_block(false))
	input_router.rune_stroke_updated.connect(func(pts: PackedVector2Array) -> void: hud.set_rune_preview(pts))
	input_router.rune_stroke_finished.connect(_on_rune_stroke_finished)

	hud = EBGameHud.new()
	add_child(hud)
	hud.bind_world(input_router, cam_director.camera)
	hud.interact_clicked.connect(_on_interact)
	hud.dodge_pressed.connect(_on_dodge_pressed)
	hud.dodge_released.connect(func() -> void: combat.release_dodge())
	hud.block_changed.connect(_on_block_changed)
	hud.super_clicked.connect(_on_super_clicked)
	hud.magic_clicked.connect(_on_magic_clicked)
	hud.pause_clicked.connect(_on_pause_clicked)
	hud.potion_clicked.connect(_on_potion_clicked)
	hud.clash_tapped.connect(func() -> void: combat.tap_clash())
	hud.stab_tapped.connect(_on_stab_tapped)
	hud.god_king_choice_selected.connect(func(join_him: bool) -> void: combat.choose_god_king_offer(join_him))
	hud.restart_battle_clicked.connect(_on_restart_battle)
	hud.resume_clicked.connect(_on_resume)
	hud.stat_upgrade_clicked.connect(_on_stat_upgrade)
	hud.equip_or_buy_clicked.connect(_on_equip_or_buy)
	hud.restart_bl1_clicked.connect(_on_restart_bl1)

	hud.show_toast("⚔️ 血脉轮回 %d · 自由走近脉冲圆圈即可交互与迎战！" % progression.bloodline, 4.0)

func _physics_process(dt: float) -> void:
	if _hit_stop_timer > 0.0:
		_hit_stop_timer -= dt
		return

	castle.step_torches(dt, player.global_position)

	if not _in_combat:
		player.step_movement(dt, input_router.move_vector, input_router.is_sprinting, cam_director.yaw)
		player_rig.set_locomotion(player.move_speed_ratio)
		if player.move_speed_ratio > 0.15 and player.is_on_floor():
			_step_sound_timer -= dt
			if _step_sound_timer <= 0.0:
				sfx.play("footstep", 0.12)
				_step_sound_timer = 0.28 if input_router.is_sprinting else 0.42
		hud.update_explore_state(progression, player.global_position, castle.interactables)

		# Desktop convenience: press E to interact with nearest in-range ring
		if Input.is_action_just_pressed("interact"):
			var nearest: EBInteractable = _find_nearest_in_range()
			if nearest != null:
				_on_interact(nearest)
		if Input.is_action_just_pressed("pause_menu"):
			_on_pause_clicked()
	else:
		_step_combat(dt)

func _step_combat(dt: float) -> void:
	# Desktop keyboard combat shortcuts
	if Input.is_action_just_pressed("dodge_left"):
		_on_dodge_pressed(EBTypes.DodgeSide.LEFT)
	elif Input.is_action_just_pressed("dodge_right"):
		_on_dodge_pressed(EBTypes.DodgeSide.RIGHT)
	if Input.is_action_just_released("dodge_left") or Input.is_action_just_released("dodge_right"):
		combat.release_dodge()
	if Input.is_action_just_pressed("shield_block"):
		combat.set_block(true)
		player_rig.play_pose("block", 0.4)
	elif Input.is_action_just_released("shield_block"):
		combat.set_block(false)
	if Input.is_action_just_pressed("super_attack"):
		_on_super_clicked()
	if Input.is_action_just_pressed("cast_magic"):
		_on_magic_clicked()
	if Input.is_action_just_pressed("pause_menu"):
		_on_pause_clicked()

	combat.hold_dodge_extend(dt)
	combat.step(dt)
	_process_combat_events()
	hud.update_combat_state(combat)

	# Feed 3D blade trails during active swings!
	var p_seg: Array[Vector3] = player_rig.get_blade_world_segment()
	player_trail.push_segment(p_seg[0], p_seg[1])
	if _active_enemy_rig != null:
		var e_seg: Array[Vector3] = _active_enemy_rig.get_blade_world_segment()
		enemy_trail.push_segment(e_seg[0], e_seg[1])

func _on_interact(it: EBInteractable) -> void:
	if it.consumed or _in_combat:
		return
	match it.kind:
		EBInteractable.Kind.GOLD_BAG:
			var g: int = int(round(float(it.payload["gold"]) * (1.0 + float(progression.get_bonus_tier(EBTypes.BonusType.GOLD)) * 0.25)))
			progression.gold += g
			(progression.castle_state["picked_loot"] as Array).append(it.interact_id)
			it.mark_consumed()
			sfx.play("coin")
			hud.show_toast("💰 拾取钱袋 +%d 金币！" % g)
			save_manager.save_slot(0, progression)
		EBInteractable.Kind.POTION:
			progression.potions += int(it.payload.get("potions", 1))
			(progression.castle_state["picked_loot"] as Array).append(it.interact_id)
			it.mark_consumed()
			sfx.play("coin", 0.15)
			hud.show_toast("🧪 拾取生命药水 +1（非战斗时左下角喝下）")
			save_manager.save_slot(0, progression)
		EBInteractable.Kind.CHEST:
			var g: int = int(round(float(it.payload["gold"]) * (1.0 + float(progression.get_bonus_tier(EBTypes.BonusType.GOLD)) * 0.25)))
			progression.gold += g
			(progression.castle_state["opened_chests"] as Array).append(it.interact_id)
			it.mark_consumed()
			sfx.play("coin")
			vfx.spawn_sparks(it.global_position + Vector3(0, 0.7, 0), Color(1.0, 0.85, 0.30), 18, 4.5)
			hud.show_toast("📦 开启暗黑宝箱！获得 +%d 金币！" % g)
			save_manager.save_slot(0, progression)
		EBInteractable.Kind.PORTAL:
			var dest: Vector3 = it.payload["dest"]
			player.global_position = dest
			progression.castle_state["current_room"] = String(it.payload["room"])
			sfx.play("dodge")
			hud.show_toast("🚪 已抵达：%s" % it.label_zh)
			save_manager.save_slot(0, progression)
		EBInteractable.Kind.ALTAR:
			if progression.has_endless_blade():
				progression.castle_state["altar_unlocked"] = true
				sfx.play("spell")
				vfx.spawn_spell_burst(it.global_position + Vector3(0, 1.5, 0), EBTypes.SpellId.LIGHT)
				hud.show_toast("🗡 永劫之刃插入祭坛！地牢三神王封印已解除！")
				save_manager.save_slot(0, progression)
			else:
				hud.show_toast("🔒 封印石座：需先击败不死之王并购买「永劫之刃」方可开启地牢！")
		EBInteractable.Kind.ENEMY:
			_begin_duel(it)

func _begin_duel(enc: EBInteractable) -> void:
	_in_combat = true
	_active_encounter = enc
	_active_enemy_rig = castle.enemy_rigs.get(enc.interact_id, null)
	player.exploration_enabled = false

	# Position knight directly in front of the titan facing each other cleanly!
	var e_pos: Vector3 = enc.global_position
	var to_p: Vector3 = player.global_position - e_pos
	to_p.y = 0.0
	if to_p.length() < 0.2:
		to_p = Vector3(0, 0, 1)
	var duel_dir: Vector3 = to_p.normalized()
	player.global_position = e_pos + duel_dir * 2.85
	player.global_position.y = e_pos.y
	player_rig.rotation.y = atan2(-duel_dir.x, -duel_dir.z)
	if _active_enemy_rig != null:
		_active_enemy_rig.rotation.y = atan2(duel_dir.x, duel_dir.z)

	var enemy_def: Dictionary = enc.payload["enemy_def"]
	var eff: Dictionary = progression.get_effective_stats()
	combat.start_battle(eff, enemy_def)

	var enemy_h: float = _active_enemy_rig.rig_height if _active_enemy_rig != null else 2.2
	cam_director.enter_duel(player.global_position, e_pos, enemy_h)
	input_router.set_mode(EBInputRouter.Mode.COMBAT)
	hud.set_combat_mode(true)
	hud.update_combat_state(combat)
	hud.show_feedback("⚔️ %s Lv.%d" % [enemy_def["name_zh"], enemy_def["level"]], Color(1.0, 0.85, 0.45), 1.4)

func _on_combat_swipe(start_pos: Vector2, end_pos: Vector2) -> void:
	var sw: Dictionary = EBGestureDetector.classify_swipe(start_pos, end_pos)
	if not bool(sw["valid"]):
		return
	var dir: int = int(sw["dir"])
	player_trail.emitting = true
	var res: Dictionary = combat.submit_slash(dir, float(sw["angle"]))
	var combo_kind: int = int(res.get("combo", EBTypes.ComboKind.NONE))
	if bool(res.get("parry", false)):
		player_rig.play_pose("parry", 0.34, dir)
	elif combo_kind != EBTypes.ComboKind.NONE:
		player_rig.play_pose("jump_finisher", 0.46, dir)
	else:
		player_rig.play_pose("swing", 0.28, dir)
		sfx.play("slash")
	get_tree().create_timer(0.24).timeout.connect(func() -> void: player_trail.emitting = false)

func _on_combat_tap(_pos: Vector2) -> void:
	if combat.phase == EBTypes.CombatPhase.CLASH_QTE:
		combat.tap_clash()
	elif combat.phase == EBTypes.CombatPhase.STAB_QTE:
		_on_stab_tapped()

func _on_dodge_pressed(side: int) -> void:
	if combat.press_dodge(side):
		player_rig.play_pose("dodge_left" if side == EBTypes.DodgeSide.LEFT else "dodge_right", 0.38)
		sfx.play("dodge")

func _on_block_changed(active: bool, finger: int, pos: Vector2) -> void:
	combat.set_block(active)
	if active:
		input_router.begin_shield_hold(finger, pos)
		player_rig.play_pose("block", 0.5)
	else:
		input_router.end_shield_hold(finger)
		player_rig.play_pose("idle", 0.2)

func _on_super_clicked() -> void:
	if combat.activate_super():
		sfx.play("spell")
		cam_director.add_shake(0.6)
		if _active_enemy_rig != null:
			vfx.spawn_spell_burst(_active_enemy_rig.global_position + Vector3(0, 1.4, 0), EBTypes.SpellId.LIGHT)

func _on_magic_clicked() -> void:
	if combat.begin_magic_draw():
		input_router.set_mode(EBInputRouter.Mode.RUNE_DRAW)
		hud.set_rune_mode(true, combat.player_spells)

func _on_rune_stroke_finished(points: PackedVector2Array) -> void:
	var res: Dictionary = combat.submit_magic_stroke(points, rune_recognizer)
	hud.set_rune_mode(false, [])
	input_router.set_mode(EBInputRouter.Mode.COMBAT)
	if not bool(res.get("cast", false)):
		combat.cancel_magic_draw()
		hud.show_feedback("符文未识别，再试一次！", Color(0.85, 0.65, 0.65), 0.9)

func _on_stab_tapped() -> void:
	var dmg: int = combat.tap_stab()
	if dmg > 0:
		player_rig.play_pose("swing", 0.26, EBTypes.Dir8.UP)
		sfx.play("combo")
		cam_director.add_shake(0.55)
		_hit_stop_timer = 0.055

func _process_combat_events() -> void:
	for ev in combat.pop_events():
		var mid_pos: Vector3 = player.global_position.lerp(
			_active_enemy_rig.global_position if _active_enemy_rig != null else player.global_position, 0.55
		) + Vector3(0, 1.35, 0)
		match String(ev["type"]):
			"enemy_windup":
				if _active_enemy_rig != null:
					var parryable: bool = bool(ev["parryable"])
					var tele_col := Color(0.85, 0.95, 1.0) if parryable else Color(1.0, 0.16, 0.16)
					_active_enemy_rig.play_pose("windup", float(ev["windup"]), int(ev["dir"]), tele_col)
			"enemy_strike_active":
				if _active_enemy_rig != null:
					var m: Dictionary = ev["move"]
					enemy_trail.emitting = true
					_active_enemy_rig.play_pose("swing", float(m["active"]) + 0.15, int(m["dir"]))
					sfx.play("slash")
					get_tree().create_timer(0.24).timeout.connect(func() -> void: enemy_trail.emitting = false)
			"parry_success":
				sfx.play("parry")
				_hit_stop_timer = 0.060
				cam_director.add_shake(0.55)
				vfx.spawn_sparks(mid_pos, Color(1.0, 0.90, 0.45), 24, 7.8)
				Input.vibrate_handheld(35)
				hud.show_feedback("✨ 招架弹反 PARRY!", Color(1.0, 0.92, 0.45), 0.9)
			"dodge_success":
				hud.show_feedback("💨 完美闪避 DODGE!", Color(0.58, 0.90, 1.0), 0.75)
			"block_success":
				sfx.play("block")
				vfx.spawn_sparks(mid_pos, Color(0.85, 0.88, 1.0), 12, 4.8)
				cam_director.add_shake(0.28)
			"shield_broken", "shield_pierced":
				sfx.play("shield_break")
				cam_director.add_shake(0.75)
				vfx.spawn_sparks(mid_pos, Color(1.0, 0.25, 0.18), 22, 6.5)
				hud.show_feedback("💥 破盾！请用闪避！", Color(1.0, 0.32, 0.25), 1.2)
			"enemy_broken":
				if _active_enemy_rig != null:
					_active_enemy_rig.play_pose("staggered", float(ev["duration"]))
				var lbl: String = "⚡ BREAK! 全力反击！"
				match int(ev["break_kind"]):
					EBTypes.BreakKind.PARRY: lbl = "⚔️ PARRY BREAK!! (3.0s)"
					EBTypes.BreakKind.DODGE: lbl = "💨 DODGE BREAK!!"
					EBTypes.BreakKind.BLOCK: lbl = "🛡 BLOCK BREAK!"
					EBTypes.BreakKind.SUPER: lbl = "⚡ SUPER STUN!! (4.8s)"
				hud.show_feedback(lbl, Color(1.0, 0.86, 0.32), 1.35)
			"clash_started":
				cam_director.set_clash_zoom(true)
				player_rig.play_pose("clash", 2.6)
				if _active_enemy_rig != null:
					_active_enemy_rig.play_pose("clash", 2.6)
				hud.set_clash_visible(true, 0, int(ev["taps_needed"]))
			"clash_tap":
				sfx.play("parry", 0.16)
				vfx.spawn_sparks(mid_pos, Color(1.0, 0.82, 0.35), 10, 5.5)
				hud.set_clash_visible(true, int(ev["taps"]), int(ev["needed"]))
			"clash_won":
				cam_director.set_clash_zoom(false)
				hud.set_clash_visible(false)
				hud.show_feedback("🔥 拼刀压制成功！", Color(1.0, 0.88, 0.38), 1.0)
			"stab_started":
				hud.set_stab_visible(true, int(ev["targets"]))
			"player_strike":
				var q: int = int(ev["quality"])
				var lbl_s: String = String(ev["label"])
				if q == EBTypes.HitQuality.FULL:
					var is_combo: bool = int(ev["combo"]) != EBTypes.ComboKind.NONE
					sfx.play("combo" if is_combo else "hit")
					_hit_stop_timer = 0.062 if is_combo else 0.042
					cam_director.add_shake(0.65 if is_combo else 0.30)
					vfx.spawn_sparks(mid_pos, Color(1.0, 0.78, 0.30) if is_combo else Color(0.95, 0.92, 0.85), 18 if is_combo else 10)
					if _active_enemy_rig != null:
						_active_enemy_rig.play_pose("hit", 0.25)
					if not lbl_s.is_empty():
						hud.show_feedback("🔥 %s  -%d" % [lbl_s, int(ev["damage"])], Color(1.0, 0.82, 0.25), 1.1)
			"player_hit_blocked":
				sfx.play("block")
				hud.show_feedback("被格挡！先招架/闪避破防", Color(0.75, 0.80, 0.90), 0.8)
			"player_damaged":
				sfx.play("hit")
				hud.flash_hurt()
				cam_director.add_shake(0.55)
				player_rig.play_pose("hit", 0.26)
				Input.vibrate_handheld(55)
			"magic_draw_interrupted":
				hud.set_rune_mode(false, [])
				input_router.set_mode(EBInputRouter.Mode.COMBAT)
				hud.show_feedback("受击！施法被打断！", Color(1.0, 0.38, 0.32), 1.0)
			"spell_cast":
				sfx.play("spell")
				var sp_id: int = int(ev["spell"])
				var target_pos: Vector3 = player.global_position + Vector3(0, 1.2, 0) if (sp_id == EBTypes.SpellId.HEAL or sp_id == EBTypes.SpellId.SHIELD) else (_active_enemy_rig.global_position + Vector3(0, 1.4, 0) if _active_enemy_rig != null else mid_pos)
				vfx.spawn_spell_burst(target_pos, sp_id)
				hud.show_feedback("✦ %s魔法释放！" % EBTypes.spell_name_zh(sp_id), Color(0.65, 0.90, 1.0), 1.1)
			"god_king_offer":
				hud.show_god_king_choice(true)
			"god_king_arena_shift":
				hud.show_feedback("👑 不死之王将你震飞至外场！最终决战！", Color(1.0, 0.72, 0.30), 2.2)
				cam_director.add_shake(0.85)
			"battle_victory":
				_finish_duel_victory(ev["rewards"])
			"battle_defeat":
				_finish_duel_defeat()

func _finish_duel_victory(rewards: Dictionary) -> void:
	hud.set_clash_visible(false)
	hud.set_stab_visible(false)
	if _active_enemy_rig != null:
		_active_enemy_rig.play_pose("death", 0.9)

	progression.current_hp = combat.player_hp
	var settled: Dictionary = progression.apply_battle_rewards(rewards)
	var enemy_id: String = String(combat.enemy.get("id", ""))

	if bool(combat.stats.get("joined_god_king", false)):
		_end_combat_to_explore()
		hud.show_toast("🖤 你选择了臣服暗黑结局… 已回到王座前可再次挑战！", 4.5)
		return

	if _active_encounter != null:
		(progression.castle_state["defeated_rooms"] as Array).append(_active_encounter.interact_id)
		var gate_id: String = String(_active_encounter.payload.get("unlocks_gate", ""))
		if not gate_id.is_empty():
			(progression.castle_state["defeated_rooms"] as Array).append(gate_id)
			castle.open_gate(gate_id, false)
		_active_encounter.mark_consumed()

	save_manager.save_slot(0, progression)
	var msg: String = "🏆 胜利！+%d 金币 ｜ +%d 角色经验" % [int(settled["gold_gained"]), int(settled["char_xp_gained"])]
	if not (settled["newly_mastered"] as Array).is_empty():
		msg += " ｜ ★ 装备精通 +1 技能点！"

	if enemy_id == "the_god_king":
		progression.advance_bloodline(true)
		save_manager.save_slot(0, progression)
		_end_combat_to_explore()
		castle.build_castle(progression)
		player.global_position = Vector3(0, 0.1, 1.8)
		hud.show_toast("👑 斩杀不死之王！解锁「永劫之刃」，开启 血脉轮回 %d！" % progression.bloodline, 5.0)
	else:
		_end_combat_to_explore()
		hud.show_toast(msg, 3.8)

func _finish_duel_defeat() -> void:
	hud.set_clash_visible(false)
	hud.set_stab_visible(false)
	var enemy_id: String = String(combat.enemy.get("id", ""))
	if enemy_id == "the_god_king":
		progression.advance_bloodline(false)
		save_manager.save_slot(0, progression)
		_end_combat_to_explore()
		castle.build_castle(progression)
		player.global_position = Vector3(0, 0.1, 1.8)
		hud.show_toast("💀 陨落于王座前… 20 年后子嗣继承遗志，开启血脉轮回 %d！" % progression.bloodline, 4.8)
	else:
		progression.current_hp = progression.get_max_hp()
		_end_combat_to_explore()
		hud.show_toast("💀 战败退回战前！调整装备或加点后再挑战吧~", 3.5)

func _end_combat_to_explore() -> void:
	_in_combat = false
	_active_encounter = null
	_active_enemy_rig = null
	player_trail.emitting = false
	enemy_trail.emitting = false
	player.exploration_enabled = true
	cam_director.return_to_explore()
	input_router.set_mode(EBInputRouter.Mode.EXPLORE)
	hud.set_combat_mode(false)

func _on_pause_clicked() -> void:
	input_router.set_mode(EBInputRouter.Mode.MENU)
	hud.open_pause_menu(progression, _in_combat)

func _on_resume() -> void:
	input_router.set_mode(EBInputRouter.Mode.COMBAT if _in_combat else EBInputRouter.Mode.EXPLORE)

func _on_restart_battle() -> void:
	if _in_combat:
		combat.restart_battle()
		input_router.set_mode(EBInputRouter.Mode.COMBAT)
		hud.show_feedback("↺ 已重开本场决斗", Color(0.75, 0.90, 1.0), 1.0)

func _on_potion_clicked() -> void:
	if progression.use_health_potion(_in_combat):
		sfx.play("spell")
		vfx.spawn_spell_burst(player.global_position + Vector3(0, 1.2, 0), EBTypes.SpellId.HEAL)
		hud.show_toast("🧪 生命恢复至 %d / %d" % [progression.current_hp, progression.get_max_hp()])
		save_manager.save_slot(0, progression)

func _on_stat_upgrade(stat_key: String) -> void:
	if progression.allocate_stat(stat_key):
		sfx.play("coin")
		save_manager.save_slot(0, progression)
		hud.open_pause_menu(progression, _in_combat)

func _on_equip_or_buy(item_id: String) -> void:
	if progression.owned_items.has(item_id):
		if progression.equip_item(item_id):
			player_rig.apply_player_loadout(progression.equipped)
			sfx.play("parry", 0.08)
	else:
		if progression.buy_item(item_id):
			progression.equip_item(item_id)
			player_rig.apply_player_loadout(progression.equipped)
			sfx.play("coin")
	save_manager.save_slot(0, progression)
	hud.open_pause_menu(progression, _in_combat)

func _on_restart_bl1() -> void:
	progression.restart_bloodline_1()
	save_manager.save_slot(0, progression)
	castle.build_castle(progression)
	player.global_position = Vector3(0, 0.1, 1.8)
	input_router.set_mode(EBInputRouter.Mode.EXPLORE)
	hud.show_toast("🔄 已重回 血脉轮回 1（保留全部等级、装备与金币）")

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
