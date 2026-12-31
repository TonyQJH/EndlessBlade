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
	view.free()
	print("Duel framing: %d encounters × %d grips × %d screens = %d checks, %d failed" % [
		encounters, WEAPONS.size(), SCREENS.size(), checks, failed])
	quit(0 if failed == 0 and encounters == 10 else 1)

func _check_approaches(approach: Vector3) -> Array[String]:
	var issues: Array[String] = []
	var director := game.cam_director
	var rig := game._active_enemy_rig
	var enemy := game.combat.enemy
	var center := rig.global_position
	# Probe all eight approach sectors, including the far side of the
	# parapets. End on the normal approach for the subsequent motion checks.
	for i in range(7, -1, -1):
		var start := center + approach.rotated(Vector3.UP, PI * 0.25 * i) * 2.65
		var spot := director.duel_position(start, center, rig.rig_height, rig.duel_spacing, enemy)
		director.enter_duel(spot, center, rig.rig_height, rig._weapon_length, enemy)
		director._process(1.0)
		if game.castle.room_at(spot).is_empty() or director.camera.global_position.distance_to(director._duel_cam_pos) > 0.05:
			issues.append("no clear floor/camera at approach %d°" % (i * 45))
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
				if move.get("opening", 0):
					for fraction in [0.35, 0.25, 0.20]:
						Sample._advance(rig, move.windup * fraction)
						if EBEnemyCatalog.Motion.opening_ratio(move, move.windup - rig._pose_time) <= 0.0:
							continue
						var joint := rig.stab_target(move.opening)
						var mark := camera.unproject_position(joint) / Vector2(view.size)
						if not camera.is_position_in_frustum(joint) or not Rect2(0.06, 0.14, 0.88, 0.70).has_point(mark):
							errors.append("stage %d weak point %d hidden at %s" % [stage, move.opening, mark])
					Sample._advance(rig, move.windup * 0.20)
				else:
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
					_check_recovery(move, errors)
				if move.kind != Kind.SLASH:
					continue
				var start := camera.unproject_position(rig.blade_tip.global_position)
				rig.begin_strike(move)
				Sample._advance(rig, move.active * EBCombatEngine.IMPACT_FRACTION)
				var path := camera.unproject_position(rig.blade_tip.global_position) - start
				if path.dot(Vector2.from_angle(move.angle)) <= 0 or not EBGestureDetector.is_parry_aligned(path.angle(), move.angle):
					errors.append("stage %d slash %d projects to %.1f°" % [stage, move.dir, rad_to_deg(path.angle())])

func _check_recovery(move: Dictionary, errors: Array[String]) -> void:
	var rig := game._active_enemy_rig
	var director := game.cam_director
	var camera := director.camera
	rig.begin_strike(move)
	var impact := rig._impact_time()
	Sample._advance(rig, impact)
	director.follow_missed_smash()
	var landing := impact * EBSkinnedRig.SLAM_LANDING
	for i in ceili((landing - impact) * 60):
		rig.advance_pose(1.0 / 60)
		director._process(1.0 / 60)
	var floor_hit := rig.blade_tip.global_position
	floor_hit.y = rig.global_position.y + 0.05
	if not camera.is_position_in_frustum(floor_hit):
		errors.append("stage %d smash %d floor outside frame: %s" % [
			director.duel_stage, move.dir, camera.unproject_position(floor_hit) / Vector2(view.size)])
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
	director.break_focus = true
	director._process(1.0)
	var duration := player.swing_duration(false)
	for dir in range(EBTypes.Dir8.RIGHT, EBTypes.Dir8.UP_RIGHT + 1):
		player.play_pose("idle")
		Sample._advance(player, 0.30)
		player.play_pose("swing", duration, dir)
		Sample._advance(player, duration * 0.24)
		var start := director.camera.unproject_position(player.blade_tip.global_position)
		Sample._advance(player, duration * 0.50)
		var path := director.camera.unproject_position(player.blade_tip.global_position) - start
		if EBTypes.angle_to_dir8(path.angle()) != dir or path.length() < view.size.y * 0.18:
			errors.append("counter %d projects to %s" % [dir, path])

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
