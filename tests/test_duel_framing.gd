extends SceneTree

## Deterministic projection checks, not a combat bot. The headless root can
## be square even with --resolution: give the camera a real sized viewport.
const Main := preload("res://src/main.gd")
const ScratchSaves := preload("res://tests/render_m35.gd").ScratchSaves
const Sample := preload("res://tests/test_equipment_fit.gd")
const Kind := EBTypes.AttackKind
const SCREENS := [Vector2i(1200, 900), Vector2i(1600, 900), Vector2i(1950, 900)]
const WEAPONS := ["wpn_oathborn", "wpn_broad_mace", "wpn_winged_lance", "wpn_poison_scythe"]

var view := SubViewport.new()
var game := Main.new()
var checks := 0
var failed := 0
var worst_aim := 0.0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	view.size = SCREENS[0]
	view.world_3d = World3D.new()
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(view)
	game.save_manager = ScratchSaves.new()
	game._settings.muted = true
	view.add_child(game)
	game.set_physics_process(false)
	game.castle.open_gate("gate_throne_inner", true)
	game.progression.castle_state.altar_unlocked = true
	for key in game.progression.deathless_killed:
		game.progression.deathless_killed[key] = true
	game.castle.sync_locks()
	await physics_frame
	await process_frame
	var encounters := 0
	for it in game.castle.interactables:
		if it.kind != EBInteractable.Kind.ENEMY:
			continue
		encounters += 1
		var approach := Vector3.LEFT if it.interact_id.begins_with("enc_balcony") else Vector3.BACK
		for weapon in WEAPONS:
			var gear := EBItemCatalog.starter_loadout()
			gear[EBTypes.EquipSlot.WEAPON] = weapon
			game.player_rig.apply_player_loadout(gear)
			game.player.global_position = it.global_position + approach * 2.65
			game._begin_duel(it)
			if not game._in_combat:
				push_error("Failed to stage " + it.interact_id)
				failed += 1
				continue
			var blocked := _check_approaches(approach)
			for screen in SCREENS:
				view.size = screen
				var errors := blocked.duplicate()
				_check_tells(errors)
				_check_counters(errors)
				if game.combat.enemy.archetype == EBTypes.EnemyArchetype.GIANT_TITAN:
					_check_slam_insert(errors)
				checks += 1
				if not errors.is_empty():
					failed += 1
					push_error("%s / %s / %s: %s" % [it.interact_id, weapon, screen, errors])
			game._end_combat_to_explore()
	_check_practice_shots()
	view.free()
	print("Duel framing: (%d encounters + %d schools) × %d grips × %d screens = %d checks, %d failed" % [
		encounters, EBEnemyCatalog.Motion.FORMS.size(), WEAPONS.size(), SCREENS.size(), checks, failed])
	print("Worst distance to a counter's near-side aiming point: %.1f mm" % (worst_aim * 1000.0))
	quit(0 if failed == 0 and encounters == 20 else 1)

func _check_practice_shots() -> void:
	# Most schools appear only on the practice/trial floor. A high view
	# that clears the shield must not skew a short mace's return stroke.
	for id in EBEnemyCatalog.Motion.FORMS:
		var enemy := EBEnemyCatalog.build_enemy(id)
		for weapon in WEAPONS:
			var gear := EBItemCatalog.starter_loadout()
			gear[EBTypes.EquipSlot.WEAPON] = weapon
			var duel := Main.PracticeDuel.new()
			duel.configure(game.progression, enemy, {"level": 3, "stage": 1, "chain_index": 0, "stepback": false, "kit": gear})
			game._enter_isolated(duel, duel.kit)
			for screen in SCREENS:
				view.size = screen
				var errors: Array[String] = []
				_check_tells(errors)
				for stage in [1, 2, 3]:
					game.cam_director.duel_stage = stage
					_check_counters(errors)
				checks += 1
				if not errors.is_empty():
					failed += 1
					push_error("%s / %s / %s: %s" % [id, weapon, screen, errors])
			game._end_combat_to_explore()

func _check_approaches(approach: Vector3) -> Array[String]:
	var issues: Array[String] = []
	var director := game.cam_director
	var rig := game._active_enemy_rig
	var enemy := game.combat.enemy
	var center := rig.global_position
	# Use the moving lens on the actual map as well as the empty projection
	# viewport. The logic probe doesn't change the active encounter or RNG.
	var preview := EBCombatEngine.new()
	preview.enemy = enemy
	var move: Dictionary = enemy.chains.front().back()
	for chain in enemy.chains:
		for attack in chain:
			if attack.kind != Kind.SLASH:
				move = attack
				break
	preview.current_move = move
	preview.current_chain = [move]
	var facing := rig.rotation.y
	var sight := PhysicsRayQueryParameters3D.create(center + Vector3.UP * rig.rig_height * 0.60,
		center, 1, [game.player.get_rid()])
	# Probe all eight approach sectors, including the far side of the
	# parapets. End on the normal approach for the subsequent motion checks.
	for i in range(7, -1, -1):
		var start := center + approach.rotated(Vector3.UP, PI * 0.25 * i) * 2.65
		var spot := director.duel_position(start, center, rig.rig_height, rig.duel_spacing, enemy)
		director.enter_duel(spot, center, rig.rig_height, rig._weapon_length, enemy)
		director._process(1.0)
		if game.castle.room_at(spot).is_empty() or director.camera.global_position.distance_to(director._duel_cam_pos) > 0.05:
			issues.append("no clear floor/camera at approach %d°" % (i * 45))
		rig.rotation.y = atan2(spot.x - center.x, spot.z - center.z)
		rig.play_pose("idle")
		rig.advance_pose(0.3)
		director.frame_fighters(preview, game.player_rig, rig)
		preview.phase = EBTypes.CombatPhase.ENEMY_WINDUP
		preview.phase_timer = move.windup
		rig.begin_windup(move)
		while preview.phase_timer > 0.000001:
			var dt := minf(preview.phase_timer, 1.0 / 30.0)
			preview.phase_timer -= dt
			rig.advance_pose(dt)
			director._process(dt)
			sight.to = director.camera.global_position
			if not director.get_world_3d().direct_space_state.intersect_ray(sight).is_empty() \
					or not director.camera.is_position_in_frustum(rig.hit_joint(EBTypes.HitZone.HEAD)):
				issues.append("blocked tracking shot at %d°" % (i * 45))
				break
	rig.rotation.y = facing
	preview.phase = EBTypes.CombatPhase.NEUTRAL
	return issues

func _check_tells(errors: Array[String]) -> void:
	var director := game.cam_director
	var camera := director.camera
	var enemy := game.combat.enemy
	var rig := game._active_enemy_rig
	director.break_focus = false
	for stage in [1, 2, 3]:
		director.duel_stage = stage
		director.set_duel_zoomed(stage == 2 and enemy.get("has_three_phases", false))
		director._process(1.0)
		for chain in enemy.chains:
			for move: Dictionary in EBEnemyCatalog.stage_chain(chain, stage):
				rig.play_pose("idle")
				Sample._advance(rig, 0.3)
				rig.begin_windup(move)
				Sample._advance(rig, move.windup)
				# Check the physical tell on a limb, shield or blade, not
				# the far tip alone: an overhead weapon can leave the frame.
				var signal_pos := rig._telegraph_light.global_position
				var pos := camera.unproject_position(signal_pos) / Vector2(view.size)
				var blade: bool = move.kind in [Kind.SLASH, Kind.THRUST, Kind.TITAN_SMASH]
				if not camera.is_position_in_frustum(signal_pos) or not Rect2(0.04, 0.09, 0.92, 0.83).has_point(pos) \
						or not rig._telegraph_light.visible or rig._lit != blade:
					errors.append("stage %d tell %s/%d at %s" % [stage, EBSkinnedRig.ATTACK_POSES[move.kind], move.dir, pos])
				if move.kind == Kind.TITAN_SMASH:
					# The warning light rides the shaft. It can be visible
					# while the entire striking head is above the status bar.
					var edge := rig.get_blade_world_segment()
					var head := camera.unproject_position(edge[0].lerp(edge[1], 0.5)) / Vector2(view.size)
					if not Rect2(0.07, 0.12, 0.86, 0.76).has_point(head):
						errors.append("stage %d smash %d striking head at %s" % [stage, move.dir, head])
					_check_recovery(move, errors)
				if move.kind == Kind.SLASH:
					var start := camera.unproject_position(rig.blade_tip.global_position)
					rig.begin_strike(move)
					Sample._advance(rig, move.active * EBCombatEngine.IMPACT_FRACTION)
					var path := camera.unproject_position(rig.blade_tip.global_position) - start
					if path.dot(Vector2.from_angle(move.angle)) <= 0 or not EBGestureDetector.is_parry_aligned(path.angle(), move.angle):
						errors.append("stage %d slash %d projects to %.1f°" % [stage, move.dir, rad_to_deg(path.angle())])
				if move.overreach:
					_check_opening(move, errors)

func _check_opening(move: Dictionary, errors: Array[String]) -> void:
	var director := game.cam_director
	var camera := director.camera
	var rig := game._active_enemy_rig
	var finishing: bool = move.beat == EBEnemyCatalog.Motion.Beat.FINISH
	director.break_focus = finishing
	director.stab_focus = finishing
	rig.begin_stagger(EBTypes.BreakKind.DODGE, 2.0 if finishing else EBEnemyCatalog.Motion.OVERREACH)
	for frame in 44:
		rig.advance_pose(1.0 / 60)
		director._process(1.0 / 60)
		if frame not in [8, 24, 42]:
			continue
		var joint := rig.stab_target(move.overreach)
		var mark := camera.unproject_position(joint) / Vector2(view.size)
		if not camera.is_position_in_frustum(joint) or not Rect2(0.06, 0.14, 0.88, 0.70).has_point(mark):
			errors.append("stage %d weak point %d hidden at %s" % [director.duel_stage, move.overreach, mark])
	director.break_focus = false
	director.stab_focus = false
	director._process(1.0)

func _check_recovery(move: Dictionary, errors: Array[String]) -> void:
	var rig := game._active_enemy_rig
	var director := game.cam_director
	var camera := director.camera
	rig.begin_strike(move)
	var impact := rig._impact_time()
	Sample._advance(rig, impact)
	var at_contact := rig.blade_tip.global_position
	var vertical: bool = move.dir == EBTypes.Dir8.DOWN
	if vertical:
		director.follow_missed_smash()
	var landing := impact * EBSkinnedRig.SLAM_LANDING
	for i in ceili((landing - impact) * 60):
		rig.advance_pose(1.0 / 60)
		director._process(1.0 / 60)
	var head_pos := rig.blade_tip.global_position
	var height := head_pos.y - rig.global_position.y
	if vertical:
		if height < 0 or height > 0.36 or not camera.is_position_in_frustum(head_pos):
			errors.append("stage %d drop height %.2f, projection %s" % [
				director.duel_stage, height, camera.unproject_position(head_pos) / Vector2(view.size)])
	else:
		var width := (head_pos - at_contact).dot(rig.global_basis.x) * (1 if move.dir == EBTypes.Dir8.RIGHT else -1)
		if height < 0.76 or width < 0.50 or not camera.is_position_in_frustum(head_pos):
			errors.append("stage %d sweep %d moved %.2f m, height %.2f, projection %s" % [
				director.duel_stage, move.dir, width, height, camera.unproject_position(head_pos) / Vector2(view.size)])
	# At release the old hammer snapped back towards the camera and hid
	# the entire face. Probe that interval before the next windup.
	for i in ceili((rig._pose_duration - rig._pose_time) * 60):
		rig.advance_pose(1.0 / 60)
		director._process(1.0 / 60)
		var head := rig.to_global(rig._bone_local_xform("Head").origin)
		var weapon := rig.blade_base.global_position.lerp(rig.blade_tip.global_position, 0.60)
		var gap := camera.unproject_position(head).distance_to(camera.unproject_position(weapon))
		if gap < 0.105 * view.size.y:
			errors.append("stage %d smash %d weapon over face at %.2f s" % [director.duel_stage, move.dir, rig._pose_time])
			break
	director._process(1.0)

func _check_counters(errors: Array[String]) -> void:
	var player := game.player_rig
	var director := game.cam_director
	var foe := game._active_enemy_rig
	foe.begin_stagger(EBTypes.BreakKind.PARRY, EBCombatEngine.BREAK_DURATIONS[EBTypes.BreakKind.PARRY])
	Sample._advance(foe, 0.22)
	director.break_focus = true
	director._process(1.0)
	var worst := 0.0
	var worst_case := ""
	for combo in EBTypes.ComboKind.values():
		for dir in range(EBTypes.Dir8.RIGHT, EBTypes.Dir8.UP_RIGHT + 1):
			player.play_pose("idle")
			player.advance_pose(0.30)
			player.begin_cut(dir, combo, EBTypes.dir_to_angle(dir))
			player.aim_counter(foe.spell_target())
			director.airborne_focus = player.airborne_focus()
			director._process(1.0)
			var duration := player._pose_duration
			Sample._advance(player, duration * 0.24)
			var start := director.camera.unproject_position(player.blade_tip.global_position)
			var at := player.contact_delay(combo != EBTypes.ComboKind.NONE)
			Sample._advance(player, at - duration * 0.24)
			var edge := player.get_blade_world_segment()
			var target := player.to_global(player._counter_target)
			var nearest := Geometry3D.get_closest_point_to_segment(target, edge[0], edge[1])
			if target.distance_to(nearest) > worst:
				worst = target.distance_to(nearest)
				worst_case = "dir %d combo %d, target %s, edge %s" % [dir, combo, player._counter_target, player.to_local(nearest)]
			Sample._advance(player, duration * 0.74 - at)
			var path := director.camera.unproject_position(player.blade_tip.global_position) - start
			if EBTypes.angle_to_dir8(path.angle()) != dir or path.length() < view.size.y * 0.18:
				errors.append("counter %d / combo %d projects to %s" % [dir, combo, path])
	worst_aim = maxf(worst_aim, worst)
	if worst > 0.05:
		errors.append("counter misses near side of torso by %.3f m: %s" % [worst, worst_case])
	director.airborne_focus = 0.0

func _check_slam_insert(errors: Array[String]) -> void:
	var director := game.cam_director
	var rig := game._active_enemy_rig
	var duration := float(game.combat.enemy.regroup_time) + 0.15
	director.enter_mid_battle_cutscene(rig.global_position, rig.rig_height, "fury_roar", duration)
	rig.begin_interlude("fury_roar", duration)
	for i in ceili(duration * EBSkinnedRig.Regroup.LANDING * 60):
		rig.advance_pose(1.0 / 60)
		director._process(1.0 / 60)
	var tip := rig.blade_tip.global_position
	var screen := director.camera.unproject_position(tip) / Vector2(view.size)
	if not director.camera.is_position_in_frustum(tip) or not Rect2(0.04, 0.09, 0.92, 0.82).has_point(screen):
		errors.append("interlude impact hidden by crop or letterbox at %s" % screen)
	director.return_to_duel()
